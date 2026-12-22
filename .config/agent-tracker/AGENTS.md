# Agent Tracker — agent notes

## Build workflow

After editing any code under `cmd/agent/`, run:

```bash
./install.sh
```

This rebuilds `bin/agent`, `bin/tracker-server`, `bin/tracker-client` and
`bin/tracker-mcp`. The tmux palette (Alt-S → Alt-R) execs `bin/agent palette`
fresh on each open via `display-popup -E`, so rebuilding `bin/agent` is
sufficient for UI changes to show — no service restart needed.

For `tracker-server` code changes, restart the user service:

```bash
systemctl --user restart agent-tracker-server
```
