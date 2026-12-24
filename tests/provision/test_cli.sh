#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
source "$PROJECT_ROOT/provision/lib/common.sh"
source "$PROJECT_ROOT/provision/lib/cli.sh"

# defaults
setup_parse_args
assert_eq "ensure" "$SETUP_MODE" "default mode"
assert_eq "0" "$SETUP_DRY_RUN" "default dry-run"
assert_eq "0" "$SETUP_CHECK_ONLY" "default check-only"
assert_eq "cn" "$SETUP_MIRROR" "default mirror"
assert_eq "0" "$SETUP_STRICT" "default strict"
assert_eq "0" "$SETUP_NON_INTERACTIVE" "default non-interactive"
assert_eq "0" "$SETUP_APT_FULL_UPGRADE" "default apt full upgrade"
assert_eq "0" "$SETUP_ALLOW_UNSUPPORTED" "default allow unsupported"
assert_eq "0" "$SETUP_NO_DEPS" "default no-deps"
assert_eq "0" "$SETUP_INCLUDE_OPTIONAL" "default include optional"
assert_eq "" "$SETUP_ONLY" "default only"
assert_eq "" "$SETUP_SKIP" "default skip"
assert_eq "" "$SETUP_REPORT_JSON" "default report json"
assert_eq "0" "$SETUP_LIST_GROUPS" "default list groups"
assert_eq "0" "$SETUP_LIST_TOOLS" "default list tools"
assert_eq "0" "$SETUP_LIST_SKILLS" "default list skills"

setup_parse_args --update
assert_eq "update" "$SETUP_MODE" "update mode"
setup_parse_args --check
assert_eq "1" "$SETUP_CHECK_ONLY" "check-only flag"
assert_eq "1" "$SETUP_DRY_RUN" "check-only implies dry-run"
setup_parse_args --status
assert_eq "1" "$SETUP_CHECK_ONLY" "status alias"
setup_parse_args -u
assert_eq "update" "$SETUP_MODE" "short update"
setup_parse_args -d
assert_eq "1" "$SETUP_DRY_RUN" "short dry-run"
setup_parse_args -c
assert_eq "1" "$SETUP_CHECK_ONLY" "short check"
setup_parse_args -S
assert_eq "1" "$SETUP_CHECK_ONLY" "short status"

setup_parse_args --only system,node --skip desktop --mirror official \
    --strict --non-interactive --apt-full-upgrade --allow-unsupported --no-deps \
    --include-optional --report-json "$TEST_TMP/report.json" --secrets-file "$TEST_TMP/secrets.env"
assert_eq "system,node" "$SETUP_ONLY" "only"
assert_eq "desktop" "$SETUP_SKIP" "skip"
assert_eq "official" "$SETUP_MIRROR" "mirror"
assert_eq "1" "$SETUP_STRICT" "strict"
assert_eq "1" "$SETUP_NON_INTERACTIVE" "non-interactive"
assert_eq "1" "$SETUP_APT_FULL_UPGRADE" "apt full upgrade"
assert_eq "1" "$SETUP_ALLOW_UNSUPPORTED" "allow unsupported"
assert_eq "1" "$SETUP_NO_DEPS" "no-deps"
assert_eq "1" "$SETUP_INCLUDE_OPTIONAL" "include optional"
assert_eq "$TEST_TMP/report.json" "$SETUP_REPORT_JSON" "report json"
assert_eq "$TEST_TMP/secrets.env" "$SETUP_SECRETS_FILE" "secrets file"

setup_parse_args --list-groups
assert_eq "1" "$SETUP_LIST_GROUPS" "list groups"
setup_parse_args --list-tools
assert_eq "1" "$SETUP_LIST_TOOLS" "list tools"
setup_parse_args --list-skills
assert_eq "1" "$SETUP_LIST_SKILLS" "list skills"

# short flags with values and equals forms
setup_parse_args -o system,node -s desktop -m official -M tuna \
    -t -n -a -U -D -i -f "$TEST_TMP/short.env" -j "$TEST_TMP/short.json" \
    --no-color --verbose --quiet
assert_eq "system,node" "$SETUP_ONLY" "short only"
assert_eq "desktop" "$SETUP_SKIP" "short skip"
assert_eq "official" "$SETUP_MIRROR" "short mirror"
assert_eq "tuna" "$SETUP_MIRROR_PROFILE" "short mirror profile"
assert_eq "1" "$SETUP_STRICT" "short strict"
assert_eq "1" "$SETUP_NON_INTERACTIVE" "short non-interactive"
assert_eq "1" "$SETUP_APT_FULL_UPGRADE" "short apt full upgrade"
assert_eq "1" "$SETUP_ALLOW_UNSUPPORTED" "short allow unsupported"
assert_eq "1" "$SETUP_NO_DEPS" "short no-deps"
assert_eq "1" "$SETUP_INCLUDE_OPTIONAL" "short include optional"
assert_eq "$TEST_TMP/short.env" "$SETUP_SECRETS_FILE" "short secrets file"
assert_eq "$TEST_TMP/short.json" "$SETUP_REPORT_JSON" "short report json"
assert_eq "1" "$SETUP_NO_COLOR" "short no-color"
assert_eq "1" "$SETUP_VERBOSE" "short verbose"
assert_eq "1" "$SETUP_QUIET" "short quiet"

setup_parse_args -o=system -s=desktop -m=keep -M=aliyun \
    -f="$TEST_TMP/eq.env" -j="$TEST_TMP/eq.json"
assert_eq "system" "$SETUP_ONLY" "-o=value"
assert_eq "desktop" "$SETUP_SKIP" "-s=value"
assert_eq "keep" "$SETUP_MIRROR" "-m=value"
assert_eq "aliyun" "$SETUP_MIRROR_PROFILE" "-M=value"
assert_eq "$TEST_TMP/eq.env" "$SETUP_SECRETS_FILE" "-f=value"
assert_eq "$TEST_TMP/eq.json" "$SETUP_REPORT_JSON" "-j=value"

setup_parse_args -g
assert_eq "1" "$SETUP_LIST_GROUPS" "short list groups"
setup_parse_args -T
assert_eq "1" "$SETUP_LIST_TOOLS" "short list tools"
setup_parse_args -k
assert_eq "1" "$SETUP_LIST_SKILLS" "short list skills"
setup_parse_args -h
assert_eq "1" "$SETUP_SHOW_HELP" "short help"

setup_parse_args lazygit
assert_eq "tool:lazygit" "$SETUP_ONLY" "legacy lazygit"
assert_eq "lazygit" "$SETUP_LEGACY_TOOL" "legacy tool name"
setup_parse_args fzf
assert_eq "tool:fzf" "$SETUP_ONLY" "legacy fzf"
setup_parse_args ghostty
assert_eq "tool:ghostty" "$SETUP_ONLY" "legacy ghostty"

assert_parse_fails() {
    local rc=0
    set +e
    setup_parse_args "$@" >/dev/null 2>&1
    rc=$?
    set -e
    assert_status 2 "$rc" "parse should fail: $*"
}
assert_parse_fails --unknown-flag
assert_parse_fails --mirror
assert_parse_fails --mirror bad
assert_parse_fails --only
assert_parse_fails --dry-run --report-json "$TEST_TMP/x.json"
assert_parse_fails -z
assert_parse_fails -m
assert_parse_fails -m bad
assert_parse_fails -o
assert_parse_fails -d -j "$TEST_TMP/x.json"
assert_parse_fails bogus-tool

# executable entrypoint behavior
help_out="$(bash "$PROJECT_ROOT/setup.sh" --help)"
assert_contains "$help_out" "--update" "help update"
assert_contains "$help_out" "--dry-run" "help dry-run"
assert_contains "$help_out" "--check" "help check"
assert_contains "$help_out" "--only" "help only"
assert_contains "$help_out" "--skip" "help skip"
assert_contains "$help_out" "--mirror" "help mirror"
assert_contains "$help_out" "--non-interactive" "help non-interactive"
assert_contains "$help_out" "--list-skills" "help list-skills"
for short_opt in -u -d -c -S -o -s -D -i -m -M -a -t -n -f -j -g -T -k -U -C -v -q -h; do
    assert_contains "$help_out" "$short_opt," "help short option $short_opt"
done

rc=0
set +e
bash "$PROJECT_ROOT/setup.sh" --definitely-unknown >/dev/null 2>&1
rc=$?
set -e
assert_status 2 "$rc" "unknown flag exit"

echo "PASS test_cli"
