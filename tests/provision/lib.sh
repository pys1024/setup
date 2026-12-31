#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="${PROJECT_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
TEST_TMP="$(mktemp -d "${TMPDIR:-/tmp}/setup-test.XXXXXX")"
trap 'rm -rf "$TEST_TMP"' EXIT
export TEST_TMP

TEST_HOME="$TEST_TMP/home"
TEST_MOCK_BIN="$TEST_TMP/bin"
mkdir -p "$TEST_HOME/.config" "$TEST_HOME/.local/state" "$TEST_HOME/.cache" "$TEST_MOCK_BIN"
export HOME="$TEST_HOME"
export XDG_CONFIG_HOME="$TEST_HOME/.config"
export XDG_STATE_HOME="$TEST_HOME/.local/state"
export XDG_CACHE_HOME="$TEST_HOME/.cache"
export PATH="$TEST_MOCK_BIN:$PATH"

unset WSL_DISTRO_NAME WSL_INTEROP || true
unset DISPLAY WAYLAND_DISPLAY || true
unset http_proxy https_proxy all_proxy HTTP_PROXY HTTPS_PROXY ALL_PROXY no_proxy NO_PROXY SETUP_PROXY_URL || true
unset NVM_BIN NVM_INC || true
export NVM_DIR="$HOME/.nvm"

fail() {
    echo "FAIL: $*" >&2
    exit 1
}

assert_eq() {
    local expected="$1" actual="$2" msg="${3:-assert_eq}"
    [[ "$expected" == "$actual" ]] || fail "$msg: expected [$expected], got [$actual]"
}

assert_contains() {
    local haystack="$1" needle="$2" msg="${3:-assert_contains}"
    [[ "$haystack" == *"$needle"* ]] || fail "$msg: [$needle] not found in [$haystack]"
}

assert_status() {
    local expected="$1" actual="$2" msg="${3:-assert_status}"
    [[ "$actual" -eq "$expected" ]] || fail "$msg: expected status $expected, got $actual"
}

# mock_cmd <name> [script-body]
mock_cmd() {
    local name="$1"
    local file="$TEST_MOCK_BIN/$name"
    if [[ $# -ge 2 ]]; then
        printf '%s\n' "$2" > "$file"
    else
        cat > "$file"
    fi
    chmod +x "$file"
}

new_tmp_file() {
    mktemp "$TEST_TMP/XXXXXX"
}

count_files() {
    local dir="${1:-}"
    if [[ -d "$dir" ]]; then
        find "$dir" -type f 2>/dev/null | wc -l | tr -d ' '
    else
        echo 0
    fi
}
