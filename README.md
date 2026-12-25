# setup

Linux development environment provisioning: dotfiles, shell/tmux/editor configs,
mirrors, proxy chain, language toolchains, CLI tools, and agent tooling
(OpenCode / Codex / agent-tracker).

## Install

```bash
git clone <this-repo> ~/setup
cd ~/setup
./setup.sh --check      # read-only environment status report, writes nothing
./setup.sh              # ensure: skip satisfied, install missing
./setup.sh --update     # upgrade managed tools/packages/toolchains
./setup.sh --dry-run    # plan/report only, writes nothing
./setup.sh --only system,node,rust
./setup.sh --include-optional
```

All options support short and long forms (for example `-c/--check`, `-u/--update`,
`-d/--dry-run`, `-o/--only`, `-s/--skip`; see `./setup.sh -h`). `setup.sh` is an
idempotent provisioning entry point for Ubuntu 18.04/20.04/22.04/24.04/26.04 and WSL Ubuntu:

- groups/tasks with dependency-aware `--only/--skip`, default vs optional groups;
- apt base/system packages via `aptitude`; CLI tools prefer Linuxbrew (no duplicate
  apt/brew ownership); Node via nvm, Rust via rustup, Go >=1.25.1, Python, OpenJDK;
- domestic mirrors: apt/pip/npm/cargo/rustup/Homebrew/Go (`--mirror cn|official|keep|auto`);
- proxy chain: Clash Verge Rev + proxychains4 + privoxy on Ubuntu desktop; WSL uses
  Windows host Clash and only configures privoxy/proxychains4;
- `--check/--status` read-only status report, `--dry-run` plan; backups, colored console +
  human-readable text report and detailed log (with command output) under
  `~/.local/state/setup/`; optional explicit `--report-json <path>` export;
  exit code 3 waits for user action (secrets/GUI/manual steps) and reruns automatically;
- dotfiles symlinks + local generated configs (`~/.config/setup/env.sh`, secrets.env);
- builds `agent-tracker` when stale and enables its systemd user service when available.

Requirements: Ubuntu (or WSL Ubuntu), bash, curl, git, sudo; systemd optional.
Full inventory: [`docs/environment-inventory.md`](docs/environment-inventory.md).
Design/decisions: [`docs/provisioning-design-2026-12-23.md`](docs/provisioning-design-2026-12-23.md).

## Repository layout

```text
setup/
├── setup.sh                    # thin provisioning entry point
├── provision/                  # lib/tasks/manifests/templates
├── tests/provision/            # unit tests + Docker matrix script
├── .bashrc .bash_alias .bash_func
├── .tmux.conf                  # tmux config
├── tmux/
│   ├── scripts/                # session/layout/clipboard/agent scripts
│   └── tmux-status/            # status bar + task icons
├── .config/
│   ├── agent-tracker/          # vendored Go tracker (Linux patched)
│   ├── opencode/               # OpenCode config + agent-tracker plugin
│   ├── ghostty/                # Ghostty terminal
│   ├── zsh/ fish/ ranger/ yazi/ neofetch/
│   ├── starship.toml
│   └── systemd/user/           # agent-tracker-server.service
├── .codex/                     # Codex config, AGENTS.md, notify.py
├── docs/                       # design/ops docs
├── nerdfont/ source-code-pro/  # bundled fonts
└── taplo.toml
```

Local secrets are not tracked: `.codex/auth.json`,
`.config/opencode/service.json`, `.npmrc`, `*.key` are ignored.

## Agent tooling

### agent-tracker

- Source: `.config/agent-tracker/` (symlinked to `~/.config/agent-tracker`).
- Service: `systemctl --user status agent-tracker-server`.
- Socket: `$XDG_RUNTIME_DIR/agent-tracker.sock`.
- Codex: `[mcp_servers.tracker]` in `.codex/config.toml`; `notify.py` marks a
  turn complete.
- OpenCode: `.config/opencode/plugins/agent-tracker/{server,tui}.ts` maps
  execution events to tracker tasks and writes pane registration under
  `~/.local/state/op/ses_*`.
- Notifications: Linux `notify-send`; WSL falls back through
  `notify-send-wsl` / `wsl-notify-send.exe` / PowerShell toast / tmux.

See `docs/config-comparison-2026-12-03.md` for the `.config` vs `setup` diff and
review decisions.

### tmux

Prefix: `C-x` (setup-specific; `.config` uses `C-s`).

| Key | Action |
|---|---|
| `M-s` / `M-r` / `M-t` | agent palette / Goals / Todos |
| `M-m` / `M-M` | jump to latest notified pane / last origin |
| `M-w` / `M-/` | watch pane / scratch terminal |
| `M-v` | copy-mode scroll up |
| `M-n` / `M-p` | next / previous window |
| `M-h` / `M-l` / `M-j` / `M-k` | resize pane |
| `C-y` | paste system clipboard |
| `M-1..9` | select pane 1..9 |
| `M-!..(` | select window 1..9 |
| `M-N` / `M-P` | next / previous client |
| `M-o` | new window |
| `C-x` + `u` / `z` | toggle unread / zoom pane |
| `C-x` + `P` | toggle tracker notifications |

Status bar includes agent task icons; hooks acknowledge on focus and prune
orphans on pane exit / tmux server restart.

## Docs

文档中心：[`docs/README.md`](./docs/README.md)

文档维护规则见 [`docs/maintenance.md`](./docs/maintenance.md)；仓库级规则见
[`AGENTS.md`](./AGENTS.md)，OpenCode 项目 skill 见
[`.opencode/skills/setup-docs/SKILL.md`](./.opencode/skills/setup-docs/SKILL.md)。

- [Agent 快速开发/扩展指南](./docs/development.md)
- [架构与原理](./docs/architecture.md)
- [安装与部署](./docs/installation.md)
- [环境支持总清单（Inventory）](./docs/environment-inventory.md)
- [Provisioning 设计（已确认）](./docs/provisioning-design-2026-12-23.md)
- [Provisioning 实现计划](./docs/superpowers/plans/2026-12-23-linux-provisioning.md)
- [Shell（bash/zsh/fish）](./docs/shell.md)
- [tmux](./docs/tmux.md)
- [快捷键总表](./docs/keybindings.md)
- [agent-tracker](./docs/agent-tracker.md)
- [OpenCode](./docs/opencode.md)
- [Codex](./docs/codex.md)
- [工具与配置](./docs/tools.md)
- [故障排查](./docs/troubleshooting.md)
- [文档维护规则](./docs/maintenance.md)
- [历史：配置对比与决策](./docs/config-comparison-2026-12-03.md)
- [OpenCode 内存管理](./docs/opencode-memory-management.md)
