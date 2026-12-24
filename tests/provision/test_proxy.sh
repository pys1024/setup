#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
source "$PROJECT_ROOT/provision/lib/common.sh"
source "$PROJECT_ROOT/provision/lib/task.sh"
source "$PROJECT_ROOT/provision/lib/report.sh"
source "$PROJECT_ROOT/provision/tasks/25-proxy.sh"

export SETUP_BACKUP_DIR="$TEST_TMP/backup"
export PROXY_LOG="$TEST_TMP/proxy.log"
export CURL_LOG="$TEST_TMP/curl.log"
export APT_LOG="$TEST_TMP/apt.log"
export PORT_OPEN_PORTS=""
export PRIVOXY_TEST_FAIL=0
export SERVICE_FAIL=0
export MOCK_CLASH_MISSING=0
: > "$PROXY_LOG"; : > "$CURL_LOG"; : > "$APT_LOG"

mock_cmd sudo <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "-u" ]]; then
    shift 2
fi
exec "$@"
EOF
mock_cmd privoxy <<'EOF'
#!/usr/bin/env bash
printf 'privoxy %s\n' "$*" >> "$PROXY_LOG"
if [[ "${PRIVOXY_TEST_FAIL:-0}" == "1" && "$*" == *--config-test* ]]; then
    exit 1
fi
exit 0
EOF
mock_cmd systemctl <<'EOF'
#!/usr/bin/env bash
printf 'systemctl %s\n' "$*" >> "$PROXY_LOG"
exit 0
EOF
mock_cmd service <<'EOF'
#!/usr/bin/env bash
printf 'service %s\n' "$*" >> "$PROXY_LOG"
if [[ "${SERVICE_FAIL:-0}" == "1" ]]; then exit 1; fi
exit 0
EOF
mock_cmd curl <<'EOF'
#!/usr/bin/env bash
printf 'curl %s\n' "$*" >> "$CURL_LOG"
exit 1
EOF
mock_cmd apt-get <<'EOF'
#!/usr/bin/env bash
printf 'apt-get %s\n' "$*" >> "$APT_LOG"
if [[ "$*" == *".deb"* ]]; then
    touch "$TEST_TMP/clash_installed"
fi
exit 0
EOF
mock_cmd dpkg-query <<'EOF'
#!/usr/bin/env bash
pkg="${@: -1}"
if [[ "$pkg" == "clash-verge" && -f "$TEST_TMP/clash_installed" ]]; then
    printf 'install ok installed\n'
else
    printf 'install ok not-installed\n'
fi
EOF

# Override command_exists for clash-verge simulation.
command_exists() {
    if [[ "$1" == "clash-verge" && "${MOCK_CLASH_MISSING:-0}" == "1" && ! -f "$TEST_TMP/clash_installed" ]]; then
        return 1
    fi
    type -P "$1" >/dev/null 2>&1
}

# Override port check for deterministic tests.
port_tcp_open() {
    local host="$1" port="$2"
    [[ -n "${PORT_OPEN_PORTS:-}" ]] || return 1
    case ",$PORT_OPEN_PORTS," in
        *",${host}:${port},"*) return 0 ;;
        *) return 1 ;;
    esac
}

# Test 1: proxychains/privoxy config apply, idempotent, preserve non-managed,
# validation failure rollback.
export SETUP_ETC_DIR="$TEST_TMP/etc1"
mkdir -p "$SETUP_ETC_DIR/privoxy"
PC="$SETUP_ETC_DIR/proxychains4.conf"
PV="$SETUP_ETC_DIR/privoxy/config"
cat > "$PC" <<'EOF'
# custom proxychains line
quiet_mode
[ProxyList]
socks4 127.0.0.1 9050
EOF
cat > "$PV" <<'EOF'
# custom privoxy line
keep-alive-timeout 5
EOF
export HAS_SYSTEMD_SYSTEM=0

RO_DIR="$TEST_TMP/readonly-dir"
mkdir -p "$RO_DIR"
printf 'x\n' > "$RO_DIR/config"
chmod 644 "$RO_DIR/config"
chmod 555 "$RO_DIR"
assert_eq "1" "$(_proxy_root_flag "$RO_DIR/config")" "root flag requires writable directory"
chmod 755 "$RO_DIR"

PROXY_LAST_CHANGED=0
proxychains_apply 127.0.0.1 7897 || fail "proxychains apply failed"
pc_content="$(cat "$PC")"
assert_contains "$pc_content" "strict_chain" "strict_chain"
assert_contains "$pc_content" "proxy_dns" "proxy_dns"
assert_contains "$pc_content" "remote_dns_subnet 224" "remote_dns_subnet"
assert_contains "$pc_content" "tcp_read_time_out 15000" "read timeout"
assert_contains "$pc_content" "tcp_connect_time_out 8000" "connect timeout"
assert_contains "$pc_content" "http 127.0.0.1 7897" "ProxyList entry"
assert_contains "$pc_content" "# custom proxychains line" "preserve comment"
assert_contains "$pc_content" "quiet_mode" "preserve custom option"
[[ "$pc_content" != *"socks4 127.0.0.1 9050"* ]] || fail "old default proxy entry should be replaced"
assert_eq "1" "$PROXY_LAST_CHANGED" "proxychains first changed"
backup_before="$(find "$SETUP_BACKUP_DIR" -type f 2>/dev/null | wc -l | tr -d ' ')"
PROXY_LAST_CHANGED=1
proxychains_apply 127.0.0.1 7897 || fail "proxychains second apply failed"
assert_eq "0" "$PROXY_LAST_CHANGED" "proxychains unchanged"
assert_eq "$backup_before" "$(find "$SETUP_BACKUP_DIR" -type f 2>/dev/null | wc -l | tr -d ' ')" "proxychains unchanged no backup"

PROXY_LAST_CHANGED=0
privoxy_apply 127.0.0.1 7897 || fail "privoxy apply failed"
pv_content="$(cat "$PV")"
assert_contains "$pv_content" "listen-address 127.0.0.1:8118" "privoxy listen v4"
assert_contains "$pv_content" "listen-address [::1]:8118" "privoxy listen v6"
assert_contains "$pv_content" "forward / 127.0.0.1:7897" "privoxy forward"
assert_contains "$pv_content" "# custom privoxy line" "preserve privoxy comment"
assert_contains "$pv_content" "keep-alive-timeout 5" "preserve privoxy setting"
assert_eq "1" "$PROXY_LAST_CHANGED" "privoxy first changed"
assert_contains "$(cat "$PROXY_LOG")" "privoxy --config-test" "privoxy config test"
backup_before="$(find "$SETUP_BACKUP_DIR" -type f 2>/dev/null | wc -l | tr -d ' ')"
PROXY_LAST_CHANGED=1
privoxy_apply 127.0.0.1 7897 || fail "privoxy second apply failed"
assert_eq "0" "$PROXY_LAST_CHANGED" "privoxy unchanged"
assert_eq "$backup_before" "$(find "$SETUP_BACKUP_DIR" -type f 2>/dev/null | wc -l | tr -d ' ')" "privoxy unchanged no backup"

# validation failure restores prior config
pv_before="$(cat "$PV")"
PRIVOXY_TEST_FAIL=1
rc=0
set +e
privoxy_apply 127.0.0.1 7898 >/dev/null 2>&1
rc=$?
set -e
assert_status 1 "$rc" "privoxy config-test failure"
assert_eq "$pv_before" "$(cat "$PV")" "privoxy rollback"
PRIVOXY_TEST_FAIL=0

# Test 2: WSL does not install Clash Verge; configures forwarding; waits for host proxy.
export SETUP_ETC_DIR="$TEST_TMP/etc-wsl"
mkdir -p "$SETUP_ETC_DIR/privoxy"
export SETUP_SECRETS_FILE="$TEST_TMP/wsl-secrets.env"
rm -f "$SETUP_SECRETS_FILE"
export IS_WSL=1 IS_DESKTOP=0 ARCH=x86_64 HAS_SYSTEMD_SYSTEM=0
export CLASH_HOST="198.51.100.10" CLASH_MIXED_PORT=7897
export PORT_OPEN_PORTS=""
: > "$CURL_LOG"; : > "$APT_LOG"; : > "$PROXY_LOG"
report_init
rc=0
set +e
task_proxy_check
rc=$?
set -e
assert_status 1 "$rc" "wsl proxy missing config returns MISSING"
PROXY_DETAIL=""
rc=0
set +e
task_proxy_apply
rc=$?
set -e
assert_status 3 "$rc" "wsl proxy port unreachable NEEDS_USER_ACTION"
assert_contains "$(cat "$SETUP_ETC_DIR/proxychains4.conf")" "http 198.51.100.10 7897" "wsl proxychains target"
assert_contains "$(cat "$SETUP_ETC_DIR/privoxy/config")" "forward / 198.51.100.10:7897" "wsl privoxy target"
assert_eq "0" "$(wc -l < "$CURL_LOG" | tr -d ' ')" "wsl no curl"
assert_eq "0" "$(wc -l < "$APT_LOG" | tr -d ' ')" "wsl no apt install"
assert_eq "system,dotfiles,shell" "${TASK_DEPS[proxy]}" "proxy deps"

# when Windows host proxy becomes reachable, check succeeds
export PORT_OPEN_PORTS="198.51.100.10:7897,127.0.0.1:8118"
rc=0
set +e
task_proxy_check
rc=$?
set -e
assert_status 0 "$rc" "wsl proxy ready after fix"
unset CLASH_HOST CLASH_MIXED_PORT
unset IS_WSL

# Test 3: desktop installs Clash Verge from cache without curl; secret URL not leaked;
# pending user action for profile/port.
export SETUP_ETC_DIR="$TEST_TMP/etc-desk"
mkdir -p "$SETUP_ETC_DIR/privoxy"
export SETUP_CACHE_DIR="$TEST_TMP/cache-desk"
mkdir -p "$SETUP_CACHE_DIR/downloads"
printf 'dummy-deb\n' > "$SETUP_CACHE_DIR/downloads/clash-verge_amd64.deb"
export TEST_TMP
export SETUP_SECRETS_FILE="$TEST_TMP/desk-secrets.env"
SECRET_URL='https://example.test/sub?token=SECRET123&x=1'
printf 'CLASH_PROFILE_URL="%s"\n' "$SECRET_URL" > "$SETUP_SECRETS_FILE"
chmod 600 "$SETUP_SECRETS_FILE"
export SETUP_LOG_FILE="$TEST_TMP/desk.log"
: > "$SETUP_LOG_FILE"
: > "$CURL_LOG"; : > "$APT_LOG"; : > "$PROXY_LOG"
rm -f "$TEST_TMP/clash_installed"
export IS_WSL=0 IS_DESKTOP=1 ARCH=x86_64 HAS_SYSTEMD_SYSTEM=0
export MOCK_CLASH_MISSING=1
export PORT_OPEN_PORTS=""
export CLASH_HOST="127.0.0.1" CLASH_MIXED_PORT=7897
export SETUP_NON_INTERACTIVE=1
report_init
SETUP_ONLY="proxy"
SETUP_MODE="ensure"
SETUP_DRY_RUN=0
# reset task registry to only proxy
TASK_IDS=()
TASK_GROUP=()
TASK_REQUIRED=()
TASK_DEPS=()
TASK_DESCRIPTION=()
TASK_DEFAULT=()
source "$PROJECT_ROOT/provision/tasks/25-proxy.sh"
task_run_selected || fail "desktop proxy task run returned error"
assert_eq "NEEDS_USER_ACTION" "${REPORT_STATUSES[0]}" "desktop pending profile/manual"
assert_contains "$(cat "$APT_LOG")" "clash-verge_amd64.deb" "installed cached deb"
assert_eq "0" "$(wc -l < "$CURL_LOG" | tr -d ' ')" "cached deb no curl"
report_print > "$TEST_TMP/desk-report.txt" 2>&1 || true
report_json_write "$TEST_TMP/desk-report.json"
if grep -R -Fq "SECRET123" "$TEST_TMP/desk.log" "$TEST_TMP/desk-report.txt" "$TEST_TMP/desk-report.json" 2>/dev/null; then
    fail "secret profile URL leaked"
fi

echo "PASS test_proxy"
