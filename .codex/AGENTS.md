# Agent tracker

Before starting substantive work, call the MCP tool `tracker_mark_start_working`
exactly once with:

- `summary`: a short description of the planned work
- `tmux_id`: `session_id::window_id::pane_id`

The tracker server records the task for the current tmux pane. When the turn
finishes, the Codex notify hook marks it complete.

# Working style

- Answer concisely; ask a clarifying question when the request is ambiguous.
- Do not over-affirm or praise; critique ideas when warranted.
- After 3 failed attempts, stop, summarize what failed, identify the root cause,
  then continue.
- When offering options, number them and keep them compact.

# Coding rules

- Do not add comments that describe the change just made (removed, legacy,
  cleanup, hotfix, temporary workaround, flag removed). Only comment genuinely
  non-obvious persistent logic or external invariants, max 2 lines.
- Put change rationale in the plan or final message, not in code.
- When refactoring, remove deprecated or unused code; do not leave legacy code.
- Keep diffs minimal and scoped; do not add files or utilities unless required.
- Prefer existing mechanisms; remove dead code, unused imports, debug prints,
  and extra blank lines.
- Do not leave temporary scaffolding; revert anything not needed.
- Use `jq` for JSON, `yq` for YAML/XML, and `python3` for Python.

# Repository documentation

When a change affects a repository's behavior, configuration, scripts, commands,
paths, or keybindings, update the matching docs in that repository in the same
turn. If the repository has `AGENTS.md`, `.opencode/skills`, or
`docs/maintenance.md`, follow those rules and keep the docs index and
keybinding tables in sync.
