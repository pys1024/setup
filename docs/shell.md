# Shell（bash 为主，zsh/fish 可选）

当前登录 shell 是 `/bin/bash`。bash 配置是主路径；zsh/fish 配置保留作为可选替代。

## 1. Bash 启动流

`~/.bashrc`（仓库 `.bashrc`）加载顺序：

1. 交互式初始化、history、`cdspell`、`checkwinsize`、`lesspipe`；
2. 若存在 `~/.gitprompt`，加载并设置带 git 信息的 `PS1`；
3. 定义 `source_if_exists`、`source_if_not_exists`、`eval_if_exists`、
   `eval_if_not_exists`、`path_has`、`path_append`、`path_prepend`、`add_path`；
4. 补全（`/usr/share/bash-completion/bash_completion`）；
5. `~/.bash_func`、`~/.bash_alias`；
6. `~/.bash_path`（机器私有，被忽略）→ `PATH_PREPEND_DIRS` / `PATH_APPEND_DIRS`；
7. Cargo、fzf、`.fzfrc`；
8. 可选：`~/.x-cmd.root/X`、`west-completion.bash`；
9. Homebrew shellenv、starship、zoxide（必须在 starship 之后）、nvm；
10. `ANDROID_NDK_HOME=~/workspace/tools/android-ndk-r27d`（仅保留非 setup 管理的环境
    变量；Rustup/Homebrew/Go 镜像变量不再在 `.bashrc` 重复定义）；
11. 末尾 `source_if_exists ~/.config/setup/env.sh`：加载 provisioning 生成的本地环境
    （PATH 前置并无重复地整理 `~/.local/bin`、`~/.cargo/bin`、`~/go/bin`、`~/.local/go/bin`、
    Linuxbrew 路径；以及按 `--mirror` 策略生成的 Rustup/Homebrew/Go 镜像环境变量）。
    `env.sh` 是 setup 管理 PATH/镜像变量的唯一来源，重复 source 也不会产生重复 PATH；
    zsh 配置同样可选加载该文件；fish 不 source Bash 语法文件。

`.bash_path.example` 展示了机器私有 PATH/环境变量配置的格式；实际使用
`~/.bash_path`（被忽略）。

## 2. Bash 函数（`.bash_func`）

| 函数 | 作用/用法 |
|---|---|
| `mproxy` / `munproxy` | 设置/清除代理环境变量（`http_proxy`/`https_proxy`/`no_proxy` 等，默认 `127.0.0.1:8118`） |
| `msudo <command> [args...]` | 以 root 执行当前 shell 的命令/函数/别名；保存当前 shell 的 alias/function 定义并在 root bash 中恢复，保留 `PATH`/`HOME`/`PWD` 与常用代理环境变量。示例：`msudo mnet 8080`、`msudo rgi pattern`；会以 root 运行当前用户定义与 `PATH` 中的工具，仅用于可信命令 |
| `cd` → `cd_func` | 带 10 条目录栈的 `cd`；`cd --` 列出历史，`cd -N` 跳到目录栈第 N 项 |
| `ec` | 后台 `emacsclient` |
| `bc5` | 后台 `bcompare` |
| `mtime <cmd> [args...]` | 运行命令，打印成功/失败、命令行、起止时间、耗时，并通过 `notify-send` 发送通知；返回原退出码 |
| `psg <pattern>` | 类似 `pgrep` 的进程查找；匹配唯一进程时额外打印 `pstree -aps` |
| `mnet <pattern\|port>` | 用 `netstat -tunap` 搜索 socket；匹配唯一监听进程时打印进程信息；`netstat` 由 apt 包 `net-tools` 提供 |
| `psk [-a] [-f] [-0..-9] <pattern>` | 按 pattern 查找进程并递归杀掉进程树；`-a` 处理全部匹配，`-f` 强制，`-N` 指定信号；`PSK_KILL_TIMEOUT` 默认 5 秒；信号 0 只探测存活 |
| `adbs [serial\|index\|-c]` | 列出/选择 Android 设备并导出 `ANDROID_SERIAL`；`-c`/`clear` 取消 |
| `menv <regex>` | 按名字/值正则搜索 shell 变量（普通/环境/只读/数组）和函数，分组打印 |
| `_z` | 旧版 z 跳转；仅当系统没有 `zoxide` 时保留（`.bashrc` 优先用 zoxide） |

内部辅助：`_ps_tree_pids`、`_ps_match_lines`、`_ps_pid_alive`、`_psk_kill`、
`_menv_print_vars` 等。

`msudo` 使用 `alias -p` 与 `declare -f` 快照当前 shell 的定义（包括 `~/.bash_func`/
`~/.bash_alias` 已加载内容及当前会话临时定义的别名/函数），通过 `sudo env ... bash`
在 root shell 中恢复后执行；不读取 root 的 `~/.bashrc`。修改 `.bash_func`/`.bash_alias`
后需重新 `source` 或新开 shell 才能被快照包含。注意 `msudo` 会把当前用户的 `PATH` 和函数
定义带入 root 环境，请只用于可信命令。

## 3. Bash 别名（`.bash_alias`）

| 别名 | 含义 |
|---|---|
| `alert` / `alert1` | 用 notify-send 报告上一条命令耗时/目录（低/高 urgency） |
| `ls` | `eza --color=auto`（若 dircolors 可用） |
| `ll` / `la` / `l` | `ls` 常用组合 |
| `..` | `cd ..` |
| `cat` | `bat` |
| `cd` | `cd_func` |
| `ec` / `bc5` | `ec_func` / `bc_func` |
| `rgf` | `rg --files -uuu \| rg -i` |
| `rgi` / `rgv` | ripgrep 忽略大小写 / 反向匹配 |
| `xargs` | `xargs -i` |
| `fdu` | `fd -up` |
| `mwatch` | `watch -g ps oargs= -p` |
| `lg` | `lazygit` |
| `we` | `watchexec --ignore-nothing` |
| `venv` | `source ~/.venv/bin/activate` |
| `oc` | `opencode` |
| `grep` / `fgrep` / `egrep` / `diff` | 彩色输出（dircolors 可用时） |

`psg`、`psk`、`mtime` 通过 `export -f` 导出给子 shell。

`mproxy`/`munproxy` 的代理为 `127.0.0.1:8118`（privoxy），由 `setup.sh` 的 `proxy`
组配置 privoxy 转发到 Clash mixed-port（Ubuntu 桌面 7897；WSL 为 Windows 宿主机
`CLASH_HOST:CLASH_MIXED_PORT`）。

## 4. FZF（`.fzfrc`）

环境变量与交互：

- `FZF_DEFAULT_COMMAND`：`fd --strip-cwd-prefix -HL -E .git -tf`
- `FZF_DEFAULT_OPTS`：
  - `--preview 'fzf-preview.sh {}'`
  - `--height=~40%`、`--layout=reverse`、`--border`
  - `--tmux=center,80%,60%`（需要 tmux）
  - `Ctrl-/`：切换预览窗口（down/hidden）
  - `Ctrl-Y`：把当前项复制到剪贴板并退出（使用 `xclip`）
- `Ctrl-T`：文件选择，带预览 + `Ctrl-Y`
- `Alt-C`：目录跳转，`tree -C {} | head -200` 预览
- `Ctrl-R`：历史命令选择，`Ctrl-Y` 复制命令

`fzf-preview.sh` 来自 fzf 安装，不在本仓库；缺失时预览会失败但不影响选择。

## 5. Git 配置

`.gitconfig` 主要项：

- 用户：`user.name=pengyongsheng`、`user.email=pengyongsheng@goodix.com`
- 编辑器：`vim`；pager：`delta`
- `pull.rebase=true`、`merge.conflictStyle=zdiff3`
- `core.autocrlf=input`、`core.ignorecase=false`
- 代理：`http.proxy` / `https.proxy = 127.0.0.1:8118`（由 privoxy → Clash 代理链提供；
  需要直连时可临时 `munproxy` / `git -c http.proxy=`，不要在代理链未就绪时误以为 git 网络故障）
- delta：`navigate=true`、`dark=true`、`line-number=true`、`side-by-side=true`、`syntax-theme=ansi`
- 别名：
  - 日志：`lgg`、`lgga`、`lg`、`l`、`la`
  - 常用：`st`、`a`、`b`、`c`、`ca`、`can`、`d`、`f`、`i`、`p`、`r`、`rs`、`s`、`sm`、`t`、`chk`、`wt`
  - 补丁/变基/拣选：`fp`、`fps`、`amc`、`ama`、`ams`、`ra`、`rc`、`ri`、`cp`、`cpa`、`cpc`、`cps`
  - `pu`：智能 `git push -u`（使用了 upstream 则推 upstream，否则 `origin <current-branch>`）

`git_config.sh` 是较早的配置脚本（只设置部分 alias/color/user/editor）；以
`.gitconfig` 为准。`~/.gitprompt` 提供 `__git_ps1`。

## 6. 编辑器/命令行输入

- `.vimrc`：`syntax on`、行号、自动缩进、tab=4 空格、`hlsearch`、
  `ignorecase`+`smartcase`、`clipboard=unnamedplus`；`F5` 调用
  `Setup_ExecNDisplay()`（保存、`chmod +x`、运行当前文件并把输出写入
  `~/.vim/output.log` 后 split 显示）。
- `.inputrc`：`set completion-ignore-case on`。

## 7. Prompt 与目录跳转

- `starship.toml`：目录 + git branch/status + Python 虚拟环境，适配 tmux pane 标题；
- `starship-tmux.toml`：`pane_starship_title.sh` 使用的精简版本；
- 当前 tmux pane border 使用内联 `sed` 显示目录/命令，`pane_starship_title.sh`
  保留但未绑定（见 `tmux.md`）；
- `zoxide` 初始化在 starship 之后（`zoxide init --cmd cd bash`），覆盖 `cd` 为 zoxide；
- `_z` 仅在无 zoxide 时作为回退。

## 8. 可选：zsh

`~/.config/zsh/zshrc` 加载：

- `env.zsh`、`aliases.zsh`、`plugins.zsh`、`vi.zsh`、`fzf.zsh`、`mappings.zsh`；
- 可选 `~/.sconfig/zsh/zshrc`；
- `autopair-init`、`fzf-tab`、`prompt.zsh`；
- `functions/cd_git_root.zsh`、`co.zsh`、`op.zsh`、`se.zsh`。

函数：

| 函数 | 作用 |
|---|---|
| `gr` | `cd` 到 git 根目录 |
| `op` | 通过 `_op_common.zsh` 用临时 `OPENCODE_CONFIG_DIR` 启动 `opencode` |
| `se` | 同上，额外 `--agent Search` |
| `co` | Codex 包装器：查找 `codex-mcp.toml` 覆盖、临时 `CODEX_HOME` 等 |

映射（`mappings.zsh`）：

- `Ctrl-G`：`lazygit`
- `Ctrl-N`：`lazynpm`

注意：zsh `env.zsh` 仍设置 `export TERM=screen-256color`（P1-5 被跳过）；如果以后在
zsh + tmux 中使用 `tmux-256color`，需要自行删除该行。

## 9. 可选：fish

`~/.config/fish/config.fish` 仅设置 `time` 包装和 `RANGER_LOAD_DEFAULT_RC`；
`functions/` 提供 `ra`（ranger）、`lg`（lazygit）、`nv`、`fzf`、`cdiff` 等别名/函数，
以及 `fish_prompt.fish`、`fish_user_key_bindings.fish`。当前登录 shell 不是 fish。

## 10. 快捷键

完整的 shell/fzf/zsh/vim 快捷键见 [keybindings.md](./keybindings.md)。

## 11. 镜像与环境

- `setup.sh` 的 `mirrors` 任务管理的镜像：
  - pip：用户本地 `~/.config/pip/pip.conf`（默认清华源，保留用户其他键）；
  - npm：`~/.npmrc` 的 `registry=`（默认 npmmirror，保留 token/allow-scripts）；
  - Cargo：用户本地 `~/.cargo/config.toml`（默认 `rsproxy-sparse`，保留
    tuna/ustc/aliyun/rustcc 备选源及用户自定义段）；
  - Rustup/Homebrew/Go：`~/.config/setup/env.sh`（respect `--mirror` 策略；唯一来源，
    `.bashrc` 不再重复定义这些变量，PATH 自动去重）；
  - apt：`/etc/apt/sources.list` 或 `ubuntu.sources` 受管 host（默认 USTC）；
- 旧版 `.config/pip`、`.cargo/config.toml`、`.npmrc` 软链会迁移为本地文件；
- `brew.sh` 仍是独立的 Homebrew 中国镜像安装脚本（`setup.sh` 不直接调用它，
  但使用同源镜像环境变量）。
