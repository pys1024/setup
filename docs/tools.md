# 工具与配置

## 1. Ghostty

配置：`.config/ghostty/config`（软链 `~/.config/ghostty/config`）。

- 主题/字体来自 kitty Dracula 色板：
  - `font-family = SauceCodePro Nerd Font`、`font-size = 16`
  - `background #1e1f29`、`foreground #e6e6e6`
  - `cursor #bbbbbb`、`selection #44475a`、完整 0–15 色板
- OpenCode/terminal 相关键位：
  - `ctrl+tab`、`ctrl+shift+tab`、`ctrl+shift+t` 被 unbind，交给 tmux/OpenCode；
  - `alt+1..9` 和 `alt+digit_1..9` 被 unbind，交给 tmux 做 pane 选择
    （即使 Ghostty 有多个 tab 也不会被 Ghostty 的 `goto_tab` 捕获）；
    Ghostty tab 切换保留 `Ctrl-PageUp/PageDown` 和 `Ctrl-Shift-ArrowLeft/Right`；
  - `alt+b`、`alt+f` 不被 Ghostty 或 tmux 绑定，保留给 shell/readline 等终端
    常用快捷键；
  - `ctrl+shift+alt+t = new_tab` 保留新建 tab。
  - Ghostty 仍保留自身 UI 快捷键（如 `ctrl+shift+o/e` 分屏、`ctrl+shift+f` 搜索、
    `ctrl+enter` / `ctrl+shift+enter` 全屏/缩放 split、`ctrl+shift+n/w/q` 等）；
    它们不与当前 tmux/OpenCode 绑定冲突，需要交给应用时可逐项 `unbind`。
- 校验：
  ```bash
  ghostty +validate-config --config-file="$HOME/.config/ghostty/config"
  ```
- 修改后新窗口生效，或在运行中的 Ghostty 里 reload config。

## 2. Yazi

当前 Yazi 版本：`26.1.4`。配置：`.config/yazi/`。

- `yazi.toml`：mgr/preview/opener/plugin 配置；
  - `opener` 使用新占位符语法：`%s`、`%s1`、`%d1`；
  - `edit`：`${EDITOR:-vi} %s`（unix）、`code %s`（windows）；
  - `open`：`xdg-open %s1`、`open %s`、`start "" "%s1"`；
  - `reveal`：`xdg-open %d1`、`open -R %s1`；
  - `extract`：`ya pub extract --list %s`；
  - `prepend_fetchers` 使用 `group = "git"`。
- 插件（`plugins/` + `package.toml`）：
  - `yaziline`（状态栏）、`starship`（prompt）、`git`、`smart-enter`、`yamb`（bookmark）、`compress`；
  - 升级：`cd ~/.config/yazi && ya pkg upgrade`；
  - 如果提示 “You have modified the contents of … plugin”，删除对应
    `plugins/<name>` 后重试，或同步仓库版本（本仓库已同步并升级过）。
- `init.lua`：
  - `yaziline`（当前 `separator_style = "curvy"`）；
  - `starship` 使用 `~/.config/yazi/starship.toml`；
  - `git`；右侧显示 uid:gid；`yamb` 使用 `fzf`。
- `keymap.toml`：完整键位表；常用键见 [keybindings.md](./keybindings.md#yazi)。
- `theme.toml`、`keymap.toml` 中的 `$schema` 行是旧版 schema 提示，无功能影响。

## 3. Ranger

配置：`.config/ranger/`（`rc.conf`、`scope.sh`、`colorschemes/`、`plugins/`）。

主要设置：

- `viewmode miller`、`column_ratios 1,3,4`；
- 预览：`preview_script ~/.config/ranger/scope.sh`、`preview_images true`、
  `preview_images_method ueberzug`（需要 ueberzug）；
- `vcs_aware true`、`vcs_backend_git enabled`；
- `hidden_filter` 忽略隐藏/缓存/备份文件；`show_hidden false`；
- 鼠标启用 `mouse_enabled true`；`preview_files/directories true`；
- 自定义键（非默认）：
  - `q` quit、`Q` quit!、`;`/`:` console；
  - `V` 在 nvim 打开当前路径、`T` 创建文件、`r` 打开方式菜单、`R` reload；
  - `F` freeze、`Ctrl-R` reset、`Ctrl-L` redraw、`Ctrl-C` abort、`Esc` normal。
- 完整标准 ranger 键位请用 `ranger` 内 `?` 查看；fish 的 `ra` 指向
`ranger`（zsh 的 `ra` 指向 `yazi`），该项目前为备用文件管理器。

## 4. Neofetch

配置：`.config/neofetch/config.conf`；运行 `neofetch`。zsh 别名 `s=neofetch`，
fish 也有 `s`。配置内容与上游 `.config` 相同。

## 5. Starship

- `starship.toml`：bash 提示符，显示目录 + git branch/status + Python 虚拟环境；
  `truncation_length = 2`、`add_newline = false`、自定义图标；
- `starship-tmux.toml`：给 tmux pane 标题用的精简版；
- 当前 tmux pane border 使用内联 `sed` 显示路径/命令，`pane_starship_title.sh`
  保留但未启用（见 `tmux.md`）。
- 校验/调试：`starship prompt --terminal-width 80`。

## 6. Lazygit

配置：`.config/lazygit/config.yml`（软链 `~/.config/lazygit/config.yml`）。

当前只有一个自定义命令：

```yaml
customCommands:
  - key: '<c-p>'
    command: "git push origin HEAD:refs/for/{{.CheckedOutBranch.Name}}"
    context: 'global'
    loadingText: 'Pushing to gerrit'
```

即 `Ctrl-P` 推送到 Gerrit `refs/for/<branch>`。用法：`lg` 别名或 yazi 中
`Ctrl-G` 打开 lazygit。注意：它只保留了这个 custom command，没有上游 `.config`
的完整主题配置。

## 6.1 Rainbarf / Byobu（tmux right-status 可选）

- `rainbarf`：CPU/RAM/battery 图；当前机器已通过 `brew install rainbarf` 安装
  1.6。`rainbarf` / `rainbarf+work` 模式会调用
  `rainbarf --no-battery --no-remaining --no-bolt --tmux --rgb`；`plain` 模式用
  `TMUX_RAINBARF=0` 明确禁用。
- `byobu`：`byobu-status tmux_right` 输出 CPU/内存/磁盘/swap/IP 等；当前机器已
  安装 `/usr/bin/byobu-status`。`byobu` / `byobu+work` 模式使用。
- 切换方式：`~/.setup/tmux/tmux-status/right-status.sh list|status|<mode>`；
  详见 [tmux.md](./tmux.md#3-状态栏)。

## 7. 镜像与包管理辅助

### pip

`.config/pip/pip.conf`（软链 `~/.config/pip/pip.conf`）：

```ini
[global]
index-url = https://pypi.tuna.tsinghua.edu.cn/simple
trusted-host = pypi.tuna.tsinghua.edu.cn
```

### Cargo/Rust

`.cargo/config.toml`（软链 `~/.cargo/config.toml`）：

- 默认 `replace-with = "rsproxy-sparse"`；
- 保留 rsproxy/tuna/ustc/aliyun/rustcc 源定义；
- `git-fetch-with-cli = true`。

`.bashrc` 中：

```bash
export RUSTUP_DIST_SERVER=https://rsproxy.cn
export RUSTUP_UPDATE_ROOT=https://rsproxy.cn/rustup
```

### Homebrew

`.bashrc` 设置中科大 USTC 镜像（brew/core/bottle/api/cask）。  
`brew.sh` 是独立的 Homebrew 中国镜像安装脚本（TUNA/USTC/Aliyun），
不由 `setup.sh` 自动调用；需要时手动运行。

### ripgrep/taplo

- `taplo.toml`：TOML 格式化配置（`align_entries`、`column_width=120`、
  `indent_tables=true`、`indent_entries=false`）。
- （按决策，`~/.ripgreprc` 软链等 `upgrade-all` 工具链项未启用。）

## 8. 字体

- `nerdfont/`：Hack、JetBrainsMono、SauceCodePro 等 Nerd Font `.ttf`；
- `nerdfont/install.sh`：
  - 默认安装到 `~/.fonts/` 并 `fc-cache -f -v`；
  - `-a` 安装到 `/usr/share/fonts/nerdfont`（需要 sudo）；
  - 非 Linux 环境（WSL/Windows）复制到 `/c/Windows/Fonts`；
- `source-code-pro/`：Source Code Pro OTF/TTF/WOFF/WOFF2；
- `source-code-pro/install.sh` 默认安装 OTF 到 `~/.fonts/`；`-a` 尝试复制到
  `/usr/share/fonts/Source-code-pro`（该目录需已存在）；
- `setup.sh` 会自动运行 `nerdfont/install.sh`；Ghostty 使用
  `SauceCodePro Nerd Font`。

## 9. Sublime 插件

`MySublimeCommands.py` 是 Sublime Text 插件（需手动放入 Sublime
`Packages/User/`，`setup.sh` 不软链）。提供命令：

- `RemoveCharCommand`
- `FindGsxaCommand`
- `FindApduCommand`
- `FindStrongboxCommand`
- `FindProvisionCommand`
- `FindBpfScriptCommand`
- `FindT1pCommand`
- `MyFindResultsListener`

主要用于在 Sublime 日志中查找 APDU/StrongBox/provision/BPF/T1P 相关记录；
非日常环境必需。

## 10. 其他根目录脚本

| 文件 | 说明 |
|---|---|
| `setup.sh` | 主安装脚本（见 `installation.md`） |
| `tmux.sh` | 创建/attach `pys1024` 多窗口 session（见 `tmux.md`） |
| `git_config.sh` | 早期 git 配置脚本（以 `.gitconfig` 为准） |
| `brew.sh` | Homebrew 中国镜像安装脚本 |
| `taplo.toml` | TOML 格式化配置 |
| `MySublimeCommands.py` | Sublime 插件 |
| `tmux/.tmux.conf` | 遗留 tmux 配置，未链接，勿使用 |
| `docs/` | 文档中心（见 `docs/README.md`） |

## 11. 本地/未跟踪文件

- `.codex/auth.json`、`.config/opencode/service.json`、`.npmrc`、`jiekouai.key`、
  `.env*`：本地密钥，忽略；不要提交；
- `docs/`、`taplo.toml`、`.opencode/skills/`：仓库文档/项目配置；
- `a.md`、`plan.md`、`Pasted image.png`：本地临时文件，不属于 setup 功能；
- `tmux/.tmux.conf`：遗留副本。
