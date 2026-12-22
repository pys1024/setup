# setup 文档中心

本仓库是一套 Linux 开发环境 dotfiles + 安装脚本 + agent 工具集成。文档覆盖：

- 仓库结构、安装/软链/service 原理
- 所有主要工具/配置的用法
- tmux / OpenCode / agent-tracker 快捷键
- 常见故障排查
- 文档维护规则（每次改动必须同步更新文档）

## 快速开始

```bash
cd ~/setup
./setup.sh

# 检查 agent-tracker 服务
systemctl --user status agent-tracker-server
~/.config/agent-tracker/bin/agent tracker state

# 新 tmux 会话
tmux
```

当前主要约定：

- 登录 shell：`bash`
- tmux prefix：`C-x`
- agent-tracker service：`agent-tracker-server.service`（systemd user）
- OpenCode 配置：`~/.config/opencode/`
- Codex 配置：`~/.codex/`
- 本地密钥不跟踪：`.codex/auth.json`、`.config/opencode/service.json`、`.npmrc`、`*.key`、`.env*`

## 文档索引

| 文档 | 内容 |
|---|---|
| [architecture.md](./architecture.md) | 总体架构、软链部署模型、agent-tracker 数据流、OpenCode/Codex/tmux 集成、安全模型 |
| [installation.md](./installation.md) | `setup.sh` 流程、软链列表、手动安装工具、systemd、字体、更新/回滚、密钥 |
| [shell.md](./shell.md) | bash（主）、zsh/fish（可选）、别名/函数、fzf、git、vim/inputrc、prompt、镜像 |
| [tmux.md](./tmux.md) | tmux 配置原理、hooks、状态栏、脚本、session manager、clipboard、scratch/watch/unread |
| [keybindings.md](./keybindings.md) | 快捷键总表：tmux、agent palette、OpenCode、fzf、zsh、vim、Yazi、Ranger、Ghostty |
| [agent-tracker.md](./agent-tracker.md) | agent-tracker 架构、service、CLI/MCP、palette、goals/todos、通知/WSL、Linux 补丁、数据路径 |
| [goals-todos.md](./goals-todos.md) | Goals/Threads/Todos 详细使用指南：概念、数据模型、CLI、palette 键位、典型流程、work-status 显示与排查 |
| [opencode.md](./opencode.md) | OpenCode 配置、provider/MCP、插件、agents/commands、notifier、AGENTS、键位 |
| [codex.md](./codex.md) | Codex 配置、providers、MCP、notify.py、AGENTS、超时/功能开关 |
| [tools.md](./tools.md) | Ghostty、Yazi、Ranger、Neofetch、Starship、Lazygit、字体、Sublime、镜像、taplo、brew.sh |
| [troubleshooting.md](./troubleshooting.md) | 服务/通知/tmux/OpenCode/Codex/Yazi/Ghostty/git 代理等常见问题 |
| [maintenance.md](./maintenance.md) | 文档维护规则、文档地图、更新 checklist |
| [config-comparison-2026-12-03.md](./config-comparison-2026-12-03.md) | 历史：setup × `.config` 对比、review 决策、执行记录 |
| [opencode-memory-management.md](./opencode-memory-management.md) | OpenCode 内存/进程排查与 session 恢复（Linux 版） |

## 当前功能状态要点

- **已生效**：tmux 真彩色/allow-passthrough、tmux right-status 可切换 profile（minimal/plain/rainbarf/byobu/agent 及 `*+work`）、agent-tracker 服务与 tmux/OpenCode/Codex 集成、WSL 通知链、Ghostty 主题、Yazi 26 opener/插件升级、Codex `exec_timeout_ms`/`rmcp_client`、OpenCode/Codex AGENTS 通用规则、taplo。
- **按决策跳过**：OpenCode `tui.json`/`cli.json`/`opencode.json` 值、zsh TERM/PATH 调整、`setup.sh` 工具链扩展、tmux TPM、zsh 其余函数、bin 脚本、lazygit 主题、find-skills、OpenCode 其余配置、Codex features/TUI、遗留 `tmux/.tmux.conf` 清理（详见历史对比文档第 12 节）。
- **待定**：`P2-2` tmux 其余脚本/键位。

## 文档维护

文档不是事后补充：任何功能/配置/脚本/命令/路径/快捷键变更都必须在同一次改动中更新对应文档。规则见：

- [`AGENTS.md`](../AGENTS.md)
- [`.opencode/skills/setup-docs/SKILL.md`](../.opencode/skills/setup-docs/SKILL.md)
- [`maintenance.md`](./maintenance.md)
