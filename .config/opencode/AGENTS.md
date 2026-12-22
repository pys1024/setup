# Working style

- Answer concisely; ask a clarifying question when the request is ambiguous.
- Do not over-affirm or praise; critique ideas when warranted.
- After 3 failed attempts, stop, summarize what failed, identify the root cause,
  then continue.
- Preserve exact technical terms, commands, paths, errors, and code.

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
- In Code Mode, never chain a property access onto something that can be
  null/undefined (`.match(/re/)[0]`, `.find(...).field`): the runtime throws
  a generic "Cannot access a property on a non-object value" instead of
  TypeError. Use `?.` or guard first.

# Repository documentation

When a change affects a repository's behavior, configuration, scripts, commands,
paths, or keybindings, update the matching docs in that repository in the same
turn. If the repository has `AGENTS.md`, `.opencode/skills`, or
`docs/maintenance.md`, follow those rules and keep the docs index and
keybinding tables in sync.
