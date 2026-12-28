#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"

export TEST_MOCK_BIN
mock_cmd sudo <<'EOF'
#!/usr/bin/env bash
exec "$@"
EOF
mock_cmd netstat <<'EOF'
#!/usr/bin/env bash
cat <<'OUT'
Active Internet connections (servers and established)
Proto Recv-Q Send-Q Local Address           Foreign Address         State       PID/Program name
tcp        0      0 127.0.0.1:8080          0.0.0.0:*               LISTEN      -
OUT
EOF
mock_cmd rg <<'EOF'
#!/usr/bin/env bash
printf 'rg:%s\n' "$*"
EOF

cat > "$HOME/.bash_func" <<EOF
source "$PROJECT_ROOT/.bash_func"
msudo_test_fn() { printf 'fn:%s|%s|%s\n' "\$*" "\$PWD" "\$PATH"; }
msudo_test_fail() { return 7; }
EOF
cat > "$HOME/.bash_alias" <<EOF
source "$PROJECT_ROOT/.bash_alias"
alias msudo_test_alias='printf "alias-ok\\n"'
EOF

set +u
source "$PROJECT_ROOT/.bash_func"
source "$HOME/.bash_func"
source "$HOME/.bash_alias"
set -u

msudo_adhoc_fn() { printf 'adhoc:%s\n' "$*"; }
alias msudo_adhoc_alias='printf "adhoc-alias\n"'
shopt -s extglob
msudo_extglob_fn() {
    case "$1" in
        a?(b)c) printf 'extglob-ok\n' ;;
        *) printf 'extglob-no\n' ;;
    esac
}

work="$TEST_TMP/msudo-work"
mkdir -p "$work"
pushd "$work" >/dev/null
trap 'popd >/dev/null 2>&1 || true; rm -rf "$TEST_TMP"' EXIT

out="$(msudo msudo_test_alias)" || fail "msudo alias failed"
assert_eq "alias-ok" "$out" "msudo expands alias"

out="$(msudo msudo_adhoc_alias)" || fail "msudo ad-hoc alias failed"
assert_eq "adhoc-alias" "$out" "msudo captures current-shell ad-hoc alias"

out="$(msudo msudo_adhoc_fn "x y")" || fail "msudo ad-hoc function failed"
assert_eq "adhoc:x y" "$out" "msudo captures current-shell ad-hoc function"

out="$(msudo msudo_extglob_fn abc)" || fail "msudo extglob function failed"
assert_eq "extglob-ok" "$out" "msudo restores extglob syntax"

out="$(msudo msudo_test_fn "a b" 'c$d')" || fail "msudo function failed"
assert_contains "$out" "fn:a b c\$d|$work|" "msudo preserves args/cwd"
assert_contains "$out" "$TEST_MOCK_BIN" "msudo preserves PATH"

out="$(msudo rgi Needle)" || fail "msudo rgi failed"
assert_eq "rg:-i -uuu Needle" "$out" "msudo runs repo rgi alias"

out="$(msudo mnet 8080)" || fail "msudo mnet failed"
assert_contains "$out" "127.0.0.1:8080" "msudo runs repo mnet function"

rc=0
set +e
msudo msudo_test_fail >/dev/null 2>&1
rc=$?
set -e
assert_status 7 "$rc" "msudo preserves command exit status"

rc=0
set +e
msudo >/dev/null 2>&1
rc=$?
set -e
assert_status 1 "$rc" "msudo usage without args"

echo "PASS test_shell_helpers"
