#!/usr/bin/env bash
set -euo pipefail

SETUP_REPO_ROOT="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
export SETUP_REPO_ROOT

source "$SETUP_REPO_ROOT/provision/lib/common.sh"
source "$SETUP_REPO_ROOT/provision/lib/platform.sh"
source "$SETUP_REPO_ROOT/provision/lib/cli.sh"
source "$SETUP_REPO_ROOT/provision/lib/task.sh"
source "$SETUP_REPO_ROOT/provision/lib/report.sh"
source "$SETUP_REPO_ROOT/provision/lib/pkg.sh"
source "$SETUP_REPO_ROOT/provision/lib/mirror.sh"

if [[ -d "$SETUP_REPO_ROOT/provision/tasks" ]]; then
    for task_file in "$SETUP_REPO_ROOT"/provision/tasks/*.sh; do
        [[ -r "$task_file" ]] && source "$task_file"
    done
fi

setup_cleanup() {
    if declare -F setup_ui_cleanup >/dev/null 2>&1; then setup_ui_cleanup; fi
    if declare -F setup_sudo_keepalive_stop >/dev/null 2>&1; then setup_sudo_keepalive_stop; fi
    if declare -F _task_timer_stop >/dev/null 2>&1; then _task_timer_stop; fi
}

setup_main() {
    local raw_args="$*"
    setup_parse_args "$@" || return $?

    if [[ "${SETUP_SHOW_HELP:-0}" == "1" ]]; then
        setup_usage
        return 0
    fi

    SETUP_START_EPOCH="$(date +%s)"
    export SETUP_START_EPOCH

    if [[ -r "$SETUP_CONFIG_DIR/env.sh" ]]; then
        # shellcheck disable=SC1091
        source "$SETUP_CONFIG_DIR/env.sh" || true
    fi
    setup_activate_toolchains

    platform_detect
    platform_require_supported || return 2

    if [[ "${SETUP_LIST_GROUPS:-0}" == "1" ]]; then
        local id group
        local -A seen=()
        for id in "${TASK_IDS[@]}"; do
            group="${TASK_GROUP[$id]:-}"
            [[ -n "$group" ]] || continue
            if [[ -z "${seen[$group]+x}" ]]; then
                seen["$group"]=1
                local mode="optional" default_flag=0 any_default=0
                local t
                for t in "${TASK_IDS[@]}"; do
                    if [[ "${TASK_GROUP[$t]:-}" == "$group" && "${TASK_DEFAULT[$t]:-1}" == "1" ]]; then
                        any_default=1
                    fi
                done
                [[ "$any_default" == "1" ]] && mode="default"
                printf '%-16s mode=%-8s default=%s\n' "$group" "$mode" "$any_default"
            fi
        done
        return 0
    fi
    if [[ "${SETUP_LIST_TOOLS:-0}" == "1" ]]; then
        local manifest="$SETUP_REPO_ROOT/provision/manifests/tools.tsv"
        if [[ -r "$manifest" ]]; then
            local id group default required prefs selector verify_cmd wsl desktop note
            while IFS=$'\t' read -r id group default required prefs selector verify_cmd wsl desktop note; do
                [[ -z "$id" || "$id" == \#* ]] && continue
                printf '%-18s group=%-14s default=%s required=%s providers=%s selector=%s verify=%s\n' \
                    "$id" "$group" "$default" "$required" "$prefs" "$selector" "$verify_cmd"
            done < "$manifest"
        else
            printf 'No tool manifest: %s\n' "$manifest"
        fi
        return 0
    fi
    if [[ "${SETUP_LIST_SKILLS:-0}" == "1" ]]; then
        local manifest="$SETUP_REPO_ROOT/provision/manifests/skills.tsv"
        if [[ -r "$manifest" ]]; then
            local id scope source default required description
            while IFS=$'\t' read -r id scope source default required description; do
                [[ -z "$id" || "$id" == \#* ]] && continue
                printf '%-18s scope=%-10s default=%s required=%s source=%s desc=%s\n' \
                    "$id" "$scope" "$default" "$required" "$source" "$description"
            done < "$manifest"
        else
            printf 'No skills manifest: %s\n' "$manifest"
        fi
        return 0
    fi

    local run_start="$SETUP_START_EPOCH"
    local run_ts="$(date +%Y%m%d-%H%M%S)"
    if [[ "${SETUP_DRY_RUN:-0}" != "1" ]]; then
        mkdir -p "$SETUP_STATE_DIR/logs" "$SETUP_STATE_DIR/reports" 2>/dev/null || true
        SETUP_LOG_FILE="$SETUP_STATE_DIR/logs/${run_ts}.log"
        export SETUP_LOG_FILE
        : > "$SETUP_LOG_FILE" 2>/dev/null || true
    else
        SETUP_LOG_FILE=""
        export SETUP_LOG_FILE
    fi

    setup_ui_init
    trap 'setup_cleanup' EXIT
    _setup_log_raw "START" "args=${raw_args:-<none>} cwd=$PWD user=$(id -un 2>/dev/null || echo "${USER:-unknown}") host=$(hostname 2>/dev/null || echo unknown) pid=$$"
    setup_log_info "Starting provisioning: mode=${SETUP_MODE} mirror=${SETUP_MIRROR} only=${SETUP_ONLY:-<default>} skip=${SETUP_SKIP:-<none>}"
    setup_network_refresh
    if [[ -n "${SETUP_NET_PROXY_URL:-}" ]]; then
        setup_log_info "Network: configured proxy source=${SETUP_NET_PROXY_SOURCE:-unknown}; direct fallback enabled (SETUP_NETWORK_RETRY_DIRECT=${SETUP_NETWORK_RETRY_DIRECT:-1})"
    else
        setup_log_info "Network: direct (no configured proxy)"
    fi
    setup_ui_render

    setup_sudo_prime

    report_init
    if ! task_run_selected; then
        _setup_log_raw "END" "exit_code=2 elapsed=$(setup_elapsed_hms) ($(setup_elapsed_seconds)s)"
        if [[ -n "${SETUP_LOG_FILE:-}" ]]; then
            cp -f "$SETUP_LOG_FILE" "$SETUP_STATE_DIR/logs/latest.log" 2>/dev/null || true
        fi
        setup_cleanup
        return 2
    fi

    SETUP_DURATION_SECONDS=$(( $(date +%s) - run_start ))
    export SETUP_DURATION_SECONDS
    local rc=0
    report_exit_code || rc=$?
    SETUP_EXIT_CODE="$rc"
    export SETUP_EXIT_CODE

    if [[ "${SETUP_DRY_RUN:-0}" == "1" ]]; then
        setup_ui_cleanup
        setup_print_divider "${COLUMNS:-80}"
        report_print
        if [[ "${SETUP_REPORT_JSON:-}" == "-" ]]; then
            report_json_write -
        fi
        setup_cleanup
        return 0
    fi

    local report_path latest_path=""
    if [[ -n "${SETUP_REPORT_JSON:-}" ]]; then
        report_path="$SETUP_REPORT_JSON"
    else
        report_path="$SETUP_STATE_DIR/reports/${run_ts}.txt"
        latest_path="$SETUP_STATE_DIR/reports/latest.txt"
    fi
    SETUP_REPORT_WRITTEN_PATH="$report_path"
    export SETUP_REPORT_WRITTEN_PATH
    mkdir -p "$(dirname "$report_path")" 2>/dev/null || true
    if [[ -n "${SETUP_REPORT_JSON:-}" ]]; then
        report_json_write "$report_path" || { setup_cleanup; return 1; }
    else
        SETUP_REPORT_PLAIN=1 report_print > "$report_path" || { setup_cleanup; return 1; }
        cp -f "$report_path" "$latest_path" 2>/dev/null || true
        rm -f "$SETUP_STATE_DIR/reports/latest.json" 2>/dev/null || true
    fi

    setup_ui_cleanup
    setup_print_divider "${COLUMNS:-80}"
    report_print
    if [[ -n "${SETUP_LOG_FILE:-}" ]]; then
        SETUP_REPORT_PLAIN=1 report_print >> "$SETUP_LOG_FILE"
        _setup_log_raw "END" "exit_code=$rc elapsed=$(setup_elapsed_hms) ($(setup_elapsed_seconds)s) report=${SETUP_REPORT_WRITTEN_PATH:-none}"
        cp -f "$SETUP_LOG_FILE" "$SETUP_STATE_DIR/logs/latest.log" 2>/dev/null || true
    fi
    setup_cleanup
    return "$rc"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    setup_main "$@"
fi
