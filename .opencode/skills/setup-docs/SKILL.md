---
name: Setup Docs Maintenance
description: Use when changing this repository's configs, scripts, features, commands, paths, or keybindings. Update the matching docs under docs/ and keep docs/README.md and docs/keybindings.md in sync.
---

# Setup Docs Maintenance

Read `docs/development.md` and `docs/maintenance.md` first. The repository rule is:
**documentation is part of every change and must be updated in the same turn**.

## Workflow

1. For implementation/extensions (new skill/tool/task/dotfile), follow
   `docs/development.md`; identify the change area and map it to docs using the
   table in `docs/maintenance.md` (also in root `AGENTS.md`).
2. Read the target docs page(s) before editing.
3. Update the docs to describe the current behavior, including:
   - what the feature/tool does and its principle;
   - how to use it (commands/paths);
   - shortcuts if applicable;
   - caveats/known limitations.
4. If a keybinding changed, update `docs/keybindings.md` and the owning page.
5. If a doc was added or removed, update `docs/README.md`.
6. Remove stale/contradictory statements; do not merely append a changelog line.
7. Verify commands, paths, and links; never include real secrets.
8. In the final response, list the docs you updated.

## Special notes

- `docs/config-comparison-2026-12-03.md` is a historical decision record; do
  not rewrite its history. Add a new dated doc for a new comparison.
- `agent-tracker` is Linux-patched in this repo; do not describe it as plain
  upstream.
- tmux prefix is `C-x`; do not copy upstream `.config` keybindings into docs.
- Check `docs/installation.md` when adding/removing a `setup .xxx` line.
