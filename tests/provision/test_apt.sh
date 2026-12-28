#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
source "$PROJECT_ROOT/provision/lib/common.sh"
source "$PROJECT_ROOT/provision/lib/task.sh"
source "$PROJECT_ROOT/provision/lib/report.sh"
source "$PROJECT_ROOT/provision/lib/pkg.sh"

export TEST_MOCK_BIN APT_LOG="$TEST_TMP/apt.log" APT_ENV_LOG="$TEST_TMP/apt-env.log" INSTALLED_FILE="$TEST_TMP/installed"
export MOCK_APTITUDE_MISSING=0
export APTITUDE_FAIL=0
: > "$APT_LOG"
: > "$INSTALLED_FILE"

# Mock commands. Avoid executing any real package manager.
mock_cmd sudo <<'EOF'
#!/usr/bin/env bash
exec "$@"
EOF
mock_cmd dpkg-query <<'EOF'
#!/usr/bin/env bash
pkg="${@: -1}"
if grep -qx "$pkg" "$INSTALLED_FILE" 2>/dev/null; then
    printf 'install ok installed\n'
else
    printf 'install ok not-installed\n'
fi
EOF
mock_cmd aptitude <<'EOF'
#!/usr/bin/env bash
printf 'aptitude %s\n' "$*" >> "$APT_LOG"
printf 'http_proxy=%s\nhttps_proxy=%s\n' "${http_proxy:-}" "${https_proxy:-}" >> "$APT_ENV_LOG"
if [[ "${APTITUDE_FAIL:-0}" == "1" && "$*" == *install* ]]; then
    exit 1
fi
if [[ "$*" == *install* ]]; then
    prev=""
    for arg in "$@"; do
        if [[ "$prev" == "install" && "$arg" != -* ]]; then
            echo "$arg" >> "$INSTALLED_FILE"
        fi
        prev="$arg"
    done
fi
exit 0
EOF
mock_cmd apt-get <<'EOF'
#!/usr/bin/env bash
printf 'apt-get %s\n' "$*" >> "$APT_LOG"
if [[ "$*" == *"install"*"aptitude"* ]]; then
    touch "$TEST_TMP/aptitude_installed"
fi
exit 0
EOF

# Override command_exists so we can simulate aptitude initially missing even
# though the host may have /usr/bin/aptitude installed.
command_exists() {
    if [[ "$1" == "aptitude" && "${MOCK_APTITUDE_MISSING:-0}" == "1" && ! -f "$TEST_TMP/aptitude_installed" ]]; then
        return 1
    fi
    type -P "$1" >/dev/null 2>&1
}

# Small test manifest with a desktop-conditioned package.
MANIFEST="$TEST_TMP/apt.tsv"
printf 'alpha\tsystem\t1\t-\tbase\nbeta\tsystem\t1\t-\tbase\n' > "$MANIFEST"
printf 'desk\tsystem\t1\tdesktop\tdesktop only\n' >> "$MANIFEST"
export SETUP_APT_MANIFEST="$MANIFEST"
export OS_ID="ubuntu" OS_VERSION_ID="24.04" OS_CODENAME="noble" IS_WSL=0 IS_DESKTOP=0 ARCH="x86_64"

# condition checks
manifest_condition_ok "-" || fail "dash condition"
manifest_condition_ok "desktop" && fail "desktop false?"
IS_DESKTOP=1
manifest_condition_ok "desktop" || fail "desktop true"
IS_DESKTOP=0
manifest_condition_ok "non-wsl" || fail "non-wsl true"
IS_WSL=1
manifest_condition_ok "non-wsl" && fail "non-wsl false"
IS_WSL=0
manifest_condition_ok "ubuntu>=22.04" || fail "ubuntu >= condition"
OS_VERSION_ID=20.04
manifest_condition_ok "ubuntu>=22.04" && fail "ubuntu >= false"
manifest_condition_ok "ubuntu<20.04" && fail "ubuntu < false"
OS_VERSION_ID=18.04
manifest_condition_ok "ubuntu<20.04" || fail "ubuntu < condition"
OS_VERSION_ID=24.04

# Real manifest: release-specific apt package selection
REAL_MANIFEST="$PROJECT_ROOT/provision/manifests/apt-packages.tsv"
export SETUP_APT_MANIFEST="$REAL_MANIFEST"
: > "$INSTALLED_FILE"
OS_ID=ubuntu
OS_VERSION_ID=18.04
missing_1804="$(manifest_apt_missing)"
assert_contains "$missing_1804" "net-tools" "18.04 includes net-tools"
assert_contains "$missing_1804" "libncurses5-dev" "18.04 uses libncurses5-dev"
[[ "$missing_1804" != *"libncurses-dev"$'\n'* && "$missing_1804" != *"libncurses-dev "* ]] || fail "18.04 must not require libncurses-dev"
[[ "$missing_1804" != *"wl-clipboard"* ]] || fail "18.04 must not require wl-clipboard"
OS_VERSION_ID=20.04
missing_2004="$(manifest_apt_missing)"
assert_contains "$missing_2004" "net-tools" "20.04 includes net-tools"
assert_contains "$missing_2004" "libncurses-dev" "20.04 uses libncurses-dev"
assert_contains "$missing_2004" "wl-clipboard" "20.04 uses wl-clipboard"
[[ "$missing_2004" != *"libncurses5-dev"* ]] || fail "20.04 must not require libncurses5-dev"
OS_VERSION_ID=24.04
export SETUP_APT_MANIFEST="$MANIFEST"

# bootstrap only when aptitude missing
rm -f "$TEST_TMP/aptitude_installed"
: > "$APT_LOG"
MOCK_APTITUDE_MISSING=1
aptitude_bootstrap || fail "bootstrap failed"
assert_contains "$(cat "$APT_LOG")" "apt-get update" "apt-get update"
assert_contains "$(cat "$APT_LOG")" "install -y aptitude" "apt-get install aptitude"
lines="$(grep -c 'apt-get install' "$APT_LOG")"
assert_eq "1" "$lines" "bootstrap once"
: > "$APT_LOG"
aptitude_bootstrap || fail "bootstrap idempotent"
assert_eq "0" "$(wc -l < "$APT_LOG" | tr -d ' ')" "no call when aptitude exists"
MOCK_APTITUDE_MISSING=0

# install only missing packages
printf 'alpha\n' > "$INSTALLED_FILE"
: > "$APT_LOG"
aptitude_install_missing alpha beta gamma || fail "install missing"
apt_log="$(cat "$APT_LOG")"
assert_contains "$apt_log" "aptitude -y install beta gamma" "only missing packages"
[[ "$apt_log" != *" aptitude -y install alpha"* ]] || fail "alpha should not be installed"

# all installed -> no calls
printf 'alpha\nbeta\n' > "$INSTALLED_FILE"
: > "$APT_LOG"
aptitude_install_missing alpha beta || fail "all installed no-op"
assert_eq "0" "$(wc -l < "$APT_LOG" | tr -d ' ')" "aptitude not called when all installed"

# dry-run does not execute
: > "$APT_LOG"
SETUP_DRY_RUN=1
printf 'alpha\n' > "$INSTALLED_FILE"
aptitude_install_missing alpha beta || fail "dry-run install"
assert_eq "0" "$(wc -l < "$APT_LOG" | tr -d ' ')" "dry-run no commands"
SETUP_DRY_RUN=0

# upgrade modes
printf 'alpha\nbeta\n' > "$INSTALLED_FILE"
: > "$APT_LOG"
aptitude_upgrade safe || fail "upgrade safe"
assert_contains "$(cat "$APT_LOG")" "aptitude update" "aptitude update"
assert_contains "$(cat "$APT_LOG")" "aptitude -y safe-upgrade" "safe-upgrade"
: > "$APT_LOG"
aptitude_upgrade full || fail "upgrade full"
assert_contains "$(cat "$APT_LOG")" "aptitude -y full-upgrade" "full-upgrade"

# task system: ensure all installed -> OK, no commands
source "$PROJECT_ROOT/provision/tasks/10-system.sh"
report_init
: > "$APT_LOG"
SETUP_ONLY=""
SETUP_SKIP=""
SETUP_DRY_RUN=0
SETUP_MODE="ensure"
IS_DESKTOP=0
printf 'alpha\nbeta\n' > "$INSTALLED_FILE"
task_register system system 1 "" "System"
# ensure aptitude visible
touch "$TEST_TMP/aptitude_installed"
task_run_selected || fail "system task run"
assert_eq "OK" "${REPORT_STATUSES[0]}" "system OK"
assert_eq "system" "${REPORT_IDS[0]}" "system id"
assert_eq "0" "$(wc -l < "$APT_LOG" | tr -d ' ')" "no command when OK"

# task system: missing packages -> INSTALLED and only missing passed
report_init
: > "$APT_LOG"
printf 'alpha\n' > "$INSTALLED_FILE"
SETUP_ONLY="system"
task_run_selected || fail "system missing run"
assert_eq "INSTALLED" "${REPORT_STATUSES[0]}" "system installed"
assert_contains "$(cat "$APT_LOG")" "aptitude -y install beta" "installed missing beta"
[[ "$(cat "$APT_LOG")" != *"install desk"* ]] || fail "desktop-conditioned package should be skipped"

# desktop condition adds package when IS_DESKTOP=1
report_init
: > "$APT_LOG"
IS_DESKTOP=1
printf 'alpha\nbeta\n' > "$INSTALLED_FILE"
SETUP_ONLY="system"
task_run_selected || fail "system desktop run"
assert_eq "INSTALLED" "${REPORT_STATUSES[0]}" "desktop package installed"
assert_contains "$(cat "$APT_LOG")" "install desk" "desk package passed"
IS_DESKTOP=0

# update mode: safe-upgrade and full-upgrade
report_init
: > "$APT_LOG"
printf 'alpha\nbeta\n' > "$INSTALLED_FILE"
SETUP_MODE="update"
SETUP_APT_FULL_UPGRADE=0
SETUP_ONLY="system"
task_run_selected || fail "system update run"
assert_eq "UPDATED" "${REPORT_STATUSES[0]}" "system updated"
apt_log="$(cat "$APT_LOG")"
assert_contains "$apt_log" "aptitude update" "update aptitude update"
assert_contains "$apt_log" "aptitude -y safe-upgrade" "update safe-upgrade"
[[ "$apt_log" != *"full-upgrade"* ]] || fail "should not full-upgrade by default"

report_init
: > "$APT_LOG"
SETUP_APT_FULL_UPGRADE=1
task_run_selected || fail "system full update run"
assert_contains "$(cat "$APT_LOG")" "aptitude -y full-upgrade" "full-upgrade flag"
SETUP_APT_FULL_UPGRADE=0
SETUP_MODE="ensure"

# configured proxy is passed through sudo to aptitude
printf 'alpha\n' > "$INSTALLED_FILE"
: > "$APT_LOG"; : > "$APT_ENV_LOG"
export SETUP_PROXY_URL="http://proxy.corp.example:8080"
aptitude_install_missing beta || fail "apt proxy install failed"
assert_contains "$(cat "$APT_ENV_LOG")" "http_proxy=http://proxy.corp.example:8080" "apt uses configured proxy"
assert_contains "$(cat "$APT_ENV_LOG")" "https_proxy=http://proxy.corp.example:8080" "apt uses configured https proxy"
unset SETUP_PROXY_URL

# failure in system is FAILED but subsequent task continues
report_init
: > "$APT_LOG"
printf 'alpha\n' > "$INSTALLED_FILE"
task_after_check() { return 0; }
task_register after system 1 "" "After"
SETUP_ONLY="system,after"
APTITUDE_FAIL=1
task_run_selected || fail "failure run returned nonzero"
assert_eq "FAILED" "${REPORT_STATUSES[0]}" "system failed"
assert_eq "OK" "${REPORT_STATUSES[1]}" "subsequent task still runs"
APTITUDE_FAIL=0

# dry-run lists missing without execution
report_init
: > "$APT_LOG"
printf 'alpha\n' > "$INSTALLED_FILE"
SETUP_ONLY="system"
SETUP_DRY_RUN=1
task_run_selected || fail "dry-run system"
assert_eq "MISSING" "${REPORT_STATUSES[0]}" "dry-run status"
assert_eq "0" "$(wc -l < "$APT_LOG" | tr -d ' ')" "dry-run no commands"
SETUP_DRY_RUN=0

# setup.sh --only system --dry-run lists missing packages without executing
: > "$APT_LOG"
printf 'alpha\n' > "$INSTALLED_FILE"
dry_out="$(bash "$PROJECT_ROOT/setup.sh" --only system --dry-run 2>&1)" || fail "setup dry-run failed"
assert_contains "$dry_out" "system" "setup reports system"
assert_contains "$dry_out" "MISSING" "setup dry-run lists missing"
assert_eq "0" "$(wc -l < "$APT_LOG" | tr -d ' ')" "setup dry-run did not invoke package manager"

echo "PASS test_apt"
