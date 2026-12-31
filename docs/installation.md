# 安装与部署

## 1. 前置条件

- 支持系统：Ubuntu 18.04 / 20.04 / 22.04 / 24.04 / 26.04（含 WSL Ubuntu）；非 Ubuntu
  或列表外版本默认 preflight 返回 2，可用 `--allow-unsupported` 尽力执行；
- Ubuntu 版本差异：18.04 使用 `libncurses5-dev` 且不安装 `wl-clipboard`（20.04 起提供）；
  Java 自动按 `21 -> 17 -> 11 -> 8` 回退；18.04 glibc 2.27 无法运行官方 Node >=18
  二进制，`node` 任务默认改用 Node 16（可用 `SETUP_NODE_VERSION` 覆盖），20.04+
  默认 Node LTS；
- 基础命令：`bash`、`git`、`curl`、`sudo`（root 或 sudo 用户用于 apt/系统配置）；
  normal/update 运行会在开始时提示输入一次 sudo 密码（交互 TTY），随后脚本后台保活
  sudo 时间戳直到结束；`--check`/`--dry-run`/列表命令不询问；`--non-interactive` 或无 TTY 时只用
  `sudo -n` 不弹密码，未认证则 root 任务失败并给出提示，用户态任务继续；
- 可选环境：systemd user（用于 `agent-tracker-server.service`，不可用时跳过并提示手动启动）；
- 可选工具：OpenCode/Codex CLI（可选分组 `agent-cli`，默认不安装）、Ghostty（仅 Ubuntu
  桌面，可选分组 `desktop`；WSL/headless 跳过）；
- 当前仓库支持内容完整清单见 [`environment-inventory.md`](./environment-inventory.md)，
  设计与决策见 [`provisioning-design-2026-12-23.md`](./provisioning-design-2026-12-23.md)。

## 2. `./setup.sh` 做了什么

执行：

```bash
cd ~/setup
./setup.sh
```

`setup.sh` 是薄入口：解析 CLI → `source provision/lib/*.sh` → 加载 `provision/tasks/*.sh`
→ 平台预检 → 按依赖拓扑执行任务 → 输出报告。默认是 **ensure 模式**：先检测真实状态，
已安装/已配置项跳过，缺失项安装；不会无故重写配置或重启服务。

### 2.1 模式与常用参数

所有参数都同时支持短格式与长格式；带值的参数支持 `-x value`、`-x=value`、
`--long value`、`--long=value`。完整帮助见 `./setup.sh -h`。

```bash
./setup.sh                           # 默认 ensure：已满足跳过，缺失安装
./setup.sh -u, --update              # 升级受管工具/包/工具链（缺失仍安装）
./setup.sh -d, --dry-run             # 只输出计划/报告，不写任何文件（含日志/备份）
./setup.sh -c, --check               # 只读检测当前环境并输出状态报告
./setup.sh -S, --status              # --check 别名
./setup.sh -o, --only system,mirrors # 只运行指定分组（默认自动展开依赖）
./setup.sh -D, --no-deps             # 关闭 --only 的自动依赖展开
./setup.sh -s, --skip agent-cli      # 跳过分组/任务；与必需依赖冲突会报错
./setup.sh -i, --include-optional    # 全量运行时同时运行可选分组
./setup.sh -m, --mirror cn|official|keep|auto
./setup.sh -M, --mirror-profile tuna|ustc|aliyun
./setup.sh -a, --apt-full-upgrade    # --update 时 aptitude full-upgrade（默认 safe-upgrade）
./setup.sh -t, --strict              # 可选任务 WARN 也导致退出码 1
./setup.sh -n, --non-interactive     # 禁止交互提问，缺失私有数据时标记待人工
./setup.sh -f, --secrets-file <path> # 私有数据文件（默认 ~/.config/setup/secrets.env）
./setup.sh -j, --report-json <path>  # 可选：显式导出 JSON（默认报告为可读文本；dry-run 仅允许 '-'）
./setup.sh -U, --allow-unsupported   # 非 Ubuntu/未知版本继续
./setup.sh -g, --list-groups         # 列分组及 default/optional
./setup.sh -T, --list-tools          # 列 tools.tsv 工具/provider
./setup.sh -k, --list-skills         # 列全局 agent skills 清单
./setup.sh -C, --no-color            # 关闭 ANSI 颜色
./setup.sh -v, --verbose             # 详细输出
./setup.sh -q, --quiet               # 减少输出
./setup.sh -h, --help                # 帮助
```

root-required 任务（apt/aptitude、系统镜像源、/etc 下 privoxy/proxychains 配置、系统
systemd 服务等）统一经 `run_root` 执行。正常交互运行时 `setup.sh` 在任务开始前执行一次
`sudo -v`，并由 keepalive 子进程定期执行 `sudo -n true` 保持凭据有效；后续 `run_root`
使用 `sudo -n`，不会中途再次询问。若一开始认证失败/取消，则 `run_root` 直接失败而不再次
弹窗；若以 root 运行则全程无需 sudo。

当前未提供 `--force-reinstall`、`--force-provider`、`--java-version` 这些可选覆盖参数：外部
已有工具默认跳过并报告 provider/path，不自动迁移或强制重装；`preflight` 阶段隐式执行，
不作为可列分组出现（非 Ubuntu 运行 `--list-groups`/`--list-tools` 时同样需要
`--allow-unsupported`）。

兼容旧手动入口：`./setup.sh lazygit`、`./setup.sh fzf`、`./setup.sh ghostty` 会映射为
`tool:<name>` 选择（`lazygit`/`fzf` → `cli` 组，`ghostty` → `desktop` 可选组；WSL 跳过）。

### 2.2 分组与执行顺序

分组列表（默认/可选）见
[`environment-inventory.md`](./environment-inventory.md#1-分组)。任务按声明的 `deps`
拓扑排序执行，不依赖文件名顺序；例如 `mirrors` 依赖 `system,dotfiles,shell`，
`proxy` 依赖 `system,dotfiles,shell`，`skills` 依赖 `dotfiles`（全局 skills 通过
`~/.config/opencode` 软链安装到 `~/.config/opencode/skills`），`cli` 依赖
`brew,dotfiles,shell,rust`。

默认分组：`system`、`mirrors`、`proxy`、`dotfiles`、`skills`、`shell`、`tmux`、`fonts`、
`brew`、`node`、`rust`、`go`、`python`、`java`、`cli`、`agent-tracker`、`services`。

可选分组（默认不执行，`--only` 或 `--include-optional` 选择）：`desktop`、`agent-cli`、
`python-extras`、`fonts-extra`。

### 2.3 provider 分工（避免 apt/brew 重复冲突）

- **apt（系统基础/库/服务）**：编译依赖、aptitude、proxychains4、privoxy、
  libnotify-bin、xclip/wl-clipboard、fontconfig、procps、iproute2（Activity Monitor
  与端口检查需要的 `ss`）、net-tools（`mnet` 需要的 `netstat`）、sqlite3（OpenCode
  session 查询）、OpenJDK、系统 Python/pip/venv/dev；
  安装/升级统一使用 `aptitude`（仅 bootstrap 安装 aptitude 自身时用 apt-get）；更新模式
  默认 `aptitude update` + `aptitude -y safe-upgrade`；
- **Linuxbrew（通用 CLI 首选）**：`tmux`、`vim`/`neovim`、`jq`、`fzf`、`lazygit`、
  `yq`、`rainbarf`、`byobu`、`yazi`/`ya`、`ranger`、`fastfetch`、`taplo`、Rust CLI 有
  brew formula 的工具以及 `go` 等；Linuxbrew 默认安装 `/home/linuxbrew/.linuxbrew`
  （权限不允许回退 `~/.linuxbrew`）；首选 provider 不可用或安装失败时，`brew,cargo`
  工具会按顺序回退 cargo（例如 `yazi`/`ya` 使用官方 `cargo install --force yazi-build`
  一次安装两个二进制；需要 Rust >= 1.95、make/gcc、crates.io 与 GitHub 访问；若 Cargo
  配置了 crates.io source replacement，脚本会使用隔离的临时 `CARGO_HOME` 保证
  `yazi-build` 正常执行，纯内网无法访问 crates.io/GitHub 时该 fallback 会失败，建议预置
  官方 release 二进制/缓存）；
- **nvm**：Node.js/npm（默认 Node LTS；Ubuntu 18.04 因 glibc 2.27 默认 Node 16，
  可用 `SETUP_NODE_VERSION` 覆盖；节点下载/registry 使用 npmmirror；不使用 apt/brew node）；
  `--update` 升级 Node 版本后会通过 `nvm reinstall-packages <旧版本>` 把旧默认版本的全局
  npm 包迁移到新版本；`setup.sh`/`--check` 仅激活当前 nvm 活动版本（`NVM_BIN` 或 default
  alias），不会把 `~/.nvm/versions/node/*/bin` 全部加入 PATH；
- **rustup**：Rust（rsproxy；不使用 apt/brew rust）；Rust 子命令/无 brew fallback 才用 cargo；
- **release/.deb**：Clash Verge Rev（仅 Ubuntu 桌面）、Ghostty（仅 Ubuntu 桌面）；
- 同一工具只由一个 provider 管理；已有外部工具满足检测则跳过并报告实际 provider/path，
  不删除旧工具；低版本时通过 `env.sh` PATH 前置受管新版本；
- **WSL 原生工具检测**：WSL 下检测命令时忽略 Windows 挂载路径（默认 `/mnt/<drive>/...`）
  以及 `.exe`/`.cmd`/`.bat`/`.com`/`.ps1`，避免把 Windows 安装的 `codex`/`opencode`/
  `npm` 等误判为 WSL 已安装；会继续使用 WSL/Linux provider 安装原生版本。自定义
  WSL automount root 时可设 `SETUP_WSL_WINDOWS_MOUNT_ROOT`。

### 2.4 镜像与代理

公司内网/无法访问公网时，通常需要同时配置 **内部 Proxy**（让 `setup.sh` 的联网命令可达）
和 **内部镜像源**（让 apt/pip/npm/cargo/rustup/brew/go 安装包不访问公网）。两者可以单独
使用，也可以同时使用；如果公司系统管理员已经配好源/代理且不希望脚本改写，配合
`--skip proxy` / `--mirror keep` 即可。

内部 Proxy 与内部镜像配置的读取规则：

- 环境变量优先；未设置时读取 `~/.config/setup/secrets.env`（可用 `--secrets-file <path>`
  指定其他文件，权限保持 `600`）；
- 支持通过 `secrets.env` 配置的键：`SETUP_PROXY_URL`、`SETUP_MIRROR_*`、`CLASH_*`；
  `http_proxy`/`https_proxy`/`all_proxy`、`no_proxy`、`SETUP_NETWORK_*` 仅作为 shell
  环境变量生效；
- 不要把内部 Proxy/镜像覆盖写到 `~/.config/setup/env.sh`：该文件由 `mirrors` 任务生成，
  会被下次运行覆盖。

#### 2.4.1 公司内部 Proxy 配置

**临时使用（当前 shell）**：

```bash
export SETUP_PROXY_URL='http://proxy.corp.example:8080'
# 带认证示例（仅示例，请替换为真实值，勿提交到仓库）：
# export SETUP_PROXY_URL='http://user:password@proxy.corp.example:8080'

# 也可以使用标准代理环境变量（大小写均支持；未设置 SETUP_PROXY_URL 时生效）：
# export http_proxy='http://proxy.corp.example:8080'
# export https_proxy='http://proxy.corp.example:8080'
# export all_proxy='socks5h://proxy.corp.example:1080'
# export no_proxy='localhost,127.0.0.1,::1,.corp.example'

./setup.sh
```

**持久化配置（推荐）**：

```bash
mkdir -p ~/.config/setup
install -m 600 provision/templates/secrets.env.example ~/.config/setup/secrets.env
# 编辑 ~/.config/setup/secrets.env，写入（不要加 export）：
# SETUP_PROXY_URL="http://proxy.corp.example:8080"
./setup.sh
```

`secrets.env` 每行格式为 `KEY=value`，支持双引号/单引号；`SETUP_PROXY_URL` 也支持
`http://user:password@host:port` 形式。文件权限保持 `600`，不要提交到 git。

**代理选择顺序与行为**：

1. `SETUP_PROXY_URL`（环境变量优先于 `secrets.env`）；
2. 标准代理环境变量（按 `https_proxy`/`HTTPS_PROXY`、`http_proxy`/`HTTP_PROXY`、
   `all_proxy`/`ALL_PROXY` 顺序识别）；
3. 本机已监听的 privoxy `127.0.0.1:8118`（或 `SETUP_USE_PROXY=1` 强制使用）；
4. 直连（清除继承的代理变量后再尝试）。

- `NO_PROXY`/`no_proxy` 会原样传递；默认 `no_proxy=localhost,127.0.0.1,::1`；
- `SETUP_USE_PROXY=0` 可关闭“自动使用本机 8118”行为（仍优先使用显式
  `SETUP_PROXY_URL`/标准代理变量，否则直连）；当 8118 被其他程序占用或代理返回
  502/超时时可用它避免 apt 先走坏代理再回退直连；
- 配置了代理时先走代理；代理失败后最多再直连重试一次（`SETUP_NETWORK_RETRY_DIRECT=0`
  可关闭直连重试）；本地回环代理端口未监听时自动忽略，避免残留 `mproxy` 环境卡住；
- 联网超时（单位秒，均为 shell 环境变量）可通过下列变量调整：
  `SETUP_NETWORK_CONNECT_TIMEOUT`（默认 `8`）、`SETUP_NETWORK_MAX_TIME`（默认 `60`）、
  `SETUP_NETWORK_PROBE_CONNECT_TIMEOUT`（默认 `5`）、`SETUP_NETWORK_PROBE_MAX_TIME`
  （默认 `15`）、`SETUP_NETWORK_DOWNLOAD_CONNECT_TIMEOUT`（默认 `10`）、
  `SETUP_NETWORK_DOWNLOAD_MAX_TIME`（默认 `300`）；
- `apt/aptitude`、`brew`、`cargo`、`npm/pip/uv`、`nvm/rustup/Go` 下载等联网步骤统一使用
  该代理与直连回退逻辑；
- `SETUP_PROXY_URL` 凭证不会写入日志/报告；日志中代理环境变量显示为 `<redacted>`，
  URL 中的 userinfo 在日志中脱敏为 `***@`；
- 该代理只作用于 `setup.sh` 启动的联网子进程，不会自动修改当前 shell 的全局代理环境变量、
  `.gitconfig` 或系统代理配置；
- 回显启动日志中的 `Network: configured proxy source=...` / `Network: direct ...` 可确认
  本次运行采用的出口；
- 如果公司直接提供 HTTP(S) Proxy，不需要 Clash Verge 本地代理链，可加 `--skip proxy`
  跳过 Clash/proxychains4/privoxy 配置，避免出现 `NEEDS_USER_ACTION` 等待 Clash 步骤；
  需要本机 Clash/privoxy 链时仍按 §2.4.4 配置。

#### 2.4.2 公司内部镜像源配置

内部镜像变量同样支持环境变量或 `secrets.env`（环境变量优先），默认 `cn` 策略下生效；
只设置需要的组件即可，未设置的组件继续使用默认国内源。支持的变量：

| 变量 | 组件 | 示例 | 说明 |
|---|---|---|---|
| `SETUP_MIRROR_APT_URI` | Ubuntu apt archive | `http://mirror.corp.example/ubuntu` | 内部 apt 基础 URI；替换 `sources.list`/`ubuntu.sources` 中受管 Ubuntu host，保留第三方源 |
| `SETUP_MIRROR_APT_SECURITY_URI` | apt security | `http://mirror.corp.example/ubuntu` | 未设置时沿用 `SETUP_MIRROR_APT_URI` |
| `SETUP_MIRROR_APT_PORTS_URI` | apt ports（arm64 等） | `http://mirror.corp.example/ubuntu-ports` | 未设置时若 archive URI 以 `/ubuntu` 结尾，自动替换为 `/ubuntu-ports` |
| `SETUP_MIRROR_PIP_INDEX_URL` | pip | `http://mirror.corp.example/pypi/simple` | 写入 `~/.config/pip/pip.conf` 的 `index-url` |
| `SETUP_MIRROR_PIP_TRUSTED_HOST` | pip | `mirror.corp.example` | 未设置时从 `SETUP_MIRROR_PIP_INDEX_URL` 推导 host |
| `SETUP_MIRROR_NPM_REGISTRY` | npm | `http://mirror.corp.example/npm/` | 写入 `~/.npmrc` 的 `registry=`，保留 token 等其他行 |
| `SETUP_MIRROR_CARGO_INDEX` | Cargo/crates | `sparse+http://mirror.corp.example/crates.io-index/` | 完整 Cargo index URL；生成 `~/.cargo/config.toml` 的 `internal` 源，保留自定义段 |
| `SETUP_MIRROR_RUSTUP_DIST_SERVER` | rustup | `http://mirror.corp.example/rustup` | 写入 `~/.config/setup/env.sh` 的 `RUSTUP_DIST_SERVER`，安装 rustup 时也 export |
| `SETUP_MIRROR_RUSTUP_UPDATE_ROOT` | rustup | `http://mirror.corp.example/rustup/rustup` | 未设置时默认为 `${SETUP_MIRROR_RUSTUP_DIST_SERVER}/rustup` |
| `SETUP_MIRROR_GOPROXY` | Go module proxy | `http://mirror.corp.example/goproxy,direct` | 写入 `env.sh` 并设置 `go env -w GOPROXY=...` |
| `SETUP_MIRROR_BREW_BASE_URL` | Homebrew | `http://mirror.corp.example/homebrew` | 基址，派生 `brew.git`、`homebrew-core.git`、`homebrew-bottles`、`homebrew-bottles/api`、`homebrew-cask.git` |

**内部镜像配置示例（`~/.config/setup/secrets.env`）**：

```bash
# 权限 600；按需只保留实际使用的行
SETUP_PROXY_URL="http://proxy.corp.example:8080"

SETUP_MIRROR_APT_URI="http://mirror.corp.example/ubuntu"
SETUP_MIRROR_PIP_INDEX_URL="http://mirror.corp.example/pypi/simple"
SETUP_MIRROR_NPM_REGISTRY="http://mirror.corp.example/npm/"
SETUP_MIRROR_CARGO_INDEX="sparse+http://mirror.corp.example/crates.io-index/"

# 可选：rustup / Go / Homebrew 内部镜像
# SETUP_MIRROR_APT_SECURITY_URI="http://mirror.corp.example/ubuntu"
# SETUP_MIRROR_APT_PORTS_URI="http://mirror.corp.example/ubuntu-ports"
# SETUP_MIRROR_PIP_TRUSTED_HOST="mirror.corp.example"
# SETUP_MIRROR_RUSTUP_DIST_SERVER="http://mirror.corp.example/rustup"
# SETUP_MIRROR_RUSTUP_UPDATE_ROOT="http://mirror.corp.example/rustup/rustup"
# SETUP_MIRROR_GOPROXY="http://mirror.corp.example/goproxy,direct"
# SETUP_MIRROR_BREW_BASE_URL="http://mirror.corp.example/homebrew"
```

也可以临时在 shell 中 `export` 同名变量后运行 `./setup.sh`：

```bash
export SETUP_PROXY_URL='http://proxy.corp.example:8080'
export SETUP_MIRROR_APT_URI='http://mirror.corp.example/ubuntu'
export SETUP_MIRROR_PIP_INDEX_URL='http://mirror.corp.example/pypi/simple'
./setup.sh --dry-run      # 先看计划（不写文件）
./setup.sh                # 默认 cn 策略应用内部 proxy/镜像
./setup.sh --skip proxy   # 只使用内部 proxy/镜像，跳过 Clash/proxychains/privoxy 链
```

内部镜像行为说明：

- 默认 `--mirror cn` 使用 `SETUP_MIRROR_*` 覆盖值；未覆盖的组件继续使用默认国内源；
- `--mirror official` 主动恢复官方源（内部镜像覆盖不生效）；
- `--mirror keep` 只读取并报告当前配置、不写任何镜像文件，适合管理员已手工配置好内部源的机器；
- `--mirror auto` 探测 `SETUP_MIRROR_APT_URI`（配置时）或默认 USTC 镜像，可达则按 `cn`
  应用（含内部覆盖），不可达则按 `official` 恢复官方源；纯内网环境建议直接用默认 `cn` 或显式 `--mirror cn`；
- apt 修改前会备份 `/etc/apt/sources.list` / `/etc/apt/sources.list.d/ubuntu.sources`，
  修改后执行 `aptitude update`（bootstrap 前为 `apt-get update`）校验，失败自动回滚；
- pip 保留 `pip.conf` 中其他用户键；npm 保留 `.npmrc` 中 token/allow-scripts 等其他行；
  cargo 保留用户自定义 section；
- 不要把账号密码直接写进 `SETUP_MIRROR_*` URL（值会写入本地配置文件并出现在镜像报告中）；
  需要认证时请使用对应工具自身的凭据配置（例如 `.npmrc` 的 authToken）或公司内部 proxy；
- 修改后可用 `./setup.sh --only mirrors --dry-run` 检查计划，再运行
  `./setup.sh --only mirrors` 应用；`--check`/`--status` 可只读查看状态。

**相关下载入口覆盖**（镜像服务器未镜像安装脚本或工具 tarball 时使用；以下变量仅作为
shell 环境变量生效，不通过 `secrets.env` 读取）：

| 变量 | 说明 |
|---|---|
| `NVM_INSTALL_URL` | nvm `install.sh` 地址；Node 二进制下载固定使用 `NVM_NODEJS_ORG_MIRROR=https://npmmirror.com/mirrors/node/`，无公网时需通过 proxy 可达或使用内部等价入口 |
| `RUSTUP_INIT_URL` | rustup-init.sh 地址（默认 `${RUSTUP_DIST_SERVER}/rustup-init.sh`；`RUSTUP_DIST_SERVER` 来自 `SETUP_MIRROR_RUSTUP_DIST_SERVER` 或 rsproxy/官方源） |
| `SETUP_GO_MIRROR_BASE` | Go tarball 下载基址（默认 `https://golang.google.cn/dl`，需要能下载 `go<version>.linux-<arch>.tar.gz` 及 `.sha256`）；可用 `SETUP_GO_VERSION`、`SETUP_GO_TARBALL_SHA256` 固定版本/校验值 |
| `SETUP_BREW_INSTALL_URL` | Homebrew 安装脚本地址（默认 GitHub raw；安装/执行 brew 仍使用 `HOMEBREW_*` 镜像环境变量） |
| `SETUP_UV_INSTALL_URL` | uv 安装脚本地址（默认 `https://astral.sh/uv/install.sh`） |
| `SETUP_GHOSTTY_INSTALL_URL` | Ghostty 桌面安装脚本地址（仅非 WSL 桌面可选任务） |
| `CLASH_VERGE_DEB_URL` / `CLASH_VERGE_VERSION` | Clash Verge `.deb` 下载 URL 或版本号；也可预下载到 `~/.cache/setup/downloads/clash-verge_<arch>.deb` |

#### 2.4.3 默认公共镜像与 `--mirror` 策略

- 默认 `cn`：apt（USTC，可 `--mirror-profile tuna|ustc|aliyun`）、pip（TUNA）、npm
  （npmmirror）、cargo（rsproxy-sparse）、rustup（rsproxy）、Homebrew（USTC）、Go
  （goproxy.cn）；
- `--mirror cn`：应用默认国内源，并优先应用上面的 `SETUP_MIRROR_*` 内部覆盖；
- `--mirror official`：主动恢复官方源，移除受管国内/内部覆盖；
- `--mirror keep`：只检测并报告当前值，不写任何文件；
- `--mirror auto`：探测后自动选择 `cn` 或 `official`；
- 各组件写入位置、校验方式和默认值详见
  [`environment-inventory.md`](./environment-inventory.md#3-镜像)。

#### 2.4.4 代理链（Clash Verge / WSL / proxychains4 / privoxy）

- Ubuntu 桌面：`proxy` 组安装 Clash Verge Rev（mixed-port 7897），私有订阅 URL 可通过
  交互或 `secrets.env` 的 `CLASH_PROFILE_URL` 提供；需要 GUI 导入/激活订阅时标记
  `NEEDS_USER_ACTION`；可预下载 `.deb` 到 `~/.cache/setup/downloads/clash-verge_<arch>.deb`；
- WSL：**不安装 Linux Clash Verge**，Clash 运行在 Windows 宿主；WSL 内只配置
  privoxy（8118）和 proxychains4 转发到 `CLASH_HOST:CLASH_MIXED_PORT`（默认 7897），
  需要 Windows 开启 allow-lan/防火墙；`CLASH_HOST` 可自动探测、secrets 预填或交互询问；
- 配置文件：`/etc/proxychains4.conf`、`/etc/privoxy/config`（写入前备份，privoxy
  配置用 `privoxy --config-test` 以 `privoxy` 服务用户校验，避免普通用户无权写
  `/var/log/privoxy/logfile` 导致误判，失败回滚）；`.gitconfig`/`mproxy` 仍使用
  `127.0.0.1:8118`；
- `secrets.env` 键：`CLASH_PROFILE_URL`、`CLASH_HOST`、`CLASH_MIXED_PORT`；
- 如果已有公司 HTTP(S) Proxy，无需安装 Clash 链：设置 `SETUP_PROXY_URL`（或标准代理环境
  变量）并使用 `--skip proxy`；详见
  [`environment-inventory.md`](./environment-inventory.md#4-代理链)。

#### 2.4.5 失败处理与排查

- 仍访问不到的资源只记录 `[FAIL]`/任务 `FAILED` 或 `NEEDS_USER_ACTION`，继续执行其余
  可做的任务，不无限重试；可配合 `--skip proxy`（已有公司 proxy）或 `--mirror keep`
  （已有公司镜像）减少无关配置；
- 查看代理是否被识别：启动日志 `Network: ...`；查看镜像计划：
  `./setup.sh --only mirrors --dry-run`；查看只读状态：`./setup.sh --check`；
- 检查生成的配置：`~/.config/pip/pip.conf`、`~/.npmrc`、`~/.cargo/config.toml`、
  `~/.config/setup/env.sh`、`/etc/apt/sources.list(.d/ubuntu.sources)`；
- 详细日志与报告在 `~/.local/state/setup/{logs,reports}/`，不包含代理凭据。

### 2.5 私有数据与人工步骤

- 私有数据文件：`~/.config/setup/secrets.env`（600，默认模板
  `provision/templates/secrets.env.example`；支持 `SETUP_PROXY_URL`、`CLASH_PROFILE_URL`、
  `CLASH_HOST`、`CLASH_MIXED_PORT`）；可选 TTY 隐藏输入提问；`--non-interactive` 禁止提问；
- 无法自动完成的步骤（Clash profile GUI 导入/激活、手动放置预下载 `.deb`、非 systemd
  启动 privoxy 等）标记 `NEEDS_USER_ACTION`，跳过依赖任务并提示；完成后再运行
  `./setup.sh`，脚本按真实端口/进程/文件状态自动继续，不需要手工写标记；
- 报告/日志不输出 URL/token 等敏感值。

### 2.6 报告与退出码

- 执行过程输出为彩色（TTY 自动启用；`--no-color` 可关闭）：`[INFO]` 青色、`[ OK ]`
  绿色、`[WARN]` 黄色、`[FAIL]` 红色，每行带当前累计耗时 `[HH:MM:SS]`；
- TTY 下使用固定底部状态区（4 行，滚动区域之外）：第一行是横贯终端宽度的 `-` 分割线，
  将上方滚动输出与底部状态区隔开；第二行实时进度条 `[HH:MM:SS] [####----] 6/18 (33%)`，
  第三行当前任务 `Current: <id> [<group>] <desc>`，第四行最近日志/动作/正在执行的命令
  `Last: ...`；命令输出和普通日志在上面滚动，不会冲乱进度条；结束时报告前也会打印一条
  分割线；状态栏每秒刷新累计耗时，并在任务/日志/命令事件时刷新任务与最近信息；终端过小或
  `SETUP_NO_UI=1` 时退回普通逐行进度输出；
- 表格状态列使用简短标签：`SKIP_DEP`=`SKIPPED_DEP_MISSING`、
  `SKIP_UNSUP`=`SKIPPED_UNSUPPORTED`、`USER_ACTION`=`NEEDS_USER_ACTION`、
  `UPDATE`=`UPDATE_AVAILABLE`；JSON 报告仍保留完整状态名；
- 每个任务完成打印一条滚动记录（状态、id、group、detail），并记录正在安装的 apt 包、
  Homebrew formula、Cargo 工具、nvm/Node、rustup/Rust、Go、Clash Verge 等软件名；
- 非 UI TTY 长时间任务每 `SETUP_TIMER_INTERVAL`（默认 15 秒）打印累计耗时心跳；
- 结束控制台报告为彩色（非 TTY/写入日志时自动转为纯文本）：系统/模式/分组结果/镜像
  状态/代理状态/工具可用性/待人工操作/警告失败/下一步，摘要打印总耗时
  `Total elapsed: HH:MM:SS (Ns)`；
- `--check` / `--status`：只读检测当前环境并输出状态报告（显示 `Check-only: 1`、
  `OK`/`MISSING`/`UPDATE_AVAILABLE`/`NEEDS_USER_ACTION` 等），不写日志/报告/备份，
  不执行 apply，不触发 sudo；`--dry-run` 则输出将要执行的计划；
- normal/update：详细日志 `~/.local/state/setup/logs/<timestamp>.log`，并复制为
  `~/.local/state/setup/logs/latest.log` 方便查看；默认可读报告
  `~/.local/state/setup/reports/<timestamp>.txt` 与 `latest.txt`（与控制台结束报告一致
  的纯文本，不含 ANSI 颜色）；只有显式传 `--report-json <path>` 才导出 JSON；
  no-op 运行只会写该状态目录；`--dry-run` 不写日志/报告；
- 详细日志内容（纯文本、带绝对时间与累计耗时）：
  - `[START]`/`[END]`：运行参数、cwd、用户、主机、退出码、总耗时、报告路径；
  - `[TASK]`：每个任务 start/check/apply/verify/done、group/required/deps/status/detail；
  - `[CMD]`：实际执行的外部命令（root/sudo、network proxy/direct、fetch、download、npm、
    uv、pip、rustup、go、systemd --user、字体/构建脚本等）及 `exit` 与耗时；命令执行期间
    stdout/stderr 的原始输出内容也会逐行写入日志（位于该命令开始与 exit 行之间），便于错误排查；
  - `[ACTION]`：文件写入/备份/软链迁移/全局 skill 安装/secret 更新（仅 key，值脱敏）；
  - `[INFO]`/`[ OK ]`/`[WARN]`/`[FAIL]`/`[ACTION]` 与最终纯文本报告；
  - 日志不写 ANSI 颜色码，不记录 secrets 值/URL 内容。
- 退出码：`0` 成功/允许跳过；`1` 必需任务失败（或 `--strict` 可选 WARN）；
  `2` preflight/环境不支持或参数错误；`3` 无失败但必需任务等待用户操作
  （`NEEDS_USER_ACTION`）。

### 2.7 备份

- 所有被替换文件/软链与系统配置（apt 源、proxychains4/privoxy 等）统一备份到
  `~/.local/state/setup/backups/<timestamp>/`（保留相对路径，如 `home/...`、`etc/...`）；
- 不再在仓库根目录创建 `bak_*` 目录；已有历史 `bak_*` 可手动清理；
- `SETUP_BACKUP_DIR`/`SETUP_STATE_BACKUP_DIR` 可显式覆盖；仅在确实需要替换/写入时创建
  备份，不变时不创建备份目录。

## 3. 软链与本地生成配置

### 3.1 软链清单

| 仓库源 | 目标 |
|---|---|
| 仓库根 | `~/.setup` |
| `.bashrc` | `~/.bashrc` |
| `.bash_alias` | `~/.bash_alias` |
| `.bash_func` | `~/.bash_func` |
| `.inputrc` | `~/.inputrc` |
| `.vimrc` | `~/.vimrc` |
| `.fzfrc` | `~/.fzfrc` |
| `.gitconfig` | `~/.gitconfig` |
| `.gitprompt` | `~/.gitprompt` |
| `.tmux.conf` | `~/.tmux.conf` |
| `tmux.sh` | `~/tmux.sh` |
| `.codex/config.toml` | `~/.codex/config.toml` |
| `.codex/auth.json` | `~/.codex/auth.json`（本地密钥，忽略；悬空直到本地创建） |
| `.codex/AGENTS.md` | `~/.codex/AGENTS.md` |
| `.codex/notify.py` | `~/.codex/notify.py` |
| `.config/opencode` | `~/.config/opencode` |
| `.config/agent-tracker` | `~/.config/agent-tracker` |
| `.config/systemd/user/agent-tracker-server.service` | `~/.config/systemd/user/agent-tracker-server.service` |
| `.config/ghostty` | `~/.config/ghostty` |
| `.config/lazygit` | `~/.config/lazygit` |
| `.config/zsh` | `~/.config/zsh` |
| `.config/fish` | `~/.config/fish` |
| `.config/ranger` | `~/.config/ranger` |
| `.config/fastfetch` | `~/.config/fastfetch` |
| `.config/yazi` | `~/.config/yazi` |
| `.config/starship.toml` | `~/.config/starship.toml` |
| `.config/starship-tmux.toml` | `~/.config/starship-tmux.toml` |

`setup.sh` 使用物理路径（`pwd -P`）解析仓库根；可从 `~/.setup` 或其它软链路径执行，
`symlink_ensure` 用 canonical realpath 比较目标，避免把 `~/.setup` 自身误判并备份到自引用
路径。

### 3.2 setup 管理的用户本地文件（不软链）

- `~/.config/setup/env.sh`：setup 管理的 PATH 前置（自动去重，可重复 source）与
  Rustup/Homebrew/Go 镜像环境唯一来源；tracked `.bashrc`/zsh 末尾通过 source hook 加载，
  不在 `.bashrc` 重复定义镜像变量；
- `~/.config/setup/secrets.env`：私有数据/回答（600；不入 git）；
- `~/.npmrc`：镜像任务只维护 `registry=` 行，保留 token/allow-scripts 等其他内容；
- `~/.config/pip/pip.conf`：按 `provision/templates/pip.conf` 维护受管 `index-url`/`trusted-host`
  键，保留用户其他键；
- `~/.cargo/config.toml`：按 `provision/templates/cargo-config.toml` 维护受管源段，保留用户其他
  自定义段；
- 旧版本遗留的 `.npmrc`、`.cargo/config.toml`、`.config/pip` 软链会在首次迁移时备份，
  然后把目标内容复制为本地文件（不再指向仓库），之后由镜像任务管理；
- `~/.cache/setup/downloads/`：可选预下载缓存（如 `clash-verge_amd64.deb`、Go tarball）；
- `~/.config/opencode/skills/<id>`：`skills` 任务按 `provision/manifests/skills.tsv`
  维护的全局 OpenCode skills（当前仅 `update-commit`；源文件
  `.config/opencode/skills/<id>/SKILL.md` 随 `.config/opencode` 软链全局可用，目标缺失时
  任务补软链；新增 skill 同时加源目录与 manifest 行）。

未软链：

- `docs/`、`taplo.toml`、`.opencode/skills/`（仓库内项目 skill；全局 skill 位于
  `.config/opencode/skills/`）；
- `tmux/scripts`、`tmux/tmux-status`（通过 `~/.setup/tmux/...` 调用）；
- `tmux/.tmux.conf`（遗留副本，未使用）。

## 4. 手动安装工具 / 字体

```bash
./setup.sh lazygit             # 旧入口：映射到 cli 组
./setup.sh fzf
./setup.sh ghostty             # 仅桌面可用；WSL/headless 会跳过
```

字体：

```bash
./nerdfont/install.sh         # 幂等复制到 ~/.fonts（比较内容；仅变化时 fc-cache）
./nerdfont/install.sh -a      # 安装到 /usr/share/fonts/nerdfont（sudo）
./source-code-pro/install.sh  # Source Code Pro（可选 fonts-extra）
./setup.sh --only fonts       # 默认 Nerd Fonts；WSL 同时复制到 /mnt/c/Windows/Fonts
```

字体脚本支持 `SETUP_FONTS_DIR` / `SETUP_WINDOWS_FONTS_DIR` / `SETUP_NERDFONT_DIR` /
`SETUP_SOURCE_CODE_PRO_DIR` 覆盖路径；WSL 下 Windows 字体目录不可写时退出 3 并提示手动复制。

tmux right-status 可选组件：`rainbarf`（默认 CLI 组，brew）、`byobu`（默认 CLI 组，
brew/apt fallback）；缺失时对应状态栏模式提示。

## 5. agent-tracker 构建与服务

```bash
cd ~/.config/agent-tracker
./install.sh
# 产物：bin/tracker-server, bin/tracker-client, bin/tracker-mcp, bin/agent
```

`setup.sh --only agent-tracker` / 默认流程会检测二进制是否存在且不旧于源码，缺失/过期/
`--update` 才重新构建（不修改 vendored 代码）。

服务：

```bash
systemctl --user status agent-tracker-server.service
systemctl --user restart agent-tracker-server.service
systemctl --user enable --now agent-tracker-server.service
journalctl --user -u agent-tracker-server.service -f
```

unit 文件位于 `.config/systemd/user/agent-tracker-server.service`；socket 位置
`$XDG_RUNTIME_DIR/agent-tracker.sock`。`services` 任务在 systemd user 不可用时返回
`SKIPPED_UNSUPPORTED` 并提示手动运行 `~/.config/agent-tracker/bin/tracker-server`。

## 6. 健康检查

```bash
# 预演/报告
./setup.sh --dry-run --only system
./setup.sh --dry-run --report-json - | python3 -m json.tool

# 服务/状态
systemctl --user is-active agent-tracker-server.service
~/.config/agent-tracker/bin/agent tracker state

# 配置校验
ghostty +validate-config --config-file="$HOME/.config/ghostty/config"
python3 - <<'PY'
import os, tomllib
for p in [
    os.path.expanduser("~/.codex/config.toml"),
    os.path.expanduser("~/.config/yazi/yazi.toml"),
    os.path.expanduser("~/.cargo/config.toml"),
    "taplo.toml",
]:
    with open(p, "rb") as f:
        tomllib.load(f)
PY
```

tmux 配置验证（独立 server，不影响当前会话）：

```bash
TMUX_TMPDIR=/tmp/tmux-check tmux -f ~/.tmux.conf new-session -d -s check
TMUX_TMPDIR=/tmp/tmux-check tmux show-options -g default-terminal
TMUX_TMPDIR=/tmp/tmux-check tmux kill-server
```

单元/集成测试：

```bash
bash tests/provision/run.sh
bash tests/provision/run-docker-matrix.sh --dry-run-only   # 需本机 Docker
```

## 7. 更新与回滚

更新：

```bash
cd ~/setup
git pull
./setup.sh                 # ensure：只补齐缺失/配置
./setup.sh --update        # 更新受管 apt/brew/rustup/nvm/go 等
```

回滚：

- 软链/用户文件改动：恢复仓库文件并重新运行 `./setup.sh`；旧目标在备份目录；
- 配置/软链改动：从 `~/.local/state/setup/backups/<timestamp>/` 按相对路径恢复；
- apt 源/privoxy 配置校验失败脚本自动回滚并报 `FAILED`；
- 禁用服务：`systemctl --user disable --now agent-tracker-server.service`；
- 修改代理/镜像策略：`./setup.sh --only mirrors --mirror official|keep` 或编辑
  `~/.config/setup/env.sh` 后 `/bin/bash` 重载。

## 8. 本地密钥与忽略文件

被 `.gitignore` 忽略：

```text
.codex/auth.json
.config/opencode/service.json
.npmrc
*.key
*.pem
*.token
.env*
!.env.example
```

这些文件不在 git 中；本地已有的 `.npmrc` 等由脚本迁移为本地文件并保留内容。
`~/.config/setup/secrets.env` 位于仓库之外，权限 600，不被跟踪；不要把真实值写入文档。
若密钥曾进入远端历史，请轮换对应 token/key 并清理 git 历史。

## 9. 已知限制

- 仅支持 Ubuntu（18.04/20.04/22.04/24.04/26.04，含 WSL）；其他发行版需 `--allow-unsupported`；
- Ubuntu 18.04 的 `wl-clipboard` 不可用、OpenJDK/Node 版本受系统 glibc 限制（见 §1）；
  优先建议使用 Ubuntu 20.04+ 获取现代 Node/Rust 工具链；
- WSL 不安装 Linux 版 Clash Verge 和 Ghostty（Clash 在 Windows 宿主，Ghostty 仅桌面）；
- WSL 下仅存在于 Windows 挂载路径/Windows 扩展名的命令不计入 Linux 工具检测，会按 provider
  重新安装 WSL 原生版本；如 `/mnt` 不是 Windows 盘挂载根，设置 `SETUP_WSL_WINDOWS_MOUNT_ROOT`；
- WSL 无 systemd 时 agent-tracker service/privoxy 服务需手动启动；
- 需要 GUI（Clash Verge 订阅导入/激活）或手动放置 deb 的步骤会等待用户操作后重跑；
- 非交互环境缺少 secrets 时相关任务为 `NEEDS_USER_ACTION`；
- 已知设计决定/限制见 [`provisioning-design-2026-12-23.md`](./provisioning-design-2026-12-23.md)；
- `tmux/.tmux.conf` 是遗留副本，不要使用。
