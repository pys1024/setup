#!/usr/bin/env bash
# Global agent skills managed from provision/manifests/skills.tsv.
# shellcheck shell=bash

_skills_manifest_path() {
    printf '%s' "${SETUP_SKILLS_MANIFEST:-$SETUP_REPO_ROOT/provision/manifests/skills.tsv}"
}

_skills_repo_root() {
    printf '%s' "${SETUP_SKILLS_REPO_ROOT:-$SETUP_REPO_ROOT}"
}

_skills_scope_target_root() {
    case "$1" in
        opencode) printf '%s' "$HOME/.config/opencode/skills" ;;
        *) return 1 ;;
    esac
}

_skills_source_abs() {
    local rel="$1" repo
    repo="$(_skills_repo_root)"
    if [[ "$rel" == /* ]]; then
        printf '%s' "$rel"
    else
        printf '%s/%s' "$repo" "$rel"
    fi
}

_skills_valid_id() {
    [[ "$1" =~ ^[a-z0-9]+(-[a-z0-9]+)*$ ]]
}

_skills_skill_file_valid() {
    local file="$1" fm
    [[ -r "$file" ]] || return 1
    fm="$(awk 'NR==1 && $0=="---"{inside=1; next} inside && $0=="---"{exit} inside{print}' "$file" 2>/dev/null)"
    printf '%s\n' "$fm" | grep -Eq '^name:[[:space:]]*[^[:space:]]' || return 1
    printf '%s\n' "$fm" | grep -Eq '^description:[[:space:]]*[^[:space:]]' || return 1
    return 0
}

_skills_realpath() {
    local path="$1"
    if command_exists realpath; then
        realpath -m "$path" 2>/dev/null && return 0
    fi
    if command_exists readlink; then
        readlink -f "$path" 2>/dev/null && return 0
    fi
    if [[ -d "$path" ]]; then
        (cd "$path" 2>/dev/null && pwd -P)
        return $?
    fi
    printf '%s' "$path"
}

_skills_installed() {
    local source_abs="$1" target_abs="$2"
    local target_file="$target_abs/SKILL.md" source_file="$source_abs/SKILL.md"
    _skills_skill_file_valid "$target_file" || return 1
    if [[ "$(_skills_realpath "$source_abs")" == "$(_skills_realpath "$target_abs")" ]]; then
        return 0
    fi
    cmp -s "$source_file" "$target_file" 2>/dev/null
}

_skills_install_one() {
    local source_abs="$1" target_abs="$2"
    if _skills_installed "$source_abs" "$target_abs"; then
        return 1
    fi
    if [[ "${SETUP_DRY_RUN:-0}" == "1" ]]; then
        return 0
    fi
    setup_log_action "install global skill $target_abs -> $source_abs"
    if [[ -e "$target_abs" || -L "$target_abs" ]]; then
        backup_path "$target_abs" || return 2
        rm -rf "$target_abs" || return 2
    fi
    mkdir -p "$(dirname "$target_abs")" || return 2
    ln -s "$source_abs" "$target_abs" || return 2
    return 0
}

_skills_each_row() {
    local manifest id scope source default required description
    manifest="$(_skills_manifest_path)"
    [[ -r "$manifest" ]] || { printf 'manifest missing: %s\n' "$manifest" >&2; return 1; }
    while IFS=$'\t' read -r id scope source default required description; do
        [[ -z "$id" || "$id" == \#* ]] && continue
        printf '%s\t%s\t%s\t%s\t%s\t%s\n' \
            "$id" "${scope:-opencode}" "${source:-.config/opencode/skills/$id}" \
            "${default:-1}" "${required:-1}" "${description:-}"
    done < "$manifest"
}

task_skills_check() {
    local id scope source default required description count=0
    local source_abs target_root target_abs manifest
    local -a invalid=() missing=()
    manifest="$(_skills_manifest_path)"
    if [[ ! -r "$manifest" ]]; then
        TASK_DETAIL="skills manifest missing: $manifest"
        return 1
    fi
    while IFS=$'\t' read -r id scope source default required description; do
        count=$((count + 1))
        if ! _skills_valid_id "$id"; then
            invalid+=("$id(bad-id)")
            report_add_tool "skill:$id" "-" "failed" "-" "repo"
            continue
        fi
        if ! target_root="$(_skills_scope_target_root "$scope")"; then
            invalid+=("$id(bad-scope:$scope)")
            report_add_tool "skill:$id" "-" "failed" "-" "repo"
            continue
        fi
        source_abs="$(_skills_source_abs "$source")"
        target_abs="$target_root/$id"
        if ! _skills_skill_file_valid "$source_abs/SKILL.md"; then
            invalid+=("$id(source-invalid)")
            report_add_tool "skill:$id" "-" "failed" "$source_abs" "repo"
            continue
        fi
        if _skills_installed "$source_abs" "$target_abs"; then
            report_add_tool "skill:$id" "global" "ready" "$target_abs/SKILL.md" "repo"
        else
            missing+=("$id")
            report_add_tool "skill:$id" "-" "missing" "$target_abs/SKILL.md" "repo"
        fi
    done < <(_skills_each_row)

    if [[ "$count" -eq 0 ]]; then
        TASK_DETAIL="skills manifest has no entries"
        return 1
    fi
    if [[ "${#invalid[@]}" -gt 0 || "${#missing[@]}" -gt 0 ]]; then
        local msg=""
        [[ "${#missing[@]}" -gt 0 ]] && msg+="missing global skills: ${missing[*]}; "
        [[ "${#invalid[@]}" -gt 0 ]] && msg+="invalid skills: ${invalid[*]}; "
        TASK_DETAIL="${msg%; }"
        return 1
    fi
    TASK_DETAIL="global skills ready: $(_skills_each_row | cut -f1 | tr '\n' ' ' | sed 's/ $//')"
    return 0
}

task_skills_apply() {
    local id scope source default required description changed=0 count=0 rc=0 manifest
    local source_abs target_root target_abs
    local -a failed=()
    manifest="$(_skills_manifest_path)"
    if [[ ! -r "$manifest" ]]; then
        TASK_DETAIL="skills manifest missing: $manifest"
        return 1
    fi
    while IFS=$'\t' read -r id scope source default required description; do
        count=$((count + 1))
        if ! _skills_valid_id "$id"; then failed+=("$id(bad-id)"); continue; fi
        if ! target_root="$(_skills_scope_target_root "$scope")"; then failed+=("$id(bad-scope)"); continue; fi
        source_abs="$(_skills_source_abs "$source")"
        target_abs="$target_root/$id"
        if ! _skills_skill_file_valid "$source_abs/SKILL.md"; then
            failed+=("$id(source-invalid)")
            report_add_tool "skill:$id" "-" "failed" "$source_abs" "repo"
            continue
        fi
        rc=0
        _skills_install_one "$source_abs" "$target_abs" || rc=$?
        if [[ "$rc" -eq 0 ]]; then
            changed=1
            report_add_tool "skill:$id" "global" "ready" "$target_abs/SKILL.md" "repo"
        elif [[ "$rc" -eq 1 ]]; then
            report_add_tool "skill:$id" "global" "ready" "$target_abs/SKILL.md" "repo"
        else
            failed+=("$id(install-failed)")
            report_add_tool "skill:$id" "-" "failed" "$target_abs" "repo"
        fi
    done < <(_skills_each_row)

    if [[ "$count" -eq 0 ]]; then
        TASK_DETAIL="skills manifest has no entries"
        return 1
    fi
    if [[ "${#failed[@]}" -gt 0 ]]; then
        TASK_DETAIL="failed to install global skills: ${failed[*]}"
        return 1
    fi
    if [[ "$changed" -eq 1 ]]; then
        TASK_RESULT_STATUS="CONFIGURED"
        TASK_DETAIL="global skills installed/updated"
    else
        TASK_RESULT_STATUS="OK"
        TASK_DETAIL="global skills already installed"
    fi
    return 0
}

task_skills_verify() {
    local rc=0
    task_skills_check || rc=$?
    [[ "$rc" -eq 0 ]]
}

task_register skills skills 1 "dotfiles" "Install/verify global OpenCode skills from manifest" 1
