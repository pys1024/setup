# 架构与原理

## 1. 仓库定位

`setup` 是 Linux（Ubuntu/WSL）开发环境的“配置 + provisioning 安装器 + agent 集成”仓库：

- `setup.sh` 是薄入口：解析参数、加载 `provision/lib/` 与 `provision/tasks/`、
  按依赖执行幂等任务并输出报告；联网步骤优先使用用户配置的代理（`SETUP_PROXY_URL`、
  标准 `*_proxy` 环境变量、本机 privoxy 8118），失败最多回退直连一次，不可达时报告错误并
  继续其余任务；
- 支持镜像源、Clash Verge/proxychains4/privoxy 代理链、语言工具链、Linuxbrew/apt
  provider 分工、分组安装、`--check/--status` 只读状态检测、`--dry-run` 与 `--update`；
- 通过 dotfiles 任务把仓库内配置软链到 `$HOME`、`~/.config`、`~/.codex`；
- 集成 OpenCode、Codex 与 agent-tracker（任务/通知/tmux 状态）；
- 支持清单见 [environment-inventory.md](./environment-inventory.md)，设计与决策见
  [provisioning-design-2026-12-23.md](./provisioning-design-2026-12-23.md)；
  扩展仓库（新增工具/skill/task/dotfile）先读 [development.md](./development.md)。

登录 shell 当前是 `/bin/bash`；zsh/fish 配置作为可选替代方案保留。

## 2. 目录与部署模型

```text
setup/
├── setup.sh                 # 薄入口：参数解析、预检、调度任务、输出报告
├── provision/
│   ├── lib/                 # common/platform/cli/task/pkg/mirror/report
│   ├── tasks/               # 按分组注册的 check/apply/verify 任务
│   ├── manifests/           # apt-packages/brew-packages/cargo-tools/tools/skills.tsv
│   └── templates/           # 镜像/代理/privoxy/secrets 模板
├── tests/provision/         # 纯 bash 单元测试 + Docker 矩阵脚本
├── AGENTS.md                # 仓库级 agent 规则（含文档维护）
├── taplo.toml               # TOML 格式化配置
├── .opencode/skills/        # OpenCode 项目 skill（setup-docs）
├── .config/opencode/skills/ # 全局 OpenCode skills（当前 update-commit，经软链全局可用）
├── docs/                    # 文档（不软链到 $HOME）
├── tmux/                    # tmux 脚本/状态脚本（通过 ~/.setup 访问）
├── .config/                 # XDG 配置（部分子目录软链到 ~/.config）
│   ├── agent-tracker/       # vendored Go 服务 + 客户端 + Linux 修复
│   ├── opencode/            # OpenCode 配置 + agent-tracker 插件
│   ├── ghostty/             # Ghostty 终端
│   ├── systemd/user/        # agent-tracker-server.service
│   ├── zsh/ fish/ ranger/ yazi/ neofetch/
│   ├── starship.toml
│   └── ...
├── .codex/                  # Codex config / AGENTS / notify.py（auth.json 本地忽略）
├── .bashrc/.bash_alias/.bash_func/.fzfrc/.inputrc/.vimrc/.gitconfig
├── .tmux.conf
└── nerdfont/ source-code-pro/  # 字体
```

### 2.1 软链与本地配置规则

- `dotfiles` 任务通过 `symlink_ensure <repo_rel> <home_rel>` 创建软链：
  已在正确目标则跳过；不同则备份后替换；`--dry-run` 不执行；
- 目标已存在且不是指向同一路径的软链时，备份到
  `~/.local/state/setup/backups/<timestamp>/`（用户文件和系统配置统一集中，保留相对
  路径；仓库根不产生 `bak_*`）；
- 仓库自身通过 `. | .setup` 链为 `~/.setup`；
- **机器相关配置不写仓库跟踪文件**：

  ```text
  ~/.config/setup/env.sh         # PATH + Rustup/Homebrew/Go 镜像环境
  ~/.config/setup/secrets.env    # 私有数据/回答（600）
  ~/.npmrc                       # registry 行 + 用户原有 token/allow-scripts
  ~/.config/pip/pip.conf         # pip 受管覆盖（保留其他键）
  ~/.cargo/config.toml           # cargo 受管源段（rsproxy-sparse，保留自定义段）
  ~/.cache/setup/downloads/      # 可选预下载缓存
  ```

  旧版 `.config/pip`、`.cargo/config.toml`、`.npmrc` 软链首次迁移时备份并复制为
  本地文件；
- tracked `.bashrc` 末尾只加一次 `source_if_exists ~/.config/setup/env.sh`；
- 详细映射与完整清单见 [installation.md](./installation.md#3-软链与本地生成配置)。

### 2.2 不通过 setup.sh 部署的内容

- `docs/`：仓库内文档，不链到 `$HOME`；
- `taplo.toml`：仓库根配置，供编辑器/格式化器使用；
- `.opencode/skills/`：OpenCode 项目级 skill，在仓库目录内被发现；全局 skills 放在
  `.config/opencode/skills/`（由 `skills` 任务按 manifest 管理），随 `.config/opencode`
  软链到全局 discovery 目录 `~/.config/opencode/skills`；
- `tmux/.tmux.conf`：旧版遗留副本，**未链接**，当前生效的是根 `.tmux.conf`；
- `tmux/scripts/` 与 `tmux/tmux-status/`：通过 `~/.setup/tmux/...` 被
  `.tmux.conf` 调用，不需要单独软链；
- `bin/` 等未跟踪产物、`docs/`、`a.md`/`plan.md` 等本地文件。

## 3. 配置分层与启动流

### 3.1 Bash（主用）

`.bashrc` 按顺序加载：

1. `~/.bash_func`、`~/.bash_alias`；
2. `~/.bash_path`（机器私有，忽略）→ `PATH_PREPEND_DIRS/PATH_APPEND_DIRS`；
3. `~/.cargo/env`、fzf、`.fzfrc`；
4. Homebrew、starship、zoxide、nvm；
5. `ANDROID_NDK_HOME` 等非 setup 管理的环境变量；
6. 末尾加载 `~/.config/setup/env.sh`（setup 管理的 PATH/镜像唯一来源；PATH 去重前置，
   重复 source 不累积；`.bashrc` 不重复定义镜像变量）。

`.bashrc` 还提供 `source_if_exists`、`eval_if_exists`、`path_has`、
`path_append`、`path_prepend`、`add_path` 等辅助函数。

### 3.2 tmux

- 根 `.tmux.conf` 为唯一生效配置；
- 通过 `after-select-pane` / `after-select-window` / `client-attached` /
  `client-session-changed` / `pane-exited` / `pane-died` / `session-created`
  hooks 与 agent-tracker 联动；
- 状态栏由 `tmux/tmux-status/{left,right,session_task_icon,window_task_icon,tracker_cache}.sh`
  组成；右侧支持按机器切换 profile（`minimal`/`plain`/`rainbarf`/`byobu`/`agent`
  及 `*+work`），由 `tmux/tmux-status/right-status.sh` 统一应用；
- 其余辅助脚本（session manager、clipboard、watch、palette、prune、reset 等）
  位于 `tmux/scripts/`。

详见 [tmux.md](./tmux.md)。

### 3.3 OpenCode

- 配置目录：`~/.config/opencode`（软链到仓库 `.config/opencode`）；
- 插件加载自 `.config/opencode/plugins/`；
- 本地插件 `plugins/agent-tracker/{server.ts,tui.ts}` 负责把 OpenCode 事件映射为
  tracker 任务；
- 全局规则：`.config/opencode/AGENTS.md`；
- 全局 skills：`.config/opencode/skills/<id>/SKILL.md`，由 `provision/manifests/skills.tsv`
  + `skills` 任务管理（当前 `update-commit`）；
- 另有 `agents/update-commit-agent.md` 与 `commands/update-commit.md`；
- `opencode.jsonc` 的 `external_directory` 权限为 `allow`，访问项目外目录不弹确认。

详见 [opencode.md](./opencode.md)。

### 3.4 Codex

- 配置目录：`~/.codex`（实际是用户环境中的目录；本仓库软链
  `config.toml`、`AGENTS.md`、`notify.py`）；
- `config.toml` 配置模型/provider/MCP/notify/超时等；
- `notify.py` 在 Codex turn 结束时调用 agent-tracker `finish_task`；
- `AGENTS.md` 包含 tracker 调用约定与通用编码规则。

详见 [codex.md](./codex.md)。

## 4. agent-tracker 架构

### 4.1 组件

```text
┌─────────────────────────────────────────────────────────────┐
│ tracker-server（Unix socket 守护进程，systemd user）          │
│  socket: $XDG_RUNTIME_DIR/agent-tracker.sock                │
│  内存 tasks map；state 广播；桌面通知；settings.json          │
└───────────────▲─────────────────────────────▲───────────────┘
                │ JSON envelope                │
     ┌──────────┴──────────┐        ┌──────────┴──────────┐
     │ tracker-client      │        │ tracker-mcp        │
     │ CLI 发 command      │        │ MCP: mark_start    │
     └──────────┬──────────┘        └──────────┬──────────┘
                │                             │
     ┌──────────┴──────────┐        ┌─────────┴──────────┐
     │ agent (TUI/CLI)     │        │ OpenCode plugin    │
     │ palette/goals/todos │        │ server + tui bridge│
     └──────────┬──────────┘        └─────────┬──────────┘
                │                             │
     ┌──────────┴──────────┐        ┌─────────┴──────────┐
     │ tmux hooks/status   │        │ Codex MCP + notify │
     └─────────────────────┘        └────────────────────┘
```

二进制位于 `~/.config/agent-tracker/bin/`：

| 二进制 | 作用 |
|---|---|
| `tracker-server` | Unix socket 服务；维护任务/状态/通知；systemd 启动 |
| `tracker-client` | 直接发 command / 读 state 的小 CLI |
| `tracker-mcp` | MCP stdio server；工具 `tracker_mark_start_working` |
| `agent` | TUI/CLI：palette、goals/threads/todos、tracker 面板、tmux 子命令等 |

### 4.2 任务模型

- 每个任务 key：`sessionID|windowID|paneID`；
- 状态：`in_progress` / `completed`；
- `start_task`：开始并设置摘要；同一 pane 重新开始会重置；
- `finish_task`：完成，记录 completion note；`-quiet` 时不发桌面通知；
- `acknowledge`：标记已读；当前活动 pane 会在 finish 时自动 acknowledge；
- `delete_task`：删除任务；
- `clear_tasks`：清空全部任务（tmux server 重启时使用）；
- `notifications_toggle`：切换通知开关；
- `notify`：直接发一条通知；
- `update_task` / `update_phase`：更新摘要/阶段。

### 4.3 状态与判定

- **Linux 补丁**：`startTask` 新任务 key 修复、`-quiet`、`clear_tasks`、
  dead-pane `delete_task`、WSL 通知、tmux server 重启清理、prune/reset；
- tmux hooks 在焦点变化时 `acknowledge`，在 pane 退出时
  `prune_tracker_tasks.sh` 清理死 pane 任务；
- `@agent_tracker_server_id` 记录 tmux server PID；新 tmux server 创建时
  `reset_tracker_on_new_server.sh` 清空旧任务，避免 tmux ID 重用冲突；
- 状态栏缓存 `/tmp/tmux-tracker-cache.json`，由 `tracker_cache.sh` 定期刷新。

### 4.4 数据路径

| 路径 | 内容 |
|---|---|
| `~/.config/agent-tracker/agent-config.json` | 键位、设备列表、状态栏模块开关 |
| `~/.config/agent-tracker/run/settings.json` | 通知开关 |
| `~/.config/agent-tracker/run/agents.json` | worktree agent 注册表 |
| `~/.config/agent-tracker/run/latest_notified.txt` | 最近通知目标（M-m 跳转） |
| `~/.config/agent-tracker/run/jump_back.txt` | 跳转前位置（M-M 返回） |
| `~/.cache/agent/goals.json` | goals/threads |
| `~/.cache/agent/todos.json` | window/global todos |
| `~/.cache/agent/jobs.json` | 后台任务 |
| `/tmp/tmux-tracker-cache.json` | 状态栏任务缓存 |
| `/tmp/agent-tracker-plugin.log` | OpenCode 插件 debug 日志（`AGENT_TRACKER_DEBUG=1`） |
| `~/.local/state/op/ses_*` | OpenCode TUI bridge 的 pane 注册文件 |

详见 [agent-tracker.md](./agent-tracker.md)。

## 5. 通知架构

### 5.1 Linux（当前环境）

- systemd user unit 设置
  `DBUS_SESSION_BUS_ADDRESS=unix:path=%t/bus`；
- 优先 `notify-send <title> <message>`；
- 失败回退 `tmux display-message -d 5000`。

### 5.2 WSL

按顺序尝试：

1. 原生 `notify-send`（仅在存在 D-Bus/WSLg 时）；
2. `notify-send-wsl <title> <message>`（`npm i -g @dbalabka/notify-send-wsl`）；
3. `wsl-notify-send.exe --category <title> <message>`；
4. PowerShell Windows toast（`powershell.exe` / `pwsh.exe`，零安装兜底）；
5. `tmux display-message`。

WSL 检测：`WSL_DISTRO_NAME`/`WSL_INTEROP`，或 `/proc/version` 含
`microsoft`/`wsl` 且存在 Windows interop（`powershell.exe`/`wsl.exe`/`/mnt/c`）。

### 5.3 macOS（代码保留）

`terminal-notifier` → `osascript display notification`。Linux 环境不走此分支。

### 5.4 Codex notify.py

`notify.py` 在 tracker `finish_task` 失败时才走通知回退（同样支持 WSL 链），
避免与 tracker 自身通知重复。详见 [codex.md](./codex.md)。

## 6. 安全与密钥模型

仓库忽略且不跟踪：

```text
.codex/auth.json
.config/opencode/service.json
.npmrc
*.key
*.pem
*.token
.env*   （保留 .env.example）
```

- 这些文件可能仍在本地（例如从旧的 git 索引移除后保留在工作区）；
- 如果曾 push 到远端，必须**轮换**对应 token/key；
- `opencode.jsonc` 中的 provider 配置包含本地 API key（`sk-1234` 这种
  内网占位/真实值需自行保管）；文档不复制其真实值；
- provisioning 私有数据位于 `~/.config/setup/secrets.env`（600，不入仓库）：
  `SETUP_PROXY_URL`、`CLASH_PROFILE_URL`、`CLASH_HOST`、`CLASH_MIXED_PORT`；
  日志/报告中代理凭证与环境变量敏感值脱敏；
- `.gitconfig` 配置了 `http.proxy/https.proxy=127.0.0.1:8118`，由 `proxy` 组配置
  privoxy（8118）→ Clash（7897）转发；未启用代理/Clash 时 git 网络失败的处理见
  [troubleshooting.md](./troubleshooting.md)。

## 7. 已知设计决定/限制

- tmux prefix 为 `C-x`，鼠标默认关闭（可 prefix + `M`/`m` 切换），不启用 TPM；
- zsh `TERM=screen-256color` 仍在（P1-5 被跳过）；当前登录 shell 是 bash；
- OpenCode `tui.json`/`cli.json` 的 `.config` 值未合并（按决策跳过）；
- `setup.sh` 已安装 `build-essential`/系统基础包；OpenCode/Codex/ccusage/notify 等
  属于可选 `agent-cli` 组，默认不自动安装；
- WSL 不安装 Linux Clash Verge/Ghostty；Clash 在 Windows 宿主，由 privoxy/proxychains4
  转发；无 systemd 时 service/privoxy 服务需手动启动或等待用户操作；
- `tmux/.tmux.conf` 是未链接的遗留副本；
- agent-tracker 的 board/timeline/mentions 等个人面板依赖 `~/base`/macOS，
  本仓库不承诺这些功能。

历史对比与执行记录见
[config-comparison-2026-12-03.md](./config-comparison-2026-12-03.md)。
