# 安装与部署

## 1. 前置条件

- Linux（当前环境 Ubuntu；GNOME/Wayland）；
- `bash`、`git`、`curl`、`tmux`；
- Go（用于构建 agent-tracker；`setup.sh` 缺少 Go 时跳过构建）；
- systemd user（用于 agent-tracker-server；非 systemd 环境可手动运行）；
- 可选：Homebrew（`setup.sh` 会在缺失时安装）、`fzf`、`lazygit`、`ghostty`；
- OpenCode / Codex 本体需另行安装；`setup.sh` 只部署配置/插件/服务。

## 2. `./setup.sh` 做了什么

执行：

```bash
cd ~/setup
./setup.sh
```

流程（按脚本顺序）：

1. **手动工具模式**：如果第一个参数是 `lazygit`、`fzf`、`ghostty`，只安装对应工具并退出。
2. `setup .setup $cdir`：`~/.setup -> 仓库根目录`。
3. 软链 dotfiles / `.config` / `.codex` 配置（见下表）。
4. 若存在 `go`：进入 `.config/agent-tracker` 执行 `./install.sh`，构建四个二进制。
5. 若二进制存在且 `systemctl --user` 可用：
   - `systemctl --user daemon-reload`
   - `systemctl --user enable --now agent-tracker-server.service`
6. 安装 Nerd Font：`nerdfont/install.sh`。
7. 若缺少 `brew`：运行 Homebrew 官方安装脚本。
8. 安装/检查 Rust 工具（cargo install）：bat、eza、ripgrep、fd-find、du-dust、
   bottom、git-delta、watchexec-cli、hyperfine、starship、tealdeer、hexyl、
   zoxide、tree-sitter-cli、jaq、procs、just、cargo-edit、cargo-watch。
9. 若缺 `fzf`/`lazygit` 且存在 brew：`brew install`。
10. 完成。脚本是幂等的：已指向正确目标的软链会保留。

备份：已有非软链文件/指向不同目标的软链会移动到
`bak_<YYYYmmddHHMMSS>/`。

## 3. 软链清单

| 仓库源 | 目标 |
|---|---|
| 仓库根 | `~/.setup` |
| `.bashrc` | `~/.bashrc` |
| `.npmrc` | `~/.npmrc`（本地密钥，忽略；可能产生悬空软链直到本地创建） |
| `.bash_alias` | `~/.bash_alias` |
| `.bash_func` | `~/.bash_func` |
| `.inputrc` | `~/.inputrc` |
| `.vimrc` | `~/.vimrc` |
| `.fzfrc` | `~/.fzfrc` |
| `.gitconfig` | `~/.gitconfig` |
| `.gitprompt` | `~/.gitprompt` |
| `.tmux.conf` | `~/.tmux.conf` |
| `tmux.sh` | `~/tmux.sh` |
| `.cargo/config.toml` | `~/.cargo/config.toml` |
| `.codex/config.toml` | `~/.codex/config.toml` |
| `.codex/auth.json` | `~/.codex/auth.json`（本地密钥，忽略；悬空直到本地创建） |
| `.codex/AGENTS.md` | `~/.codex/AGENTS.md` |
| `.codex/notify.py` | `~/.codex/notify.py` |
| `.config/pip` | `~/.config/pip` |
| `.config/opencode` | `~/.config/opencode` |
| `.config/agent-tracker` | `~/.config/agent-tracker` |
| `.config/systemd/user/agent-tracker-server.service` | `~/.config/systemd/user/agent-tracker-server.service` |
| `.config/ghostty` | `~/.config/ghostty` |
| `.config/lazygit` | `~/.config/lazygit` |
| `.config/zsh` | `~/.config/zsh` |
| `.config/fish` | `~/.config/fish` |
| `.config/ranger` | `~/.config/ranger` |
| `.config/neofetch` | `~/.config/neofetch` |
| `.config/yazi` | `~/.config/yazi` |
| `.config/starship.toml` | `~/.config/starship.toml` |
| `.config/starship-tmux.toml` | `~/.config/starship-tmux.toml` |

未软链：

- `docs/`、`taplo.toml`、`.opencode/skills/`（仓库内使用）；
- `tmux/scripts`、`tmux/tmux-status`（通过 `~/.setup/tmux/...` 调用）；
- `tmux/.tmux.conf`（遗留副本，未使用）。

## 4. 手动安装工具

```bash
./setup.sh lazygit   # 下载最新 release 二进制安装到 ~/.local/bin
./setup.sh fzf       # 克隆 ~/.fzf 并运行安装脚本
./setup.sh ghostty   # 通过 mkasberg/ghostty-ubuntu 安装脚本
```

其他工具/字体：

```bash
./nerdfont/install.sh        # 安装到 ~/.fonts（当前用户）
./nerdfont/install.sh -a     # 安装到 /usr/share/fonts/nerdfont（需要 sudo）
./source-code-pro/install.sh # 安装 Source Code Pro 到 ~/.fonts
```

tmux right-status 的可选组件：

```bash
brew install rainbarf        # rainbarf / rainbarf+work 模式需要
# byobu 提供 byobu-status，当前机器已安装；其他机器按发行版安装
```

`brew.sh` 是 Homebrew 中国镜像安装辅助脚本（非 `setup.sh` 必需）。

## 5. agent-tracker 构建与服务

构建：

```bash
cd ~/.config/agent-tracker
./install.sh
# 产物：bin/tracker-server, bin/tracker-client, bin/tracker-mcp, bin/agent
```

服务：

```bash
systemctl --user status agent-tracker-server.service
systemctl --user restart agent-tracker-server.service
systemctl --user enable --now agent-tracker-server.service
journalctl --user -u agent-tracker-server.service -f
```

unit 文件位于 `.config/systemd/user/agent-tracker-server.service`：

```ini
[Service]
ExecStart=%h/.config/agent-tracker/bin/tracker-server
Environment=DBUS_SESSION_BUS_ADDRESS=unix:path=%t/bus
Restart=always
```

socket 位置：`$XDG_RUNTIME_DIR/agent-tracker.sock`（通常
`/run/user/<uid>/agent-tracker.sock`）。

## 6. 健康检查

```bash
# 服务/状态
systemctl --user is-active agent-tracker-server.service
~/.config/agent-tracker/bin/agent tracker state

# 配置校验
ghostty +validate-config --config-file="$HOME/.config/ghostty/config"
python3 - <<'PY'
import os, tomllib
for p in [
    os.path.expanduser("~/.codex/config.toml"),
    os.path.expanduser("~/.config/yazi/yazi.toml"),
    "taplo.toml",
]:
    with open(p, "rb") as f:
        tomllib.load(f)
PY
```

tmux 配置验证（独立 server，不影响当前会话）：

```bash
TMUX_TMPDIR=/tmp/tmux-check tmux -f ~/.tmux.conf new-session -d -s check
TMUX_TMPDIR=/tmp/tmux-check tmux show-options -g default-terminal
TMUX_TMPDIR=/tmp/tmux-check tmux kill-server
```

## 7. 更新与回滚

更新：

```bash
cd ~/setup
git pull
./setup.sh
systemctl --user restart agent-tracker-server.service  # 若服务已存在
```

回滚：

- 软链改动：恢复仓库文件并重新运行 `./setup.sh`；
- 已有目标的旧版本在 `bak_<timestamp>/`；
- 禁用服务：`systemctl --user disable --now agent-tracker-server.service`；
- 删除软链后可从备份恢复。

## 8. 本地密钥与忽略文件

被 `.gitignore` 忽略：

```text
.codex/auth.json
.config/opencode/service.json
.npmrc
*.key
*.pem
*.token
.env*
!.env.example
```

这些文件不在 git 中；如果 `setup.sh` 创建了悬空软链（例如
`~/.codex/auth.json -> ~/setup/.codex/auth.json`），在仓库对应位置创建本地
文件即可生效。

如果这些文件曾进入远端历史，请轮换对应 token/key，并清理 git 历史。

## 9. 已知限制

- 没有 Go 时 `setup.sh` 会跳过 agent-tracker 构建；之后需手动运行
  `./install.sh`；
- 非 systemd 环境需手动运行 `~/.config/agent-tracker/bin/tracker-server`；
- `setup.sh` 的 `setup()` 使用未加引号的路径，仓库/HOME 含空格时可能失败；
- `setup.sh` 不安装 OpenCode/Codex 本体；
- `tmux/.tmux.conf` 是遗留副本，不要使用。
