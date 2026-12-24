#!/usr/bin/env bash
set -euo pipefail

# Buffer stdin once so it can feed both tmux and the system clipboard.
tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT
cat | tr -d '\r' > "$tmp"

# Update tmux buffer. load-buffer reads from a file/stdin, so unlike
# `set-buffer -- "$content"` it is not limited by tmux's ~16KB command
# length limit nor by the OS per-argument limit (MAX_ARG_STRLEN, 128KB).
tmux load-buffer "$tmp" 2>/dev/null || true

write_system_clipboard() {
  local file="$1"
  if [[ -n "${WAYLAND_DISPLAY:-}" ]] && command -v wl-copy >/dev/null 2>&1; then
    # Use wl-copy's default UTF-8 text MIME type so XWayland/X11 clients (xclip) can read it.
    if wl-copy < "$file" 2>/dev/null; then
      return 0
    fi
  fi
  if [[ -n "${DISPLAY:-}" ]] && command -v xclip >/dev/null 2>&1; then
    if xclip -selection clipboard < "$file" 2>/dev/null; then
      return 0
    fi
  fi
  if [[ -n "${DISPLAY:-}" ]] && command -v xsel >/dev/null 2>&1; then
    if xsel --clipboard --input < "$file" 2>/dev/null; then
      return 0
    fi
  fi
  if command -v pbcopy >/dev/null 2>&1; then
    if pbcopy < "$file" 2>/dev/null; then
      return 0
    fi
  fi
  if command -v powershell.exe >/dev/null 2>&1; then
    if powershell.exe -NoProfile -Command "Set-Clipboard -Value ([Console]::In.ReadToEnd())" < "$file" 2>/dev/null; then
      return 0
    fi
  fi
  return 1
}

write_system_clipboard "$tmp" || true
