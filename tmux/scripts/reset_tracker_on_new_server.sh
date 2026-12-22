#!/usr/bin/env bash
set -euo pipefail

agent_bin="$HOME/.config/agent-tracker/bin/agent"
[[ -x "$agent_bin" ]] || exit 0

server_id=$(tmux display-message -p '#{pid}' 2>/dev/null || true)
[[ -n "$server_id" ]] || exit 0

stored=$(tmux show-options -gqv @agent_tracker_server_id 2>/dev/null || true)
if [[ "$stored" != "$server_id" ]]; then
  tmux set-option -g @agent_tracker_server_id "$server_id"
  "$agent_bin" tracker command clear_tasks >/dev/null 2>&1 || true
fi
