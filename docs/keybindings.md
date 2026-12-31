# 快捷键总表

记号：

- `C-x` = Ctrl-x；`M-x` = Alt-x；`Prefix` = tmux prefix = `C-x`。
- tmux 中 `bind M`/`bind m` 是 **Prefix + M/m**（不是 Alt），`bind -n M-*` 才是直接 Alt-*。
- 本文同时记录仓库自定义键位与工具**默认仍生效**的常用键位；各工具完整键位仍以 `?`/`~` 帮助和对应配置文件为准。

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
| `M-H` / `M-L` | 上一个 / 下一个 session（`switchc -p` / `-n`；对应左 / 右） |
| `M-h` / `M-l` / `M-j` / `M-k` | 向左/右/下/上调整 pane 大小 3 格 |
| `M-1` … `M-9` | 选择 pane 1…9（`selectp`） |
| `M-!` `M-@` `M-#` `M-$` `M-%` `M-^` `M-&` `M-*` `M-(` | 选择 window 1…9（`selectw`） |
| `C-y` | 读取系统剪贴板并粘贴到当前 pane（Wayland/X11/WSL 自动回退） |

> 注意：setup 中 `M-1..9` 是选择 **pane**，`M-!..(` 才是选择 **window**；
> 与上游 `.config` 不同。
>
> tmux **不绑定** `M-b` / `M-f`，保留给 shell/readline 等终端通用快捷键
> （backward-word / forward-word）；unread 切换改用 `Prefix u`，pane 最大化改用
> `Prefix z`。`M-N` / `M-P` 也不再绑定（避免与终端响应序列冲突），session 切换改用
> 大写 `M-H` / `M-L`（左 / 右）；小写 `M-h` / `M-l` 仍用于调整 pane 大小。

### Prefix（`C-x` 之后，仓库显式绑定）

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

### Prefix 默认仍生效的常用键

| 键 | 动作 |
|---|---|
| `c` | 新建 window |
| `d` | detach 当前 client |
| `%` | 左右分屏（默认 `split-window -h`） |
| `"` | 上下分屏（默认 `split-window -v`） |
| `o` | 切换到下一个 pane |
| `;` | 切换到上一个 pane |
| `q` | 显示 pane 编号 |
| `[` | 进入 copy-mode |
| `]` | 粘贴默认 buffer |
| `s` | 选择 session（`choose-tree`） |
| `&` | 确认后 kill 当前 window |
| `:` | 打开 tmux command prompt |
| `?` | 查看 tmux 当前键位表 |

> `Prefix x`、`Prefix ,`、`Prefix .`、`Prefix Space`、`Prefix b`、`Prefix p` 等已被
> 仓库配置覆盖；以上默认键未在 `.tmux.conf` 中重绑定。

### Copy-mode（vi 模式）

| 键 | 动作 |
|---|---|
| `v` | 开始选择 |
| `y` | 复制选中：写 tmux buffer 并同步系统剪贴板（Wayland/X11 自动回退） |
| `C-v` | 向下翻页 |
| `,` / `.` | 向上 / 向下滚动 |
| `N` / `n` | 反向 / 继续搜索 |
| `Esc` / `q` | 退出 copy-mode（tmux 默认） |
| `Space` | 开始/结束选择（tmux 默认） |

> copy-mode 进入方式：`Prefix k`、`Prefix [` 或 `M-v`。

## agent palette（`M-s` / `M-r` / `M-t`）

### 当前 `agent-config.json` 键位

| 键 | 行为 |
|---|---|
| `h` / `l`（兼容 `n` / `i`） | 左 / 右 |
| `k` / `j`（兼容 `u` / `e`） | 上 / 下 |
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
| `h` / `j` / `k` / `l` | 无文本输入的面板内移动（兼容旧 `n` / `u` / `e` / `i` 与方向键） |
| `Alt-J` / `Alt-K` | 带过滤输入框的列表（主 palette、Agent Actions、Snippets、Goal picker 等）上下移动 |
| `Ctrl-N` / `Ctrl-I` 或方向键 | 过滤输入框光标移动 |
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
| `j` / `k`（兼容 `u` / `e`；`,/.` ±5） | 上下移动 |
| `Alt-J` / `Alt-K`（兼容 `Alt-U` / `Alt-E`） | 同级重排 |
| `h` / `left`（兼容 `n`） | 跳到父 goal / 折叠到父级 |
| `l` / `right` / `>` | 展开/折叠选中 thread/draft 的 todos |
| `Enter` | goal 展开/折叠；bound thread 跳到 window；planned thread 绑定当前 window；draft/todo 跳到对应 window |
| `f` | 切换 assigned/unassigned 过滤 |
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
| `j` / `k`（兼容 `u` / `e`） | 上下移动 |
| `Ctrl-U` / `Ctrl-E` | 重排 todo |
| `h`（兼容 `n`） | 回到上一次的 window pane |
| `l`（兼容 `i`） | 移到 `GLOBAL` pane |
| `Tab` / `Shift-Tab` | 在 `WINDOW` 与 `ALL WINDOWS` 间切换 |
| `Space` | 切换完成 |
| `a` / `Alt-A` | 添加 todo（当前 scope） |
| `K` | 添加并插到顶部 |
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

### Activity Monitor（palette 内 `Alt-W` / 搜索 `activity`）

| 键 | 动作 |
|---|---|
| `j` / `k`（兼容 `u` / `e`；`,/.` ±5） | 上下移动进程 |
| `h` / `l`（兼容 `n` / `i`） | 切换排序字段 |
| `c` / `m` / `J` / `K` / `o` / `t` / `f` | 按 CPU / MEM / DOWN / UP / PORTS / LOCATION / PROCESS 排序 |
| `r` | 反转排序方向 |
| `a` | 切换 all / 仅 tmux 进程 |
| `p` | 固定选中进程（follow item） |
| `Enter` / `g` | 跳到对应 tmux window/pane |
| `y` | 复制字段 |
| `d` / `D` | 确认后结束进程（SIGTERM） |
| `Esc` | 返回 palette |
| `Alt-S` | 关闭 palette |

> Linux 依赖 `procps`（`ps`）与 `iproute2`（`ss`）；`--mode activity` 可直接启动。

### Bottom-right Status（palette 内搜索 `status` / `bottom-right`）

| 键 | 动作 |
|---|---|
| `j` / `k`（兼容 `u` / `e`；`,`/`.` ±5） | 上下移动模块 |
| `Enter` / `Space` | 切换选中模块 ON/OFF（写入 `agent-config.json` 并刷新 tmux） |
| `Esc` | 返回 palette |
| `Alt-S` | 关闭 palette |

> 仅 `agent` / `agent+work` tmux 状态栏模式使用这些模块；`Alt-S` 是关闭 palette，
> 不是打开该面板；无对应硬件（如无电池的主机上的 `battery`）的面板行显示 `N/A`。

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

## FZF

`.fzfrc` 中的自定义与 fzf 常用默认键位：

| 键 | 动作 |
|---|---|
| 方向键 / `Ctrl-J` / `Ctrl-K` | 上下移动（fzf 默认） |
| `Enter` | 确认选择（fzf 默认） |
| `Esc` | 取消（fzf 默认） |
| `Tab` / `Shift-Tab` | 多选切换 / 反向切换（fzf 默认） |
| `Ctrl-T` | 选择文件（fd + 预览） |
| `Alt-C` | 选择目录并 cd（tree 预览） |
| `Ctrl-R` | 选择历史命令 |
| `Ctrl-/` | 切换预览窗口（down / hidden） |
| `Ctrl-Y` | 把当前选择/命令复制到系统剪贴板并退出 |

## Bash / Readline / zsh

| 环境 | 键 | 动作 |
|---|---|---|
| Bash/Readline | `Ctrl-A` / `Ctrl-E` | 行首 / 行尾（默认） |
| Bash/Readline | `Ctrl-B` / `Ctrl-F` | 左 / 右移动一字符（默认） |
| Bash/Readline | `Alt-B` / `Alt-F` | 左 / 右移动一个单词（默认） |
| Bash/Readline | `Ctrl-W` / `Alt-D` | 删除前一个单词 / 后一个单词（默认） |
| Bash/Readline | `Ctrl-U` / `Ctrl-K` | 删除光标到行首 / 行尾（默认） |
| Bash/Readline | `Ctrl-Y` | 粘贴被 kill 的文本（默认） |
| Bash/Readline | `Ctrl-R` | 反向搜索历史（fzf 接管后为 fzf 历史） |
| Bash/Readline | `Tab` | 补全（默认） |
| Bash/Readline | `Ctrl-L` | 清屏（默认） |
| Bash/Readline | `Ctrl-C` / `Ctrl-D` | 中断当前命令 / EOF 或退出（默认） |
| zsh | `Ctrl-G` | lazygit（`.config/zsh/mappings.zsh`） |
| zsh | `Ctrl-N` | lazynpm（`.config/zsh/mappings.zsh`） |
| zsh | `Ctrl-P` / `Ctrl-T` / `Ctrl-F` / `Ctrl-R` | fzf 查找 / cd / 文件内搜索 / 历史（`.config/zsh/fzf.zsh`） |
| zsh | `Ctrl-E` / `Ctrl-U`（fzf 内） | 向下 / 向上移动（`FZF_DEFAULT_OPTS`） |
| Bash (fzf) | `Ctrl-T` / `Alt-C` / `Ctrl-R` | 选择文件 / 选择目录并 cd / 历史命令 |
| Bash | `cd --` | 列出目录栈 |
| Bash | `cd -N` | 跳到目录栈第 N 项 |

> zsh 配置启用 vi 模式（`.config/zsh/vi.zsh`）：normal 模式下 `k`/`K` 进入 insert /
> 行首插入，`n`/`i` 左右移动，`N`/`I` 行首 / 行尾，`e`/`u` 下 / 上一条历史，
> `h` 到词尾，`l` undo，`=` 重复搜索，`^v` 进入命令编辑。

## Vim / Neovim

默认 Vim 常用键位（仓库仅额外绑定 `F5`）：

| 键 | 动作 |
|---|---|
| `i` / `a` / `o` / `O` | 插入模式（当前位置 / 后方 / 下方新行 / 上方新行） |
| `Esc` / `Ctrl-[` | 回到 normal 模式 |
| `v` / `V` / `Ctrl-V` | 字符 / 行 / 块 visual 模式 |
| `h/j/k/l` | 左 / 下 / 上 / 右移动 |
| `w` / `b` / `e` | 下一个单词 / 上一个单词 / 词尾 |
| `0` / `^` / `$` | 行首 / 首个非空白 / 行尾 |
| `gg` / `G` / `Ngg` | 文件首 / 文件尾 / 第 N 行 |
| `f<char>` / `t<char>` / `%` | 行内跳到字符 / 字符前 / 匹配括号 |
| `/pattern` / `n` / `N` | 搜索 / 下一个 / 上一个 |
| `*` / `#` | 搜索光标下单词（向前 / 向后） |
| `yy` / `dd` / `p` / `P` | 复制行 / 剪切行 / 粘贴后 / 粘贴前 |
| `ciw` / `diw` / `yiw` | 修改 / 删除 / 复制当前单词 |
| `u` / `Ctrl-R` | 撤销 / 重做 |
| `.` | 重复上一次修改 |
| `:` / `q` / `w` | 命令行 / 退出 / 保存（如 `:wq`、`:q!`） |
| `Ctrl-W s` / `Ctrl-W v` | 水平 / 垂直分屏 |
| `Ctrl-W h/j/k/l` | 切换到左/下/上/右窗口 |
| `Ctrl-W w` / `Ctrl-W q` | 下一个窗口 / 关闭当前窗口 |
| `F5` | `Setup_ExecNDisplay()`：保存、chmod +x、运行当前文件并在 split 显示输出（本仓库自定义） |

## Yazi

当前 Yazi 版本：`26.9.1`；配置 `.config/yazi/keymap.toml`。

> 本仓库现在只保留 `[mgr] prepend_keymap` 的最小增量；其余层（`[input]`、`[confirm]`、
> `[cmp]`、`[help]`、`[spot]`、`[tasks]`、`[pick]`）和未列出的 `[mgr]` 键位全部沿用
> Yazi 26.9.1 默认键位。`~` / `F1` 可打开 Yazi 内置帮助查看完整键位。

### 本仓库额外/覆盖键位（`[mgr]`）

| 键 | 动作 |
|---|---|
| `Enter` / `l` | `plugin smart-enter`：目录进入，文件打开（覆盖默认 `Enter` open 与 `l` enter） |
| `Ctrl-G` | 运行 lazygit |
| `c a` | `plugin compress`：压缩选中文件 |
| `u a` | yamb：添加书签 |
| `u g` / `u G` | yamb：按 key 跳转书签 / 用 fzf 跳转书签 |
| `u d` | yamb：按 key 删除书签 |

### 默认键位：浏览与选择（`[mgr]`）

| 键 | 动作 |
|---|---|
| `k` / `j`、`Up` / `Down` | 上 / 下移动 |
| `gg` / `G`、`Home` / `End` | 顶部 / 底部 |
| `Ctrl-U` / `Ctrl-D` | 上 / 下半页 |
| `Ctrl-B` / `Ctrl-F` | 上 / 下一页 |
| `Shift-PageUp` / `Shift-PageDown`、`PageUp` / `PageDown` | 半页 / 整页滚动 |
| `h` / `l`、`Left` / `Right` | 父目录 / 进入子目录（`l` 已覆盖为 smart-enter） |
| `H` / `L` | 后退 / 前进浏览历史 |
| `Space` | 切换当前文件选择并下移 |
| `Ctrl-A` / `Ctrl-R` | 全选 / 反选 |
| `v` / `V` | 进入 visual 选择模式 / 进入 visual 取消模式 |
| `K` / `J` | 预览向上 / 向下滚动 5 |
| `Tab` | 打开 hovered 文件的 spotter（文件信息） |
| `~` / `F1` | 帮助 |
| `q` / `Q` | 退出 / 不写 cwd-file 退出 |
| `Ctrl-C` | 关闭当前 tab（最后一个 tab 则退出） |
| `Ctrl-Z` | suspend 到父 shell |

### 默认键位：打开与文件操作（`[mgr]`）

| 键 | 动作 |
|---|---|
| `o` / `O` | 打开选中文件 / 交互选择打开方式 |
| `Enter` / `Shift-Enter` | 打开选中文件 / 交互选择打开方式（`Enter` 已覆盖为 smart-enter） |
| `y` / `x` | 复制（yank）/ 剪切（yank --cut） |
| `p` / `P` | 粘贴 / 强制覆盖粘贴 |
| `-` / `_` / `Ctrl--` | 绝对软链 / 相对软链 / 硬链 |
| `Y` / `X` | 取消 yank 状态 |
| `d` / `D` | 移到回收站 / 永久删除 |
| `a` / `A` | 创建文件（以 `/` 结尾为目录）/ 批量创建 |
| `r` | 重命名（光标在扩展名前） |
| `;` / `:` | shell 命令（interactive / block interactive） |
| `.` | 切换隐藏文件 |
| `s` / `S` | `fd` 搜索文件名 / `rg` 搜索文件内容 |
| `Ctrl-S` | 取消搜索 |
| `z` / `Z` | fzf 跳转文件/目录 / zoxide 跳转目录 |

### 默认键位：linemode、复制、过滤、查找、排序与跳转（`[mgr]`）

| 键 | 动作 |
|---|---|
| `m s` / `m p` / `m b` | linemode：size / permissions / btime |
| `m m` / `m o` / `m n` | linemode：mtime / owner / none |
| `c c` / `c C` / `c d` / `c D` | 复制文件路径 / URL / 目录路径 / 目录 URL |
| `c f` / `c n` | 复制文件名 / 无扩展名文件名 |
| `f` | filter（智能大小写） |
| `/` / `?` | 查找下一个 / 上一个文件 |
| `n` / `N` | 跳到下一个 / 上一个查找匹配 |
| `, m` / `, M` | 按 mtime 排序 / 反向 |
| `, b` / `, B` | 按 btime 排序 / 反向 |
| `, e` / `, E` | 按扩展名排序 / 反向 |
| `, a` / `, A` | 按字母排序 / 反向 |
| `, n` / `, N` | 自然排序 / 反向 |
| `, s` / `, S` | 按大小排序 / 反向 |
| `, r` | 随机排序 |
| `g h` / `g c` / `g d` | 跳到 `~` / `~/.config` / `~/Downloads` |
| `g t` / `g <Space>` / `g f` | 回收站 / 交互式 cd / 跟随符号链接 |
| `t t` / `t r` | 新建 tab（当前 cwd）/ 重命名 tab |
| `1` … `9` | 切换到第 1…9 个 tab |
| `[` / `]` | 上一个 / 下一个 tab |
| `{` / `}` | 与上一个 / 下一个 tab 交换位置 |
| `w` | 任务管理器（`tasks:show`） |

### 其它模式（默认键位）

| 模式 | 键 | 动作 |
|---|---|---|
| tasks | `Esc` / `Ctrl-[` / `Ctrl-C` / `w` | 关闭任务管理器 |
| tasks | `k` / `j`、`Up` / `Down` | 上下移动 |
| tasks | `Enter` / `x` | 查看任务 / 取消任务 |
| tasks | `~` / `F1` | 帮助 |
| spot | `Esc` / `Ctrl-[` / `Ctrl-C` / `Tab` | 关闭 spotter |
| spot | `k` / `j`、`Up` / `Down` | 上下移动 |
| spot | `h` / `l`、`Left` / `Right` | 切换上一个 / 下一个文件 |
| spot | `c c` | 复制单元格 |
| spot | `~` / `F1` | 帮助 |
| pick | `Esc` / `Ctrl-[` / `Ctrl-C` / `Enter` | 取消 / 提交选择 |
| pick | `k` / `j`、`Up` / `Down` | 上下选择 |
| pick | `~` / `F1` | 帮助 |
| confirm | `y` / `Enter` | 确认 |
| confirm | `n` / `Esc` / `Ctrl-[` / `Ctrl-C` | 取消 |
| confirm | `k` / `j`、`Up` / `Down` | 上下选择 |
| confirm | `~` / `F1` | 帮助 |
| cmp（补全） | `Tab` / `Enter` | 提交补全 / 补全并提交输入 |
| cmp | `Alt-K` / `Alt-J`、`Up` / `Down`、`Ctrl-P` / `Ctrl-N` | 切换候选 |
| cmp | `Ctrl-C` | 取消补全 |
| cmp | `~` / `F1` | 帮助 |
| help | `Esc` / `Ctrl-[` | 清空过滤或隐藏帮助 |
| help | `Ctrl-C` | 关闭帮助 |
| help | `Enter` | 关闭帮助并执行选中项 |
| help | `k` / `j`、`Up` / `Down`、`Ctrl-P` / `Ctrl-N` | 上下移动 |
| help | `~` / `F1` | 帮助 |

### 输入模式（`[input]`，默认 Vim/Emacs 混合键位）

| 键 | 动作 |
|---|---|
| `Ctrl-C` / `Enter` / `Esc` / `Ctrl-[` | 取消输入 / 提交 / 返回 normal 或取消 / 返回 normal 或取消 |
| `i` / `I` / `a` / `A` | 进入 insert / 行首并 insert / append / 行尾并 append |
| `v` / `V` / `r` | visual / 选中整行 / 替换单字符 |
| `h` / `l`、`Left` / `Right`、`Ctrl-B` / `Ctrl-F` | 左 / 右移动一字符 |
| `b` / `w` / `e`、`B` / `W` / `E` | 按词 / 按 WORD 移动 |
| `Alt-B` / `Alt-F`、`Ctrl-Left` / `Ctrl-Right` | 按词移动（lean） |
| `0` / `$` / `_` / `^`、`Ctrl-A` / `Ctrl-E`、`Home` / `End` | 行首 / 行尾 / 首个非空白 |
| `Backspace` / `Delete` / `Ctrl-H` / `Ctrl-D` | 删除光标前 / 光标下字符 |
| `Ctrl-U` / `Ctrl-K` / `Ctrl-W` / `Alt-D`、`Ctrl-Backspace` / `Ctrl-Delete` | 删除到行首 / 行尾 / 前后词 |
| `d` / `D` / `c` / `C` / `x`、`s` / `S` | 剪切 / 剪切到行尾 / 剪切并插入 / 剪切到行尾并插入 / 剪切当前字符；`s` 剪切当前字符并插入，`S` 剪切整行并插入 |
| `y` / `p` / `P` | 复制 / 粘贴到光标后 / 粘贴到光标前 |
| `u` / `U` / `Ctrl-R` | 撤销（visual 下转小写）/ 转大写 / 重做 |
| `k` / `j`、`Up` / `Down`、`Ctrl-P` / `Ctrl-N` | 历史记录上一条 / 下一条 |
| `~` / `F1` | 帮助 |

## Ranger

当前版本：`ranger 1.9.4`。Ranger 先加载默认
`/usr/lib/python3/dist-packages/ranger/config/rc.conf`，再加载本仓库
`.config/ranger/rc.conf`。本仓库当前**恢复使用 Ranger 默认键位**，只额外保留两个
非冲突扩展：`Ctrl-G` 运行 lazygit、`gF` 跳到 `~/.sconfig`。

> Ranger 的 keymap 不支持同一个键同时作为单键命令和前缀：例如定义 `lv`、`lq`
> 会让 `l` 本身失效（按 `l` 后等待第二个键）。自定义键位时不要把新序列挂到已存在的
> 单键命令下，也不要覆盖已有前缀键。

### 浏览与导航

| 键 | 动作 |
|---|---|
| `j` / `k`、`Down` / `Up` | 下 / 上移动 |
| `h` / `l`、`Left` / `Right` | 返回父目录 / 进入目录或打开文件 |
| `Enter` | 向右：进入目录 / 打开文件（同 `l`/`Right`） |
| `gg` / `G`、`Home` / `End` | 顶部 / 底部 |
| `J` / `K`（或 `Ctrl-D` / `Ctrl-U`） | 向下 / 向上半页 |
| `PageDown` / `PageUp`（或 `Ctrl-F` / `Ctrl-B`） | 向下 / 向上一页 |
| `H` / `L` | 浏览历史后退 / 前进 |
| `[` / `]` | 移到父级 / 子级目录 |
| `{` / `}` | traverse 反向 / 正向 |
| `)` | 跳到非当前目录 |
| `~` | 切换 viewmode |
| `Ctrl-R` / `Ctrl-L` / `Ctrl-C` / `Esc` | reset / redraw / abort / 回到 normal |
| `i` / `F3` | 打开当前文件（`display_file`） |
| `E` / `F4` | 编辑当前文件（`edit`） |
| `Alt-J` / `Alt-K` | 预览向下 / 向上滚动 1 行 |
| `R` / `F` | 重新加载当前目录 / freeze 文件列表 |
| `q` / `Q`（或 `ZZ` / `ZQ`） | 退出 / quitall（`ZZ`/`ZQ` 同 `q`） |
| `?` / `F1` | 帮助 |
| `Ctrl-G` | 运行 lazygit（本仓库扩展） |
| `gF` | 跳到 `~/.sconfig`（本仓库扩展） |

### 选择、标记与标签

| 键 | 动作 |
|---|---|
| `Space` | 切换当前文件标记 |
| `v` / `uv` | 切换当前目录全部标记 / 取消全部标记 |
| `V` / `uV` | 进入 visual 模式 / 反向 visual 模式 |
| `t` / `ut` | 切换标签（tag toggle）/ 移除标签 |
| `"<any>` | 切换指定标签 |
| `` ` `` / `'` + `<any>` | 跳转到指定书签 |
| `m<any>` / `um<any>` | 设置 / 删除书签 |
| `m<bg>` | 显示书签列表 |

### 文件操作

| 键 | 动作 |
|---|---|
| `yy` / `dd` / `pp` | 复制 / 剪切 / 粘贴 |
| `po` / `pP` / `pO` | 覆盖粘贴 / 追加粘贴 / 覆盖并追加 |
| `pl` / `pL` / `phl` / `pht` | 绝对软链 / 相对软链 / 硬链 / 硬链子树 |
| `pd` / `p` + 书签 | 粘贴到指定路径 |
| `yp` / `yd` / `yn` / `y.` | 复制路径 / 目录 / 文件名 / 无扩展名 |
| `ud` / `uy` | 取消 cut / copy 状态（uncut） |
| `da` / `dr` / `dt` | cut 模式 add / remove / toggle |
| `ya` / `yr` / `yt` | copy 模式 add / remove / toggle |
| `dgg` / `dG` / `dj` / `dk` | 按范围 cut |
| `ygg` / `yG` / `yj` / `yk` | 按范围 copy |
| `dD` / `dT` | 删除确认 / 移到回收站 |
| `r` | 打开方式菜单（`open_with`） |
| `F2` / `a` / `A` / `I` / `cw` | rename_append / 重命名（不同光标位置 / 批量重命名） |
| `F5` / `F6` / `F7` / `F8` / `F10` | copy / cut / mkdir / delete / exit |
| `=` / `+<perm>` / `-<perm>` | chmod 菜单 / 增减权限（如 `+x`、`+w`、`-x`；支持 `u/g/o/a` + `rwxXst`） |
| `w` / `W` | taskview / 显示日志 |
| `S` | 启动 `$SHELL` |

### 搜索、过滤与排序

| 键 | 动作 |
|---|---|
| `/` | 进入搜索输入（`console search`） |
| `n` / `N` | 下一个 / 上一个搜索匹配 |
| `ct` / `cs` / `ci` / `cc` / `cm` / `ca` | 按 tag / size / mimetype / ctime / mtime / atime 查找下一个 |
| `f` | 查找（`console find`） |
| `zf` / `zz` | 进入 filter 输入（`zz` 是 `zf` 的副本） |
| `or` | 切换排序反转 |
| `oz` / `os` / `ob` / `on` / `om` / `oc` / `oa` / `ot` / `oe` | 随机 / 大小 / basename / 自然 / mtime / ctime / atime / type / 扩展名排序 |
| `oS` / `oB` / `oN` / `oM` / `oC` / `oA` / `oT` / `oE` | 上述排序的反向版本 |
| `.d` / `.f` / `.l` | filter_stack 添加目录 / 文件 / 链接 |
| `.m` / `.n` / `.#` | filter_stack 添加 mime / name / hash 条件 |
| `.|` / `.&` / `.!` / `."` / `.'` | filter_stack or / and / not / duplicate / unique |
| `.r` / `.c` / `.*` / `.p` / `..` | filter_stack 旋转 / 清空 / 分解 / pop / 显示 |

### 切换显示与 linemode

| 键 | 动作 |
|---|---|
| `zh` / `Ctrl-H` | 切换隐藏文件 |
| `zc` / `zd` / `zs` | 切换 collapse_preview / 目录优先 / 大小写敏感 |
| `zi` / `zp` / `zP` / `zv` | 切换图片预览 / 文件预览 / 目录预览 / 预览脚本 |
| `zm` / `zI` / `zu` | 切换鼠标 / flushinput / 累计大小 |
| `dc` | 计算目录累计大小（`get_cumulative_size`） |
| `M` + `f`/`i`/`m`/`h`/`p`/`s`/`H`/`t` | linemode：filename / fileinfo / mtime / human mtime / permissions / size+mtime / human size+mtime / metatitle |
| `cd` | 输入路径 cd |

### 标签页与跳转

| 键 | 动作 |
|---|---|
| `Ctrl-N` / `gn` | 新建 tab |
| `Ctrl-W` / `gc` | 关闭 tab |
| `Tab` / `Shift-Tab` / `Alt-Left` / `Alt-Right` / `gt` / `gT` | 下一个 / 上一个 tab |
| `Alt-1` … `Alt-9` | 切换到 tab 1…9 |
| `Alt-R` / `Alt-L` | tab 左右移动 |
| `uq` | 恢复关闭的 tab |
| `gh` / `ge` / `gu` / `gd` / `gi` / `gm` / `gM` | 跳到 `~` / `/etc` / `/usr` / `/dev` / `/run/media/$USER` / `/media` / `/mnt` |
| `go` / `gv` / `gs` / `gp` / `gr` / `g/` | 跳到 `/opt` / `/var` / `/srv` / `/tmp` / `/` / `/` |
| `gl` / `gL` / `gR` / `g?` | `cd -r .` / `cd -r %f` / Ranger 目录 / `/usr/share/doc/ranger` |

### Console、Taskview、Pager

| 上下文 | 键 | 动作 |
|---|---|---|
| Console | `:` / `;` | 打开 console 输入 |
| Console | `!` / `s` / `@` / `#` | shell 命令（不同执行方式） |
| Console | `Tab` / `Shift-Tab` | 补全 / 反向补全 |
| Console | `Ctrl-A` / `Ctrl-E` / `Home` / `End` | 行首 / 行尾 |
| Console | `Ctrl-W` / `Alt-D` / `Ctrl-U` / `Ctrl-K` | 删除词 / 后续词 / 行首 / 行尾 |
| Console | `Ctrl-Y` | 粘贴 kill 内容 |
| Console | `Esc` / `Ctrl-C` / `Enter` | 关闭 / 关闭 / 执行 |
| Taskview (`w`) | `Up` / `Down` / `Home` / `End`、`k` / `j` / `g` / `G` | 移动任务 |
| Taskview | `Ctrl-D` / `Ctrl-U` | 向下 / 向上半页 |
| Taskview | `dd` / `Delete` | 移除任务 |
| Taskview | `J` / `K`（默认还绑定 `PageDown` / `PageUp`） | 调整任务优先级 |
| Taskview | `Esc` / `q` / `Q` / `w` / `Ctrl-C` | 关闭 taskview |
| Pager/帮助 | `Up` / `Down` / `Left` / `Right` / `PageUp` / `PageDown` / `Home` / `End`、`j` / `k` / `h` / `l`、`g` / `G` | 滚动查看 |
| Pager | `Ctrl-D` / `Ctrl-U`（或 `d` / `u`） | 向下 / 向上半页 |
| Pager | `Space` / `b` | 向下 / 向上一页 |
| Pager | `q` / `Esc` / `F3` | 关闭 pager/帮助 |
| Pager | `E` | 编辑当前文件 |

> `.config/ranger/commands.py` 中的自定义命令（`:toggleVCS`、`:mkcd`、`:fzf_select`、
> `:compress`、`:extracthere`、`:paste_as_root`）仍可通过 console 调用，但默认不再
> 绑定快捷键。Ranger 完整默认键位可用 `?` / `F1` 查看。

## Lazygit

配置：`.config/lazygit/config.yml`（仅自定义 `<c-p>` 推送到 Gerrit
`refs/for/<branch>`）。

常用默认键位（以 Lazygit 当前版本 `?` 键位面板为准）：

| 键 | 动作 |
|---|---|
| `h` / `l` | 切换左右面板 |
| `j` / `k` | 上下移动 |
| `Enter` | 进入 / 确认 |
| `Esc` | 返回上一层 |
| `q` | 退出 Lazygit |
| `?` | 打开快捷键帮助面板 |
| `x` | 打开当前上下文菜单 |
| `Space` | 在文件面板暂存/取消暂存当前项（默认） |
| `a` | 在文件面板暂存全部改动（默认） |
| `c` | 提交已暂存改动（默认） |
| `P` / `p` / `f` | push / pull / fetch（默认） |
| `Ctrl-P` | 推送到 Gerrit `refs/for/<branch>`（本仓库自定义） |

## Ghostty

| 键 | 动作 |
|---|---|
| `Ctrl-Tab` / `Ctrl-Shift-Tab` | 不拦截，传给 tmux/OpenCode |
| `Ctrl-Shift-T` | 不拦截，传给 tmux/OpenCode |
| `Alt-1` … `Alt-9`（含 `alt+digit_1..9`） | 不拦截，传给 tmux 选择 pane（即使有多个 Ghostty tab） |
| `Ctrl-Shift-Alt-T` | 新建 Ghostty tab（仓库自定义） |
| `Ctrl-PageUp` / `Ctrl-PageDown` | 上一个 / 下一个 Ghostty tab（默认） |
| `Ctrl-Shift-ArrowLeft` / `Ctrl-Shift-ArrowRight` | 上一个 / 下一个 Ghostty tab（默认） |
| `Ctrl-Shift-O` / `Ctrl-Shift-E` | 向右 / 向下新分屏（默认） |
| `Ctrl-Shift-F` | 搜索（默认） |
| `Ctrl-Enter` / `Ctrl-Shift-Enter` | 全屏 / 缩放 split（默认） |
| `Ctrl-Shift-N` / `Ctrl-Shift-W` / `Ctrl-Shift-Q` | 新窗口 / 关闭当前 tab / 退出（默认） |
| `Ctrl-Shift-P` | 命令面板（默认） |
| `Ctrl-Shift-,` / `Ctrl-,` | 重载配置 / 打开配置（默认） |

> Ghostty 默认仍保留部分自身 UI 键；它们不与当前 tmux/OpenCode 绑定冲突，需要交给
> 应用时可逐项 `unbind`。

## 备注

- 以上键位来自当前仓库文件：`.tmux.conf`、`.config/agent-tracker/agent-config.json`、
  `.config/opencode/cli.json`、`.config/yazi/keymap.toml`、`.config/ghostty/config`、
  `.config/ranger/rc.conf`、`.fzfrc`、`.config/lazygit/config.yml`、`.vimrc`、
  `.config/zsh/`、`.inputrc`，以及对应工具的默认键位（ranger 1.9.4 默认 `rc.conf`、
  Yazi 26.9.1、Vim/FZF/Readline/Lazygit/Ghostty 常用默认键）。
- tmux 右侧状态栏模式通过
  `~/.setup/tmux/tmux-status/right-status.sh <mode>` 切换，**没有默认快捷键**；
  见 [tmux.md](./tmux.md#3-状态栏)。
- 修改任一快捷键后，需同步更新本文件和对应功能页（见
  [maintenance.md](./maintenance.md)）。
