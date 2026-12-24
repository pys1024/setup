#!/usr/bin/env bash
# Linuxbrew installation and managed updates.
# shellcheck shell=bash

task_brew_check() {
    if ! command_exists brew && [[ ! -x /home/linuxbrew/.linuxbrew/bin/brew && ! -x "$HOME/.linuxbrew/bin/brew" ]]; then
        TASK_DETAIL="Linuxbrew is not installed"
        return 1
    fi
    if [[ "${SETUP_MODE:-ensure}" == "update" ]]; then
        TASK_DETAIL="Linuxbrew update and managed formula upgrades planned"
        return 4
    fi
    TASK_DETAIL="Linuxbrew ready"
    return 0
}

task_brew_apply() {
    if ! brew_ensure_installed; then
        TASK_DETAIL="Linuxbrew installation failed"
        return 1
    fi
    if [[ "${SETUP_MODE:-ensure}" == "update" ]]; then
        if ! brew_upgrade_managed; then
            TASK_DETAIL="Linuxbrew update/upgrade failed"
            return 1
        fi
        TASK_RESULT_STATUS="UPDATED"
        TASK_DETAIL="Linuxbrew updated${brew_update_summary:+: $brew_update_summary}"
        return 0
    fi
    TASK_RESULT_STATUS="CONFIGURED"
    TASK_DETAIL="Linuxbrew ready: ${BREW_BIN:-brew}"
    return 0
}

task_brew_verify() {
    if command_exists brew || [[ -x /home/linuxbrew/.linuxbrew/bin/brew || -x "$HOME/.linuxbrew/bin/brew" ]]; then
        return 0
    fi
    TASK_DETAIL="Linuxbrew binary missing after install"
    return 1
}

task_register brew brew 1 "system,mirrors" "Install/update Linuxbrew with domestic mirror env" 1
