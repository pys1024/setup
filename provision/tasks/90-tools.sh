#!/usr/bin/env bash
# CLI tools installation with provider preference and deduplication.
# shellcheck shell=bash

_tools_cli_rows() {
    local manifest id group default required prefs selector verify_cmd wsl desktop note
    manifest="$(_tools_manifest_path)"
    [[ -r "$manifest" ]] || return 1
    while IFS=$'\t' read -r id group default required prefs selector verify_cmd wsl desktop note; do
        [[ -z "$id" || "$id" == \#* ]] && continue
        [[ "${group:-}" == "cli" && "${default:-1}" == "1" ]] || continue
        printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
            "$id" "${group:-}" "${default:-1}" "${required:-1}" "${prefs:-}" \
            "${selector:-$id}" "${verify_cmd:-$id}" "${wsl:-ok}" "${desktop:-ok}"
    done < "$manifest"
}

_tool_current_state() {
    local id="$1" pd rc=0 provider path rest version
    pd="$(provider_detect "$id")" || rc=$?
    provider="${pd%%$'\t'*}"
    rest="${pd#*$'\t'}"
    path="${rest%%$'\t'*}"
    version="${rest##*$'\t'}"
    TOOL_STATE_PROVIDER="$provider"
    TOOL_STATE_PATH="$path"
    TOOL_STATE_VERSION="${version:--}"
    if [[ "$path" != "-" ]]; then
        TOOL_STATE_STATUS="ready"
        return 0
    fi
    TOOL_STATE_STATUS="missing"
    return 1
}

_tool_skip_for_env() {
    local wsl="$1" desktop="$2"
    if [[ "$wsl" == "skip" && "${IS_WSL:-0}" == "1" ]]; then
        return 0
    fi
    if [[ "$desktop" == "skip" && "${IS_DESKTOP:-0}" != "1" ]]; then
        return 0
    fi
    return 1
}

task_cli_check() {
    local id group default required prefs selector verify_cmd wsl desktop
    local -a missing=()
    while IFS=$'\t' read -r id group default required prefs selector verify_cmd wsl desktop; do
        if _tool_skip_for_env "$wsl" "$desktop"; then
            report_add_tool "$id" "-" "skipped" "-" "-"
            continue
        fi
        if _tool_current_state "$id"; then
            report_add_tool "$id" "$TOOL_STATE_VERSION" "ready" "$TOOL_STATE_PATH" "$TOOL_STATE_PROVIDER"
        else
            report_add_tool "$id" "-" "missing" "-" "none"
            missing+=("$id")
        fi
    done < <(_tools_cli_rows)
    if [[ "${#missing[@]}" -gt 0 ]]; then
        TASK_DETAIL="missing CLI tools: ${missing[*]}"
        return 1
    fi
    TASK_DETAIL="all CLI tools are available"
    return 0
}

task_cli_apply() {
    local id group default required prefs selector verify_cmd wsl desktop
    local -a brew_pkgs=() apt_pkgs=() cargo_crates=() failed=()
    local -A queued=()

    while IFS=$'\t' read -r id group default required prefs selector verify_cmd wsl desktop; do
        if _tool_skip_for_env "$wsl" "$desktop"; then
            report_add_tool "$id" "-" "skipped" "-" "-"
            continue
        fi
        if _tool_current_state "$id"; then
            report_add_tool "$id" "$TOOL_STATE_VERSION" "ready" "$TOOL_STATE_PATH" "$TOOL_STATE_PROVIDER"
            continue
        fi

        local chosen="" crate="" pref
        local -a pref_list=()
        IFS=',' read -ra pref_list <<< "$prefs"
        for pref in "${pref_list[@]}"; do
            pref="${pref// /}"
            case "$pref" in
                brew)
                    if _brew_formula_available "$selector"; then
                        chosen="brew"
                        break
                    fi
                    ;;
                apt)
                    local apt_pkg
                    apt_pkg="$(_tool_apt_package "$id")"
                    if command_exists aptitude && _apt_package_available "$apt_pkg"; then
                        chosen="apt"
                        break
                    fi
                    ;;
                cargo)
                    if command_exists cargo && _cargo_crate_for_binary "$verify_cmd"; then
                        chosen="cargo"
                        crate="$CARGO_TOOL_CRATE"
                        break
                    fi
                    ;;
            esac
        done
        if [[ -z "$chosen" ]]; then
            failed+=("$id")
            report_add_tool "$id" "-" "failed" "-" "none"
            continue
        fi
        case "$chosen" in
            brew)
                if [[ -z "${queued[brew:$selector]+x}" ]]; then
                    queued["brew:$selector"]=1
                    brew_pkgs+=("$selector")
                fi
                ;;
            apt)
                local apt_pkg
                apt_pkg="$(_tool_apt_package "$id")"
                if [[ -z "${queued[apt:$apt_pkg]+x}" ]]; then
                    queued["apt:$apt_pkg"]=1
                    apt_pkgs+=("$apt_pkg")
                fi
                ;;
            cargo)
                if [[ -z "${queued[cargo:$crate]+x}" ]]; then
                    queued["cargo:$crate"]=1
                    cargo_crates+=("$crate")
                fi
                ;;
        esac
    done < <(_tools_cli_rows)

    local failed_install=0
    if [[ "${#brew_pkgs[@]}" -gt 0 ]]; then
        brew_install_missing "${brew_pkgs[@]}" || failed_install=1
    fi
    if [[ "${#apt_pkgs[@]}" -gt 0 ]]; then
        aptitude_install_missing "${apt_pkgs[@]}" || failed_install=1
    fi
    if [[ "${#cargo_crates[@]}" -gt 0 ]]; then
        cargo_install_missing "${cargo_crates[@]}" || failed_install=1
    fi

    local -a still_missing=()
    while IFS=$'\t' read -r id group default required prefs selector verify_cmd wsl desktop; do
        if _tool_skip_for_env "$wsl" "$desktop"; then
            report_add_tool "$id" "-" "skipped" "-" "-"
            continue
        fi
        if _tool_current_state "$id"; then
            report_add_tool "$id" "$TOOL_STATE_VERSION" "ready" "$TOOL_STATE_PATH" "$TOOL_STATE_PROVIDER"
        else
            report_add_tool "$id" "-" "missing" "-" "none"
            still_missing+=("$id")
        fi
    done < <(_tools_cli_rows)

    if [[ "$failed_install" -ne 0 || "${#failed[@]}" -gt 0 || "${#still_missing[@]}" -gt 0 ]]; then
        local msg=""
        [[ "${#failed[@]}" -gt 0 ]] && msg+="no provider available: ${failed[*]}; "
        [[ "${#still_missing[@]}" -gt 0 ]] && msg+="still missing: ${still_missing[*]}; "
        [[ "$failed_install" -ne 0 ]] && msg+="provider install failed; "
        TASK_DETAIL="${msg%; }"
        return 1
    fi
    TASK_RESULT_STATUS="CONFIGURED"
    TASK_DETAIL="CLI tools installed/verified"
    return 0
}

task_register cli cli 1 "brew,dotfiles,shell,rust" "Install CLI tools with provider priority (brew > apt/cargo)" 1
