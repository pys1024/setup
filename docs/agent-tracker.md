# agent-tracker

`agent-tracker` 是仓库内 vendored 的 Go 项目（Linux 补丁版），用于跟踪 tmux
中的 agent 任务、桌面通知、palette/goals/todos，并与 OpenCode、Codex、tmux 集成。

源码：`.config/agent-tracker/`（软链到 `~/.config/agent-tracker`）。
设计需求：`.config/agent-tracker/REQUIREMENTS.md`。
构建/服务：见 `docs/installation.md` 与 `docs/architecture.md`。

> 本仓库版本包含上游没有的 Linux 修复，**不要用 `.config` 仓库覆盖**。

## 1. 组件

| 二进制 | 作用 |
|---|---|
| `tracker-server` | Unix socket 守护进程；内存任务表、state、通知、settings |
| `tracker-client` | 发 command / 读 state 的小 CLI |
| `tracker-mcp` | MCP stdio server；工具 `tracker_mark_start_working` |
| `agent` | TUI/CLI：palette、goals/threads/todos、tracker 面板、tmux 子命令及工作区管理 |

源码目录：

```text
.config/agent-tracker/
├── cmd/agent/            # agent 主程序（TUI/CLI）
├── cmd/tracker-server/   # 服务端（含 notification.go）
├── cmd/tracker-client/   # 客户端
├── cmd/tracker-mcp/      # MCP
├── internal/ipc/         # envelope/task 结构
├── scripts/              # focus_latest_notified.sh / focus_last_origin.sh
├── test/                 # Docker/TUI 测试
├── install.sh            # 构建四个二进制
├── agent-config.json     # 键位/设备/status_right 开关
└── REQUIREMENTS.md       # goals/threads/todos 设计
```

## 2. 服务与数据

systemd user unit：

```text
~/.config/systemd/user/agent-tracker-server.service
ExecStart=%h/.config/agent-tracker/bin/tracker-server
Environment=DBUS_SESSION_BUS_ADDRESS=unix:path=%t/bus
```

常用命令：

```bash
systemctl --user status agent-tracker-server
systemctl --user restart agent-tracker-server
journalctl --user -u agent-tracker-server -f
```

Socket：`$XDG_RUNTIME_DIR/agent-tracker.sock`（通常
`/run/user/<uid>/agent-tracker.sock`）。

数据路径：

| 路径 | 内容 |
|---|---|
| `~/.config/agent-tracker/agent-config.json` | 键位、devices、status_right 模块开关 |
| `~/.config/agent-tracker/run/settings.json` | 通知开关 |
| `~/.config/agent-tracker/run/agents.json` | `agent start` 的 worktree/agent 注册表 |
| `~/.config/agent-tracker/run/latest_notified.txt` | 最近通知目标 |
| `~/.config/agent-tracker/run/jump_back.txt` | `M-M` 返回的上一位置 |
| `~/.cache/agent/goals.json` | goals/threads |
| `~/.cache/agent/todos.json` | window/global todos |
| `~/.cache/agent/jobs.json` | 后台 jobs |
| `~/.local/state/agent-tracker/window-snapshot.json` | window 快照 |
| `/tmp/tmux-tracker-cache.json` | tmux 状态栏缓存 |
| `~/.local/state/op/ses_*` | OpenCode TUI bridge 注册 |

## 3. 协议与命令

`tracker-server` 支持的命令（`agent tracker command ...` 或
`tracker-client command ...`）：

| command | 作用 |
|---|---|
| `start_task` | 创建/重置当前 pane 任务；`-summary` 必填 |
| `finish_task` | 标记完成；`-summary` 为 completion note；`-quiet` 不通知 |
| `update_task` | 更新摘要 |
| `update_phase` | 更新 phase |
| `acknowledge` | 标记已读 |
| `delete_task` | 删除任务 |
| `clear_tasks` | 清空全部任务（新 tmux server 清理） |
| `notify` | 直接发通知（`-summary` 为消息） |
| `notifications_toggle` | 切换通知开关 |

重要语义：

- 任务 key：`sessionID|windowID|paneID`；
- inactive pane 上 `finish_task` 后 `acknowledged=false`，触发通知；
- 当前活动 pane 上 finish 会自动 acknowledge，不通知；
- `-quiet` 用于 OpenCode 插件（opencode-notifier 已负责通知）；
- `note == "interrupted"` 不通知；
- `delete_task` 对已死的 pane 也能工作（保留传入 ID）；
- 新 tmux server 启动时 `reset_tracker_on_new_server.sh` 调 `clear_tasks`。

### 3.1 CLI 用法

注意 `agent tracker command` 的 **flag 必须放在命令名之前**（Go flag 解析规则）：

```bash
A=~/.config/agent-tracker/bin
SID=$(tmux display-message -p '#{session_id}')
WID=$(tmux display-message -p '#{window_id}')
PID=$(tmux display-message -p '#{pane_id}')

$A/agent tracker command -session-id "$SID" -window-id "$WID" -pane "$PID" \
  -summary "开始实现 X" start_task

$A/agent tracker command -session-id "$SID" -window-id "$WID" -pane "$PID" \
  -summary "实现完成" finish_task

$A/agent tracker command -session-id "$SID" -window-id "$WID" -pane "$PID" \
  -summary "实现完成" -quiet finish_task

$A/agent tracker command -session-id "$SID" -window-id "$WID" -pane "$PID" acknowledge

$A/agent tracker command -session-id "$SID" -window-id "$WID" -pane "$PID" delete_task

$A/agent tracker command notifications_toggle
$A/agent tracker state
```

`tracker-client` 等价用法：

```bash
$A/tracker-client command -session-id "$SID" -window-id "$WID" -pane "$PID" \
  -summary "开始" start_task
$A/tracker-client state
```

### 3.2 MCP

`tracker-mcp` 暴露工具 `tracker_mark_start_working`：

```json
{"summary": "short description", "tmux_id": "session_id::window_id::pane_id"}
```

Codex 配置：

```toml
[mcp_servers.tracker]
command = "/home/pys1024/.config/agent-tracker/bin/tracker-mcp"
startup_timeout_ms = 20000
```

`session_id`/`window_id`/`pane_id` 可用 tmux 格式
`#{session_id}::#{window_id}::#{pane_id}` 得到。

### 3.3 `agent` 其他子命令

```text
agent <start|restore|list|destroy|close|init|config|setup|tmux|tracker|goal|todos|browser|clip|job|feature|hot-reload|bootstrap>
```

- `start`/`restore`/`list`/`destroy`/`close`/`init`/`config`/`setup`/`feature`/
  `job`/`hot-reload`/`bootstrap`：worktree/agent 工作区、job/feature 管理；
  多数与个人 workflow 相关，非 setup 核心；
- `browser`：Chrome/Chromium CDP 控制（Linux 查找 Playwright 缓存或 PATH 中的
  Chrome/Chromium，或 `npx playwright install chromium`；macOS 查找 Chrome for
  Testing；标签切换/截图在 Linux 使用 CDP 与原生 JPEG 压缩）；
- `clip`：与远端 `dmini` 同步剪贴板，本地读写自动选择
  `wl-copy/wl-paste`、`xclip`、`xsel`、`pbcopy/pbpaste`（Linux/macOS 均可用，远端命令
  仍为 `pbpaste`/`pbcopy`）；
- `tmux`：见下节；
- `tracker`：`command`/`state`；
- `goal`/`todos`：goal/thread/todo 管理；
- `palette`：打开 TUI。

## 4. tmux 集成

### 4.1 Hooks

`.tmux.conf` 中的 hooks（详见 `tmux.md`）：

- focus/attach/window/session 切换 → `acknowledge`；
- `after-select-pane` / `after-select-window` → `agent tmux on-focus`；
- `pane-exited`/`pane-died` → `prune_tracker_tasks.sh`；
- `session-created`/`client-attached` → `reset_tracker_on_new_server.sh` + prune。

### 4.2 状态栏与缓存

- `tracker_cache.sh` 把 `agent tracker state` 写到 `/tmp/tmux-tracker-cache.json`；
- `window_task_icon.sh` 显示窗口级 `⏳/🔔/❌/❓`；
- `session_task_icon.sh` 显示当前 session 图标；
- `left.sh` 显示所有 session 及图标（过滤 `scratch`）。

### 4.3 跳转/监听/未读

| 键 | 功能 | 实现 |
|---|---|---|
| `M-m` | 跳到最近完成的未读任务 | `.config/agent-tracker/scripts/focus_latest_notified.sh` |
| `M-M` | 返回跳转前的位置 | `.config/agent-tracker/scripts/focus_last_origin.sh` |
| `M-w` | watch 当前 pane 命令，结束时通知 | `tmux/scripts/watch_pane.sh` |
| `C-x u` | 切换 window `@unread` 标记 | tmux 命令（prefix `u`） |
| `M-/` | scratch 终端 | `agent tmux scratch --client ...` |

`focus_latest_notified.sh` 读取 tracker state 中 completed+unacknowledged 的最新
任务，切到对应 session/window/pane 并 acknowledge。`focus_last_origin.sh` 读取
`jump_back.txt` 返回。

### 4.4 scratch 与 worktree

- `agent tmux scratch [--path DIR] [--client TTY] [--warm]`：持久 scratch
  session/popup；`M-/` 使用；
- `agent tmux on-focus --session ... --window ... --pane ...`：更新 agent 注册表
  的 focus 状态（无注册表时 no-op）；
- `agent tmux palette --window ...`：tmux popup 版本（setup 的
  `open_agent_palette.sh` 直接调 `agent palette`）；
- `agent tmux right-status` / `work-status`：可选状态栏命令，由 `agent`
  / `agent+work` 模式调用；`right-status` 的模块与开关由 `agent-config.json` 的
  `status_right` 控制。Linux 下 CPU 读取 `/proc/stat`（相邻采样差值），网络读取
  `/proc/net/dev` 与 `/proc/net/route`，主 IP 取默认路由接口（缺失时回退首个非回环
  物理接口）的 IPv4，系统 RAM 读取 `/proc/meminfo`，tmux 内存使用
  `tmux list-panes` + `ps` 原生汇总写入 `/tmp/tmux-mem-usage.json`（无需
  `mem_usage_cache.py`），load/disk/battery/uptime 读取 `/proc/loadavg`、`df -Pk`、
  `/sys/class/power_supply`、`/proc/uptime`；macOS 仍使用
  `top`/`netstat`/`route`/`sysctl`/`pmset`/`df`，RAM 使用 `hw.memsize`+`vm_stat`，
  内存优先运行 `mem_usage_cache.py`（存在时）

## 5. OpenCode 集成

源码：`.config/opencode/plugins/agent-tracker/`

- `server.ts`（服务端插件）：
  - 订阅 `session.execution.started/succeeded/failed/interrupted`；
  - `started` → 取最后一条 user message，解析 tmux target，
    `start_task`；
  - `succeeded` → 取最后一条 assistant text，`finish_task -quiet`；
  - `failed` → `finish_task -quiet` 带错误；
  - `interrupted`（reason=user）→ `delete_task`，其它 → `finish_task -quiet`
    `"interrupted"`；
  - 跳过子 session（`parentID` 非空）；按 event id 去重；
  - 通过 TUI bridge 注册文件解析 pane；最多重试 8 次（100ms）。
- `tui.ts`（TUI 插件）：
  - 把 `{sessionID, directory, pane: {paneId}, pid, heartbeat}` 写到
    `~/.local/state/op/ses_<sanitized sessionID>`；
  - 每 8s 心跳；清理时写 `closing: true`；
  - 只在 tmux 中启用（需 `TMUX_PANE`）。
- 调试：`AGENT_TRACKER_DEBUG=1` 时写 `/tmp/agent-tracker-plugin.log`。

详细配置/日志见 [opencode.md](./opencode.md)。

## 6. Codex 集成

- MCP：`[mcp_servers.tracker]` + `tracker_mark_start_working`；
- `.codex/notify.py`：收到 `agent-turn-complete` JSON 后解析 tmux target，
  写 `latest_notified.txt`，调 `finish_task`；
- `.codex/AGENTS.md` 要求在开始实质工作前调用 MCP。

详细见 [codex.md](./codex.md)。

## 7. 通知与 WSL

完整通知链见 [architecture.md](./architecture.md#5-通知架构)。核心：

```text
Linux:  notify-send → tmux display-message
WSL:    (DBus) notify-send → notify-send-wsl → wsl-notify-send.exe
        → PowerShell toast → tmux display-message
macOS:  terminal-notifier → osascript
```

- systemd unit 设置 `DBUS_SESSION_BUS_ADDRESS=unix:path=%t/bus`；
- WSL 检测：`WSL_DISTRO_NAME`/`WSL_INTEROP` 或 `/proc/version` 的
  `microsoft`/`wsl` + interop/`/mnt/c`；
- `notify-send-wsl` 可用时直接调用；未安装时 PowerShell 兜底；
- Codex `notify.py` 仅在 tracker `finish_task` 失败时走同样的回退链。

## 8. Palette、Goals、Todos

> 本节是概览；Goals/Threads/Todos 的完整使用指南（概念、数据模型、CLI、palette
> 键位、典型流程、work-status 显示与排查）见 [goals-todos.md](./goals-todos.md)。

### 8.1 打开方式

```bash
agent palette \
  --window=@1 --path=$PWD --session-name=dev --window-name=win \
  [--mode goals|tracker|todos|activity|status|quotas|memory|board]

agent palette --window=@1 --path=$PWD --mode goals
```

tmux 绑定：

- `M-s`：palette（默认）；
- `M-r`：palette `--mode goals`；
- `M-t`：palette `--mode todos`。

`open_agent_palette.sh` 用 `tmux display-popup -E -w 78% -h 80% -T agent`；
`scratch` session 中不打开。

### 8.2 Palette 键位

`agent-config.json` 当前键位：

| key | 行为 |
|---|---|
| `h` / `l`（兼容 `n` / `i`） | move_left / move_right |
| `k` / `j`（兼容 `u` / `e`） | move_up / move_down |
| `Enter` | edit / 打开 |
| `Esc` | cancel / back |
| `a` | add_todo |
| `x` | toggle_todo |
| `D` | destroy / mark done |
| `y` | confirm |
| `d` | delete_todo |
| `?` | help |
| `M-a` / `M-g` / `M-r` | focus AI / Git / Run pane |
| `Alt-J` / `Alt-K` | 带过滤输入框的列表移动（兼容 `Ctrl-U` / `Ctrl-E`、方向键） |
| `Ctrl-N` / `Ctrl-I` | 过滤输入框光标移动（兼容方向键） |
| `h` / `j` / `k` / `l` | 无文本输入面板内移动（兼容旧 `n` / `u` / `e` / `i`） |
| `Enter` / `Esc` / `?` | 执行 / 关闭 / 更多 |

> 不同面板（Goals/Move/Promote/More options）还有面板内快捷键，见下节；
> `REQUIREMENTS.md` 是设计说明，实际键位以 `agent-config.json` 和当前版本为准。

### 8.3 Goals / Threads / Todos 语义

- **Goal**：可嵌套容器（如 “Ship v2”），可包含 sub-goal 和 thread；
- **Thread**：leaf = 一个 window 当前工作单元；一个 window 一个 thread；
- **Todo**：thread 下的 checklist；也支持 global todo；
- **Turn**：tracker 的每次 opencode cycle 记录；
- Thread 状态：`◷ running`、`ready`、`⛔ blocked`、`✓ done`、`planned`；
- `~/.cache/agent/goals.json` 持久化 goals/threads；`~/.cache/agent/todos.json`
  持久化 todos；
- palette 不提供删除 window-bound thread 的入口；window 关闭后由 Goals 加载时的
  `reap` 或 `agent goal cleanup-window --window @N` 清理；planned（window-less）
  可手动删；
- tmux-resurrect 恢复后由 `restore_agent_tracker_mapping.py` 重新映射
  `window_id`（若使用 resurrect）；
- Goals 视图：`j/k`（或 `u/e`）上下、`Alt-J/K`（或 `Alt-U/E`）同级重排、
  `h/left` 跳到父级、`l/right/>` 展开 thread/draft todos、`f` 切换
  assigned/unassigned 过滤、`Enter` 跳转/绑定 planned thread、
  `p` promote draft、`t/T` 添加 thread、`a/A` 上下文/顶层添加、`r/R` 重命名、
  `g` 选 goal、`b` 设 blocker、`m` move mode、`o` 更多操作、`D` 删除/完成、
  `d/x` 删除 todo、`c/Space` 切换 todo/展开、`y` 复制、`?` 帮助、`Esc` 返回；
  完整键位见 [goals-todos.md](./goals-todos.md)。

### 8.4 CLI

`agent goal`：

```text
add-goal --title <t> [--parent <id>]
delete-goal <id> --confirm yes
add-thread --name <n> [--goal <id>] [--blocks <tid>...]
rename / rename-current
set-goal / set-blocker / set-goal-current / set-blocker-current
done / delete-thread / bind / unbind / merge / promote / revive
cleanup-window / current-thread / list / pick / reap
```

`agent todos`：

```bash
agent todos [--window <id>] [--global] [--all] [--open] [--json]
```

不在 tmux 中时需显式传 `--window/--global/--all`。

### 8.5 典型工作流（Goals / Threads / Todos）

1. **Tracker turn（自动）**：在 tmux pane 里跑 OpenCode（插件）或 Codex（MCP +
   notify）时自动产生 `start_task`/`finish_task`，不需要手动建任务；
   也可手动执行 `agent tracker command ... start_task`。
2. **Draft（自动）**：窗口有 tracker 活动但还没有 thread 时，Goals 视图里会
   出现 `[draft]`；用 `p`（或 CLI `agent goal promote`）把它 promote 成正式
   thread。
3. **创建 goal 并绑定当前窗口**：

   ```bash
   A=~/.config/agent-tracker/bin/agent
   $A goal add-goal --title "Ship V2"          # 输出 goal id，如 ship-v2
   $A goal set-goal-current --name "drag-drop" --goal ship-v2
   $A goal list
   $A goal current-thread
   ```

   - `set-goal-current` 会给当前窗口创建/复用 thread 并设置 goal；
   - 不用 CLI 也可以在 Goals 视图操作：`M-r` 打开，`A` 新建顶层 goal，
     `a` 添加（goal/sub-goal/todo 取决于当前光标），`t` 新建 thread，
     `p` promote draft，`g` 设置 goal，`b` 设置 blocker，`m` move，
     `D` 删除/done，`r` rename，`o` 更多操作；
   - 当前 `goals.json` 里 thread `bash`（@0）没有 goal，work-status 的 goal
     标签会回退显示 thread 名 `bash`；绑定 goal 后显示 `⌖ Ship V2 › bash`；
     要改名用 `$A goal rename-current --name "drag-drop"`。
4. **创建 todos**：目前**没有** `agent todos add` CLI（`agent todos` 是只读
   列表）；在 tmux 中按 `M-t` 打开 Todos：
   - `a` / `Alt-A` 添加，`K` 插入到顶部；输入标题后 Enter；
   - `Space` 切换完成；`E` 编辑；`d`/`x` 删除；`1/2/3` 设置优先级；
   - `h/l`（或 `n/i`）在 window/global 列移动；`Tab` 切换窗口 pane；`N` 把 todo 传到
     window scope，`I` 传到 global scope；`c` 切换显示 completed；
   - `j/k` 移动、`Ctrl-U/E` 重排、`y` 复制、`Esc` 关闭。
   
   添加窗口级 todo 后，work-status 行会显示 `󰎚 <open count>` 和
   `󰁔 <first open title>`。
5. **状态栏显示位置**：
   - `agent-tracker` 的 turn 状态：session/window 图标（`🔔/⏳/❌/❓`），
     以及 palette 的 Tracker 面板；`agent tmux right-status` 本身不显示
     tracker 任务摘要；
   - `goals/todos`：`*+work` 模式的第 0 行（`agent tmux work-status`）；
     需要当前窗口有 thread/draft、或 todo；
   - `last user message`：读 `~/.local/state/op/lastmsg_<window>`；setup 的
     OpenCode 插件当前未写该文件，所以该部分通常为空；
   - `agent` work 状态：仅当窗口通过 `agent start` 注册了 agent 记录时显示；
     普通 tmux 窗口为空。
6. **列出/诊断**：

   ```bash
   $A goal list
   $A goal current-thread
   $A todos --all --open
   $A tmux work-status 160 @0 dev 1 bash
   ~/.setup/tmux/tmux-status/right-status.sh status
   ```

完整示例、promote 流程、Todos 三个 pane 的键位和 CLI 参数见
[goals-todos.md](./goals-todos.md)。

### 8.6 Activity Monitor

入口：`M-s` 打开 palette 后搜索 `activity`，选择 `Activity Monitor`；或在 palette 中按
`Alt-W`，或直接运行：

```bash
agent palette --mode activity
```

面板把进程列表与 tmux session/window/pane 关联，显示 CPU、内存、实时上下行速率、
监听端口和命令；Linux 数据源为 `ps`（进程/RSS）与 `ss`（`-tinp` 网络计数、
`-lntup` 监听端口），macOS 仍使用 `top`/`nettop`/`lsof`。首次打开立即加载端口与全部数据。

| 键 | 动作 |
|---|---|
| `j` / `k`（兼容 `u` / `e`；`,/.` ±5） | 上下移动 |
| `h` / `l`（兼容 `n` / `i`）或 `c/m/J/K/o/t/f` | 切换排序字段（CPU/MEM/DOWN/UP/PORTS/LOCATION/PROCESS） |
| `r` | 反转排序方向 |
| `a` | 切换 all / 仅 tmux 相关进程 |
| `p` | 固定选中进程（follow item） |
| `Enter` / `g` | 跳到进程所属 tmux session/window/pane |
| `y` | 复制 PID、命令、端口、tmux 位置等字段 |
| `d` / `D` | 确认后发送 `SIGTERM` |
| `Esc` | 返回 palette |
| `Alt-S` | 关闭 palette |


### 8.7 Bottom-right Status 面板

入口：`M-s` 打开 palette，搜索 `status` 或 `bottom-right`，选择
`System → Bottom-right Status`；或直接运行：

```bash
agent palette --mode status
```

面板控制 tmux 右下角 `agent tmux right-status` 的模块开关（固定顺序，与渲染顺序一致）：
`cpu`、`load`、`network`、`ip`、`ram`、`memory`、`window_memory`、`session_memory`、
`total_memory`、`disk`、`battery`、`uptime`、`flash_moe`、`jobs`、`host`、`scratch`。
说明：

- `j` / `k`（兼容 `u` / `e`、`Ctrl-U`/`Ctrl-E`、方向键、`,`/`.` ±5）移动，
  `Enter` / `Space` 切换 ON/OFF，`Esc` 返回 palette，`Alt-S` 关闭整个 palette；
- 常用信息模块默认开启：`ip` 显示默认路由接口的主 IPv4 地址，`ram` 只显示系统
  RAM 占用百分比（如 `36%`）；无数据时自动隐藏；
- byobu 风格系统模块：`load`（1 分钟负载）、`disk`（`MONITORED_DISK` 或 `/`
  的总量与使用率）、`battery`（电量与充放电方向，无电池主机自动隐藏）、
  `uptime`（运行时间）；Linux 分别读取 `/proc/loadavg`、`df -Pk`、
  `/sys/class/power_supply`、`/proc/uptime`、`/proc/meminfo`，macOS 使用
  `sysctl`/`df`/`pmset`/`vm_stat`；当前主机没有对应硬件时，面板把该行标为 `N/A`
  且不写入配置；
- 切换会写回 `~/.config/agent-tracker/agent-config.json` 的 `status_right`，并执行
  `tmux refresh-client -S` 立即刷新；
- 只有 tmux 状态栏模式为 `agent` 或 `agent+work` 时才显示这些模块；用
  `~/.setup/tmux/tmux-status/right-status.sh agent+work` 切换（`plain` 等模式不使用）；
- 面板中的顺序不可拖拽/重排；关闭某个模块只是隐藏，位置保留；
- `window_memory` / `session_memory` / `total_memory` 受 `memory_totals` 兜底控制，
  `mem_usage_cache.py` 不存在时 Linux 自动使用内置内存采集；
- 切换后若面板仍显示旧值，等下一次 tmux 状态栏刷新或按 `tmux refresh-client -S`。

## 9. 配置（agent-config.json）

当前：

```json
{
  "keys": {
    "move_left": "h",
    "move_right": "l",
    "move_up": "k",
    "move_down": "j",
    "edit": "Enter",
    "cancel": "Escape",
    "add_todo": "a",
    "toggle_todo": "x",
    "destroy": "D",
    "confirm": "y",
    "back": "Escape",
    "delete_todo": "d",
    "help": "?",
    "focus_ai": "M-a",
    "focus_git": "M-g",
    "focus_run": "M-r"
  },
  "devices": ["web-server"],
  "status_right": {
    "ip": false,
    "memory": false,
    "memory_totals": false,
    "window_memory": false,
    "session_memory": false,
    "uptime": false,
    "scratch": true,
    "flash_moe": false,
    "host": false,
    "jobs": true
  }
}
```

- `devices` 已裁剪为 Linux 的 `web-server`（原上游是 mac 设备名）；
- `ip`/`memory`/`host`/`uptime` 当前为 `false`，`jobs`/`scratch` 为 `true`；
- 未出现在 JSON 中的键使用默认值 `true`，所以当前实际启用 `cpu`、`load`、`network`、
  `ram`、`disk`、`battery`、`scratch`、`jobs`，关闭 `ip`、`memory`、`flash_moe`、
  `host`、`uptime` 与三个 memory totals（`window_memory` / `session_memory` /
  `total_memory`）；`battery` 在没有电池硬件时仍为 ON 但不渲染，面板标为 `N/A`；
  可用 Bottom-right Status 面板或直接编辑 JSON 修改；
- Linux 已支持 CPU（`/proc/stat`）、network（`/proc/net/dev` + `/proc/net/route`）、
  IP（默认路由接口或首个物理接口的 IPv4）、RAM（`/proc/meminfo`）、memory（原生
  `tmux`+`ps` 缓存，自动回退，无需 `mem_usage_cache.py`）、load、disk、battery、
  uptime；
- `plain` 等非 agent 模式不使用这些模块。

## 10. Linux 补丁（相对上游 `.config/agent-tracker`）

保留这些修复，合并上游时不要回退：

1. `startTask` 新任务 key 修复（多任务不互相覆盖）；
2. `finish_task` 支持 `-quiet`，且 `sendTrackerCommand` 传递 `Quiet`；
3. 新增 `clear_tasks`；
4. `requireSessionWindow` 在 pane/window 已消失时保留传入 ID，dead-pane delete 可用；
5. Linux 通知链 + WSL 支持（`cmd/tracker-server/notification.go`）；
6. `statusRefreshAsync` 忽略 `no current client`；
7. tmux server 重启清理（`@agent_tracker_server_id`）与 prune/reset 脚本；
8. SIGTERM 干净退出（systemd 不再显示 FAILURE）；
9. Activity Monitor Linux 采集：RSS 来自 `ps`，网络与监听端口来自 `ss`（移除对 macOS
   `top`/`nettop` 的 Linux 依赖），并修复 `--mode activity` 首次刷新丢失、刷新过程中
   重开面板不启动 tick、内容高度超出终端一行的问题；
10. tmux right-status Linux 后端：CPU `/proc/stat`、网络 `/proc/net/dev` +
    `/proc/net/route`、主 IP（默认路由接口/首个物理接口 IPv4）、系统 RAM
    `/proc/meminfo`、内存原生 `tmux list-panes`+`ps` 汇总并写入
    `/tmp/tmux-mem-usage.json`；新增 load/ip/ram/disk/battery/uptime 模块（无数据
    自动隐藏）；macOS 行为保留（RAM 用 `hw.memsize`+`vm_stat`）；
11. 跨平台剪贴板：palette/todos/activity/`agent clip` 本地读写按
    `wl-*` → `xclip` → `xsel` → `pbpaste`/`pbpaste` → WSL `powershell.exe` 回退；
12. LLM quotas secret：优先环境变量，其次 `~/.config/setup/secrets.env`（或
    `SETUP_SECRETS_FILE`），macOS 再回退 Keychain；
13. 浏览器控制 Linux：自动发现 Playwright Chromium / PATH 中 Chrome/Chromium，Linux
    直接启动并走 CDP 标签激活/当前页查询，截图压缩在无 `sips` 时使用 Go 原生 JPEG
    缩放；macOS 保持 Chrome for Testing + AppleScript；
14. 移除 `lsof` 强依赖：端口监听检查使用 `/proc/net/tcp*` 与 `ss`，进程 cwd 读取
    `/proc/<pid>/cwd`（回退 `lsof`）；`ensure-server.sh` 适配 util-linux `script`
    语法；`sqlite3` CLI 加入 apt 清单用于 OpenCode session 查询。

## 11. 故障排查

```bash
# 服务
systemctl --user status agent-tracker-server
journalctl --user -u agent-tracker-server -n 50 --no-pager

# 二进制
ls -l ~/.config/agent-tracker/bin/
~/.config/agent-tracker/bin/agent tracker state

# 任务/缓存
cat /tmp/tmux-tracker-cache.json 2>/dev/null | jq .
cat ~/.config/agent-tracker/run/settings.json 2>/dev/null

# OpenCode 插件日志
AGENT_TRACKER_DEBUG=1  # 重启 OpenCode 服务后写 /tmp/agent-tracker-plugin.log
```

更多见 [troubleshooting.md](./troubleshooting.md)。

## 12. 测试

```bash
cd ~/.config/agent-tracker
go test ./...
```

- `test/docker/` 提供 Linux Docker 环境下的 tmux/TUI 与 visual 测试；
- 注意：`cmd/agent` 的 Board panel 测试依赖 `~/base` 数据；在无该数据的机器上
  `TestCursorReachesEveryRow` 会失败（上游同样如此），不影响 tracker/通知路径。

## 13. 已知限制

- tasks 主要保存在服务内存中；服务重启会清空当前任务；
- `goals/todos` 是文件持久化；`board`/`memory`/`quotas` 面板依赖个人数据源
  （`~/base`、本地服务），不是 setup Linux 默认功能；
- `agent browser` 在 Linux 需要可用的 Chrome/Chromium（Playwright 缓存或 PATH）与图形/
  显示环境；无显示服务器的纯 headless 环境需自行配置虚拟显示；
- `agent clip` 远端命令假定 SSH 主机有 `pbpaste`/`pbcopy`（默认 `dmini` 为 macOS），
  Linux 本地读写已跨平台；
- `agent start` 工作区管理依赖 git/opencode/tmux、`sqlite3` CLI 与仓库配置，非核心路径；
- 上游 board/timeline/Apple Reminders 改动不适用于本仓库。
