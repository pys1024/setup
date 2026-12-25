#!/usr/bin/env bash
# Mirror configuration task.
# shellcheck shell=bash

_mirrors_report_keep() {
    local sources_list="${SETUP_APT_SOURCES_LIST:-/etc/apt/sources.list}"
    local sources_dir="${SETUP_APT_SOURCES_DIR:-/etc/apt/sources.list.d}"
    local deb822="$sources_dir/ubuntu.sources"
    local apt_v="unset" pip_v="unset" npm_v="unset" cargo_v="unset" env_v="unset"
    local f
    for f in "$sources_list" "$deb822"; do
        if [[ -r "$f" ]]; then
            apt_v="$(grep -hoE 'https?://[^[:space:]]+' "$f" 2>/dev/null | head -n 1 || true)"
            [[ -n "$apt_v" ]] && break
        fi
    done
    local pip_conf="$HOME/.config/pip/pip.conf"
    [[ -n "${XDG_CONFIG_HOME:-}" ]] && pip_conf="$XDG_CONFIG_HOME/pip/pip.conf"
    if [[ -r "$pip_conf" ]]; then
        pip_v="$(grep -E '^[[:space:]]*index-url[[:space:]]*=' "$pip_conf" 2>/dev/null | head -n 1 | sed -E 's/^[^=]*=[[:space:]]*//' || true)"
        [[ -n "$pip_v" ]] || pip_v="unset"
    fi
    if [[ -r "$HOME/.npmrc" ]]; then
        npm_v="$(grep -E '^[[:space:]]*registry[[:space:]]*=' "$HOME/.npmrc" 2>/dev/null | head -n 1 | sed -E 's/^[^=]*=[[:space:]]*//' || true)"
        [[ -n "$npm_v" ]] || npm_v="unset"
    fi
    if [[ -r "${CARGO_HOME:-$HOME/.cargo}/config.toml" ]]; then
        cargo_v="$(grep -E '^[[:space:]]*replace-with[[:space:]]*=' "${CARGO_HOME:-$HOME/.cargo}/config.toml" 2>/dev/null | head -n 1 | sed -E 's/^[^=]*=[[:space:]]*//' || true)"
        [[ -n "$cargo_v" ]] || cargo_v="official"
    fi
    if [[ -r "$SETUP_CONFIG_DIR/env.sh" ]]; then
        env_v="$(grep -E '^export (GOPROXY|RUSTUP_DIST_SERVER)=' "$SETUP_CONFIG_DIR/env.sh" 2>/dev/null | head -n 1 || true)"
        [[ -n "$env_v" ]] || env_v="unset"
    fi
    report_set_mirror apt "${apt_v:-unset}" 1
    report_set_mirror pip "${pip_v:-unset}" 1
    report_set_mirror npm "${npm_v:-unset}" 1
    report_set_mirror cargo "${cargo_v:-unset}" 1
    report_set_mirror rustup "${env_v:-unset}" 1
    report_set_mirror brew "${env_v:-unset}" 1
    report_set_mirror go "${env_v:-unset}" 1
}

_mirrors_report_status() {
    local policy="$1" apt_ok="$2" pip_ok="$3" npm_ok="$4" cargo_ok="$5" rust_ok="$6" brew_ok="$7" go_ok="$8"
    local host apt_v pip_v npm_v cargo_v rust_v brew_v go_v custom
    host="$(mirror_apt_host)"
    if [[ "$policy" == "official" ]]; then
        apt_v="official"
        pip_v="official"
        npm_v="https://registry.npmjs.org/"
        cargo_v="official"
        rust_v="static.rust-lang.org"
        brew_v="official"
        go_v="proxy.golang.org"
    else
        apt_v="${SETUP_MIRROR_PROFILE:-ustc} (${host}/ubuntu)"
        custom="$(mirror_config_get SETUP_MIRROR_APT_URI "")"
        [[ -n "$custom" ]] && apt_v="internal (${custom})"
        pip_v="tuna"
        custom="$(mirror_config_get SETUP_MIRROR_PIP_INDEX_URL "")"
        [[ -n "$custom" ]] && pip_v="$custom"
        npm_v="https://registry.npmmirror.com"
        custom="$(mirror_config_get SETUP_MIRROR_NPM_REGISTRY "")"
        [[ -n "$custom" ]] && npm_v="$custom"
        cargo_v="rsproxy-sparse"
        custom="$(mirror_config_get SETUP_MIRROR_CARGO_INDEX "")"
        [[ -n "$custom" ]] && cargo_v="internal (${custom})"
        rust_v="rsproxy"
        custom="$(mirror_config_get SETUP_MIRROR_RUSTUP_DIST_SERVER "")"
        [[ -n "$custom" ]] && rust_v="$custom"
        brew_v="${SETUP_MIRROR_PROFILE:-ustc}"
        custom="$(mirror_config_get SETUP_MIRROR_BREW_BASE_URL "")"
        [[ -n "$custom" ]] && brew_v="$custom"
        go_v="goproxy.cn"
        custom="$(mirror_config_get SETUP_MIRROR_GOPROXY "")"
        [[ -n "$custom" ]] && go_v="$custom"
    fi
    report_set_mirror apt "$apt_v" "$apt_ok"
    report_set_mirror pip "$pip_v" "$pip_ok"
    report_set_mirror npm "$npm_v" "$npm_ok"
    report_set_mirror cargo "$cargo_v" "$cargo_ok"
    report_set_mirror rustup "$rust_v" "$rust_ok"
    report_set_mirror brew "$brew_v" "$brew_ok"
    report_set_mirror go "$go_v" "$go_ok"
}

task_mirrors_check() {
    local policy
    policy="$(mirror_policy)"
    if [[ "$policy" == "keep" ]]; then
        _mirrors_report_keep
        TASK_DETAIL="mirror policy: keep (detected current values; no changes)"
        return 0
    fi

    local apt_changed pip_changed npm_changed cargo_changed env_changed rc
    SETUP_MIRROR_PLAN_ONLY=1
    rc=0; mirror_apt_apply || rc=$?; apt_changed="${MIRROR_LAST_CHANGED:-0}"
    [[ "$rc" -eq 0 ]] || { unset SETUP_MIRROR_PLAN_ONLY; TASK_DETAIL="apt mirror plan failed"; return 1; }
    rc=0; mirror_pip_apply || rc=$?; pip_changed="${MIRROR_LAST_CHANGED:-0}"
    [[ "$rc" -eq 0 ]] || { unset SETUP_MIRROR_PLAN_ONLY; TASK_DETAIL="pip mirror plan failed"; return 1; }
    rc=0; mirror_npm_apply || rc=$?; npm_changed="${MIRROR_LAST_CHANGED:-0}"
    [[ "$rc" -eq 0 ]] || { unset SETUP_MIRROR_PLAN_ONLY; TASK_DETAIL="npm mirror plan failed"; return 1; }
    rc=0; mirror_cargo_apply || rc=$?; cargo_changed="${MIRROR_LAST_CHANGED:-0}"
    [[ "$rc" -eq 0 ]] || { unset SETUP_MIRROR_PLAN_ONLY; TASK_DETAIL="cargo mirror plan failed"; return 1; }
    rc=0; mirror_env_apply || rc=$?; env_changed="${MIRROR_LAST_CHANGED:-0}"
    unset SETUP_MIRROR_PLAN_ONLY
    [[ "$rc" -eq 0 ]] || { TASK_DETAIL="env mirror plan failed"; return 1; }

    local apt_ok=1 pip_ok=1 npm_ok=1 cargo_ok=1 rust_ok=1 brew_ok=1 go_ok=1 changed=""
    [[ "$apt_changed" == "1" ]] && { apt_ok=0; changed+="apt "; }
    [[ "$pip_changed" == "1" ]] && { pip_ok=0; changed+="pip "; }
    [[ "$npm_changed" == "1" ]] && { npm_ok=0; changed+="npm "; }
    [[ "$cargo_changed" == "1" ]] && { cargo_ok=0; changed+="cargo "; }
    if [[ "$env_changed" == "1" ]]; then
        rust_ok=0; brew_ok=0; go_ok=0; changed+="env(rustup/brew/go) "
    fi
    _mirrors_report_status "$policy" "$apt_ok" "$pip_ok" "$npm_ok" "$cargo_ok" "$rust_ok" "$brew_ok" "$go_ok"
    if [[ -n "$changed" ]]; then
        TASK_DETAIL="mirror config needs update: ${changed% }"
        return 1
    fi
    TASK_DETAIL="mirror config already compliant (policy=${policy})"
    return 0
}

task_mirrors_apply() {
    local policy
    policy="$(mirror_policy)"
    if [[ "$policy" == "keep" ]]; then
        _mirrors_report_keep
        TASK_DETAIL="mirror policy: keep (detected current values; no changes)"
        TASK_RESULT_STATUS="OK"
        return 0
    fi
    unset SETUP_MIRROR_PLAN_ONLY
    local changed=0 failed="" rc  apt_ok=1 pip_ok=1 npm_ok=1 cargo_ok=1 env_ok=1
    rc=0; mirror_apt_apply || rc=$?
    if [[ "$rc" -ne 0 ]]; then failed+="apt "; apt_ok=0; else [[ "${MIRROR_LAST_CHANGED:-0}" == "1" ]] && changed=1; fi
    rc=0; mirror_pip_apply || rc=$?
    if [[ "$rc" -ne 0 ]]; then failed+="pip "; pip_ok=0; else [[ "${MIRROR_LAST_CHANGED:-0}" == "1" ]] && changed=1; fi
    rc=0; mirror_npm_apply || rc=$?
    if [[ "$rc" -ne 0 ]]; then failed+="npm "; npm_ok=0; else [[ "${MIRROR_LAST_CHANGED:-0}" == "1" ]] && changed=1; fi
    rc=0; mirror_cargo_apply || rc=$?
    if [[ "$rc" -ne 0 ]]; then failed+="cargo "; cargo_ok=0; else [[ "${MIRROR_LAST_CHANGED:-0}" == "1" ]] && changed=1; fi
    rc=0; mirror_env_apply || rc=$?
    if [[ "$rc" -ne 0 ]]; then failed+="env "; env_ok=0; else [[ "${MIRROR_LAST_CHANGED:-0}" == "1" ]] && changed=1; fi

    _mirrors_report_status "$policy" "$apt_ok" "$pip_ok" "$npm_ok" "$cargo_ok" "$env_ok" "$env_ok" "$env_ok"
    if [[ -n "$failed" ]]; then
        TASK_DETAIL="mirror apply failed: ${failed% }"
        return 1
    fi
    if [[ "$changed" -eq 1 ]]; then
        TASK_RESULT_STATUS="CONFIGURED"
        TASK_DETAIL="mirror config applied (policy=${policy})"
    else
        TASK_RESULT_STATUS="OK"
        TASK_DETAIL="mirror config already up to date (policy=${policy})"
    fi
    return 0
}

task_register mirrors mirrors 1 "system,dotfiles,shell" "Configure apt/pip/npm/cargo/rustup/brew/go mirrors and shell env" 1
