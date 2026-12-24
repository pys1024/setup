#!/usr/bin/env bash
# Result store and reporting.
# shellcheck shell=bash

declare -ga REPORT_IDS=()
declare -ga REPORT_GROUPS=()
declare -ga REPORT_STATUSES=()
declare -ga REPORT_REQUIRED=()
declare -ga REPORT_DETAILS=()
declare -ga REPORT_MIRRORS=()
declare -ga REPORT_TOOLS=()

# Stable status list used for JSON status_counts.
REPORT_KNOWN_STATUSES=(OK SKIPPED_UNSUPPORTED SKIPPED_DEP_MISSING INSTALLED UPDATED CONFIGURED REPAIRED WARN FAILED NEEDS_USER_ACTION MISSING UPDATE_AVAILABLE)

report_init() {
    REPORT_IDS=()
    REPORT_GROUPS=()
    REPORT_STATUSES=()
    REPORT_REQUIRED=()
    REPORT_DETAILS=()
    REPORT_MIRRORS=()
    REPORT_TOOLS=()
}

report_record() {
    local id="$1" group="$2" status="$3" required="$4" detail="${5:-}"
    REPORT_IDS+=("$id")
    REPORT_GROUPS+=("$group")
    REPORT_STATUSES+=("$status")
    REPORT_REQUIRED+=("$required")
    REPORT_DETAILS+=("$detail")
}

# report_set_mirror <component> <value> <compliant:0|1>
report_set_mirror() {
    local component="$1" value="$2" compliant="${3:-0}" i existing
    for i in "${!REPORT_MIRRORS[@]}"; do
        existing="${REPORT_MIRRORS[$i]%%$'\t'*}"
        if [[ "$existing" == "$component" ]]; then
            REPORT_MIRRORS[$i]="${component}"$'\t'"${value}"$'\t'"${compliant}"
            return 0
        fi
    done
    REPORT_MIRRORS+=("${component}"$'\t'"${value}"$'\t'"${compliant}")
}

# report_add_tool <name> <version> <status> <path> [provider]
report_add_tool() {
    local name="$1" version="$2" status="$3" path="$4" provider="${5:-}" entry existing i
    entry="${name}"$'\t'"${version}"$'\t'"${status}"$'\t'"${path}"$'\t'"${provider}"
    for i in "${!REPORT_TOOLS[@]}"; do
        existing="${REPORT_TOOLS[$i]%%$'\t'*}"
        if [[ "$existing" == "$name" ]]; then
            REPORT_TOOLS[$i]="$entry"
            return 0
        fi
    done
    REPORT_TOOLS+=("$entry")
}

report_status_counts_print() {
    local -A counts=()
    local s i
    for s in "${REPORT_KNOWN_STATUSES[@]}"; do counts["$s"]=0; done
    for i in "${!REPORT_STATUSES[@]}"; do
        s="${REPORT_STATUSES[$i]}"
        counts["$s"]=$(( ${counts["$s"]:-0} + 1 ))
    done
    local first=1
    for s in "${REPORT_KNOWN_STATUSES[@]}"; do
        if [[ "${counts[$s]}" -gt 0 ]]; then
            [[ "$first" == "1" ]] || printf ' '
            first=0
            printf '%s%s%s=%s' "$(setup_color "$(setup_status_color "$s")")" "$s" "$(setup_color reset)" "${counts[$s]}"
        fi
    done
    [[ "$first" == "0" ]] || printf 'no-tasks'
}

report_print() {
    local i reset bold cyan green yellow red dim
    reset="$(setup_color reset)"
    bold="$(setup_color bold)"
    cyan="$(setup_color cyan)"
    green="$(setup_color green)"
    yellow="$(setup_color yellow)"
    red="$(setup_color red)"
    blue="$(setup_color blue)"
    dim="$(setup_color dim)"

    local elapsed_secs="${SETUP_DURATION_SECONDS:-0}"
    local elapsed_hms
    elapsed_hms="$(setup_format_duration "$elapsed_secs")"
    local exit_code="${SETUP_EXIT_CODE:-0}"
    local exit_color="$green"
    if [[ "$exit_code" == "3" ]]; then
        exit_color="$yellow"
    elif [[ "$exit_code" != "0" ]]; then
        exit_color="$red"
    fi

    printf '%s=== Summary ===%s\n' "${cyan}${bold}" "$reset"
    printf '%sSystem:%s %s %s (%s) arch=%s wsl=%s desktop=%s\n' \
        "$bold" "$reset" \
        "${OS_ID:-unknown}" "${OS_VERSION_ID:-unknown}" "${OS_CODENAME:-unknown}" \
        "${ARCH:-unknown}" "${IS_WSL:-unknown}" "${IS_DESKTOP:-unknown}"
    if [[ "${SETUP_CHECK_ONLY:-0}" == "1" ]]; then
        printf '%sMode:%s %s  %sCheck-only:%s 1  %sMirror:%s %s  %sTotal elapsed:%s %s%s%s (%ss)  %sSuggested exit:%s %s%s%s\n' \
            "$bold" "$reset" "${SETUP_MODE:-ensure}" \
            "$bold" "$reset" \
            "$bold" "$reset" "${SETUP_MIRROR:-cn}" \
            "$bold" "$reset" "$bold" "$elapsed_hms" "$reset" "$elapsed_secs" \
            "$bold" "$reset" "$exit_color" "$exit_code" "$reset"
    else
        printf '%sMode:%s %s  %sDry-run:%s %s  %sMirror:%s %s  %sTotal elapsed:%s %s%s%s (%ss)  %sSuggested exit:%s %s%s%s\n' \
            "$bold" "$reset" "${SETUP_MODE:-ensure}" \
            "$bold" "$reset" "${SETUP_DRY_RUN:-0}" \
            "$bold" "$reset" "${SETUP_MIRROR:-cn}" \
            "$bold" "$reset" "$bold" "$elapsed_hms" "$reset" "$elapsed_secs" \
            "$bold" "$reset" "$exit_color" "$exit_code" "$reset"
    fi
    printf '%sLog:%s %s  %sReport:%s %s\n' \
        "$bold" "$reset" "${SETUP_LOG_FILE:-<none>}" \
        "$bold" "$reset" "${SETUP_REPORT_WRITTEN_PATH:-<none>}"
    printf '%sStatus counts:%s ' "$bold" "$reset"
    report_status_counts_print
    printf '\n\n'

    printf '%s=== Tasks ===%s\n' "${cyan}${bold}" "$reset"
    if [[ "${#REPORT_IDS[@]}" -eq 0 ]]; then
        printf '(none)\n'
    else
        local st display color id_w=4 grp_w=5 st_w=6
        for i in "${!REPORT_IDS[@]}"; do
            st="${REPORT_STATUSES[$i]}"
            display="$(setup_status_display "$st")"
            [[ "${#REPORT_IDS[$i]}" -gt "$id_w" ]] && id_w="${#REPORT_IDS[$i]}"
            [[ "${#REPORT_GROUPS[$i]}" -gt "$grp_w" ]] && grp_w="${#REPORT_GROUPS[$i]}"
            [[ "${#display}" -gt "$st_w" ]] && st_w="${#display}"
        done
        printf '%s%-*s %-*s %-*s %s%s\n' "$dim" "$id_w" "TASK" "$grp_w" "GROUP" "$st_w" "STATUS" "DETAIL" "$reset"
        for i in "${!REPORT_IDS[@]}"; do
            st="${REPORT_STATUSES[$i]}"
            display="$(setup_status_display "$st")"
            color="$(setup_status_color "$st")"
            printf '%-*s %-*s %s%-*s%s %s\n' \
                "$id_w" "${REPORT_IDS[$i]}" "$grp_w" "${REPORT_GROUPS[$i]}" \
                "$(setup_color "$color")" "$st_w" "$display" "$reset" "${REPORT_DETAILS[$i]}"
        done
    fi

    if [[ "${#REPORT_MIRRORS[@]}" -gt 0 ]]; then
        printf '\n%s=== Mirrors ===%s\n' "${cyan}${bold}" "$reset"
        local component value compliant entry mcolor comp_w=9 val_w=45
        for entry in "${REPORT_MIRRORS[@]}"; do
            IFS=$'\t' read -r component value compliant <<< "$entry"
            [[ "${#component}" -gt "$comp_w" ]] && comp_w="${#component}"
        done
        printf '%s%-*s %-*s %s%s\n' "$dim" "$comp_w" "COMPONENT" "$val_w" "VALUE" "COMPLIANT" "$reset"
        for entry in "${REPORT_MIRRORS[@]}"; do
            IFS=$'\t' read -r component value compliant <<< "$entry"
            if [[ "$compliant" == "1" ]]; then mcolor="$green"; else mcolor="$yellow"; fi
            value="$(setup_ui_truncate "$value" "$val_w")"
            printf '%-*s %-*s %scompliant=%s%s\n' "$comp_w" "$component" "$val_w" "$value" "$mcolor" "$compliant" "$reset"
        done
    fi

    if [[ "${#REPORT_TOOLS[@]}" -gt 0 ]]; then
        printf '\n%s=== Tools ===%s\n' "${cyan}${bold}" "$reset"
        local name version status path provider entry tcolor
        local name_w=4 ver_w=7 status_w=6 prov_w=8
        for entry in "${REPORT_TOOLS[@]}"; do
            IFS=$'\t' read -r name version status path provider <<< "$entry"
            [[ "${#name}" -gt "$name_w" ]] && name_w="${#name}"
            [[ "${#version}" -gt "$ver_w" ]] && ver_w="${#version}"
            [[ "${#status}" -gt "$status_w" ]] && status_w="${#status}"
            [[ "${#provider}" -gt "$prov_w" ]] && prov_w="${#provider}"
        done
        printf '%s%-*s %-*s %-*s %-*s %s%s\n' "$dim" \
            "$name_w" "TOOL" "$ver_w" "VERSION" "$status_w" "STATUS" "$prov_w" "PROVIDER" "PATH" "$reset"
        for entry in "${REPORT_TOOLS[@]}"; do
            IFS=$'\t' read -r name version status path provider <<< "$entry"
            tcolor="$(setup_status_color "$status")"
            printf '%-*s %-*s %s%-*s%s %-*s %s\n' \
                "$name_w" "$name" "$ver_w" "$version" \
                "$(setup_color "$tcolor")" "$status_w" "$status" "$reset" \
                "$prov_w" "$provider" "$path"
        done
    fi

    local pending=0
    for i in "${!REPORT_STATUSES[@]}"; do
        if [[ "${REPORT_STATUSES[$i]}" == "NEEDS_USER_ACTION" ]]; then
            pending=1
        fi
    done
    if [[ "$pending" -eq 1 ]]; then
        printf '\n%s=== Pending manual actions ===%s\n' "${yellow}${bold}" "$reset"
        for i in "${!REPORT_IDS[@]}"; do
            if [[ "${REPORT_STATUSES[$i]}" == "NEEDS_USER_ACTION" ]]; then
                printf -- '%s- %s:%s %s\n' "$yellow" "${REPORT_IDS[$i]}" "$reset" "${REPORT_DETAILS[$i]}"
            fi
        done
    fi

    local warnfail=0
    for i in "${!REPORT_STATUSES[@]}"; do
        case "${REPORT_STATUSES[$i]}" in
            WARN|FAILED) warnfail=1 ;;
        esac
    done
    if [[ "$warnfail" -eq 1 ]]; then
        printf '\n%s=== Warnings / Failures ===%s\n' "${red}${bold}" "$reset"
        for i in "${!REPORT_IDS[@]}"; do
            case "${REPORT_STATUSES[$i]}" in
                WARN|FAILED)
                    printf -- '- %s [%s%s%s]: %s\n' \
                        "${REPORT_IDS[$i]}" \
                        "$(setup_color "$(setup_status_color "${REPORT_STATUSES[$i]}")")" \
                        "${REPORT_STATUSES[$i]}" "$reset" "${REPORT_DETAILS[$i]}"
                    ;;
            esac
        done
    fi
    printf '\n%s=== Next steps ===%s\n' "${cyan}${bold}" "$reset"
    if [[ "${SETUP_CHECK_ONLY:-0}" == "1" ]]; then
        printf -- '- Check-only mode: no changes were made. Run ./setup.sh to apply.\n'
    else
        printf -- '- Reload shell env: source ~/.config/setup/env.sh\n'
    fi
    if [[ "$pending" -eq 1 ]]; then
        printf -- '- Complete pending manual actions above, then re-run ./setup.sh\n'
    fi
    if [[ -n "${SETUP_LOG_FILE:-}" ]]; then
        printf -- '- Log: %s\n' "$SETUP_LOG_FILE"
    fi
    if [[ -n "${SETUP_REPORT_WRITTEN_PATH:-}" ]]; then
        printf -- '- Report: %s\n' "$SETUP_REPORT_WRITTEN_PATH"
    fi
}
report_pending_count() {
    local i count=0
    for i in "${!REPORT_STATUSES[@]}"; do
        if [[ "${REPORT_STATUSES[$i]}" == "NEEDS_USER_ACTION" ]]; then
            count=$((count + 1))
        fi
    done
    printf '%s' "$count"
}

_json_escape() {
    local s="$1"
    s="${s//\\/\\\\}"
    s="${s//\"/\\\"}"
    s="${s//$'\n'/\\n}"
    s="${s//$'\r'/\\r}"
    s="${s//$'\t'/\\t}"
    printf '%s' "$s"
}

# report_json_write <path|->; writes stable JSON schema v1. Refuses file writes
# in dry-run mode (stdout '-' is allowed).
report_json_write() {
    local path="$1"
    if [[ "${SETUP_DRY_RUN:-0}" == "1" && "$path" != "-" ]]; then
        setup_log_error "report_json_write refuses to write a file in dry-run mode"
        return 1
    fi

    local -A counts=()
    local s i
    for s in "${REPORT_KNOWN_STATUSES[@]}"; do counts["$s"]=0; done
    for i in "${!REPORT_STATUSES[@]}"; do
        s="${REPORT_STATUSES[$i]}"
        counts["$s"]=$(( ${counts["$s"]:-0} + 1 ))
    done

    local out
    out="$( {
        printf '{"schema_version":1,"mode":"%s","dry_run":%s,"check_only":%s,"status_counts":{' \
            "$(_json_escape "${SETUP_MODE:-ensure}")" \
            "$([[ "${SETUP_DRY_RUN:-0}" == "1" ]] && echo true || echo false)" \
            "$([[ "${SETUP_CHECK_ONLY:-0}" == "1" ]] && echo true || echo false)"
        local first=1
        for s in "${REPORT_KNOWN_STATUSES[@]}"; do
            [[ "$first" == "1" ]] || printf ','
            first=0
            printf '"%s":%s' "$s" "${counts[$s]}"
        done
        printf '},"tasks":['
        first=1
        for i in "${!REPORT_IDS[@]}"; do
            [[ "$first" == "1" ]] || printf ','
            first=0
            printf '{"id":"%s","group":"%s","status":"%s","required":%s,"detail":"%s"}' \
                "$(_json_escape "${REPORT_IDS[$i]}")" \
                "$(_json_escape "${REPORT_GROUPS[$i]}")" \
                "$(_json_escape "${REPORT_STATUSES[$i]}")" \
                "$([[ "${REPORT_REQUIRED[$i]}" == "1" ]] && echo true || echo false)" \
                "$(_json_escape "${REPORT_DETAILS[$i]}")"
        done
        printf '],"pending_actions":['
        first=1
        for i in "${!REPORT_IDS[@]}"; do
            if [[ "${REPORT_STATUSES[$i]}" == "NEEDS_USER_ACTION" ]]; then
                [[ "$first" == "1" ]] || printf ','
                first=0
                printf '{"id":"%s","detail":"%s"}' \
                    "$(_json_escape "${REPORT_IDS[$i]}")" \
                    "$(_json_escape "${REPORT_DETAILS[$i]}")"
            fi
        done
        printf '],"duration_seconds":%s,"suggested_exit_code":%s,"log_file":"%s","report_path":"%s","pending_manual_actions":%s,"mirrors":[' \
            "${SETUP_DURATION_SECONDS:-0}" "${SETUP_EXIT_CODE:-0}" \
            "$(_json_escape "${SETUP_LOG_FILE:-}")" \
            "$(_json_escape "${SETUP_REPORT_WRITTEN_PATH:-}")" \
            "$( [[ "$(report_pending_count)" -gt 0 ]] && echo true || echo false )"
        first=1
        local component value compliant entry
        for entry in "${REPORT_MIRRORS[@]}"; do
            IFS=$'\t' read -r component value compliant <<< "$entry"
            [[ "$first" == "1" ]] || printf ','
            first=0
            printf '{"component":"%s","value":"%s","compliant":%s}' \
                "$(_json_escape "$component")" "$(_json_escape "$value")" \
                "$([[ "$compliant" == "1" ]] && echo true || echo false)"
        done
        printf '],"tools":['
        first=1
        local name version status path provider entry
        for entry in "${REPORT_TOOLS[@]}"; do
            IFS=$'\t' read -r name version status path provider <<< "$entry"
            [[ "$first" == "1" ]] || printf ','
            first=0
            printf '{"name":"%s","version":"%s","status":"%s","path":"%s","provider":"%s"}' \
                "$(_json_escape "$name")" "$(_json_escape "$version")" \
                "$(_json_escape "$status")" "$(_json_escape "$path")" \
                "$(_json_escape "$provider")"
        done
        printf ']}'
    } )"

    if [[ "$path" == "-" ]]; then
        printf '%s\n' "$out"
    else
        mkdir -p "$(dirname "$path")" || return 1
        printf '%s\n' "$out" > "$path"
    fi
}

report_exit_code() {
    local i
    local has_pending=0 has_failed=0 has_warn=0
    for i in "${!REPORT_IDS[@]}"; do
        local status="${REPORT_STATUSES[$i]}"
        local required="${REPORT_REQUIRED[$i]}"
        if [[ "$required" == "1" ]]; then
            case "$status" in
                FAILED) has_failed=1 ;;
                NEEDS_USER_ACTION) has_pending=1 ;;
            esac
        else
            case "$status" in
                WARN|FAILED) has_warn=1 ;;
            esac
        fi
    done
    if [[ "$has_failed" -eq 1 ]]; then
        return 1
    fi
    if [[ "$has_pending" -eq 1 ]]; then
        return 3
    fi
    if [[ "${SETUP_STRICT:-0}" == "1" && "$has_warn" -eq 1 ]]; then
        return 1
    fi
    return 0
}
