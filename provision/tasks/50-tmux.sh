#!/usr/bin/env bash
# tmux command/config/script verification.
# shellcheck shell=bash

task_tmux_check() {
    local repo_root conf script
    repo_root="${SETUP_DOTFILES_REPO_ROOT:-$SETUP_REPO_ROOT}"
    conf="$repo_root/.tmux.conf"
    if [[ ! -f "$conf" ]]; then
        TASK_DETAIL=".tmux.conf missing in repo"
        return 1
    fi
    if ! command_exists tmux; then
        TASK_DETAIL="tmux command is not installed"
        return 1
    fi
    if [[ ! -L "$HOME/.tmux.conf" || "$(readlink "$HOME/.tmux.conf")" != "$conf" ]]; then
        TASK_DETAIL=".tmux.conf symlink missing or points elsewhere"
        return 1
    fi
    for script in \
        "$SETUP_REPO_ROOT/tmux/scripts/open_agent_palette.sh" \
        "$SETUP_REPO_ROOT/tmux/tmux-status/right-status.sh"; do
        if [[ -e "$script" && ! -x "$script" ]]; then
            TASK_DETAIL="tmux script not executable: $script"
            return 1
        fi
    done
    TASK_DETAIL="tmux config/scripts ready"
    return 0
}

task_tmux_apply() {
    if task_tmux_check; then
        TASK_RESULT_STATUS="OK"
        return 0
    fi
    TASK_DETAIL="${TASK_DETAIL:-tmux setup verification failed}"
    return 1
}

task_register tmux tmux 1 "dotfiles,shell,cli" "Verify tmux command, config symlink and scripts" 1
