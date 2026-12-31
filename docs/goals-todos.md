# Goals / Threads / Todos 使用指南

本文详细说明 agent-tracker 的 goals/threads/todos 工作流：概念、数据、CLI、
palette 操作、与 tmux work-status 的关系，以及常见问题。

相关文档：[agent-tracker.md](./agent-tracker.md)、[tmux.md](./tmux.md)、
[keybindings.md](./keybindings.md)、[troubleshooting.md](./troubleshooting.md)。

## 1. 先分清两层数据

| 层 | 对象 | 谁创建 | 存储 | 显示 |
|---|---|---|---|---|
| **Agent 任务** | tracker task / turn | **自动**：OpenCode 插件、Codex MCP + notify、tmux 手动命令 | tracker-server 内存 + `agent tracker state` | session/window 图标（🔔/⏳/❌/❓）、palette Tracker |
| **规划数据** | goal / thread / todo | **你手动创建**（或把 draft promote） | `~/.cache/agent/goals.json`、`~/.cache/agent/todos.json` | palette Goals/Todos、`*+work` 模式的 work-status 行 |

关键点：

- **你不需要手动编写 tracker 任务**：在 tmux pane 里运行 OpenCode/Codex 时会自动
  `start_task`/`finish_task`；
- **goal/thread/todo 是你的规划层**，不创建就不会在 work-status 里显示；
- **draft** 是自动产生的：某个 window 有 tracker 活动但还没有正式 thread 时，
  Goals 视图里显示为 `[draft]`，可将它 promote 成 thread；
- `agent tmux right-status`（`agent` 模式）只显示硬件/系统/会话模块
  （cpu、load、network、ip、ram、disk、battery、uptime、host、jobs、scratch 等），
  **不显示 goals/todos/tracker 摘要**；goals/todos 显示在 `*+work` 模式的
  第 0 行 `agent tmux work-status`。

## 2. 数据模型

### Goal

- 可嵌套容器（可包含 sub-goal / thread）；
- 有 id、title、parent、order；
- 删除 goal 会级联删除子 goal，并把其中的 thread **解除绑定**（不删除 thread）。

### Thread

- 一个 window 的工作单元（leaf）；可有 `goal_id`、`blocked_by`、`done`；
- window-bound thread 的生命周期跟随 window：
  - window 关闭后，打开 Goals 视图会自动 `reap` 已不存在 window 的 thread
    及其 window todos（也可手动 `agent goal reap`）；
  - 也可用 `agent goal cleanup-window --window @N` 清理指定 window；
- window-less（planned）thread 可在 Goals 中创建，之后绑定到 window；
- 同一个 window 只绑定一个 thread：`promote`/`bind` 到已被占用的 window 时，
  原 thread 会被解绑（不会删除）；
- 状态（计算得出）：`⠋ running`（braille spinner）、`ready`、`⛔ blocked`、
  `✓ done`、`planned`。

### Todo

- window scope：归属某个 window（显示在 work-status 的 todo 计数/预览中）；
- global scope：全局列表（不显示在任何 window 的 work-status）；
- 字段：`title`、`done`、`priority`（1/2/3，默认 2）；
- 当前**只有 palette 可以添加/编辑/删除**，CLI `agent todos` 是只读列表。

### 数据文件

```text
~/.cache/agent/goals.json    # goals + threads
~/.cache/agent/todos.json    # global + per-window todos
~/.local/state/op/lastmsg_*  # work-status 的 last user message（setup 暂未写入）
~/.config/agent-tracker/run/agents.json  # agent start 的 worktree 注册表
```

检查：

```bash
A=~/.config/agent-tracker/bin/agent
$A goal list
$A todos --all --open
$A tracker state
```

> 不要手改 JSON 作为常规操作；用 palette/CLI，避免破坏格式。读取/排查可以
> `cat`/`jq`。

## 3. 快速上手

### 3.1 给当前窗口创建 goal + thread

在 tmux 内（或显式传 `--window @N`）：

```bash
A=~/.config/agent-tracker/bin/agent

# 1) 创建 goal，输出 goal id
$A goal add-goal --title "Ship V2"
# 假设输出：ship-v2

# 2) 给当前 tmux window 创建/复用 thread，并绑定 goal
$A goal set-goal-current --name "drag-drop" --goal ship-v2

# 3) 查看结果
$A goal list
$A goal current-thread
```

创建后 `work-status` 显示：

```text
⌖ Ship V2 › drag-drop
```

注意 `set-goal-current` 的命名规则：

- 窗口**没有** thread 时创建新 thread，`--name` 用作新 thread 名；
- 窗口**已有** thread 时只更新 goal，**不会**改已有 thread 的名字；
  改名用 `agent goal rename-current --name "drag-drop"`；
- 例如当前窗口已有无 goal 的 thread `bash`，先绑定 goal 会显示
  `⌖ Ship V2 › bash`；再执行 `rename-current --name "drag-drop"` 后变成
  `⌖ Ship V2 › drag-drop`。

### 3.2 添加 todo

在 tmux 中按 `M-t` 打开 Todos：

```text
a       添加 todo（当前 scope）；输入标题后 Enter
K       添加并置顶
Space   切换完成
E       编辑
d / x   删除（需要确认）
1/2/3   设置优先级 1/2/3
j / k   上下移动（兼容 u / e）
h / l   在 window pane 与 GLOBAL pane 之间移动（兼容 n / i）
Tab     在 WINDOW 与 ALL WINDOWS pane 之间切换
N       从 GLOBAL 把选中 todo 移到当前 window
I       从 window/all-windows 把选中 todo 移到 GLOBAL
c       显示/隐藏 completed
Ctrl-U/E 重排
Enter   跳到 todo 所属 window/pane（global todo 没有目标）
Esc     关闭
```

添加 window 级 todo 后，work-status 会显示：

```text
⌖ Ship V2 › drag-drop  󰎚 1  󰁔 write docs
```

### 3.3 查看 work-status

```bash
$A tmux work-status 160 @0 dev 1 bash
```

显示组成：

| 部分 | 来源 | 条件 |
|---|---|---|
| `⌖ goal › thread` | `goals.json` 中该 window 的 thread + goal 路径 | 有 thread/draft；无 goal 时回退 thread/draft 名；没有 thread/draft 才为空 |
| `󰎚 N` | 该 window 的未完成 todo 数 | 有 window todo |
| `󰁔 title` | 第一条未完成 todo | 有 window todo |
| `󰅻 lastmsg` | `~/.local/state/op/lastmsg_<sanitized window>` | 文件存在；setup 的 OpenCode 插件当前不写 |
| `󰚩 agent` | `agents.json` 中该 window 的 `agent start` 记录 | 有注册的 worktree agent |

> `work-status` 是两行状态栏的第 0 行（整行），不是右侧那一段。  
> 使用它需要 `*+work` 模式（例如 `byobu+work` / `plain+work` / `agent+work`）。

切换模式：

```bash
~/.setup/tmux/tmux-status/right-status.sh list
~/.setup/tmux/tmux-status/right-status.sh status
~/.setup/tmux/tmux-status/right-status.sh byobu+work
~/.setup/tmux/tmux-status/right-status.sh plain+work
```

## 4. Palette 操作

### 4.1 打开

| 键 | 打开 |
|---|---|
| `M-r` | Goals 视图 |
| `M-t` | Todos 视图 |
| `M-s` | 主 palette（再选 Goals/Todos） |

在 tmux 内也可直接启动（命令行等价）：

```bash
A=~/.config/agent-tracker/bin/agent
$A palette --mode goals
$A palette --mode todos
```

### 4.2 Goals 视图键位

| 键 | 动作 |
|---|---|
| `j` / `k`（兼容 `u` / `e`；`,/.` ±5） | 上下移动 |
| `Alt-J` / `Alt-K`（兼容 `Alt-U` / `Alt-E`） | 同级重排 |
| `h` / `left`（兼容 `n`） | 跳到父 goal / 折叠到父级 |
| `l` / `right` / `>` | 展开/折叠选中 thread/draft 的 todos |
| `Enter` | goal 展开/折叠；bound thread 跳到其 window；planned thread 绑定当前 window；draft/todo 跳到对应 window |
| `f` | 切换 assigned/unassigned 过滤 |
| `r` / `R` | 重命名选中项 / 重命名当前窗口 thread |
| `g` | 给选中项设置 goal（fuzzy picker） |
| `b` | 设置 blocker（选 blocking thread） |
| `m` | 进入 move mode（调整层级/顺序） |
| `p` | promote 选中 draft：进入 goal picker |
| `t` / `T` | 在当前 goal 下添加 planned thread / 顶层 planned thread |
| `a` / `A` | 上下文添加：goal 上为 sub-goal，thread/draft/todo 上为该 window 的 todo；空视图/其它为顶层 goal / `A` 始终新建顶层 goal |
| `o` | 更多操作（可搜索：add goal/sub-goal/thread、rename、set goal、blocker、done、bind/unbind、goto、merge、delete、toggle/delete todo） |
| `D` | 上下文删除/完成：goal 确认后级联删除；window-bound thread 切换 done；planned thread 确认后删除 |
| `d` / `x` | 删除选中 todo |
| `c` / `Space` | todo 切换完成；thread/draft 展开/折叠 todos |
| `y` | 复制选中项标题 |
| `?` | 显示面板内帮助 |
| `Esc` | 返回 palette |

`p` 的 promote 流程：

1. 选中 `[draft]` 按 `p` 进入 goal picker；
2. `Alt-J` / `Alt-K`（或方向键）移动，`Enter` 确认（也可选 `no goal`）；
3. `a` 可在 picker 中直接新建 goal，`Esc` 取消；
4. 确认后 thread 名默认使用 draft 的显示名（通常是 window 名）；
   需要自定义名字时，promote 后按 `r` 重命名，或用 CLI
   `agent goal promote --window @N --name "..." --goal <id>`。

> 空 Goals 视图提示为 `Press A to add a goal`。

### 4.3 Todos 视图键位

Todos 视图有三个 pane：`WINDOW`（当前 window）、`ALL WINDOWS`（其他 window）、
`GLOBAL`（全局）。

| 键 | 动作 |
|---|---|
| `j` / `k`（兼容 `u` / `e`） | 上下移动 |
| `Ctrl-U` / `Ctrl-E` | 重排 todo |
| `h`（兼容 `n`） | 回到上一次的 window pane（`WINDOW`/`ALL WINDOWS`） |
| `l`（兼容 `i`） | 移到 `GLOBAL` pane |
| `Tab` / `Shift-Tab` | 在 `WINDOW` 与 `ALL WINDOWS` 之间切换 |
| `Space` | 切换完成 |
| `a` / `Alt-A` | 添加 todo 到当前 scope |
| `K` | 添加并插到顶部 |
| `E` | 编辑标题 |
| `y` | 复制标题 |
| `d` / `x` | 删除（弹出确认） |
| `1` / `2` / `3` | 设置优先级 |
| `N` | 在 `GLOBAL` pane 时：把选中 todo 移到当前 window |
| `I` | 在 `WINDOW`/`ALL WINDOWS` pane 时：把选中 todo 移到 `GLOBAL` |
| `c` | 显示/隐藏 completed |
| `Enter` | 跳到 todo 所属 window；global todo 没有 tmux 目标 |
| `Esc` | 关闭 |

添加模式中：`Enter` 保存；`Left`/`Right` 或 `Tab` 在 window/global scope 间切换；
`Esc` 取消。在 `GLOBAL` pane 添加会创建 global todo；在 window pane 添加会创建
当前 window 的 todo（只有后者会显示在 work-status）。

## 5. CLI 参考

`A=~/.config/agent-tracker/bin/agent`

### 5.1 `agent goal`

| 命令 | 说明 |
|---|---|
| `goal add-goal --title T [--parent ID]` | 创建 goal/子 goal；输出 goal id |
| `goal delete-goal <ID> --confirm yes` | 级联删除 goal；需要确认 |
| `goal add-thread --name N [--goal ID] [--blocks TID...]` | 创建 planned/window-less thread；`--blocks` 可重复；输出 thread id |
| `goal rename --thread ID --name N` | 重命名指定 thread |
| `goal rename-current [--window @N] --name N` | 重命名当前窗口 thread；窗口无 thread 时先创建 |
| `goal set-goal --thread ID --goal ID` | 给 thread 设 goal（`--goal ""` 解绑） |
| `goal set-goal-current [--window @N] [--name N] [--goal ID]` | 给当前窗口创建/复用 thread 并设 goal；`--name` 仅新建 thread 时生效 |
| `goal set-blocker --thread ID --by TID...` | 设置 blocker（可重复 `--by`；会**覆盖**原有 blockers） |
| `goal set-blocker-current [--window @N] --by TID` | 设置当前窗口 thread 的 blocker（单个） |
| `goal done --thread ID [--undo]` | 标记 thread done / 取消 done |
| `goal delete-thread <TID>` | 按 id 删除 thread；palette 只允许删 planned thread，window-bound thread 通常由 `reap`/`cleanup-window` 清理 |
| `goal bind --thread ID --window @N` | 把 planned thread 绑定到 window；原绑定该 window 的 thread 会被解绑 |
| `goal unbind --thread ID` | 解除 thread 的 window 绑定 |
| `goal merge --source TID --target TID` | 合并 thread（source 被吸收并删除） |
| `goal promote [--window @N] [--name N] [--goal ID] [--bind TID]` | 把 draft promote 为新 thread，或用 `--bind` 绑定已有 planned thread |
| `goal revive [--window @N] [--name N]` | 把该窗口已 done 的 thread 恢复为未完成，可同时改名 |
| `goal cleanup-window --window @N` | 删除该窗口 thread 及 window todos（`--window` 必填） |
| `goal current-thread [--window @N]` | 输出当前窗口 thread id（无则空） |
| `goal pick goals\|threads` | 输出 fzf 可用的 goal/thread 列表（内部 helper） |
| `goal reap` | 清理 window 已不存在的孤儿 thread 及其 window todos |
| `goal list` | 列出 goals/threads/drafts |

支持 `--window` 的当前窗口命令（`rename-current`、`set-goal-current`、
`set-blocker-current`、`current-thread`、`promote`、`revive`）在 tmux 内可省略
`--window`；在 tmux 外需显式指定。`bind`、`cleanup-window` 始终需要 `--window`。

### 5.2 `agent todos`

只读列表：

```bash
$A todos [--window @N] [--global] [--all] [--open] [--json]
```

- 不在 tmux 中时需传 `--window`/`--global`/`--all`；
- **没有** `todos add/edit/delete` CLI；添加/编辑/删除请用 `M-t` palette。

### 5.3 `agent tracker command`（自动任务，区别于 goals/todos）

```bash
SID=$(tmux display-message -p '#{session_id}')
WID=$(tmux display-message -p '#{window_id}')
PID=$(tmux display-message -p '#{pane_id}')

$A tracker command -session-id "$SID" -window-id "$WID" -pane "$PID" \
  -summary "test task" start_task
$A tracker state

$A tracker command -session-id "$SID" -window-id "$WID" -pane "$PID" \
  -summary "done" -quiet finish_task
$A tracker command -session-id "$SID" -window-id "$WID" -pane "$PID" acknowledge
```

- 这是 tracker task，不是 goal/todo；
- 开始后 session/window 图标显示 ⏳，finished 未读显示 🔔，acknowledge 后消失。

## 6. 典型流程

### 6.1 用 OpenCode/Codex 自动产生 draft

1. 在 tmux pane 中运行 OpenCode TUI 或 Codex；
2. agent 开始/结束时插件/MCP/notify 自动 `start_task`/`finish_task`；
3. 如果该 window 还没有 thread，`M-r` Goals 里会出现 `[draft]`；
4. 选中 draft 按 `p`，在 goal picker 中选 goal（或 `no goal`，`a` 可新建 goal），
   `Enter` promote；
5. promote 后 work-status 开始显示该 thread（有 goal 时显示完整路径）；
6. 可选：选中 thread 按 `b` 设 blocker，按 `r` 改名，按 `D` 标记 done。

默认 thread 名取 draft 显示名（通常是 window 名）；需要自定义名字：

```bash
# 方式 A：promote 后重命名
$A goal rename-current --name "drag-drop"

# 方式 B：直接用 CLI promote
$A goal promote --window @0 --name "drag-drop" --goal ship-v2
```

### 6.2 手动创建 goal/thread

```bash
$A goal add-goal --title "Ship V2"
$A goal add-goal --title "Board UX" --parent ship-v2
$A goal add-thread --name "drag-drop" --goal board-ux
$A goal bind --thread th_xxx --window @1   # 若已有 planned thread
```

或者直接对当前窗口：

```bash
$A goal set-goal-current --name "drag-drop" --goal board-ux
```

`add-thread` 创建的是不带 window 的 planned thread；绑定后 `work-status` 才会
在当前窗口显示它。若目标 window 已绑定另一个 thread，`bind` 会把原 thread 解绑。

### 6.3 blockers / move / done

```bash
$A goal set-blocker --thread th_2 --by th_1
# 多个 blocker：
$A goal set-blocker --thread th_2 --by th_1 --by th_3

$A goal done --thread th_2
$A goal done --thread th_2 --undo
```

- blocker 用 thread id，不是 goal id；
- `set-blocker` 是覆盖语义：只保留这次传入的 `--by` 列表；
- `D` 在 Goals 视图：goal 是确认后级联删除；window-bound thread 是切换 done；
  planned thread 是确认后删除；
- palette 不允许直接删除 window-bound thread；window 关闭后由 `reap` 或
  `agent goal cleanup-window --window @N` 清理；
- 需要调整层级/顺序用 Goals 视图的 `m`（move mode）或 `Alt-J`/`Alt-K`（兼容 `Alt-U`/`Alt-E`）。

### 6.4 添加 todo 并显示

```text
M-t
a
输入 "write docs"，Enter
```

```bash
$A todos --window @0 --open
$A tmux work-status 160 @0 dev 1 bash
```

## 7. 为什么 work-status 为空

按顺序检查：

1. **当前模式不是 `*+work`**：`right-status.sh status`；默认 `plain` 不显示
   work-status 行；
2. **当前 window 没有 thread/draft**：`$A goal current-thread`、`$A goal list`；
   用 `set-goal-current` 或 palette 创建；
3. **有 thread 但没有 goal**：会回退显示 thread 名；要显示 goal 路径需
   `set-goal --goal <id>`；
4. **没有 window todo**：`$A todos --window @0 --open`；用 `M-t` 添加；
   global todo 不计入 window work-status；
5. **lastmsg 为空**：setup 的 OpenCode 插件不写 `~/.local/state/op/lastmsg_*`；
   属于已知限制；
6. **agent work 状态为空**：只有 `agent start` 注册的 worktree agent 才显示；
   普通窗口为空是正常的；
7. **没有 tracker 图标**：`$A tracker state` 为空时正常；需要测试可手动
   `start_task`，或看 palette 的 Tracker 面板。

## 8. 已知限制/设计决定

- `agent tmux right-status` 不显示 tasks/goals/todos；
- 当前没有 `agent todos add` CLI；
- `lastmsg_*` 未由 setup OpenCode 插件写入；
- `agent` work 状态仅 `agent start` worktree 注册表；
- palette 不提供删除 window-bound thread 的入口；关闭 window 后由 `reap` 或
  `cleanup-window` 清理（CLI `goal delete-thread <TID>` 可按 id 删除）；
- goal 删除是级联，但会解除 thread 绑定而不是删除 thread；
- `work-status` 的 `⌖` 标签为 `goal path › thread name`，无 goal 时回退到
  thread/draft 名；
- `agent-config.json` 的 `status_right` 只影响 `agent` right-status 模式，
  不影响 work-status。
