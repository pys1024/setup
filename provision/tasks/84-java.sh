#!/usr/bin/env bash
# OpenJDK JDK via apt/aptitude with candidate fallback.
# shellcheck shell=bash

_java_candidates() {
    if [[ -n "${SETUP_JAVA_PACKAGES:-}" ]]; then
        tr ' ' '\n' <<< "$SETUP_JAVA_PACKAGES"
        return 0
    fi
    printf '%s\n' openjdk-21-jdk openjdk-17-jdk openjdk-11-jdk openjdk-8-jdk
}

_java_installed_candidate() {
    local pkg
    while IFS= read -r pkg; do
        [[ -n "$pkg" ]] || continue
        if dpkg_pkg_installed "$pkg"; then
            printf '%s' "$pkg"
            return 0
        fi
    done < <(_java_candidates)
    return 1
}

_java_select_package() {
    local pkg
    while IFS= read -r pkg; do
        [[ -n "$pkg" ]] || continue
        if command_exists apt-cache && apt-cache show "$pkg" >/dev/null 2>&1; then
            printf '%s' "$pkg"
            return 0
        fi
    done < <(_java_candidates)
    return 1
}

task_java_check() {
    if command_exists java && command_exists javac; then
        local installed=""
        installed="$(_java_installed_candidate 2>/dev/null || true)"
        if [[ -n "$installed" ]]; then
            TASK_DETAIL="JDK ready: $installed"
        else
            TASK_DETAIL="JDK ready (existing external java/javac)"
        fi
        return 0
    fi
    TASK_DETAIL="java/javac missing"
    return 1
}

task_java_apply() {
    if command_exists java && command_exists javac; then
        TASK_RESULT_STATUS="OK"
        TASK_DETAIL="JDK already available"
        return 0
    fi
    local pkg
    pkg="$(_java_select_package 2>/dev/null || true)"
    if [[ -z "$pkg" ]]; then
        TASK_DETAIL="no available OpenJDK package found (tried: $(_java_candidates | tr '\n' ' '))"
        return 1
    fi
    aptitude_install_missing "$pkg" || {
        TASK_DETAIL="aptitude install $pkg failed"
        return 1
    }
    if ! command_exists java || ! command_exists javac; then
        TASK_DETAIL="java/javac still missing after installing $pkg"
        return 1
    fi
    TASK_RESULT_STATUS="CONFIGURED"
    TASK_DETAIL="installed JDK package: $pkg"
    return 0
}

task_java_verify() {
    if command_exists java && command_exists javac; then
        return 0
    fi
    TASK_DETAIL="java/javac verification failed"
    return 1
}

task_register java java 1 "system,mirrors" "Install OpenJDK JDK (auto 21 -> 17 -> 11 -> 8 fallback)" 1
