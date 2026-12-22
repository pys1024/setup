# setup

Linux development environment setup: dotfiles, shell/tmux/editor configs, and
agent tooling (OpenCode / Codex / agent-tracker).

## Install

```bash
git clone <this-repo> ~/setup
cd ~/setup
./setup.sh
```

`setup.sh` is idempotent:

- backs up existing targets to `bak_<timestamp>/`;
- symlinks dotfiles into `$HOME` and `.config/*` into `~/.config`;
- installs Nerd Fonts, Homebrew (if missing), Rust CLI tools, fzf, lazygit;
- builds `agent-tracker` and enables its systemd user service;
- links the Codex MCP/notify/AGENTS files.

Requirements: Linux, bash, git, curl, tmux, Go (for agent-tracker), and a
working Go module proxy (`https://goproxy.cn,direct` is used by default for
`agent-tracker`).

## Repository layout

```text
setup/
├── setup.sh                    # install / symlink entry point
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

- [架构与原理](./docs/architecture.md)
- [安装与部署](./docs/installation.md)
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
