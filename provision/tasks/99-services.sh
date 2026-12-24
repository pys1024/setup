#!/usr/bin/env bash
# agent-tracker systemd user service management.
# shellcheck shell=bash

_services_unit_path() {
    printf '%s' "$HOME/.config/systemd/user/agent-tracker-server.service"
}

task_services_check() {
    if [[ "${HAS_SYSTEMD_USER:-0}" != "1" ]]; then
        TASK_DETAIL="systemd user not available; run manually: ~/.config/agent-tracker/bin/tracker-server"
        return 2
    fi
    local unit
    unit="$(_services_unit_path)"
    if [[ ! -e "$unit" ]]; then
        TASK_DETAIL="systemd user unit missing: $unit"
        return 1
    fi
    if systemctl --user is-enabled --quiet agent-tracker-server.service >/dev/null 2>&1 \
        && systemctl --user is-active --quiet agent-tracker-server.service >/dev/null 2>&1; then
        case "${_TASK_OUTCOME[agent-tracker]:-}" in
            CONFIGURED|UPDATED)
                TASK_DETAIL="agent-tracker binaries changed; service restart planned"
                return 1
                ;;
        esac
        if [[ "${SETUP_MODE:-ensure}" == "update" ]]; then
            TASK_DETAIL="update mode: service restart planned"
            return 4
        fi
        TASK_DETAIL="agent-tracker-server.service enabled and active"
        return 0
    fi
    TASK_DETAIL="agent-tracker-server.service is not enabled/active"
    return 1
}

task_services_apply() {
    if [[ "${HAS_SYSTEMD_USER:-0}" != "1" ]]; then
        TASK_DETAIL="systemd user not available; start manually: ~/.config/agent-tracker/bin/tracker-server"
        return 2
    fi
    local unit changed=0 restart_needed=0
    unit="$(_services_unit_path)"
    if [[ ! -e "$unit" ]]; then
        TASK_DETAIL="systemd user unit missing: $unit"
        return 1
    fi
    if ! systemctl --user is-enabled --quiet agent-tracker-server.service >/dev/null 2>&1; then
        setup_log_info "Enabling agent-tracker-server.service (systemd --user)"
        setup_exec_logged "systemd-user: " systemctl --user daemon-reload >/dev/null 2>&1 || true
        setup_exec_logged "systemd-user: " systemctl --user enable agent-tracker-server.service >/dev/null 2>&1 || {
            TASK_DETAIL="systemctl --user enable failed"
            return 1
        }
        changed=1
    fi
    if ! systemctl --user is-active --quiet agent-tracker-server.service >/dev/null 2>&1; then
        setup_log_info "Starting agent-tracker-server.service"
        setup_exec_logged "systemd-user: " systemctl --user start agent-tracker-server.service >/dev/null 2>&1 || {
            TASK_DETAIL="systemctl --user start failed"
            return 1
        }
        changed=1
    fi
    case "${_TASK_OUTCOME[agent-tracker]:-}" in
        CONFIGURED|UPDATED) restart_needed=1 ;;
    esac
    if [[ "${SETUP_MODE:-ensure}" == "update" ]]; then
        restart_needed=1
    fi
    if [[ "$restart_needed" == "1" ]]; then
        setup_exec_logged "systemd-user: " systemctl --user restart agent-tracker-server.service >/dev/null 2>&1 || {
            TASK_DETAIL="systemctl --user restart failed"
            return 1
        }
        changed=1
    fi
    if [[ "$changed" == "1" ]]; then
        if [[ "$restart_needed" == "1" && -z "${_TASK_OUTCOME[agent-tracker]:-}" ]]; then
            TASK_RESULT_STATUS="UPDATED"
        else
            TASK_RESULT_STATUS="CONFIGURED"
        fi
        TASK_DETAIL="agent-tracker-server.service enabled/started/restarted"
    else
        TASK_RESULT_STATUS="OK"
        TASK_DETAIL="agent-tracker-server.service already enabled and active"
    fi
    return 0
}

task_services_verify() {
    if [[ "${HAS_SYSTEMD_USER:-0}" != "1" ]]; then
        return 2
    fi
    if systemctl --user is-enabled --quiet agent-tracker-server.service >/dev/null 2>&1 \
        && systemctl --user is-active --quiet agent-tracker-server.service >/dev/null 2>&1; then
        return 0
    fi
    TASK_DETAIL="agent-tracker-server.service verification failed"
    return 1
}

task_register services services 1 "agent-tracker,dotfiles" "Enable/start agent-tracker systemd user service" 1
