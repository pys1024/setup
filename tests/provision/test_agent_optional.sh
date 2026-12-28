#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
source "$PROJECT_ROOT/provision/lib/common.sh"
source "$PROJECT_ROOT/provision/lib/task.sh"
source "$PROJECT_ROOT/provision/lib/report.sh"
source "$PROJECT_ROOT/provision/lib/cli.sh"
source "$PROJECT_ROOT/provision/lib/mirror.sh"
source "$PROJECT_ROOT/provision/lib/pkg.sh"

export TEST_MOCK_BIN
export AGENT_TRACKER_LOG="$TEST_TMP/agent-tracker.log"
export SYSTEMD_LOG="$TEST_TMP/systemd.log"
export SYSTEMD_ENABLED="$TEST_TMP/systemd-enabled"
export SYSTEMD_ACTIVE="$TEST_TMP/systemd-active"
: > "$AGENT_TRACKER_LOG"; : > "$SYSTEMD_LOG"

mock_cmd sudo <<'EOF'
#!/usr/bin/env bash
exec "$@"
EOF
mock_cmd systemctl <<'EOF'
#!/usr/bin/env bash
printf 'systemctl %s\n' "$*" >> "$SYSTEMD_LOG"
if [[ "$*" == *"is-enabled"* ]]; then
    test -f "$SYSTEMD_ENABLED"
    exit $?
fi
if [[ "$*" == *"is-active"* ]]; then
    test -f "$SYSTEMD_ACTIVE"
    exit $?
fi
if [[ "$*" == *"daemon-reload"* ]]; then
    exit 0
fi
if [[ "$*" == *"enable"* ]]; then
    touch "$SYSTEMD_ENABLED"
fi
if [[ "$*" == *"start"* || "$*" == *"restart"* ]]; then
    touch "$SYSTEMD_ACTIVE"
fi
exit 0
EOF

reset_tasks() {
    TASK_IDS=()
    TASK_GROUP=()
    TASK_REQUIRED=()
    TASK_DEPS=()
    TASK_DESCRIPTION=()
    TASK_DEFAULT=()
    report_init
    SETUP_MODE="ensure"
    SETUP_DRY_RUN=0
    SETUP_ONLY=""
    SETUP_SKIP=""
    SETUP_NO_DEPS=0
    SETUP_INCLUDE_OPTIONAL=0
    SETUP_STRICT=0
    IS_WSL=0
    IS_DESKTOP=1
    HAS_SYSTEMD_USER=1
    : > "$AGENT_TRACKER_LOG"; : > "$SYSTEMD_LOG"
}

# ── agent-tracker ───────────────────────────────────────────────────────
reset_tasks
AT="$TEST_TMP/agent-tracker"
mkdir -p "$AT/cmd" "$AT/internal" "$AT/bin"
printf 'module x\n' > "$AT/go.mod"
printf 'x\n' > "$AT/go.sum"
printf 'package main\n' > "$AT/cmd/main.go"
printf 'package internal\n' > "$AT/internal/x.go"
cat > "$AT/install.sh" <<'EOF'
#!/usr/bin/env bash
echo "install $*" >> "$AGENT_TRACKER_LOG"
mkdir -p bin
for b in tracker-server tracker-client tracker-mcp agent; do
    printf '#!/usr/bin/env bash\nexit 0\n' > "bin/$b"
    chmod +x "bin/$b"
done
EOF
chmod +x "$AT/install.sh"
export SETUP_AGENT_TRACKER_DIR="$AT"
source "$PROJECT_ROOT/provision/tasks/95-agent-tracker.sh"

# fresh binaries -> check OK, runner does not rebuild
for b in tracker-server tracker-client tracker-mcp agent; do
    printf '#!/usr/bin/env bash\nexit 0\n' > "$AT/bin/$b"
    chmod +x "$AT/bin/$b"
done
touch -d '2026-01-01 00:00:00' "$AT/go.mod" "$AT/go.sum" "$AT/cmd/main.go" "$AT/internal/x.go"
touch -d '2026-02-01 00:00:00' "$AT/bin/tracker-server" "$AT/bin/tracker-client" "$AT/bin/tracker-mcp" "$AT/bin/agent"
: > "$AGENT_TRACKER_LOG"
SETUP_ONLY="agent-tracker"
task_run_selected || fail "fresh agent-tracker run"
assert_eq "OK" "${REPORT_STATUSES[0]}" "fresh binaries status"
assert_eq "" "$(cat "$AGENT_TRACKER_LOG")" "fresh binaries not rebuilt"

# stale sources -> rebuild
reset_tasks
source "$PROJECT_ROOT/provision/tasks/95-agent-tracker.sh"
touch -d '2026-03-01 00:00:00' "$AT/cmd/main.go"
SETUP_ONLY="agent-tracker"
task_run_selected || fail "stale agent-tracker run"
assert_eq "CONFIGURED" "${REPORT_STATUSES[0]}" "stale binaries rebuilt"
assert_contains "$(cat "$AGENT_TRACKER_LOG")" "install" "install.sh invoked"
# missing binaries -> rebuild
reset_tasks
source "$PROJECT_ROOT/provision/tasks/95-agent-tracker.sh"
rm -rf "$AT/bin"
: > "$AGENT_TRACKER_LOG"
SETUP_ONLY="agent-tracker"
task_run_selected || fail "missing agent-tracker run"
assert_eq "CONFIGURED" "${REPORT_STATUSES[0]}" "missing binaries built"
[[ -x "$AT/bin/agent" ]] || fail "agent binary missing after fake build"

# ── services ────────────────────────────────────────────────────────────
reset_tasks
source "$PROJECT_ROOT/provision/tasks/99-services.sh"
mkdir -p "$HOME/.config/systemd/user"
printf '[Unit]\n' > "$HOME/.config/systemd/user/agent-tracker-server.service"

# no systemd -> SKIPPED_UNSUPPORTED with manual hint
HAS_SYSTEMD_USER=0
SETUP_ONLY="services"
task_run_selected || fail "services no-systemd run"
assert_eq "SKIPPED_UNSUPPORTED" "${REPORT_STATUSES[0]}" "services no systemd skip"
assert_contains "${REPORT_DETAILS[0]}" "tracker-server" "services manual hint"

# systemd active+enabled -> OK, no restart
reset_tasks
source "$PROJECT_ROOT/provision/tasks/99-services.sh"
HAS_SYSTEMD_USER=1
touch "$SYSTEMD_ENABLED" "$SYSTEMD_ACTIVE"
SETUP_ONLY="services"
task_run_selected || fail "services active run"
assert_eq "OK" "${REPORT_STATUSES[0]}" "services active OK"
log="$(cat "$SYSTEMD_LOG")"
[[ "$log" != *"--user restart"* && "$log" != *"--user enable"* && "$log" != *"--user start"* ]] || fail "services active not restarted"

# systemd not enabled/active -> enable+start
reset_tasks
source "$PROJECT_ROOT/provision/tasks/99-services.sh"
HAS_SYSTEMD_USER=1
rm -f "$SYSTEMD_ENABLED" "$SYSTEMD_ACTIVE"
: > "$SYSTEMD_LOG"
SETUP_ONLY="services"
task_run_selected || fail "services enable run"
assert_eq "CONFIGURED" "${REPORT_STATUSES[0]}" "services configured"
assert_contains "$(cat "$SYSTEMD_LOG")" "--user enable" "services enable"
assert_contains "$(cat "$SYSTEMD_LOG")" "--user start" "services start"
[[ -f "$SYSTEMD_ENABLED" && -f "$SYSTEMD_ACTIVE" ]] || fail "systemd state not updated"

# rebuilt agent-tracker binaries trigger service restart even when already active
reset_tasks
source "$PROJECT_ROOT/provision/tasks/95-agent-tracker.sh"
source "$PROJECT_ROOT/provision/tasks/99-services.sh"
HAS_SYSTEMD_USER=1
touch "$SYSTEMD_ENABLED" "$SYSTEMD_ACTIVE"
touch -d '2030-01-01 00:00:00' "$AT/cmd/main.go"
SETUP_ONLY="agent-tracker,services"
task_run_selected || fail "agent-tracker+services rebuild run"
log="$(cat "$SYSTEMD_LOG")"
assert_contains "$log" "--user restart" "services restart after binary rebuild"
assert_eq "CONFIGURED" "${REPORT_STATUSES[0]}" "agent-tracker rebuilt status"
assert_contains "${REPORT_DETAILS[1]}" "restarted" "services reports restart"

# ── optional groups ─────────────────────────────────────────────────────
reset_tasks
source "$PROJECT_ROOT/provision/tasks/91-optional.sh"
IS_WSL=1
SETUP_DRY_RUN=1
task_run_selected || fail "default optional run"
assert_eq "0" "${#REPORT_IDS[@]}" "optional groups not run by default"
report_init
SETUP_INCLUDE_OPTIONAL=1
task_run_selected || fail "include optional run"
ids="$(printf '%s\n' "${REPORT_IDS[@]}" | sort | tr '\n' ' ')"
for g in agent-cli desktop python-extras; do
    assert_contains "$ids" "$g" "include-optional includes $g"
done
desktop_status=""
for i in "${!REPORT_IDS[@]}"; do
    [[ "${REPORT_IDS[$i]}" == "desktop" ]] && desktop_status="${REPORT_STATUSES[$i]}"
done
assert_eq "SKIPPED_UNSUPPORTED" "$desktop_status" "desktop skipped on WSL"
report_init
SETUP_INCLUDE_OPTIONAL=0
SETUP_ONLY="desktop"
task_run_selected || fail "only desktop run"
assert_eq "desktop" "${REPORT_IDS[0]}" "only desktop selected"
SETUP_DRY_RUN=0

# desktop check on WSL returns 2 with hint
IS_WSL=1
rc=0; set +e; task_desktop_check; rc=$?; set -e
assert_status 2 "$rc" "desktop WSL check"
assert_contains "$TASK_DETAIL" "WSL" "desktop WSL detail"

# ── legacy mapping ──────────────────────────────────────────────────────
setup_parse_args lazygit
assert_eq "tool:lazygit" "$SETUP_ONLY" "legacy lazygit parser"
setup_parse_args fzf
assert_eq "tool:fzf" "$SETUP_ONLY" "legacy fzf parser"
setup_parse_args ghostty
assert_eq "tool:ghostty" "$SETUP_ONLY" "legacy ghostty parser"
# token matching maps legacy names to groups
reset_tasks
task_register cli cli 1 "" "stub cli" 1
task_register desktop desktop 0 "" "stub desktop" 0
_task_token_matches cli "tool:lazygit" || fail "tool:lazygit -> cli"
_task_token_matches cli "tool:fzf" || fail "tool:fzf -> cli"
_task_token_matches desktop "tool:ghostty" || fail "tool:ghostty -> desktop"

# ── --list-groups / --list-tools output ────────────────────────────────
groups_out="$(bash "$PROJECT_ROOT/setup.sh" --allow-unsupported --list-groups 2>&1)" || fail "setup --list-groups failed"
for g in system mirrors proxy dotfiles skills shell tmux fonts brew node rust go python java cli agent-tracker services desktop agent-cli python-extras fonts-extra; do
    assert_contains "$groups_out" "$g" "list-groups includes $g"
done
assert_contains "$groups_out" "optional" "list-groups marks optional"
assert_contains "$groups_out" "default" "list-groups marks default"

tools_out="$(bash "$PROJECT_ROOT/setup.sh" --allow-unsupported --list-tools 2>&1)" || fail "setup --list-tools failed"
for t in lazygit ghostty opencode uv; do
    assert_contains "$tools_out" "$t" "list-tools includes $t"
done
assert_contains "$tools_out" "providers=" "list-tools shows providers"

# ── WSL Windows PATH tools are not treated as installed ─────────────────
SAVED_PATH="$PATH"
WINROOT="$TEST_TMP/agent-win"
WINDIR="$WINROOT/c/Users/tester/AppData/Roaming/npm"
mkdir -p "$WINDIR"
for tool in codex opencode; do
    printf '#!/usr/bin/env bash\nexit 0\n' > "$WINDIR/$tool"
    chmod +x "$WINDIR/$tool"
done
export SETUP_WSL_WINDOWS_MOUNT_ROOT="$WINROOT"
PATH="$WINDIR:$TEST_MOCK_BIN:/usr/bin:/bin"
IS_WSL=1
for tool in codex opencode; do
    rc=0
    set +e
    pd="$(provider_detect "$tool")"
    rc=$?
    set -e
    assert_status 1 "$rc" "WSL Windows $tool must not be detected"
    assert_eq "none" "${pd%%$'\t'*}" "WSL Windows $tool provider none"
    assert_eq "-" "$(printf '%s' "$pd" | cut -f2)" "WSL Windows $tool path none"
done
PATH="$SAVED_PATH"
unset SETUP_WSL_WINDOWS_MOUNT_ROOT

echo "PASS test_agent_optional"
