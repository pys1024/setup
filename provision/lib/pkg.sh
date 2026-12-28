#!/usr/bin/env bash
# Package manager helpers and manifest parsing.
# shellcheck shell=bash

manifest_condition_ok() {
    local cond="${1:--}"
    if [[ -z "$cond" || "$cond" == "-" ]]; then
        return 0
    fi
    case "$cond" in
        desktop)
            [[ "${IS_DESKTOP:-0}" == "1" ]]
            return
            ;;
        non-wsl)
            [[ "${IS_WSL:-0}" == "0" ]]
            return
            ;;
        wsl)
            [[ "${IS_WSL:-0}" == "1" ]]
            return
            ;;
    esac
    if [[ "$cond" =~ ^ubuntu(\>=|\<=|\>|\<|==)([0-9]+\.[0-9]+)$ ]]; then
        local op="${BASH_REMATCH[1]}" ver="${BASH_REMATCH[2]}"
        [[ "${OS_ID:-}" == "ubuntu" ]] || return 1
        local have="${OS_VERSION_ID:-0}"
        case "$op" in
            ">=") version_ge "$have" "$ver" ;;
            ">") [[ "$have" != "$ver" ]] && version_ge "$have" "$ver" ;;
            "<=") version_ge "$ver" "$have" ;;
            "<") [[ "$have" != "$ver" ]] && version_ge "$ver" "$have" ;;
            "==") [[ "$have" == "$ver" ]] ;;
        esac
        return
    fi
    return 1
}

dpkg_pkg_installed() {
    local pkg="$1" status
    status="$(dpkg-query -W -f='${Status}' "$pkg" 2>/dev/null || true)"
    [[ "$status" == "install ok installed" ]]
}

manifest_apt_missing() {
    local manifest="${SETUP_APT_MANIFEST:-$SETUP_REPO_ROOT/provision/manifests/apt-packages.tsv}"
    [[ -r "$manifest" ]] || return 1
    local pkg group required condition note
    while IFS=$'\t' read -r pkg group required condition note; do
        [[ -z "$pkg" || "$pkg" == \#* ]] && continue
        [[ "${required:-1}" == "0" ]] && continue
        manifest_condition_ok "${condition:--}" || continue
        if ! dpkg_pkg_installed "$pkg"; then
            printf '%s\n' "$pkg"
        fi
    done < "$manifest"
    return 0
}

aptitude_bootstrap() {
    if command_exists aptitude; then
        return 0
    fi
    if [[ "${SETUP_DRY_RUN:-0}" == "1" ]]; then
        return 0
    fi
    setup_log_info "Bootstrapping aptitude with apt-get"
    setup_run_network_root apt-get update || return 1
    setup_run_network_root DEBIAN_FRONTEND=noninteractive apt-get install -y aptitude || return 1
    command_exists aptitude || return 1
    APT_BOOTSTRAPPED_THIS_RUN=1
    return 0
}

aptitude_install_missing() {
    local -a missing=()
    local -A seen=()
    local pkg
    for pkg in "$@"; do
        [[ -n "$pkg" ]] || continue
        [[ -n "${seen[$pkg]+x}" ]] && continue
        seen["$pkg"]=1
        if ! dpkg_pkg_installed "$pkg"; then
            missing+=("$pkg")
        fi
    done
    APT_LAST_MISSING="${missing[*]:-}"
    [[ "${#missing[@]}" -gt 0 ]] || return 0
    if [[ "${SETUP_DRY_RUN:-0}" == "1" ]]; then
        return 0
    fi
    local already_had_aptitude=0
    if command_exists aptitude; then already_had_aptitude=1; fi
    aptitude_bootstrap || return 1
    if [[ "$already_had_aptitude" == "1" && "${APT_BOOTSTRAPPED_THIS_RUN:-0}" != "1" ]]; then
        setup_log_info "Updating apt package lists (aptitude update)"
        setup_run_network_root DEBIAN_FRONTEND=noninteractive aptitude update || return 1
    fi
    setup_log_info "Installing apt packages: ${missing[*]}"
    setup_run_network_root DEBIAN_FRONTEND=noninteractive aptitude -y install "${missing[@]}" || return 1
    return 0
}

aptitude_upgrade() {
    local mode="${1:-safe}" action
    case "$mode" in
        safe) action="safe-upgrade" ;;
        full) action="full-upgrade" ;;
        *) setup_log_error "unknown aptitude upgrade mode: $mode"; return 1 ;;
    esac
    if [[ "${SETUP_DRY_RUN:-0}" == "1" ]]; then
        return 0
    fi
    aptitude_bootstrap || return 1
    setup_log_info "Updating apt package lists (aptitude update)"
    setup_run_network_root DEBIAN_FRONTEND=noninteractive aptitude update || return 1
    setup_log_info "Upgrading apt packages ($action)..."
    local output rc=0
    output="$(setup_run_network_root DEBIAN_FRONTEND=noninteractive aptitude -y "$action" 2>&1)" || rc=$?
    APT_UPGRADE_SUMMARY="$(printf '%s\n' "$output" | tail -n 1)"
    if [[ "$rc" -ne 0 ]]; then
        setup_log_error "aptitude $action failed: ${APT_UPGRADE_SUMMARY:-exit $rc}"
        return 1
    fi
    return 0
}

# ── Tool manifests and provider detection ────────────────────────────────

_tools_manifest_path() {
    printf '%s' "${SETUP_TOOLS_MANIFEST:-$SETUP_REPO_ROOT/provision/manifests/tools.tsv}"
}

_brew_manifest_path() {
    printf '%s' "${SETUP_BREW_PACKAGES_MANIFEST:-$SETUP_REPO_ROOT/provision/manifests/brew-packages.tsv}"
}

_cargo_manifest_path() {
    printf '%s' "${SETUP_CARGO_TOOLS_MANIFEST:-$SETUP_REPO_ROOT/provision/manifests/cargo-tools.tsv}"
}

_tool_load() {
    local wanted="$1" manifest id group default required prefs selector verify_cmd wsl desktop note
    manifest="$(_tools_manifest_path)"
    [[ -r "$manifest" ]] || return 1
    while IFS=$'\t' read -r id group default required prefs selector verify_cmd wsl desktop note; do
        [[ -z "$id" || "$id" == \#* ]] && continue
        if [[ "$id" == "$wanted" ]]; then
            TOOL_ID="$id"
            TOOL_GROUP="${group:-}"
            TOOL_DEFAULT="${default:-1}"
            TOOL_REQUIRED="${required:-1}"
            TOOL_PROVIDER_PREFS="${prefs:-}"
            TOOL_SELECTOR="${selector:-$id}"
            TOOL_VERIFY_CMD="${verify_cmd:-$id}"
            TOOL_WSL="${wsl:-ok}"
            TOOL_DESKTOP="${desktop:-ok}"
            TOOL_NOTE="${note:-}"
            return 0
        fi
    done < "$manifest"
    return 1
}

_cargo_crate_for_binary() {
    local wanted="$1" manifest crate binary group required note
    manifest="$(_cargo_manifest_path)"
    [[ -r "$manifest" ]] || return 1
    while IFS=$'\t' read -r crate binary group required note; do
        [[ -z "$crate" || "$crate" == \#* ]] && continue
        if [[ "$binary" == "$wanted" ]]; then
            CARGO_TOOL_CRATE="$crate"
            CARGO_TOOL_BINARY="$binary"
            return 0
        fi
    done < "$manifest"
    return 1
}

_cargo_crate_installed() {
    local crate="$1"
    command_exists cargo || return 1
    cargo install --list 2>/dev/null | grep -Eq "^${crate} v"
}

_yazi_build_binaries_exist() {
    local cargo_root="${CARGO_HOME:-$HOME/.cargo}"
    [[ -x "$cargo_root/bin/yazi" && -x "$cargo_root/bin/ya" ]]
}

_cargo_crates_io_replaced() {
    local cargo_home="${CARGO_HOME:-$HOME/.cargo}" file
    for file in "$cargo_home/config.toml" "$cargo_home/config"; do
        [[ -r "$file" ]] || continue
        if awk '
            /^[[:space:]]*\[source\.crates-io\]/ { in_section = 1; next }
            /^[[:space:]]*\[/ { in_section = 0 }
            in_section && /^[[:space:]]*replace-with[[:space:]]*=/ { found = 1 }
            END { exit !found }
        ' "$file"; then
            return 0
        fi
    done
    return 1
}

_brew_formula_installed() {
    local formula="$1"
    command_exists brew || return 1
    brew list --formula "$formula" >/dev/null 2>&1
}

_brew_formula_available() {
    local formula="$1"
    command_exists brew || return 1
    brew info --formula "$formula" >/dev/null 2>&1
}

_tool_apt_package() {
    local tool="$1"
    case "$tool" in
        fd) printf 'fd-find' ;;
        dust) printf 'du-dust' ;;
        *) printf '%s' "$tool" ;;
    esac
}

_apt_package_available() {
    local pkg="$1"
    command_exists apt-cache || return 0
    apt-cache show "$pkg" >/dev/null 2>&1
}

_tool_apt_binary() {
    local tool="$1" verify_cmd="$2"
    case "$tool" in
        fd) printf 'fdfind' ;;
        bat) if command_exists batcat; then printf 'batcat'; else printf '%s' "$verify_cmd"; fi ;;
        *) printf '%s' "$verify_cmd" ;;
    esac
}

# provider_detect <tool>
# Prints: provider<TAB>path<TAB>version and returns 0 when found, else returns 1.
provider_detect() {
    local tool="$1"
    if ! _tool_load "$tool"; then
        printf 'none\t-\t-\n'
        return 1
    fi
    local binary="${TOOL_VERIFY_CMD:-$tool}" selector="${TOOL_SELECTOR:-$tool}"
    local pkg path version="-"
    pkg="$(_tool_apt_package "$tool")"

    # Existing apt package (including apt package name differing from selector).
    if dpkg_pkg_installed "$pkg" || dpkg_pkg_installed "$tool" || { [[ "$selector" != "$pkg" && "$selector" != "$tool" ]] && dpkg_pkg_installed "$selector"; }; then
        local apt_binary
        apt_binary="$(_tool_apt_binary "$tool" "$binary")"
        if command_exists "$apt_binary"; then
            path="$(setup_command_path "$apt_binary")"
        elif command_exists "$binary"; then
            path="$(setup_command_path "$binary")"
        else
            path="/usr/bin/$apt_binary"
        fi
        printf 'apt\t%s\t%s\n' "$path" "$version"
        return 0
    fi

    # Existing brew formula.
    if _brew_formula_installed "$selector"; then
        path="$(setup_command_path "$binary" 2>/dev/null || echo "/home/linuxbrew/.linuxbrew/bin/$binary")"
        printf 'brew\t%s\t%s\n' "$path" "$version"
        return 0
    fi

    # Existing cargo crate.
    if _cargo_crate_for_binary "$binary"; then
        if _cargo_crate_installed "$CARGO_TOOL_CRATE"; then
            if [[ "$CARGO_TOOL_CRATE" == "yazi-build" ]]; then
                path="$(setup_command_path "$binary" 2>/dev/null || true)"
                if [[ -z "$path" && -x "${CARGO_HOME:-$HOME/.cargo}/bin/$binary" ]]; then
                    path="${CARGO_HOME:-$HOME/.cargo}/bin/$binary"
                fi
                if [[ -n "$path" ]]; then
                    printf 'cargo\t%s\t%s\n' "$path" "$version"
                    return 0
                fi
            else
                path="$(setup_command_path "$binary" 2>/dev/null || echo "$HOME/.cargo/bin/$binary")"
                printf 'cargo\t%s\t%s\n' "$path" "$version"
                return 0
            fi
        fi
    fi

    # External/manual binary.
    if command_exists "$binary"; then
        path="$(setup_command_path "$binary")"
        printf 'none\t%s\t%s\n' "$path" "$version"
        return 0
    fi

    printf 'none\t-\t-\n'
    return 1
}

_brew_mirror_env_vars() {
    local policy host base
    policy="${SETUP_MIRROR:-cn}"
    if [[ "$policy" == "auto" ]] && declare -F mirror_policy >/dev/null 2>&1; then
        policy="$(mirror_policy)"
    fi
    if [[ "$policy" == "official" ]]; then
        return 0
    fi
    if declare -F mirror_brew_base_url >/dev/null 2>&1; then
        base="$(mirror_brew_base_url)"
    else
        if declare -F mirror_apt_host >/dev/null 2>&1; then
            host="$(mirror_apt_host)"
        else
            host="mirrors.ustc.edu.cn"
        fi
        base="https://$host"
    fi
    printf 'HOMEBREW_BREW_GIT_REMOTE=%s/brew.git\n' "$base"
    printf 'HOMEBREW_CORE_GIT_REMOTE=%s/homebrew-core.git\n' "$base"
    printf 'HOMEBREW_BOTTLE_DOMAIN=%s/homebrew-bottles\n' "$base"
    printf 'HOMEBREW_API_DOMAIN=%s/homebrew-bottles/api\n' "$base"
    printf 'HOMEBREW_CASK_GIT_REMOTE=%s/homebrew-cask.git\n' "$base"
}

brew_ensure_installed() {
    if command_exists brew; then
        BREW_BIN="$(setup_command_path brew)"
        export PATH="$(dirname "$BREW_BIN"):$PATH"
        return 0
    fi
    local prefix="${SETUP_BREW_PREFIX:-/home/linuxbrew/.linuxbrew}"
    if [[ -x "$prefix/bin/brew" ]]; then
        BREW_BIN="$prefix/bin/brew"
        export PATH="$prefix/bin:$prefix/sbin:$PATH"
        return 0
    fi
    if [[ -z "${SETUP_BREW_PREFIX:-}" && -x "$HOME/.linuxbrew/bin/brew" ]]; then
        BREW_BIN="$HOME/.linuxbrew/bin/brew"
        export PATH="$HOME/.linuxbrew/bin:$HOME/.linuxbrew/sbin:$PATH"
        return 0
    fi
    if [[ "${SETUP_DRY_RUN:-0}" == "1" ]]; then
        return 1
    fi

    if [[ "$prefix" == "/home/linuxbrew/.linuxbrew" && "${HAS_SUDO:-0}" != "1" && "${IS_ROOT:-0}" != "1" ]]; then
        prefix="$HOME/.linuxbrew"
    fi
    local url="${SETUP_BREW_INSTALL_URL:-https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh}"
    local -a env_args=(NONINTERACTIVE=1 "HOMEBREW_PREFIX=$prefix")
    local line
    while IFS= read -r line; do
        [[ -n "$line" ]] && env_args+=("$line")
    done < <(_brew_mirror_env_vars)

    local installer rc=0
    setup_log_info "Installing Homebrew into $prefix..."
    installer="$(setup_curl_fetch "$url")" || return 1
    # Run Homebrew installer as the invoking user; it escalates via sudo internally
    # only for the system prefix and must never create root-owned user-prefix files.
    setup_run_network env "${env_args[@]}" GIT_CONFIG_GLOBAL=/dev/null /bin/bash -c "$installer" || rc=$?
    if [[ "$rc" -ne 0 ]]; then
        return 1
    fi
    export PATH="$prefix/bin:$prefix/sbin:$PATH"
    if [[ -x "$prefix/bin/brew" ]]; then
        BREW_BIN="$prefix/bin/brew"
        return 0
    elif command_exists brew; then
        BREW_BIN="$(setup_command_path brew)"
        return 0
    fi
    return 1
}

brew_install_missing() {
    local formula
    local -a missing=()
    local -A seen=()
    for formula in "$@"; do
        [[ -n "$formula" ]] || continue
        [[ -n "${seen[$formula]+x}" ]] && continue
        seen["$formula"]=1
        if ! _brew_formula_installed "$formula"; then
            missing+=("$formula")
        fi
    done
    BREW_LAST_MISSING="${missing[*]:-}"
    [[ "${#missing[@]}" -gt 0 ]] || return 0
    if [[ "${SETUP_DRY_RUN:-0}" == "1" ]]; then
        return 0
    fi
    command_exists brew || return 1
    setup_log_info "Installing Homebrew formulae: ${missing[*]}"
    setup_run_network env GIT_CONFIG_GLOBAL=/dev/null HOMEBREW_NO_AUTO_UPDATE=1 brew install "${missing[@]}"
}

brew_upgrade_managed() {

    command_exists brew || return 1
    if [[ "${SETUP_DRY_RUN:-0}" == "1" ]]; then
        return 0
    fi
    local manifest formula group required binary note
    local -A managed=()
    manifest="$(_brew_manifest_path)"
    if [[ -r "$manifest" ]]; then
        while IFS=$'\t' read -r formula group required binary note; do
            [[ -z "$formula" || "$formula" == \#* ]] && continue
            managed["$formula"]=1
        done < "$manifest"
    fi
    local outdated line first
    local -a to_upgrade=()
    outdated="$(setup_run_network env GIT_CONFIG_GLOBAL=/dev/null brew outdated --formula 2>/dev/null || true)"
    while IFS= read -r line; do
        [[ -n "$line" ]] || continue
        first="${line%%[[:space:]]*}"
        if [[ -n "${managed[$first]+x}" ]]; then
            to_upgrade+=("$first")
        fi
    done <<< "$outdated"
    setup_log_info "Updating Homebrew index..."
    setup_run_network env GIT_CONFIG_GLOBAL=/dev/null brew update || return 1
    if [[ "${#to_upgrade[@]}" -gt 0 ]]; then
        setup_log_info "Upgrading Homebrew formulae: ${to_upgrade[*]}"
        setup_run_network env GIT_CONFIG_GLOBAL=/dev/null brew upgrade "${to_upgrade[@]}" || return 1
    fi
    brew_update_summary="${to_upgrade[*]:-}"
    return 0
}

cargo_install_missing() {
    local crate
    local -a missing=()
    local -A seen=()
    for crate in "$@"; do
        [[ -n "$crate" ]] || continue
        [[ -n "${seen[$crate]+x}" ]] && continue
        seen["$crate"]=1
        if [[ "$crate" == "yazi-build" ]]; then
            if ! _yazi_build_binaries_exist; then
                missing+=("$crate")
            fi
        elif ! _cargo_crate_installed "$crate"; then
            missing+=("$crate")
        fi
    done
    [[ "${#missing[@]}" -gt 0 ]] || return 0
    if [[ "${SETUP_DRY_RUN:-0}" == "1" ]]; then
        return 0
    fi
    command_exists cargo || return 1
    setup_log_info "Installing Cargo tools: ${missing[*]}"
    local c cargo_root="${CARGO_HOME:-$HOME/.cargo}" rc tmp_home
    for c in "${missing[@]}"; do
        if [[ "$c" == "yazi-build" ]]; then
            rc=0
            tmp_home=""
            if _cargo_crates_io_replaced; then
                tmp_home="$(mktemp -d "${TMPDIR:-/tmp}/setup-yazi-cargo.XXXXXX")" || return 1
                setup_run_network env CARGO_HOME="$tmp_home" CARGO_INSTALL_ROOT="$cargo_root" \
                    GIT_CONFIG_GLOBAL=/dev/null \
                    cargo install --force yazi-build --root "$cargo_root" || rc=$?
                rm -rf "$tmp_home"
            else
                setup_run_network env CARGO_INSTALL_ROOT="$cargo_root" GIT_CONFIG_GLOBAL=/dev/null \
                    cargo install --force yazi-build || rc=$?
            fi
            [[ "$rc" -eq 0 ]] || return 1
            export PATH="$cargo_root/bin:$PATH"
            if [[ ! -x "$cargo_root/bin/yazi" || ! -x "$cargo_root/bin/ya" ]]; then
                setup_log_error "yazi-build completed without installing yazi/ya into $cargo_root/bin (requires Rust >= 1.95, crates.io and GitHub access)"
                return 1
            fi
        else
            setup_run_network env GIT_CONFIG_GLOBAL=/dev/null cargo install --locked "$c" || return 1
        fi
    done
    return 0
}
