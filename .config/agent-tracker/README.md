# Agent Tracker

Tmux-aware agent task and note tracker.

## Notifications

On Linux the server uses `notify-send`. In WSL it tries, in order:

1. native `notify-send` when WSLg/D-Bus is available;
2. `notify-send-wsl` (`npm install -g @dbalabka/notify-send-wsl`);
3. `wsl-notify-send.exe` / `wsl-notify-send`;
4. a PowerShell Windows toast (no extra install; uses `powershell.exe`);
5. `tmux display-message` as the last fallback.

The systemd user unit sets `DBUS_SESSION_BUS_ADDRESS=unix:path=%t/bus` so
`notify-send` also works from the background service on a normal desktop.

On macOS the server tries `terminal-notifier` first (rich actions), then falls
back to `osascript display notification` if it is missing OR exits non-zero.
The fallback matters: a `brew upgrade` of terminal-notifier replaces its
unsigned binary and macOS can silently drop its notification permission
(`UNErrorDomain error 1`, exit 3) — every ping then dies unless the osascript
path catches it (2026-08-25 outage, ~4.3k lost notifications).

## Build, Install & Restart

```bash
./install.sh
systemctl --user restart agent-tracker-server
```

`install.sh` builds `tracker-server`, `tracker-client`, `tracker-mcp` and
`agent` into `bin/`. `setup.sh` symlinks this directory to
`~/.config/agent-tracker` and installs the systemd user unit
`agent-tracker-server.service`.

## Linux integration

- **OpenCode**: `.config/opencode/plugins/agent-tracker/server.ts` subscribes to
  `session.execution.started/succeeded/failed/interrupted` and maps them to
  `start_task`, `finish_task -quiet`, and `delete_task`. The companion
  `tui.ts` writes a pane registration to `~/.local/state/op/ses_<session>` so
  the server can resolve the right tmux target.
- **Codex**: `~/.codex/notify.py` marks the current turn complete, and the
  `tracker_mark_start_working` MCP tool records when work starts.
- **tmux**: hooks acknowledge on focus, prune dead panes on `pane-exited`, and
  clear state when a new tmux server starts. The status bar shows task icons;
  `M-s` opens the palette, `M-r` the goals view, `M-t` todos.
- `agent tracker command ... -quiet` completes a task without a desktop
  notification (used by the OpenCode plugin, which already has its own
  notifier).
