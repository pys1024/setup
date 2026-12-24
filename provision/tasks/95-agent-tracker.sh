#!/usr/bin/env bash
# Build vendored agent-tracker binaries when missing/stale.
# shellcheck shell=bash

_agent_tracker_dir() {
    printf '%s' "${SETUP_AGENT_TRACKER_DIR:-$SETUP_REPO_ROOT/.config/agent-tracker}"
}

_agent_tracker_binaries_exist() {
    local dir="$1" bin
    for bin in tracker-server tracker-client tracker-mcp agent; do
        [[ -x "$dir/bin/$bin" ]] || return 1
    done
    return 0
}

_agent_tracker_stale() {
    local dir="$1" newest="" newest_time="" bin_time=""
    _agent_tracker_binaries_exist "$dir" || return 1
    bin_time="$(stat -c %Y "$dir/bin/agent" 2>/dev/null || echo 0)"
    [[ -n "$(find "$dir/cmd" "$dir/internal" "$dir/go.mod" "$dir/go.sum" -type f -newer "$dir/bin/agent" -print -quit 2>/dev/null)" ]]
}

task_agent_tracker_check() {
    local dir
    dir="$(_agent_tracker_dir)"
    if ! _agent_tracker_binaries_exist "$dir"; then
        TASK_DETAIL="agent-tracker binaries missing in $dir/bin"
        return 1
    fi
    if _agent_tracker_stale "$dir"; then
        TASK_DETAIL="agent-tracker sources are newer than binaries"
        return 1
    fi
    if [[ "${SETUP_MODE:-ensure}" == "update" ]]; then
        TASK_DETAIL="agent-tracker rebuild planned in update mode"
        return 4
    fi
    TASK_DETAIL="agent-tracker binaries up to date"
    return 0
}

task_agent_tracker_apply() {
    local dir rc=0
    dir="$(_agent_tracker_dir)"
    setup_log_info "Building agent-tracker binaries ($dir)..."
    if [[ -x "$dir/install.sh" ]]; then
        (cd "$dir" && setup_exec_logged "agent-tracker build: " ./install.sh) || rc=$?
    else
        TASK_DETAIL="agent-tracker install.sh missing or not executable: $dir/install.sh"
        return 1
    fi
    if [[ "$rc" -ne 0 ]]; then
        TASK_DETAIL="agent-tracker install.sh failed (exit $rc)"
        return 1
    fi
    if ! _agent_tracker_binaries_exist "$dir"; then
        TASK_DETAIL="agent-tracker binaries still missing after build"
        return 1
    fi
    if [[ "${SETUP_MODE:-ensure}" == "update" ]]; then
        TASK_RESULT_STATUS="UPDATED"
        TASK_DETAIL="agent-tracker rebuilt (update)"
    else
        TASK_RESULT_STATUS="CONFIGURED"
        TASK_DETAIL="agent-tracker built into $dir/bin"
    fi
    return 0
}

task_agent_tracker_verify() {
    if _agent_tracker_binaries_exist "$(_agent_tracker_dir)"; then
        return 0
    fi
    TASK_DETAIL="agent-tracker binary verification failed"
    return 1
}

task_register agent-tracker agent-tracker 1 "go,system" "Build vendored agent-tracker binaries when missing/stale" 1
