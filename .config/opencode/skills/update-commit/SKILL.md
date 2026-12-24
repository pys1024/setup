---
name: Update Commit
description: Use when asked to update or improve the HEAD commit message based on the actual changes, without changing commit content. Amend only and preserve Change-Id and other trailers.
---

# Update Commit

Update the message of the current `HEAD` commit according to its real changes.

## Rules

1. Read the current message and summary first:
   - `git log -1 --format=%B HEAD`
   - `git show --stat --summary --find-renames --format=medium HEAD`
2. If more than 7 files changed, or the current subject contains `update`,
   `fixchange`, `更新`, `修复`, or `调整`, inspect the diffs of every changed
   file before writing the new message.
3. Use a Chinese Conventional Commit subject (`feat:`, `fix:`, `build:`,
   `chore:`, `docs:`, `refactor:`, `test:`) that accurately summarizes the
   primary purpose.
4. Write a detailed Chinese body grouped by module or feature. Base every point
   on the real diff; never invent changes.
5. Preserve `Change-Id:` and any other trailers exactly. Do not add `Change-Id:`
   when the original commit has none.
6. Run `git status --short` (or `git status`) before amending. If the worktree or
   index has uncommitted changes, warn about the risk and do not include them.
   Prefer `git commit --amend --only` so commit content is untouched.
7. If `git rev-list --parents -n 1 HEAD` shows a merge commit, ask the user to
   confirm before amending.
8. Otherwise amend non-interactively:
   - do not open an editor;
   - do not create a new commit;
   - never modify files or commit content.
9. User-provided extra requirements take priority unless they conflict with the
   rules above.

## Report

After amending, report the final subject, briefly list the main body points,
and state whether `Change-Id` was preserved unchanged.
