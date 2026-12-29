#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"

export CLIP_LOG="$TEST_TMP/clip.log"
export TMUX_LOG="$TEST_TMP/tmux.log"
export TMUX_BUFFER="$TEST_TMP/tmux-buffer"
export XCLIP_VALUE="$TEST_TMP/xclip-value"
: > "$CLIP_LOG"; : > "$TMUX_LOG"; : > "$TMUX_BUFFER"; : > "$XCLIP_VALUE"

mock_cmd wl-copy <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$CLIP_LOG.wl-copy.args"
cat > "$CLIP_LOG.wl-copy" 2>/dev/null || true
if [[ "${WL_COPY_FAIL:-0}" == "1" ]]; then exit 1; fi
exit 0
EOF
mock_cmd wl-paste <<'EOF'
#!/usr/bin/env bash
if [[ "${WL_PASTE_FAIL:-0}" == "1" ]]; then exit 1; fi
cat "$CLIP_LOG.wl-copy" 2>/dev/null || true
EOF
mock_cmd xclip <<'EOF'
#!/usr/bin/env bash
if [[ "$*" == *" -o"* ]]; then
  cat "$XCLIP_VALUE" 2>/dev/null || true
  exit 0
fi
cat > "$CLIP_LOG.xclip" 2>/dev/null || true
exit 0
EOF
mock_cmd tmux <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$TMUX_LOG"
if [[ "${1:-}" == "load-buffer" && -n "${2:-}" ]]; then
  cp "$2" "$TMUX_BUFFER" 2>/dev/null || true
fi
exit 0
EOF

COPY_SCRIPT="$PROJECT_ROOT/tmux/scripts/copy_to_clipboard.sh"
PASTE_SCRIPT="$PROJECT_ROOT/tmux/scripts/paste_from_clipboard.sh"

# Wayland unavailable: wl-copy exists but fails; must fall back to xclip.
rm -f "$CLIP_LOG.wl-copy" "$CLIP_LOG.xclip"
env -u WAYLAND_DISPLAY DISPLAY=:0 WL_COPY_FAIL=1 \
    "$COPY_SCRIPT" <<< "copy-fallback-text"
assert_eq "copy-fallback-text" "$(cat "$TMUX_BUFFER")" "copy updates tmux buffer"
assert_eq "copy-fallback-text" "$(cat "$CLIP_LOG.xclip")" "copy falls back to xclip"
assert_contains "$(cat "$TMUX_LOG")" "load-buffer" "copy calls tmux load-buffer"

# Wayland available and working: prefer wl-copy.
rm -f "$CLIP_LOG.wl-copy" "$CLIP_LOG.xclip"
env WAYLAND_DISPLAY=wayland-0 DISPLAY=:0 WL_COPY_FAIL=0 \
    "$COPY_SCRIPT" <<< "copy-wayland-text"
assert_eq "copy-wayland-text" "$(cat "$CLIP_LOG.wl-copy")" "copy uses wl-copy on Wayland"
[[ ! -e "$CLIP_LOG.xclip" ]] || fail "copy should not call xclip when wl-copy succeeds"
[[ "$(cat "$CLIP_LOG.wl-copy.args")" != *"--type text"* ]] || fail "wl-copy must use default UTF-8 text MIME type"

# Paste: Wayland paste fails; must fall back to xclip and paste into tmux.
: > "$TMUX_LOG"; : > "$TMUX_BUFFER"
printf 'paste-fallback-text' > "$XCLIP_VALUE"
env WAYLAND_DISPLAY=wayland-0 DISPLAY=:0 WL_PASTE_FAIL=1 \
    "$PASTE_SCRIPT"
assert_eq "paste-fallback-text" "$(cat "$TMUX_BUFFER")" "paste falls back to xclip"
assert_contains "$(cat "$TMUX_LOG")" "paste-buffer -p -d" "paste invokes tmux paste-buffer"

# Paste: Wayland works.
: > "$TMUX_LOG"; : > "$TMUX_BUFFER"
printf 'paste-wayland-text' > "$CLIP_LOG.wl-copy"
env WAYLAND_DISPLAY=wayland-0 DISPLAY=:0 WL_PASTE_FAIL=0 \
    "$PASTE_SCRIPT"
assert_eq "paste-wayland-text" "$(cat "$TMUX_BUFFER")" "paste uses wl-paste on Wayland"

# Config keeps both expectations wired and updates Wayland env for tmux clients.
grep -q 'WAYLAND_DISPLAY' "$PROJECT_ROOT/.tmux.conf" || fail "tmux update-environment lacks WAYLAND_DISPLAY"
grep -q 'copy_to_clipboard.sh' "$PROJECT_ROOT/.tmux.conf" || fail "tmux y binding missing"
grep -q 'paste_from_clipboard.sh' "$PROJECT_ROOT/.tmux.conf" || fail "tmux C-y binding missing"
grep -qE '^[[:space:]]*set -g renumber-windows on([[:space:]]|$)' "$PROJECT_ROOT/.tmux.conf" || fail "tmux renumber-windows not enabled"

echo "PASS test_tmux_clipboard"
