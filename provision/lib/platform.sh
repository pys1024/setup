#!/usr/bin/env bash
# Platform and environment detection.
# shellcheck shell=bash

platform_detect() {
    local os_release="${SETUP_OS_RELEASE_FILE:-/etc/os-release}"
    OS_ID="unknown"
    OS_VERSION_ID=""
    OS_CODENAME=""

    if [[ -r "$os_release" ]]; then
        local key val
        while IFS='=' read -r key val; do
            [[ "$key" =~ ^[A-Z0-9_]+$ ]] || continue
            if [[ "$val" == \"*\" && "$val" == *\" ]]; then
                val="${val:1:${#val}-2}"
            elif [[ "$val" == \'*\' && "$val" == *\' ]]; then
                val="${val:1:${#val}-2}"
            fi
            case "$key" in
                ID) OS_ID="$val" ;;
                VERSION_ID) OS_VERSION_ID="$val" ;;
                VERSION_CODENAME) OS_CODENAME="$val" ;;
            esac
        done < "$os_release"
    fi

    IS_WSL=0
    local proc_version="${SETUP_PROC_VERSION_FILE:-/proc/version}"
    if [[ -n "${WSL_DISTRO_NAME:-}" || -n "${WSL_INTEROP:-}" ]]; then
        IS_WSL=1
    elif [[ -r "$proc_version" ]] && grep -qiE 'microsoft|wsl' "$proc_version" 2>/dev/null; then
        IS_WSL=1
    fi

    ARCH="$(uname -m 2>/dev/null || echo unknown)"
    IS_DESKTOP=0
    if [[ -n "${DISPLAY:-}" || -n "${WAYLAND_DISPLAY:-}" ]]; then
        IS_DESKTOP=1
    fi

    IS_ROOT=0
    if [[ "${EUID:-$(id -u)}" -eq 0 ]]; then
        IS_ROOT=1
    fi
    HAS_SUDO=0
    if [[ "$IS_ROOT" -eq 1 ]] || command_exists sudo; then
        HAS_SUDO=1
    fi

    HAS_SYSTEMD_USER=0
    HAS_SYSTEMD_SYSTEM=0
    if command_exists systemctl; then
        if systemctl --user show-environment >/dev/null 2>&1; then
            HAS_SYSTEMD_USER=1
        fi
        if systemctl show-environment >/dev/null 2>&1; then
            HAS_SYSTEMD_SYSTEM=1
        fi
    fi

    export OS_ID OS_VERSION_ID OS_CODENAME IS_WSL ARCH IS_DESKTOP
    export IS_ROOT HAS_SUDO HAS_SYSTEMD_USER HAS_SYSTEMD_SYSTEM
}

platform_require_supported() {
    local version_ok=0
    case "${OS_VERSION_ID:-}" in
        18.04|20.04|22.04|24.04|26.04) version_ok=1 ;;
    esac

    if [[ "${OS_ID:-}" != "ubuntu" || "$version_ok" -ne 1 ]]; then
        if [[ "${SETUP_ALLOW_UNSUPPORTED:-0}" == "1" ]]; then
            setup_log_warn "Unsupported platform ${OS_ID:-unknown} ${OS_VERSION_ID:-unknown}; continuing because --allow-unsupported was set"
            return 0
        fi
        setup_log_error "Unsupported platform: ${OS_ID:-unknown} ${OS_VERSION_ID:-unknown}. Supported: Ubuntu 18.04/20.04/22.04/24.04/26.04 (use --allow-unsupported to override)"
        return 2
    fi
    return 0
}
