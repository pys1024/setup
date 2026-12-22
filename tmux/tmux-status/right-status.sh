#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MODE_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/tmux/right-status.mode"
STATUS_FORMAT_FILE="$SCRIPT_DIR/status-format-normal.txt"

if [[ ! -s "$STATUS_FORMAT_FILE" ]]; then
  echo "right-status: missing $STATUS_FORMAT_FILE" >&2
  exit 1
fi
NORMAL_FORMAT="$(cat "$STATUS_FORMAT_FILE")"

LEFT_CMD='#(~/.setup/tmux/tmux-status/left.sh #{q:session_id} #{q:session_name} #{q:client_width} #{q:status-bg})   '
ICON_CMD='#(~/.setup/tmux/tmux-status/session_task_icon.sh "#{session_id}")'
TIME_FMT=' #[fg=green][#[fg=cyan]%Y-%m-%d %H:%M:%S#[fg=green]]'

RIGHT_PLAIN='#(TMUX_RAINBARF=0 ~/.setup/tmux/tmux-status/right.sh)'
RIGHT_RAINBARF='#(TMUX_RAINBARF=1 ~/.setup/tmux/tmux-status/right.sh)'
RIGHT_BYOBU='#(command -v byobu-status >/dev/null 2>&1 && byobu-status tmux_right || true)'
RIGHT_AGENT='#(test -x ~/.config/agent-tracker/bin/agent && ~/.config/agent-tracker/bin/agent tmux right-status "#{client_width}" "#{status-bg}" "#{session_name}" "#{window_index}" "#{pane_id}" "#{window_id}" || true)'

WORK_CMD='#(~/.config/agent-tracker/bin/agent tmux work-status "#{client_width}" "#{window_id}" "#{session_name}" "#{window_index}" "#{window_name}")'
WORK_LINE='#[bg=#232530,fill=#232530]'"$WORK_CMD"'#[default]'

WIN_FMT='#[dim]#I-#W#[fg=cyan, dim]#(~/.setup/tmux/tmux-status/window_task_icon.sh "#{window_id}" "#{@unread}" "#{@watching}" "#{@watch_failed}" "#{P:#{@op_question_pending}}")'
WIN_CUR='#[fg=#269b62]#[bg=#269b62]#[fg=blue]#I#[fg=blue]-#[fg=blue]#W#(~/.setup/tmux/tmux-status/window_task_icon.sh "#{window_id}" "#{@unread}" "#{@watching}" "#{@watch_failed}" "#{P:#{@op_question_pending}}")#[bg=#1d1f21]#[fg=#269b62]'

MIN_LEFT='#[fg=#b294bb,bg=black] #S '
MIN_RIGHT='#[fg=green][%H:%M]#[default]'
MIN_WIN_FMT='#[dim]#I-#W#[fg=cyan, dim]'
MIN_WIN_CUR='#[fg=#269b62]#[bg=#269b62]#[fg=blue]#I#[fg=blue]-#[fg=blue]#W#[bg=#1d1f21]#[fg=#269b62]'

PLAIN_RIGHT="${ICON_CMD}${RIGHT_PLAIN}${TIME_FMT}"
RAINBARF_RIGHT="${ICON_CMD}${RIGHT_RAINBARF}${TIME_FMT}"
BYOBU_RIGHT="${ICON_CMD}${RIGHT_BYOBU}${TIME_FMT}"
AGENT_RIGHT="${ICON_CMD}${RIGHT_AGENT}${TIME_FMT}"

canonicalize() {
  local m="$1"
  case "$m" in
    work|status2)
      printf '%s\n' "plain+work"
      ;;
    minimal|plain|byobu|rainbarf|agent)
      printf '%s\n' "$m"
      ;;
    *+work)
      local base="${m%+work}"
      case "$base" in
        plain|byobu|rainbarf|agent)
          printf '%s\n' "$m"
          ;;
        *)
          return 1
          ;;
      esac
      ;;
    *)
      return 1
      ;;
  esac
}

print_list() {
  cat <<'EOF'
Available right-status modes:

  minimal        pure tmux formats, no external commands, single line, interval 10
  plain          session icon + host + time, single line, interval 2
  rainbarf       session icon + host/rainbarf + time, single line, interval 2 (requires rainbarf)
  byobu          session icon + byobu-status tmux_right + time, single line, interval 5 (requires byobu)
  agent          session icon + agent tmux right-status + time, single line, interval 5
                 (modules controlled by ~/.config/agent-tracker/agent-config.json)
  plain+work     two lines: agent work-status + plain right/left (aliases: work, status2)
  rainbarf+work  two lines: agent work-status + rainbarf right/left
  byobu+work     two lines: agent work-status + byobu right/left
  agent+work     two lines: agent work-status + agent right-status

Mode resolution order:
  CLI argument > TMUX_RIGHT_STATUS_MODE > ~/.config/tmux/right-status.mode > plain
EOF
}

print_status() {
  local raw origin mode
  if [[ -n "${TMUX_RIGHT_STATUS_MODE:-}" ]]; then
    raw="$TMUX_RIGHT_STATUS_MODE"
    origin=env
  elif [[ -f "$MODE_FILE" ]]; then
    raw="$(head -n1 "$MODE_FILE" | tr -d '[:space:]')"
    origin=file
  else
    raw=plain
    origin=default
  fi
  if ! mode="$(canonicalize "$raw")"; then
    mode=plain
    origin="fallback($raw)"
  fi
  printf 'mode=%s origin=%s file=%s\n' "$mode" "$origin" "$MODE_FILE"
}

apply_mode() {
  local mode="$1"
  local base="${mode%+work}"
  local work=0
  [[ "$mode" == *+work ]] && work=1

  if (( work )); then
    tmux set-option -g status 2
    tmux set-option -g "status-format[0]" "$WORK_LINE"
    tmux set-option -g "status-format[1]" "$NORMAL_FORMAT"
  else
    tmux set-option -g status on
    tmux set-option -g "status-format[0]" "$NORMAL_FORMAT"
    tmux set-option -g "status-format[1]" "$NORMAL_FORMAT"
  fi

  case "$base" in
    minimal)
      tmux set-option -g status-left "$MIN_LEFT"
      tmux set-option -g status-right "$MIN_RIGHT"
      tmux set-option -g status-interval 10
      tmux set-option -g status-left-length 40
      tmux set-option -g status-right-length 30
      tmux set-option -g window-status-format "$MIN_WIN_FMT"
      tmux set-option -g window-status-current-format "$MIN_WIN_CUR"
      ;;
    plain|rainbarf|byobu|agent)
      local right interval right_len
      case "$base" in
        plain)
          right="$PLAIN_RIGHT"
          interval=2
          right_len=140
          ;;
        rainbarf)
          right="$RAINBARF_RIGHT"
          interval=2
          right_len=170
          ;;
        byobu)
          right="$BYOBU_RIGHT"
          interval=5
          right_len=170
          ;;
        agent)
          right="$AGENT_RIGHT"
          interval=5
          right_len=170
          ;;
      esac
      if (( work )); then
        right_len=170
      fi
      tmux set-option -g status-left "$LEFT_CMD"
      tmux set-option -g status-left-length 90
      tmux set-option -g status-right "$right"
      tmux set-option -g status-interval "$interval"
      tmux set-option -g status-right-length "$right_len"
      tmux set-option -g window-status-format "$WIN_FMT"
      tmux set-option -g window-status-current-format "$WIN_CUR"
      ;;
  esac
}

case "${1:-}" in
  list)
    print_list
    exit 0
    ;;
  status)
    print_status
    exit 0
    ;;
esac

cli_arg="${1:-}"
origin="default"
raw=""
if [[ -n "$cli_arg" ]]; then
  raw="$cli_arg"
  origin="cli"
elif [[ -n "${TMUX_RIGHT_STATUS_MODE:-}" ]]; then
  raw="$TMUX_RIGHT_STATUS_MODE"
  origin="env"
elif [[ -f "$MODE_FILE" ]]; then
  raw="$(head -n1 "$MODE_FILE" | tr -d '[:space:]')"
  origin="file"
else
  raw="plain"
fi

if ! mode="$(canonicalize "$raw")"; then
  if [[ "$origin" == "cli" ]]; then
    echo "right-status: unknown mode '$raw' (use: right-status.sh list)" >&2
    exit 2
  fi
  echo "right-status: invalid mode '$raw' from $origin; falling back to plain" >&2
  mode="plain"
fi

if [[ -n "$cli_arg" ]]; then
  mkdir -p "$(dirname "$MODE_FILE")"
  printf '%s\n' "$mode" > "$MODE_FILE"
fi

if [[ "$origin" == "cli" ]] && ! tmux info >/dev/null 2>&1; then
  echo "right-status: saved mode '$mode' to $MODE_FILE (tmux is not running; applies on next start)"
  exit 0
fi

apply_mode "$mode"

if [[ "$origin" == "cli" ]]; then
  echo "right-status: applied '$mode' (saved to $MODE_FILE)"
  if [[ -n "${TMUX_RIGHT_STATUS_MODE:-}" ]]; then
    echo "right-status: note TMUX_RIGHT_STATUS_MODE is set and will override the file on next start" >&2
  fi
fi
