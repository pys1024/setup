#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
source "$PROJECT_ROOT/provision/lib/common.sh"
source "$PROJECT_ROOT/provision/lib/task.sh"
source "$PROJECT_ROOT/provision/lib/report.sh"
source "$PROJECT_ROOT/provision/lib/mirror.sh"
source "$PROJECT_ROOT/provision/lib/pkg.sh"
source "$PROJECT_ROOT/provision/tasks/80-node.sh"
source "$PROJECT_ROOT/provision/tasks/81-rust.sh"
source "$PROJECT_ROOT/provision/tasks/82-go.sh"
source "$PROJECT_ROOT/provision/tasks/83-python.sh"
source "$PROJECT_ROOT/provision/tasks/84-java.sh"

export TEST_MOCK_BIN
export APT_LOG="$TEST_TMP/apt.log"
export NVM_LOG="$TEST_TMP/nvm.log"
export NVM_ENV_LOG="$TEST_TMP/nvm-env.log"
export CURL_LOG="$TEST_TMP/curl.log"
export CURL_ENV_LOG="$TEST_TMP/curl-env.log"
export RUSTUP_LOG="$TEST_TMP/rustup.log"
export RUSTUP_ENV_LOG="$TEST_TMP/rustup-env.log"
export APT_INSTALLED="$TEST_TMP/apt-installed"
export APT_AVAILABLE="$TEST_TMP/apt-available"
export FAKE_NVM_SCRIPT="$TEST_TMP/fake-nvm.sh"
export FAKE_RUSTUP_DIR="$TEST_TMP/fake-rustup"
export FAKE_GO_TARBALL="$TEST_TMP/fake-go.tar.gz"
export HIDDEN_CMDS="node npm nvm go java javac rustc cargo rustup brew python3 pip3 apt-cache"
: > "$APT_LOG"; : > "$NVM_LOG"; : > "$NVM_ENV_LOG"; : > "$CURL_LOG"; : > "$RUSTUP_LOG"
: > "$APT_INSTALLED"; : > "$APT_AVAILABLE"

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
mock_cmd apt-cache <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "show" ]]; then
    pkg="${@: -1}"
    grep -qx "$pkg" "$APT_AVAILABLE" 2>/dev/null
    exit $?
fi
exit 1
EOF
mock_cmd aptitude <<'EOF'
#!/usr/bin/env bash
printf 'aptitude %s\n' "$*" >> "$APT_LOG"
if [[ "$*" == *install* ]]; then
    prev=""
    for arg in "$@"; do
        if [[ "$prev" == "install" && "$arg" != -* ]]; then
            echo "$arg" >> "$APT_INSTALLED"
            if [[ "$arg" == openjdk-* ]]; then
                printf '#!/usr/bin/env bash\necho "openjdk 21.0.0"\n' > "$TEST_MOCK_BIN/java"
                printf '#!/usr/bin/env bash\necho "javac 21.0.0"\n' > "$TEST_MOCK_BIN/javac"
                chmod +x "$TEST_MOCK_BIN/java" "$TEST_MOCK_BIN/javac"
            fi
            if [[ "$arg" == python3 ]]; then
                printf '#!/usr/bin/env bash\necho "Python 3.12"\n' > "$TEST_MOCK_BIN/python3"
                printf '#!/usr/bin/env bash\necho "pip 24"\n' > "$TEST_MOCK_BIN/pip3"
                chmod +x "$TEST_MOCK_BIN/python3" "$TEST_MOCK_BIN/pip3"
            fi
        fi
        prev="$arg"
    done
fi
exit 0
EOF
mock_cmd curl <<'EOF'
#!/usr/bin/env bash
printf 'curl %s\n' "$*" >> "$CURL_LOG"
env > "$CURL_ENV_LOG"
out=""; url=""
while [[ $# -gt 0 ]]; do
    case "$1" in
        -o) out="$2"; shift 2 ;;
        --connect-timeout|--max-time) shift 2 ;;
        -fsSL|-fL|-f) shift ;;
        *) url="$1"; shift ;;
    esac
done
if [[ -n "$out" ]]; then
    case "$url" in
        *go*.tar.gz) cp "$FAKE_GO_TARBALL" "$out"; exit 0 ;;
        *) exit 1 ;;
    esac
fi
case "$url" in
    *nvm*install.sh*)
        printf 'mkdir -p "$NVM_DIR"\ncp "%s" "$NVM_DIR/nvm.sh"\n' "$FAKE_NVM_SCRIPT"
        ;;
    *rustup-init.sh*)
        printf 'env > "%s"\nmkdir -p "$CARGO_HOME/bin"\ncp "%s"/* "$CARGO_HOME/bin/"\n' "$RUSTUP_ENV_LOG" "$FAKE_RUSTUP_DIR"
        ;;
    *)
        exit 1
        ;;
esac
EOF

command_exists() {
    local p
    p="$(type -P "$1" 2>/dev/null || true)"
    if [[ -n "$p" ]]; then
        case "$p" in
            "$TEST_MOCK_BIN"/*|"$HOME"/*) return 0 ;;
        esac
    fi
    case " ${HIDDEN_CMDS:-} " in
        *" $1 "*) return 1 ;;
    esac
    [[ -n "$p" ]]
}

reset_state() {
    : > "$APT_LOG"; : > "$NVM_LOG"; : > "$NVM_ENV_LOG"; : > "$CURL_LOG"; : > "$RUSTUP_LOG"
    : > "$APT_INSTALLED"; : > "$APT_AVAILABLE"
    rm -rf "$HOME/.nvm" "$HOME/.cargo" "$HOME/.local" "$HOME/.config/go"
    rm -f "$TEST_TMP/nvm-default" "$TEST_MOCK_BIN/node" "$TEST_MOCK_BIN/npm" "$TEST_MOCK_BIN/go" "$TEST_MOCK_BIN/java" "$TEST_MOCK_BIN/javac" "$TEST_MOCK_BIN/python3" "$TEST_MOCK_BIN/pip3"
    unset TEST_FAKE_NVM_VERSION NVM_BIN
    export NVM_DIR="$HOME/.nvm" CARGO_HOME="$HOME/.cargo" RUSTUP_HOME="$HOME/.rustup"
    report_init
    SETUP_MODE="ensure"
    SETUP_DRY_RUN=0
    SETUP_MIRROR="cn"
    SETUP_STRICT=0
    SETUP_ONLY=""
    SETUP_SKIP=""
    SETUP_NO_DEPS=0
    SETUP_INCLUDE_OPTIONAL=0
    IS_WSL=0
    IS_DESKTOP=1
    ARCH="x86_64"
}

# Fake nvm implementation
cat > "$FAKE_NVM_SCRIPT" <<'EOF'
nvm() {
    printf 'nvm %s\n' "$*" >> "$NVM_LOG"
    printf 'NVM_NODEJS_ORG_MIRROR=%s\n' "${NVM_NODEJS_ORG_MIRROR:-}" >> "$NVM_ENV_LOG"
    if [[ "${1:-}" == "version" && "${2:-}" == "default" ]]; then
        cat "$TEST_TMP/nvm-default" 2>/dev/null || true
        return 0
    fi
    if [[ "${1:-}" == "install" ]]; then
        printf '%s\n' "${TEST_FAKE_NVM_VERSION:-v24.0.0}" > "$TEST_TMP/nvm-default"
        printf '#!/usr/bin/env bash\necho v24.0.0\n' > "$TEST_MOCK_BIN/node"
        printf '#!/usr/bin/env bash\necho 11.0.0\n' > "$TEST_MOCK_BIN/npm"
        chmod +x "$TEST_MOCK_BIN/node" "$TEST_MOCK_BIN/npm"
    fi
    return 0
}
EOF
export NVM_LOG NVM_ENV_LOG TEST_MOCK_BIN

# Fake rustup/cargo/rustc stubs
mkdir -p "$FAKE_RUSTUP_DIR"
printf '#!/usr/bin/env bash\necho "rustup $*" >> "$RUSTUP_LOG"\nexit 0\n' > "$FAKE_RUSTUP_DIR/rustup"
printf '#!/usr/bin/env bash\necho "rustc 1.90.0"\nexit 0\n' > "$FAKE_RUSTUP_DIR/rustc"
printf '#!/usr/bin/env bash\necho "cargo 1.90.0"\nexit 0\n' > "$FAKE_RUSTUP_DIR/cargo"
chmod +x "$FAKE_RUSTUP_DIR/rustup" "$FAKE_RUSTUP_DIR/rustc" "$FAKE_RUSTUP_DIR/cargo"
export RUSTUP_LOG RUSTUP_ENV_LOG

# Build fake Go tarball (go/bin/go reports 1.25.1)
FAKE_GO_DIR="$TEST_TMP/fakego"
mkdir -p "$FAKE_GO_DIR/go/bin"
cat > "$FAKE_GO_DIR/go/bin/go" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "version" ]]; then
    echo "go version go1.25.1 linux/amd64"
    exit 0
fi
if [[ "${1:-}" == "env" && "${2:-}" == "GOPROXY" ]]; then
    if [[ -f "$HOME/.config/go/envfile" ]]; then
        grep '^GOPROXY=' "$HOME/.config/go/envfile" | tail -n 1 | sed 's/^GOPROXY=//' || true
    fi
    exit 0
fi
if [[ "${1:-}" == "env" && "${2:-}" == "-w" ]]; then
    mkdir -p "$HOME/.config/go"
    printf '%s\n' "$3" >> "$HOME/.config/go/envfile"
    exit 0
fi
exit 1
EOF
chmod +x "$FAKE_GO_DIR/go/bin/go"
tar -C "$FAKE_GO_DIR" -czf "$FAKE_GO_TARBALL" go
export SETUP_GO_VERSION="1.25.1"
export SETUP_GO_MIRROR_BASE="https://example.test/go"
export SETUP_GO_TARBALL_SHA256="$(sha256sum "$FAKE_GO_TARBALL" | awk '{print $1}')"

# ── Node ────────────────────────────────────────────────────────────────
reset_state
rc=0; set +e; task_node_check; rc=$?; set -e
assert_status 1 "$rc" "node missing check"
task_node_apply || fail "node install failed"
assert_contains "$(cat "$CURL_LOG")" "install.sh" "nvm installer fetched"
assert_contains "$(cat "$NVM_LOG")" "nvm install --lts" "nvm install lts"
assert_contains "$(cat "$NVM_LOG")" "nvm alias default lts/*" "nvm default alias"
assert_contains "$(cat "$NVM_ENV_LOG")" "NVM_NODEJS_ORG_MIRROR=https://npmmirror.com/mirrors/node/" "node mirror env"
task_node_check || fail "node check after install"
# existing node ensure does not switch
: > "$NVM_LOG"
task_node_apply || fail "node existing apply"
assert_eq "0" "$(wc -l < "$NVM_LOG" | tr -d ' ')" "existing node ensure no nvm call"
# update mode runs nvm install --lts
SETUP_MODE="update"
export TEST_FAKE_NVM_VERSION="v26.15.1"
rc=0; set +e; task_node_check; rc=$?; set -e
assert_status 4 "$rc" "node update check status"
: > "$NVM_LOG"
task_node_apply || fail "node update apply"
assert_contains "$(cat "$NVM_LOG")" "nvm install --lts" "node update nvm install"
assert_contains "$(cat "$NVM_LOG")" "nvm reinstall-packages v24.0.0" "node update migrates global packages"
unset TEST_FAKE_NVM_VERSION
SETUP_MODE="ensure"
# _node_export_path follows the active nvm default instead of the first installed version
reset_state
mkdir -p "$HOME/.nvm/versions/node/v24.0.0/bin" "$HOME/.nvm/versions/node/v26.15.1/bin"
for v in v24.0.0 v26.15.1; do
    printf '#!/usr/bin/env bash\nexit 0\n' > "$HOME/.nvm/versions/node/$v/bin/node"
    printf '#!/usr/bin/env bash\nexit 0\n' > "$HOME/.nvm/versions/node/$v/bin/npm"
    chmod +x "$HOME/.nvm/versions/node/$v/bin/node" "$HOME/.nvm/versions/node/$v/bin/npm"
done
cp "$FAKE_NVM_SCRIPT" "$HOME/.nvm/nvm.sh"
printf 'v26.15.1\n' > "$TEST_TMP/nvm-default"
SAVED_PATH="$PATH"
PATH="/usr/bin:/bin"
_node_export_path || fail "node export path failed"
assert_eq "$HOME/.nvm/versions/node/v26.15.1/bin" "${PATH%%:*}" "node export uses active nvm default"
PATH="$SAVED_PATH"
unset NVM_BIN
# Ubuntu 18.04 / glibc 2.27 cannot run official Node >= 18 binaries; fall back to Node 16
reset_state
mock_cmd getconf <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "GNU_LIBC_VERSION" ]]; then
    echo "glibc 2.27"
    exit 0
fi
exit 1
EOF
task_node_apply || fail "node glibc 2.27 fallback failed"
assert_contains "$(cat "$NVM_LOG")" "nvm install 16" "node glibc 2.27 installs node 16"
assert_contains "$(cat "$NVM_LOG")" "nvm alias default 16" "node glibc 2.27 aliases node 16"
rm -f "$TEST_MOCK_BIN/getconf"

# ── Rust ────────────────────────────────────────────────────────────────
reset_state
rc=0; set +e; task_rust_check; rc=$?; set -e
assert_status 1 "$rc" "rust missing check"
task_rust_apply || fail "rust install failed"
assert_contains "$(cat "$CURL_LOG")" "rustup-init.sh" "rustup installer fetched"
assert_contains "$(cat "$RUSTUP_ENV_LOG")" "RUSTUP_DIST_SERVER=https://rsproxy.cn" "rustup dist mirror env"
assert_contains "$(cat "$RUSTUP_ENV_LOG")" "RUSTUP_UPDATE_ROOT=https://rsproxy.cn/rustup" "rustup update mirror env"
task_rust_check || fail "rust check after install"
SETUP_MODE="update"
rc=0; set +e; task_rust_check; rc=$?; set -e
assert_status 4 "$rc" "rust update check"
task_rust_apply || fail "rust update apply"
assert_contains "$(cat "$RUSTUP_LOG")" "rustup update stable" "rustup update stable"
SETUP_MODE="ensure"
: > "$RUSTUP_LOG"
task_rust_apply || fail "rust existing apply"
assert_eq "0" "$(wc -l < "$RUSTUP_LOG" | tr -d ' ')" "rust existing ensure no update"

# ── Go ──────────────────────────────────────────────────────────────────
reset_state
# existing satisfying go version -> skip
mock_cmd go <<'EOF'
#!/usr/bin/env bash
echo "go version go1.25.1 linux/amd64"
EOF
task_go_check || fail "go 1.25.1 should satisfy min"
: > "$CURL_LOG"
# low version -> tarball install and PATH prepend
mock_cmd go <<'EOF'
#!/usr/bin/env bash
echo "go version go1.24.0 linux/amd64"
EOF
rc=0; set +e; task_go_check; rc=$?; set -e
assert_status 1 "$rc" "go low version check"
task_go_apply || fail "go tarball install failed"
[[ -x "$HOME/.local/go/bin/go" ]] || fail "go tarball not extracted"
assert_contains "$(cat "$CURL_LOG")" "go1.25.1.linux-amd64.tar.gz" "go tarball downloaded from mirror"
assert_contains "$(cat "$CURL_LOG")" "https://example.test/go" "go mirror base"
task_go_check || fail "go check after tarball install"
assert_contains "$(cat "$HOME/.config/go/envfile")" "GOPROXY=https://goproxy.cn,direct" "go env proxy set"
# update mode updates via tarball when brew absent
SETUP_MODE="update"
rc=0; set +e; task_go_check; rc=$?; set -e
assert_status 4 "$rc" "go update check"
rm -f "$SETUP_CACHE_DIR/downloads/go1.25.1.linux-amd64.tar.gz"
: > "$CURL_LOG"
task_go_apply || fail "go update apply"
assert_contains "$(cat "$CURL_LOG")" "go1.25.1.linux-amd64.tar.gz" "go update downloads"
SETUP_MODE="ensure"
# missing checksum must fail closed as NEEDS_USER_ACTION (3), not extract unverified tarball
rm -rf "$HOME/.local/go"
SETUP_GO_TARBALL_SHA256=""
rc=0; set +e; task_go_apply; rc=$?; set -e
assert_status 3 "$rc" "go missing checksum needs user action"
[[ ! -d "$HOME/.local/go" ]] || fail "go extracted without checksum"

# ── Python ──────────────────────────────────────────────────────────────
reset_state
# missing -> apt fallback; mock aptitude creates python3/pip3 stubs
rc=0; set +e; task_python_check; rc=$?; set -e
assert_status 1 "$rc" "python missing"
task_python_apply || fail "python install failed"
assert_contains "$(cat "$APT_LOG")" "aptitude -y install python3" "python apt install"
task_python_check || fail "python check after install"
: > "$APT_LOG"
task_python_apply || fail "python existing apply"
assert_eq "0" "$(wc -l < "$APT_LOG" | tr -d ' ')" "python existing no apt call"

# ── Java ────────────────────────────────────────────────────────────────
reset_state
echo openjdk-17-jdk > "$APT_AVAILABLE"
rc=0; set +e; task_java_check; rc=$?; set -e
assert_status 1 "$rc" "java missing"
task_java_apply || fail "java install failed"
assert_contains "$(cat "$APT_LOG")" "aptitude -y install openjdk-17-jdk" "java fallback jdk17"
[[ "$(cat "$APT_LOG")" != *"openjdk-21-jdk"* ]] || fail "java should fallback to 17"
task_java_check || fail "java check after install"
: > "$APT_LOG"
task_java_apply || fail "java existing apply"
assert_eq "0" "$(wc -l < "$APT_LOG" | tr -d ' ')" "java existing no apt call"

# older Ubuntu may only provide JDK 11/8
reset_state
echo openjdk-11-jdk > "$APT_AVAILABLE"
task_java_apply || fail "java jdk11 fallback failed"
assert_contains "$(cat "$APT_LOG")" "aptitude -y install openjdk-11-jdk" "java fallback jdk11"
assert_contains "$(_java_candidates)" "openjdk-8-jdk" "java candidates include jdk8"

# ── --only node dependency expansion + verify failure -> FAILED ─────────
reset_state
task_system_check() { return 0; }
task_mirrors_check() { return 0; }
task_shell_check() { return 0; }
task_register system system 1 "" "stub" 1
task_register mirrors mirrors 1 "system" "stub" 1
task_register shell shell 1 "" "stub" 1
SETUP_ONLY="node"
SETUP_DRY_RUN=1
report_init
task_run_selected || fail "node deps run"
ids="$(printf '%s\n' "${REPORT_IDS[@]}" | sort | tr '\n' ' ')"
for expected in system mirrors shell node; do
    assert_contains "$ids" "$expected" "node deps include $expected"
done
SETUP_DRY_RUN=0

vtest_check() { return 1; }
vtest_apply() { return 0; }
vtest_verify() { return 1; }
task_register vtest vtest 1 "" "verify fail" 1
report_init
SETUP_ONLY="vtest"
task_run_selected || fail "vtest run"
assert_eq "FAILED" "${REPORT_STATUSES[0]}" "verify failure -> FAILED"

echo "PASS test_languages"
