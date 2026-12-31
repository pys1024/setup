# 环境支持总清单（Provisioning Inventory）

本文件是 `setup.sh` 环境 provisioning 的**长期维护总清单**：列出当前仓库支持安装/配置
的全部分组、工具、语言环境、镜像源、代理链、私有数据和运维命令。

维护规则（新增/删除/修改工具或配置时同步更新）：

- 实现清单：`provision/manifests/*.tsv`
- 任务实现：`provision/tasks/*.sh`、`provision/lib/*.sh`
- 本清单：`docs/environment-inventory.md`
- 设计与决策：[`provisioning-design-2026-12-23.md`](./provisioning-design-2026-12-23.md)
- Agent 快速开发/扩展指南：[`development.md`](./development.md)
- 安装/使用说明：[`installation.md`](./installation.md)、[`tools.md`](./tools.md)、
  [`shell.md`](./shell.md)、[`troubleshooting.md`](./troubleshooting.md)

## 1. 分组

所有任务与工具按分组管理，支持 `./setup.sh --only <groups>`、`--skip <groups>`、
`--include-optional`、`--check`/`--status`（只读状态报告）、`--list-groups`。

| 分组 | 默认模式 | 说明 |
|---|---|---|
| `system` | default | apt 基础包/编译库/系统服务；aptitude、proxychains4、privoxy、Python/Java 系统包 |
| `mirrors` | default | apt、pip、npm、cargo/crates、rustup、Homebrew、Go 镜像配置 |
| `proxy` | default | Clash Verge Rev（Ubuntu 桌面）、proxychains4、privoxy 与代理链验证；WSL 使用 Windows 宿主代理 |
| `dotfiles` | default | dotfiles/config 软链与旧本地配置迁移 |
| `skills` | default | 按 `provision/manifests/skills.tsv` 安装/校验全局 OpenCode skills（当前 `update-commit`） |
| `shell` | default | `~/.config/setup/env.sh` 与 tracked shell source hook |
| `tmux` | default | tmux 配置、脚本、状态栏基础验证（键位保持 `C-x` prefix） |
| `fonts` | default | Nerd Fonts；WSL 同时复制到 Windows 字体目录 |
| `brew` | default | Linuxbrew 安装/镜像/受管 formula 更新 |
| `node` | default | nvm + Node.js LTS（18.04 默认 Node 16）+ npm（npmmirror）；升级时迁移全局 npm 包 |
| `rust` | default | rustup/rustc/cargo（rsproxy） |
| `go` | default | Go 工具链（>=1.25.1，brew 优先，tarball 回退） |
| `python` | default | 系统 Python/pip/venv（apt + pip 镜像） |
| `java` | default | OpenJDK JDK（自动 21 → 17 → 11 → 8 回退） |
| `cli` | default | 通用 CLI 工具（provider 优先 Linuxbrew） |
| `agent-tracker` | default | vendored agent-tracker Go 构建 |
| `services` | default | agent-tracker systemd user service（无 systemd 环境跳过并提示） |
| `desktop` | optional | Ghostty（仅 Ubuntu 桌面；WSL/headless 跳过） |
| `agent-cli` | optional | OpenCode、Codex CLI、ccusage、`@dbalabka/notify-send-wsl` |
| `python-extras` | optional | `uv`、`ipython`、`pudb` |
| `fonts-extra` | optional | Source Code Pro 字体 |

## 2. 工具与组件

### 2.1 APT 基础包与系统组件（`provision/manifests/apt-packages.tsv`）

apt 安装/升级统一使用 `aptitude`（仅 bootstrap 安装 aptitude 自身时使用 `apt-get`）；
更新模式默认 `aptitude -y safe-upgrade`，`--apt-full-upgrade` 才执行 `full-upgrade`。

| package | group | required | condition | note |
|---|---|---|---|---|
| `build-essential` | system | 1 | - | compiler and make |
| `libssl-dev` | system | 1 | - | OpenSSL headers |
| `zlib1g-dev` | system | 1 | - | zlib headers |
| `libffi-dev` | system | 1 | - | libffi headers |
| `libreadline-dev` | system | 1 | - | readline headers |
| `libsqlite3-dev` | system | 1 | - | SQLite headers |
| `sqlite3` | system | 1 | - | SQLite CLI for OpenCode session lookup |
| `libbz2-dev` | system | 1 | - | bzip2 headers |
| `liblzma-dev` | system | 1 | - | xz/lzma headers |
| `tk-dev` | system | 1 | - | Tk headers |
| `libncurses-dev` | system | 1 | ubuntu>=20.04 | ncurses headers |
| `libncurses5-dev` | system | 1 | ubuntu<20.04 | ncurses headers (Ubuntu 18.04) |
| `git` | system | 1 | - | git |
| `curl` | system | 1 | - | curl |
| `wget` | system | 1 | - | wget |
| `ca-certificates` | system | 1 | - | TLS certificates |
| `gnupg` | system | 1 | - | gpg |
| `lsb-release` | system | 1 | - | LSB release info |
| `software-properties-common` | system | 1 | - | apt repository helpers |
| `unzip` | system | 1 | - | unzip |
| `zip` | system | 1 | - | zip |
| `tar` | system | 1 | - | tar |
| `xz-utils` | system | 1 | - | xz utilities |
| `file` | system | 1 | - | file utility |
| `procps` | system | 1 | - | process utilities |
| `iproute2` | system | 1 | - | `ss` network sockets for Activity Monitor and port checks |
| `net-tools` | system | 1 | - | netstat for mnet shell function |
| `locales` | system | 1 | - | locales |
| `pkg-config` | system | 1 | - | pkg-config |
| `fontconfig` | system | 1 | - | fontconfig |
| `aptitude` | system | 1 | - | aptitude package manager |
| `proxychains4` | system | 1 | - | proxychains4 |
| `privoxy` | system | 1 | - | privoxy HTTP proxy |
| `libnotify-bin` | system | 1 | - | notify-send |
| `xclip` | system | 1 | - | X11 clipboard |
| `wl-clipboard` | system | 1 | ubuntu>=20.04 | Wayland clipboard |
| `python3` | system | 1 | - | Python 3 |
| `python3-pip` | system | 1 | - | pip |
| `python3-venv` | system | 1 | - | venv |
| `python3-dev` | system | 1 | - | Python development headers |

条件列支持 `ubuntu>=20.04`、`ubuntu<20.04`、`desktop`、`non-wsl`、`wsl` 等
`manifest_condition_ok` 规则；Ubuntu 18.04 用 `libncurses5-dev` 替代 `libncurses-dev`，
`wl-clipboard` 仅在 20.04+ 安装。Java 候选包按 `21 -> 17 -> 11 -> 8` 选择可用版本。

### 2.2 工具总表（`provision/manifests/tools.tsv`）

provider 原则：同一工具只由一个 provider 管理；通用 CLI 优先 Linuxbrew，系统基础/库/服务用
apt，Node 用 nvm，Rust 用 rustup，Python 系统包用 apt；cargo 仅用于 Rust 子命令或
brew 不可用时的 fallback；首选 provider 安装失败时也会按 `provider_prefs` 顺序尝试后续
provider（例如 brew 安装失败后回退 cargo）。已存在的外部工具若满足检测则不重复安装。
WSL 下命令检测会跳过 Windows 挂载路径（`/mnt/<drive>/...`）及
`.exe`/`.cmd`/`.bat`/`.com`/`.ps1`，因此 Windows 侧安装的 `codex`/`opencode`/`npm` 等不会被
误报为 WSL 已就绪；自定义 Windows 挂载根可通过 `SETUP_WSL_WINDOWS_MOUNT_ROOT` 指定。

| id | group | default | required | providers | selector | verify | WSL/桌面 | 说明 |
|---|---|---|---|---|---|---|---|---|
| `tmux` | cli | 1 | 1 | brew,apt | `tmux` | `tmux` | ok/ok | tmux |
| `vim` | cli | 1 | 1 | brew,apt | `vim` | `vim` | ok/ok | vim |
| `neovim` | cli | 1 | 1 | brew,apt | `neovim` | `nvim` | ok/ok | neovim |
| `htop` | cli | 1 | 1 | brew,apt | `htop` | `htop` | ok/ok | htop |
| `jq` | cli | 1 | 1 | brew,apt | `jq` | `jq` | ok/ok | jq |
| `fzf` | cli | 1 | 1 | brew,apt | `fzf` | `fzf` | ok/ok | fzf |
| `lazygit` | cli | 1 | 1 | brew | `lazygit` | `lazygit` | ok/ok | lazygit |
| `yq` | cli | 1 | 1 | brew | `yq` | `yq` | ok/ok | yq |
| `rainbarf` | cli | 1 | 1 | brew | `rainbarf` | `rainbarf` | ok/ok | rainbarf |
| `byobu` | cli | 1 | 1 | brew,apt | `byobu` | `byobu` | ok/ok | byobu |
| `yazi` | cli | 1 | 1 | brew,cargo | `yazi` | `yazi` | ok/ok | yazi（brew 优先，失败回退 cargo `yazi-build`） |
| `ya` | cli | 1 | 1 | brew,cargo | `yazi` | `ya` | ok/ok | yazi CLI `ya`（brew formula `yazi`，cargo `yazi-build`） |
| `ranger` | cli | 1 | 1 | brew,apt | `ranger` | `ranger` | ok/ok | ranger |
| `fastfetch` | cli | 1 | 1 | brew,apt | `fastfetch` | `fastfetch` | ok/ok | fastfetch |
| `taplo` | cli | 1 | 1 | brew | `taplo` | `taplo` | ok/ok | taplo |
| `bat` | cli | 1 | 1 | brew,cargo | `bat` | `bat` | ok/ok | bat |
| `eza` | cli | 1 | 1 | brew,cargo | `eza` | `eza` | ok/ok | eza |
| `ripgrep` | cli | 1 | 1 | brew,cargo | `ripgrep` | `rg` | ok/ok | ripgrep |
| `fd` | cli | 1 | 1 | brew,cargo | `fd` | `fd` | ok/ok | fd |
| `dust` | cli | 1 | 1 | brew,cargo | `dust` | `dust` | ok/ok | dust |
| `bottom` | cli | 1 | 1 | brew,cargo | `bottom` | `btm` | ok/ok | bottom |
| `delta` | cli | 1 | 1 | brew,cargo | `git-delta` | `delta` | ok/ok | git-delta |
| `watchexec` | cli | 1 | 1 | brew,cargo | `watchexec` | `watchexec` | ok/ok | watchexec |
| `hyperfine` | cli | 1 | 1 | brew,cargo | `hyperfine` | `hyperfine` | ok/ok | hyperfine |
| `starship` | cli | 1 | 1 | brew,cargo | `starship` | `starship` | ok/ok | starship |
| `tealdeer` | cli | 1 | 1 | brew,cargo | `tealdeer` | `tldr` | ok/ok | tealdeer |
| `hexyl` | cli | 1 | 1 | brew,cargo | `hexyl` | `hexyl` | ok/ok | hexyl |
| `zoxide` | cli | 1 | 1 | brew,cargo | `zoxide` | `zoxide` | ok/ok | zoxide |
| `tree-sitter` | cli | 1 | 1 | brew,cargo | `tree-sitter-cli` | `tree-sitter` | ok/ok | tree-sitter |
| `jaq` | cli | 1 | 1 | brew,cargo | `jaq` | `jaq` | ok/ok | jaq |
| `procs` | cli | 1 | 1 | brew,cargo | `procs` | `procs` | ok/ok | procs |
| `just` | cli | 1 | 1 | brew,cargo | `just` | `just` | ok/ok | just |
| `cargo-edit` | cli | 1 | 1 | cargo | `cargo-edit` | `cargo-add` | ok/ok | cargo-edit |
| `cargo-watch` | cli | 1 | 1 | cargo | `cargo-watch` | `cargo-watch` | ok/ok | cargo-watch |
| `nvm` | node | 1 | 1 | nvm | `nvm` | `nvm` | ok/ok | nvm |
| `node` | node | 1 | 1 | nvm | `node` | `node` | ok/ok | node（18.04 默认 Node 16，其余 LTS） |
| `npm` | node | 1 | 1 | nvm | `npm` | `npm` | ok/ok | npm |
| `rustup` | rust | 1 | 1 | rustup | `rustup` | `rustup` | ok/ok | rustup |
| `rustc` | rust | 1 | 1 | rustup | `rustc` | `rustc` | ok/ok | rustc |
| `cargo` | rust | 1 | 1 | rustup | `cargo` | `cargo` | ok/ok | cargo |
| `go` | go | 1 | 1 | brew,apt | `go` | `go` | ok/ok | go |
| `python3` | python | 1 | 1 | apt | `python3` | `python3` | ok/ok | python3 |
| `pip3` | python | 1 | 1 | apt | `python3-pip` | `pip3` | ok/ok | pip3 |
| `java` | java | 1 | 1 | apt | `openjdk-21-jdk` | `java` | ok/ok | java（21→17→11→8 回退） |
| `javac` | java | 1 | 1 | apt | `openjdk-21-jdk` | `javac` | ok/ok | javac（21→17→11→8 回退） |
| `ghostty` | desktop | 0 | 0 | brew,apt | `ghostty` | `ghostty` | ok/ok | Ghostty terminal (desktop only) |
| `opencode` | agent-cli | 0 | 0 | npm | `@opencode/cli` | `opencode` | ok/ok | OpenCode CLI (optional) |
| `codex` | agent-cli | 0 | 0 | npm | `@openai/codex` | `codex` | ok/ok | Codex CLI (optional) |
| `ccusage` | agent-cli | 0 | 0 | npm | `ccusage` | `ccusage` | ok/ok | ccusage CLI (optional) |
| `notify-send-wsl` | agent-cli | 0 | 0 | npm | `@dbalabka/notify-send-wsl` | `notify-send-wsl` | ok/ok | WSL notification helper (optional) |
| `uv` | python-extras | 0 | 0 | brew,pip | `uv` | `uv` | ok/ok | uv Python package manager (optional) |
| `ipython` | python-extras | 0 | 0 | uv,pip | `ipython` | `ipython` | ok/ok | ipython (optional) |
| `pudb` | python-extras | 0 | 0 | uv,pip | `pudb` | `pudb` | ok/ok | pudb (optional) |

### 2.3 Linuxbrew formula 清单（`provision/manifests/brew-packages.tsv`）

Linuxbrew 默认安装到 `/home/linuxbrew/.linuxbrew`（权限不允许时回退 `~/.linuxbrew`）；
`--update` 时只升级本清单中的受管且 outdated formula。

| formula | group | required | binary | note |
|---|---|---|---|---|
| `tmux` | cli | 1 | `tmux` | tmux |
| `vim` | cli | 1 | `vim` | vim |
| `neovim` | cli | 1 | `nvim` | neovim |
| `htop` | cli | 1 | `htop` | htop |
| `jq` | cli | 1 | `jq` | jq |
| `fzf` | cli | 1 | `fzf` | fzf |
| `lazygit` | cli | 1 | `lazygit` | lazygit |
| `yq` | cli | 1 | `yq` | yq |
| `rainbarf` | cli | 1 | `rainbarf` | rainbarf |
| `byobu` | cli | 1 | `byobu` | byobu |
| `yazi` | cli | 1 | `yazi` | yazi（formula 同时提供 `ya`） |
| `ranger` | cli | 1 | `ranger` | ranger |
| `fastfetch` | cli | 1 | `fastfetch` | fastfetch |
| `taplo` | cli | 1 | `taplo` | taplo |
| `bat` | cli | 1 | `bat` | bat |
| `eza` | cli | 1 | `eza` | eza |
| `ripgrep` | cli | 1 | `rg` | ripgrep |
| `fd` | cli | 1 | `fd` | fd |
| `dust` | cli | 1 | `dust` | dust |
| `bottom` | cli | 1 | `btm` | bottom |
| `git-delta` | cli | 1 | `delta` | delta |
| `watchexec` | cli | 1 | `watchexec` | watchexec |
| `hyperfine` | cli | 1 | `hyperfine` | hyperfine |
| `starship` | cli | 1 | `starship` | starship |
| `tealdeer` | cli | 1 | `tldr` | tealdeer |
| `hexyl` | cli | 1 | `hexyl` | hexyl |
| `zoxide` | cli | 1 | `zoxide` | zoxide |
| `tree-sitter-cli` | cli | 1 | `tree-sitter` | tree-sitter |
| `jaq` | cli | 1 | `jaq` | jaq |
| `procs` | cli | 1 | `procs` | procs |
| `just` | cli | 1 | `just` | just |

### 2.4 Cargo fallback / 子命令清单（`provision/manifests/cargo-tools.tsv`）

| crate | binary | group | required | note |
|---|---|---|---|---|
| `bat` | `bat` | cli | 1 | bat |
| `eza` | `eza` | cli | 1 | eza |
| `ripgrep` | `rg` | cli | 1 | ripgrep |
| `fd-find` | `fd` | cli | 1 | fd |
| `du-dust` | `dust` | cli | 1 | dust |
| `bottom` | `btm` | cli | 1 | bottom |
| `git-delta` | `delta` | cli | 1 | delta |
| `watchexec-cli` | `watchexec` | cli | 1 | watchexec |
| `hyperfine` | `hyperfine` | cli | 1 | hyperfine |
| `starship` | `starship` | cli | 1 | starship |
| `tealdeer` | `tldr` | cli | 1 | tealdeer |
| `hexyl` | `hexyl` | cli | 1 | hexyl |
| `zoxide` | `zoxide` | cli | 1 | zoxide |
| `tree-sitter-cli` | `tree-sitter` | cli | 1 | tree-sitter |
| `jaq` | `jaq` | cli | 1 | jaq |
| `procs` | `procs` | cli | 1 | procs |
| `just` | `just` | cli | 1 | just |
| `yazi-build` | `yazi` | cli | 1 | yazi（官方 wrapper，`cargo install --force yazi-build`） |
| `yazi-build` | `ya` | cli | 1 | yazi CLI `ya`（同一 wrapper 同时安装 yazi/ya） |
| `cargo-edit` | `cargo-add` | cli | 1 | cargo-edit |
| `cargo-watch` | `cargo-watch` | cli | 1 | cargo-watch |

### 2.5 全局 agent skills 清单（`provision/manifests/skills.tsv`）

OpenCode 全局 discovery 目录为 `~/.config/opencode/skills`；本仓库通过
`~/.config/opencode -> .config/opencode` 软链使仓库内 skills 全局可用。`skills` 任务
（默认分组，依赖 `dotfiles`）按清单校验 frontmatter（`name`/`description`），目标缺失时
安装软链，报告 `skill:<id>` 状态。

| id | scope | source | target | default | required | 说明 |
|---|---|---|---|---|---|---|
| `update-commit` | opencode | `.config/opencode/skills/update-commit` | `~/.config/opencode/skills/update-commit` | 1 | 1 | 根据 HEAD 真实改动更新提交说明（amend only，保留 trailer） |

新增 skill：创建 `.config/opencode/skills/<id>/SKILL.md`（frontmatter 含 `name` 和
`description`），在清单增加一行，运行 `./setup.sh --only skills` 或默认 `./setup.sh`；
可用 `./setup.sh --list-skills` 查看清单。

### 2.6 配置与部署内容

- 软链（由 `dotfiles` 任务管理）：`.setup`、`.bashrc`、`.bash_alias`、`.bash_func`、
  `.inputrc`、`.vimrc`、`.fzfrc`、`.gitconfig`、`.gitprompt`、`.tmux.conf`、`tmux.sh`、
  `.codex/{config.toml,auth.json,AGENTS.md,notify.py}`、
  `.config/{opencode,agent-tracker,systemd/user/agent-tracker-server.service,ghostty,
  lazygit,zsh,fish,ranger,fastfetch,yazi}`、`.config/starship.toml`、
  `.config/starship-tmux.toml`；`.config/opencode` 内含全局 `skills/update-commit`
- 用户本地生成配置（不修改仓库跟踪文件）：
  - `~/.config/setup/env.sh`：setup 管理的 PATH 去重前置与 Rustup/Homebrew/Go 镜像环境
    唯一来源（`.bashrc`/zsh 末尾 source，重复 source 幂等）
  - `~/.config/setup/secrets.env`：私有数据（600，默认模板
    `provision/templates/secrets.env.example`）
  - `~/.npmrc`、`~/.config/pip/pip.conf`、`~/.cargo/config.toml`：由镜像任务维护，
    保留用户其他配置/token；旧仓库软链首次迁移时备份为本地文件
  - `~/.cache/setup/downloads/`：可选预下载缓存
- 字体：`nerdfont/install.sh`（Nerd Fonts，WSL 复制到 `/mnt/c/Windows/Fonts`）、
  `source-code-pro/install.sh`（可选 `fonts-extra`）
- tmux：`.tmux.conf`、`tmux/scripts/`、`tmux/tmux-status/`、`right-status.sh`；
  可选状态栏组件 `rainbarf`/`byobu`
- 服务：`.config/agent-tracker/bin/*`（tracker-server/client/mcp/agent）与
  `agent-tracker-server.service`

## 3. 镜像

`--mirror` 模式：`cn`（默认国内源）、`official`（主动恢复官方源）、`keep`（只检测并报告
当前值、不写文件）、`auto`（探测后选择）。镜像配置写入本地生成文件，不修改仓库跟踪文件。

公司内部镜像可在环境变量或 `~/.config/setup/secrets.env` 覆盖（环境变量优先）：

| 变量 | 组件 | 说明 |
|---|---|---|
| `SETUP_MIRROR_APT_URI` | Ubuntu apt archive | 内部 archive URI；`SECURITY_URI` 未设置时复用，`PORTS_URI` 未设置时由 `/ubuntu` 推导 `/ubuntu-ports` |
| `SETUP_MIRROR_APT_SECURITY_URI` | apt security | 可选；默认同 archive |
| `SETUP_MIRROR_APT_PORTS_URI` | apt ports | 可选；arm64 等 `ubuntu-ports` 路径 |
| `SETUP_MIRROR_PIP_INDEX_URL` | pip | 内部 `index-url`；`SETUP_MIRROR_PIP_TRUSTED_HOST` 未设置时从 URL 推导 host |
| `SETUP_MIRROR_PIP_TRUSTED_HOST` | pip | 可选 |
| `SETUP_MIRROR_NPM_REGISTRY` | npm | 内部 registry，保留 `.npmrc` 其他内容 |
| `SETUP_MIRROR_CARGO_INDEX` | Cargo/crates | 完整 index URL（如 `sparse+http://mirror/index/`） |
| `SETUP_MIRROR_RUSTUP_DIST_SERVER` | rustup | 内部 dist server；`SETUP_MIRROR_RUSTUP_UPDATE_ROOT` 未设置时追加 `/rustup` |
| `SETUP_MIRROR_RUSTUP_UPDATE_ROOT` | rustup | 可选 |
| `SETUP_MIRROR_GOPROXY` | Go | 内部 `GOPROXY`（如 `http://mirror/goproxy,direct`） |
| `SETUP_MIRROR_BREW_BASE_URL` | Homebrew | 基址，派生 `brew.git`/`homebrew-core.git`/`homebrew-bottles`/`homebrew-bottles/api`/`homebrew-cask.git` |

默认 `cn` 策略使用这些内部目标；`--mirror official` 恢复官方，`--mirror keep` 保留已有内部
配置不改写；`--mirror auto` 探测 `SETUP_MIRROR_APT_URI`（未设置时探测 USTC）。完整配置步骤
和示例见 [`installation.md`](./installation.md#24-镜像与代理)。其他下载入口可用
`NVM_INSTALL_URL`、`RUSTUP_INIT_URL`、`SETUP_GO_MIRROR_BASE`、`SETUP_BREW_INSTALL_URL`、
`SETUP_UV_INSTALL_URL`、`SETUP_GHOSTTY_INSTALL_URL`、`CLASH_VERGE_DEB_URL` 覆盖。

| 组件 | 默认（cn） | 写入位置/方式 | 校验 |
|---|---|---|---|
| Ubuntu apt | USTC `https://mirrors.ustc.edu.cn/ubuntu`（`ubuntu-ports` arm64；可 `--mirror-profile tuna/aliyun`） | `/etc/apt/sources.list` 或 `ubuntu.sources`（deb822）受管 host 替换；保留第三方源；备份 | `aptitude update`（bootstrap 前 `apt-get update`），失败回滚 |
| pip | 清华 `https://pypi.tuna.tsinghua.edu.cn/simple` | `~/.config/pip/pip.conf`（模板 `provision/templates/pip.conf`，保留其他用户键） | 文件内容比对，幂等 |
| npm | `https://registry.npmmirror.com` | `~/.npmrc` 的 `registry=` 行，保留 token/allow-scripts 等 | 文件内容比对 |
| Cargo/crates | `rsproxy-sparse` | `~/.cargo/config.toml`（模板 `provision/templates/cargo-config.toml`，保留自定义段） | 文件内容比对 |
| Rustup | `https://rsproxy.cn` / `https://rsproxy.cn/rustup` | `~/.config/setup/env.sh` | 环境变量/安装时 export |
| Homebrew | USTC（brew/core/bottle/api/cask） | `~/.config/setup/env.sh` + 安装时 export | `brew config` / 环境变量 |
| Go | `https://goproxy.cn,direct` | `~/.config/setup/env.sh` + Go 安装/更新时 `go env -w GOPROXY=...` | 文件内容 / 安装时校验 |

## 4. 代理链

参考本机拓扑，不复制本机订阅 URL/节点/密钥：

```text
应用 / git / mproxy / curl ─→ privoxy 127.0.0.1:8118 ─┐
proxychains4 / proxychains ─→ 127.0.0.1:7897 ─────────┼─→ Clash Verge Rev (verge-mihomo mixed-port 7897)
                                                       ┘
```

- **Clash Verge Rev**（仅 Ubuntu 桌面默认安装）：GitHub Releases `.deb`，检测
  `clash-verge`/`verge-mihomo` 与 mixed-port `7897`；支持预下载缓存
  `~/.cache/setup/downloads/clash-verge_<arch>.deb`、`CLASH_VERGE_VERSION`/URL 覆盖；
  桌面可写 `~/.config/autostart/Clash Verge.desktop`；不在 WSL Linux 安装。
- **WSL**：Clash Verge 运行在 Windows 宿主；WSL 内安装/配置 `proxychains4`、`privoxy`，
  转发目标为 `CLASH_HOST:CLASH_MIXED_PORT`（默认检测或 secrets/询问 `CLASH_HOST`）；
  需 Windows 侧开启 allow-lan/防火墙；端口不可达时标记 `NEEDS_USER_ACTION` 并提示重跑。
- **proxychains4**：apt 包 `proxychains4`；配置 `/etc/proxychains4.conf` 受管块：
  `strict_chain`、`proxy_dns`、`remote_dns_subnet 224`、
  `tcp_read_time_out 15000`、`tcp_connect_time_out 8000`、
  `[ProxyList] http <CLASH_HOST> <CLASH_MIXED_PORT>`。
- **privoxy**：apt 包 `privoxy`；配置 `/etc/privoxy/config` 受管块：
  `listen-address 127.0.0.1:8118`、`listen-address [::1]:8118`、
  `forward / <CLASH_HOST>:<CLASH_MIXED_PORT>`；`privoxy --config-test` 校验失败回滚；
  systemd 不可用时尝试 `service privoxy start`，仍失败提示手动启动。
- 现有 `.bash_func` 的 `mproxy`/`munproxy` 与 `.gitconfig` 的
  `http.proxy/https.proxy=127.0.0.1:8118` 继续指向 privoxy。
- 代理配置、profile URL 不写入日志/报告；代理未就绪时依赖代理的任务等待重跑。
- `setup.sh` 联网命令的出口优先级：`SETUP_PROXY_URL`（环境变量或 secrets）→ 标准
  `http_proxy`/`https_proxy`/`all_proxy`（大小写）→ 本机 privoxy 8118 → 直连；代理失败
  后最多再试一次直连（`SETUP_NETWORK_RETRY_DIRECT=0` 可关闭）；本地回环代理端口未监听
  时自动忽略，避免残留 `mproxy` 环境卡住；`curl`/下载有可配置超时，不可达资源报告错误
  并继续其他任务。完整配置示例和注意事项见
  [`installation.md`](./installation.md#24-镜像与代理)。

公司内部 Proxy 相关配置：

| key / 变量 | 来源 | 说明 |
|---|---|---|
| `SETUP_PROXY_URL` | 环境变量或 `secrets.env` | 显式 HTTP(S) 代理 URL（凭证不写入日志/报告） |
| `http_proxy` / `https_proxy` / `all_proxy`（含大写） | 环境变量 | 标准代理变量；仅在未设置 `SETUP_PROXY_URL` 时使用；保留各自值和 `no_proxy` |
| `no_proxy` / `NO_PROXY` | 环境变量 | 不走代理的主机列表，默认 `localhost,127.0.0.1,::1` |
| `SETUP_USE_PROXY=1` | 环境变量 | 强制使用本机 privoxy `127.0.0.1:8118`（即使未监听也会尝试） |
| `SETUP_USE_PROXY=0` | 环境变量 | 关闭本机 `127.0.0.1:8118` 自动探测；显式 `SETUP_PROXY_URL`/标准代理仍生效 |
| `SETUP_NETWORK_RETRY_DIRECT` | 环境变量 | 代理失败后是否再试直连，默认 `1`；`0` 关闭 |
| `SETUP_NETWORK_CONNECT_TIMEOUT` / `SETUP_NETWORK_MAX_TIME` | 环境变量 | curl 拉取超时秒数，默认 `8` / `60` |
| `SETUP_NETWORK_PROBE_CONNECT_TIMEOUT` / `SETUP_NETWORK_PROBE_MAX_TIME` | 环境变量 | 镜像探测超时秒数，默认 `5` / `15` |
| `SETUP_NETWORK_DOWNLOAD_CONNECT_TIMEOUT` / `SETUP_NETWORK_DOWNLOAD_MAX_TIME` | 环境变量 | 下载超时秒数，默认 `10` / `300` |

公司已有 HTTP(S) Proxy 时可设置 `SETUP_PROXY_URL` 并加 `--skip proxy`，跳过 Clash
Verge/proxychains4/privoxy 本地代理链配置。若本机 8118 被其他程序占用或返回 502，
可设 `SETUP_USE_PROXY=0` 禁用自动使用 8118；启动日志中的 `Network: ... source=local`
可确认是否命中了本机代理。

## 5. 私有数据与人工步骤

私有文件：`~/.config/setup/secrets.env`（权限 600，`--secrets-file` 可覆盖路径；
模板 `provision/templates/secrets.env.example`；不入 git、不打印真实值）。

| key | 说明 |
|---|---|
| `SETUP_PROXY_URL` | 公司内网/自定义 HTTP(S) 代理 URL（环境变量优先于此处）；标准 `http_proxy`/`https_proxy`/`all_proxy` 仅环境变量；凭证不写入日志/报告 |
| `SETUP_MIRROR_*` | 公司内部镜像覆盖（apt/pip/npm/cargo/rustup/brew/go，完整变量表见 §3），也可用同名环境变量 |
| `CLASH_PROFILE_URL` | Ubuntu 桌面 Clash Verge 订阅 profile URL（仅桌面 Linux Clash Verge 使用；WSL 不需要） |
| `CLASH_HOST` | Clash mixed-port 主机，默认 `127.0.0.1`；WSL 填 Windows 宿主 IP/可解析地址 |
| `CLASH_MIXED_PORT` | Clash mixed-port，默认 `7897` |

需要人工/GUI 操作时任务状态为 `NEEDS_USER_ACTION`，依赖任务跳过，提示操作步骤：
填写 secrets 文件、在 Clash Verge GUI 导入/激活订阅、启动 Windows Clash/privoxy、
手动放置预下载 `.deb`、非 systemd 环境手动启动服务等。完成后再执行同一脚本，按真实
端口/进程/文件状态自动继续；必需任务等待人工操作时退出码为 `3`。不支持的
WSL/headless 桌面组件标记 `SKIPPED_UNSUPPORTED`。

公开测试与配置校验命令：

```bash
bash tests/provision/run.sh
bash tests/provision/run-docker-matrix.sh --dry-run-only

ghostty +validate-config --config-file="$HOME/.config/ghostty/config"
TMUX_TMPDIR=/tmp/tmux-check tmux -f ~/.tmux.conf new-session -d -s check
TMUX_TMPDIR=/tmp/tmux-check tmux kill-server
```

## 6. 常用命令

所有参数都支持短/长两种格式（如 `-c/--check`、`-u/--update`、`-o/--only`、
`-f/--secrets-file`、`-j/--report-json`）；完整列表见 `./setup.sh -h`。

```bash
./setup.sh                         # 默认 ensure：已满足跳过，缺失安装
./setup.sh -u, --update            # 升级受管工具/包/工具链
./setup.sh --check                 # 只读检测当前环境并输出状态报告
./setup.sh --dry-run               # 只输出计划/报告，不写任何文件
./setup.sh --only system,mirrors   # 只运行指定分组（自动展开依赖）
./setup.sh --skip agent-cli        # 跳过可选/指定分组
./setup.sh --skip proxy            # 已有公司 HTTP(S) Proxy 时跳过本地 Clash/proxychains/privoxy 链
./setup.sh --include-optional      # 全量运行时包含可选分组
./setup.sh --mirror cn|official|keep|auto
./setup.sh --only mirrors --dry-run  # 检查内部镜像/默认镜像计划
./setup.sh --secrets-file ~/.config/setup/secrets.env  # 指定内部 proxy/镜像/私有数据文件
./setup.sh --list-groups
./setup.sh --list-tools
./setup.sh --list-skills
./setup.sh --non-interactive --secrets-file ~/.config/setup/secrets.env
./setup.sh --report-json ~/setup-report.json  # optional explicit JSON export
./setup.sh lazygit|fzf|ghostty     # 兼容旧手动工具入口
```

- 报告/日志：控制台结束报告 + `~/.local/state/setup/logs/` 与
  `~/.local/state/setup/reports/`；`--dry-run` 只输出 stdout。
- 输出：TTY 下彩色日志 + 底部固定状态区（4 行：与滚动输出之间的 `-` 分割线、进度条、
  当前任务、最近日志/命令与累计耗时；命令输出在上方滚动）+ 结束报告前分割线 + 彩色结束
  报告与总耗时 `Total elapsed`；`--no-color` 关闭颜色，`SETUP_NO_UI=1` 关闭固定状态区，
  非 TTY/日志纯文本。
- 退出码：0 成功/跳过；1 required 失败；2 preflight/不支持；3 等待用户操作。
- sudo：normal/update 开始时交互输入一次密码并由 keepalive 保持到结束，后续 root 命令不
  再提示；`--dry-run`/`--list-*` 不提示；`--non-interactive`/无 TTY 使用 `sudo -n`。

### 镜像/代理验证

```bash
# apt 源与校验
grep -R '^URIs:' /etc/apt/sources.list /etc/apt/sources.list.d/ 2>/dev/null

# pip / npm / cargo / go
cat ~/.config/pip/pip.conf
npm config get registry
cat ~/.cargo/config.toml
go env GOPROXY

# 内部 proxy 是否被识别（启动日志）
./setup.sh --dry-run --only mirrors | grep -E 'Network:|=== Mirrors ===' || true
# 也可直接查看镜像报告中的解析值/计划
./setup.sh --only mirrors --dry-run

# 代理链
cat /etc/proxychains4.conf
grep -E 'listen-address|forward /' /etc/privoxy/config
git config --get http.proxy
systemctl status privoxy --no-pager
```

## 7. 更新、备份与回滚

- **ensure**：真实状态满足则不安装、不写配置、不重启、不创建备份目录；
- **update**：`aptitude safe-upgrade`（可 `--apt-full-upgrade`）、`brew upgrade` 受管
  formula、`rustup update`、`nvm install --lts`（Ubuntu 18.04 为 Node 16）及版本变化时的
  `nvm reinstall-packages <旧默认版本>`（迁移全局 npm 包）、Go 更新等由对应任务报告；
- **nvm 活动版本**：`setup.sh`/`--check` 只激活 `NVM_BIN` 或 nvm default alias 对应版本的
  `bin`（以及 `$HOME/.local/bin`、`$HOME/.cargo/bin`、Go bin），不会遍历所有
  `~/.nvm/versions/node/*/bin`，避免报告或运行旧版本里的全局工具；
- 备份：所有用户文件/软链与系统配置（apt 源、proxychains4/privoxy 等）统一备份到
  `~/.local/state/setup/backups/<timestamp>/`（保留相对路径；`SETUP_BACKUP_DIR`/
  `SETUP_STATE_BACKUP_DIR` 可覆盖），仓库根不再产生 `bak_*` 目录；
- 失败回滚：apt 源校验失败恢复原文件；privoxy 配置测试失败恢复原配置；
- 日志/报告：`~/.local/state/setup/logs/<timestamp>.log` + `latest.log` 记录完整行为
  （START/END、TASK、CMD 命令与退出码/耗时及命令 stdout/stderr 原始输出、ACTION
  文件/备份/软链等，纯文本不含颜色）；默认报告为人类可读文本
  `reports/<timestamp>.txt` + `latest.txt`（`--report-json` 仅显式导出 JSON）；均不含 secrets；
- 不删除用户已有工具/虚拟环境/nvm/rustup 版本；外部已有工具跳过并报告 provider/path；
- 回滚/禁用：从备份恢复系统配置文件、重新运行 `./setup.sh` 补齐软链、按需
  `systemctl --user disable --now agent-tracker-server.service`。

## 8. 维护清单（新增工具时）

1. 在 `provision/manifests/*.tsv` 增加条目（id/group/provider/selector/verify/required/note）；
   新增全局 skill 时创建 `.config/opencode/skills/<id>/SKILL.md` 并在
   `provision/manifests/skills.tsv` 增加一行；
2. 如需自定义安装逻辑，在对应 `provision/tasks/*.sh` 的 `check/apply/verify` 中实现，
   保持幂等、先检测后执行、失败不改状态；
3. 更新本清单及对应 docs 页（`docs/tools.md`/`docs/installation.md` 等）；
4. 在 `tests/provision/` 补测试，运行 `bash tests/provision/run.sh`；
5. 如涉及分组/默认/可选/密钥/退出码变化，同步更新 `provisioning-design-2026-12-23.md`；
6. 扩展前先读 `docs/development.md`（按 skill/tool/task/dotfile 的修改清单执行）。
