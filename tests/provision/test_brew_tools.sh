#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
source "$PROJECT_ROOT/provision/lib/common.sh"
source "$PROJECT_ROOT/provision/lib/task.sh"
source "$PROJECT_ROOT/provision/lib/report.sh"
source "$PROJECT_ROOT/provision/lib/mirror.sh"
source "$PROJECT_ROOT/provision/lib/pkg.sh"

export TEST_MOCK_BIN
export APT_LOG="$TEST_TMP/apt.log"
export BREW_LOG="$TEST_TMP/brew.log"
export CARGO_LOG="$TEST_TMP/cargo.log"
export CURL_LOG="$TEST_TMP/curl.log"
export BREW_ENV_LOG="$TEST_TMP/brew-env.log"
export APT_INSTALLED="$TEST_TMP/apt-installed"
export BREW_INSTALLED="$TEST_TMP/brew-installed"
export CARGO_INSTALLED="$TEST_TMP/cargo-installed"
export BREW_OUTDATED="$TEST_TMP/brew-outdated"
export SETUP_BREW_PREFIX="$TEST_TMP/brew-prefix"
export CARGO_HOME="$TEST_HOME/.cargo"
export MOCK_BREW_MISSING=0
export MOCK_BREW_UNAVAILABLE=0
export MOCK_BREW_INSTALL_FAIL=0
: > "$APT_LOG"; : > "$BREW_LOG"; : > "$CARGO_LOG"; : > "$CURL_LOG"
: > "$APT_INSTALLED"; : > "$BREW_INSTALLED"; : > "$CARGO_INSTALLED"; : > "$BREW_OUTDATED"

mock_cmd sudo <<'EOF'
#!/usr/bin/env bash
exec "$@"
EOF
mock_cmd dpkg-query <<'EOF'
#!/usr/bin/env bash
pkg="${@: -1}"
if grep -qx "$pkg" "$APT_INSTALLED" 2>/dev/null; then
    printf 'install ok installed\n'
else
    printf 'install ok not-installed\n'
fi
EOF
mock_cmd aptitude <<'EOF'
#!/usr/bin/env bash
printf 'aptitude %s\n' "$*" >> "$APT_LOG"
if [[ "$*" == *install* ]]; then
    prev=""
    for arg in "$@"; do
        if [[ "$prev" == "install" && "$arg" != -* ]]; then
            echo "$arg" >> "$APT_INSTALLED"
        fi
        prev="$arg"
    done
fi
exit 0
EOF
mock_cmd brew <<'EOF'
#!/usr/bin/env bash
printf 'brew %s\n' "$*" >> "$BREW_LOG"
case "${1:-}" in
    list)
        formula="${@: -1}"
        grep -qx "$formula" "$BREW_INSTALLED" 2>/dev/null
        ;;
    info)
        exit 0
        ;;
    install)
        if [[ "${MOCK_BREW_INSTALL_FAIL:-0}" == "1" ]]; then
            exit 1
        fi
        shift
        for f in "$@"; do echo "$f" >> "$BREW_INSTALLED"; done
        exit 0
        ;;
    outdated)
        cat "$BREW_OUTDATED" 2>/dev/null || true
        exit 0
        ;;
    update)
        exit 0
        ;;
    upgrade)
        shift
        for f in "$@"; do echo "$f" >> "$BREW_INSTALLED"; done
        exit 0
        ;;
    *)
        exit 0
        ;;
esac
EOF
mock_cmd cargo <<'EOF'
#!/usr/bin/env bash
printf 'cargo %s\n' "$*" >> "$CARGO_LOG"
if [[ "${1:-}" == "install" && "${2:-}" == "--list" ]]; then
    while IFS= read -r crate; do
        [[ -n "$crate" ]] && printf '%s v1.0.0:\n' "$crate"
    done < "$CARGO_INSTALLED"
    exit 0
fi
if [[ "${1:-}" == "install" ]]; then
    shift
    local_crate=""
    local_root="${CARGO_HOME:-$HOME/.cargo}"
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --locked|--force) shift ;;
            --root) local_root="$2"; shift 2 ;;
            *) local_crate="$1"; echo "$1" >> "$CARGO_INSTALLED"; shift ;;
        esac
    done
    if [[ "$local_crate" == "yazi-build" ]]; then
        printf 'yazi-build-install-root=%s\n' "${CARGO_INSTALL_ROOT:-}" >> "$CARGO_LOG"
        mkdir -p "$local_root/bin"
        printf '#!/usr/bin/env bash\nexit 0\n' > "$local_root/bin/yazi"
        printf '#!/usr/bin/env bash\nexit 0\n' > "$local_root/bin/ya"
        chmod +x "$local_root/bin/yazi" "$local_root/bin/ya"
    fi
    exit 0
fi
exit 0
EOF
mock_cmd curl <<'EOF'
#!/usr/bin/env bash
printf 'curl %s\n' "$*" >> "$CURL_LOG"
env > "$CURL_ENV_LOG"
printf 'env > "%s"\ntouch "%s"\n' "$BREW_ENV_LOG" "$TEST_TMP/brew_installed"
EOF
export CURL_ENV_LOG="$TEST_TMP/curl-env.log"

command_exists() {
    # Hide host-installed user tools so provider tests only see mocks/state files.
    if [[ "$1" == "bat" || "$1" == "rg" || "$1" == "delta" || "$1" == "yazi" || "$1" == "ya" ]]; then
        return 1
    fi
    if [[ "$1" == "brew" ]]; then
        if [[ "${MOCK_BREW_UNAVAILABLE:-0}" == "1" ]]; then return 1; fi
        if [[ "${MOCK_BREW_MISSING:-0}" == "1" && ! -f "$TEST_TMP/brew_installed" ]]; then return 1; fi
    fi
    type -P "$1" >/dev/null 2>&1
}

TOOLS_MANIFEST="$TEST_TMP/tools.tsv"
BREW_MANIFEST="$TEST_TMP/brew.tsv"
CARGO_MANIFEST="$TEST_TMP/cargo.tsv"
export SETUP_TOOLS_MANIFEST="$TOOLS_MANIFEST"
export SETUP_BREW_PACKAGES_MANIFEST="$BREW_MANIFEST"
export SETUP_CARGO_TOOLS_MANIFEST="$CARGO_MANIFEST"

write_manifests() {
    cat > "$TOOLS_MANIFEST" <<'EOF'
jq	cli	1	1	brew,apt	jq	jq	ok	ok	jq
bat	cli	1	1	brew,cargo	bat	bat	ok	ok	bat
EOF
    cat > "$BREW_MANIFEST" <<'EOF'
jq	cli	1	jq	jq
bat	cli	1	bat	bat
delta	cli	1	delta	delta
EOF
    cat > "$CARGO_MANIFEST" <<'EOF'
bat	bat	cli	1	bat
EOF
}
write_manifests

source "$PROJECT_ROOT/provision/tasks/70-brew.sh"
source "$PROJECT_ROOT/provision/tasks/90-tools.sh"

reset_state() {
    : > "$APT_LOG"; : > "$BREW_LOG"; : > "$CARGO_LOG"; : > "$CURL_LOG"; : > "$BREW_ENV_LOG"
    : > "$APT_INSTALLED"; : > "$BREW_INSTALLED"; : > "$CARGO_INSTALLED"; : > "$BREW_OUTDATED"
    rm -rf "$CARGO_HOME/bin"
    report_init
    SETUP_MODE="ensure"
    SETUP_DRY_RUN=0
    SETUP_ONLY=""
    SETUP_SKIP=""
    SETUP_NO_DEPS=0
    SETUP_INCLUDE_OPTIONAL=0
    SETUP_MIRROR="cn"
    SETUP_STRICT=0
    IS_WSL=0
    IS_DESKTOP=1
}

# 1) apt jq existing -> provider apt, no brew install call; report tool table
reset_state
cat > "$TOOLS_MANIFEST" <<'EOF'
jq	cli	1	1	brew,apt	jq	jq	ok	ok	jq
EOF
echo jq > "$APT_INSTALLED"
pd="$(provider_detect jq)" || fail "provider detect jq should succeed"
assert_eq "apt" "${pd%%$'\t'*}" "jq provider apt"
task_cli_check || fail "cli check should pass with apt jq"
tool_line=""
for entry in "${REPORT_TOOLS[@]}"; do
    [[ "${entry%%$'\t'*}" == "jq" ]] && tool_line="$entry"
done
assert_contains "$tool_line" "ready" "report jq ready"
assert_contains "$tool_line" "apt" "report jq provider apt"
task_cli_apply || fail "cli apply no-op"
[[ "$(cat "$BREW_LOG")" != *"install"* ]] || fail "brew install must not be called for apt jq"
[[ "$(cat "$APT_LOG")" != *"install"* ]] || fail "aptitude install must not be called for apt jq"

# 1b) apt package names differing from tool ids are detected without duplicates
reset_state
cat > "$TOOLS_MANIFEST" <<'EOF'
fd	cli	1	1	brew,cargo	fd	fd	ok	ok	fd
dust	cli	1	1	brew,cargo	dust	dust	ok	ok	dust
bat	cli	1	1	brew,cargo	bat	bat	ok	ok	bat
EOF
printf 'fd-find\ndu-dust\nbat\n' > "$APT_INSTALLED"
mock_cmd fdfind <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
mock_cmd dust <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
mock_cmd batcat <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
for tool in fd dust bat; do
    pd="$(provider_detect "$tool")" || fail "provider detect apt alias $tool"
    assert_eq "apt" "${pd%%$'\t'*}" "$tool detected as apt"
done
assert_contains "$(provider_detect bat)" "batcat" "bat apt path uses batcat"
assert_contains "$(provider_detect fd)" "fdfind" "fd apt path uses fdfind"
task_cli_apply || fail "cli apply apt aliases no-op"
[[ "$(cat "$BREW_LOG")" != *"install"* ]] || fail "apt aliased tools must not be brew installed"
[[ "$(cat "$CARGO_LOG")" != *"install --locked"* ]] || fail "apt aliased tools must not be cargo installed"

# 2) brew missing -> bootstrap installer receives mirror env, idempotent
reset_state
rm -f "$TEST_TMP/brew_installed"
MOCK_BREW_MISSING=1
export SETUP_BREW_INSTALL_URL="https://example.test/install.sh"
brew_ensure_installed || fail "brew bootstrap failed"
[[ -f "$TEST_TMP/brew_installed" ]] || fail "installer did not run"
env_content="$(cat "$BREW_ENV_LOG")"
assert_contains "$env_content" "HOMEBREW_BREW_GIT_REMOTE=https://mirrors.ustc.edu.cn/brew.git" "brew mirror env"
assert_contains "$env_content" "NONINTERACTIVE=1" "brew noninteractive"
assert_contains "$(cat "$CURL_LOG")" "https://example.test/install.sh" "brew installer url"
: > "$CURL_LOG"
brew_ensure_installed || fail "brew ensure second call"
assert_eq "0" "$(wc -l < "$CURL_LOG" | tr -d ' ')" "brew second call no curl"
MOCK_BREW_MISSING=0

# 3) brew_install_missing only missing; dry-run no calls; upgrade only managed outdated
reset_state
echo formulaA > "$BREW_INSTALLED"
brew_install_missing formulaA formulaB || fail "brew install missing"
assert_contains "$(cat "$BREW_LOG")" "brew install formulaB" "brew installs only missing"
[[ "$(cat "$BREW_LOG")" != *"brew install formulaA"* ]] || fail "brew reinstalled installed formula"
: > "$BREW_LOG"
brew_install_missing formulaA formulaB || fail "brew install second no-op"
[[ "$(cat "$BREW_LOG")" != *"brew install"* ]] || fail "brew reinstalled when already installed"
: > "$BREW_LOG"
SETUP_DRY_RUN=1
brew_install_missing formulaC || fail "brew dry-run"
[[ "$(cat "$BREW_LOG")" != *"brew install"* ]] || fail "brew dry-run called install"
SETUP_DRY_RUN=0

reset_state
printf 'bat\nunmanaged\n' > "$BREW_OUTDATED"
brew_upgrade_managed || fail "brew upgrade managed"
brew_log="$(cat "$BREW_LOG")"
assert_contains "$brew_log" "brew update" "brew update"
assert_contains "$brew_log" "brew upgrade bat" "brew upgrades managed outdated"
[[ "$brew_log" != *"unmanaged"* ]] || fail "brew should not upgrade unmanaged"

# 4) brew unavailable -> cargo fallback; installs missing tool
reset_state
write_manifests
MOCK_BREW_UNAVAILABLE=1
# make apt jq present only; bat missing
echo jq > "$APT_INSTALLED"
task_cli_apply || fail "cli apply cargo fallback failed"
cargo_log="$(cat "$CARGO_LOG")"
assert_contains "$cargo_log" "cargo install --locked bat" "cargo fallback install"
[[ "$(cat "$BREW_LOG")" != *"brew install bat"* ]] || fail "brew should not install bat when unavailable"
pd="$(provider_detect bat)" || fail "provider detect bat after cargo install"
assert_eq "cargo" "${pd%%$'\t'*}" "bat provider cargo after install"
MOCK_BREW_UNAVAILABLE=0

# 4b) brew install failure -> cargo fallback via yazi-build
reset_state
cat > "$TOOLS_MANIFEST" <<'EOF'
jq	cli	1	1	brew,apt	jq	jq	ok	ok	jq
yazi	cli	1	1	brew,cargo	yazi	yazi	ok	ok	yazi
ya	cli	1	1	brew,cargo	yazi	ya	ok	ok	ya
EOF
cat > "$BREW_MANIFEST" <<'EOF'
jq	cli	1	jq	jq
yazi	cli	1	yazi	yazi
EOF
cat > "$CARGO_MANIFEST" <<'EOF'
yazi-build	yazi	cli	1	yazi
yazi-build	ya	cli	1	yazi-cli
EOF
echo jq > "$APT_INSTALLED"
MOCK_BREW_INSTALL_FAIL=1
task_cli_apply || fail "brew install failure cargo fallback failed"
brew_log="$(cat "$BREW_LOG")"
assert_contains "$brew_log" "brew install yazi" "brew attempted before cargo fallback"
cargo_log="$(cat "$CARGO_LOG")"
assert_contains "$cargo_log" "cargo install --force yazi-build" "cargo fallback installs yazi-build"
[[ "$cargo_log" != *"yazi-fm"* && "$cargo_log" != *"yazi-cli"* ]] || fail "old yazi-fm/yazi-cli crates must not be used"
assert_eq "1" "$(grep -c 'cargo install --force yazi-build' "$CARGO_LOG")" "yazi-build installed once"
pd="$(provider_detect yazi)" || fail "provider detect yazi after cargo fallback"
assert_eq "cargo" "${pd%%$'\t'*}" "yazi provider cargo after brew failure"
pd="$(provider_detect ya)" || fail "provider detect ya after cargo fallback"
assert_eq "cargo" "${pd%%$'\t'*}" "ya provider cargo after brew failure"
MOCK_BREW_INSTALL_FAIL=0

# 4c) source replacement: yazi-build uses an isolated crates.io cargo home/root
reset_state
cat > "$TOOLS_MANIFEST" <<'EOF'
jq	cli	1	1	brew,apt	jq	jq	ok	ok	jq
yazi	cli	1	1	brew,cargo	yazi	yazi	ok	ok	yazi
ya	cli	1	1	brew,cargo	yazi	ya	ok	ok	ya
EOF
cat > "$CARGO_MANIFEST" <<'EOF'
yazi-build	yazi	cli	1	yazi
yazi-build	ya	cli	1	yazi-cli
EOF
echo jq > "$APT_INSTALLED"
mkdir -p "$CARGO_HOME"
printf '[source.crates-io]\nreplace-with = "rsproxy-sparse"\n' > "$CARGO_HOME/config.toml"
MOCK_BREW_INSTALL_FAIL=1
task_cli_apply || fail "yazi-build source replacement fallback failed"
cargo_log="$(cat "$CARGO_LOG")"
assert_contains "$cargo_log" "cargo install --force yazi-build --root $CARGO_HOME" "yazi-build uses --root under source replacement"
assert_contains "$cargo_log" "yazi-build-install-root=$CARGO_HOME" "yazi-build copies binaries to user cargo root"
MOCK_BREW_INSTALL_FAIL=0
rm -f "$CARGO_HOME/config.toml"
write_manifests

# 4d) stale yazi-build tracking without yazi binary must reinstall
reset_state
echo yazi-build > "$CARGO_INSTALLED"
: > "$CARGO_LOG"
cargo_install_missing yazi-build || fail "stale yazi-build reinstall failed"
assert_contains "$(cat "$CARGO_LOG")" "cargo install --force yazi-build" "stale yazi-build is reinstalled"
[[ -x "$CARGO_HOME/bin/yazi" && -x "$CARGO_HOME/bin/ya" ]] || fail "yazi-build binaries missing after reinstall"

# 5) update mode brew task upgrades managed outdated only
reset_state
echo jq > "$APT_INSTALLED"
printf 'bat\nunmanaged\n' > "$BREW_OUTDATED"
SETUP_MODE="update"
report_init
SETUP_ONLY="brew"
# make sure only brew task exists relevant; stubs later
task_run_selected || fail "brew update task run"
assert_eq "UPDATED" "${REPORT_STATUSES[0]}" "brew task updated status"
brew_log="$(cat "$BREW_LOG")"
assert_contains "$brew_log" "brew update" "brew task update"
assert_contains "$brew_log" "brew upgrade bat" "brew task upgrade managed"
[[ "$brew_log" != *"unmanaged"* ]] || fail "brew task unmanaged not upgraded"
SETUP_MODE="ensure"

# 6) --only cli expands brew/system/mirrors/dotfiles/shell dependencies
reset_state
cat > "$TOOLS_MANIFEST" <<'EOF'
jq	cli	1	1	brew,apt	jq	jq	ok	ok	jq
EOF
echo jq > "$APT_INSTALLED"
# stub dependency tasks
task_system_check() { return 0; }
task_mirrors_check() { return 0; }
task_dotfiles_check() { return 0; }
task_shell_check() { return 0; }
task_rust_check() { return 0; }
task_register system system 1 "" "stub system" 1
task_register mirrors mirrors 1 "system" "stub mirrors" 1
task_register dotfiles dotfiles 1 "" "stub dotfiles" 1
task_register shell shell 1 "dotfiles" "stub shell" 1
task_register rust rust 1 "" "stub rust" 1
report_init
SETUP_ONLY="cli"
task_run_selected || fail "cli dependency run"
ids="$(printf '%s\n' "${REPORT_IDS[@]}" | sort | tr '\n' ' ')"
for expected in brew cli dotfiles mirrors rust shell system; do
    assert_contains "$ids" "$expected" "cli deps include $expected"
done
assert_eq "OK" "${REPORT_STATUSES[${#REPORT_STATUSES[@]}-1]}" "cli status OK"

# Real manifests: yazi prefers brew but supports cargo fallback for yazi and ya
unset SETUP_TOOLS_MANIFEST SETUP_BREW_PACKAGES_MANIFEST SETUP_CARGO_TOOLS_MANIFEST
_tool_load yazi || fail "real manifest yazi missing"
assert_eq "brew,cargo" "$TOOL_PROVIDER_PREFS" "real yazi providers"
_tool_load ya || fail "real manifest ya missing"
assert_eq "brew,cargo" "$TOOL_PROVIDER_PREFS" "real ya providers"
_cargo_crate_for_binary yazi || fail "real cargo yazi mapping missing"
assert_eq "yazi-build" "$CARGO_TOOL_CRATE" "real cargo yazi crate"
_cargo_crate_for_binary ya || fail "real cargo ya mapping missing"
assert_eq "yazi-build" "$CARGO_TOOL_CRATE" "real cargo ya crate"

echo "PASS test_brew_tools"
