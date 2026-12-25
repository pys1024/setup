#!/usr/bin/env bash
# Rust toolchain via rustup (rsproxy).
# shellcheck shell=bash

_rust_cargo_home() {
    printf '%s' "${CARGO_HOME:-$HOME/.cargo}"
}

_rust_installed() {
    local home
    home="$(_rust_cargo_home)"
    [[ -x "$home/bin/rustup" && -x "$home/bin/rustc" && -x "$home/bin/cargo" ]]
}

_rust_install() {
    local home url installer dist update_root
    home="$(_rust_cargo_home)"
    if declare -F mirror_rustup_dist_server >/dev/null 2>&1; then
        dist="$(mirror_rustup_dist_server)"
        update_root="$(mirror_rustup_update_root)"
    else
        dist="https://rsproxy.cn"
        update_root="https://rsproxy.cn/rustup"
    fi
    url="${RUSTUP_INIT_URL:-${dist}/rustup-init.sh}"
    setup_log_info "Downloading and installing Rust toolchain (rustup)..."
    installer="$(setup_curl_fetch "$url")" || return 1
    setup_run_network env CARGO_HOME="$home" RUSTUP_HOME="${RUSTUP_HOME:-$HOME/.rustup}" \
        RUSTUP_DIST_SERVER="$dist" RUSTUP_UPDATE_ROOT="$update_root" \
        GIT_CONFIG_GLOBAL=/dev/null \
        /bin/sh -s -- -y --no-modify-path <<< "$installer" || return 1
    _rust_installed
}

task_rust_check() {
    if ! _rust_installed; then
        TASK_DETAIL="rustup/rustc/cargo missing in $(_rust_cargo_home)/bin"
        return 1
    fi
    if [[ "${SETUP_MODE:-ensure}" == "update" ]]; then
        TASK_DETAIL="rustup update stable planned"
        return 4
    fi
    TASK_DETAIL="Rust toolchain already installed via rustup"
    return 0
}

task_rust_apply() {
    local home changed=0
    home="$(_rust_cargo_home)"
    export PATH="$home/bin:$PATH"
    if ! _rust_installed; then
        _rust_install || {
            TASK_DETAIL="failed to fetch/run rustup installer via rsproxy; fix network/proxy and re-run"
            return 3
        }
        changed=1
    fi
    if [[ "${SETUP_MODE:-ensure}" == "update" ]]; then
        setup_log_info "Updating Rust toolchain (rustup update stable)..."
        setup_exec_logged "rustup: " "$home/bin/rustup" update stable || {
            TASK_DETAIL="rustup update stable failed"
            return 1
        }
        changed=1
    fi
    if ! _rust_installed; then
        TASK_DETAIL="rustup/rustc/cargo still missing after install"
        return 1
    fi
    if [[ "${SETUP_MODE:-ensure}" == "update" ]]; then
        TASK_RESULT_STATUS="UPDATED"
        TASK_DETAIL="Rust toolchain updated (rustup update stable)"
    elif [[ "$changed" == "1" ]]; then
        TASK_RESULT_STATUS="CONFIGURED"
        TASK_DETAIL="Rust toolchain installed via rsproxy"
    else
        TASK_RESULT_STATUS="OK"
        TASK_DETAIL="Rust toolchain already installed"
    fi
    return 0
}

task_rust_verify() {
    if _rust_installed; then
        return 0
    fi
    TASK_DETAIL="Rust toolchain verification failed"
    return 1
}

task_register rust rust 1 "system,mirrors,shell" "Install rustup/rustc/cargo via rsproxy" 1
