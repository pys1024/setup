#!/usr/bin/env bash
# Dotfiles symlinks and legacy local config migration.
# shellcheck shell=bash

_dotfiles_repo_root() {
    printf '%s' "${SETUP_DOTFILES_REPO_ROOT:-$SETUP_REPO_ROOT}"
}

_dotfiles_symlink_matches() {
    local src="$1" dst="$2" link
    [[ -L "$dst" ]] || return 1
    link="$(readlink "$dst" 2>/dev/null || true)"
    [[ "$link" == "$src" ]] && return 0
    [[ -n "$link" ]] || return 1
    if [[ "$link" != /* ]]; then
        link="$(dirname "$dst")/$link"
    fi
    [[ "$(setup_realpath "$link")" == "$(setup_realpath "$src")" ]]
}

# symlink_ensure <repo_rel> <home_rel>; sets SYMLINK_LAST_CHANGED=0|1
symlink_ensure() {
    local repo_rel="$1" home_rel="$2"
    local repo_root src dst
    repo_root="$(_dotfiles_repo_root)"
    if [[ "$repo_rel" == "." ]]; then
        src="$repo_root"
    else
        src="$repo_root/$repo_rel"
    fi
    dst="$HOME/$home_rel"

    if _dotfiles_symlink_matches "$src" "$dst"; then
        SYMLINK_LAST_CHANGED=0
        return 0
    fi
    if [[ ! -L "$dst" && -e "$dst" && "$(setup_realpath "$src")" == "$(setup_realpath "$dst")" ]]; then
        SYMLINK_LAST_CHANGED=0
        return 0
    fi
    SYMLINK_LAST_CHANGED=1
    setup_log_action "symlink $dst -> $src"
    if [[ "${SETUP_DRY_RUN:-0}" == "1" ]]; then
        return 0
    fi
    if [[ -e "$dst" || -L "$dst" ]]; then
        backup_path "$dst" || { SYMLINK_LAST_CHANGED=0; return 1; }
        if [[ -L "$dst" || -f "$dst" ]]; then
            rm -f "$dst" || { SYMLINK_LAST_CHANGED=0; return 1; }
        else
            rm -rf "$dst" || { SYMLINK_LAST_CHANGED=0; return 1; }
        fi
    fi
    mkdir -p "$(dirname "$dst")" || { SYMLINK_LAST_CHANGED=0; return 1; }
    ln -s "$src" "$dst" || { SYMLINK_LAST_CHANGED=0; return 1; }
    return 0
}

_dotfiles_legacy_migrate() {
    local path="$1" target
    [[ -L "$path" ]] || return 1
    setup_log_action "migrate legacy local config $path"
    if [[ "${SETUP_DRY_RUN:-0}" == "1" ]]; then
        return 0
    fi
    target="$(readlink "$path")"
    if [[ "$target" != /* ]]; then
        target="$(dirname "$path")/$target"
    fi
    backup_path "$path" || return 2
    rm -f "$path" || return 2
    if [[ -d "$target" ]]; then
        mkdir -p "$path" || return 2
        cp -a "$target"/. "$path"/ || return 2
    elif [[ -e "$target" ]]; then
        cp -a "$target" "$path" || return 2
    fi
    return 0
}

_dotfiles_links=(
    ".|.setup"
    ".bashrc|.bashrc"
    ".bash_alias|.bash_alias"
    ".bash_func|.bash_func"
    ".inputrc|.inputrc"
    ".vimrc|.vimrc"
    ".fzfrc|.fzfrc"
    ".gitconfig|.gitconfig"
    ".gitprompt|.gitprompt"
    ".tmux.conf|.tmux.conf"
    "tmux.sh|tmux.sh"
    ".codex/config.toml|.codex/config.toml"
    ".codex/auth.json|.codex/auth.json"
    ".codex/AGENTS.md|.codex/AGENTS.md"
    ".codex/notify.py|.codex/notify.py"
    ".config/opencode|.config/opencode"
    ".config/agent-tracker|.config/agent-tracker"
    ".config/systemd/user/agent-tracker-server.service|.config/systemd/user/agent-tracker-server.service"
    ".config/ghostty|.config/ghostty"
    ".config/lazygit|.config/lazygit"
    ".config/zsh|.config/zsh"
    ".config/fish|.config/fish"
    ".config/ranger|.config/ranger"
    ".config/neofetch|.config/neofetch"
    ".config/yazi|.config/yazi"
    ".config/starship.toml|.config/starship.toml"
    ".config/starship-tmux.toml|.config/starship-tmux.toml"
)

_dotfiles_legacy_paths() {
    printf '%s\n' "$HOME/.npmrc" "$HOME/.cargo/config.toml" "$HOME/.config/pip"
}

_dotfiles_all_current() {
    local repo_root entry repo_rel home_rel src dst legacy
    repo_root="$(_dotfiles_repo_root)"
    for entry in "${_dotfiles_links[@]}"; do
        repo_rel="${entry%%|*}"
        home_rel="${entry#*|}"
        if [[ "$repo_rel" == "." ]]; then src="$repo_root"; else src="$repo_root/$repo_rel"; fi
        dst="$HOME/$home_rel"
        if ! _dotfiles_symlink_matches "$src" "$dst"; then
            return 1
        fi
    done
    while IFS= read -r legacy; do
        [[ -n "$legacy" ]] || continue
        if [[ -L "$legacy" ]]; then
            return 1
        fi
    done < <(_dotfiles_legacy_paths)
    return 0
}

task_dotfiles_check() {
    if _dotfiles_all_current; then
        TASK_DETAIL="dotfiles symlinks and local configs are current"
        return 0
    fi
    TASK_DETAIL="dotfiles symlinks or legacy local config links need update"
    return 1
}

task_dotfiles_apply() {
    local changed=0 entry repo_rel home_rel legacy rc
    while IFS= read -r legacy; do
        [[ -n "$legacy" ]] || continue
        if [[ -L "$legacy" ]]; then
            rc=0
            _dotfiles_legacy_migrate "$legacy" || rc=$?
            if [[ "$rc" -eq 2 ]]; then
                TASK_DETAIL="failed to migrate legacy local config: $legacy"
                return 1
            elif [[ "$rc" -eq 0 ]]; then
                changed=1
            fi
        fi
    done < <(_dotfiles_legacy_paths)

    for entry in "${_dotfiles_links[@]}"; do
        repo_rel="${entry%%|*}"
        home_rel="${entry#*|}"
        symlink_ensure "$repo_rel" "$home_rel" || {
            TASK_DETAIL="failed to create symlink: $home_rel"
            return 1
        }
        [[ "${SYMLINK_LAST_CHANGED:-0}" == "1" ]] && changed=1
    done

    if [[ "$changed" == "1" ]]; then
        TASK_RESULT_STATUS="CONFIGURED"
        TASK_DETAIL="dotfiles linked/migrated"
    else
        TASK_RESULT_STATUS="OK"
        TASK_DETAIL="dotfiles already current"
    fi
    return 0
}

task_register dotfiles dotfiles 1 "preflight" "Deploy dotfiles/config symlinks and migrate legacy local configs" 1
