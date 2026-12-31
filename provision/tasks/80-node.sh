#!/usr/bin/env bash
# Node.js via nvm (node/npm/nvm), no apt/brew node installation.
# shellcheck shell=bash

_node_nvm_dir() {
    printf '%s' "${NVM_DIR:-$HOME/.nvm}"
}

_node_glibc_version() {
    local version=""
    if command_exists getconf; then
        version="$(getconf GNU_LIBC_VERSION 2>/dev/null | awk 'NR == 1 { print $2 }' || true)"
    fi
    if [[ -z "$version" ]] && command_exists ldd; then
        version="$(ldd --version 2>/dev/null | awk 'NR == 1 { print $NF }' || true)"
    fi
    printf '%s' "$version"
}

_node_desired_version() {
    local spec="${SETUP_NODE_VERSION:-}" glibc
    if [[ -n "$spec" ]]; then
        printf '%s' "$spec"
        return 0
    fi
    glibc="$(_node_glibc_version)"
    if [[ -n "$glibc" ]] && ! version_ge "$glibc" "2.28"; then
        printf '16'
    else
        printf 'lts'
    fi
}

_node_available() {
    local nvm_dir
    nvm_dir="$(_node_nvm_dir)"
    if command_exists node && command_exists npm; then
        return 0
    fi
    local nodebin
    local -a bins=("$nvm_dir"/versions/node/*/bin)
    for nodebin in "${bins[@]}"; do
        if [[ -x "$nodebin/node" && -x "$nodebin/npm" ]]; then
            return 0
        fi
    done
    return 1
}

_node_install_nvm() {
    local nvm_dir url installer
    nvm_dir="$(_node_nvm_dir)"
    url="${NVM_INSTALL_URL:-https://raw.githubusercontent.com/nvm-sh/nvm/v0.40.3/install.sh}"
    setup_log_info "Downloading and installing nvm: $url"
    installer="$(setup_curl_fetch "$url")" || return 1
    setup_run_network env NVM_DIR="$nvm_dir" PROFILE=/dev/null GIT_CONFIG_GLOBAL=/dev/null /bin/bash -c "$installer" || return 1
    [[ -f "$nvm_dir/nvm.sh" ]]
}

_node_export_path() {
    local nodebin="${NVM_BIN:-}"
    if [[ -n "$nodebin" && -x "${nodebin%/}/node" && -x "${nodebin%/}/npm" ]]; then
        export PATH="${nodebin%/}:${PATH:-}"
        return 0
    fi
    if command_exists node && command_exists npm; then
        return 0
    fi
    if nodebin="$(setup_node_active_bin)"; then
        export PATH="$nodebin:${PATH:-}"
        return 0
    fi
    if command_exists node; then
        export PATH="$(dirname "$(setup_command_path node)"):$PATH"
        return 0
    fi
    return 1
}

_node_run_nvm() {
    local nvm_dir
    nvm_dir="$(_node_nvm_dir)"
    setup_run_network env NVM_DIR="$nvm_dir" \
        NVM_NODEJS_ORG_MIRROR="https://npmmirror.com/mirrors/node/" \
        GIT_CONFIG_GLOBAL=/dev/null \
        /bin/bash -c 'source "$NVM_DIR/nvm.sh"; nvm "$@"' _ "$@"
}

task_node_check() {
    local nvm_dir version_spec
    nvm_dir="$(_node_nvm_dir)"
    version_spec="$(_node_desired_version)"
    if [[ ! -f "$nvm_dir/nvm.sh" ]]; then
        TASK_DETAIL="nvm is not installed ($nvm_dir/nvm.sh missing)"
        return 1
    fi
    if ! _node_available; then
        TASK_DETAIL="node/npm are not installed via nvm"
        return 1
    fi
    if [[ "${SETUP_MODE:-ensure}" == "update" ]]; then
        TASK_DETAIL="node: nvm install ${version_spec/lts/--lts} update planned"
        return 4
    fi
    TASK_DETAIL="Node.js/npm already available via nvm"
    return 0
}

task_node_apply() {
    local nvm_dir changed=0 version_spec install_arg alias_target label previous_version="" current_version=""
    nvm_dir="$(_node_nvm_dir)"
    version_spec="$(_node_desired_version)"
    if [[ "$version_spec" == "lts" ]]; then
        install_arg="--lts"
        alias_target="lts/*"
        label="LTS"
    else
        install_arg="$version_spec"
        alias_target="$version_spec"
        label="$version_spec"
    fi
    if [[ ! -f "$nvm_dir/nvm.sh" ]]; then
        _node_install_nvm || {
            TASK_DETAIL="failed to fetch/run nvm installer; fix network/proxy and re-run (or configure proxy group)"
            return 3
        }
        changed=1
    fi
    if ! _node_available || [[ "${SETUP_MODE:-ensure}" == "update" ]]; then
        if [[ "${SETUP_MODE:-ensure}" == "update" ]]; then
            setup_log_info "Updating Node.js $label via nvm (npmmirror)..."
        else
            setup_log_info "Installing Node.js $label via nvm (npmmirror)..."
        fi
        if [[ "$version_spec" == "16" && -z "${SETUP_NODE_VERSION:-}" ]]; then
            setup_log_warn "glibc $(_node_glibc_version) cannot run official Node.js >= 18; installing Node.js 16 (set SETUP_NODE_VERSION to override)"
        fi
        previous_version="$(setup_nvm_default_version || true)"
        _node_run_nvm install "$install_arg" || {
            TASK_DETAIL="nvm install $install_arg failed"
            return 1
        }
        _node_run_nvm alias default "$alias_target" || {
            TASK_DETAIL="nvm alias default failed"
            return 1
        }
        current_version="$(setup_nvm_default_version || true)"
        if [[ -n "$previous_version" && -n "$current_version" && "$previous_version" != "$current_version" ]]; then
            setup_log_info "Reinstalling global npm packages from $previous_version to $current_version via nvm..."
            _node_run_nvm reinstall-packages "$previous_version" || {
                TASK_DETAIL="nvm reinstall-packages $previous_version failed"
                return 1
            }
        fi
        if [[ -n "$current_version" && -x "$nvm_dir/versions/node/$current_version/bin/node" ]]; then
            export NVM_BIN="$nvm_dir/versions/node/$current_version/bin"
            export PATH="$NVM_BIN:${PATH:-}"
        fi
        changed=1
    fi
    _node_export_path || true
    if ! _node_available; then
        TASK_DETAIL="node/npm still not available after nvm install"
        return 1
    fi
    if [[ "${SETUP_MODE:-ensure}" == "update" ]]; then
        TASK_RESULT_STATUS="UPDATED"
        TASK_DETAIL="Node.js updated via nvm ($install_arg)"
    elif [[ "$changed" == "1" ]]; then
        TASK_RESULT_STATUS="CONFIGURED"
        TASK_DETAIL="nvm/Node.js installed via npmmirror"
    else
        TASK_RESULT_STATUS="OK"
        TASK_DETAIL="Node.js already available; no switch performed"
    fi
    return 0
}

task_node_verify() {
    local nvm_dir
    nvm_dir="$(_node_nvm_dir)"
    if [[ -f "$nvm_dir/nvm.sh" ]] && _node_available; then
        return 0
    fi
    TASK_DETAIL="node/npm/nvm verification failed"
    return 1
}

task_register node node 1 "system,mirrors,shell" "Install nvm + Node.js LTS/16 + npm with npmmirror" 1
