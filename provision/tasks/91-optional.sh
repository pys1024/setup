#!/usr/bin/env bash
# Optional groups: desktop (Ghostty), agent-cli (OpenCode/Codex/ccusage/notify), python-extras (uv/ipython/pudb).
# shellcheck shell=bash

_optional_rows() {
    local wanted_group="$1" manifest id group default required prefs selector verify_cmd wsl desktop note
    manifest="$(_tools_manifest_path)"
    [[ -r "$manifest" ]] || return 1
    while IFS=$'\t' read -r id group default required prefs selector verify_cmd wsl desktop note; do
        [[ -z "$id" || "$id" == \#* ]] && continue
        [[ "$group" == "$wanted_group" ]] || continue
        printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
            "$id" "${group:-}" "${default:-0}" "${required:-0}" "${prefs:-}" \
            "${selector:-$id}" "${verify_cmd:-$id}" "${wsl:-ok}" "${desktop:-ok}" "${note:-}"
    done < "$manifest"
}

task_desktop_check() {
    if [[ "${IS_WSL:-0}" == "1" ]]; then
        TASK_DETAIL="Ghostty skipped on WSL (install on Ubuntu desktop only)"
        return 2
    fi
    if [[ "${IS_DESKTOP:-0}" != "1" ]]; then
        TASK_DETAIL="Ghostty skipped in headless/non-desktop environment"
        return 2
    fi
    if command_exists ghostty; then
        TASK_DETAIL="Ghostty is already installed"
        return 0
    fi
    TASK_DETAIL="Ghostty is not installed"
    return 1
}

task_desktop_apply() {
    if [[ "${IS_WSL:-0}" == "1" || "${IS_DESKTOP:-0}" != "1" ]]; then
        TASK_DETAIL="Ghostty is desktop-only (skipped on WSL/headless)"
        return 2
    fi
    if command_exists ghostty; then
        TASK_RESULT_STATUS="OK"
        TASK_DETAIL="Ghostty already installed"
        return 0
    fi
    local url installer rc=0
    url="${SETUP_GHOSTTY_INSTALL_URL:-https://raw.githubusercontent.com/mkasberg/ghostty-ubuntu/HEAD/install.sh}"
    setup_log_info "Downloading and installing Ghostty..."
    installer="$(setup_curl_fetch "$url")" || {
        TASK_DETAIL="failed to download Ghostty installer: $url (fix network/proxy and re-run)"
        return 3
    }
    setup_run_network env GIT_CONFIG_GLOBAL=/dev/null /bin/bash -c "$installer" || rc=$?
    if [[ "$rc" -ne 0 ]]; then
        TASK_DETAIL="Ghostty installer failed (exit $rc)"
        return 1
    fi
    TASK_RESULT_STATUS="CONFIGURED"
    TASK_DETAIL="Ghostty installed via mkasberg/ghostty-ubuntu"
    return 0
}

task_agent_cli_check() {
    local id group default required prefs selector verify_cmd wsl desktop note
    local -a missing=()
    while IFS=$'\t' read -r id group default required prefs selector verify_cmd wsl desktop note; do
        if [[ "$id" == "notify-send-wsl" && "${IS_WSL:-0}" != "1" ]]; then
            report_add_tool "$id" "-" "skipped" "-" "npm"
            continue
        fi
        if command_exists "$verify_cmd"; then
            report_add_tool "$id" "-" "ready" "$(setup_command_path "$verify_cmd" 2>/dev/null || echo "-")" "npm"
        else
            report_add_tool "$id" "-" "missing" "-" "npm"
            missing+=("$id")
        fi
    done < <(_optional_rows agent-cli)
    if [[ "${#missing[@]}" -gt 0 ]]; then
        TASK_DETAIL="optional agent CLI tools missing: ${missing[*]}"
        return 1
    fi
    TASK_DETAIL="optional agent CLI tools ready"
    return 0
}

task_agent_cli_apply() {
    local id group default required prefs selector verify_cmd wsl desktop note rc=0
    local -a failed=()
    while IFS=$'\t' read -r id group default required prefs selector verify_cmd wsl desktop note; do
        if [[ "$id" == "notify-send-wsl" && "${IS_WSL:-0}" != "1" ]]; then
            report_add_tool "$id" "-" "skipped" "-" "npm"
            continue
        fi
        if command_exists "$verify_cmd"; then
            report_add_tool "$id" "-" "ready" "$(setup_command_path "$verify_cmd" 2>/dev/null || echo "-")" "npm"
            continue
        fi
        if command_exists npm; then
            setup_log_info "Installing optional agent CLI: $id ($selector)..."
            if setup_run_network npm install -g "$selector" >/dev/null 2>&1; then
                report_add_tool "$id" "-" "ready" "$(setup_command_path "$verify_cmd" 2>/dev/null || echo "-")" "npm"
            else
                report_add_tool "$id" "-" "failed" "-" "npm"
                failed+=("$id")
            fi
        else
            report_add_tool "$id" "-" "failed" "-" "npm"
            failed+=("$id")
        fi
    done < <(_optional_rows agent-cli)
    if [[ "${#failed[@]}" -gt 0 ]]; then
        TASK_DETAIL="agent-cli install failed: ${failed[*]}"
        return 1
    fi
    TASK_RESULT_STATUS="CONFIGURED"
    TASK_DETAIL="optional agent CLI tools verified/installed"
    return 0
}

task_python_extras_check() {
    local id group default required prefs selector verify_cmd wsl desktop note
    local -a missing=()
    while IFS=$'\t' read -r id group default required prefs selector verify_cmd wsl desktop note; do
        if command_exists "$verify_cmd"; then
            report_add_tool "$id" "-" "ready" "$(setup_command_path "$verify_cmd" 2>/dev/null || echo "-")" "python-extras"
        else
            report_add_tool "$id" "-" "missing" "-" "python-extras"
            missing+=("$id")
        fi
    done < <(_optional_rows python-extras)
    if [[ "${#missing[@]}" -gt 0 ]]; then
        TASK_DETAIL="optional Python tools missing: ${missing[*]}"
        return 1
    fi
    TASK_DETAIL="optional Python tools ready"
    return 0
}

_optional_install_uv() {
    if command_exists uv; then
        return 0
    fi
    if command_exists brew && _brew_formula_available uv; then
        setup_run_network env GIT_CONFIG_GLOBAL=/dev/null HOMEBREW_NO_AUTO_UPDATE=1 brew install uv && return 0
    fi
    local url installer
    setup_log_info "Installing uv (Python package manager)..."
    url="${SETUP_UV_INSTALL_URL:-https://astral.sh/uv/install.sh}"
    installer="$(setup_curl_fetch "$url")" || return 1
    setup_run_network env GIT_CONFIG_GLOBAL=/dev/null /bin/sh -c "$installer" || return 1
    export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"
    command_exists uv
}

task_python_extras_apply() {
    local id group default required prefs selector verify_cmd wsl desktop note
    local -a failed=()
    local -A missing=()
    while IFS=$'\t' read -r id group default required prefs selector verify_cmd wsl desktop note; do
        command_exists "$verify_cmd" || missing["$id"]=1
    done < <(_optional_rows python-extras)

    if [[ -n "${missing[uv]+x}" ]]; then
        if ! _optional_install_uv; then
            failed+=("uv")
        fi
    fi
    if [[ -n "${missing[ipython]+x}" || -n "${missing[pudb]+x}" ]]; then
        local tool
        for tool in ipython pudb; do
            [[ -n "${missing[$tool]+x}" ]] || continue
            if command_exists uv; then
                setup_log_info "Installing Python tool: $tool (uv tool)..."
                if ! setup_run_network uv tool install "$tool" >/dev/null 2>&1; then
                    failed+=("$tool")
                fi
            elif command_exists pip3; then
                setup_log_info "Installing Python tool: $tool (pip --user)..."
                if ! setup_run_network pip3 install --user "$tool" >/dev/null 2>&1; then
                    failed+=("$tool")
                fi
            else
                failed+=("$tool")
            fi
        done
    fi

    while IFS=$'\t' read -r id group default required prefs selector verify_cmd wsl desktop note; do
        if command_exists "$verify_cmd"; then
            report_add_tool "$id" "-" "ready" "$(setup_command_path "$verify_cmd" 2>/dev/null || echo "-")" "python-extras"
        else
            report_add_tool "$id" "-" "missing" "-" "python-extras"
        fi
    done < <(_optional_rows python-extras)
    if [[ "${#failed[@]}" -gt 0 ]]; then
        TASK_DETAIL="python-extras install failed: ${failed[*]}"
        return 1
    fi
    TASK_RESULT_STATUS="CONFIGURED"
    TASK_DETAIL="optional Python tools verified/installed"
    return 0
}

task_register desktop desktop 0 "system,shell" "Install Ghostty (Ubuntu desktop only; skipped on WSL)" 0
task_register agent-cli agent-cli 0 "node,shell" "Install optional agent CLIs (OpenCode/Codex/ccusage/notify)" 0
task_register python-extras python-extras 0 "python,shell" "Install optional Python tools (uv/ipython/pudb)" 0
