#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
source "$PROJECT_ROOT/provision/lib/common.sh"
source "$PROJECT_ROOT/provision/lib/report.sh"

SECRETS_FILE="$TEST_TMP/secrets.env"
export SETUP_SECRETS_FILE="$SECRETS_FILE"
cat > "$SECRETS_FILE" <<'EOF'
OTHER=1
CLASH_PROFILE_URL="https://example.test/sub?a=1&b=\$x'q"
CLASH_HOST=127.0.0.1
EOF
chmod 600 "$SECRETS_FILE"

expected='https://example.test/sub?a=1&b=$x'"'"'q'
got="$(secrets_get CLASH_PROFILE_URL)"
assert_eq "$expected" "$got" "secrets_get parses escaped double quotes"
assert_eq "127.0.0.1" "$(secrets_get CLASH_HOST)" "secrets_get plain"
assert_eq "1" "$(secrets_get OTHER)" "secrets_get other"

rc=0
set +e
secrets_get DOES_NOT_EXIST >/dev/null 2>&1
rc=$?
set -e
assert_status 1 "$rc" "missing secret"

# secrets_set preserves other keys, creates 600 mode, round-trips special chars
value='http://a$b"c'\''d\\e?x=1&y=2'
secrets_set NEW_KEY "$value"
assert_eq "$value" "$(secrets_get NEW_KEY)" "secrets_set roundtrip"
assert_eq "1" "$(secrets_get OTHER)" "secrets_set preserves OTHER"
assert_eq "127.0.0.1" "$(secrets_get CLASH_HOST)" "secrets_set preserves CLASH_HOST"
mode="$(stat -c '%a' "$SECRETS_FILE")"
assert_eq "600" "$mode" "secrets file mode"

# new file creation mode 600
NEW_FILE="$TEST_TMP/new-secrets.env"
SETUP_SECRETS_FILE="$NEW_FILE" secrets_set A "b"
assert_eq "600" "$(stat -c '%a' "$NEW_FILE")" "new secrets file mode"

# ensure_secret non-interactive behavior
SETUP_NON_INTERACTIVE=1
out=""
rc=0
set +e
out="$(ensure_secret MISSING_KEY "Prompt: ")"
rc=$?
set -e
assert_status 1 "$rc" "ensure_secret missing non-interactive"
assert_eq "" "$out" "ensure_secret no output on failure"
assert_eq "127.0.0.1" "$(ensure_secret CLASH_HOST "Prompt: ")" "ensure_secret existing"

# secrets must never be logged or placed in report
SETUP_LOG_FILE="$TEST_TMP/setup.log"
setup_log_info "normal log line"
report_init
report_record secret_test group OK 1 "benign detail"
report_print > "$TEST_TMP/report.txt" 2>&1
report_json_write "$TEST_TMP/report.json"
for f in "$TEST_TMP/setup.log" "$TEST_TMP/report.txt" "$TEST_TMP/report.json"; do
    if grep -Fq "$expected" "$f" || grep -Fq "$value" "$f"; then
        fail "secret leaked into $f"
    fi
done

echo "PASS test_secrets"
