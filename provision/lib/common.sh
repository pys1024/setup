#!/usr/bin/env bash

# Common helpers shared by setup.sh and provision tasks.
# shellcheck shell=bash

setup_init_paths() {
    local lib_dir backup_ts
    lib_dir="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
    SETUP_REPO_ROOT="${SETUP_REPO_ROOT:-$(cd -P "$lib_dir/../.." && pwd -P)}"
    SETUP_STATE_DIR="${SETUP_STATE_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/setup}"
    SETUP_CONFIG_DIR="${SETUP_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/setup}"
    SETUP_CACHE_DIR="${SETUP_CACHE_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/setup}"
    backup_ts="$(date +%Y%m%d%H%M%S)"
    SETUP_STATE_BACKUP_DIR="${SETUP_STATE_BACKUP_DIR:-$SETUP_STATE_DIR/backups/$backup_ts}"
    SETUP_BACKUP_DIR="${SETUP_BACKUP_DIR:-$SETUP_STATE_BACKUP_DIR}"
    export SETUP_REPO_ROOT SETUP_STATE_DIR SETUP_CONFIG_DIR SETUP_CACHE_DIR
    export SETUP_BACKUP_DIR SETUP_STATE_BACKUP_DIR
    SETUP_STDOUT_TTY=0
    [[ -t 1 ]] && SETUP_STDOUT_TTY=1
    export SETUP_STDOUT_TTY
}


setup_realpath() {
    local path="$1" resolved=""
    if command_exists realpath; then
        resolved="$(realpath -m "$path" 2>/dev/null || true)"
    elif command_exists readlink; then
        resolved="$(readlink -f "$path" 2>/dev/null || true)"
    fi
    if [[ -n "$resolved" ]]; then
        printf '%s' "$resolved"
    else
        printf '%s' "$path"
    fi
}

setup_nvm_default_version() {
    local nvm_dir="${NVM_DIR:-$HOME/.nvm}" version=""
    [[ -f "$nvm_dir/nvm.sh" ]] || return 1
    version="$(NVM_DIR="$nvm_dir" /bin/bash -c 'source "$NVM_DIR/nvm.sh" --no-use >/dev/null 2>&1 || exit 1; nvm version default' 2>/dev/null || true)"
    [[ -n "$version" && "$version" != "N/A" ]] || return 1
    printf '%s' "$version"
}

setup_node_active_bin() {
    local nvm_dir="${NVM_DIR:-$HOME/.nvm}" version=""
    if [[ -n "${NVM_BIN:-}" && -x "${NVM_BIN%/}/node" && -x "${NVM_BIN%/}/npm" ]]; then
        printf '%s' "${NVM_BIN%/}"
        return 0
    fi
    version="$(setup_nvm_default_version)" || return 1
    if [[ -x "$nvm_dir/versions/node/$version/bin/node" && -x "$nvm_dir/versions/node/$version/bin/npm" ]]; then
        printf '%s' "$nvm_dir/versions/node/$version/bin"
        return 0
    fi
    return 1
}

setup_activate_toolchains() {
    local dir nodebin=""
    for dir in "$HOME/.local/bin" "$HOME/.cargo/bin" "$HOME/.local/go/bin" "$HOME/go/bin"; do
        if [[ -d "$dir" ]]; then
            case ":$PATH:" in *":$dir:"*) ;; *) PATH="$dir:$PATH" ;; esac
        fi
    done
    if nodebin="$(setup_node_active_bin)"; then
        case ":$PATH:" in *":$nodebin:"*) ;; *) PATH="$nodebin:$PATH" ;; esac
    fi
    export PATH
}

setup_init_paths

setup_color() {
    if [[ "${SETUP_NO_COLOR:-0}" == "1" || "${SETUP_REPORT_PLAIN:-0}" == "1" ]]; then
        printf ''
        return
    fi
    if [[ "${SETUP_FORCE_COLOR:-0}" != "1" && "${SETUP_STDOUT_TTY:-0}" != "1" ]]; then
        printf ''
        return
    fi
    case "$1" in
        red) printf '\033[1;31m' ;;
        green) printf '\033[1;32m' ;;
        yellow) printf '\033[1;33m' ;;
        blue) printf '\033[1;34m' ;;
        magenta) printf '\033[1;35m' ;;
        cyan) printf '\033[1;36m' ;;
        white) printf '\033[1;37m' ;;
        bold) printf '\033[1m' ;;
        dim) printf '\033[2m' ;;
        reset) printf '\033[0m' ;;
        *) printf '' ;;
    esac
}

setup_format_duration() {
    local total="${1:-0}" h m s
    [[ "$total" =~ ^[0-9]+$ ]] || total=0
    h=$((total / 3600))
    m=$(((total % 3600) / 60))
    s=$((total % 60))
    printf '%02d:%02d:%02d' "$h" "$m" "$s"
}

setup_elapsed_seconds() {
    local start="${SETUP_START_EPOCH:-}"
    if [[ -z "$start" ]] || ! [[ "$start" =~ ^[0-9]+$ ]]; then
        start="$(date +%s)"
    fi
    printf '%s' "$(( $(date +%s) - start ))"
}

setup_elapsed_hms() {
    setup_format_duration "$(setup_elapsed_seconds)"
}

setup_status_color() {
    case "${1:-}" in
        OK|INSTALLED|UPDATED|CONFIGURED|REPAIRED|DONE|ready|compliant) printf 'green' ;;
        FAILED|failed) printf 'red' ;;
        WARN|NEEDS_USER_ACTION|pending) printf 'yellow' ;;
        SKIPPED_UNSUPPORTED|SKIPPED_DEP_MISSING|skipped) printf 'dim' ;;
        MISSING|UPDATE_AVAILABLE|missing) printf 'blue' ;;
        *) printf 'reset' ;;
    esac
}

setup_status_display() {
    case "${1:-}" in
        SKIPPED_DEP_MISSING) printf 'SKIP_DEP' ;;
        SKIPPED_UNSUPPORTED) printf 'SKIP_UNSUP' ;;
        NEEDS_USER_ACTION) printf 'USER_ACTION' ;;
        UPDATE_AVAILABLE) printf 'UPDATE' ;;
        *) printf '%s' "${1:-}" ;;
    esac
}

setup_progress_bar() {
    local current="${1:-0}" total="${2:-0}" width="${3:-20}"
    local i filled_str="" empty_str="" filled=0 empty=0 pct=0
    [[ "$width" =~ ^[0-9]+$ && "$width" -gt 0 ]] || width=20
    if [[ "$total" -gt 0 ]]; then
        [[ "$current" -lt 0 ]] && current=0
        [[ "$current" -gt "$total" ]] && current="$total"
        filled=$((current * width / total))
        pct=$((current * 100 / total))
    fi
    empty=$((width - filled))
    for ((i = 0; i < filled; i++)); do filled_str+='#'; done
    for ((i = 0; i < empty; i++)); do empty_str+='-'; done
    printf '%s%s%s%s%s' "$(setup_color green)" "$filled_str" "$(setup_color dim)" "$empty_str" "$(setup_color reset)"
}

setup_progress_line() {
    local phase="$1" current="${2:-0}" total="${3:-0}" id="$4" group="${5:-}" detail="${6:-}"
    local elapsed pct=0 color phase_display
    elapsed="$(setup_elapsed_hms)"
    phase_display="$(setup_status_display "$phase")"
    if [[ "$total" -gt 0 ]]; then
        pct=$((current * 100 / total))
    fi
    color="$(setup_status_color "$phase")"
    if [[ "$phase" == "STEP" ]]; then
        color="cyan"
    elif [[ "$phase" == "PLAN" ]]; then
        color="blue"
    fi
    if [[ "${SETUP_UI_ACTIVE:-0}" == "1" ]]; then
        SETUP_UI_CURRENT_INDEX="$current"
        SETUP_UI_TOTAL="$total"
        if [[ "$phase" == "STEP" ]]; then
            SETUP_UI_CURRENT_ID="$id"
            SETUP_UI_CURRENT_GROUP="$group"
            SETUP_UI_CURRENT_DESC="$detail"
            setup_ui_render
            return 0
        fi
        SETUP_UI_CURRENT_ID="$id"
        SETUP_UI_CURRENT_GROUP="$group"
        [[ -n "$detail" ]] && SETUP_UI_CURRENT_DESC="$detail"
        printf '%s%-12s%s %s%-18s%s %s%-16s%s %s\n' \
            "$(setup_color "$color")" "[$phase_display]" "$(setup_color reset)" \
            "$(setup_color bold)" "$id" "$(setup_color reset)" \
            "$(setup_color magenta)" "[${group:--}]" "$(setup_color reset)" \
            "$detail"
        setup_ui_render
        return 0
    fi
    printf '%s[%s]%s %d/%d (%d%%) %s[%s]%s %s%-12s%s %s%-18s%s %s%-16s%s %s\n' \
        "$(setup_color cyan)" "$(setup_progress_bar "$current" "$total" 20)" "$(setup_color reset)" \
        "$current" "$total" "$pct" \
        "$(setup_color dim)" "$elapsed" "$(setup_color reset)" \
        "$(setup_color "$color")" "[$phase_display]" "$(setup_color reset)" \
        "$(setup_color bold)" "$id" "$(setup_color reset)" \
        "$(setup_color magenta)" "[${group:--}]" "$(setup_color reset)" \
        "$detail"
}

setup_divider_text() {
    local width="${1:-80}"
    [[ "$width" =~ ^[0-9]+$ && "$width" -gt 0 ]] || width=80
    printf '%*s' "$width" '' | tr ' ' '-'
}

setup_print_divider() {
    local width="${1:-80}"
    printf '%s%s%s\n' "$(setup_color dim)" "$(setup_divider_text "$width")" "$(setup_color reset)"
}

setup_ui_truncate() {
    local text="$1" max="${2:-80}" out="" ch add width=0 i
    text="${text//$'\n'/ }"
    text="${text//$'\r'/ }"
    text="${text//$'\t'/ }"
    [[ "$max" =~ ^[0-9]+$ ]] || max=80
    max=$((max - 2))
    [[ "$max" -lt 4 ]] && max=4
    for ((i = 0; i < ${#text}; i++)); do
        ch="${text:i:1}"
        if [[ "$ch" == [[:ascii:]] ]]; then add=1; else add=2; fi
        if ((width + add > max)); then
            out+="..."
            break
        fi
        out+="$ch"
        width=$((width + add))
    done
    printf '%s' "$out"
}

setup_ui_clear_status() {
    [[ "${SETUP_UI_ACTIVE:-0}" == "1" ]] || return 0
    local i row=$((SETUP_UI_SCROLL_ROWS + 1))
    printf '\033[s'
    for ((i = 0; i < SETUP_UI_STATUS_LINES; i++)); do
        printf '\033[%d;1H\033[2K' "$((row + i))"
    done
    printf '\033[u'
}

setup_ui_render() {
    [[ "${SETUP_UI_ACTIVE:-0}" == "1" && -t 1 ]] || return 0
    local reset bold cyan magenta dim
    reset="$(setup_color reset)"
    bold="$(setup_color bold)"
    cyan="$(setup_color cyan)"
    magenta="$(setup_color magenta)"
    dim="$(setup_color dim)"
    local idx="${SETUP_UI_CURRENT_INDEX:-0}" total="${SETUP_UI_TOTAL:-0}" pct=0
    if [[ "$total" -gt 0 ]]; then pct=$((idx * 100 / total)); fi
    local elapsed bar_width=20 bar elapsed_part
    [[ "$SETUP_UI_COLS" -lt 90 ]] && bar_width=12
    elapsed="$(setup_elapsed_hms)"
    bar="$(setup_progress_bar "$idx" "$total" "$bar_width")"
    local current_id="${SETUP_UI_CURRENT_ID:-starting}"
    local group="${SETUP_UI_CURRENT_GROUP:-setup}"
    local desc desc_t last_t
    desc="${SETUP_UI_CURRENT_DESC:-preparing...}"
    desc_t="$(setup_ui_truncate "$desc" $((SETUP_UI_COLS - 22)))"
    last_t="$(setup_ui_truncate "${SETUP_UI_LAST_MESSAGE:-waiting for tasks...}" $((SETUP_UI_COLS - 8)))"
    local line1 line2 line3 divider row
    row=$((SETUP_UI_SCROLL_ROWS + 1))
    divider="${dim}$(setup_divider_text "$SETUP_UI_COLS")${reset}"
    line1="${dim}[${elapsed}]${reset} ${bar} ${bold}${idx}/${total}${reset} (${pct}%)"
    line2="${cyan}${bold}Current:${reset} ${bold}${current_id}${reset} ${magenta}[${group}]${reset} ${desc_t}"
    line3="${dim}Last:${reset} ${last_t}"
    printf '\033[s\033[%d;1H\033[2K%s\033[%d;1H\033[2K%s\033[%d;1H\033[2K%s\033[%d;1H\033[2K%s\033[u' \
        "$row" "$divider" "$((row + 1))" "$line1" "$((row + 2))" "$line2" "$((row + 3))" "$line3"
}

setup_ui_tick() {
    [[ "${SETUP_UI_ACTIVE:-0}" == "1" && -t 1 ]] || return 0
    local elapsed row
    elapsed="$(setup_elapsed_hms)"
    row=$((SETUP_UI_SCROLL_ROWS + 2))
    printf '\033[s\033[%d;1H%s[%s]%s\033[u' "$row" "$(setup_color dim)" "$elapsed" "$(setup_color reset)"
}

setup_ui_init() {
    SETUP_UI_ACTIVE=0
    [[ -t 1 ]] || return 0
    [[ "${SETUP_NO_UI:-0}" == "1" ]] && return 0
    local rows="${LINES:-}" cols="${COLUMNS:-}"
    if ! [[ "$rows" =~ ^[0-9]+$ ]]; then rows="$(tput lines 2>/dev/null || echo 24)"; fi
    if ! [[ "$cols" =~ ^[0-9]+$ ]]; then cols="$(tput cols 2>/dev/null || echo 80)"; fi
    [[ "$rows" =~ ^[0-9]+$ ]] || rows=24
    [[ "$cols" =~ ^[0-9]+$ ]] || cols=80
    if [[ "$rows" -lt 12 || "$cols" -lt 40 ]]; then return 0; fi
    SETUP_UI_ROWS="$rows"
    SETUP_UI_COLS="$cols"
    SETUP_UI_STATUS_LINES=4
    SETUP_UI_SCROLL_ROWS=$((rows - SETUP_UI_STATUS_LINES))
    SETUP_UI_CURRENT_INDEX=0
    SETUP_UI_TOTAL=0
    SETUP_UI_CURRENT_ID=""
    SETUP_UI_CURRENT_GROUP=""
    SETUP_UI_CURRENT_DESC=""
    SETUP_UI_LAST_MESSAGE=""
    SETUP_UI_ACTIVE=1
    printf '\033[1;%dr\033[%d;1H\n' "$SETUP_UI_SCROLL_ROWS" "$SETUP_UI_SCROLL_ROWS"
    setup_ui_clear_status
    setup_ui_render
    return 0
}

setup_ui_cleanup() {
    [[ "${SETUP_UI_ACTIVE:-0}" == "1" ]] || return 0
    local rows="${LINES:-}"
    if ! [[ "$rows" =~ ^[0-9]+$ ]]; then
        rows="$(tput lines 2>/dev/null || echo "${SETUP_UI_ROWS:-24}")"
    fi
    [[ "$rows" =~ ^[0-9]+$ && "$rows" -gt 3 ]] || rows="${SETUP_UI_ROWS:-24}"
    setup_ui_clear_status
    printf '\033[r'
    printf '\033[%d;1H\n' "$rows"
    SETUP_UI_ACTIVE=0
}

_setup_ui_note() {
    SETUP_UI_LAST_MESSAGE="$1"
    if [[ "${SETUP_UI_ACTIVE:-0}" == "1" ]]; then
        setup_ui_render
    fi
}

_setup_log_raw() {
    local level="$1" msg="$2" stamp now ctx=""
    stamp="$(setup_elapsed_hms)"
    if [[ -n "${SETUP_LOG_FILE:-}" && "$level" != "DEBUG" ]]; then
        now="$(date '+%Y-%m-%d %H:%M:%S')"
        [[ -n "${SETUP_CURRENT_TASK:-}" ]] && ctx=" [task=${SETUP_CURRENT_TASK}]"
        printf '[%s] [%s] [%s]%s %s\n' "$now" "$stamp" "$level" "$ctx" "$msg" >> "$SETUP_LOG_FILE" 2>/dev/null || true
    fi
}

setup_log_action() {
    local msg="$*"
    _setup_log_raw "ACTION" "$msg"
    _setup_ui_note "Action: $msg"
    if [[ "${SETUP_VERBOSE:-0}" == "1" ]]; then
        printf '%s[ACT ]%s %s\n' "$(setup_color blue)" "$(setup_color reset)" "$msg"
    fi
}

_setup_cmd_display() {
    local out="" arg shown
    for arg in "$@"; do
        case "$arg" in
            http_proxy=*|https_proxy=*|all_proxy=*|HTTP_PROXY=*|HTTPS_PROXY=*|ALL_PROXY=*)
                shown="${arg%%=*}=<redacted>"
                ;;
            *) shown="$arg" ;;
        esac
        out+="$(printf '%q' "$shown") "
    done
    printf '%s' "${out% }"
}

setup_exec_logged() {
    local prefix="$1"
    shift
    local start rc=0 duration display log_file captured=0
    local tmpdir="" out_fifo="" err_fifo="" out_tee="" err_tee=""
    display="$(_setup_cmd_display "$@")"
    log_file="${SETUP_LOG_FILE:-}"
    _setup_log_raw "CMD" "${prefix}${display}"
    _setup_ui_note "Running: ${prefix}${display}"
    start="$(date +%s)"
    if [[ -n "$log_file" && "${SETUP_DRY_RUN:-0}" != "1" && -w "$log_file" ]] &&
        command_exists mkfifo && command_exists tee; then
        tmpdir="$(mktemp -d "${TMPDIR:-/tmp}/setup-cmd.XXXXXX" 2>/dev/null || true)"
        if [[ -n "$tmpdir" ]] && mkfifo "$tmpdir/out.fifo" "$tmpdir/err.fifo" 2>/dev/null; then
            out_fifo="$tmpdir/out.fifo"
            err_fifo="$tmpdir/err.fifo"
            tee -a "$log_file" < "$out_fifo" &
            out_tee=$!
            tee -a "$log_file" < "$err_fifo" >&2 &
            err_tee=$!
            "$@" > "$out_fifo" 2> "$err_fifo" || rc=$?
            wait "$out_tee" 2>/dev/null || true
            wait "$err_tee" 2>/dev/null || true
            rm -rf "$tmpdir"
            printf '\n' >> "$log_file" 2>/dev/null || true
            captured=1
        elif [[ -n "$tmpdir" ]]; then
            rm -rf "$tmpdir"
        fi
    fi
    if [[ "$captured" != "1" ]]; then
        "$@" || rc=$?
    fi
    duration=$(( $(date +%s) - start ))
    _setup_log_raw "CMD" "exit=${rc} duration=${duration}s ${prefix}${display}"
    _setup_ui_note "Command finished exit=${rc} (${duration}s): ${prefix}${display}"
    return "$rc"
}

setup_log_info() {
    local msg="$*" stamp
    stamp="$(setup_elapsed_hms)"
    printf '%s[INFO]%s %s[%s]%s %s\n' "$(setup_color cyan)" "$(setup_color reset)" "$(setup_color dim)" "$stamp" "$(setup_color reset)" "$msg"
    _setup_log_raw INFO "$msg"
    _setup_ui_note "$msg"
}

setup_log_success() {
    local msg="$*" stamp
    stamp="$(setup_elapsed_hms)"
    printf '%s[ OK ]%s %s[%s]%s %s\n' "$(setup_color green)" "$(setup_color reset)" "$(setup_color dim)" "$stamp" "$(setup_color reset)" "$msg"
    _setup_log_raw OK "$msg"
    _setup_ui_note "$msg"
}

setup_log_warn() {
    local msg="$*" stamp
    stamp="$(setup_elapsed_hms)"
    printf '%s[WARN]%s %s[%s]%s %s\n' "$(setup_color yellow)" "$(setup_color reset)" "$(setup_color dim)" "$stamp" "$(setup_color reset)" "$msg" >&2
    _setup_log_raw WARN "$msg"
    _setup_ui_note "Warning: $msg"
}

setup_log_error() {
    local msg="$*" stamp
    stamp="$(setup_elapsed_hms)"
    printf '%s[FAIL]%s %s[%s]%s %s\n' "$(setup_color red)" "$(setup_color reset)" "$(setup_color dim)" "$stamp" "$(setup_color reset)" "$msg" >&2
    _setup_log_raw ERROR "$msg"
    _setup_ui_note "Error: $msg"
}

setup_log_debug() {
    [[ "${SETUP_VERBOSE:-0}" == "1" ]] || return 0
    local msg="$*" stamp
    stamp="$(setup_elapsed_hms)"
    printf '%s[DEBUG]%s %s[%s]%s %s\n' "$(setup_color blue)" "$(setup_color reset)" "$(setup_color dim)" "$stamp" "$(setup_color reset)" "$msg"
    _setup_log_raw DEBUG "$msg"
}

setup_is_wsl_context() {
    [[ "${IS_WSL:-0}" == "1" || -n "${WSL_DISTRO_NAME:-}" || -n "${WSL_INTEROP:-}" ]]
}

setup_path_is_wsl_windows() {
    local path="$1" root rel drive
    if ! setup_is_wsl_context; then
        return 1
    fi
    case "${path,,}" in
        *.exe|*.cmd|*.bat|*.com|*.ps1) return 0 ;;
    esac
    root="${SETUP_WSL_WINDOWS_MOUNT_ROOT:-/mnt}"
    root="${root%/}"
    [[ "$path" == "$root"/* ]] || return 1
    rel="${path#"$root"/}"
    drive="${rel%%/*}"
    [[ "$drive" =~ ^[A-Za-z]$ ]]
}

setup_command_path() {
    local name="$1" candidate dir
    local -a dirs=()
    [[ -n "$name" ]] || return 1
    if [[ "$name" == */* ]]; then
        candidate="$name"
        if [[ -x "$candidate" && ! -d "$candidate" ]] && ! setup_path_is_wsl_windows "$candidate"; then
            printf '%s' "$candidate"
            return 0
        fi
        return 1
    fi
    IFS=':' read -ra dirs <<< "${PATH:-}"
    for dir in "${dirs[@]}"; do
        [[ -n "$dir" ]] || continue
        candidate="${dir%/}/$name"
        if [[ -x "$candidate" && ! -d "$candidate" ]] && ! setup_path_is_wsl_windows "$candidate"; then
            printf '%s' "$candidate"
            return 0
        fi
    done
    return 1
}

command_exists() {
    local name="$1" type_out
    if ! setup_is_wsl_context; then
        command -v "$name" >/dev/null 2>&1
        return
    fi
    type_out="$(type -t -- "$name" 2>/dev/null || true)"
    case "$type_out" in
        function|builtin|alias) return 0 ;;
    esac
    setup_command_path "$name" >/dev/null 2>&1
}

setup_sudo_keepalive_stop() {
    local pid="${SETUP_SUDO_KEEPALIVE_PID:-}"
    if [[ -n "$pid" ]]; then
        setup_log_action "stop sudo keepalive pid=$pid"
        kill "$pid" 2>/dev/null || true
        wait "$pid" 2>/dev/null || true
        SETUP_SUDO_KEEPALIVE_PID=""
    fi
}

setup_sudo_prime() {
    [[ "${SETUP_DRY_RUN:-0}" != "1" ]] || return 0
    [[ "${IS_ROOT:-0}" != "1" ]] || return 0
    [[ "${HAS_SUDO:-0}" == "1" ]] || return 0
    command_exists sudo || return 0

    local interactive=0
    if [[ "${SETUP_NON_INTERACTIVE:-0}" != "1" ]] && { [[ -t 0 ]] || [[ -t 2 ]]; }; then
        interactive=1
    fi
    if [[ "$interactive" == "1" ]]; then
        setup_log_info "Requesting sudo privileges (enter password once; setup keeps it alive until finished)"
        local sudo_start sudo_rc=0 sudo_duration
        _setup_log_raw "CMD" "sudo: sudo -v"
        _setup_ui_note "Running: sudo -v"
        sudo_start="$(date +%s)"
        sudo -v || sudo_rc=$?
        sudo_duration=$(( $(date +%s) - sudo_start ))
        _setup_log_raw "CMD" "exit=${sudo_rc} duration=${sudo_duration}s sudo: sudo -v"
        _setup_ui_note "Command finished exit=${sudo_rc} (${sudo_duration}s): sudo -v"
        if [[ "$sudo_rc" -ne 0 ]]; then
            SETUP_SUDO_PRIMED=0
            export SETUP_SUDO_PRIMED
            setup_log_warn "sudo authentication failed or was cancelled; root-required tasks will fail without prompting again"
            return 0
        fi
    else
        local sudo_start sudo_rc=0 sudo_duration
        _setup_log_raw "CMD" "sudo: sudo -n true"
        sudo_start="$(date +%s)"
        sudo -n true >/dev/null 2>&1 || sudo_rc=$?
        sudo_duration=$(( $(date +%s) - sudo_start ))
        _setup_log_raw "CMD" "exit=${sudo_rc} duration=${sudo_duration}s sudo: sudo -n true"
        if [[ "$sudo_rc" -ne 0 ]]; then
            SETUP_SUDO_PRIMED=0
            export SETUP_SUDO_PRIMED
            setup_log_warn "sudo credentials are unavailable non-interactively; root-required tasks may fail (run interactively or pre-authenticate with sudo -v)"
            return 0
        fi
    fi
    SETUP_SUDO_PRIMED=1
    export SETUP_SUDO_PRIMED
    local parent="$$"
    (
        while kill -0 "$parent" 2>/dev/null && sudo -n true >/dev/null 2>&1; do
            sleep 60
        done
    ) &
    SETUP_SUDO_KEEPALIVE_PID=$!
    export SETUP_SUDO_KEEPALIVE_PID
    setup_log_action "start sudo keepalive pid=$SETUP_SUDO_KEEPALIVE_PID interval=60s"
    return 0
}

run_root() {
    if [[ "${EUID:-$(id -u)}" -eq 0 ]]; then
        setup_exec_logged "root: " "$@"
    elif command_exists sudo; then
        if [[ "${SETUP_SUDO_PRIMED:-}" == "1" ]]; then
            setup_exec_logged "root(sudo -n): " sudo -n "$@"
        elif [[ "${SETUP_SUDO_PRIMED:-}" == "0" ]]; then
            setup_log_error "sudo authentication is unavailable; cannot run as root: $*"
            return 1
        else
            setup_exec_logged "root(sudo): " sudo "$@"
        fi
    else
        setup_log_error "sudo is required for: $*"
        return 1
    fi
}

version_ge() {
    local have="$1" need="$2"
    [[ "$(printf '%s\n%s\n' "$need" "$have" | sort -V | head -n1)" == "$need" ]]
}

_backup_root_for_path() {
    local path="$1"
    if [[ "$path" == /etc/* ]]; then
        printf '%s' "${SETUP_STATE_BACKUP_DIR:-$SETUP_STATE_DIR/backups/$(date +%Y%m%d%H%M%S)}"
    else
        printf '%s' "$SETUP_BACKUP_DIR"
    fi
}

backup_path() {
    local path="$1"
    [[ -e "$path" || -L "$path" ]] || return 0
    local rel="${path#/}"
    local backup_root dest
    backup_root="$(_backup_root_for_path "$path")"
    dest="$backup_root/$rel"
    if [[ -d "$path" && ! -L "$path" ]]; then
        local real_path real_dest
        real_path="$(setup_realpath "$path")"
        real_dest="$(setup_realpath "$dest")"
        if [[ "$real_dest" == "$real_path" || "$real_dest" == "$real_path"/* ]]; then
            setup_log_error "refusing to place backup inside source directory: $dest"
            return 1
        fi
    fi
    if ! mkdir -p "$(dirname "$dest")" 2>/dev/null; then
        run_root mkdir -p "$(dirname "$dest")" || return 1
    fi
    if ! cp -a "$path" "$dest" 2>/dev/null; then
        run_root cp -a "$path" "$dest" || return 1
    fi
    BACKUP_LAST_PATH="$dest"
    setup_log_action "backup $path -> $dest"
    return 0
}

# write_if_changed <dest> <mode> [root:0|1]
# New content is read from stdin. Returns 1 when unchanged (neither backup nor
# temp file is created), 0 when changed and written atomically, >1 on failure.
write_if_changed() {
    local dest="$1" mode="${2:-0644}" use_root="${3:-0}"
    local content
    content="$(cat; printf x)"
    content="${content%x}"

    local same=0
    if [[ "$use_root" == "1" ]]; then
        if run_root test -f "$dest" 2>/dev/null; then
            if printf '%s' "$content" | cmp -s - <(run_root cat "$dest" 2>/dev/null); then
                same=1
            fi
        fi
    elif [[ -f "$dest" ]]; then
        if printf '%s' "$content" | cmp -s - "$dest"; then
            same=1
        fi
    fi
    if [[ "$same" == "1" ]]; then
        LAST_WRITE_CHANGED=0
        return 1
    fi

    if [[ -e "$dest" || -L "$dest" ]]; then
        backup_path "$dest" || return 2
    fi
    setup_log_action "write $dest (mode=$mode, root=$use_root)"

    local dir tmp
    dir="$(dirname "$dest")"
    if [[ "$use_root" == "1" ]]; then
        tmp="$(mktemp "${TMPDIR:-/tmp}/setup-write.XXXXXX")" || return 2
        printf '%s' "$content" > "$tmp" || { rm -f "$tmp"; return 2; }
        chmod "$mode" "$tmp" 2>/dev/null || true
        if ! run_root mkdir -p "$dir" 2>/dev/null || ! run_root install -m "$mode" "$tmp" "$dest" 2>/dev/null; then
            rm -f "$tmp"
            return 2
        fi
        rm -f "$tmp"
    else
        mkdir -p "$dir" 2>/dev/null || return 2
        tmp="$(mktemp "$dir/.setup-write.XXXXXX")" || return 2
        printf '%s' "$content" > "$tmp" || { rm -f "$tmp"; return 2; }
        chmod "$mode" "$tmp" 2>/dev/null || true
        if ! mv -f "$tmp" "$dest" 2>/dev/null; then
            rm -f "$tmp"
            return 2
        fi
    fi
    LAST_WRITE_CHANGED=1
    return 0
}

# ensure_managed_block <file> <name> <snippet_file> [root:0|1]
# Inserts/replaces a marked block. Returns 0 on success (changed or unchanged),
# >0 on failure. LAST_MANAGED_BLOCK_CHANGED is 1 when content changed.
ensure_managed_block() {
    local file="$1" name="$2" snippet_file="$3" use_root="${4:-0}"
    [[ -r "$snippet_file" ]] || return 1
    local snippet begin end block
    snippet="$(cat "$snippet_file"; printf x)"
    snippet="${snippet%x}"
    begin="# >>> setup:${name} >>>"
    end="# <<< setup:${name} <<<"
    block="$(printf '%s\n%s\n%s' "$begin" "$snippet" "$end")"

    local out="" line found=0 skip=0
    if [[ "$use_root" == "1" ]]; then
        if run_root test -f "$file" 2>/dev/null; then
            while IFS= read -r line || [[ -n "$line" ]]; do
                line="${line%$'\r'}"
                if [[ "$line" == "$begin" ]]; then
                    out+="$block"$'\n'
                    found=1
                    skip=1
                    continue
                fi
                if [[ "$skip" == "1" ]]; then
                    [[ "$line" == "$end" ]] && skip=0
                    continue
                fi
                out+="$line"$'\n'
            done < <(run_root cat "$file")
        fi
    elif [[ -f "$file" ]]; then
        while IFS= read -r line || [[ -n "$line" ]]; do
            line="${line%$'\r'}"
            if [[ "$line" == "$begin" ]]; then
                out+="$block"$'\n'
                found=1
                skip=1
                continue
            fi
            if [[ "$skip" == "1" ]]; then
                [[ "$line" == "$end" ]] && skip=0
                continue
            fi
            out+="$line"$'\n'
        done < "$file"
    fi
    if [[ "$found" == "0" ]]; then
        out+="$block"$'\n'
    fi

    local rc=0
    printf '%s' "$out" | write_if_changed "$file" 0644 "$use_root" || rc=$?
    if [[ "$rc" == "0" ]]; then
        LAST_MANAGED_BLOCK_CHANGED=1
        return 0
    elif [[ "$rc" == "1" ]]; then
        LAST_MANAGED_BLOCK_CHANGED=0
        return 0
    fi
    return 1
}

_secrets_file_path() {
    printf '%s' "${SETUP_SECRETS_FILE:-${SETUP_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/setup}/secrets.env}"
}

_secrets_parse_value() {
    local raw="$1"
    raw="${raw%$'\r'}"
    if [[ "$raw" == \"*\" && "$raw" == *\" && ${#raw} -ge 2 ]]; then
        raw="${raw:1:${#raw}-2}"
        local out="" i c next
        for ((i = 0; i < ${#raw}; i++)); do
            c="${raw:i:1}"
            if [[ "$c" == "\\" && $((i + 1)) -lt ${#raw} ]]; then
                next="${raw:i+1:1}"
                case "$next" in
                    '\'|'"'|'$'|'`') out+="$next"; i=$((i + 1)) ;;
                    *) out+="\\$next"; i=$((i + 1)) ;;
                esac
            else
                out+="$c"
            fi
        done
        printf '%s' "$out"
    elif [[ "$raw" == \'*\' && "$raw" == *\' && ${#raw} -ge 2 ]]; then
        printf '%s' "${raw:1:${#raw}-2}"
    else
        printf '%s' "$raw"
    fi
}

secrets_get() {
    local key="$1" file line
    file="$(_secrets_file_path)"
    [[ -r "$file" ]] || return 1
    while IFS= read -r line || [[ -n "$line" ]]; do
        line="${line%$'\r'}"
        [[ "$line" =~ ^[[:space:]]*# ]] && continue
        if [[ "$line" =~ ^[[:space:]]*([A-Za-z_][A-Za-z0-9_]*)=(.*)$ ]]; then
            if [[ "${BASH_REMATCH[1]}" == "$key" ]]; then
                _secrets_parse_value "${BASH_REMATCH[2]}"
                return 0
            fi
        fi
    done < "$file"
    return 1
}

secrets_set() {
    local key="$1" value="$2" file dir tmp line
    [[ "$key" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || { setup_log_error "invalid secret key: $key"; return 1; }
    [[ "$value" != *$'\n'* ]] || { setup_log_error "secret value must be single-line"; return 1; }
    file="$(_secrets_file_path)"
    dir="$(dirname "$file")"
    mkdir -p "$dir" || return 1
    tmp="$(mktemp "$dir/.secrets.XXXXXX")" || return 1
    chmod 600 "$tmp"
    if [[ -f "$file" ]]; then
        while IFS= read -r line || [[ -n "$line" ]]; do
            if [[ "$line" =~ ^[[:space:]]*# ]] || [[ -z "$line" ]]; then
                printf '%s\n' "$line" >> "$tmp"
                continue
            fi
            if [[ "$line" =~ ^[[:space:]]*([A-Za-z_][A-Za-z0-9_]*)= ]]; then
                if [[ "${BASH_REMATCH[1]}" == "$key" ]]; then
                    continue
                fi
            fi
            printf '%s\n' "$line" >> "$tmp"
        done < "$file"
    fi
    local escaped="" i c
    for ((i = 0; i < ${#value}; i++)); do
        c="${value:i:1}"
        case "$c" in
            '\') escaped+='\\' ;;
            '"') escaped+='\"' ;;
            '$') escaped+='\$' ;;
            '`') escaped+='\`' ;;
            *) escaped+="$c" ;;
        esac
    done
    printf '%s="%s"\n' "$key" "$escaped" >> "$tmp"
    chmod 600 "$tmp"
    mv -f "$tmp" "$file" || { rm -f "$tmp"; return 1; }
    chmod 600 "$file" 2>/dev/null || true
    setup_log_action "secrets_set $key in $file (value redacted)"
    return 0
}

ensure_secret() {
    local key="$1" prompt="$2" default="${3:-}" value=""
    if value="$(secrets_get "$key")" && [[ -n "$value" ]]; then
        printf '%s' "$value"
        return 0
    fi
    if [[ "${SETUP_NON_INTERACTIVE:-0}" == "1" || ! -t 0 ]]; then
        return 1
    fi
    local input=""
    read -r -s -p "$prompt" input || input=""
    printf '\n' >&2
    if [[ -z "$input" && -n "$default" ]]; then
        input="$default"
    fi
    [[ -n "$input" ]] || return 1
    secrets_set "$key" "$input" || return 1
    printf '%s' "$input"
    return 0
}

port_tcp_open() {
    local host="$1" port="$2" timeout_s="${3:-1}"
    [[ -n "$host" && -n "$port" ]] || return 1
    if command_exists timeout; then
        timeout "$timeout_s" bash -c "exec 3<>/dev/tcp/$host/$port" >/dev/null 2>&1
    else
        (exec 3<>"/dev/tcp/$host/$port") >/dev/null 2>&1
    fi
}

# Fetch a URL body. Tries ready local proxy chain first when available (or when
# SETUP_USE_PROXY=1; SETUP_USE_PROXY=0 disables local auto-detection), then direct
# with proxy variables cleared so a dead 8118 proxy or inherited proxy environment
# cannot hang/fail setup.
_setup_proxy_url_endpoint() {
    local url="$1" rest host port
    rest="$url"
    if [[ "$rest" == *://* ]]; then rest="${rest#*://}"; fi
    rest="${rest%%/*}"
    rest="${rest##*@}"
    if [[ "$rest" == \[*\]:* ]]; then
        host="${rest%%]*}"
        host="${host#\[}"
        port="${rest##*:}"
    elif [[ "$rest" == *:* ]]; then
        host="${rest%:*}"
        port="${rest##*:}"
    else
        host="$rest"
        port=""
    fi
    printf '%s\t%s' "$host" "$port"
}

_setup_proxy_url_is_dead_loopback() {
    local url="$1" endpoint host port
    endpoint="$(_setup_proxy_url_endpoint "$url")"
    host="${endpoint%%$'\t'*}"
    port="${endpoint#*$'\t'}"
    case "$host" in
        127.0.0.1|localhost|::1|0.0.0.0) ;;
        *) return 1 ;;
    esac
    [[ -n "$port" ]] || return 1
    ! port_tcp_open "$host" "$port" 1
}

# Resolve the network proxy to use: explicit SETUP_PROXY_URL/secrets, standard
# proxy environment variables, or the local privoxy chain on 127.0.0.1:8118.
setup_network_refresh() {
    local url="" source="" key val
    SETUP_NET_PROXY_URL=""
    SETUP_NET_PROXY_SOURCE=""
    if [[ -n "${SETUP_PROXY_URL:-}" ]]; then
        url="$SETUP_PROXY_URL"
        source="explicit"
    elif declare -F secrets_get >/dev/null 2>&1; then
        if val="$(secrets_get SETUP_PROXY_URL 2>/dev/null)" && [[ -n "$val" ]]; then
            url="$val"
            source="secret"
        fi
    fi
    if [[ -z "$url" ]]; then
        for key in https_proxy HTTPS_PROXY http_proxy HTTP_PROXY all_proxy ALL_PROXY; do
            val="${!key:-}"
            if [[ -n "$val" ]]; then
                url="$val"
                source="env"
                break
            fi
        done
        if [[ -n "$url" ]] && _setup_proxy_url_is_dead_loopback "$url"; then
            url=""
            source=""
        fi
    fi
    if [[ -z "$url" ]]; then
        if [[ "${SETUP_USE_PROXY:-}" == "1" ]] || { [[ "${SETUP_USE_PROXY:-}" != "0" ]] && port_tcp_open 127.0.0.1 8118; }; then
            url="http://127.0.0.1:8118"
            source="local"
        fi
    fi
    SETUP_NET_PROXY_URL="$url"
    SETUP_NET_PROXY_SOURCE="$source"
    export SETUP_NET_PROXY_URL SETUP_NET_PROXY_SOURCE
}

# Populate _SETUP_NET_ENV_TOKENS for `env`, e.g. env "${tokens[@]}" command.
setup_network_env_tokens() {
    local mode="${1:-direct}" proxy_url="${SETUP_NET_PROXY_URL:-}" source="${SETUP_NET_PROXY_SOURCE:-}"
    _SETUP_NET_ENV_TOKENS=()
    if [[ "$mode" == "proxy" && -n "$proxy_url" ]]; then
        local hp hsp HP HSP ap AP np NP
        if [[ "$source" == "env" ]]; then
            hp="${http_proxy:-${HTTP_PROXY:-$proxy_url}}"
            hsp="${https_proxy:-${HTTPS_PROXY:-$hp}}"
            HP="${HTTP_PROXY:-${http_proxy:-$hsp}}"
            HSP="${HTTPS_PROXY:-${https_proxy:-$hsp}}"
            ap="${all_proxy:-${ALL_PROXY:-}}"
            AP="${ALL_PROXY:-${all_proxy:-}}"
        else
            hp="$proxy_url"
            hsp="$proxy_url"
            HP="$proxy_url"
            HSP="$proxy_url"
            ap=""
            AP=""
        fi
        np="${no_proxy:-${NO_PROXY:-localhost,127.0.0.1,::1}}"
        NP="${NO_PROXY:-${no_proxy:-$np}}"
        _SETUP_NET_ENV_TOKENS=(
            -u http_proxy -u https_proxy -u HTTP_PROXY -u HTTPS_PROXY
            -u ALL_PROXY -u all_proxy -u no_proxy -u NO_PROXY
            "http_proxy=$hp" "https_proxy=$hsp" "HTTP_PROXY=$HP" "HTTPS_PROXY=$HSP"
        )
        [[ -n "$ap" ]] && _SETUP_NET_ENV_TOKENS+=("all_proxy=$ap")
        [[ -n "$AP" ]] && _SETUP_NET_ENV_TOKENS+=("ALL_PROXY=$AP")
        _SETUP_NET_ENV_TOKENS+=("no_proxy=$np" "NO_PROXY=$NP")
        return 0
    fi
    _SETUP_NET_ENV_TOKENS=(
        -u http_proxy -u https_proxy -u HTTP_PROXY -u HTTPS_PROXY
        -u ALL_PROXY -u all_proxy -u no_proxy -u NO_PROXY
    )
}

_setup_url_for_log() {
    local url="$1"
    url="${url%%\?*}"
    url="${url%%#*}"
    if [[ "$url" =~ ^([a-zA-Z][a-zA-Z0-9+.-]*://)[^/@]+@(.*)$ ]]; then
        url="${BASH_REMATCH[1]}***@${BASH_REMATCH[2]}"
    fi
    printf '%s' "$url"
}

# Run a command with user/configured proxy first, then direct fallback once.
setup_run_network() {
    local rc=0 direct_rc=0
    setup_network_refresh
    if [[ -n "${SETUP_NET_PROXY_URL:-}" ]]; then
        setup_network_env_tokens proxy
        setup_exec_logged "network(proxy): " env "${_SETUP_NET_ENV_TOKENS[@]}" "$@" || rc=$?
        if [[ "$rc" -eq 0 ]]; then
            return 0
        fi
        if [[ "${SETUP_NETWORK_RETRY_DIRECT:-1}" == "1" ]]; then
            setup_log_warn "network command failed via proxy (exit $rc); retrying direct"
            setup_network_env_tokens direct
            setup_exec_logged "network(direct): " env "${_SETUP_NET_ENV_TOKENS[@]}" "$@" || direct_rc=$?
            if [[ "$direct_rc" -eq 0 ]]; then
                return 0
            fi
            setup_log_error "network command failed via proxy and direct (proxy=$rc direct=$direct_rc)"
            return "$direct_rc"
        fi
        setup_log_error "network command failed via proxy (exit $rc)"
        return "$rc"
    fi
    setup_network_env_tokens direct
    setup_exec_logged "network(direct): " env "${_SETUP_NET_ENV_TOKENS[@]}" "$@" || rc=$?
    if [[ "$rc" -ne 0 ]]; then
        setup_log_error "network command failed (direct, exit $rc)"
    fi
    return "$rc"
}

# Same strategy for root commands where proxy env must be placed after sudo.
setup_run_network_root() {
    local rc=0 direct_rc=0
    setup_network_refresh
    if [[ -n "${SETUP_NET_PROXY_URL:-}" ]]; then
        setup_network_env_tokens proxy
        run_root env "${_SETUP_NET_ENV_TOKENS[@]}" "$@" || rc=$?
        if [[ "$rc" -eq 0 ]]; then
            return 0
        fi
        if [[ "${SETUP_NETWORK_RETRY_DIRECT:-1}" == "1" ]]; then
            setup_log_warn "root network command failed via proxy (exit $rc); retrying direct"
            setup_network_env_tokens direct
            run_root env "${_SETUP_NET_ENV_TOKENS[@]}" "$@" || direct_rc=$?
            if [[ "$direct_rc" -eq 0 ]]; then
                return 0
            fi
            setup_log_error "root network command failed via proxy and direct (proxy=$rc direct=$direct_rc)"
            return "$direct_rc"
        fi
        setup_log_error "root network command failed via proxy (exit $rc)"
        return "$rc"
    fi
    setup_network_env_tokens direct
    run_root env "${_SETUP_NET_ENV_TOKENS[@]}" "$@" || rc=$?
    if [[ "$rc" -ne 0 ]]; then
        setup_log_error "root network command failed (direct, exit $rc)"
    fi
    return "$rc"
}

# Fetch a URL body. Tries configured proxy first when available, then direct,
# with bounded timeouts so unreachable hosts fail fast.
setup_curl_fetch() {
    local url="$1"
    shift || true
    local connect="${SETUP_NETWORK_CONNECT_TIMEOUT:-8}"
    local max_time="${SETUP_NETWORK_MAX_TIME:-60}"
    local -a base=(curl -fsSL --connect-timeout "$connect" --max-time "$max_time" "$@")
    local body="" rc=0
    setup_network_refresh
    if [[ -n "${SETUP_NET_PROXY_URL:-}" ]]; then
        setup_network_env_tokens proxy
        rc=0
        body="$(setup_exec_logged "fetch(proxy): " env "${_SETUP_NET_ENV_TOKENS[@]}" "${base[@]}" "$url" 2>/dev/null)" || rc=$?
        if [[ "$rc" -eq 0 ]]; then
            printf '%s' "$body"
            return 0
        fi
        setup_log_warn "fetch failed via proxy; trying direct: $(_setup_url_for_log "$url")"
    fi
    setup_network_env_tokens direct
    rc=0
    body="$(setup_exec_logged "fetch(direct): " env "${_SETUP_NET_ENV_TOKENS[@]}" "${base[@]}" "$url" 2>/dev/null)" || rc=$?
    if [[ "$rc" -eq 0 ]]; then
        printf '%s' "$body"
        return 0
    fi
    setup_log_error "fetch failed (proxy/direct): $(_setup_url_for_log "$url")"
    return "$rc"
}

setup_curl_probe() {
    local url="$1"
    local connect="${SETUP_NETWORK_PROBE_CONNECT_TIMEOUT:-5}"
    local max_time="${SETUP_NETWORK_PROBE_MAX_TIME:-15}"
    setup_network_refresh
    if [[ -n "${SETUP_NET_PROXY_URL:-}" ]]; then
        setup_network_env_tokens proxy
        if setup_exec_logged "probe(proxy): " env "${_SETUP_NET_ENV_TOKENS[@]}" \
            curl -fsI --connect-timeout "$connect" --max-time "$max_time" "$url" >/dev/null 2>&1; then
            return 0
        fi
    fi
    setup_network_env_tokens direct
    setup_exec_logged "probe(direct): " env "${_SETUP_NET_ENV_TOKENS[@]}" \
        curl -fsI --connect-timeout "$connect" --max-time "$max_time" "$url" >/dev/null 2>&1
}

download_cached() {
    local url="$1" filename="$2" sha="${3:-}"
    local cache_dir="${SETUP_CACHE_DIR}/downloads"
    local dest="$cache_dir/$filename"
    local tmp rc=1
    local connect="${SETUP_NETWORK_DOWNLOAD_CONNECT_TIMEOUT:-10}"
    local max_time="${SETUP_NETWORK_DOWNLOAD_MAX_TIME:-300}"

    _download_valid() {
        local f="$1"
        [[ -s "$f" ]] || return 1
        if [[ -n "$sha" ]]; then
            command_exists sha256sum || return 1
            local got
            got="$(sha256sum "$f" | awk '{print $1}')"
            [[ "$got" == "$sha" ]] || return 1
        fi
        return 0
    }

    if _download_valid "$dest"; then
        printf '%s\n' "$dest"
        return 0
    fi
    if [[ -n "$sha" ]] && ! command_exists sha256sum; then
        setup_log_error "sha256sum is required to verify downloads but is unavailable"
        return 1
    fi
    mkdir -p "$cache_dir" || return 1
    tmp="$(mktemp "$cache_dir/.${filename}.XXXXXX")" || return 1
    local -a curl_cmd=(curl -fL --connect-timeout "$connect" --max-time "$max_time" -o "$tmp" "$url")

    setup_network_refresh
    if [[ -n "${SETUP_NET_PROXY_URL:-}" ]]; then
        setup_network_env_tokens proxy
        rc=0
        setup_exec_logged "download(proxy): " env "${_SETUP_NET_ENV_TOKENS[@]}" "${curl_cmd[@]}" || rc=$?
        if [[ "$rc" -ne 0 ]]; then
            rm -f "$tmp"
            setup_log_warn "download failed via proxy; trying direct: $filename"
        fi
    fi
    if [[ "$rc" -ne 0 || -z "${SETUP_NET_PROXY_URL:-}" ]]; then
        setup_network_env_tokens direct
        rc=0
        setup_exec_logged "download(direct): " env "${_SETUP_NET_ENV_TOKENS[@]}" "${curl_cmd[@]}" || rc=$?
        if [[ "$rc" -ne 0 ]]; then
            rm -f "$tmp"
            setup_log_error "download failed (proxy/direct): $filename from $(_setup_url_for_log "$url"); pre-place it in $dest"
            return 1
        fi
    fi
    if [[ -n "$sha" ]]; then
        local got
        got="$(sha256sum "$tmp" | awk '{print $1}')"
        if [[ "$got" != "$sha" ]]; then
            rm -f "$tmp"
            setup_log_error "download checksum mismatch: $filename"
            return 1
        fi
    fi
    mv -f "$tmp" "$dest" || { rm -f "$tmp"; return 1; }
    printf '%s\n' "$dest"
    return 0
}
