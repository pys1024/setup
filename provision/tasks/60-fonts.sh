#!/usr/bin/env bash
# Fonts installation for Nerd Fonts and optional Source Code Pro.
# shellcheck shell=bash

_fonts_target_dir() {
    printf '%s' "${SETUP_FONTS_DIR:-$HOME/.fonts}"
}

_fonts_windows_dir() {
    printf '%s' "${SETUP_WINDOWS_FONTS_DIR:-/mnt/c/Windows/Fonts}"
}

_fonts_dir_needs_update() {
    local src="$1" dst="$2" font dest
    [[ -d "$src" ]] || return 1
    for font in "$src"/*.otf "$src"/*.ttf; do
        [[ -f "$font" ]] || continue
        dest="$dst/$(basename "$font")"
        if [[ ! -f "$dest" ]] || ! cmp -s "$font" "$dest"; then
            return 0
        fi
    done
    return 1
}

task_fonts_check() {
    local src target win
    src="${SETUP_NERDFONT_DIR:-$SETUP_REPO_ROOT/nerdfont}"
    target="$(_fonts_target_dir)"
    win="$(_fonts_windows_dir)"

    if _fonts_dir_needs_update "$src" "$target"; then
        TASK_DETAIL="local fonts need install/update in $target"
        return 1
    fi
    if [[ "${IS_WSL:-0}" == "1" ]]; then
        if _fonts_dir_needs_update "$src" "$win"; then
            if [[ ! -d "$win" || ! -w "$win" ]]; then
                TASK_DETAIL="local fonts ready; copy fonts to Windows manually (dir not writable: $win)"
                return 3
            fi
            TASK_DETAIL="Windows fonts need copy to $win"
            return 1
        fi
    fi
    TASK_DETAIL="fonts up to date"
    return 0
}

task_fonts_apply() {
    local src target win rc=0
    src="${SETUP_NERDFONT_DIR:-$SETUP_REPO_ROOT/nerdfont}"
    target="$(_fonts_target_dir)"
    win="$(_fonts_windows_dir)"
    setup_exec_logged "fonts: " env SETUP_FONTS_DIR="$target" SETUP_NERDFONT_DIR="$src" \
        SETUP_WSL="${IS_WSL:-0}" SETUP_WINDOWS_FONTS_DIR="$win" \
        "$SETUP_REPO_ROOT/nerdfont/install.sh" >/dev/null 2>&1 || rc=$?
    if [[ "$rc" -eq 3 ]]; then
        TASK_DETAIL="local fonts installed/updated; copy fonts to Windows manually: $win"
        return 3
    elif [[ "$rc" -ne 0 ]]; then
        TASK_DETAIL="nerdfont installer failed (exit $rc)"
        return 1
    fi
    TASK_RESULT_STATUS="CONFIGURED"
    TASK_DETAIL="fonts installed/updated in $target"
    return 0
}

task_fonts_extra_check() {
    local src target win
    src="${SETUP_SOURCE_CODE_PRO_DIR:-$SETUP_REPO_ROOT/source-code-pro/OTF}"
    target="$(_fonts_target_dir)"
    win="$(_fonts_windows_dir)"
    if _fonts_dir_needs_update "$src" "$target"; then
        TASK_DETAIL="Source Code Pro fonts need install/update in $target"
        return 1
    fi
    if [[ "${IS_WSL:-0}" == "1" ]] && _fonts_dir_needs_update "$src" "$win"; then
        if [[ ! -d "$win" || ! -w "$win" ]]; then
            TASK_DETAIL="Source Code Pro local fonts ready; copy to Windows manually (dir not writable: $win)"
            return 3
        fi
        TASK_DETAIL="Windows Source Code Pro fonts need copy"
        return 1
    fi
    TASK_DETAIL="Source Code Pro fonts up to date"
    return 0
}

task_fonts_extra_apply() {
    local src target win rc=0
    src="${SETUP_SOURCE_CODE_PRO_DIR:-$SETUP_REPO_ROOT/source-code-pro/OTF}"
    target="$(_fonts_target_dir)"
    win="$(_fonts_windows_dir)"
    setup_exec_logged "fonts-extra: " env SETUP_FONTS_DIR="$target" SETUP_SOURCE_CODE_PRO_DIR="$src" \
        SETUP_WSL="${IS_WSL:-0}" SETUP_WINDOWS_FONTS_DIR="$win" \
        "$SETUP_REPO_ROOT/source-code-pro/install.sh" >/dev/null 2>&1 || rc=$?
    if [[ "$rc" -eq 3 ]]; then
        TASK_DETAIL="Source Code Pro local fonts installed; copy to Windows manually: $win"
        return 3
    elif [[ "$rc" -ne 0 ]]; then
        TASK_DETAIL="Source Code Pro installer failed (exit $rc)"
        return 1
    fi
    TASK_RESULT_STATUS="CONFIGURED"
    TASK_DETAIL="Source Code Pro fonts installed/updated in $target"
    return 0
}

task_register fonts fonts 1 "system" "Install Nerd Fonts (and copy to Windows fonts on WSL)" 1
task_register fonts-extra fonts-extra 0 "system" "Install Source Code Pro fonts (optional)" 0
