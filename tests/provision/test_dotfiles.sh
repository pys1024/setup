#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
source "$PROJECT_ROOT/provision/lib/common.sh"
source "$PROJECT_ROOT/provision/lib/task.sh"
source "$PROJECT_ROOT/provision/lib/report.sh"
source "$PROJECT_ROOT/provision/tasks/30-dotfiles.sh"
source "$PROJECT_ROOT/provision/tasks/40-shell.sh"

export SETUP_BACKUP_DIR="$TEST_TMP/backup"
REPO="$TEST_TMP/repo"
mkdir -p "$REPO/.config/systemd/user" "$REPO/.codex" "$REPO/.config/opencode" "$REPO/.config/agent-tracker" "$REPO/.config/ghostty" "$REPO/.config/lazygit" "$REPO/.config/zsh" "$REPO/.config/fish" "$REPO/.config/ranger" "$REPO/.config/neofetch" "$REPO/.config/yazi"
printf 'repo bashrc\n' > "$REPO/.bashrc"
printf 'source_if_exists ~/.config/setup/env.sh\n' >> "$REPO/.bashrc"
for f in .bash_alias .bash_func .inputrc .vimrc .fzfrc .gitconfig .gitprompt .tmux.conf tmux.sh \
    .codex/config.toml .codex/auth.json .codex/AGENTS.md .codex/notify.py \
    .config/systemd/user/agent-tracker-server.service .config/starship.toml .config/starship-tmux.toml; do
    mkdir -p "$REPO/$(dirname "$f")"
    printf 'x\n' > "$REPO/$f"
done
export SETUP_DOTFILES_REPO_ROOT="$REPO"

# Direct symlink_ensure behavior
printf 'foo\n' > "$REPO/foo.txt"
symlink_ensure foo.txt link.txt || fail "symlink create"
[[ -L "$HOME/link.txt" && "$(readlink "$HOME/link.txt")" == "$REPO/foo.txt" ]] || fail "link target wrong"
backup_before="$(count_files "$SETUP_BACKUP_DIR")"
SYMLINK_LAST_CHANGED=1
symlink_ensure foo.txt link.txt || fail "symlink idempotent"
assert_eq "0" "$SYMLINK_LAST_CHANGED" "symlink unchanged"
assert_eq "$backup_before" "$(count_files "$SETUP_BACKUP_DIR")" "no backup correct link"

# replace regular file with backup
rm -f "$HOME/link.txt"
printf 'old\n' > "$HOME/link.txt"
symlink_ensure foo.txt link.txt || fail "symlink replace"
[[ -L "$HOME/link.txt" ]] || fail "link not replaced"
find "$SETUP_BACKUP_DIR" -type f -name link.txt | grep -q . || fail "old link backup missing"
backup_file="$(find "$SETUP_BACKUP_DIR" -type f -name link.txt | head -n1)"
assert_eq "old" "$(cat "$backup_file")" "backup content"

# dry-run does not create link
rm -f "$HOME/dry.txt"
SETUP_DRY_RUN=1
symlink_ensure foo.txt dry.txt || fail "dry symlink"
SYMLINK_LAST_CHANGED=0
symlink_ensure foo.txt dry.txt || fail "dry symlink repeat"
assert_eq "1" "$SYMLINK_LAST_CHANGED" "dry-run reports changed"
[[ ! -e "$HOME/dry.txt" && ! -L "$HOME/dry.txt" ]] || fail "dry-run created symlink"
SETUP_DRY_RUN=0

# symlinks through an equivalent repo path and self-referential symlinks
ln -s "$REPO" "$TEST_TMP/repo-link"
export SETUP_DOTFILES_REPO_ROOT="$TEST_TMP/repo-link"
ln -s "$REPO/foo.txt" "$HOME/same.txt"
SYMLINK_LAST_CHANGED=1
symlink_ensure foo.txt same.txt || fail "equivalent repo path symlink"
assert_eq "0" "$SYMLINK_LAST_CHANGED" "equivalent symlink unchanged"
assert_eq "$REPO/foo.txt" "$(readlink "$HOME/same.txt")" "equivalent symlink target preserved"
ln -s "$HOME/self.txt" "$HOME/self.txt"
SYMLINK_LAST_CHANGED=0
symlink_ensure foo.txt self.txt || fail "self symlink repair"
assert_eq "1" "$SYMLINK_LAST_CHANGED" "self symlink repaired"
assert_eq "$TEST_TMP/repo-link/foo.txt" "$(readlink "$HOME/self.txt")" "repaired symlink target"
export SETUP_DOTFILES_REPO_ROOT="$REPO"

# Legacy local config symlinks get migrated preserving content
LEGACY="$TEST_TMP/legacy"
mkdir -p "$LEGACY/pip"
printf 'allow-scripts=@opencode/cli\n' > "$LEGACY/npmrc"
printf '[source.crates-io]\nreplace-with = "x"\n' > "$LEGACY/cargo.toml"
printf '[global]\nindex-url = https://legacy/simple\n' > "$LEGACY/pip/pip.conf"
ln -s "$LEGACY/npmrc" "$HOME/.npmrc"
mkdir -p "$HOME/.cargo"
ln -s "$LEGACY/cargo.toml" "$HOME/.cargo/config.toml"
ln -s "$LEGACY/pip" "$HOME/.config/pip"

# Task check/apply
report_init
rc=0
set +e
task_dotfiles_check
rc=$?
set -e
assert_status 1 "$rc" "dotfiles check should report changes"
report_init
task_dotfiles_apply || fail "dotfiles apply failed"
[[ -L "$HOME/.bashrc" && "$(readlink "$HOME/.bashrc")" == "$REPO/.bashrc" ]] || fail ".bashrc symlink"
[[ -L "$HOME/.setup" && "$(readlink "$HOME/.setup")" == "$REPO" ]] || fail ".setup symlink"
[[ -L "$HOME/.tmux.conf" ]] || fail ".tmux.conf symlink"
[[ ! -L "$HOME/.npmrc" && -f "$HOME/.npmrc" ]] || fail ".npmrc should be regular file"
assert_contains "$(cat "$HOME/.npmrc")" "allow-scripts=@opencode/cli" "npmrc content preserved"
[[ ! -L "$HOME/.cargo/config.toml" && -f "$HOME/.cargo/config.toml" ]] || fail "cargo config should be regular file"
assert_contains "$(cat "$HOME/.cargo/config.toml")" 'replace-with = "x"' "cargo content preserved"
[[ ! -L "$HOME/.config/pip" && -d "$HOME/.config/pip" ]] || fail "pip dir should be regular dir"
assert_contains "$(cat "$HOME/.config/pip/pip.conf")" "legacy/simple" "pip content preserved"

# second check OK, no new changes/backup
backup_before="$(count_files "$SETUP_BACKUP_DIR")"
report_init
task_dotfiles_check || fail "dotfiles check should be OK after apply"
assert_eq "$backup_before" "$(count_files "$SETUP_BACKUP_DIR")" "no backup on second check"

# Shell hook + env placeholder task
export SETUP_FONTS_DIR="$TEST_TMP/unused-fonts"
export SETUP_CONFIG_DIR="$TEST_TMP/setup-config"
ENV_FILE="$SETUP_CONFIG_DIR/env.sh"
rm -rf "$SETUP_CONFIG_DIR"
report_init
rc=0
set +e
task_shell_check
rc=$?
set -e
assert_status 1 "$rc" "shell check missing env.sh"
task_shell_apply || fail "shell apply"
[[ -f "$ENV_FILE" ]] || fail "shell env placeholder missing"
assert_eq "644" "$(stat -c '%a' "$ENV_FILE")" "env placeholder mode"
report_init
task_shell_check || fail "shell check after apply"
assert_contains "$(cat "$REPO/.bashrc")" "source_if_exists ~/.config/setup/env.sh" "tracked bashrc hook"

echo "PASS test_dotfiles"
