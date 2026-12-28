# 工具与配置

## 1. Ghostty

配置：`.config/ghostty/config`（软链 `~/.config/ghostty/config`）。
安装归入可选分组 `desktop`：仅 Ubuntu 桌面环境尝试安装
（`mkasberg/ghostty-ubuntu`）；WSL 与 headless 环境返回 `SKIPPED_UNSUPPORTED`，
不在 WSL Linux 侧安装。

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

当前 Yazi 版本：`26.9.1`。配置：`.config/yazi/`。安装优先 Linuxbrew formula `yazi`
（同时提供 `yazi` 与 `ya`）；brew 不可用或安装失败时自动回退 cargo：执行上游最新的
`cargo install --force yazi-build`（该包装 crate 会同时安装 `yazi` 和 `ya`）。
Cargo fallback 需要 Rust >= 1.95、gcc/make、可访问 crates.io 与 GitHub（`yazi-build`
会 clone 源码构建）；公司内网无法访问这些资源时会失败，此时应使用预置的官方 release
二进制/内部缓存/内部 `.deb`。启用 crates.io source replacement 时，setup 会使用隔离的
临时 `CARGO_HOME`，并显式设置 `CARGO_INSTALL_ROOT` 与 `--root` 指向用户 Cargo bin 目录，
避免 `yazi-build` 因 registry 路径检查跳过 yazi/ya 安装，或把二进制误装到临时目录后被清理。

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
- `theme.toml`：自定义高对比度深色主题（适配 Ghostty `#1e1f29` 背景）：未选中 tab 使用
  浅灰字 + 深灰底，激活 tab 使用青色底 + 深色字；目录/焦点使用蓝色/青色而非浅紫，
  normal/select/unset mode 分别为青/绿/橙，并补充 which/confirm/spot/notify/pick/input/
  cmp/tasks/help/filetype 配色；
- `keymap.toml`：只使用 `[mgr] prepend_keymap` 做少量覆盖/追加，其余沿用 Yazi 26.9.1
  默认键位：
  - `Enter` / `l` → `plugin smart-enter`（目录进入、文件打开）；
  - `Ctrl-G` → `shell --block -- lazygit`；
  - `c a` → `plugin compress`；
  - `u a` / `u g` / `u G` / `u d` → yamb 添加 / 按 key 跳转 / fzf 跳转 / 按 key 删除书签；
  - 常用默认键位见 [keybindings.md](./keybindings.md#yazi)。
- Yazi 26.9+ 会拒绝 `keymap.toml`/`theme.toml` 顶层 `"$schema"` 键；仓库配置已移除该行。

## 3. Ranger

配置：`.config/ranger/`（`rc.conf`、`scope.sh`、`colorschemes/`、`plugins/`）。

主要设置：

- `viewmode miller`、`column_ratios 1,3,4`；
- 预览：`preview_script ~/.config/ranger/scope.sh`、`preview_images true`、
  `preview_images_method ueberzug`（需要 ueberzug）；
- `vcs_aware true`、`vcs_backend_git enabled`；
- `hidden_filter` 忽略隐藏/缓存/备份文件；`show_hidden false`；
- 鼠标启用 `mouse_enabled true`；`preview_files/directories true`；
- 键位：恢复使用 Ranger 默认键位（`j/k/h/l`、`Enter`、`V` visual、`E` edit、
  `Ctrl-N` 新 tab、`t` tag toggle、`u` 系列等），仅在 `rc.conf` 末尾保留两个非冲突
  扩展：
  - `Ctrl-G` 运行 lazygit；
  - `gF` 跳到 `~/.sconfig`。
- `.config/ranger/commands.py` 中的自定义命令（`:toggleVCS`、`:mkcd`、`:fzf_select`、
  `:compress`、`:extracthere`、`:paste_as_root`）仍可通过 console 调用，默认不绑定
  快捷键；
- 不再无条件 `source ~/.sconfig/ranger/rc.conf`（缺失时会导致启动崩溃）；如需私有
  覆盖请自行在本地追加并确保文件存在；
- 常用快捷键（含默认键位）见 [keybindings.md](./keybindings.md#ranger)；完整标准
  ranger 键位也可用 `ranger` 内 `?` / `F1` 查看；fish 的 `ra` 指向
  `ranger`（zsh 的 `ra` 指向 `yazi`），该项目前为备用文件管理器。

## 4. Fastfetch

运行 `fastfetch`；zsh 别名 `s=fastfetch`，fish 也有 `s`；`fzf` 别名提示同步更新。
`.config/neofetch/config.conf` 作为 neofetch 历史配置保留并软链，但 neofetch 已从 Ubuntu
26.04 apt 与 Homebrew 移除，当前使用 fastfetch 替代。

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

## 7. 镜像、包管理与代理

完整工具/镜像/代理总表见 [`environment-inventory.md`](./environment-inventory.md)。

### 包管理分工与镜像

- **apt**：系统基础/编译库/服务/aptitude/proxychains4/privoxy/OpenJDK/系统 Python
  （安装升级用 `aptitude`；更新模式默认 `safe-upgrade`）；默认 apt 源 USTC（支持
  `--mirror official/keep/auto` 与 `--mirror-profile tuna|aliyun|ustc`；`keep` 报告当前检测值，
  切换 `tuna`/`aliyun`/`ustc` 会替换此前受管镜像 host）；
- **Linuxbrew**：通用 CLI 优先使用 brew（`/home/linuxbrew/.linuxbrew`，权限不允许回退
  `~/.linuxbrew`）；安装时使用 USTC 镜像环境变量；同一工具不会同时由 apt/brew 安装；
- **pip**：本地 `~/.config/pip/pip.conf`（模板 `provision/templates/pip.conf`；
  公司内网可用 `SETUP_MIRROR_PIP_INDEX_URL`/`SETUP_MIRROR_PIP_TRUSTED_HOST` 覆盖），
  cn 默认清华源并保留 `trusted-host` 及其他用户键；`official` 只移除受管覆盖键；
- **Cargo/crates**：本地 `~/.cargo/config.toml`（模板
  `provision/templates/cargo-config.toml`），默认 `rsproxy-sparse`，保留
  tuna/ustc/aliyun/rustcc 备选源以及用户自定义段；`official` 只移除受管源覆盖；
- **Rustup**：`~/.config/setup/env.sh` 中 `RUSTUP_DIST_SERVER=https://rsproxy.cn`、
  `RUSTUP_UPDATE_ROOT=https://rsproxy.cn/rustup`；安装时也显式 export；
- **npm**：本地 `~/.npmrc` 只维护 `registry=` 行（默认 `https://registry.npmmirror.com`），
  保留 token/allow-scripts 等；Node 下载使用 npmmirror mirror；
- **Go**：`GOPROXY=https://goproxy.cn,direct`（`env.sh` + `go env -w`，仅值不同才写）；
- **Homebrew**：`env.sh` 设置 USTC（brew/core/bottle/api/cask）；
- 旧版仓库跟踪的 `.config/pip`/`.cargo/config.toml`/`.npmrc` 软链会备份迁移为本地文件，
  不再通过软链修改仓库；`.bashrc` 不再重复定义 setup 管理的 Rustup/Homebrew/Go 镜像变量，
  末尾 source `env.sh` 作为唯一来源并去重前置受管 PATH。

### 代理链（Clash Verge Rev / proxychains4 / privoxy）

- **Ubuntu 桌面**：默认 `proxy` 组从 GitHub Releases 安装 Clash Verge Rev `.deb`
  （mixed-port 7897，仅 HTTP/SOCKS 代理模式，不启用 TUN）；订阅 URL 支持交互隐藏输入
  或 `secrets.env` 的 `CLASH_PROFILE_URL`；首次 GUI 导入/激活需人工时标记
  `NEEDS_USER_ACTION` 并提示重跑；
- **WSL**：不安装 Linux Clash Verge，使用 Windows 宿主机 Clash（allow-lan + 防火墙），
  WSL 内只安装配置 `proxychains4`/`privoxy` 转发到 `CLASH_HOST:CLASH_MIXED_PORT`；
- **proxychains4**：apt 包；`/etc/proxychains4.conf` 受管块包含 `strict_chain`、
  `proxy_dns`、`remote_dns_subnet 224`、超时以及 `[ProxyList] http <host> <port>`；
- **privoxy**：apt 包；`/etc/privoxy/config` 受管块监听 `127.0.0.1:8118` /
  `[::1]:8118`，`forward / <host>:<port>`；`privoxy --config-test` 校验失败回滚；服务
  `privoxy.service` 或 `service privoxy start`（不可用时提示手动启动）；
- `.bash_func` 的 `mproxy`/`munproxy` 与 `.gitconfig` 的 `http.proxy/https.proxy`
  继续使用 `127.0.0.1:8118`；支持 `CLASH_HOST`/`CLASH_MIXED_PORT` 覆盖；
- **预下载缓存**：`~/.cache/setup/downloads/` 可提前放入 `.deb` 等安装包，脚本优先复用；
- 详细配置/验证见 [`environment-inventory.md`](./environment-inventory.md#4-代理链)。

### ripgrep/taplo

- `taplo.toml`：TOML 格式化配置（`align_entries`、`column_width=120`、
  `indent_tables=true`、`indent_entries=false`）。
- `taplo` 属于默认 `cli` 组（优先 brew）。

## 8. 字体

- `nerdfont/`：Hack、JetBrainsMono、SauceCodePro 等 Nerd Font `.ttf`；
- `nerdfont/install.sh`（幂等：内容相同跳过，仅变化时 `fc-cache -f`）：
  - 默认安装到 `~/.fonts/`；可用 `SETUP_FONTS_DIR` 覆盖；
  - `-a` 安装到 `/usr/share/fonts/nerdfont`（需要 sudo）；
  - WSL（`SETUP_WSL=1` 或 `WSL_DISTRO_NAME`）额外复制到 `/mnt/c/Windows/Fonts`
    （`SETUP_WINDOWS_FONTS_DIR` 覆盖；目录不可写退出 3，任务记 `NEEDS_USER_ACTION` 提示手动复制）；
- `source-code-pro/`：Source Code Pro OTF/TTF/WOFF/WOFF2；
- `source-code-pro/install.sh` 同样幂等、支持 env 覆盖与 WSL Windows 复制；由可选
  `fonts-extra` 组触发；
- 默认 `fonts` 组运行 `nerdfont/install.sh`；Ghostty 使用 `SauceCodePro Nerd Font`。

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
