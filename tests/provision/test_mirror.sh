#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
source "$PROJECT_ROOT/provision/lib/common.sh"
source "$PROJECT_ROOT/provision/lib/task.sh"
source "$PROJECT_ROOT/provision/lib/report.sh"
source "$PROJECT_ROOT/provision/lib/mirror.sh"

export SETUP_BACKUP_DIR="$TEST_TMP/backup"
export MIRROR_LOG="$TEST_TMP/mirror.log"
export APT_UPDATE_FAIL=0
: > "$MIRROR_LOG"

mock_cmd sudo <<'EOF'
#!/usr/bin/env bash
exec "$@"
EOF
mock_cmd aptitude <<'EOF'
#!/usr/bin/env bash
printf 'aptitude %s\n' "$*" >> "$MIRROR_LOG"
if [[ "${APT_UPDATE_FAIL:-0}" == "1" ]]; then
    exit 1
fi
exit 0
EOF

APT_DIR="$TEST_TMP/etc/apt"
mkdir -p "$APT_DIR/sources.list.d"
export SETUP_APT_SOURCES_LIST="$APT_DIR/sources.list"
export SETUP_APT_SOURCES_DIR="$APT_DIR/sources.list.d"

# legacy sources.list: cn -> mirror, third-party preserved, idempotent no backup
cat > "$SETUP_APT_SOURCES_LIST" <<'EOF'
deb http://archive.ubuntu.com/ubuntu noble main restricted
deb http://security.ubuntu.com/ubuntu noble-security main
deb http://ports.ubuntu.com/ubuntu-ports noble main
deb http://thirdparty.example/ubuntu stable main
EOF
SETUP_MIRROR=cn
mirror_apt_apply || fail "apt legacy cn failed"
content="$(cat "$SETUP_APT_SOURCES_LIST")"
assert_contains "$content" "https://mirrors.ustc.edu.cn/ubuntu noble" "archive mirror"
assert_contains "$content" "https://mirrors.ustc.edu.cn/ubuntu noble-security" "security mirror"
assert_contains "$content" "https://mirrors.ustc.edu.cn/ubuntu-ports noble" "ports mirror"
assert_contains "$content" "http://thirdparty.example/ubuntu" "third-party preserved"
assert_contains "$(cat "$MIRROR_LOG")" "aptitude update" "apt update validated"
# second run unchanged, no new backups
backup_count_before="$(find "$SETUP_BACKUP_DIR" -type f 2>/dev/null | wc -l | tr -d ' ')"
MIRROR_LAST_CHANGED=1
mirror_apt_apply || fail "apt legacy second run failed"
assert_eq "0" "$MIRROR_LAST_CHANGED" "second run unchanged"
assert_eq "$backup_count_before" "$(find "$SETUP_BACKUP_DIR" -type f 2>/dev/null | wc -l | tr -d ' ')" "no backup on unchanged"

# official restores archive/security/ports
SETUP_MIRROR=official
mirror_apt_apply || fail "apt official failed"
content="$(cat "$SETUP_APT_SOURCES_LIST")"
assert_contains "$content" "http://archive.ubuntu.com/ubuntu" "archive official"
assert_contains "$content" "http://security.ubuntu.com/ubuntu" "security official"
assert_contains "$content" "http://ports.ubuntu.com/ubuntu-ports noble" "ports official"
assert_contains "$content" "http://thirdparty.example/ubuntu" "third-party still preserved"

# deb822 ubuntu.sources: cn/official + third-party file untouched
cat > "$APT_DIR/sources.list.d/ubuntu.sources" <<'EOF'
Types: deb
URIs: http://archive.ubuntu.com/ubuntu/
Suites: noble noble-updates noble-backports
Components: main restricted universe multiverse
Signed-By: /usr/share/keyrings/ubuntu-archive-keyring.gpg

Types: deb
URIs: http://security.ubuntu.com/ubuntu/
Suites: noble-security
Components: main restricted universe multiverse
Signed-By: /usr/share/keyrings/ubuntu-archive-keyring.gpg
EOF
cat > "$APT_DIR/sources.list.d/thirdparty.sources" <<'EOF'
Types: deb
URIs: https://thirdparty.example/apt
Suites: stable
Components: main
EOF
third_hash="$(sha256sum "$APT_DIR/sources.list.d/thirdparty.sources" | awk '{print $1}')"
SETUP_MIRROR=cn
mirror_apt_apply || fail "apt deb822 cn failed"
deb="$(cat "$APT_DIR/sources.list.d/ubuntu.sources")"
assert_contains "$deb" "URIs: https://mirrors.ustc.edu.cn/ubuntu" "deb822 cn archive"
[[ "$deb" != *"archive.ubuntu.com"* && "$deb" != *"security.ubuntu.com"* ]] || fail "deb822 cn hosts remain"
assert_eq "$third_hash" "$(sha256sum "$APT_DIR/sources.list.d/thirdparty.sources" | awk '{print $1}')" "third-party file untouched"
SETUP_MIRROR=official
mirror_apt_apply || fail "apt deb822 official failed"
deb="$(cat "$APT_DIR/sources.list.d/ubuntu.sources")"
assert_contains "$deb" "URIs: http://archive.ubuntu.com/ubuntu/" "deb822 official archive"
assert_contains "$deb" "URIs: http://security.ubuntu.com/ubuntu/" "deb822 official security"

# switching between managed mirror profiles rewrites the previous mirror host
SETUP_MIRROR=cn
SETUP_MIRROR_PROFILE=tuna
mirror_apt_apply || fail "apt deb822 tuna failed"
deb="$(cat "$APT_DIR/sources.list.d/ubuntu.sources")"
assert_contains "$deb" "mirrors.tuna.tsinghua.edu.cn" "deb822 tuna host"
SETUP_MIRROR_PROFILE=aliyun
mirror_apt_apply || fail "apt deb822 aliyun switch failed"
deb="$(cat "$APT_DIR/sources.list.d/ubuntu.sources")"
assert_contains "$deb" "mirrors.aliyun.com/ubuntu" "deb822 switched to aliyun"
[[ "$deb" != *"mirrors.tuna.tsinghua.edu.cn"* ]] || fail "old tuna mirror not replaced"
SETUP_MIRROR_PROFILE=""

# validation failure rolls back both legacy and deb822
cp "$SETUP_APT_SOURCES_LIST" "$TEST_TMP/orig.list"
cp "$APT_DIR/sources.list.d/ubuntu.sources" "$TEST_TMP/orig.sources"
SETUP_MIRROR=cn
APT_UPDATE_FAIL=1
rc=0
set +e
mirror_apt_apply >/dev/null 2>&1
rc=$?
set -e
assert_status 1 "$rc" "apt validation failure"
diff -u "$TEST_TMP/orig.list" "$SETUP_APT_SOURCES_LIST" >/dev/null || fail "legacy rollback failed"
diff -u "$TEST_TMP/orig.sources" "$APT_DIR/sources.list.d/ubuntu.sources" >/dev/null || fail "deb822 rollback failed"
APT_UPDATE_FAIL=0

# npm: preserve allow-scripts and token, update registry, idempotent
NPMRC="$HOME/.npmrc"
cat > "$NPMRC" <<'EOF'
allow-scripts=@opencode/cli
//registry.example/:_authToken=dummy-token
registry=https://old.example/
EOF
cp "$NPMRC" "$TEST_TMP/npm.orig"
SETUP_MIRROR=cn
mirror_npm_apply || fail "npm cn failed"
npm_content="$(cat "$NPMRC")"
assert_contains "$npm_content" "registry=https://registry.npmmirror.com" "npm registry cn"
assert_contains "$npm_content" "allow-scripts=@opencode/cli" "npm allow-scripts preserved"
assert_contains "$npm_content" "//registry.example/:_authToken=dummy-token" "npm token preserved"
backup_before="$(find "$SETUP_BACKUP_DIR" -type f 2>/dev/null | wc -l | tr -d ' ')"
MIRROR_LAST_CHANGED=1
mirror_npm_apply || fail "npm second run"
assert_eq "0" "$MIRROR_LAST_CHANGED" "npm unchanged second run"
assert_eq "$backup_before" "$(find "$SETUP_BACKUP_DIR" -type f 2>/dev/null | wc -l | tr -d ' ')" "npm no backup unchanged"
SETUP_MIRROR=official
mirror_npm_apply || fail "npm official failed"
assert_contains "$(cat "$NPMRC")" "registry=https://registry.npmjs.org/" "npm official"

# pip: migrate old symlink, cn template, idempotent, official removes managed file
PIP_DIR="$XDG_CONFIG_HOME/pip"
PIP_CONF="$PIP_DIR/pip.conf"
REPO_PIP="$TEST_TMP/repo-pip"
mkdir -p "$REPO_PIP"
printf '[global]\nindex-url = https://old.example/simple\n' > "$REPO_PIP/pip.conf"
mkdir -p "$(dirname "$PIP_DIR")"
ln -s "$REPO_PIP" "$PIP_DIR"
SETUP_MIRROR=cn
mirror_pip_apply || fail "pip cn failed"
[[ ! -L "$PIP_DIR" ]] || fail "pip symlink not migrated"
assert_contains "$(cat "$PIP_CONF")" "pypi.tuna.tsinghua.edu.cn" "pip tuna index"
assert_eq "https://old.example/simple" "$(grep -o 'https://[^ ]*' "$REPO_PIP/pip.conf")" "repo pip file untouched"
assert_eq "1" "$(grep -c 'index-url' "$PIP_CONF")" "pip single index line"
MIRROR_LAST_CHANGED=1
mirror_pip_apply || fail "pip second run"
assert_eq "0" "$MIRROR_LAST_CHANGED" "pip unchanged"
SETUP_MIRROR=official
mirror_pip_apply || fail "pip official failed"
[[ ! -e "$PIP_CONF" ]] || fail "pip official should remove managed file"

# pip: fresh pip.conf has a single [global] section and is idempotent
rm -rf "$PIP_DIR"
SETUP_MIRROR=cn
mirror_pip_apply || fail "pip fresh cn failed"
assert_eq "1" "$(grep -c '^\[global\]$' "$PIP_CONF")" "pip fresh single global section"
assert_contains "$(cat "$PIP_CONF")" "index-url = https://pypi.tuna.tsinghua.edu.cn/simple" "pip fresh index"
assert_contains "$(cat "$PIP_CONF")" "trusted-host = pypi.tuna.tsinghua.edu.cn" "pip fresh trusted-host"
MIRROR_LAST_CHANGED=1
mirror_pip_apply || fail "pip fresh second run failed"
assert_eq "0" "$MIRROR_LAST_CHANGED" "pip fresh unchanged second run"
SETUP_MIRROR=official
mirror_pip_apply || fail "pip fresh official failed"

# pip preserves unrelated user keys across cn/official
printf '[global]\ntimeout = 30\n' > "$PIP_CONF"
SETUP_MIRROR=cn
mirror_pip_apply || fail "pip cn preserve custom failed"
assert_contains "$(cat "$PIP_CONF")" "timeout = 30" "pip custom key preserved cn"
assert_contains "$(cat "$PIP_CONF")" "pypi.tuna.tsinghua.edu.cn" "pip cn mirror with custom"
SETUP_MIRROR=official
mirror_pip_apply || fail "pip official preserve custom failed"
assert_contains "$(cat "$PIP_CONF")" "timeout = 30" "pip custom key preserved official"
[[ "$(cat "$PIP_CONF")" != *"pypi.tuna.tsinghua.edu.cn"* ]] || fail "pip official should remove managed mirror keys"

# cargo: migrate old symlink, cn rsproxy, idempotent, official no replace-with
CARGO_DIR="$HOME/.cargo"
CARGO_CONF="$CARGO_DIR/config.toml"
REPO_CARGO="$TEST_TMP/repo-cargo.toml"
mkdir -p "$CARGO_DIR"
printf '[source.crates-io]\nreplace-with = "old"\n' > "$REPO_CARGO"
ln -s "$REPO_CARGO" "$CARGO_CONF"
SETUP_MIRROR=cn
mirror_cargo_apply || fail "cargo cn failed"
[[ ! -L "$CARGO_CONF" ]] || fail "cargo symlink not migrated"
assert_contains "$(cat "$CARGO_CONF")" "rsproxy-sparse" "cargo rsproxy"
assert_contains "$(cat "$REPO_CARGO")" 'replace-with = "old"' "repo cargo untouched"
MIRROR_LAST_CHANGED=1
mirror_cargo_apply || fail "cargo second run"
assert_eq "0" "$MIRROR_LAST_CHANGED" "cargo unchanged"
SETUP_MIRROR=official
mirror_cargo_apply || fail "cargo official failed"
cargo_content="$(cat "$CARGO_CONF")"
[[ "$cargo_content" != *"rsproxy-sparse"* ]] || fail "cargo official still has rsproxy"
[[ "$cargo_content" != *"replace-with"* ]] || fail "cargo official has replace-with"
printf '\n[build]\njobs = 2\n' >> "$CARGO_CONF"
SETUP_MIRROR=cn
mirror_cargo_apply || fail "cargo cn preserve custom failed"
assert_contains "$(cat "$CARGO_CONF")" "[build]" "cargo custom section preserved cn"
assert_contains "$(cat "$CARGO_CONF")" "jobs = 2" "cargo custom key preserved cn"
assert_contains "$(cat "$CARGO_CONF")" "rsproxy-sparse" "cargo cn mirror with custom"
SETUP_MIRROR=official
mirror_cargo_apply || fail "cargo official preserve custom failed"
assert_contains "$(cat "$CARGO_CONF")" "[build]" "cargo custom section preserved official"
assert_contains "$(cat "$CARGO_CONF")" "jobs = 2" "cargo custom key preserved official"
[[ "$(cat "$CARGO_CONF")" != *"rsproxy-sparse"* ]] || fail "cargo official still has rsproxy after custom"

# env.sh: content and idempotence
SETUP_MIRROR=cn
mirror_env_apply || fail "env cn failed"
ENV_F="$SETUP_CONFIG_DIR/env.sh"
[[ -f "$ENV_F" ]] || fail "env.sh missing"
env_content="$(cat "$ENV_F")"
assert_contains "$env_content" '.local/bin' "env path local"
assert_contains "$env_content" '.cargo/bin' "env path cargo"
assert_contains "$env_content" 'RUSTUP_DIST_SERVER="https://rsproxy.cn"' "env rustup mirror"
assert_contains "$env_content" 'GOPROXY="https://goproxy.cn,direct"' "env goproxy"
assert_contains "$env_content" 'HOMEBREW_BREW_GIT_REMOTE' "env homebrew mirror"
dedup_path="$(HOME="$HOME" PATH="/usr/bin:$HOME/.cargo/bin:/home/linuxbrew/.linuxbrew/bin:/usr/bin:$HOME/.local/bin" bash -c 'source "$1"; printf "%s" "$PATH"' _ "$ENV_F")"
assert_eq "$HOME/.local/bin" "${dedup_path%%:*}" "env managed path first"
count_local="$(printf '%s' "$dedup_path" | tr ':' '\n' | grep -Fxc "$HOME/.local/bin")"
count_cargo="$(printf '%s' "$dedup_path" | tr ':' '\n' | grep -Fxc "$HOME/.cargo/bin")"
count_brew="$(printf '%s' "$dedup_path" | tr ':' '\n' | grep -Fxc /home/linuxbrew/.linuxbrew/bin)"
count_usr="$(printf '%s' "$dedup_path" | tr ':' '\n' | grep -Fxc /usr/bin)"
assert_eq "1" "$count_local" "env path local deduped"
assert_eq "1" "$count_cargo" "env path cargo deduped"
assert_eq "1" "$count_brew" "env path brew deduped"
assert_eq "1" "$count_usr" "env path inherited deduped"
MIRROR_LAST_CHANGED=1
mirror_env_apply || fail "env second run"
assert_eq "0" "$MIRROR_LAST_CHANGED" "env unchanged"
SETUP_MIRROR=official
mirror_env_apply || fail "env official failed"
env_content="$(cat "$ENV_F")"
assert_contains "$env_content" 'GOPROXY="https://proxy.golang.org,direct"' "env official goproxy"
assert_contains "$env_content" 'RUSTUP_DIST_SERVER="https://static.rust-lang.org"' "env official rustup"
[[ "$env_content" != *"rsproxy.cn"* ]] || fail "env official has rsproxy"

# plan-only detection reports placeholder/changed env.sh
SETUP_MIRROR=cn
mirror_env_apply || fail "env restore cn for plan test"
printf '# Local provisioning environment (generated by setup.sh)\n' > "$ENV_F"
MIRROR_LAST_CHANGED=0
SETUP_MIRROR_PLAN_ONLY=1
mirror_env_apply || fail "env plan placeholder"
unset SETUP_MIRROR_PLAN_ONLY
assert_eq "1" "$MIRROR_LAST_CHANGED" "env plan detects placeholder file"
mirror_env_apply || fail "env restore after placeholder plan"

# --mirror keep writes nothing
ENV_BEFORE="$(sha256sum "$ENV_F" | awk '{print $1}')"
NPM_BEFORE="$(sha256sum "$NPMRC" | awk '{print $1}')"
SETUP_MIRROR=keep
mirror_env_apply || fail "keep env"
mirror_npm_apply || fail "keep npm"
assert_eq "$ENV_BEFORE" "$(sha256sum "$ENV_F" | awk '{print $1}')" "keep env unchanged"
assert_eq "$NPM_BEFORE" "$(sha256sum "$NPMRC" | awk '{print $1}')" "keep npm unchanged"

# Internal/corporate mirrors via environment and secrets.env
export SETUP_MIRROR_APT_URI="http://mirrors.corp.example/ubuntu"
export SETUP_MIRROR_PIP_INDEX_URL="http://pypi.corp.example/simple"
export SETUP_MIRROR_CARGO_INDEX="sparse+http://cargo.corp.example/index/"
export SETUP_MIRROR_RUSTUP_DIST_SERVER="http://rust.corp.example"
export SETUP_MIRROR_GOPROXY="http://go.corp.example,direct"
export SETUP_MIRROR_BREW_BASE_URL="http://brew.corp.example"
mkdir -p "$SETUP_CONFIG_DIR"
printf 'SETUP_MIRROR_NPM_REGISTRY="http://npm.corp.example/"\n' > "$SETUP_CONFIG_DIR/secrets.env"
chmod 600 "$SETUP_CONFIG_DIR/secrets.env"
SETUP_MIRROR=cn
mirror_apt_apply || fail "internal apt mirror failed"
apt_content="$(cat "$SETUP_APT_SOURCES_LIST")"
assert_contains "$apt_content" "http://mirrors.corp.example/ubuntu" "internal apt archive"
assert_contains "$apt_content" "http://mirrors.corp.example/ubuntu-ports" "internal apt ports derived"
[[ "$apt_content" != *"mirrors.ustc.edu.cn"* && "$apt_content" != *"archive.ubuntu.com"* ]] || fail "internal apt left public hosts"
MIRROR_LAST_CHANGED=1
mirror_apt_apply || fail "internal apt second run failed"
assert_eq "0" "$MIRROR_LAST_CHANGED" "internal apt idempotent"

mirror_pip_apply || fail "internal pip mirror failed"
pip_content="$(cat "$PIP_CONF")"
assert_contains "$pip_content" "index-url = http://pypi.corp.example/simple" "internal pip index"
assert_contains "$pip_content" "trusted-host = pypi.corp.example" "internal pip trusted host derived"

mirror_npm_apply || fail "internal npm mirror failed"
assert_contains "$(cat "$NPMRC")" "registry=http://npm.corp.example/" "internal npm registry from secrets"

mirror_cargo_apply || fail "internal cargo mirror failed"
cargo_content="$(cat "$CARGO_CONF")"
assert_contains "$cargo_content" 'replace-with = "internal"' "internal cargo replace-with"
assert_contains "$cargo_content" "sparse+http://cargo.corp.example/index/" "internal cargo index"
assert_contains "$cargo_content" "[build]" "internal cargo keeps custom section"
[[ "$cargo_content" != *"rsproxy-sparse"* ]] || fail "internal cargo still has rsproxy"

mirror_env_apply || fail "internal env mirror failed"
env_content="$(cat "$ENV_F")"
assert_contains "$env_content" 'RUSTUP_DIST_SERVER="http://rust.corp.example"' "internal rustup dist"
assert_contains "$env_content" 'RUSTUP_UPDATE_ROOT="http://rust.corp.example/rustup"' "internal rustup update root"
assert_contains "$env_content" 'HOMEBREW_BREW_GIT_REMOTE="http://brew.corp.example/brew.git"' "internal brew base"
assert_contains "$env_content" 'GOPROXY="http://go.corp.example,direct"' "internal goproxy"
unset SETUP_MIRROR_APT_URI SETUP_MIRROR_PIP_INDEX_URL SETUP_MIRROR_CARGO_INDEX \
    SETUP_MIRROR_RUSTUP_DIST_SERVER SETUP_MIRROR_GOPROXY SETUP_MIRROR_BREW_BASE_URL
rm -f "$SETUP_CONFIG_DIR/secrets.env"
SETUP_MIRROR=cn

# Task check/apply wiring: mirror task reports and dry-run changes nothing
source "$PROJECT_ROOT/provision/tasks/20-mirrors.sh"
report_init
SETUP_MODE="ensure"
SETUP_DRY_RUN=1
SETUP_MIRROR=cn
SETUP_ONLY="mirrors"
# fake deps not needed when calling task functions directly
INFO_BEFORE="$(tar -cf - "$TEST_TMP/etc" "$HOME/.npmrc" "$HOME/.cargo" "$SETUP_CONFIG_DIR" 2>/dev/null | sha256sum | awk '{print $1}')"
rc=0
task_mirrors_check || rc=$?
assert_eq "1" "$rc" "mirror check detects outdated config"
task_mirrors_check || rc=$? # dry-run check must not modify
INFO_AFTER="$(tar -cf - "$TEST_TMP/etc" "$HOME/.npmrc" "$HOME/.cargo" "$SETUP_CONFIG_DIR" 2>/dev/null | sha256sum | awk '{print $1}')"
assert_eq "$INFO_BEFORE" "$INFO_AFTER" "mirror check/dry-run no writes"
assert_eq "7" "${#REPORT_MIRRORS[@]}" "mirror report entries exist"
for entry in "${REPORT_MIRRORS[@]}"; do
    comp="${entry%%$'\t'*}"
    case "$comp" in
        apt|pip|npm|cargo|rustup|brew|go) ;;
        *) fail "unexpected mirror component: $comp" ;;
    esac
done
SETUP_DRY_RUN=0

echo "PASS test_mirror"
