#!/usr/bin/env bash
# Go toolchain (>= 1.25.1), brew preferred, tarball fallback.
# shellcheck shell=bash

_go_min_version() {
    printf '%s' "${SETUP_MIN_GO_VERSION:-1.25.1}"
}

_go_binary_path() {
    if [[ -x "$HOME/.local/go/bin/go" ]]; then
        printf '%s' "$HOME/.local/go/bin/go"
        return 0
    fi
    if command_exists brew; then
        local prefix="${SETUP_BREW_PREFIX:-}" candidate
        [[ -n "$prefix" ]] || prefix="$(brew --prefix 2>/dev/null || true)"
        for candidate in "$prefix/bin/go" /home/linuxbrew/.linuxbrew/bin/go "$HOME/.linuxbrew/bin/go"; do
            if [[ -n "$candidate" && -x "$candidate" ]]; then
                printf '%s' "$candidate"
                return 0
            fi
        done
    fi
    if command_exists go; then
        setup_command_path go
        return 0
    fi
    return 1
}

_go_version_of() {
    local bin="$1"
    "$bin" version 2>/dev/null | awk '{print $3}' | sed 's/^go//'
}

_go_arch() {
    case "${ARCH:-$(uname -m)}" in
        x86_64|amd64) printf 'amd64' ;;
        aarch64|arm64) printf 'arm64' ;;
        *) printf '%s' "${ARCH:-$(uname -m)}" ;;
    esac
}

_go_desired_proxy() {
    if declare -F mirror_goproxy >/dev/null 2>&1; then
        mirror_goproxy
        return 0
    fi
    local policy="${SETUP_MIRROR:-cn}"
    if [[ "$policy" == "auto" ]] && declare -F mirror_policy >/dev/null 2>&1; then
        policy="$(mirror_policy)"
    fi
    if [[ "$policy" == "official" ]]; then
        printf 'https://proxy.golang.org,direct'
    else
        printf 'https://goproxy.cn,direct'
    fi
}

_go_ensure_proxy() {
    local bin="$1" policy desired current
    policy="${SETUP_MIRROR:-cn}"
    if [[ "$policy" == "auto" ]] && declare -F mirror_policy >/dev/null 2>&1; then
        policy="$(mirror_policy)"
    fi
    [[ "$policy" == "keep" ]] && return 0
    desired="$(_go_desired_proxy)"
    current="$("$bin" env GOPROXY 2>/dev/null || true)"
    if [[ "$current" != "$desired" ]]; then
        setup_exec_logged "go: " "$bin" env -w "GOPROXY=$desired" >/dev/null 2>&1 || return 1
    fi
    return 0
}

_go_install_tarball() {
    local version="${SETUP_GO_VERSION:-}" arch base url filename sha tarball
    GO_INSTALL_DETAIL=""
    if [[ -z "$version" ]]; then
        version="$(setup_curl_fetch "https://go.dev/VERSION?m=text" 2>/dev/null | head -n 1 | sed 's/^go//')" || version=""
        if [[ -z "$version" ]]; then
            GO_INSTALL_DETAIL="failed to resolve latest Go version (network/proxy); set SETUP_GO_VERSION or fix network"
            return 3
        fi
    fi
    arch="$(_go_arch)"
    base="${SETUP_GO_MIRROR_BASE:-https://golang.google.cn/dl}"
    filename="go${version}.linux-${arch}.tar.gz"
    url="${base}/${filename}"
    sha="${SETUP_GO_TARBALL_SHA256:-}"
    if [[ -z "$sha" ]]; then
        sha="$(setup_curl_fetch "${url}.sha256" 2>/dev/null | awk '{print $1}')" || sha=""
    fi
    if [[ -z "$sha" ]]; then
        GO_INSTALL_DETAIL="Go tarball checksum unavailable for $url; set SETUP_GO_TARBALL_SHA256 or fix network/proxy"
        return 3
    fi
    setup_log_info "Downloading and installing Go $version ($url)..."
    tarball="$(download_cached "$url" "$filename" "$sha")" || {
        GO_INSTALL_DETAIL="Go tarball download/checksum failed for $url; fix network/proxy or pre-place $filename in cache"
        return 3
    }
    mkdir -p "$HOME/.local" || return 1
    rm -rf "$HOME/.local/go"
    tar -C "$HOME/.local" -xzf "$tarball" || {
        GO_INSTALL_DETAIL="failed to extract Go tarball $tarball"
        return 1
    }
    export PATH="$HOME/.local/go/bin:$PATH"
    [[ -x "$HOME/.local/go/bin/go" ]]
}

task_go_check() {
    local min bin current
    min="$(_go_min_version)"
    if ! bin="$(_go_binary_path)"; then
        TASK_DETAIL="go is not installed (need >= $min)"
        return 1
    fi
    current="$(_go_version_of "$bin")"
    if ! version_ge "${current:-0}" "$min"; then
        TASK_DETAIL="go ${current:-unknown} is older than required >= $min"
        return 1
    fi
    if [[ "${SETUP_MODE:-ensure}" == "update" ]]; then
        TASK_DETAIL="Go update planned (have $current, >= $min)"
        return 4
    fi
    TASK_DETAIL="go $current already satisfies >= $min ($bin)"
    return 0
}

task_go_apply() {
    local min bin current changed=0 rc=0
    min="$(_go_min_version)"
    bin="$(_go_binary_path 2>/dev/null || true)"
    current=""
    if [[ -n "$bin" ]]; then
        current="$(_go_version_of "$bin")"
    fi

    if [[ "${SETUP_MODE:-ensure}" == "update" ]]; then
        if [[ -n "$bin" && "$bin" == "$HOME/.local/go/bin/go" ]]; then
            _go_install_tarball || rc=$?
            if [[ "$rc" -eq 3 ]]; then TASK_DETAIL="$GO_INSTALL_DETAIL"; return 3; elif [[ "$rc" -ne 0 ]]; then TASK_DETAIL="${GO_INSTALL_DETAIL:-Go tarball update failed}"; return 1; fi
            changed=1
        elif command_exists brew && _brew_formula_installed go; then
            setup_log_info "Upgrading Go via Homebrew..."
            setup_run_network env GIT_CONFIG_GLOBAL=/dev/null HOMEBREW_NO_AUTO_UPDATE=1 brew upgrade go || { TASK_DETAIL="brew upgrade go failed"; return 1; }
            changed=1
        else
            TASK_RESULT_STATUS="OK"
            TASK_DETAIL="Go $current at ${bin:-unknown} is externally managed; skipped update"
            _go_ensure_proxy "${bin:-}" || true
            return 0
        fi
    elif [[ -z "$bin" ]] || ! version_ge "${current:-0}" "$min"; then
        if command_exists brew && _brew_formula_available go; then
            if _brew_formula_installed go; then
                setup_log_info "Upgrading Go via Homebrew..."
                setup_run_network env GIT_CONFIG_GLOBAL=/dev/null HOMEBREW_NO_AUTO_UPDATE=1 brew upgrade go || { TASK_DETAIL="brew upgrade go failed"; return 1; }
            else
                setup_log_info "Installing Go via Homebrew..."
                setup_run_network env GIT_CONFIG_GLOBAL=/dev/null HOMEBREW_NO_AUTO_UPDATE=1 brew install go || { TASK_DETAIL="brew install go failed"; return 1; }
            fi
            changed=1
        else
            _go_install_tarball || rc=$?
            if [[ "$rc" -eq 3 ]]; then TASK_DETAIL="$GO_INSTALL_DETAIL"; return 3; elif [[ "$rc" -ne 0 ]]; then TASK_DETAIL="${GO_INSTALL_DETAIL:-Go tarball install failed}"; return 1; fi
            changed=1
        fi
    fi

    bin="$(_go_binary_path 2>/dev/null || true)"
    if [[ -z "$bin" ]]; then
        TASK_DETAIL="go binary not found after install/update"
        return 1
    fi
    current="$(_go_version_of "$bin")"
    if ! version_ge "${current:-0}" "$min"; then
        TASK_DETAIL="go ${current:-unknown} still older than $min"
        return 1
    fi
    [[ -n "$bin" ]] && _go_ensure_proxy "$bin" || true
    if [[ "${SETUP_MODE:-ensure}" == "update" ]]; then
        TASK_RESULT_STATUS="UPDATED"
        TASK_DETAIL="Go updated to $current ($bin)"
    elif [[ "$changed" == "1" ]]; then
        TASK_RESULT_STATUS="CONFIGURED"
        TASK_DETAIL="Go $current installed ($bin)"
    else
        TASK_RESULT_STATUS="OK"
        TASK_DETAIL="Go $current already satisfies >= $min"
    fi
    return 0
}

task_go_verify() {
    local min bin current
    min="$(_go_min_version)"
    if ! bin="$(_go_binary_path)"; then
        TASK_DETAIL="go verify: binary missing"
        return 1
    fi
    current="$(_go_version_of "$bin")"
    if version_ge "${current:-0}" "$min"; then
        return 0
    fi
    TASK_DETAIL="go verify: version ${current:-unknown} < $min"
    return 1
}

task_register go go 1 "system,mirrors,shell" "Install/update Go >= 1.25.1 (brew preferred, tarball fallback)" 1
