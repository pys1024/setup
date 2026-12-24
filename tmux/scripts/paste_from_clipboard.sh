#!/usr/bin/env bash
set -euo pipefail

clipboard_into_file() {
  local out="$1"
  if command -v pbpaste >/dev/null 2>&1; then
    if pbpaste > "$out" 2>/dev/null; then
      return 0
    fi
  fi
  if [[ -n "${WAYLAND_DISPLAY:-}" ]] && command -v wl-paste >/dev/null 2>&1; then
    if wl-paste --no-newline > "$out" 2>/dev/null || wl-paste > "$out" 2>/dev/null; then
      return 0
    fi
  fi
  if [[ -n "${DISPLAY:-}" ]] && command -v xclip >/dev/null 2>&1; then
    if xclip -selection clipboard -o > "$out" 2>/dev/null; then
      return 0
    fi
  fi
  if [[ -n "${DISPLAY:-}" ]] && command -v xsel >/dev/null 2>&1; then
    if xsel -o --clipboard > "$out" 2>/dev/null; then
      return 0
    fi
  fi
  if command -v powershell.exe >/dev/null 2>&1; then
    if powershell.exe -NoProfile -Command Get-Clipboard > "$out" 2>/dev/null; then
      return 0
    fi
  fi
  return 1
}

# Stream the clipboard straight into a file (normalizing CRLF -> LF). This
# avoids holding the whole selection in a shell variable and feeding it to
# `set-buffer -- "$content"`, which is capped by tmux's ~16KB command limit
# and the OS per-argument limit (MAX_ARG_STRLEN, 128KB).
raw=$(mktemp)
tmp=$(mktemp)
trap 'rm -f "$raw" "$tmp"' EXIT
if ! clipboard_into_file "$raw"; then
  exit 0
fi
tr -d '\r' < "$raw" > "$tmp" || true
[[ -s "$tmp" ]] || exit 0

# One tmux client round-trip: load from file, then paste it.
tmux load-buffer "$tmp" \; paste-buffer -p -d
