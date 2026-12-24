#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
source "$PROJECT_ROOT/provision/lib/common.sh"
source "$PROJECT_ROOT/provision/lib/task.sh"
source "$PROJECT_ROOT/provision/lib/report.sh"

APPLY_LOG="$TEST_TMP/apply.log"
CHECK_LOG="$TEST_TMP/check.log"
VERIFY_LOG="$TEST_TMP/verify.log"
: > "$APPLY_LOG"
: > "$CHECK_LOG"
: > "$VERIFY_LOG"

reset_all() {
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
    SETUP_NON_INTERACTIVE=1
    : > "$APPLY_LOG"
    : > "$CHECK_LOG"
    : > "$VERIFY_LOG"
}

status_for() {
    local id="$1" i
    for i in "${!REPORT_IDS[@]}"; do
        if [[ "${REPORT_IDS[$i]}" == "$id" ]]; then
            printf '%s' "${REPORT_STATUSES[$i]}"
            return 0
        fi
    done
    printf '<missing>'
}

task_system_check() { echo system >> "$CHECK_LOG"; return 0; }
task_system_apply() { echo system >> "$APPLY_LOG"; return 0; }
task_brew_check() { echo brew >> "$CHECK_LOG"; return 1; }
task_brew_apply() { echo brew >> "$APPLY_LOG"; return 0; }
task_brew_verify() { echo brew >> "$VERIFY_LOG"; return 0; }
task_node_check() { echo node >> "$CHECK_LOG"; return 0; }
task_node_apply() { echo node >> "$APPLY_LOG"; return 0; }
task_desktop_check() { echo desktop >> "$CHECK_LOG"; return 0; }
task_desktop_apply() { echo desktop >> "$APPLY_LOG"; return 0; }
task_upd_check() { [[ "$SETUP_MODE" == "update" ]] && return 4; return 0; }
task_upd_apply() { echo upd >> "$APPLY_LOG"; return 0; }
task_upd_verify() { echo upd >> "$VERIFY_LOG"; return 0; }
task_unsup_check() { return 2; }
task_gate_check() { return 3; }
task_fail_check() { return 1; }
task_fail_apply() { return 1; }

# Scenario A: default selected, missing installs, verify runs, OK skips apply, topo order
reset_all
task_register node node 1 brew "Node"
task_register brew brew 1 system "Brew"
task_register system system 1 "" "System"
SETUP_ONLY="node"
task_run_selected || fail "scenario A run failed"
assert_eq "OK" "$(status_for system)" "system status"
assert_eq "INSTALLED" "$(status_for brew)" "brew installed"
assert_eq "OK" "$(status_for node)" "node status"
assert_eq "brew" "$(cat "$APPLY_LOG")" "only brew applied"
assert_eq "brew" "$(cat "$VERIFY_LOG")" "brew verify"
assert_eq "system brew node" "$(tr '\n' ' ' < "$CHECK_LOG" | sed 's/ $//')" "topo check order"

# Scenario B: skip required dependency is preflight error (2), no apply
reset_all
task_register node node 1 brew "Node"
task_register brew brew 1 system "Brew"
task_register system system 1 "" "System"
SETUP_ONLY="node"
SETUP_SKIP="system"
rc=0
set +e
task_run_selected >/dev/null 2>&1
rc=$?
set -e
assert_status 2 "$rc" "skip dependency conflict"
assert_eq "" "$(cat "$APPLY_LOG")" "no apply on conflict"

# Scenario C: --no-deps missing dependency -> SKIPPED_DEP_MISSING
reset_all
task_register node node 1 brew "Node"
task_register brew brew 1 system "Brew"
task_register system system 1 "" "System"
SETUP_ONLY="node"
SETUP_NO_DEPS=1
task_run_selected || fail "no-deps run failed"
assert_eq "SKIPPED_DEP_MISSING" "$(status_for node)" "node missing dep"
assert_eq "" "$(cat "$APPLY_LOG")" "no apply in no-deps"

# Scenario D: optional group default skipped, included with flag or --only
reset_all
task_register system system 1 "" "System"
task_register desktop desktop 0 "" "Desktop" 0
task_run_selected || fail "default optional run failed"
assert_eq "OK" "$(status_for system)" "system ran"
assert_eq "<missing>" "$(status_for desktop)" "optional not selected"
report_init
SETUP_INCLUDE_OPTIONAL=1
task_run_selected || fail "include optional run failed"
assert_eq "OK" "$(status_for desktop)" "optional included by flag"
report_init
SETUP_INCLUDE_OPTIONAL=0
SETUP_ONLY="desktop"
task_run_selected || fail "only optional run failed"
assert_eq "OK" "$(status_for desktop)" "optional included by only"

# Scenario E: update mode applies UPDATE_AVAILABLE tasks
reset_all
task_register upd upd 1 "" "Update"
SETUP_MODE="update"
SETUP_ONLY="upd"
task_run_selected || fail "update run failed"
assert_eq "UPDATED" "$(status_for upd)" "update status"
assert_eq "upd" "$(cat "$APPLY_LOG")" "update applied"
assert_eq "upd" "$(cat "$VERIFY_LOG")" "update verified"

# Scenario F: unsupported, user action, failed, dry-run
reset_all
task_register unsup unsup 1 "" "Unsupported"
task_register gate gate 1 "" "Gate"
task_register fail fail 1 "" "Fail"
task_register brew brew 1 "" "Brew"
SETUP_ONLY="unsup,gate,fail,brew"
task_run_selected || fail "mixed run failed"
assert_eq "SKIPPED_UNSUPPORTED" "$(status_for unsup)" "unsupported status"
assert_eq "NEEDS_USER_ACTION" "$(status_for gate)" "gate status"
assert_eq "FAILED" "$(status_for fail)" "failed status"

reset_all
task_register brew brew 1 "" "Brew"
SETUP_ONLY="brew"
SETUP_DRY_RUN=1
task_run_selected || fail "dry-run failed"
assert_eq "" "$(cat "$APPLY_LOG")" "dry-run does not apply"
[[ "$(status_for brew)" == "MISSING" || "$(status_for brew)" == "UPDATE_AVAILABLE" ]] || fail "dry-run status: $(status_for brew)"

# dry-run: planned MISSING dependency must not block dependent task planning
reset_all
task_missing_dep_check() { return 1; }
task_missing_dep_apply() { return 0; }
task_child_check() { return 0; }
task_register missing_dep missing_dep 1 "" "Missing dependency" 1
task_register child child 1 missing_dep "Child" 1
SETUP_ONLY="child"
SETUP_DRY_RUN=1
task_run_selected || fail "dry-run dependent plan failed"
assert_eq "MISSING" "$(status_for missing_dep)" "dry-run missing dep status"
assert_eq "OK" "$(status_for child)" "dry-run dependent still planned"
assert_eq "" "$(cat "$APPLY_LOG")" "dry-run dependent no apply"

# verification failure keeps task detail
reset_all
task_verify_detail_check() { return 1; }
task_verify_detail_apply() { return 0; }
task_verify_detail_verify() { TASK_DETAIL="missing package foo"; return 1; }
task_register verify_detail verify_detail 1 "" "Verify detail" 1
SETUP_ONLY="verify_detail"
task_run_selected || fail "verify detail run failed"
assert_eq "FAILED" "$(status_for verify_detail)" "verify detail failure status"
for i in "${!REPORT_IDS[@]}"; do
    if [[ "${REPORT_IDS[$i]}" == "verify_detail" ]]; then
        assert_contains "${REPORT_DETAILS[$i]}" "missing package foo" "verify failure detail preserved"
    fi
done

# detailed task/action log entries
DETAIL_LOG="$TEST_TMP/detail.log"
: > "$DETAIL_LOG"
reset_all
export SETUP_LOG_FILE="$DETAIL_LOG"
task_register system system 1 "" "System detail"
SETUP_ONLY="system"
task_run_selected || fail "detail log run failed"
log="$(cat "$DETAIL_LOG")"
assert_contains "$log" "[TASK]" "task log category"
assert_contains "$log" "start id=system" "task start logged"
assert_contains "$log" "check system -> task_system_check" "task check logged"
assert_contains "$log" "done id=system" "task done logged"
assert_contains "$log" "status=OK" "task result logged"
unset SETUP_LOG_FILE

echo "PASS test_task_runner"
