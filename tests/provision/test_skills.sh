#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
source "$PROJECT_ROOT/provision/lib/common.sh"
source "$PROJECT_ROOT/provision/lib/task.sh"
source "$PROJECT_ROOT/provision/lib/report.sh"
source "$PROJECT_ROOT/provision/tasks/35-skills.sh"

export SETUP_BACKUP_DIR="$TEST_TMP/backup"
export SETUP_STATE_BACKUP_DIR="$TEST_TMP/state-backup"

REPO="$TEST_TMP/repo"
SKILL_SRC="$REPO/.config/opencode/skills/update-commit/SKILL.md"
mkdir -p "$(dirname "$SKILL_SRC")" "$REPO/provision/manifests"
cat > "$SKILL_SRC" <<'EOF'
---
name: Update Commit
description: Update HEAD commit message from the real diff.
---

# Update Commit
EOF
printf 'update-commit\topencode\t.config/opencode/skills/update-commit\t1\t1\tupdate commit\n' \
    > "$REPO/provision/manifests/skills.tsv"
export SETUP_SKILLS_REPO_ROOT="$REPO"
export SETUP_SKILLS_MANIFEST="$REPO/provision/manifests/skills.tsv"
export SETUP_DRY_RUN=0
export SETUP_MODE=ensure
report_init

_skills_skill_file_valid "$SKILL_SRC" || fail "manifest skill source should be valid"
grep -Eq '"action": "external_directory".*"effect": "allow"' \
    "$PROJECT_ROOT/.config/opencode/opencode.jsonc" || fail "external_directory should be allowed without asking"
[[ -f "$PROJECT_ROOT/.config/opencode/skills/update-commit/SKILL.md" ]] || fail "update-commit global skill missing"

TARGET="$HOME/.config/opencode/skills/update-commit"
rc=0; set +e; task_skills_check; rc=$?; set -e
assert_status 1 "$rc" "skills check reports missing install"
[[ ! -e "$TARGET" && ! -L "$TARGET" ]] || fail "skills check wrote target"

SETUP_DRY_RUN=1
task_skills_apply || fail "skills dry-run apply"
[[ ! -e "$TARGET" && ! -L "$TARGET" ]] || fail "skills dry-run wrote target"
SETUP_DRY_RUN=0

report_init
task_skills_apply || fail "skills apply failed"
[[ -L "$TARGET" && "$(readlink "$TARGET")" == "$REPO/.config/opencode/skills/update-commit" ]] || fail "global skill symlink not created"
assert_eq "CONFIGURED" "$TASK_RESULT_STATUS" "skills first apply status"
report_init
task_skills_check || fail "skills check after apply"
line=""
for entry in "${REPORT_TOOLS[@]}"; do
    [[ "${entry%%$'\t'*}" == "skill:update-commit" ]] && line="$entry"
done
assert_contains "$line" "ready" "skills report ready"
assert_contains "$line" "global" "skills report global"
report_init
task_skills_apply || fail "skills second apply failed"
assert_eq "OK" "$TASK_RESULT_STATUS" "skills second apply no-op"

# adding a new manifest row installs the new skill without redoing existing ones
mkdir -p "$REPO/.config/opencode/skills/future-skill"
cat > "$REPO/.config/opencode/skills/future-skill/SKILL.md" <<'EOF'
---
name: Future Skill
description: Future global skill.
---
EOF
printf 'future-skill\topencode\t.config/opencode/skills/future-skill\t1\t1\tfuture\n' \
    >> "$REPO/provision/manifests/skills.tsv"
report_init
rc=0; set +e; task_skills_check; rc=$?; set -e
assert_status 1 "$rc" "new manifest skill detected as missing"
report_init
task_skills_apply || fail "skills apply new row"
[[ -L "$HOME/.config/opencode/skills/future-skill" ]] || fail "future skill not installed"
report_init
task_skills_check || fail "skills check with new row"

# repo config-dir symlink model (same physical source/target) is already installed
HOME2="$TEST_TMP/home2"
REPO2="$TEST_TMP/repo2"
mkdir -p "$HOME2/.config" "$REPO2/.config/opencode/skills/update-commit" "$REPO2/provision/manifests"
cp "$SKILL_SRC" "$REPO2/.config/opencode/skills/update-commit/SKILL.md"
printf 'update-commit\topencode\t.config/opencode/skills/update-commit\t1\t1\tupdate commit\n' \
    > "$REPO2/provision/manifests/skills.tsv"
ln -s "$REPO2/.config/opencode" "$HOME2/.config/opencode"
( HOME="$HOME2" SETUP_SKILLS_REPO_ROOT="$REPO2" SETUP_SKILLS_MANIFEST="$REPO2/provision/manifests/skills.tsv" \
    task_skills_check ) || fail "skills check with symlinked opencode config"
[[ ! -e "$REPO2/.config/opencode/skills/update-commit/update-commit" ]] || fail "self-referential skill symlink created"

# invalid skill source fails instead of installing broken skill
mkdir -p "$REPO/.config/opencode/skills/broken"
printf 'no frontmatter\n' > "$REPO/.config/opencode/skills/broken/SKILL.md"
printf 'broken\topencode\t.config/opencode/skills/broken\t1\t1\tbroken\n' \
    >> "$REPO/provision/manifests/skills.tsv"
report_init
rc=0; set +e; task_skills_apply; rc=$?; set -e
assert_status 1 "$rc" "invalid skill source fails"
[[ ! -e "$HOME/.config/opencode/skills/broken" ]] || fail "invalid skill installed"

# --list-skills exposes manifest entries
skills_out="$(bash "$PROJECT_ROOT/setup.sh" --allow-unsupported --list-skills 2>&1)" || fail "setup --list-skills failed"
assert_contains "$skills_out" "update-commit" "list-skills includes update-commit"
assert_contains "$skills_out" "scope=opencode" "list-skills shows scope"

echo "PASS test_skills"
