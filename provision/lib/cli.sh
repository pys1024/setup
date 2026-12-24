#!/usr/bin/env bash
# CLI argument parsing.
# shellcheck shell=bash

setup_cli_defaults() {
    SETUP_MODE="ensure"
    SETUP_DRY_RUN=0
    SETUP_CHECK_ONLY=0
    SETUP_ONLY=""
    SETUP_SKIP=""
    SETUP_NO_DEPS=0
    SETUP_INCLUDE_OPTIONAL=0
    SETUP_MIRROR="cn"
    SETUP_MIRROR_PROFILE=""
    SETUP_STRICT=0
    SETUP_NON_INTERACTIVE=0
    SETUP_SECRETS_FILE="${SETUP_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/setup}/secrets.env"
    SETUP_REPORT_JSON=""
    SETUP_APT_FULL_UPGRADE=0
    SETUP_ALLOW_UNSUPPORTED=0
    SETUP_LIST_GROUPS=0
    SETUP_LIST_TOOLS=0
    SETUP_LIST_SKILLS=0
    SETUP_LEGACY_TOOL=""
    SETUP_SHOW_HELP=0
    SETUP_NO_COLOR=0
    SETUP_VERBOSE=0
    SETUP_QUIET=0
}

setup_usage() {
    cat <<'EOF'
Usage: ./setup.sh [options]

Options:
  -u, --update                 Upgrade installed managed tools/packages and install missing ones
  -d, --dry-run                Show plan/report without modifying any file
  -c, --check                  Check environment status only and print report (no changes)
  -S, --status                 Alias for --check
  -o, --only <groups>          Run only comma-separated groups (auto-expands dependencies)
  -s, --skip <groups>          Skip comma-separated groups
  -D, --no-deps                Do not auto-expand task dependencies for --only
  -i, --include-optional       Also run optional groups (desktop, agent-cli, python-extras, fonts-extra)
  -m, --mirror <mode>          Mirror policy: cn | official | keep | auto (default: cn)
  -M, --mirror-profile <name>  Optional mirror profile override (e.g. tuna, ustc, aliyun)
  -a, --apt-full-upgrade       Use aptitude full-upgrade on --update (default: safe-upgrade)
  -t, --strict                 Treat optional warnings as failure
  -n, --non-interactive        Never prompt; require secrets by file
  -f, --secrets-file <path>    Private data/answer file (default: ~/.config/setup/secrets.env)
  -j, --report-json <path>     Write JSON report to path (not allowed with --dry-run except '-')
  -g, --list-groups            List available task groups
  -T, --list-tools             List available tools/providers
  -k, --list-skills            List managed global agent skills
  -U, --allow-unsupported      Continue on unsupported Ubuntu/non-Ubuntu platforms
  -C, --no-color               Disable ANSI colors
  -v, --verbose                Verbose output
  -q, --quiet                  Less output
  -h, --help                   Show this help

Value options also accept the -x=value and --long=value forms.
Legacy aliases:
  ./setup.sh lazygit|fzf|ghostty   Run only the named tool task
EOF
}

setup_cli_error() {
    setup_log_error "$*"
    return 2
}

# shellcheck disable=SC2120
setup_parse_args() {
    setup_cli_defaults

    while [[ $# -gt 0 ]]; do
        case "$1" in
            -u|--update)
                SETUP_MODE="update"
                shift
                ;;
            -d|--dry-run)
                SETUP_DRY_RUN=1
                shift
                ;;
            -c|--check)
                SETUP_CHECK_ONLY=1
                SETUP_DRY_RUN=1
                shift
                ;;
            -S|--status)
                SETUP_CHECK_ONLY=1
                SETUP_DRY_RUN=1
                shift
                ;;
            -o|--only)
                [[ $# -ge 2 && -n "${2:-}" ]] || { setup_cli_error "--only/-o requires a group list"; return 2; }
                SETUP_ONLY="$2"
                shift 2
                ;;
            -o=*|--only=*)
                SETUP_ONLY="${1#*=}"
                [[ -n "$SETUP_ONLY" ]] || { setup_cli_error "--only/-o requires a group list"; return 2; }
                shift
                ;;
            -s|--skip)
                [[ $# -ge 2 && -n "${2:-}" ]] || { setup_cli_error "--skip/-s requires a group list"; return 2; }
                SETUP_SKIP="$2"
                shift 2
                ;;
            -s=*|--skip=*)
                SETUP_SKIP="${1#*=}"
                [[ -n "$SETUP_SKIP" ]] || { setup_cli_error "--skip/-s requires a group list"; return 2; }
                shift
                ;;
            -D|--no-deps)
                SETUP_NO_DEPS=1
                shift
                ;;
            -i|--include-optional)
                SETUP_INCLUDE_OPTIONAL=1
                shift
                ;;
            -m|--mirror)
                [[ $# -ge 2 && -n "${2:-}" ]] || { setup_cli_error "--mirror/-m requires a value"; return 2; }
                case "$2" in
                    cn|official|keep|auto) SETUP_MIRROR="$2" ;;
                    *) setup_cli_error "--mirror/-m must be one of: cn, official, keep, auto"; return 2 ;;
                esac
                shift 2
                ;;
            -m=*|--mirror=*)
                SETUP_MIRROR="${1#*=}"
                case "$SETUP_MIRROR" in
                    cn|official|keep|auto) ;;
                    *) setup_cli_error "--mirror/-m must be one of: cn, official, keep, auto"; return 2 ;;
                esac
                shift
                ;;
            -M|--mirror-profile)
                [[ $# -ge 2 && -n "${2:-}" ]] || { setup_cli_error "--mirror-profile/-M requires a value"; return 2; }
                SETUP_MIRROR_PROFILE="$2"
                shift 2
                ;;
            -M=*|--mirror-profile=*)
                SETUP_MIRROR_PROFILE="${1#*=}"
                shift
                ;;
            -a|--apt-full-upgrade)
                SETUP_APT_FULL_UPGRADE=1
                shift
                ;;
            -t|--strict)
                SETUP_STRICT=1
                shift
                ;;
            -n|--non-interactive|--no-input)
                SETUP_NON_INTERACTIVE=1
                shift
                ;;
            -f|--secrets-file)
                [[ $# -ge 2 && -n "${2:-}" ]] || { setup_cli_error "--secrets-file/-f requires a path"; return 2; }
                SETUP_SECRETS_FILE="$2"
                shift 2
                ;;
            -f=*|--secrets-file=*)
                SETUP_SECRETS_FILE="${1#*=}"
                shift
                ;;
            -j|--report-json)
                [[ $# -ge 2 && -n "${2:-}" ]] || { setup_cli_error "--report-json/-j requires a path"; return 2; }
                SETUP_REPORT_JSON="$2"
                shift 2
                ;;
            -j=*|--report-json=*)
                SETUP_REPORT_JSON="${1#*=}"
                shift
                ;;
            -g|--list-groups)
                SETUP_LIST_GROUPS=1
                shift
                ;;
            -T|--list-tools)
                SETUP_LIST_TOOLS=1
                shift
                ;;
            -k|--list-skills)
                SETUP_LIST_SKILLS=1
                shift
                ;;
            -U|--allow-unsupported)
                SETUP_ALLOW_UNSUPPORTED=1
                shift
                ;;
            -C|--no-color)
                SETUP_NO_COLOR=1
                shift
                ;;
            -v|--verbose)
                SETUP_VERBOSE=1
                shift
                ;;
            -q|--quiet)
                SETUP_QUIET=1
                shift
                ;;
            -h|--help)
                SETUP_SHOW_HELP=1
                shift
                ;;
            lazygit|fzf|ghostty)
                if [[ -n "$SETUP_LEGACY_TOOL" || -n "$SETUP_ONLY" ]]; then
                    setup_cli_error "unexpected positional argument: $1"
                    return 2
                fi
                SETUP_LEGACY_TOOL="$1"
                SETUP_ONLY="tool:$1"
                shift
                ;;
            --)
                shift
                if [[ $# -gt 0 ]]; then
                    setup_cli_error "unexpected argument: $1"
                    return 2
                fi
                ;;
            -*)
                setup_cli_error "unknown option: $1 (try --help)"
                return 2
                ;;
            *)
                setup_cli_error "unknown argument: $1 (try --help)"
                return 2
                ;;
        esac
    done

    if [[ "$SETUP_DRY_RUN" == "1" && -n "$SETUP_REPORT_JSON" && "$SETUP_REPORT_JSON" != "-" ]]; then
        setup_cli_error "--dry-run cannot write --report-json to a file (use '-' or omit it)"
        return 2
    fi
    return 0
}
