#!/usr/bin/env bash
# Task registry and runner.
# shellcheck shell=bash

declare -ga TASK_IDS=()
declare -gA TASK_GROUP=()
declare -gA TASK_REQUIRED=()
declare -gA TASK_DEPS=()
declare -gA TASK_DESCRIPTION=()
declare -gA TASK_DEFAULT=()

task_register() {
    local id="$1" group="$2" required="$3" deps="$4" description="${5:-}" default="${6:-1}"
    if [[ -z "${TASK_GROUP[$id]+x}" ]]; then
        TASK_IDS+=("$id")
    fi
    TASK_GROUP["$id"]="$group"
    TASK_REQUIRED["$id"]="$required"
    TASK_DEPS["$id"]="$deps"
    TASK_DESCRIPTION["$id"]="$description"
    TASK_DEFAULT["$id"]="$default"
}

_task_token_matches() {
    local id="$1" token="$2"
    if [[ "$token" == tool:* ]]; then
        local tool="${token#tool:}"
        case "$tool" in
            lazygit|fzf) [[ "${TASK_GROUP[$id]}" == "cli" ]] ; return ;;
            ghostty) [[ "${TASK_GROUP[$id]}" == "desktop" ]] ; return ;;
        esac
        [[ "$id" == "$tool" || "$id" == "tool:$tool" || "${TASK_GROUP[$id]}" == "tool:$tool" ]]
        return
    fi
    [[ "${TASK_GROUP[$id]}" == "$token" || "$id" == "$token" ]]
}

_task_dep_ids() {
    local id="$1" dep id2
    local deps="${TASK_DEPS[$id]:-}"
    local -a dlist=()
    IFS=',' read -ra dlist <<< "$deps"
    for dep in "${dlist[@]}"; do
        dep="${dep// /}"
        [[ -n "$dep" ]] || continue
        for id2 in "${TASK_IDS[@]}"; do
            if _task_token_matches "$id2" "$dep"; then
                printf '%s\n' "$id2"
            fi
        done
    done
}

declare -gA _TASK_SELECTED=()
declare -gA _TASK_SKIPPED=()
declare -gA _TASK_OUTCOME=()
declare -ga _TASK_ORDERED=()
declare -gA _TASK_VISIT=()
_TASK_TOPO_RC=0
_TASK_TOPO_MSG=""

_task_topo_visit() {
    local id="$1"
    local state="${_TASK_VISIT[$id]:-0}"
    if [[ "$state" == "2" ]]; then
        return 0
    fi
    if [[ "$state" == "1" ]]; then
        _TASK_TOPO_RC=2
        _TASK_TOPO_MSG="dependency cycle involving task: $id"
        return 2
    fi
    _TASK_VISIT["$id"]=1
    local dep_id
    while IFS= read -r dep_id; do
        [[ -n "$dep_id" ]] || continue
        if [[ -n "${_TASK_SELECTED[$dep_id]+x}" ]]; then
            _task_topo_visit "$dep_id" || return 2
        fi
    done < <(_task_dep_ids "$id")
    _TASK_VISIT["$id"]=2
    _TASK_ORDERED+=("$id")
    return 0
}

_task_progress_record() {
    local id="$1" group="$2" status="$3" required="$4" detail="${5:-}"
    report_record "$id" "$group" "$status" "$required" "$detail"
    _setup_log_raw "TASK" "done id=$id group=$group status=$status required=$required detail=$detail"
    setup_progress_line "$status" "${SETUP_PROGRESS_INDEX:-0}" "${SETUP_PROGRESS_TOTAL:-0}" "$id" "$group" "$detail"
}

_task_timer_start() {
    [[ "${SETUP_QUIET:-0}" == "1" || "${SETUP_DRY_RUN:-0}" == "1" || "${SETUP_NO_TIMER:-0}" == "1" ]] && return 0
    [[ -t 1 ]] || return 0
    local parent="$$"
    if [[ "${SETUP_UI_ACTIVE:-0}" == "1" ]]; then
        (
            while kill -0 "$parent" 2>/dev/null; do
                sleep 1 || exit 0
                kill -0 "$parent" 2>/dev/null || exit 0
                setup_ui_tick
            done
        ) &
        SETUP_TIMER_PID=$!
        export SETUP_TIMER_PID
        return 0
    fi
    local interval="${SETUP_TIMER_INTERVAL:-15}"
    [[ "$interval" =~ ^[0-9]+$ && "$interval" -gt 0 ]] || interval=15
    (
        while kill -0 "$parent" 2>/dev/null; do
            sleep "$interval" || exit 0
            kill -0 "$parent" 2>/dev/null || exit 0
            _timer_elapsed="$(setup_elapsed_hms)"
            printf '%s[TIMER]%s %s[%s]%s elapsed %s, still running...\n' \
                "$(setup_color magenta)" "$(setup_color reset)" \
                "$(setup_color dim)" "$_timer_elapsed" "$(setup_color reset)" "$_timer_elapsed"
        done
    ) &
    SETUP_TIMER_PID=$!
    export SETUP_TIMER_PID
}

_task_timer_stop() {
    local pid="${SETUP_TIMER_PID:-}"
    if [[ -n "$pid" ]]; then
        kill "$pid" 2>/dev/null || true
        wait "$pid" 2>/dev/null || true
        SETUP_TIMER_PID=""
    fi
}

# task_run_selected: executes selected tasks; returns 0 on run (including failed
# tasks recorded in report), 2 on selection/dependency preflight error.
task_run_selected() {
    local token id id2 dep_id
    _TASK_SELECTED=()
    _TASK_SKIPPED=()
    _TASK_OUTCOME=()
    _TASK_ORDERED=()
    _TASK_VISIT=()

    local -a tokens=()
    if [[ -n "${SETUP_ONLY:-}" ]]; then
        IFS=',' read -ra tokens <<< "$SETUP_ONLY"
        for token in "${tokens[@]}"; do
            token="${token// /}"
            [[ -n "$token" ]] || continue
            local matched=0
            for id in "${TASK_IDS[@]}"; do
                if _task_token_matches "$id" "$token"; then
                    _TASK_SELECTED["$id"]=1
                    matched=1
                fi
            done
            if [[ "$matched" -eq 0 ]]; then
                setup_log_error "Unknown group or task: $token"
                return 2
            fi
        done
    else
        for id in "${TASK_IDS[@]}"; do
            if [[ "${TASK_DEFAULT[$id]:-1}" == "1" || "${SETUP_INCLUDE_OPTIONAL:-0}" == "1" ]]; then
                _TASK_SELECTED["$id"]=1
            fi
        done
    fi

    # Expand dependencies transitively unless --no-deps.
    if [[ "${SETUP_NO_DEPS:-0}" != "1" ]]; then
        local changed=1
        while [[ "$changed" -eq 1 ]]; do
            changed=0
            for id in "${TASK_IDS[@]}"; do
                [[ -n "${_TASK_SELECTED[$id]+x}" ]] || continue
                while IFS= read -r dep_id; do
                    [[ -n "$dep_id" ]] || continue
                    if [[ -z "${_TASK_SELECTED[$dep_id]+x}" ]]; then
                        _TASK_SELECTED["$dep_id"]=1
                        changed=1
                    fi
                done < <(_task_dep_ids "$id")
            done
        done
    fi

    # Mark skipped tasks from --skip.
    if [[ -n "${SETUP_SKIP:-}" ]]; then
        local -a stokens=()
        IFS=',' read -ra stokens <<< "$SETUP_SKIP"
        for token in "${stokens[@]}"; do
            token="${token// /}"
            [[ -n "$token" ]] || continue
            for id in "${TASK_IDS[@]}"; do
                if _task_token_matches "$id" "$token"; then
                    _TASK_SKIPPED["$id"]=1
                fi
            done
        done
    fi

    # A selected task may not depend on a skipped task (preflight error).
    for id in "${TASK_IDS[@]}"; do
        [[ -n "${_TASK_SELECTED[$id]+x}" ]] || continue
        [[ -z "${_TASK_SKIPPED[$id]+x}" ]] || continue
        while IFS= read -r dep_id; do
            [[ -n "$dep_id" ]] || continue
            if [[ -n "${_TASK_SKIPPED[$dep_id]+x}" ]]; then
                setup_log_error "Task '$id' depends on skipped task '$dep_id'"
                return 2
            fi
        done < <(_task_dep_ids "$id")
    done
    for id in "${TASK_IDS[@]}"; do
        [[ -n "${_TASK_SKIPPED[$id]+x}" ]] && unset "_TASK_SELECTED[$id]"
    done

    # Topologically order selected tasks (stable by TASK_IDS registration order).
    for id in "${TASK_IDS[@]}"; do
        [[ -n "${_TASK_SELECTED[$id]+x}" ]] || continue
        _task_topo_visit "$id" || {
            setup_log_error "${_TASK_TOPO_MSG:-dependency cycle}"
            return 2
        }
    done

    local required="" group="" status="" detail="" rc=0 fn_check="" fn_apply="" fn_verify=""
    local dep_status="" dep_missing="" dep_ids=""
    local total="${#_TASK_ORDERED[@]}" idx=0
    SETUP_PROGRESS_TOTAL="$total"
    SETUP_PROGRESS_INDEX=0
    export SETUP_PROGRESS_TOTAL SETUP_PROGRESS_INDEX
    _task_timer_start
    for id in "${_TASK_ORDERED[@]}"; do
        idx=$((idx + 1))
        SETUP_PROGRESS_INDEX="$idx"
        export SETUP_PROGRESS_INDEX
        SETUP_CURRENT_TASK="$id"
        export SETUP_CURRENT_TASK
        group="${TASK_GROUP[$id]:-}"
        required="${TASK_REQUIRED[$id]:-0}"
        dep_missing=""
        _setup_log_raw "TASK" "start id=$id group=$group required=$required deps=${TASK_DEPS[$id]:-} desc=${TASK_DESCRIPTION[$id]:-$group}"
        setup_progress_line "STEP" "$idx" "$total" "$id" "$group" "${TASK_DESCRIPTION[$id]:-$group}"

        # Check dependency presence/outcome for this task.
        while IFS= read -r dep_id; do
            [[ -n "$dep_id" ]] || continue
            if [[ -z "${_TASK_SELECTED[$dep_id]+x}" ]]; then
                dep_missing+="${dep_missing:+, }$dep_id(not-selected)"
                continue
            fi
            dep_status="${_TASK_OUTCOME[$dep_id]:-}"
            if [[ "${SETUP_DRY_RUN:-0}" == "1" ]]; then
                case "$dep_status" in
                    OK|INSTALLED|UPDATED|CONFIGURED|REPAIRED|MISSING|UPDATE_AVAILABLE) ;;
                    *) dep_missing+="${dep_missing:+, }$dep_id(${dep_status:-not-run})" ;;
                esac
            else
                case "$dep_status" in
                    OK|INSTALLED|UPDATED|CONFIGURED|REPAIRED) ;;
                    *) dep_missing+="${dep_missing:+, }$dep_id(${dep_status:-not-run})" ;;
                esac
            fi
        done < <(_task_dep_ids "$id")
        if [[ -n "$dep_missing" ]]; then
            _task_progress_record "$id" "$group" SKIPPED_DEP_MISSING "$required" "dependency not satisfied: $dep_missing"
            _TASK_OUTCOME["$id"]="SKIPPED_DEP_MISSING"
            continue
        fi

        local fn_id="${id//-/_}"
        fn_check="task_${fn_id}_check"
        if ! declare -F "$fn_check" >/dev/null 2>&1; then
            status="FAILED"
            [[ "$required" == "0" ]] && status="WARN"
            _task_progress_record "$id" "$group" "$status" "$required" "missing check function $fn_check"
            _TASK_OUTCOME["$id"]="$status"
            continue
        fi

        TASK_DETAIL=""
        TASK_RESULT_STATUS=""
        rc=0
        _setup_log_raw "TASK" "check $id -> $fn_check"
        "$fn_check" || rc=$?
        detail="${TASK_DETAIL:-}"

        if [[ "$rc" -eq 0 ]]; then
            status="OK"
            _task_progress_record "$id" "$group" "$status" "$required" "$detail"
            _TASK_OUTCOME["$id"]="$status"
            continue
        elif [[ "$rc" -eq 2 ]]; then
            status="SKIPPED_UNSUPPORTED"
            _task_progress_record "$id" "$group" "$status" "$required" "$detail"
            _TASK_OUTCOME["$id"]="$status"
            continue
        elif [[ "$rc" -eq 3 ]]; then
            status="NEEDS_USER_ACTION"
            _task_progress_record "$id" "$group" "$status" "$required" "$detail"
            _TASK_OUTCOME["$id"]="$status"
            continue
        elif [[ "$rc" -ne 1 && "$rc" -ne 4 ]]; then
            status="FAILED"
            [[ "$required" == "0" ]] && status="WARN"
            _task_progress_record "$id" "$group" "$status" "$required" "unexpected check status $rc${detail:+: $detail}"
            _TASK_OUTCOME["$id"]="$status"
            continue
        fi

        # rc == 1 (missing) or 4 (update available)
        local plan_status
        if [[ "$rc" -eq 1 ]]; then
            plan_status="MISSING"
        else
            plan_status="UPDATE_AVAILABLE"
        fi
        if [[ "${SETUP_DRY_RUN:-0}" == "1" ]]; then
            if [[ "$rc" -eq 4 && "${SETUP_MODE:-ensure}" != "update" && "${SETUP_CHECK_ONLY:-0}" != "1" ]]; then
                plan_status="OK"
            fi
            _task_progress_record "$id" "$group" "$plan_status" "$required" "$detail"
            _TASK_OUTCOME["$id"]="$plan_status"
            continue
        fi
        if [[ "$rc" -eq 4 && "${SETUP_MODE:-ensure}" != "update" ]]; then
            _task_progress_record "$id" "$group" "OK" "$required" "$detail"
            _TASK_OUTCOME["$id"]="OK"
            continue
        fi

        fn_apply="task_${fn_id}_apply"
        if ! declare -F "$fn_apply" >/dev/null 2>&1; then
            status="FAILED"
            [[ "$required" == "0" ]] && status="WARN"
            _task_progress_record "$id" "$group" "$status" "$required" "missing apply function $fn_apply"
            _TASK_OUTCOME["$id"]="$status"
            continue
        fi

        TASK_DETAIL=""
        TASK_RESULT_STATUS=""
        rc=0
        _setup_log_raw "TASK" "apply $id -> $fn_apply"
        "$fn_apply" || rc=$?
        local apply_detail="${TASK_DETAIL:-}"
        if [[ "$rc" -eq 3 ]]; then
            _task_progress_record "$id" "$group" "NEEDS_USER_ACTION" "$required" "$apply_detail"
            _TASK_OUTCOME["$id"]="NEEDS_USER_ACTION"
            continue
        elif [[ "$rc" -ne 0 ]]; then
            status="FAILED"
            [[ "$required" == "0" ]] && status="WARN"
            _task_progress_record "$id" "$group" "$status" "$required" "apply failed: ${apply_detail:-exit $rc}"
            _TASK_OUTCOME["$id"]="$status"
            continue
        fi

        fn_verify="task_${fn_id}_verify"
        local verify_rc=0
        if declare -F "$fn_verify" >/dev/null 2>&1; then
            _setup_log_raw "TASK" "verify $id -> $fn_verify"
            "$fn_verify" || verify_rc=$?
        else
            TASK_DETAIL=""
            _setup_log_raw "TASK" "verify $id -> $fn_check"
            "$fn_check" || verify_rc=$?
        fi
        if [[ "$verify_rc" -ne 0 ]]; then
            status="FAILED"
            [[ "$required" == "0" ]] && status="WARN"
            _task_progress_record "$id" "$group" "$status" "$required" "verification failed${TASK_DETAIL:+: $TASK_DETAIL}"
            _TASK_OUTCOME["$id"]="$status"
            continue
        fi

        status="${TASK_RESULT_STATUS:-}"
        if [[ -z "$status" ]]; then
            if [[ "$plan_status" == "UPDATE_AVAILABLE" ]]; then
                status="UPDATED"
            else
                status="INSTALLED"
            fi
        fi
        _task_progress_record "$id" "$group" "$status" "$required" "${TASK_DETAIL:-$apply_detail}"
        _TASK_OUTCOME["$id"]="$status"
    done
    _task_timer_stop
    SETUP_CURRENT_TASK=""
    export SETUP_CURRENT_TASK
    _setup_log_raw "TASK" "all tasks finished total=$total elapsed=$(setup_elapsed_hms)"
    setup_progress_line "DONE" "$total" "$total" "all-tasks" "complete" "completed in $(setup_elapsed_hms)"
    return 0
}
