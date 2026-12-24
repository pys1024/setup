# setup repository — agent instructions

## Documentation is part of every change (MANDATORY)

Any change to functionality, configuration, scripts, commands, paths, defaults,
dependencies, integrations, or keybindings MUST update the matching docs under
`docs/` **in the same turn**. A change that leaves docs stale is incomplete.

Before editing, read `docs/maintenance.md` and the relevant docs page(s) from
the map below.

### Docs map

| Change area | Update these docs |
|---|---|
| Install/symlink/service behavior, `setup.sh`, provisioning | `docs/installation.md`、`docs/environment-inventory.md` |
| Extending the repository (new tool/skill/task/dotfile/config, agent quick start) | `docs/development.md` plus the owning feature page below |
| Overall design, data flow, security model | `docs/architecture.md` |
| Bash/zsh/fish aliases, functions, prompt, git, fzf | `docs/shell.md` |
| tmux config, scripts, hooks, status bar, session manager | `docs/tmux.md` and `docs/keybindings.md` |
| agent-tracker server/CLI/MCP/palette/goals/todos/notifications | `docs/agent-tracker.md`、`docs/goals-todos.md` |
| OpenCode config, plugins, agents/commands, global skills, notifier | `docs/opencode.md` |
| Codex config, MCP, notify, AGENTS | `docs/codex.md` |
| Ghostty, Yazi, Ranger, Fastfetch, Starship, Lazygit, fonts, Sublime, mirrors | `docs/tools.md` |
| Any keybinding or shortcut | `docs/keybindings.md` plus the owning page |
| Common failures and diagnostics | `docs/troubleshooting.md` |
| Docs structure and maintenance rules | `docs/maintenance.md` |
| Historical comparison / decisions | Keep dated docs (e.g. `docs/config-comparison-2026-12-03.md`) intact; add a new dated doc for new comparisons |
| OpenCode memory diagnostics | `docs/opencode-memory-management.md` |

### Required workflow

1. Read `docs/development.md`, `docs/maintenance.md`, and the existing page(s) you are about to change.
2. Update the docs to describe the **new current state** (not just a changelog).
3. If adding/removing a doc, update `docs/README.md`.
4. If a keybinding changed, update `docs/keybindings.md` and the owning page.
5. If a new script/config/tool is added, document its purpose, usage, files, and
   any caveats; if it is not wired/enabled, say so explicitly.
6. Remove or correct stale statements; do not leave contradictions.
7. Verify commands/paths and internal links. Do not put secrets in docs.
8. In the final response, list which docs were updated.

The project skill `.opencode/skills/setup-docs/SKILL.md` implements this
workflow for OpenCode agents.

## Repository-specific conventions

- **Symlink model**: `setup.sh` symlinks files from this repo into `$HOME`,
  `~/.config`, and `~/.codex`. New deployable files must be added to
  `setup.sh` and documented in `docs/installation.md`.
- **Secrets are local only**: `.codex/auth.json`,
  `.config/opencode/service.json`, `.npmrc`, `*.key`, `*.pem`, `*.token`,
  `.env*` (except `.env.example`) are ignored. Never commit or document real
  secret values.
- **agent-tracker is vendored and Linux-patched**: do not overwrite
  `.config/agent-tracker/` with upstream `.config` without preserving the Linux
  fixes (task keys, `-quiet`, `clear_tasks`, dead-pane delete, WSL
  notifications, prune/reset). See `docs/agent-tracker.md`.
- **tmux**: the prefix is `C-x`; current keybindings are documented in
  `docs/keybindings.md`. Do not document upstream `.config` keys as if they
  were active here.
- **Shell**: the login shell is bash; zsh/fish configs are optional alternatives.
- **Docs language**: Chinese descriptions with exact English technical terms,
  paths, and commands. Script output and comments are English.
- **Do not overwrite unrelated local/uncommitted work** in this repo (there are
  user-local files and untracked work).
