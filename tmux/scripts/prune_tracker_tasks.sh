#!/usr/bin/env bash
set -euo pipefail

agent_bin="$HOME/.config/agent-tracker/bin/agent"
[[ -x "$agent_bin" ]] || exit 0

jq_bin=$(command -v jq || true)
if [[ -z "$jq_bin" && -x /home/linuxbrew/.linuxbrew/bin/jq ]]; then
  jq_bin=/home/linuxbrew/.linuxbrew/bin/jq
fi
[[ -n "$jq_bin" ]] || exit 0

state=$("$agent_bin" tracker state 2>/dev/null || true)
[[ -n "$state" ]] || exit 0

pane_state=$(tmux list-panes -a -F '#{pane_id}::#{pane_dead}' 2>/dev/null || true)
# Avoid deleting tasks while tmux is mid-restart and has no panes yet.
[[ -n "$pane_state" ]] || exit 0

printf '%s' "$state" | "$jq_bin" -r '.tasks[]? | [.session_id, .window_id, (.pane // "")] | @tsv' |
while IFS=$'\t' read -r session_id window_id pane_id; do
  [[ -n "$session_id" && -n "$window_id" ]] || continue

  pane_row=missing
  if [[ -n "$pane_id" ]]; then
    pane_row=$(printf '%s\n' "$pane_state" | awk -F'::' -v p="$pane_id" '
      $1 == p { print ($2 == "1" ? "dead" : "alive"); found = 1; exit }
      END { if (!found) print "missing" }
    ')
  fi
  [[ "$pane_row" == "alive" ]] && continue

  "$agent_bin" tracker command \
    -session-id "$session_id" \
    -window-id "$window_id" \
    -pane "$pane_id" \
    delete_task >/dev/null 2>&1 || true
done
