#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
source "$PROJECT_ROOT/provision/lib/common.sh"
source "$PROJECT_ROOT/provision/lib/report.sh"

export SETUP_MODE="ensure"
export SETUP_DRY_RUN=0
export SETUP_STRICT=0
export SETUP_DURATION_SECONDS=7
export SETUP_EXIT_CODE=3
export SETUP_LOG_FILE="$TEST_TMP/run.log"
export SETUP_REPORT_WRITTEN_PATH="$TEST_TMP/report.json"

report_init
report_record a group1 OK 1 "ok detail"
report_record b group1 INSTALLED 1 "installed detail"
report_record c group2 FAILED 1 "failed detail \"quoted\""
report_record d group2 NEEDS_USER_ACTION 1 "fill CLASH_PROFILE_URL"
report_record e group3 WARN 0 "optional warning"
report_record f group3 OK 0 "optional ok"
report_set_mirror apt "mirrors.ustc.edu.cn/ubuntu" 1
report_add_tool jq "-" "ready" "/usr/bin/jq" "apt"

# print output contains summary/pending/failure details
out="$(report_print)"
assert_contains "$out" "ok detail" "print task"
assert_contains "$out" "fill CLASH_PROFILE_URL" "print pending"
assert_contains "$out" "failed detail" "print failed"
assert_contains "$out" "Total elapsed: 00:00:07 (7s)" "print total elapsed"
assert_contains "$out" "Next steps" "print next steps"
assert_contains "$out" "Report:" "print report path"
assert_contains "$out" "USER_ACTION" "short status display"
assert_contains "$out" "TASK" "task table header"
assert_contains "$out" "PROVIDER" "tool table header"
assert_contains "$out" "failed detail" "print failed detail"
color_out="$(SETUP_FORCE_COLOR=1 report_print)"
assert_contains "$color_out" $'\033[1;32m' "report success green"
assert_contains "$color_out" $'\033[1;31m' "report failure red"
assert_contains "$color_out" $'\033[1;33m' "report pending yellow"
no_color_out="$(SETUP_FORCE_COLOR=1 SETUP_NO_COLOR=1 report_print)"
[[ "$no_color_out" != *$'\033['* ]] || fail "no-color should strip ANSI"

# JSON report structure and valid escaping
REPORT_JSON="$TEST_TMP/report.json"
report_json_write "$REPORT_JSON"
python3 - "$REPORT_JSON" <<'PY'
import json, sys
p = sys.argv[1]
with open(p, encoding="utf-8") as f:
    data = json.load(f)
assert data["schema_version"] == 1
assert data["mode"] == "ensure"
assert data["dry_run"] is False
assert len(data["tasks"]) == 6
counts = data["status_counts"]
assert counts["OK"] == 2, counts
assert counts["INSTALLED"] == 1, counts
assert counts["FAILED"] == 1, counts
assert counts["NEEDS_USER_ACTION"] == 1, counts
assert counts["WARN"] == 1, counts
assert any("fill CLASH_PROFILE_URL" in str(x) for x in data["pending_actions"])
assert data["tasks"][2]["detail"] == 'failed detail "quoted"'
assert data["duration_seconds"] == 7
assert data["suggested_exit_code"] == 3
assert data["log_file"].endswith("run.log")
assert data["report_path"].endswith("report.json")
assert data["pending_manual_actions"] is True
PY

# stdout JSON (-) works in dry-run without file write
SETUP_DRY_RUN=1
json_out="$(report_json_write -)"
printf '%s' "$json_out" | python3 -m json.tool >/dev/null || fail "dry-run stdout JSON invalid"
assert_contains "$json_out" '"dry_run":true' "dry-run json flag"

# dry-run refuses writing file
DRY_FILE="$TEST_TMP/dry-report.json"
rc=0
set +e
report_json_write "$DRY_FILE" >/dev/null 2>&1
rc=$?
set -e
assert_status 1 "$rc" "dry-run report file refused"
[[ ! -e "$DRY_FILE" ]] || fail "dry-run wrote report file"
SETUP_DRY_RUN=0

# exit codes
report_init
report_record a g OK 1 ""
rc=0; set +e; report_exit_code; rc=$?; set -e
assert_status 0 "$rc" "exit 0 ok"
report_init
report_record a g FAILED 1 "boom"
rc=0; set +e; report_exit_code; rc=$?; set -e
assert_status 1 "$rc" "required failed -> 1"

report_init
report_record a g NEEDS_USER_ACTION 1 "manual"
rc=0; set +e; report_exit_code; rc=$?; set -e
assert_status 3 "$rc" "required pending -> 3"

report_init
report_record a g WARN 0 "optional"
rc=0; set +e; report_exit_code; rc=$?; set -e
assert_status 0 "$rc" "optional warn -> 0"
SETUP_STRICT=1
rc=0; set +e; report_exit_code; rc=$?; set -e
assert_status 1 "$rc" "strict warn -> 1"
SETUP_STRICT=0

report_init
report_record a g FAILED 0 "optional failed"
rc=0; set +e; report_exit_code; rc=$?; set -e
assert_status 0 "$rc" "optional failed -> 0"
SETUP_STRICT=1
rc=0; set +e; report_exit_code; rc=$?; set -e
assert_status 1 "$rc" "strict optional failed -> 1"

echo "PASS test_report"
