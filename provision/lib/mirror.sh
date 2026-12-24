#!/usr/bin/env bash
# Mirror configuration helpers.
# shellcheck shell=bash

mirror_probe() {
    if command_exists curl && curl -fsI --connect-timeout 3 https://mirrors.ustc.edu.cn/ubuntu/ >/dev/null 2>&1; then
        printf 'cn'
    else
        printf 'official'
    fi
}

mirror_policy() {
    case "${SETUP_MIRROR:-cn}" in
        cn|official|keep) printf '%s' "${SETUP_MIRROR:-cn}" ;;
        auto) mirror_probe ;;
        *) printf 'cn' ;;
    esac
}

mirror_apt_host() {
    case "${SETUP_MIRROR_PROFILE:-}" in
        tuna) printf 'mirrors.tuna.tsinghua.edu.cn' ;;
        aliyun) printf 'mirrors.aliyun.com' ;;
        ustc|"") printf 'mirrors.ustc.edu.cn' ;;
        *) printf 'mirrors.ustc.edu.cn' ;;
    esac
}

_mirror_apt_desired_uri() {
    local policy="$1" kind="$2" host="$3"
    if [[ "$policy" == "official" ]]; then
        case "$kind" in
            ports) printf 'http://ports.ubuntu.com/ubuntu-ports' ;;
            security) printf 'http://security.ubuntu.com/ubuntu/' ;;
            *) printf 'http://archive.ubuntu.com/ubuntu/' ;;
        esac
    else
        case "$kind" in
            ports) printf 'https://%s/ubuntu-ports' "$host" ;;
            *) printf 'https://%s/ubuntu' "$host" ;;
        esac
    fi
}

_mirror_apt_is_managed_uri() {
    local uri="$1" host="$2" candidate
    for candidate in archive.ubuntu.com security.ubuntu.com ports.ubuntu.com \
        mirrors.ustc.edu.cn mirrors.tuna.tsinghua.edu.cn mirrors.aliyun.com "$host"; do
        [[ -n "$candidate" && "$uri" == *"$candidate"* ]] && return 0
    done
    return 1
}

_mirror_transform_sources_line() {
    local line="$1" policy="$2" host="$3"
    if [[ "$line" =~ ^([[:space:]]*deb(-src)?[[:space:]]+(\[[^]]*\][[:space:]]+)?)(https?://[^[:space:]]+)(.*)$ ]]; then
        local prefix="${BASH_REMATCH[1]}" uri="${BASH_REMATCH[4]}" rest="${BASH_REMATCH[5]}"
        if _mirror_apt_is_managed_uri "$uri" "$host"; then
            local kind="archive"
            if [[ "$uri" == *ubuntu-ports* ]]; then
                kind="ports"
            elif [[ "$uri $rest" == *security* || "$uri" == *security.ubuntu.com* ]]; then
                kind="security"
            fi
            local new_uri
            new_uri="$(_mirror_apt_desired_uri "$policy" "$kind" "$host")"
            printf '%s%s%s\n' "$prefix" "$new_uri" "$rest"
            return 0
        fi
    fi
    printf '%s\n' "$line"
}

_mirror_transform_sources_list() {
    local policy="$1" host="$2" file="$3" line
    while IFS= read -r line || [[ -n "$line" ]]; do
        _mirror_transform_sources_line "${line%$'\r'}" "$policy" "$host"
    done < "$file"
}

_mirror_transform_deb822() {
    local policy="$1" host="$2" file="$3"
    local -a lines=()
    mapfile -t lines < "$file"
    local n="${#lines[@]}" i line j suites uri prefix new_uri
    for ((i = 0; i < n; i++)); do
        line="${lines[$i]}"
        if [[ "$line" =~ ^([[:space:]]*URIs:[[:space:]]*)(.*)$ ]]; then
            prefix="${BASH_REMATCH[1]}"
            uri="${BASH_REMATCH[2]}"
            if _mirror_apt_is_managed_uri "$uri" "$host"; then
                suites=""
                j=$((i + 1))
                while ((j < n)); do
                    [[ -z "${lines[$j]//[[:space:]]/}" ]] && break
                    if [[ "${lines[$j]}" =~ ^[[:space:]]*Suites:[[:space:]]*(.*)$ ]]; then
                        suites="${BASH_REMATCH[1]}"
                    fi
                    j=$((j + 1))
                done
                local kind="archive"
                if [[ "$uri" == *ubuntu-ports* ]]; then
                    kind="ports"
                elif [[ "$uri" == *security.ubuntu.com* || "$suites" == *-security* ]]; then
                    kind="security"
                fi
                new_uri="$(_mirror_apt_desired_uri "$policy" "$kind" "$host")"
                lines[$i]="${prefix}${new_uri}"
            fi
        fi
        printf '%s\n' "${lines[$i]}"
    done
}

_mirror_write_auto() {
    # stdin content; returns 0 changed, 1 unchanged, 2 failure
    local file="$1" mode="${2:-0644}" content use_root=0 rc=0
    content="$(cat; printf x)"
    content="${content%x}"
    if [[ ! -w "$(dirname "$file")" || ( -e "$file" && ! -w "$file" ) ]]; then
        use_root=1
    fi
    if [[ "${SETUP_MIRROR_PLAN_ONLY:-0}" == "1" ]]; then
        if [[ -e "$file" ]]; then
            if [[ -r "$file" ]] && printf '%s' "$content" | cmp -s - "$file"; then
                MIRROR_LAST_CHANGED=0
                return 1
            fi
            if [[ "$use_root" == "1" && ! -r "$file" ]] &&
                run_root test -f "$file" 2>/dev/null &&
                printf '%s' "$content" | cmp -s - <(run_root cat "$file" 2>/dev/null); then
                MIRROR_LAST_CHANGED=0
                return 1
            fi
        fi
        MIRROR_LAST_CHANGED=1
        return 0
    fi
    printf '%s' "$content" | write_if_changed "$file" "$mode" "$use_root" || rc=$?
    if [[ "$rc" -eq 0 ]]; then
        MIRROR_LAST_CHANGED=1
        return 0
    elif [[ "$rc" -eq 1 ]]; then
        MIRROR_LAST_CHANGED=0
        return 1
    fi
    MIRROR_LAST_CHANGED=0
    return 2
}

_mirror_restore_file() {
    local file="$1" old_copy="$2" mode
    mode="$(stat -c '%a' "$old_copy" 2>/dev/null || echo 644)"
    if [[ -w "$(dirname "$file")" && ( ! -e "$file" || -w "$file" ) ]]; then
        cp -a "$old_copy" "$file"
    else
        run_root install -m "$mode" "$old_copy" "$file"
    fi
}

mirror_apt_validate() {
    if command_exists aptitude; then
        run_root env DEBIAN_FRONTEND=noninteractive aptitude update
    else
        run_root env DEBIAN_FRONTEND=noninteractive apt-get update
    fi
}

mirror_apt_apply() {
    local policy host plan_only changed=0
    policy="$(mirror_policy)"
    if [[ "$policy" == "keep" ]]; then
        MIRROR_LAST_CHANGED=0
        return 0
    fi
    host="$(mirror_apt_host)"
    plan_only="${SETUP_MIRROR_PLAN_ONLY:-0}"

    local sources_list="${SETUP_APT_SOURCES_LIST:-/etc/apt/sources.list}"
    local sources_dir="${SETUP_APT_SOURCES_DIR:-/etc/apt/sources.list.d}"
    local deb822="$sources_dir/ubuntu.sources"
    local -a files=()
    [[ -f "$sources_list" ]] && files+=("$sources_list")
    [[ -f "$deb822" ]] && files+=("$deb822")
    if [[ "${#files[@]}" -eq 0 ]]; then
        MIRROR_LAST_CHANGED=0
        return 0
    fi

    local -a changed_files=() old_copies=()
    local file content rc tmp_old
    for file in "${files[@]}"; do
        if [[ "$file" == "$sources_list" ]]; then
            content="$(_mirror_transform_sources_list "$policy" "$host" "$file")"
        else
            content="$(_mirror_transform_deb822 "$policy" "$host" "$file")"
        fi
        if [[ "$plan_only" == "1" ]]; then
            rc=0
            printf '%s' "$content" | _mirror_write_auto "$file" 0644 || rc=$?
            if [[ "$rc" -eq 2 ]]; then
                return 1
            elif [[ "$rc" -eq 0 ]]; then
                changed=1
            fi
            continue
        fi
        tmp_old="$(mktemp)" || return 1
        if ! cp -a "$file" "$tmp_old" 2>/dev/null; then
            if ! run_root cp -a "$file" "$tmp_old"; then
                rm -f "$tmp_old"
                return 1
            fi
        fi
        rc=0
        printf '%s' "$content" | _mirror_write_auto "$file" 0644 || rc=$?
        if [[ "$rc" -eq 2 ]]; then
            rm -f "$tmp_old"
            return 1
        elif [[ "$rc" -eq 0 ]]; then
            changed=1
            changed_files+=("$file")
            old_copies+=("$tmp_old")
        else
            rm -f "$tmp_old"
        fi
    done

    if [[ "$plan_only" == "1" ]]; then
        MIRROR_LAST_CHANGED=$changed
        return 0
    fi

    if [[ "$changed" -eq 1 ]]; then
        if ! mirror_apt_validate; then
            setup_log_error "apt mirror validation failed; rolling back"
            local i
            for i in "${!changed_files[@]}"; do
                _mirror_restore_file "${changed_files[$i]}" "${old_copies[$i]}" || true
                rm -f "${old_copies[$i]}"
            done
            MIRROR_LAST_CHANGED=0
            return 1
        fi
    fi
    local i
    for i in "${!old_copies[@]}"; do
        rm -f "${old_copies[$i]}"
    done
    MIRROR_LAST_CHANGED=$changed
    return 0
}

_mirror_pip_desired_content() {
    local file="$1" policy="$2" line
    local -a preserved=()
    local has_global=0
    if [[ -r "$file" ]]; then
        while IFS= read -r line || [[ -n "$line" ]]; do
            line="${line%$'\r'}"
            if [[ "$line" =~ ^[[:space:]]*(index-url|trusted-host)[[:space:]]*= ]]; then
                continue
            fi
            preserved+=("$line")
            if [[ "$line" =~ ^[[:space:]]*\[global\][[:space:]]*$ ]]; then
                has_global=1
            fi
        done < "$file"
    fi
    if [[ "$policy" == "cn" ]]; then
        local -a managed=("index-url = https://pypi.tuna.tsinghua.edu.cn/simple" "trusted-host = pypi.tuna.tsinghua.edu.cn")
        local inserted=0
        if [[ "$has_global" == "1" ]]; then
            for line in "${preserved[@]}"; do
                printf '%s\n' "$line"
                if [[ "$inserted" == "0" && "$line" =~ ^[[:space:]]*\[global\][[:space:]]*$ ]]; then
                    printf '%s\n' "${managed[@]}"
                    inserted=1
                fi
            done
        else
            if [[ "${#preserved[@]}" -gt 0 ]]; then
                printf '%s\n' "${preserved[@]}"
            fi
            printf '[global]\n%s\n' "${managed[@]}"
        fi
        return 0
    fi
    # official: remove only managed keys; caller decides whether file has custom content
    if [[ "${#preserved[@]}" -gt 0 ]]; then
        printf '%s\n' "${preserved[@]}"
    fi
    return 0
}

_mirror_pip_has_custom_content() {
    local file="$1" line
    [[ -r "$file" ]] || return 1
    while IFS= read -r line || [[ -n "$line" ]]; do
        line="${line%$'\r'}"
        [[ -z "${line//[[:space:]]/}" ]] && continue
        [[ "$line" =~ ^[[:space:]]*# ]] && continue
        [[ "$line" =~ ^[[:space:]]*\[global\][[:space:]]*$ ]] && continue
        [[ "$line" =~ ^[[:space:]]*(index-url|trusted-host)[[:space:]]*= ]] && continue
        return 0
    done < "$file"
    return 1
}

mirror_pip_apply() {
    local policy changed=0 plan_only
    policy="$(mirror_policy)"
    if [[ "$policy" == "keep" ]]; then
        MIRROR_LAST_CHANGED=0
        return 0
    fi
    plan_only="${SETUP_MIRROR_PLAN_ONLY:-0}"
    local pip_dir="$HOME/.config/pip"
    if [[ -n "${XDG_CONFIG_HOME:-}" ]]; then
        pip_dir="$XDG_CONFIG_HOME/pip"
    fi
    local pip_conf="$pip_dir/pip.conf"
    local content
    content="$(_mirror_pip_desired_content "$pip_conf" "$policy")"
    local delete_pip=0
    if [[ "$policy" == "official" ]] && ! _mirror_pip_has_custom_content "$pip_conf"; then
        delete_pip=1
    fi

    if [[ "$plan_only" == "1" ]]; then
        if [[ -L "$pip_dir" || -L "$pip_conf" ]]; then
            MIRROR_LAST_CHANGED=1
            return 0
        fi
        if [[ "$delete_pip" == "1" ]]; then
            if [[ -e "$pip_conf" ]]; then MIRROR_LAST_CHANGED=1; else MIRROR_LAST_CHANGED=0; fi
            return 0
        fi
        local rc=0
        MIRROR_LAST_CHANGED=0
        printf '%s' "$content" | _mirror_write_auto "$pip_conf" 0644 || rc=$?
        if [[ "$rc" -eq 0 ]]; then MIRROR_LAST_CHANGED=1
        elif [[ "$rc" -eq 2 ]]; then return 1
        fi
        return 0
    fi

    if [[ -L "$pip_dir" ]]; then
        backup_path "$pip_dir" || return 1
        rm -f "$pip_dir" || return 1
        changed=1
    fi
    if [[ -L "$pip_conf" ]]; then
        backup_path "$pip_conf" || return 1
        rm -f "$pip_conf" || return 1
        changed=1
    fi
    if [[ "$delete_pip" == "1" ]]; then
        if [[ -e "$pip_conf" ]]; then
            backup_path "$pip_conf" || return 1
            rm -f "$pip_conf" || return 1
            changed=1
        fi
    else
        mkdir -p "$pip_dir" || return 1
        local rc=0
        printf '%s' "$content" | _mirror_write_auto "$pip_conf" 0644 || rc=$?
        if [[ "$rc" -eq 2 ]]; then
            return 1
        elif [[ "$rc" -eq 0 ]]; then
            changed=1
        fi
    fi
    MIRROR_LAST_CHANGED=$changed
    return 0
}

_mirror_npm_target() {
    local policy="$1"
    if [[ "$policy" == "official" ]]; then
        printf 'https://registry.npmjs.org/'
    else
        printf 'https://registry.npmmirror.com'
    fi
}

_mirror_npm_desired_content() {
    local file="$1" target="$2" line
    local -a kept=()
    if [[ -r "$file" ]]; then
        while IFS= read -r line || [[ -n "$line" ]]; do
            if [[ "$line" =~ ^[[:space:]]*registry[[:space:]]*= ]]; then
                continue
            fi
            kept+=("${line%$'\r'}")
        done < "$file"
    fi
    kept+=("registry=$target")
    printf '%s\n' "${kept[@]}"
}

mirror_npm_apply() {
    local policy changed=0 plan_only
    policy="$(mirror_policy)"
    if [[ "$policy" == "keep" ]]; then
        MIRROR_LAST_CHANGED=0
        return 0
    fi
    plan_only="${SETUP_MIRROR_PLAN_ONLY:-0}"
    local file="$HOME/.npmrc"
    local target
    target="$(_mirror_npm_target "$policy")"
    local content
    content="$(_mirror_npm_desired_content "$file" "$target")"

    if [[ "$plan_only" == "1" ]]; then
        if [[ -L "$file" ]]; then
            MIRROR_LAST_CHANGED=1
            return 0
        fi
        local rc=0
        MIRROR_LAST_CHANGED=0
        printf '%s' "$content" | _mirror_write_auto "$file" 0600 || rc=$?
        if [[ "$rc" -eq 0 ]]; then MIRROR_LAST_CHANGED=1
        elif [[ "$rc" -eq 2 ]]; then return 1
        fi
        return 0
    fi
    if [[ -L "$file" ]]; then
        backup_path "$file" || return 1
        rm -f "$file" || return 1
        changed=1
    fi
    local rc=0
    printf '%s' "$content" | _mirror_write_auto "$file" 0600 || rc=$?
    if [[ "$rc" -eq 2 ]]; then
        return 1
    elif [[ "$rc" -eq 0 ]]; then
        changed=1
    fi
    MIRROR_LAST_CHANGED=$changed
    return 0
}

_mirror_cargo_official_content() {
    cat <<'EOF'
[source.crates-io]
# official crates.io (no mirror override)

[net]
git-fetch-with-cli = true
EOF
}

_mirror_cargo_managed_sections() {
    cat <<'EOF'
registry
source.crates-io
source.rsproxy
source.rsproxy-sparse
source.tuna
source.ustc
source.aliyun
source.rustcc
registries.rsproxy
registries.rsproxy-sparse
registries.tuna
registries.ustc
registries.aliyun
registries.rustcc
net
EOF
}

_mirror_cargo_custom_lines() {
    local file="$1" line section="" in_managed=0
    local -A managed=()
    while IFS= read -r s; do managed["$s"]=1; done < <(_mirror_cargo_managed_sections)
    [[ -r "$file" ]] || return 0
    while IFS= read -r line || [[ -n "$line" ]]; do
        line="${line%$'\r'}"
        if [[ "$line" =~ ^[[:space:]]*\[([^]]+)\][[:space:]]*$ ]]; then
            section="${BASH_REMATCH[1]}"
            if [[ -n "${managed[$section]+x}" ]]; then
                in_managed=1
            else
                in_managed=0
                printf '%s\n' "$line"
            fi
            continue
        fi
        [[ "$in_managed" == "1" ]] && continue
        [[ -z "${line//[[:space:]]/}" || "$line" =~ ^[[:space:]]*# ]] && continue
        printf '%s\n' "$line"
    done < "$file"
}

mirror_cargo_apply() {
    local policy changed=0 plan_only
    policy="$(mirror_policy)"
    if [[ "$policy" == "keep" ]]; then
        MIRROR_LAST_CHANGED=0
        return 0
    fi
    plan_only="${SETUP_MIRROR_PLAN_ONLY:-0}"
    local cargo_dir="${CARGO_HOME:-$HOME/.cargo}"
    local file="$cargo_dir/config.toml"
    local template="$SETUP_REPO_ROOT/provision/templates/cargo-config.toml"
    [[ -r "$template" ]] || { setup_log_error "missing cargo template"; return 1; }
    local custom content
    custom="$(_mirror_cargo_custom_lines "$file")"
    if [[ "$policy" == "cn" ]]; then
        content="$(cat "$template")"
        if [[ -n "$custom" ]]; then
            content+=$'\n'"$custom"
        fi
    else
        content="$(_mirror_cargo_official_content)"
        if [[ -n "$custom" ]]; then
            content+=$'\n'"$custom"
        fi
    fi
    if [[ "$plan_only" == "1" ]]; then
        if [[ -L "$file" ]]; then
            MIRROR_LAST_CHANGED=1
            return 0
        fi
        local rc=0
        MIRROR_LAST_CHANGED=0
        printf '%s' "$content" | _mirror_write_auto "$file" 0644 || rc=$?
        if [[ "$rc" -eq 0 ]]; then MIRROR_LAST_CHANGED=1
        elif [[ "$rc" -eq 2 ]]; then return 1
        fi
        return 0
    fi
    if [[ -L "$file" ]]; then
        backup_path "$file" || return 1
        rm -f "$file" || return 1
        changed=1
    fi
    mkdir -p "$cargo_dir" || return 1
    local rc=0
    printf '%s' "$content" | _mirror_write_auto "$file" 0644 || rc=$?
    if [[ "$rc" -eq 2 ]]; then
        return 1
    elif [[ "$rc" -eq 0 ]]; then
        changed=1
    fi
    MIRROR_LAST_CHANGED=$changed
    return 0
}

_mirror_env_content() {
    local policy host
    policy="$(mirror_policy)"
    host="$(mirror_apt_host)"
    cat <<EOF
# Generated by setup.sh; mirror policy: ${policy}
__setup_dirs_all="\$HOME/.local/bin:\$HOME/.cargo/bin:\$HOME/go/bin:\$HOME/.local/go/bin:/home/linuxbrew/.linuxbrew/bin:/home/linuxbrew/.linuxbrew/sbin:\$HOME/.linuxbrew/bin:\$HOME/.linuxbrew/sbin:\${PATH:-}"
__setup_new_path=""
while [ -n "\$__setup_dirs_all" ]; do
    __setup_dir="\${__setup_dirs_all%%:*}"
    case "\$__setup_dirs_all" in
        *:*) __setup_dirs_all="\${__setup_dirs_all#*:}" ;;
        *) __setup_dirs_all="" ;;
    esac
    [ -n "\$__setup_dir" ] || continue
    case ":\$__setup_new_path:" in
        *":\$__setup_dir:"*) continue ;;
    esac
    __setup_new_path="\${__setup_new_path:+\$__setup_new_path:}\$__setup_dir"
done
PATH="\$__setup_new_path"
unset __setup_dirs_all __setup_new_path __setup_dir
export PATH
EOF
    if [[ "$policy" == "official" ]]; then
        cat <<'EOF'
export RUSTUP_DIST_SERVER="https://static.rust-lang.org"
export RUSTUP_UPDATE_ROOT="https://static.rust-lang.org/rustup"
unset HOMEBREW_BREW_GIT_REMOTE HOMEBREW_CORE_GIT_REMOTE HOMEBREW_BOTTLE_DOMAIN HOMEBREW_API_DOMAIN HOMEBREW_CASK_GIT_REMOTE
export GOPROXY="https://proxy.golang.org,direct"
EOF
    else
        cat <<EOF
export RUSTUP_DIST_SERVER="https://rsproxy.cn"
export RUSTUP_UPDATE_ROOT="https://rsproxy.cn/rustup"
export HOMEBREW_BREW_GIT_REMOTE="https://${host}/brew.git"
export HOMEBREW_CORE_GIT_REMOTE="https://${host}/homebrew-core.git"
export HOMEBREW_BOTTLE_DOMAIN="https://${host}/homebrew-bottles"
export HOMEBREW_API_DOMAIN="https://${host}/homebrew-bottles/api"
export HOMEBREW_CASK_GIT_REMOTE="https://${host}/homebrew-cask.git"
export GOPROXY="https://goproxy.cn,direct"
EOF
    fi
}

mirror_env_apply() {
    local policy changed=0 plan_only
    policy="$(mirror_policy)"
    if [[ "$policy" == "keep" ]]; then
        MIRROR_LAST_CHANGED=0
        return 0
    fi
    plan_only="${SETUP_MIRROR_PLAN_ONLY:-0}"
    local dir="$SETUP_CONFIG_DIR"
    local file="$dir/env.sh"
    local content
    content="$(_mirror_env_content)"
    if [[ "$plan_only" == "1" ]]; then
        local rc=0
        MIRROR_LAST_CHANGED=0
        printf '%s' "$content" | _mirror_write_auto "$file" 0644 || rc=$?
        if [[ "$rc" -eq 0 ]]; then MIRROR_LAST_CHANGED=1
        elif [[ "$rc" -eq 2 ]]; then return 1
        fi
        return 0
    fi
    mkdir -p "$dir" || return 1
    local rc=0
    printf '%s' "$content" | _mirror_write_auto "$file" 0644 || rc=$?
    if [[ "$rc" -eq 2 ]]; then
        return 1
    elif [[ "$rc" -eq 0 ]]; then
        changed=1
    fi
    MIRROR_LAST_CHANGED=$changed
    return 0
}
