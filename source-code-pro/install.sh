#!/usr/bin/env bash
set -euo pipefail

cdir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source_dir="${SETUP_SOURCE_CODE_PRO_DIR:-$cdir/OTF}"
target_dir="${SETUP_FONTS_DIR:-$HOME/.fonts}"
use_sudo=0
if [[ "${1:-}" == "-a" ]]; then
    target_dir="/usr/share/fonts/Source-code-pro"
    use_sudo=1
fi

run_cmd() {
    if [[ "$use_sudo" == "1" ]]; then
        sudo "$@"
    else
        "$@"
    fi
}

COPY_CHANGED=0
copy_dir() {
    local src="$1" dst="$2" font name dest
    COPY_CHANGED=0
    run_cmd mkdir -p "$dst"
    for font in "$src"/*.otf "$src"/*.ttf; do
        [[ -f "$font" ]] || continue
        name="$(basename "$font")"
        dest="$dst/$name"
        if [[ -f "$dest" ]] && cmp -s "$font" "$dest"; then
            continue
        fi
        run_cmd cp "$font" "$dest"
        COPY_CHANGED=1
    done
}

copy_dir "$source_dir" "$target_dir"
if [[ "$COPY_CHANGED" == "1" ]] && command -v fc-cache >/dev/null 2>&1; then
    fc-cache -f >/dev/null 2>&1 || true
fi

if [[ "${SETUP_WSL:-0}" == "1" || -n "${WSL_DISTRO_NAME:-}" ]]; then
    win_dir="${SETUP_WINDOWS_FONTS_DIR:-/mnt/c/Windows/Fonts}"
    if [[ ! -d "$win_dir" || ! -w "$win_dir" ]]; then
        echo "WARN: Windows fonts directory is not writable: $win_dir" >&2
        exit 3
    fi
    copy_dir "$source_dir" "$win_dir"
fi
