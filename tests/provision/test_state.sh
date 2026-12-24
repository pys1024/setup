#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
source "$PROJECT_ROOT/provision/lib/common.sh"

export SETUP_STATE_DIR="$TEST_TMP/state"
export SETUP_CONFIG_DIR="$TEST_TMP/config"
export SETUP_CACHE_DIR="$TEST_TMP/cache"
export SETUP_BACKUP_DIR="$TEST_TMP/backup"
export SETUP_STATE_BACKUP_DIR="$TEST_TMP/state/backups/test"
source "$PROJECT_ROOT/setup.sh"

platform_detect() {
    OS_ID="ubuntu"
    OS_VERSION_ID="24.04"
    OS_CODENAME="noble"
    ARCH="x86_64"
    IS_WSL=0
    IS_DESKTOP=1
    return 0
}
platform_require_supported() { return 0; }
task_run_selected() {
    report_record mirrors mirrors OK 1 "stub ok"
    return 0
}

# dry-run must not create state directories or files
out="$(setup_main --dry-run --only mirrors 2>&1)" || fail "dry-run setup_main failed"
assert_contains "$out" "Dry-run: 1" "dry-run report printed"
[[ ! -e "$SETUP_STATE_DIR" ]] || fail "dry-run created state directory"

# normal run writes timestamped log + human-readable report + latest.txt
out="$(setup_main --only mirrors 2>&1)" || fail "normal setup_main failed"
assert_contains "$out" "Total elapsed:" "normal report printed"
assert_contains "$out" "Log:" "normal report shows log path"
log_count="$(find "$SETUP_STATE_DIR/logs" -type f -name '*.log' 2>/dev/null | wc -l | tr -d ' ')"
[[ "$log_count" -ge 1 ]] || fail "normal run did not write log file"
[[ -f "$SETUP_STATE_DIR/reports/latest.txt" ]] || fail "normal run did not write latest.txt report"
[[ ! -e "$SETUP_STATE_DIR/reports/latest.json" ]] || fail "normal run should not write JSON report by default"
[[ -f "$SETUP_STATE_DIR/logs/latest.log" ]] || fail "normal run did not write latest.log"
detail_log="$(find "$SETUP_STATE_DIR/logs" -type f -name '*.log' ! -name 'latest.log' | head -n 1)"
[[ -n "$detail_log" ]] || fail "normal run did not write timestamped log"
log_content="$(cat "$detail_log")"
assert_contains "$log_content" "[START]" "log start marker"
assert_contains "$log_content" "[END]" "log end marker"
assert_contains "$log_content" "=== Summary ===" "log plain report summary"
[[ "$log_content" != *$'\033['* ]] || fail "log file contains ANSI color codes"
report_file="$(find "$SETUP_STATE_DIR/reports" -type f -name '*.txt' ! -name 'latest.txt' | head -n 1)"
[[ -n "$report_file" ]] || fail "normal run did not write timestamped text report"
report_content="$(cat "$report_file")"
assert_contains "$report_content" "=== Summary ===" "text report summary"
assert_contains "$report_content" "Total elapsed:" "text report total elapsed"
assert_contains "$report_content" "mirrors" "text report task"
assert_contains "$report_content" "Log:" "text report log path"
[[ "$report_content" != '{"schema_version"'* ]] || fail "default report should be human-readable, not JSON"
[[ "$report_content" != *$'\033['* ]] || fail "text report contains ANSI color codes"
diff -u "$report_file" "$SETUP_STATE_DIR/reports/latest.txt" >/dev/null || fail "latest.txt differs from timestamped report"

# check-only mode prints status report and writes nothing
out="$(SETUP_STATE_DIR="$TEST_TMP/state-check" setup_main --check --only mirrors 2>&1)" || fail "check-only setup_main failed"
assert_contains "$out" "Check-only: 1" "check-only report label"
assert_contains "$out" "no changes were made" "check-only next step"
[[ ! -e "$TEST_TMP/state-check" ]] || fail "check-only created state directory"

# dry-run again writes nothing even with existing state
find "$SETUP_STATE_DIR" -type f -printf '%p %T@\n' | sort > "$TEST_TMP/before.txt"
out="$(SETUP_STATE_DIR="$TEST_TMP/state-dry" setup_main --dry-run --only mirrors 2>&1)" || fail "second dry-run failed"
[[ ! -e "$TEST_TMP/state-dry" ]] || fail "dry-run created state-dry"
find "$SETUP_STATE_DIR" -type f -printf '%p %T@\n' | sort > "$TEST_TMP/after.txt"
diff -u "$TEST_TMP/before.txt" "$TEST_TMP/after.txt" >/dev/null || fail "dry-run modified existing state"

echo "PASS test_state"
