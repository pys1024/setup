#!/usr/bin/env bash
# System Python/pip/venv via apt; pip mirror handled by mirrors task.
# shellcheck shell=bash

task_python_check() {
    if ! command_exists python3 || ! command_exists pip3; then
        TASK_DETAIL="python3 or pip3 is missing"
        return 1
    fi
    TASK_DETAIL="python3/pip3 available (venv/system packages managed via apt)"
    return 0
}

task_python_apply() {
    if command_exists python3 && command_exists pip3; then
        TASK_RESULT_STATUS="OK"
        TASK_DETAIL="python3/pip3 already available"
        return 0
    fi
    aptitude_install_missing python3 python3-pip python3-venv python3-dev || {
        TASK_DETAIL="aptitude install python packages failed"
        return 1
    }
    if ! command_exists python3 || ! command_exists pip3; then
        TASK_DETAIL="python3/pip3 still missing after apt install"
        return 1
    fi
    TASK_RESULT_STATUS="CONFIGURED"
    TASK_DETAIL="python3/pip3/venv installed via apt"
    return 0
}

task_python_verify() {
    if command_exists python3 && command_exists pip3; then
        return 0
    fi
    TASK_DETAIL="python3/pip3 verification failed"
    return 1
}

task_register python python 1 "system,mirrors" "Verify system Python/pip/venv (apt managed)" 1
