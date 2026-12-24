# 快捷键总表

记号：

- `C-x` = Ctrl-x；`M-x` = Alt-x；`Prefix` = tmux prefix = `C-x`。
- tmux 中 `bind M`/`bind m` 是 **Prefix + M/m**（不是 Alt），`bind -n M-*` 才是直接 Alt-*。

## tmux

### Root（无需 prefix，来自 `.tmux.conf` 的 `bind -n`）

| 键 | 动作 |
|---|---|
| `M-s` | 打开 agent palette |
| `M-r` | 打开 palette → Goals |
| `M-t` | 打开 palette → Todos |
| `M-m` | 跳到最近通知的 pane |
| `M-M` | 跳回上一个位置 |
| `M-w` | 打开/关闭 watch pane |
| `M-/` | scratch 终端 |
| `M-v` | 进入 copy-mode（向上滚） |
| `M-o` | 新建 window |
| `M-n` / `M-p` | 下一个 / 上一个 window |
| `M-N` / `M-P` | 下一个 / 上一个 client |
| `M-h` / `M-l` / `M-j` / `M-k` | 向左/右/下/上调整 pane 大小 3 格 |
| `M-1` … `M-9` | 选择 pane 1…9（`selectp`） |
| `M-!` `M-@` `M-#` `M-$` `M-%` `M-^` `M-&` `M-*` `M-(` | 选择 window 1…9（`selectw`） |
| `C-y` | 读取系统剪贴板并粘贴到当前 pane（Wayland/X11/WSL 自动回退） |

> 注意：setup 中 `M-1..9` 是选择 **pane**，`M-!..(` 才是选择 **window**；
> 与上游 `.config` 不同。
>
> tmux **不绑定** `M-b` / `M-f`，保留给 shell/readline 等终端通用快捷键
> （backward-word / forward-word）；unread 切换改用 `Prefix u`，pane 最大化改用
> `Prefix z`。

### Prefix（`C-x` 之后）

| 键 | 动作 |
|---|---|
| `n` | 新建 session（`new_session.sh`，自动编号 `N-label`） |
| `,` | 重命名 window |
| `.` | 重命名 session（`rename_session_prompt.sh`） |
| `2` | 垂直 50% 分屏 |
| `3` | 水平 50% 分屏 |
| `W` | choose-tree -Z |
| `S` | choose-tree move-pane 垂直 |
| `V` | choose-tree move-pane 水平 |
| `b` | 列出 paste buffers |
| `p` | 粘贴 tmux buffer |
| `C-g` | 切换 synchronize-panes |
| `x` | 确认后 kill 当前 session |
| `Space` | 切换当前 2 pane 布局方向 |
| `P` | 切换 tracker 通知开关 |
| `u` | 切换当前 window unread 标记 |
| `z` | 最大化/恢复当前 pane（`resize-pane -Z`） |
| `M` / `m` | 打开 / 关闭鼠标 |
| `R` | 重新加载 `~/.tmux.conf` |
| `k` | 进入 copy-mode |

### Copy-mode（vi 模式）

| 键 | 动作 |
|---|---|
| `v` | 开始选择 |
| `y` | 复制选中：写 tmux buffer 并同步系统剪贴板（Wayland/X11 自动回退） |
| `C-v` | 向下翻页 |
| `,` / `.` | 向上 / 向下滚动 |
| `N` / `n` | 反向 / 继续搜索 |

> copy-mode 进入方式：`Prefix k` 或 `M-v`。

## agent palette（`M-s` / `M-r` / `M-t`）

### 当前 `agent-config.json` 键位

| 键 | 行为 |
|---|---|
| `n` / `i` | 左 / 右 |
| `u` / `e` | 上 / 下 |
| `Enter` | 编辑 / 打开 / 执行 |
| `Esc` | 取消 / 返回 |
| `a` | 添加 todo |
| `x` | 切换 todo 完成 |
| `D` | 删除 / 标记 thread done |
| `y` | 确认 |
| `d` | 删除 todo |
| `?` | 帮助 |
| `M-a` / `M-g` / `M-r` | focus AI / Git / Run pane |

### Palette 界面提示键

| 键 | 动作 |
|---|---|
| `Ctrl-U` / `Ctrl-E` | 列表移动 |
| `Ctrl-N` / `Ctrl-I` | 过滤 |
| `Enter` | 运行选中命令 |
| `Esc` | 关闭 palette |
| `?` | 更多快捷键 |

### 启动模式

```bash
agent palette --mode goals      # M-r
agent palette --mode todos      # M-t
agent palette --mode tracker
agent palette --mode activity
agent palette --mode status
agent palette --mode quotas
agent palette --mode memory
agent palette --mode board
```

### Goals 视图（`M-r`）

完整说明见 [goals-todos.md](./goals-todos.md)。

| 键 | 动作 |
|---|---|
| `u` / `e`（`,/.` ±5） | 上下移动 |
| `Alt-U` / `Alt-E` | 同级重排 |
| `n` / `left` | 跳到父 goal / 折叠到父级 |
| `right` / `>` | 展开/折叠选中 thread/draft 的 todos |
| `Enter` | goal 展开/折叠；bound thread 跳到 window；planned thread 绑定当前 window；draft/todo 跳到对应 window |
| `l` | 切换 assigned/unassigned 过滤 |
| `r` / `R` | 重命名选中项 / 重命名当前窗口 thread |
| `g` | 设置 goal（fuzzy picker） |
| `b` | 设置 blocker |
| `m` | 进入 move mode |
| `p` | promote 选中 draft（进入 goal picker；`a` 可新建 goal） |
| `t` / `T` | 添加 planned thread（当前 goal 下）/ 顶层 planned thread |
| `a` / `A` | 上下文添加（goal 上为 sub-goal，thread/draft/todo 上为该 window 的 todo；空视图为顶层 goal）/ 顶层 goal |
| `o` | 更多操作（可搜索） |
| `D` | goal 确认后级联删除 / window-bound thread 切换 done / planned thread 确认后删除 |
| `d` / `x` | 删除选中 todo |
| `c` / `Space` | 切换 todo 完成 / 展开 thread/draft todos |
| `y` | 复制标题 |
| `?` | 显示面板内帮助 |
| `Esc` | 返回 palette |

> 空 Goals 视图提示为 `Press A to add a goal`。

### Todos 视图（`M-t`）

完整说明见 [goals-todos.md](./goals-todos.md)。三个 pane：`WINDOW` /
`ALL WINDOWS` / `GLOBAL`。

| 键 | 动作 |
|---|---|
| `u` / `e` | 上下移动 |
| `Ctrl-U` / `Ctrl-E` | 重排 todo |
| `n` | 回到上一次的 window pane |
| `i` | 移到 `GLOBAL` pane |
| `Tab` / `Shift-Tab` | 在 `WINDOW` 与 `ALL WINDOWS` 间切换 |
| `Space` | 切换完成 |
| `a` / `Alt-A` | 添加 todo（当前 scope） |
| `k` | 添加并插到顶部 |
| `E` | 编辑 |
| `y` | 复制标题 |
| `d` / `x` | 删除（确认） |
| `1` / `2` / `3` | 优先级 |
| `N` | 在 `GLOBAL` pane 时：移到当前 window |
| `I` | 在 `WINDOW`/`ALL WINDOWS` pane 时：移到 `GLOBAL` |
| `c` | 显示/隐藏 completed |
| `Enter` | 跳转到 todo 所属 window |
| `Esc` | 关闭 |

> 当前没有 `agent todos add` CLI；添加/编辑/删除通过 palette 完成。`agent todos`
> 仅用于列出（`--window/--global/--all/--open/--json`）。

## OpenCode（`cli.json`）

| 配置/键 | 值 |
|---|---|
| leader | `ctrl+z` |
| command palette | `ctrl+p` |
| session tab next | `ctrl+tab`、`alt+down` |
| session tab previous | `ctrl+shift+tab`、`alt+up` |
| session tab select 1/2 | `ctrl+1/2`、`<leader>1/2` |
| session tab close | `ctrl+w`、`<leader>w` |
| session tab reopen | `ctrl+shift+t` |
| delete word backward | `ctrl+backspace`、`alt+backspace` |

命令：

- `/update-commit [额外要求]`：调用 `update-commit-agent` amend HEAD 提交说明。

## FZF（`.fzfrc`）

| 键 | 动作 |
|---|---|
| `Ctrl-T` | 选择文件（fd + 预览） |
| `Alt-C` | 选择目录并 cd（tree 预览） |
| `Ctrl-R` | 选择历史命令 |
| `Ctrl-/` | 切换预览窗口（down / hidden） |
| `Ctrl-Y` | 把当前选择/命令复制到剪贴板并退出 |

## Bash / zsh / Vim

| 环境 | 键 | 动作 |
|---|---|---|
| bash | `Ctrl-R` | fzf 历史（fzf 默认） |
| zsh | `Ctrl-G` | lazygit |
| zsh | `Ctrl-N` | lazynpm |
| zsh | fzf 默认键 | `Ctrl-T` / `Alt-C` / `Ctrl-R` |
| Vim | `F5` | `Setup_ExecNDisplay()`：保存、chmod +x、运行当前文件并在 split 中显示输出 |
| Bash | `cd --` | 列出目录栈 |
| Bash | `cd -N` | 跳到目录栈第 N 项 |

## Yazi

常用键（完整见 `.config/yazi/keymap.toml`）：

| 键 | 动作 |
|---|---|
| `i` / `Enter` | 智能进入（smart-enter） |
| `S` | 启动 shell（block/confirm） |
| `q` / `Q` | 关闭当前 tab/退出；不写 cwd-file 退出 |
| `R` | 刷新 |
| `u` / `e` | 上 / 下移动 |
| `U` / `E` | 上 / 下 5 行 |
| `gg` / `G` | 顶部 / 底部 |
| `n` / `N` / `I` | 回父目录 / 后退 / 前进 |
| `Space` | 切换选择并下移 |
| `v` / `V` | visual mode / unset visual |
| `Ctrl-P` | fzf 跳转 |
| `z o` | zoxide 跳转 |
| `F` | ripgrep 搜索内容 |
| `f` / `/` / `?` | filter / find next / find previous |
| `Ctrl-G` | 打开 lazygit |
| `;` / `:` | shell（interactive / block） |
| `z h` | 切换隐藏文件 |
| `r` | 选择打开方式 |
| `T` / `M` | 创建文件 / 目录 |
| `c w` / `k` / `a` / `A` | 重命名（不同光标位置） |
| `d d` / `d D` | 剪切 / 永久删除 |
| `y y` / `y p` / `y d` / `y f` / `y n` | 复制文件 / 路径 / 目录 / 文件名 / 无扩展名 |
| `p p` / `p P` / `p l` / `p L` / `p h` | 粘贴 / 强制粘贴 / 绝对软链 / 相对软链 / 硬链 |
| `m s` / `m p` / `m c` / `m m` / `m o` / `m n` | linemode size/perm/btime/mtime/owner/none |
| `o` + 排序键 | 按时间/扩展名/字母/大小等排序 |
| `g r` / `g h` / `g c` / `g i` | 跳到 / / ~ / ~/.config / ~/Github |
| `t u` / `t n` / `t i` / `1-9` | 新 tab / 上/下 tab / 切换 tab |
| `w` | 任务管理器 |
| `~` / `F1` | 帮助 |

## Ranger（自定义键）

| 键 | 动作 |
|---|---|
| `q` / `Q` | 退出 / 强制退出 |
| `;` / `:` | console |
| `V` | 用 nvim 打开当前路径 |
| `T` | 创建文件 |
| `r` | 选择打开方式 |
| `R` | 重新加载目录 |
| `F` | freeze 当前文件 |
| `Ctrl-R` | reset |
| `Ctrl-L` | redraw |
| `Ctrl-C` | abort |
| `Esc` | 回到 normal |

其余使用 ranger 默认 vim 风格键位（`j/k/h/l` 等）。

## Ghostty

| 键 | 动作 |
|---|---|
| `Ctrl-Tab` / `Ctrl-Shift-Tab` | 不拦截，传给 tmux/OpenCode |
| `Ctrl-Shift-T` | 不拦截，传给 tmux/OpenCode |
| `Alt-1` … `Alt-9`（含 `alt+digit_1..9`） | 不拦截，传给 tmux 选择 pane（即使有多个 Ghostty tab） |
| `Alt-b` / `Alt-f` | 不拦截，保留给 shell/readline 等终端快捷键 |
| `Ctrl-Shift-Alt-T` | 新建 Ghostty tab |
| `Ctrl-PageUp` / `Ctrl-PageDown` | 上一个 / 下一个 Ghostty tab |
| `Ctrl-Shift-ArrowLeft` / `Ctrl-Shift-ArrowRight` | 上一个 / 下一个 Ghostty tab |

> Ghostty 默认仍保留部分自身 UI 键（如 `Ctrl-Shift-O/E` 分屏、`Ctrl-Shift-F`
> 搜索、`Ctrl-Enter` 全屏、`Ctrl-Shift-Enter` 缩放 split、`Ctrl-Shift-N/W/Q`
> 等）；它们不与当前 tmux/OpenCode 绑定冲突，需要交给应用时可逐项 `unbind`。

## 备注

- 以上键位来自当前仓库文件：`.tmux.conf`、`.config/agent-tracker/agent-config.json`、
  `.config/opencode/cli.json`、`.config/yazi/keymap.toml`、`.config/ghostty/config`、
  `.config/ranger/rc.conf`。
- tmux 右侧状态栏模式通过
  `~/.setup/tmux/tmux-status/right-status.sh <mode>` 切换，**没有默认快捷键**；
  见 [tmux.md](./tmux.md#3-状态栏)。
- 修改任一快捷键后，需同步更新本文件和对应功能页（见
  [maintenance.md](./maintenance.md)）。
