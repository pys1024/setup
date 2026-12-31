#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
source "$PROJECT_ROOT/provision/lib/common.sh"

WORK="$TEST_TMP/work"
mkdir -p "$WORK"
export SETUP_BACKUP_DIR="$TEST_TMP/backup"
export SETUP_CACHE_DIR="$TEST_TMP/cache"
export SETUP_STATE_BACKUP_DIR="$TEST_TMP/state-backup"
assert_eq "$SETUP_STATE_BACKUP_DIR" "$(_backup_root_for_path /etc/apt/sources.list)" "system backup root is state dir"
assert_eq "$SETUP_BACKUP_DIR" "$(_backup_root_for_path "$HOME/.npmrc")" "user backup root"

# default backup roots are centralized under the state backups directory
read -r default_user_backup default_system_backup <<< "$(env -u SETUP_BACKUP_DIR -u SETUP_STATE_BACKUP_DIR -u SETUP_STATE_DIR XDG_STATE_HOME="$TEST_TMP/default-state" bash -c 'source "$1"; printf "%s %s\n" "$SETUP_BACKUP_DIR" "$SETUP_STATE_BACKUP_DIR"' _ "$PROJECT_ROOT/provision/lib/common.sh")"
assert_eq "$default_system_backup" "$default_user_backup" "default backup roots unified"
assert_contains "$default_user_backup" "$TEST_TMP/default-state/setup/backups/" "default backup under state dir"

# write_if_changed: create, mode, unchanged returns 1 without new backup
F="$WORK/conf.txt"
rc=0
printf 'hello\n' | write_if_changed "$F" 0640 || rc=$?
assert_status 0 "$rc" "write_if_changed create"
assert_eq "hello" "$(cat "$F")" "content"
assert_eq "640" "$(stat -c '%a' "$F")" "mode"
rc=0
printf 'hello\n' | write_if_changed "$F" 0640 || rc=$?
assert_status 1 "$rc" "unchanged returns 1"
[[ ! -e "$SETUP_BACKUP_DIR" ]] || fail "unchanged created backup dir"

# changed existing file backs up old content
printf 'world\n' | write_if_changed "$F" 0644 || fail "write_if_changed update"
assert_eq "world" "$(cat "$F")" "updated content"
find "$SETUP_BACKUP_DIR" -type f | grep -q 'conf.txt' || fail "backup missing"
backup_file="$(find "$SETUP_BACKUP_DIR" -type f -name conf.txt | head -n1)"
assert_eq "hello" "$(cat "$backup_file")" "backup content"
backup_count_before="$(find "$SETUP_BACKUP_DIR" -type f | wc -l)"
rc=0
printf 'world\n' | write_if_changed "$F" 0644 || rc=$?
assert_status 1 "$rc" "second unchanged"
assert_eq "$backup_count_before" "$(find "$SETUP_BACKUP_DIR" -type f | wc -l)" "no extra backup on unchanged"

# ensure_managed_block: append, idempotent, replace, preserve other lines
MF="$WORK/managed.conf"
printf 'user-line=1\n' > "$MF"
SNIP="$WORK/snippet.txt"
printf 'alpha=1\nbeta=2\n' > "$SNIP"
ensure_managed_block "$MF" test "$SNIP" || fail "managed block create"
assert_contains "$(cat "$MF")" "# >>> setup:test >>>" "marker begin"
assert_contains "$(cat "$MF")" "alpha=1" "snippet content"
assert_contains "$(cat "$MF")" "user-line=1" "preserve non-managed"
assert_eq "1" "$LAST_MANAGED_BLOCK_CHANGED" "changed flag 1"
ensure_managed_block "$MF" test "$SNIP" || fail "managed block idempotent"
assert_eq "0" "$LAST_MANAGED_BLOCK_CHANGED" "changed flag 0"
printf 'alpha=9\n' > "$SNIP"
ensure_managed_block "$MF" test "$SNIP" || fail "managed block replace"
assert_eq "1" "$LAST_MANAGED_BLOCK_CHANGED" "replace changed flag"
assert_contains "$(cat "$MF")" "alpha=9" "replaced content"
[[ "$(grep -c '# >>> setup:test >>>' "$MF")" -eq 1 ]] || fail "block duplicated"

# download_cached: uses mock curl once, then reuses cache
CURL_LOG="$TEST_TMP/curl.log"
: > "$CURL_LOG"
export CURL_LOG
mock_cmd curl <<'EOF'
#!/usr/bin/env bash
out=""; url=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    -o) out="$2"; shift 2 ;;
    --connect-timeout|--max-time) shift 2 ;;
    -fL) shift ;;
    *) url="$1"; shift ;;
  esac
done
printf '%s\n' "$url" >> "$CURL_LOG"
printf 'downloaded-body\n' > "$out"
EOF
path="$(download_cached "https://example.test/file.bin" "file.bin")" || fail "download_cached"
[[ -f "$path" ]] || fail "download missing"
assert_eq "downloaded-body" "$(cat "$path")" "download content"
assert_eq "1" "$(grep -c 'https://example.test/file.bin' "$CURL_LOG")" "curl called once"
path2="$(download_cached "https://example.test/file.bin" "file.bin")" || fail "download cache reuse"
assert_eq "$path" "$path2" "same cache path"
assert_eq "1" "$(grep -c 'https://example.test/file.bin' "$CURL_LOG")" "curl not called again"

# dead local proxy (8118 open/refusing) falls back to direct with proxy env cleared
port_tcp_open() {
    [[ "$1" == "127.0.0.1" && "$2" == "8118" ]]
}
CURL_LOG="$TEST_TMP/curl-fallback.log"
: > "$CURL_LOG"
export CURL_LOG
mock_cmd curl <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$CURL_LOG"
url=""
for arg in "$@"; do
    case "$arg" in
        -*) ;;
        *) url="$arg" ;;
    esac
done
if [[ -n "${http_proxy:-}" ]]; then
    exit 7
fi
printf 'direct-body'
EOF
body="$(setup_curl_fetch "https://example.test/direct")" || fail "dead proxy direct fallback failed"
assert_eq "direct-body" "$body" "direct fallback body"
assert_eq "2" "$(wc -l < "$CURL_LOG" | tr -d ' ')" "proxy attempt then direct"
# SETUP_USE_PROXY=0 disables local 8118 auto-detection, but explicit proxy still wins
direct_env="$(SETUP_USE_PROXY=0 setup_run_network env)"
[[ "$direct_env" != *"http_proxy="* && "$direct_env" != *"https_proxy="* ]] || fail "SETUP_USE_PROXY=0 should disable local proxy"
explicit_env="$(SETUP_USE_PROXY=0 SETUP_PROXY_URL="http://proxy.corp.example:8080" setup_run_network env)"
assert_contains "$explicit_env" "http_proxy=http://proxy.corp.example:8080" "SETUP_USE_PROXY=0 keeps explicit proxy"
port_tcp_open() { return 1; }
direct_env="$(http_proxy=http://127.0.0.1:8118 setup_run_network env)"
[[ "$direct_env" != *"http_proxy="* && "$direct_env" != *"https_proxy="* ]] || fail "direct mode leaks inherited proxy env"

# checksum failure returns nonzero
rc=0
set +e
download_cached "https://example.test/file2.bin" "file2.bin" "deadbeef" >/dev/null 2>&1
rc=$?
set -e
assert_status 1 "$rc" "checksum mismatch"

# configured corporate proxy is honored (credential redacted, no_proxy kept)
CORP_LOG="$TEST_TMP/corp-curl.log"
: > "$CORP_LOG"
export CORP_LOG
mock_cmd curl <<'EOF'
#!/usr/bin/env bash
printf '%s|%s|%s\n' "${http_proxy:-}" "${https_proxy:-}" "${no_proxy:-}" >> "$CORP_LOG"
printf 'corp-body'
EOF
CORP_CMD_LOG="$TEST_TMP/corp.log"
: > "$CORP_CMD_LOG"
corp_body="$(HTTPS_PROXY="http://user:secret@proxy.corp.example:8080" no_proxy="internal.example" NO_PROXY="internal.example" \
    SETUP_LOG_FILE="$CORP_CMD_LOG" setup_curl_fetch "https://example.test/corp")" || fail "corp proxy fetch failed"
assert_eq "corp-body" "$corp_body" "corp proxy fetch body"
assert_eq "1" "$(wc -l < "$CORP_LOG" | tr -d ' ')" "corp proxy single attempt"
assert_contains "$(cat "$CORP_LOG")" "http://user:secret@proxy.corp.example:8080" "proxy env propagated"
assert_contains "$(cat "$CORP_LOG")" "internal.example" "no_proxy propagated"
[[ "$(cat "$CORP_CMD_LOG")" != *"secret"* ]] || fail "proxy credentials leaked to log"

# proxy failure falls back to direct once
FALLBACK_LOG="$TEST_TMP/fallback-curl.log"
: > "$FALLBACK_LOG"
export FALLBACK_LOG
mock_cmd curl <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "${http_proxy:-direct}" >> "$FALLBACK_LOG"
if [[ -n "${http_proxy:-}" ]]; then exit 7; fi
printf 'direct-body'
EOF
fallback_body="$(SETUP_PROXY_URL="http://proxy.corp.example:8080" setup_curl_fetch "https://example.test/corp-fallback")" || fail "proxy/direct fallback failed"
assert_eq "direct-body" "$fallback_body" "fallback body"
assert_eq "2" "$(wc -l < "$FALLBACK_LOG" | tr -d ' ')" "proxy then direct fallback"
assert_contains "$(cat "$FALLBACK_LOG")" "http://proxy.corp.example:8080" "proxy attempt used proxy"
assert_contains "$(cat "$FALLBACK_LOG")" "direct" "direct attempt cleared proxy"

# network command fallback and final failure are reported
NET_LOG="$TEST_TMP/net.log"
: > "$NET_LOG"
export NET_LOG
mock_cmd netcmd <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "${http_proxy:-direct}" >> "$NET_LOG"
if [[ -n "${http_proxy:-}" ]]; then exit 9; fi
printf 'net-direct-ok'
EOF
net_out="$(SETUP_PROXY_URL="http://proxy.corp.example:8080" setup_run_network netcmd 2>/dev/null)" || fail "network command fallback failed"
assert_eq "net-direct-ok" "$net_out" "network command direct body"
assert_eq "2" "$(wc -l < "$NET_LOG" | tr -d ' ')" "network command tries proxy then direct"
NET_FAIL="$TEST_TMP/net-fail.log"
: > "$NET_FAIL"
export NET_FAIL
mock_cmd netfail <<'EOF'
#!/usr/bin/env bash
printf 'netfail %s\n' "${http_proxy:-direct}" >> "$NET_FAIL"
exit 9
EOF
rc=0
set +e
net_fail_out="$(SETUP_PROXY_URL="http://proxy.corp.example:8080" setup_run_network netfail 2>&1)"
rc=$?
set -e
assert_status 9 "$rc" "network command failure status preserved"
assert_contains "$net_fail_out" "proxy and direct" "network command final error reported"
assert_eq "2" "$(wc -l < "$NET_FAIL" | tr -d ' ')" "network command failure tries both modes"

# remote proxy env is preserved for network commands; dead loopback is ignored
remote_env="$(HTTPS_PROXY="http://proxy.corp.example:8080" setup_run_network env)"
assert_contains "$remote_env" "http_proxy=http://proxy.corp.example:8080" "http_proxy normalized from https_proxy"
assert_contains "$remote_env" "HTTPS_PROXY=http://proxy.corp.example:8080" "https_proxy preserved"

# detailed action/command logging
DETAIL_LOG="$TEST_TMP/detail.log"
: > "$DETAIL_LOG"
SETUP_LOG_FILE="$DETAIL_LOG"
SETUP_CURRENT_TASK="demo"
setup_log_action "performed demo action"
setup_exec_logged "demo: " true
log="$(cat "$DETAIL_LOG")"
assert_contains "$log" "[ACTION]" "action category"
assert_contains "$log" "[task=demo]" "task context in log"
assert_contains "$log" "performed demo action" "action message"
assert_contains "$log" "[CMD]" "command category"
assert_contains "$log" "demo: true" "command display"
assert_contains "$log" "exit=0 duration=" "command result"
SETUP_CURRENT_TASK=""
SETUP_LOG_FILE=""

# command output capture preserves stdout and logs both streams
CAP_LOG="$TEST_TMP/capture.log"
: > "$CAP_LOG"
SETUP_LOG_FILE="$CAP_LOG"
rc=0
cap_out="$(setup_exec_logged "cap: " bash -c 'echo stdout-line; echo stderr-line >&2; exit 3' 2>/dev/null)" || rc=$?
assert_status 3 "$rc" "captured command exit status"
assert_eq "stdout-line" "$cap_out" "captured stdout preserved"
cap_log="$(cat "$CAP_LOG")"
assert_contains "$cap_log" "stdout-line" "command stdout logged"
assert_contains "$cap_log" "stderr-line" "command stderr logged"
assert_contains "$cap_log" "exit=3 duration=" "command exit logged"
SETUP_LOG_FILE=""

# short display status names
assert_eq "SKIP_DEP" "$(setup_status_display SKIPPED_DEP_MISSING)" "short skip dep"
assert_eq "SKIP_UNSUP" "$(setup_status_display SKIPPED_UNSUPPORTED)" "short skip unsupported"
assert_eq "USER_ACTION" "$(setup_status_display NEEDS_USER_ACTION)" "short user action"
assert_eq "UPDATE" "$(setup_status_display UPDATE_AVAILABLE)" "short update available"

# progress/color/elapsed helpers
assert_eq "01:01:01" "$(setup_format_duration 3661)" "format duration hours"
line="$(SETUP_FORCE_COLOR=1 SETUP_START_EPOCH="$(date +%s)" setup_progress_line STEP 2 4 system system "installing demo")"
assert_contains "$line" "2/4 (50%)" "progress fraction"
assert_contains "$line" "installing demo" "progress detail"
assert_contains "$line" $'\033[1;36m' "progress colored"
assert_contains "$(SETUP_FORCE_COLOR=1 setup_color yellow)" $'\033[1;33m' "yellow color"
cached_color="$(SETUP_STDOUT_TTY=1 setup_color green)"
assert_contains "$cached_color" $'\033[1;32m' "cached tty color works in command substitution"
assert_contains "$(SETUP_FORCE_COLOR=1 setup_log_warn "warn demo" 2>&1)" $'\033[1;33m' "warning yellow"

# divider helpers
assert_eq "----------" "$(setup_divider_text 10)" "divider width"
assert_eq "--------" "$(SETUP_NO_COLOR=1 setup_print_divider 8)" "print divider plain"

# sudo: prime once, keepalive, and never prompt again after failed auth
SUDO_LOG="$TEST_TMP/sudo.log"
: > "$SUDO_LOG"
export SUDO_LOG
export SETUP_SUDO_MOCK_FAIL=0
mock_cmd sudo <<'EOF'
#!/usr/bin/env bash
printf 'sudo %s\n' "$*" >> "$SUDO_LOG"
if [[ "${SETUP_SUDO_MOCK_FAIL:-0}" == "1" ]]; then
    exit 1
fi
while [[ "${1:-}" == -* ]]; do
    shift
done
exec "$@"
EOF
SETUP_DRY_RUN=0
IS_ROOT=0
HAS_SUDO=1
SETUP_NON_INTERACTIVE=1
SETUP_SUDO_PRIMED=""
setup_sudo_prime
assert_eq "1" "$SETUP_SUDO_PRIMED" "sudo prime non-interactive success"
[[ -n "${SETUP_SUDO_KEEPALIVE_PID:-}" ]] || fail "sudo keepalive not started"
setup_sudo_keepalive_stop
: > "$SUDO_LOG"
run_root true
assert_contains "$(cat "$SUDO_LOG")" "sudo -n true" "run_root uses primed non-interactive sudo"
SETUP_SUDO_MOCK_FAIL=1
SETUP_SUDO_PRIMED=""
setup_sudo_prime
assert_eq "0" "$SETUP_SUDO_PRIMED" "sudo prime failure recorded"
: > "$SUDO_LOG"
rc=0
set +e
run_root true >/dev/null 2>&1
rc=$?
set -e
assert_status 1 "$rc" "run_root fails after failed sudo prime"
assert_eq "0" "$(wc -l < "$SUDO_LOG" | tr -d ' ')" "run_root does not prompt again after failed prime"
SETUP_DRY_RUN=1
SETUP_SUDO_PRIMED=""
setup_sudo_prime
assert_eq "" "$SETUP_SUDO_PRIMED" "sudo prime skipped in dry-run"
SETUP_DRY_RUN=0
SETUP_SUDO_MOCK_FAIL=0

# WSL: commands found only on Windows mounts are not native Linux tools
SAVED_PATH="$PATH"
SAVED_IS_WSL="${IS_WSL:-0}"
WINROOT="$TEST_TMP/wsl-mnt"
WINDIR="$WINROOT/c/Users/tester/AppData/Roaming/npm"
mkdir -p "$WINDIR"
printf '#!/usr/bin/env bash\nexit 0\n' > "$WINDIR/codex"
chmod +x "$WINDIR/codex"
export SETUP_WSL_WINDOWS_MOUNT_ROOT="$WINROOT"
IS_WSL=1
PATH="$WINDIR:$TEST_MOCK_BIN:/usr/bin:/bin"
if command_exists codex; then
    fail "WSL must ignore Windows-mount codex"
fi
[[ -z "$(setup_command_path codex 2>/dev/null || true)" ]] || fail "WSL command_path must ignore Windows-mount codex"
NATIVEBIN="$TEST_TMP/nativebin"
mkdir -p "$NATIVEBIN"
printf '#!/usr/bin/env bash\nexit 0\n' > "$NATIVEBIN/codex"
chmod +x "$NATIVEBIN/codex"
PATH="$WINDIR:$NATIVEBIN:$TEST_MOCK_BIN:/usr/bin:/bin"
command_exists codex || fail "WSL must prefer native codex over Windows-mount codex"
assert_eq "$NATIVEBIN/codex" "$(setup_command_path codex)" "WSL command_path skips Windows mount"
mock_cmd fake-win.exe <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
if command_exists fake-win.exe; then
    fail "WSL must ignore .exe command"
fi
PATH="$SAVED_PATH"
IS_WSL="$SAVED_IS_WSL"
unset SETUP_WSL_WINDOWS_MOUNT_ROOT

# nvm activation follows active/default version only, never every installed version
SAVED_PATH="$PATH"
SAVED_NVM_DIR="${NVM_DIR:-}"
SAVED_NVM_BIN="${NVM_BIN:-}"
mkdir -p "$HOME/.nvm/versions/node/v24.0.0/bin" "$HOME/.nvm/versions/node/v26.15.1/bin"
for v in v24.0.0 v26.15.1; do
    printf '#!/usr/bin/env bash\nexit 0\n' > "$HOME/.nvm/versions/node/$v/bin/node"
    printf '#!/usr/bin/env bash\nexit 0\n' > "$HOME/.nvm/versions/node/$v/bin/npm"
    chmod +x "$HOME/.nvm/versions/node/$v/bin/node" "$HOME/.nvm/versions/node/$v/bin/npm"
done
cat > "$HOME/.nvm/nvm.sh" <<'EOF'
nvm() {
    if [[ "${1:-}" == "version" && "${2:-}" == "default" ]]; then
        printf 'v26.15.1\n'
    fi
}
EOF
export NVM_DIR="$HOME/.nvm"
export NVM_BIN="$HOME/.nvm/versions/node/v26.15.1/bin"
PATH="/usr/bin:/bin"
setup_activate_toolchains
assert_contains ":$PATH:" ":$NVM_BIN:" "setup activation uses NVM_BIN"
[[ ":$PATH:" != *":$HOME/.nvm/versions/node/v24.0.0/bin:"* ]] || fail "setup activation must not add inactive nvm version"
unset NVM_BIN
PATH="/usr/bin:/bin"
setup_activate_toolchains
assert_contains ":$PATH:" ":$HOME/.nvm/versions/node/v26.15.1/bin:" "setup activation resolves nvm default"
[[ ":$PATH:" != *":$HOME/.nvm/versions/node/v24.0.0/bin:"* ]] || fail "setup activation must not add inactive nvm version by default"
PATH="$SAVED_PATH"
export NVM_DIR="$SAVED_NVM_DIR"
if [[ -n "$SAVED_NVM_BIN" ]]; then
    export NVM_BIN="$SAVED_NVM_BIN"
else
    unset NVM_BIN
fi

echo "PASS test_helpers"
