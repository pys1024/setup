#!/usr/bin/env bash
# Proxy chain: Clash Verge Rev (Ubuntu desktop only), proxychains4, privoxy.
# shellcheck shell=bash

PROXY_PENDING_DETAIL=""

_proxy_etc_dir() {
    printf '%s' "${SETUP_ETC_DIR:-/etc}"
}

_proxy_root_flag() {
    local file="$1"
    if [[ -w "$(dirname "$file")" && ( ! -e "$file" || -w "$file" ) ]]; then
        printf '0'
    else
        printf '1'
    fi
}

_proxy_file_same() {
    local file="$1" content="$2" use_root="${3:-0}"
    if [[ ! -e "$file" ]]; then
        return 1
    elif [[ -r "$file" ]]; then
        printf '%s' "$content" | cmp -s - "$file"
    elif [[ "$use_root" == "1" ]]; then
        run_root test -f "$file" 2>/dev/null && printf '%s' "$content" | cmp -s - <(run_root cat "$file" 2>/dev/null)
    else
        return 1
    fi
}

_proxy_restore_file() {
    local file="$1" old_copy="$2" use_root="${3:-0}" mode
    mode="$(stat -c '%a' "$old_copy" 2>/dev/null || echo 644)"
    if [[ "$use_root" == "1" ]]; then
        run_root install -m "$mode" "$old_copy" "$file"
    else
        cp -a "$old_copy" "$file"
    fi
}

_proxy_proxychains_snippet() {
    local host="$1" port="$2" template content
    template="$SETUP_REPO_ROOT/provision/templates/proxychains4.conf"
    [[ -r "$template" ]] || return 1
    content="$(cat "$template")"
    content="${content//__CLASH_HOST__/$host}"
    content="${content//__CLASH_PORT__/$port}"
    printf '%s' "$content"
}

_proxy_proxychains_new_content() {
    local host="$1" port="$2" file="$3"
    local snippet preserved="" line in_block=0 skip_proxy=0
    snippet="$(_proxy_proxychains_snippet "$host" "$port")" || return 1
    snippet="${snippet%$'\n'}"
    if [[ -f "$file" ]]; then
        while IFS= read -r line || [[ -n "$line" ]]; do
            line="${line%$'\r'}"
            if [[ "$line" == "# >>> setup:proxychains >>>" ]]; then
                in_block=1
                continue
            fi
            if [[ "$in_block" == "1" ]]; then
                [[ "$line" == "# <<< setup:proxychains <<<" ]] && in_block=0
                continue
            fi
            if [[ "$line" =~ ^[[:space:]]*\[ProxyList\] ]]; then
                skip_proxy=1
                continue
            fi
            if [[ "$skip_proxy" == "1" ]]; then
                continue
            fi
            if [[ "$line" =~ ^[[:space:]]*(strict_chain|dynamic_chain|random_chain|proxy_dns|remote_dns_subnet|tcp_read_time_out|tcp_connect_time_out)([[:space:]]|$) ]]; then
                continue
            fi
            preserved+="$line"$'\n'
        done < "$file"
    fi
    printf '%s# >>> setup:proxychains >>>\n%s\n# <<< setup:proxychains <<<\n' "$preserved" "$snippet"
}

proxychains_apply() {
    local host="$1" port="$2"
    local file="$(_proxy_etc_dir)/proxychains4.conf"
    local content root rc=0 plan_only="${SETUP_PROXY_PLAN_ONLY:-0}"
    PROXY_LAST_CHANGED=0
    content="$(_proxy_proxychains_new_content "$host" "$port" "$file")" || return 1
    root="$(_proxy_root_flag "$file")"
    if [[ "$plan_only" == "1" ]]; then
        if _proxy_file_same "$file" "$content" "$root"; then
            PROXY_LAST_CHANGED=0
        else
            PROXY_LAST_CHANGED=1
        fi
        return 0
    fi
    printf '%s' "$content" | write_if_changed "$file" 0644 "$root" || rc=$?
    if [[ "$rc" -eq 0 ]]; then
        PROXY_LAST_CHANGED=1
        return 0
    elif [[ "$rc" -eq 1 ]]; then
        PROXY_LAST_CHANGED=0
        return 0
    fi
    return 1
}

_proxy_privoxy_snippet() {
    local host="$1" port="$2" template content
    template="$SETUP_REPO_ROOT/provision/templates/privoxy-config.snippet"
    [[ -r "$template" ]] || return 1
    content="$(cat "$template")"
    content="${content//__CLASH_HOST__/$host}"
    content="${content//__CLASH_PORT__/$port}"
    printf '%s' "$content"
}

_proxy_privoxy_new_content() {
    local host="$1" port="$2" file="$3"
    local snippet preserved="" line in_block=0
    snippet="$(_proxy_privoxy_snippet "$host" "$port")" || return 1
    snippet="${snippet%$'\n'}"
    if [[ -f "$file" ]]; then
        while IFS= read -r line || [[ -n "$line" ]]; do
            line="${line%$'\r'}"
            if [[ "$line" == "# >>> setup:privoxy >>>" ]]; then
                in_block=1
                continue
            fi
            if [[ "$in_block" == "1" ]]; then
                [[ "$line" == "# <<< setup:privoxy <<<" ]] && in_block=0
                continue
            fi
            if [[ "$line" =~ ^[[:space:]]*listen-address[[:space:]]+(127\.0\.0\.1:8118|\[::1\]:8118)[[:space:]]*$ ]]; then
                continue
            fi
            if [[ "$line" =~ ^[[:space:]]*forward[[:space:]]+/[[:space:]]+ ]]; then
                continue
            fi
            preserved+="$line"$'\n'
        done < "$file"
    fi
    printf '%s# >>> setup:privoxy >>>\n%s\n# <<< setup:privoxy <<<\n' "$preserved" "$snippet"
}

_proxy_privoxy_config_test() {
    local file="$1" output="" rc=0
    PROXY_CONFIG_TEST_OUTPUT=""
    if [[ "${EUID:-$(id -u)}" -eq 0 ]]; then
        if command_exists runuser && id -u privoxy >/dev/null 2>&1; then
            output="$(setup_exec_logged "privoxy-config-test: " runuser -u privoxy -- privoxy --config-test "$file" 2>&1)" || rc=$?
        else
            output="$(setup_exec_logged "privoxy-config-test: " privoxy --config-test "$file" 2>&1)" || rc=$?
        fi
    elif command_exists sudo && id -u privoxy >/dev/null 2>&1; then
        output="$(setup_exec_logged "privoxy-config-test: " run_root -u privoxy privoxy --config-test "$file" 2>&1)" || rc=$?
    else
        output="$(setup_exec_logged "privoxy-config-test: " privoxy --config-test "$file" 2>&1)" || rc=$?
    fi
    if [[ "$rc" -ne 0 ]]; then
        PROXY_CONFIG_TEST_OUTPUT="$(printf '%s' "$output" | tr '\n' ' ' | cut -c1-400)"
        return 1
    fi
    return 0
}

privoxy_apply() {
    local host="$1" port="$2"
    local file="$(_proxy_etc_dir)/privoxy/config"
    local content root rc=0 plan_only="${SETUP_PROXY_PLAN_ONLY:-0}" changed=0
    local old_copy="" had_file=0
    PROXY_LAST_CHANGED=0
    PROXY_PENDING_DETAIL=""
    content="$(_proxy_privoxy_new_content "$host" "$port" "$file")" || return 1
    root="$(_proxy_root_flag "$file")"
    if [[ "$plan_only" == "1" ]]; then
        if _proxy_file_same "$file" "$content" "$root"; then
            PROXY_LAST_CHANGED=0
        else
            PROXY_LAST_CHANGED=1
        fi
        return 0
    fi

    if [[ -f "$file" || -L "$file" ]]; then
        had_file=1
        old_copy="$(mktemp)" || return 1
        if ! cp -a "$file" "$old_copy" 2>/dev/null; then
            if ! run_root cp -a "$file" "$old_copy"; then
                rm -f "$old_copy"
                return 1
            fi
        fi
    fi

    printf '%s' "$content" | write_if_changed "$file" 0644 "$root" || rc=$?
    if [[ "$rc" -eq 2 ]]; then
        [[ -n "$old_copy" ]] && rm -f "$old_copy"
        return 1
    elif [[ "$rc" -eq 0 ]]; then
        changed=1
    fi

    if command_exists privoxy; then
        if ! _proxy_privoxy_config_test "$file"; then
            setup_log_error "privoxy config test failed; rolling back $file${PROXY_CONFIG_TEST_OUTPUT:+: $PROXY_CONFIG_TEST_OUTPUT}"
            if [[ "$had_file" == "1" ]]; then
                _proxy_restore_file "$file" "$old_copy" "$root" || true
                [[ -n "$old_copy" ]] && rm -f "$old_copy"
            else
                if [[ "$root" == "1" ]]; then run_root rm -f "$file"; else rm -f "$file"; fi
            fi
            PROXY_LAST_CHANGED=0
            return 1
        fi
    fi
    [[ -n "$old_copy" ]] && rm -f "$old_copy"

    if [[ "${HAS_SYSTEMD_SYSTEM:-0}" == "1" ]]; then
        run_root systemctl enable privoxy >/dev/null 2>&1 || true
        if [[ "$changed" == "1" ]]; then
            if ! run_root systemctl restart privoxy >/dev/null 2>&1; then
                PROXY_PENDING_DETAIL="start/restart privoxy manually: sudo systemctl restart privoxy"
                return 3
            fi
        elif ! run_root systemctl is-active --quiet privoxy >/dev/null 2>&1; then
            if ! run_root systemctl start privoxy >/dev/null 2>&1; then
                PROXY_PENDING_DETAIL="start privoxy manually: sudo systemctl start privoxy"
                return 3
            fi
        fi
    else
        if command_exists service; then
            if ! run_root service privoxy start >/dev/null 2>&1; then
                if ! port_tcp_open 127.0.0.1 8118; then
                    PROXY_PENDING_DETAIL="start privoxy manually: sudo service privoxy start"
                    return 3
                fi
            fi
        else
            PROXY_PENDING_DETAIL="start privoxy manually (service/systemd unavailable)"
            return 3
        fi
    fi
    PROXY_LAST_CHANGED=$changed
    return 0
}

proxy_detect_state() {
    local host="" port="" url=""
    if [[ -n "${CLASH_MIXED_PORT:-}" ]]; then
        port="$CLASH_MIXED_PORT"
    else
        port="$(secrets_get CLASH_MIXED_PORT 2>/dev/null || true)"
    fi
    [[ -n "$port" ]] || port="7897"

    if [[ -n "${CLASH_HOST:-}" ]]; then
        host="$CLASH_HOST"
    else
        host="$(secrets_get CLASH_HOST 2>/dev/null || true)"
    fi
    if [[ -z "$host" && "${IS_WSL:-0}" == "1" ]]; then
        local -a candidates=()
        local c ns gw
        if [[ -r /etc/resolv.conf ]]; then
            ns="$(awk '/^nameserver[[:space:]]/{print $2; exit}' /etc/resolv.conf 2>/dev/null || true)"
            [[ -n "$ns" ]] && candidates+=("$ns")
        fi
        if command_exists ip; then
            gw="$(ip route show default 2>/dev/null | awk '/default/{print $3; exit}' || true)"
            [[ -n "$gw" ]] && candidates+=("$gw")
        fi
        candidates+=("host.docker.internal")
        for c in "${candidates[@]}"; do
            if port_tcp_open "$c" "$port"; then
                host="$c"
                break
            fi
        done
        if [[ -z "$host" && "${#candidates[@]}" -gt 0 ]]; then
            host="${candidates[0]}"
        fi
    fi
    [[ -n "$host" ]] || host="127.0.0.1"

    PROXY_CLASH_HOST="$host"
    PROXY_CLASH_PORT="$port"
    if port_tcp_open "$host" "$port"; then
        PROXY_CLASH_READY=1
    else
        PROXY_CLASH_READY=0
    fi
    if port_tcp_open 127.0.0.1 8118; then
        PROXY_PRIVOXY_READY=1
    else
        PROXY_PRIVOXY_READY=0
    fi
    if url="$(secrets_get CLASH_PROFILE_URL 2>/dev/null)" && [[ -n "$url" ]]; then
        PROXY_PROFILE_CONFIGURED=1
    else
        PROXY_PROFILE_CONFIGURED=0
    fi
    export PROXY_CLASH_HOST PROXY_CLASH_PORT PROXY_CLASH_READY PROXY_PRIVOXY_READY PROXY_PROFILE_CONFIGURED
}

_proxy_clash_installed() {
    if command_exists clash-verge; then
        return 0
    fi
    local status
    status="$(dpkg-query -W -f='${Status}' clash-verge 2>/dev/null || true)"
    [[ "$status" == "install ok installed" ]]
}

_proxy_clash_arch() {
    case "${ARCH:-$(uname -m)}" in
        x86_64|amd64) printf 'amd64' ;;
        aarch64|arm64) printf 'arm64' ;;
        *) printf '%s' "${ARCH:-$(uname -m)}" ;;
    esac
}

_proxy_clash_cache_path() {
    local arch
    arch="$(_proxy_clash_arch)"
    printf '%s/downloads/clash-verge_%s.deb' "$SETUP_CACHE_DIR" "$arch"
}

_proxy_clash_url() {
    local arch
    arch="$(_proxy_clash_arch)"
    if [[ -n "${CLASH_VERGE_DEB_URL:-}" ]]; then
        printf '%s' "$CLASH_VERGE_DEB_URL"
        return 0
    fi
    if [[ -n "${CLASH_VERGE_VERSION:-}" ]]; then
        printf 'https://github.com/clash-verge-rev/clash-verge-rev/releases/download/v%s/clash-verge_%s_%s.deb' \
            "$CLASH_VERGE_VERSION" "$CLASH_VERGE_VERSION" "$arch"
        return 0
    fi
    local api="https://api.github.com/repos/clash-verge-rev/clash-verge-rev/releases/latest"
    local json url=""
    json="$(setup_curl_fetch "$api" 2>/dev/null || true)"
    url="$(printf '%s' "$json" | grep -oE "https://[^\"]+_${arch}\\.deb" | head -n 1 || true)"
    [[ -n "$url" ]] || return 1
    printf '%s' "$url"
}

_proxy_clash_install() {
    local cache deb url
    cache="$(_proxy_clash_cache_path)"
    if [[ -s "$cache" ]]; then
        deb="$cache"
    else
        url="$(_proxy_clash_url)" || return 1
        deb="$(download_cached "$url" "clash-verge_$(_proxy_clash_arch).deb")" || return 1
    fi
    setup_log_info "Installing Clash Verge (.deb): $deb"
    run_root env DEBIAN_FRONTEND=noninteractive apt-get install -y "$deb"
}

_proxy_clash_autostart_apply() {
    [[ "${IS_DESKTOP:-0}" == "1" && "${IS_WSL:-0}" != "1" ]] || return 0
    local file="$HOME/.config/autostart/Clash Verge.desktop"
    local content
    content="$(cat <<'EOF'
[Desktop Entry]
Type=Application
Version=1.0
Name=Clash Verge
Comment=Clash Verge startup script
Exec=/usr/bin/clash-verge 
StartupNotify=false
Terminal=false
EOF
)"
    local rc=0
    printf '%s' "$content" | write_if_changed "$file" 0644 0 || rc=$?
    [[ "$rc" -le 1 ]]
}

_proxy_pending_detail() {
    local host="$1" port="$2" secrets_path
    secrets_path="${SETUP_SECRETS_FILE:-$SETUP_CONFIG_DIR/secrets.env}"
    if [[ "${PROXY_PROFILE_CONFIGURED:-0}" == "1" ]]; then
        printf 'Clash Verge profile URL is configured; open Clash Verge, import/activate the profile, and make mixed-port %s:%s listen' "$host" "$port"
    else
        printf 'Clash Verge profile not configured; set CLASH_PROFILE_URL in %s or import/activate a profile in Clash Verge GUI (mixed-port %s:%s), then re-run' "$secrets_path" "$host" "$port"
    fi
}

_proxy_report_tools() {
    local cstatus="missing" ppath pcpath
    if [[ "${IS_WSL:-0}" == "1" ]]; then
        report_add_tool clash-verge "-" "skipped" "-" "windows-host"
    else
        if _proxy_clash_installed; then cstatus="ready"; fi
        report_add_tool clash-verge "-" "$cstatus" "$(setup_command_path clash-verge 2>/dev/null || echo -)" "deb"
    fi
    pcpath="$(setup_command_path proxychains4 2>/dev/null || setup_command_path proxychains 2>/dev/null || echo -)"
    ppath="$(setup_command_path privoxy 2>/dev/null || echo -)"
    if [[ "$pcpath" != "-" ]]; then report_add_tool proxychains4 "-" "ready" "$pcpath" "apt"; else report_add_tool proxychains4 "-" "missing" "-" "apt"; fi
    if [[ "$ppath" != "-" ]]; then report_add_tool privoxy "-" "ready" "$ppath" "apt"; else report_add_tool privoxy "-" "missing" "-" "apt"; fi
    if [[ "${PROXY_CLASH_READY:-0}" == "1" ]]; then
        report_add_tool clash-port "${PROXY_CLASH_HOST}:${PROXY_CLASH_PORT}" "ready" "-" "tcp"
    else
        report_add_tool clash-port "${PROXY_CLASH_HOST}:${PROXY_CLASH_PORT}" "pending" "-" "tcp"
    fi
    if [[ "${PROXY_PRIVOXY_READY:-0}" == "1" ]]; then
        report_add_tool privoxy-port "127.0.0.1:8118" "ready" "-" "tcp"
    else
        report_add_tool privoxy-port "127.0.0.1:8118" "pending" "-" "tcp"
    fi
    if command_exists git; then
        local gitproxy
        gitproxy="$(git config --get http.proxy 2>/dev/null || true)"
        report_add_tool git-proxy "${gitproxy:-unset}" "configured" "-" "gitconfig"
    fi
    local mproxy_val="unset"
    if [[ -r "$HOME/.bash_func" ]]; then
        mproxy_val="$(awk '/^mproxy[[:space:]]*\(/{in_m=1} in_m && /export http_proxy=/{print; exit}' "$HOME/.bash_func" 2>/dev/null | sed -E 's/^.*export http_proxy=//; s/[[:space:]]+$//' || true)"
        [[ -n "$mproxy_val" ]] || mproxy_val="unset"
    fi
    report_add_tool mproxy "$mproxy_val" "configured" "-" "bash_func"
}

task_proxy_check() {
    proxy_detect_state
    local pc_rc=0 pv_rc=0 pc_changed pv_changed
    SETUP_PROXY_PLAN_ONLY=1
    proxychains_apply "$PROXY_CLASH_HOST" "$PROXY_CLASH_PORT" || pc_rc=$?
    pc_changed="${PROXY_LAST_CHANGED:-0}"
    privoxy_apply "$PROXY_CLASH_HOST" "$PROXY_CLASH_PORT" || pv_rc=$?
    pv_changed="${PROXY_LAST_CHANGED:-0}"
    unset SETUP_PROXY_PLAN_ONLY
    _proxy_report_tools
    if [[ "$pc_rc" -ne 0 || "$pv_rc" -ne 0 ]]; then
        TASK_DETAIL="failed to plan proxy config"
        return 1
    fi
    if [[ "${IS_WSL:-0}" == "1" ]]; then
        if [[ "$pc_changed" == "1" || "$pv_changed" == "1" ]]; then
            TASK_DETAIL="proxy config needs update for Windows host Clash ${PROXY_CLASH_HOST}:${PROXY_CLASH_PORT}"
            return 1
        fi
        if [[ "${PROXY_CLASH_READY:-0}" != "1" ]]; then
            TASK_DETAIL="Clash Verge on Windows host not reachable at ${PROXY_CLASH_HOST}:${PROXY_CLASH_PORT}; start Clash Verge on Windows, enable allow-lan/firewall, or set CLASH_HOST in secrets; re-run after fixing"
            return 3
        fi
        if [[ "${PROXY_PRIVOXY_READY:-0}" != "1" ]]; then
            TASK_DETAIL="privoxy is not listening on 127.0.0.1:8118; re-run to start service or start privoxy manually"
            return 1
        fi
        TASK_DETAIL="proxy ready (WSL -> Windows host ${PROXY_CLASH_HOST}:${PROXY_CLASH_PORT} -> privoxy 8118)"
        return 0
    fi

    if ! _proxy_clash_installed; then
        TASK_DETAIL="clash-verge is not installed"
        return 1
    fi
    if [[ "$pc_changed" == "1" || "$pv_changed" == "1" ]]; then
        TASK_DETAIL="proxy config needs update (proxychains4/privoxy)"
        return 1
    fi
    if [[ "${PROXY_CLASH_READY:-0}" != "1" ]]; then
        TASK_DETAIL="$(_proxy_pending_detail "$PROXY_CLASH_HOST" "$PROXY_CLASH_PORT")"
        return 3
    fi
    if [[ "${PROXY_PRIVOXY_READY:-0}" != "1" ]]; then
        TASK_DETAIL="privoxy is not listening on 127.0.0.1:8118; re-run to start service or start privoxy manually"
        return 1
    fi
    TASK_DETAIL="proxy ready (Clash ${PROXY_CLASH_HOST}:${PROXY_CLASH_PORT} -> privoxy 8118)"
    return 0
}

task_proxy_apply() {
    PROXY_PENDING_DETAIL=""
    proxy_detect_state
    local rc=0 pending=0 fail=0 detail=""

    if [[ "${IS_WSL:-0}" == "1" ]]; then
        if [[ -z "${CLASH_HOST:-}" ]] && ! secrets_get CLASH_HOST >/dev/null 2>&1; then
            if [[ "${SETUP_NON_INTERACTIVE:-0}" != "1" && -t 0 ]]; then
                ensure_secret CLASH_HOST "Windows host Clash address [${PROXY_CLASH_HOST}]: " "${PROXY_CLASH_HOST}" >/dev/null || true
                proxy_detect_state
            fi
        fi
        proxychains_apply "$PROXY_CLASH_HOST" "$PROXY_CLASH_PORT" || fail=1
        rc=0; privoxy_apply "$PROXY_CLASH_HOST" "$PROXY_CLASH_PORT" || rc=$?
        [[ "$rc" -eq 3 ]] && pending=1
        [[ "$rc" -eq 1 ]] && fail=1
        _proxy_report_tools
        proxy_detect_state
        if [[ "$fail" == "1" ]]; then
            TASK_DETAIL="failed to configure proxychains4/privoxy"
            return 1
        fi
        _proxy_report_tools
        if [[ "$pending" == "1" || "${PROXY_CLASH_READY:-0}" != "1" || "${PROXY_PRIVOXY_READY:-0}" != "1" ]]; then
            if [[ "${PROXY_CLASH_READY:-0}" != "1" ]]; then
                detail="Clash Verge on Windows host not reachable at ${PROXY_CLASH_HOST}:${PROXY_CLASH_PORT}; start Clash Verge on Windows, enable allow-lan/firewall, or set CLASH_HOST in secrets; re-run after fixing"
            elif [[ -n "$PROXY_PENDING_DETAIL" ]]; then
                detail="$PROXY_PENDING_DETAIL"
            else
                detail="privoxy is not listening on 127.0.0.1:8118; start/restart privoxy manually then re-run"
            fi
            TASK_DETAIL="$detail"
            return 3
        fi
        TASK_RESULT_STATUS="CONFIGURED"
        TASK_DETAIL="proxy configured (WSL -> Windows host ${PROXY_CLASH_HOST}:${PROXY_CLASH_PORT} -> privoxy 8118)"
        return 0
    fi

    if ! _proxy_clash_installed; then
        if ! _proxy_clash_install; then
            TASK_DETAIL="Clash Verge install failed; download the .deb into $(_proxy_clash_cache_path) or configure network, then re-run"
            return 3
        fi
    fi
    _proxy_clash_autostart_apply || true

    proxychains_apply "$PROXY_CLASH_HOST" "$PROXY_CLASH_PORT" || fail=1
    rc=0; privoxy_apply "$PROXY_CLASH_HOST" "$PROXY_CLASH_PORT" || rc=$?
    [[ "$rc" -eq 3 ]] && pending=1
    [[ "$rc" -eq 1 ]] && fail=1
    if [[ "$fail" == "1" ]]; then
        _proxy_report_tools
        TASK_DETAIL="failed to configure proxychains4/privoxy"
        return 1
    fi

    proxy_detect_state
    if [[ "${PROXY_CLASH_READY:-0}" != "1" ]]; then
        if [[ "${PROXY_PROFILE_CONFIGURED:-0}" != "1" && "${SETUP_NON_INTERACTIVE:-0}" != "1" && -t 0 ]]; then
            ensure_secret CLASH_PROFILE_URL "Clash Verge profile URL: " >/dev/null || true
            proxy_detect_state
        fi
        _proxy_report_tools
        TASK_DETAIL="$(_proxy_pending_detail "$PROXY_CLASH_HOST" "$PROXY_CLASH_PORT")"
        return 3
    fi
    if [[ "$pending" == "1" || "${PROXY_PRIVOXY_READY:-0}" != "1" ]]; then
        _proxy_report_tools
        TASK_DETAIL="${PROXY_PENDING_DETAIL:-privoxy is not listening on 127.0.0.1:8118; start privoxy manually and re-run}"
        return 3
    fi
    _proxy_report_tools
    TASK_RESULT_STATUS="CONFIGURED"
    TASK_DETAIL="proxy configured (Clash ${PROXY_CLASH_HOST}:${PROXY_CLASH_PORT} -> privoxy 8118)"
    return 0
}

task_proxy_verify() {
    local rc=0
    task_proxy_check || rc=$?
    [[ "$rc" -eq 0 ]] && return 0
    return 1
}

task_register proxy proxy 1 "system,dotfiles,shell" "Configure Clash Verge/proxychains4/privoxy proxy chain" 1
