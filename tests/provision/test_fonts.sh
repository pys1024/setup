#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
source "$PROJECT_ROOT/provision/lib/common.sh"
source "$PROJECT_ROOT/provision/lib/task.sh"
source "$PROJECT_ROOT/provision/lib/report.sh"
source "$PROJECT_ROOT/provision/tasks/60-fonts.sh"

FONT_SRC="$TEST_TMP/nerdfont-src"
mkdir -p "$FONT_SRC"
printf 'font-a-data\n' > "$FONT_SRC/A.ttf"
printf 'font-b-data\n' > "$FONT_SRC/B.otf"
export SETUP_NERDFONT_DIR="$FONT_SRC"
export SETUP_FONTS_DIR="$TEST_TMP/fonts"
export SETUP_WINDOWS_FONTS_DIR="$TEST_TMP/winfonts"
export IS_WSL=0
FC_LOG="$TEST_TMP/fc.log"
: > "$FC_LOG"
export FC_LOG
mock_cmd fc-cache <<'EOF'
#!/usr/bin/env bash
printf 'fc-cache %s\n' "$*" >> "$FC_LOG"
exit 0
EOF
export SETUP_BACKUP_DIR="$TEST_TMP/backup"

report_init
rc=0
set +e
task_fonts_check
rc=$?
set -e
assert_status 1 "$rc" "fonts check should report missing"
report_init
task_fonts_apply || fail "fonts apply failed"
[[ -f "$SETUP_FONTS_DIR/A.ttf" && -f "$SETUP_FONTS_DIR/B.otf" ]] || fail "fonts not copied"
assert_eq "1" "$(wc -l < "$FC_LOG" | tr -d ' ')" "fc-cache called once"
# second check OK and no extra fc-cache on apply
report_init
task_fonts_check || fail "fonts check after apply"
: > "$FC_LOG"
task_fonts_apply || fail "fonts second apply"
assert_eq "0" "$(wc -l < "$FC_LOG" | tr -d ' ')" "fc-cache not called when unchanged"

# New/changed font only updates diff and runs fc-cache once more
printf 'font-c-data\n' > "$FONT_SRC/C.ttf"
printf 'font-a-new\n' > "$FONT_SRC/A.ttf"
report_init
task_fonts_apply || fail "fonts update apply"
assert_eq "font-a-new" "$(cat "$SETUP_FONTS_DIR/A.ttf")" "updated font content"
[[ -f "$SETUP_FONTS_DIR/C.ttf" ]] || fail "new font copied"
assert_eq "1" "$(wc -l < "$FC_LOG" | tr -d ' ')" "fc-cache called on update"

# WSL: also copy to Windows fonts dir
export IS_WSL=1
rm -rf "$SETUP_FONTS_DIR" "$SETUP_WINDOWS_FONTS_DIR"
mkdir -p "$SETUP_WINDOWS_FONTS_DIR"
report_init
task_fonts_apply || fail "wsl fonts apply"
[[ -f "$SETUP_WINDOWS_FONTS_DIR/A.ttf" && -f "$SETUP_WINDOWS_FONTS_DIR/C.ttf" ]] || fail "windows fonts not copied"
[[ -f "$SETUP_FONTS_DIR/A.ttf" ]] || fail "wsl local fonts missing"
report_init
task_fonts_check || fail "wsl fonts check after apply"

# WSL with non-writable/missing Windows fonts dir -> NEEDS_USER_ACTION (not failed)
export SETUP_FONTS_DIR="$TEST_TMP/fonts2"
export RO_DIR="$TEST_TMP/ro"
mkdir -p "$RO_DIR"
chmod 555 "$RO_DIR"
export SETUP_WINDOWS_FONTS_DIR="$RO_DIR/WindowsFonts"
report_init
rc=0
set +e
task_fonts_apply
rc=$?
set -e
assert_status 3 "$rc" "unsigned windows fonts dir returns pending"
[[ -f "$SETUP_FONTS_DIR/A.ttf" ]] || fail "local fonts still copied when windows pending"
chmod 755 "$RO_DIR"
unset IS_WSL

echo "PASS test_fonts"
