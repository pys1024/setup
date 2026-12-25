#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
source "$PROJECT_ROOT/provision/lib/common.sh"
source "$PROJECT_ROOT/provision/lib/platform.sh"

write_os_release() {
    local id="$1" version="$2" codename="$3"
    local f
    f="$(new_tmp_file)"
    cat > "$f" <<EOF
ID=$id
VERSION_ID="$version"
VERSION_CODENAME=$codename
EOF
    printf '%s' "$f"
}

NON_WSL_PROC="$(new_tmp_file)"
echo "Linux version 6.8.0-generic (buildd@lcy02) #1 SMP" > "$NON_WSL_PROC"
WSL_PROC="$(new_tmp_file)"
echo "Linux version 5.15.153.1-microsoft-standard-WSL2 (root@) #1 SMP" > "$WSL_PROC"

mock_cmd systemctl <<'EOF'
#!/usr/bin/env bash
exit 1
EOF

export SETUP_OS_RELEASE_FILE="$(write_os_release ubuntu 18.04 bionic)"
export SETUP_PROC_VERSION_FILE="$NON_WSL_PROC"
platform_detect
assert_eq "18.04" "$OS_VERSION_ID" "os version 18.04"
platform_require_supported || fail "18.04 should be supported"

export SETUP_OS_RELEASE_FILE="$(write_os_release ubuntu 20.04 focal)"
platform_detect
assert_eq "20.04" "$OS_VERSION_ID" "os version 20.04"
platform_require_supported || fail "20.04 should be supported"

export SETUP_OS_RELEASE_FILE="$(write_os_release ubuntu 22.04 jammy)"
platform_detect
assert_eq "ubuntu" "$OS_ID" "os id"
assert_eq "22.04" "$OS_VERSION_ID" "os version 22.04"
assert_eq "jammy" "$OS_CODENAME" "codename"
assert_eq "0" "$IS_WSL" "not wsl"
platform_require_supported || fail "22.04 should be supported"

export SETUP_OS_RELEASE_FILE="$(write_os_release ubuntu 24.04 noble)"
platform_detect
assert_eq "24.04" "$OS_VERSION_ID" "os version 24.04"
platform_require_supported || fail "24.04 should be supported"

export SETUP_OS_RELEASE_FILE="$(write_os_release ubuntu 26.04 resolute)"
platform_detect
assert_eq "26.04" "$OS_VERSION_ID" "os version 26.04"
platform_require_supported || fail "26.04 should be supported"

# unsupported Ubuntu version
export SETUP_OS_RELEASE_FILE="$(write_os_release ubuntu 16.04 xenial)"
platform_detect
rc=0
set +e
platform_require_supported >/dev/null 2>&1
rc=$?
set -e
assert_status 2 "$rc" "16.04 unsupported"
SETUP_ALLOW_UNSUPPORTED=1
platform_require_supported >/dev/null 2>&1 || fail "allow-unsupported should pass"
SETUP_ALLOW_UNSUPPORTED=0

# non-Ubuntu
export SETUP_OS_RELEASE_FILE="$(write_os_release debian 12 bookworm)"
platform_detect
assert_eq "debian" "$OS_ID" "debian id"
rc=0
set +e
platform_require_supported >/dev/null 2>&1
rc=$?
set -e
assert_status 2 "$rc" "non-ubuntu"
SETUP_ALLOW_UNSUPPORTED=1
platform_require_supported >/dev/null 2>&1 || fail "allow-unsupported non-ubuntu should pass"
SETUP_ALLOW_UNSUPPORTED=0

# WSL detection via proc version and env
export SETUP_OS_RELEASE_FILE="$(write_os_release ubuntu 24.04 noble)"
export SETUP_PROC_VERSION_FILE="$WSL_PROC"
platform_detect
assert_eq "1" "$IS_WSL" "wsl via proc"
export SETUP_PROC_VERSION_FILE="$NON_WSL_PROC"
export WSL_DISTRO_NAME="Ubuntu-24.04"
platform_detect
assert_eq "1" "$IS_WSL" "wsl via env"
unset WSL_DISTRO_NAME
platform_detect
assert_eq "0" "$IS_WSL" "not wsl unset"

# architecture via mock uname
mock_cmd uname <<'EOF'
#!/usr/bin/env bash
if [[ "${1-}" == "-m" ]]; then echo aarch64; else echo Linux; fi
EOF
platform_detect
assert_eq "aarch64" "$ARCH" "aarch64 arch"
mock_cmd uname <<'EOF'
#!/usr/bin/env bash
if [[ "${1-}" == "-m" ]]; then echo x86_64; else echo Linux; fi
EOF
platform_detect
assert_eq "x86_64" "$ARCH" "x86_64 arch"

# no systemd (mock exits 1)
assert_eq "0" "$HAS_SYSTEMD_USER" "systemd user unavailable"
assert_eq "0" "$HAS_SYSTEMD_SYSTEM" "systemd system unavailable"

# systemd available
mock_cmd systemctl <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
platform_detect
assert_eq "1" "$HAS_SYSTEMD_USER" "systemd user available"
assert_eq "1" "$HAS_SYSTEMD_SYSTEM" "systemd system available"

echo "PASS test_platform"
