#!/usr/bin/env bash
# System base packages via aptitude.
# shellcheck shell=bash

task_system_check() {
    local -a missing=()
    local pkg
    if ! command_exists aptitude; then
        while IFS= read -r pkg; do
            [[ -n "$pkg" ]] && missing+=("$pkg")
        done < <(manifest_apt_missing)
        TASK_DETAIL="aptitude missing; missing packages: ${missing[*]:-none}"
        return 1
    fi
    while IFS= read -r pkg; do
        [[ -n "$pkg" ]] && missing+=("$pkg")
    done < <(manifest_apt_missing)
    if [[ "${#missing[@]}" -gt 0 ]]; then
        TASK_DETAIL="missing packages: ${missing[*]}"
        return 1
    fi
    if [[ "${SETUP_MODE:-ensure}" == "update" ]]; then
        TASK_DETAIL="aptitude packages installed; upgrade planned"
        return 4
    fi
    TASK_DETAIL="all base packages installed"
    return 0
}

task_system_apply() {
    local -a missing=()
    local pkg
    while IFS= read -r pkg; do
        [[ -n "$pkg" ]] && missing+=("$pkg")
    done < <(manifest_apt_missing)

    aptitude_bootstrap || {
        TASK_DETAIL="failed to bootstrap aptitude"
        return 1
    }
    if [[ "${#missing[@]}" -gt 0 ]]; then
        aptitude_install_missing "${missing[@]}" || {
            TASK_DETAIL="aptitude install failed for: ${missing[*]}"
            return 1
        }
    fi
    if [[ "${SETUP_MODE:-ensure}" == "update" ]]; then
        if [[ "${SETUP_APT_FULL_UPGRADE:-0}" == "1" ]]; then
            aptitude_upgrade full || {
                TASK_DETAIL="aptitude full-upgrade failed"
                return 1
            }
        else
            aptitude_upgrade safe || {
                TASK_DETAIL="aptitude safe-upgrade failed"
                return 1
            }
        fi
        TASK_RESULT_STATUS="UPDATED"
        TASK_DETAIL="aptitude upgrade complete${APT_UPGRADE_SUMMARY:+: $APT_UPGRADE_SUMMARY}"
        return 0
    fi
    TASK_RESULT_STATUS="INSTALLED"
    TASK_DETAIL="installed packages: ${missing[*]:-none}"
    return 0
}

task_system_verify() {
    local -a missing=()
    local pkg
    while IFS= read -r pkg; do
        [[ -n "$pkg" ]] && missing+=("$pkg")
    done < <(manifest_apt_missing)
    if [[ "${#missing[@]}" -gt 0 ]]; then
        TASK_DETAIL="missing packages after apply: ${missing[*]}"
        return 1
    fi
    if ! command_exists aptitude; then
        TASK_DETAIL="aptitude missing after apply"
        return 1
    fi
    return 0
}

task_register system system 1 "preflight" "Install base system packages with aptitude" 1
