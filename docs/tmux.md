# tmux

## 1. 当前配置要点

配置文件：仓库根 `.tmux.conf`（软链到 `~/.tmux.conf`）。
旧版 `tmux/.tmux.conf` 是未链接的遗留副本，不是当前配置。

| 项 | 当前值 |
|---|---|
| prefix | `C-x`（`unbind c-b`，`set -g prefix c-x`） |
| 终端/真彩色 | `default-terminal "tmux-256color"`；`terminal-overrides ",*256col*:Tc"` |
| 透传 | `allow-passthrough on` |
| 鼠标 | 默认 `mouse off`；prefix `M` 开启 / prefix `m` 关闭 |
| base index | `base-index 1`、`pane-base-index 1` |
| window 编号 | `renumber-windows on`：关闭中间 window 后自动重排为连续编号（仍从 1 开始）；内部 `window_id`（如 `@3`）不变，agent-tracker/hooks 仍按稳定 ID 关联 |
| history-limit | 20000 |
| 其他 | `focus-events on`、`extended-keys on`、`escape-time 0`、`repeat-time 300`、`detach-on-destroy off`、`exit-empty on` |
| 自动重命名 | `automatic-rename off`、`allow-rename off` |
| 退出/标题 | `set-titles off` |
| 状态栏 | 可切换 profile（默认 `plain`）：minimal / plain / rainbarf / byobu / agent / `*+work`；见 §3 |
| 剪贴板 | `set-clipboard off`，脚本同时写 tmux buffer 和系统剪贴板；`update-environment` 同步 `WAYLAND_DISPLAY`/`DISPLAY`，Wayland 工具失败自动回退 X11/WSL；`wl-copy` 使用默认 UTF-8 文本 MIME 以兼容 XWayland/xclip |
| TPM | 未启用（按决策跳过） |

## 2. Hooks 与 agent-tracker 联动

当前 `.tmux.conf` 注册的 hooks：

| Hook | 动作 |
|---|---|
| `client-attached` | `acknowledge` 当前 pane；`prune_tracker_tasks.sh`；`reset_tracker_on_new_server.sh` |
| `after-select-pane` | `acknowledge`；`agent tmux on-focus`；清除 window `@unread` |
| `pane-exited` / `pane-died` | `prune_tracker_tasks.sh`（清理死 pane 任务；`pane-died` 覆盖 `remain-on-exit` 场景） |
| `after-select-window` | 运行项目 `on-tmux-window-activate.sh`（见下）；`acknowledge`；清除 `@unread`；`prune_tracker_tasks.sh` |
| `client-session-changed` | `acknowledge`；清除 `@unread` |
| `session-created` | `reset_tracker_on_new_server.sh`；`prune_tracker_tasks.sh` |

说明：

- `reset_tracker_on_new_server.sh` 用 `@agent_tracker_server_id` 记录 tmux server
  PID；新 server 创建时调用 `agent tracker command clear_tasks`，避免 tmux ID
  重用导致幽灵任务。
- `prune_tracker_tasks.sh` 用 `tmux list-panes -a` 检查所有 tracker 任务，
  删除 pane 已不存在/已 dead 的任务；无 pane 时不删除（避免启动竞态）。
- `agent tmux on-focus` 用于 `agent start` 的 worktree/agent 注册表；没有注册表时
  是 no-op。
- 项目激活脚本：`check_and_run_on_activate.sh` 在 `after-select-window` 时查找
  当前目录或父目录的 `on-tmux-window-activate.sh` 并执行。

## 3. 状态栏

tmux 右侧状态栏支持**按机器切换 profile**，由
`tmux/tmux-status/right-status.sh` 统一应用；`.tmux.conf` 末尾通过
`run-shell` 调用它，所以不需要每次改 `.tmux.conf`。

### 3.1 切换方式

```bash
~/.setup/tmux/tmux-status/right-status.sh list
~/.setup/tmux/tmux-status/right-status.sh status
~/.setup/tmux/tmux-status/right-status.sh minimal
~/.setup/tmux/tmux-status/right-status.sh plain
~/.setup/tmux/tmux-status/right-status.sh rainbarf
~/.setup/tmux/tmux-status/right-status.sh byobu
~/.setup/tmux/tmux-status/right-status.sh agent
~/.setup/tmux/tmux-status/right-status.sh work          # = plain+work / status2
~/.setup/tmux/tmux-status/right-status.sh byobu+work
~/.setup/tmux/tmux-status/right-status.sh rainbarf+work
~/.setup/tmux/tmux-status/right-status.sh agent+work
```

- 模式保存在 `~/.config/tmux/right-status.mode`（遵循 `$XDG_CONFIG_HOME`）；
  这是机器本地文件，不纳入仓库；
- 优先级：CLI 参数 > `TMUX_RIGHT_STATUS_MODE` 环境变量 > mode 文件 > `plain`；
- 在 tmux 内切换立即生效；tmux 未运行时只保存，下次启动生效；
- re-source `.tmux.conf` 会重新应用当前模式；
- 直接运行 `~/.setup/tmux/tmux-status/right-status.sh`（无参数）用于 tmux 启动时应用。

### 3.2 可选模式

| 模式 | 右侧/状态栏内容 | 行数 | interval | right-length | 依赖 |
|---|---|---|---|---|---|
| `minimal` | `#S` + `%H:%M`；纯 tmux format，窗口格式无图标/脚本 | 1 | 10 | 30 | 无 |
| `plain`（默认） | session 任务图标 + `right.sh` host（`TMUX_RAINBARF=0`）+ 时间 | 1 | 2 | 140 | 无 |
| `rainbarf` | session 图标 + `right.sh` host+rainbarf（`TMUX_RAINBARF=1`）+ 时间 | 1 | 2 | 170 | `rainbarf` |
| `byobu` | session 图标 + `byobu-status tmux_right` + 时间 | 1 | 5 | 170 | `byobu` |
| `agent` | session 图标 + `agent tmux right-status` + 时间 | 1 | 5 | 170 | agent-tracker |
| `plain+work`（别名 `work`/`status2`） | 第 0 行 `agent tmux work-status`；第 1 行 `plain` | 2 | 2 | 170 | agent-tracker |
| `rainbarf+work` | 第 0 行 work-status；第 1 行 `rainbarf` | 2 | 2 | 170 | `rainbarf` + agent-tracker |
| `byobu+work` | 第 0 行 work-status；第 1 行 `byobu` | 2 | 5 | 170 | `byobu` + agent-tracker |
| `agent+work` | 第 0 行 work-status；第 1 行 `agent` | 2 | 5 | 170 | agent-tracker |

补充：

- `minimal` 不能加 `+work`（会报错）；它是状态栏级最小化，不调用
  `left.sh`/`right.sh`/`session_task_icon`/`window_task_icon` 等外部命令；
  hooks 仍在焦点/启动时执行（不是每 2 秒刷新）；
- 本机已安装 `rainbarf` 1.6；其他机器需要
  `brew install rainbarf`；`byobu` 当前也已安装；
- `plain` 默认**不启用 rainbarf**（即使已安装）；需要 rainbarf 时显式切换
  `rainbarf` 或 `rainbarf+work`；
- `agent`/`agent+work` 的模块由
  `~/.config/agent-tracker/agent-config.json` 的 `status_right` 控制（也可用 palette
  `M-s` → `Bottom-right Status` 切换）；当前实际启用 `cpu`/`load`/`network`/`ram`/
  `disk`/`battery`/`jobs`/`scratch`，关闭 `ip`/`memory`/`flash_moe`/`host`/`uptime`/
  三个 memory totals（`battery` 无电池硬件时自动隐藏，面板标为 `N/A`）；Linux 下
  CPU 来自 `/proc/stat`、网络来自 `/proc/net/dev` + `/proc/net/route`、主 IP 取默认
  路由接口或首个非回环物理接口的 IPv4、RAM 来自 `/proc/meminfo`、tmux 内存由
  `tmux`+`ps` 原生汇总（无需 `mem_usage_cache.py`）、load/disk/battery/uptime 来自
  `/proc/loadavg`、`df -Pk`、`/sys/class/power_supply`、`/proc/uptime`，macOS 继续使用
  `top`/`netstat`/`route`/`sysctl`/`pmset`/`df`，RAM 使用 `hw.memsize`+`vm_stat`；
- `work` 行显示 `⌖ goal path › thread name`（无 goal 时回退到 thread/draft 名称）、
  todo 数量/预览、last user message、agent 状态；setup 的 OpenCode 插件目前不写
  `lastmsg_*`，所以 last message 部分可能为空；goal/todo 有数据时才显示。
  无任何 thread/draft 时该行才为空。完整用法见
  [goals-todos.md](./goals-todos.md)。

### 3.3 默认 `plain` 的右侧内容

```tmux
#(~/.setup/tmux/tmux-status/session_task_icon.sh "#{session_id}")#(TMUX_RAINBARF=0 ~/.setup/tmux/tmux-status/right.sh) #[fg=green][#[fg=cyan]%Y-%m-%d %H:%M:%S#[fg=green]]
```

- `right.sh` 显示 host（`TMUX_RAINBARF=0` 时不带 rainbarf），宽度小于
  `TMUX_RIGHT_MIN_WIDTH`（默认 90）时整段隐藏；
- 右端显示日期时间。

`status-left` 在非 minimal 模式下：

```tmux
#(~/.setup/tmux/tmux-status/left.sh #{q:session_id} #{q:session_name} #{q:client_width} #{q:status-bg})
```

- 列出所有 session（过滤 `scratch`），当前 session 高亮；
- 窄终端（< `TMUX_LEFT_NARROW_WIDTH`，默认 80）显示序号；
- 显示 session 级任务图标（见下）。

`window-status-format` / `window-status-current-format`：

- 非 minimal：显示 `#I-#W` + `window_task_icon.sh` 图标；
- minimal：纯 tmux 格式 `#I-#W` / powerline 样式，无外部命令。

### 3.4 `status 2` / work-status 的实现

`*+work` 模式会设置：

```tmux
set -g status 2
set -g status-format[0] '#[bg=#232530,fill=#232530]#(~/.config/agent-tracker/bin/agent tmux work-status "#{client_width}" "#{window_id}" "#{session_name}" "#{window_index}" "#{window_name}")#[default]'
set -g status-format[1] <status-format-normal.txt 内容>
```

- `status-format[1]` 的普通格式保存在
  `tmux/tmux-status/status-format-normal.txt`（来自 `.config` 的
  `status-format[1]`），保证两行状态下第 1 行仍有正常的 left/window/right；
- 非 `*+work` 模式会恢复 `status on`、`status-format[0]` 为普通格式，
  `status-format[1]` 也设为普通格式，避免残留 work-status 行；
- 默认 `status-bg black`、`status-fg cyan`、`status-justify centre`；
- `window`/`session` 图标脚本依赖 `tracker_cache.sh`、jq；minimal 模式下不使用。

### 任务图标含义

| 图标 | 含义 |
|---|---|
| `⏳` | 任务进行中或 pane 正在被 watch |
| `🔔` | 有已完成但未 acknowledge 的任务 |
| `❌` | watch 失败/出错 |
| `❓` | `@op_question_pending` 为真（等待回答） |

数据来源：

- `tracker_cache.sh`：调用 `agent tracker state` 写 `/tmp/tmux-tracker-cache.json`
  （2 秒内复用，mkdir 锁）；
- `session_task_icon.sh`：直接调用 `agent tracker state` 查当前 session；
- `window_task_icon.sh`：优先读取 `@unread`/`@watching` 等 tmux 变量，再查缓存。

## 4. 脚本清单

### 4.1 当前被配置引用/生效的脚本

| 脚本 | 用途 |
|---|---|
| `copy_to_clipboard.sh` | copy-mode `y`：写 tmux buffer + 系统剪贴板（按 `WAYLAND_DISPLAY`/`DISPLAY` 选择 wl-copy/xclip/xsel，失败自动回退 pbcopy/powershell.exe） |
| `paste_from_clipboard.sh` | root `C-y`：读系统剪贴板 → tmux buffer → `paste-buffer -p -d`（按环境选择 pbpaste/wl-paste/xclip/xsel/powershell.exe，失败自动回退） |
| `rename_session_prompt.sh` | prefix `.`：提示输入新 session label，调用 `session_manager.py rename` |
| `new_session.sh` | prefix `n`：创建新 session，`session_manager.py ensure` 重新编号，切换过去 |
| `toggle_orientation.sh` | prefix `Space`：在两个 pane 之间切换垂直/水平/平铺布局 |
| `update_theme_color.sh` | 配置加载时读取 `TMUX_THEME_COLOR`，写入 `@theme_color` 和 active border 颜色 |
| `open_agent_palette.sh` | root `M-s`/`M-r`/`M-t`：`tmux display-popup` 打开 agent palette（可带 `--mode`） |
| `watch_pane.sh` | root `M-w`：监控 pane 当前命令，结束时设置 unread/notify |
| `prune_tracker_tasks.sh` | hooks：清理已死 pane 的 tracker 任务 |
| `reset_tracker_on_new_server.sh` | hooks：新 tmux server 清空旧任务 |
| `check_and_run_on_activate.sh` | `after-select-window`：运行项目激活脚本 |
| `session_manager.py` | 被 `new_session.sh`/`rename_session_prompt.sh` 调用；也支持 `switch`/`move`/`move-window-to` 子命令 |
| `tmux-status/right-status.sh` | 右侧状态栏模式切换/应用（`minimal`/`plain`/`rainbarf`/`byobu`/`agent`/`*+work`） |
| `tmux-status/status-format-normal.txt` | 两行状态栏模式使用的普通 `status-format[1]` 内容 |

### 4.2 存在但当前未被 `.tmux.conf` 绑定/启用的脚本

| 脚本 | 说明 |
|---|---|
| `layout_builder.sh` | 两个 pane 的方向布局工具；当前未绑定 |
| `move_session.sh` | 调 `session_manager.py move left/right`；当前未绑定 |
| `move_window_to_session.sh` | 把当前 window 移动到第 N 个 session；当前未绑定 |
| `switch_session_by_index.sh` | 按 `N-` 前缀切换 session；当前未绑定 |
| `session_created.sh` | 调 `session_manager.py created`；当前 `session-created` hook 未使用它 |
| `pane_starship_title.sh` | 生成带 starship 的 pane 标题；当前 pane-border-format 用内联 `sed`，未使用此脚本 |
| `tmux/tmux-status/ccusage-today.sh` | 缓存 `ccusage-codex daily` 今日数据；当前状态栏未引用 |

> 这些脚本可能来自上游配置，保留但未启用；如需启用请同时更新
> `docs/keybindings.md` 和 `.tmux.conf`。

### 4.3 `session_manager.py`

支持子命令：

```text
ensure            重新按 N-label 连续编号
created           同 ensure（供 session-created 调用）
rename <label>    重命名当前 session 并重新编号
switch <N>        切换到第 N 个 session
move <left|right> 调整当前 session 顺序
move-window-to <N> 把当前 window 移到第 N 个 session 并切换
```

当前绑定：

- `new_session.sh` → `ensure`；
- `rename_session_prompt.sh` → `rename`。

其余子命令通过直接运行脚本/扩展绑定使用。

### 4.4 `tmux.sh`（根仓库脚本）

`~/setup/tmux.sh` 软链为 `~/tmux.sh`。运行它会：

- 若存在 session `pys1024`：直接 attach；
- 否则创建 `pys1024`，包含 `Home`/`Code`/`Debug` 三个窗口和 2x2 分屏，
  并在第一个 pane 启动 `htop`。

## 5. 快捷键

完整 tmux 快捷键（prefix 键与 root 键）见
[keybindings.md](./keybindings.md#tmux)。此处只列最常用：

| 键 | 动作 |
|---|---|
| `C-x` + `n` | 新建 session |
| `C-x` + `,` / `.` | 重命名 window / session |
| `C-x` + `2` / `3` | 垂直/水平 50% 分屏 |
| `C-x` + `W` / `S` / `V` | choose-tree / 移动 pane |
| `C-x` + `x` | 确认后 kill session |
| `C-x` + `C-g` | 切换 synchronize-panes |
| `C-x` + `Space` | 切换布局方向 |
| `C-x` + `P` | 切换 tracker 通知 |
| `C-x` + `R` | 重载配置 |
| `M-s` / `M-r` / `M-t` | 打开 palette / goals / todos |
| `M-m` / `M-M` | 跳到最近通知 pane / 返回原 pane |
| `M-w` / `M-/` | watch pane / scratch |
| `C-x` + `u` / `z` | 切换 unread / 最大化恢复 pane |
| `M-v` | 进入 copy-mode；copy-mode 中 `y` 复制 |
| `M-1..9` | 选择 pane 1…9（Ghostty 已 unbind alt+1..9 透传给 tmux） |

`M-b` / `M-f` 不由 tmux 绑定，保留给 shell/readline 等终端常用快捷键
（backward-word / forward-word）。

## 6. 剪贴板与 scratch

- 复制：copy-mode `v` 开始选择，`y` 复制；同时写 tmux buffer 和系统剪贴板；
- 粘贴：root `C-y`；按 `WAYLAND_DISPLAY`/`DISPLAY` 优先 `wl-*`/`xclip`/`xsel`，失败回退
  `pbpaste`/`powershell.exe`；`update-environment` 包含 `WAYLAND_DISPLAY`/`DISPLAY`；
- `set-clipboard off` 避免 tmux 直接接管 OSC52；脚本负责两种剪贴板；
- scratch：root `M-/` 调 `agent tmux scratch --client ...`（见 agent-tracker.md）；
- `watch_pane.sh`：`M-w` 打开/关闭；结束时设置 `@unread` 并尝试通知。

## 7. 已知限制/未启用项

- 未启用 TPM/tmux-resurrect/continuum（按决策跳过）；
- 鼠标默认关闭；
- prefix 为 `C-x`，不是上游 `.config` 的 `C-s`；
- `M-1..9` 在 setup 中是选择 pane（`selectp`），不是选择 window；
  `M-!..(` 才是选择 window；`M-1..9` 仍会占用 readline 的 digit-argument 和
  少量补全键，这是按“tmux pane 选择优先”保留的设计；Ghostty 已 unbind
  `alt+1..9` 透传；
- 右侧状态栏默认 `plain`（只 host，不含 rainbarf）；已安装的 `rainbarf` 需要显式
  切到 `rainbarf` 模式才会使用；
- `minimal` 仅最小化状态栏的外部命令调用，hooks 仍在焦点/启动时执行；
- `*+work` 第二行依赖 agent-tracker 的 goals/todos/agent 状态；`lastmsg_*`
  目前 setup 插件不写，可能为空；
- `agent` 模式的 `status_right` 模块由 `agent-config.json` 控制，CPU/网络/IP/RAM/
  tmux 内存及 byobu 风格 load/disk/battery/uptime 已适配 Linux 原生数据源，可用
  `M-s` → `Bottom-right Status` 开关；
- `tmux/.tmux.conf` 为遗留副本，不要编辑它来改当前行为；
- zsh 的 `TERM=screen-256color` 未删除（P1-5 跳过）；如果使用 zsh + tmux-256color，
  建议删除该行。
