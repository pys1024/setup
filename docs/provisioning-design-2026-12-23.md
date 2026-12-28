# Linux 环境 Provisioning 方案（`setup.sh` 重构设计）

日期：2026-12-23  
状态：**已实现**（2026-12-23 用户确认第 11 节决定；实现计划与代码、测试、支持清单已完成）

## 1. 背景与目标

当前仓库是个人 Linux（主要 Ubuntu 与 WSL Ubuntu）开发环境的 dotfiles + 安装脚本。
现有 `setup.sh` 已能软链配置、安装 Homebrew/Nerd Font、Rust 工具链与部分 CLI，
但存在以下不足：

- 安装步骤分散在单个脚本中，缺少统一的任务检测/执行/验证/报告模型；
- 只覆盖部分工具，缺少 Node.js（nvm/node/npm）、Go、Java、Python 系统化安装；
- 缺少 Ubuntu 18.04 / 20.04 / 22.04 / 24.04 / 26.04 以及 WSL / 非 systemd 环境的适配；
- 缺少 apt/pip/npm/cargo/rustup/Homebrew/Go 等国内镜像源的统一管理；
- 没有完整的“支持清单”文档，新增工具时需要同时改脚本和文档；
- 重复执行时没有明确的“已满足则跳过 / `--update` 升级”的语义与无副作用保证；
- 执行结束没有结构化报告说明完成了什么、哪些工具可用、哪些失败/跳过。

目标：

1. 用户执行**一个入口脚本** `./setup.sh`，即可在全新的 Ubuntu/WSL 环境中得到完整的
   个人开发环境，包括 dotfiles、shell/tmux 快捷键、字体、语言工具链、CLI 工具、
   国内镜像、网络代理链（Clash Verge Rev + privoxy + proxychains4）、
   agent-tracker 服务等。
2. 脚本**可重复执行且无副作用**：默认模式下已安装/已配置项先检测，满足条件则不执行
   任何变更；缺失项才安装/配置。
3. 提供 `--update` 模式：对已安装的工具/包/工具链尝试更新到最新版本，未安装的则安装。
4. 兼容 Ubuntu 18.04 / 20.04 / 22.04 / 24.04 / 26.04、WSL1/WSL2、x86_64/arm64，以及 systemd
   可用/不可用环境；不支持的组件明确标记为跳过或警告，不中断整个流程。
5. 执行完打印清晰报告，列出完成任务、镜像状态、可用工具及版本、警告/失败与后续动作；
   同时保存详细日志和人类可读报告（可选显式 JSON 导出），便于排查。
6. 建立长期维护的**环境支持总清单文档**，后续新增工具时同步更新清单、manifest 与文档。

## 2. 非目标与约束

- 不做跨发行版通用安装器：只支持 Ubuntu（含 WSL Ubuntu）；Debian/其他发行版不承诺；
  非 Ubuntu 默认在预检阶段报错退出，可用 `--allow-unsupported` 做尽力而为。
- 不安装 Windows 侧软件，不改变 Windows 终端设置；WSL 下跳过只能用于桌面环境的工具。
- 不管理真实密钥/账号：`.codex/auth.json`、`.config/opencode/service.json`、`.npmrc`
  等继续作为本地忽略文件，脚本不写入真实 token，只在报告中提示后续补全。
- 不启用/修改历史决策中明确跳过的项（如 tmux TPM、遗留 `tmux/.tmux.conf`）。
- 保持现有仓库软链模型、tmux 键位、agent-tracker vendored 版本及其 Linux 补丁不被覆盖。
- 所有外部下载/安装步骤都必须允许在已有正确状态时跳过，不因重复执行产生 `bak_*`（当前统一保存到 `~/.local/state/setup/backups/`）
  目录、文件重写、服务重启或冗余下载。

## 3. 运行模式与命令行接口

### 3.1 模式

| 模式 | 命令 | 行为 |
|---|---|---|
| 默认（ensure） | `./setup.sh` | 只补齐缺失项；已满足则跳过，不联网更新已安装项 |
| 更新（update） | `./setup.sh --update` | 对已安装工具/包/工具链执行更新；缺失项安装；配置仍先比对后写入 |
| 预演（dry-run） | `./setup.sh --dry-run` | 只做检测和计划，不修改任何文件/包/服务 |
| 仅指定分组 | `./setup.sh --only system,mirrors,node` | 只运行指定任务组 |
| 排除分组 | `./setup.sh --skip desktop,services` | 跳过指定任务组 |

> 已确认：默认采用 **ensure = 满足即跳过**，更新放入显式 `--update`，确保默认执行
> 快速、稳定、无网络副作用。

### 3.2 常用参数

- `--update`：更新模式；
- `--dry-run`：只检测不执行；
- `--only <groups>` / `--skip <groups>`：按分组过滤（`--only` 默认自动包含传递依赖，
  见 §4.5）；`--no-deps` 关闭自动依赖；
- `--include-optional`：在默认全量运行中同时安装可选分组（`desktop`、`agent-cli`、
  `python-extras`、`fonts-extra` 等，默认不启用）；
- `--mirror <cn|official|keep|auto>`：镜像策略，默认 `cn`；`official` 主动恢复官方源，
  `keep` 保留现状，`auto` 探测后选择；
- `--mirror-profile <profile>`：可选覆盖镜像组合（如 `tuna`/`ustc`/`aliyun`，按组件配置）；
- `--apt-full-upgrade`：`--update` 时使用 `aptitude full-upgrade`（默认只做
  `aptitude safe-upgrade`）；
- `--strict`：可选任务失败/WARN 也导致非 0 退出；
- `--report-json <path>`：可选显式 JSON 导出路径（normal/update 模式；默认报告为可读文本）；
- `--non-interactive` / `--no-input`：禁止交互提问；缺少私有数据时标记
  `NEEDS_USER_ACTION` 而不是阻塞等待；
- `--secrets-file <path>`：自定义私有数据/回答文件路径（默认
  `~/.config/setup/secrets.env`，权限 600）；
- `--no-color`、`--verbose`、`--quiet`；
- `--force-reinstall`（可选）：显式强制重装指定工具/组，默认不启用；
- `--help`、`--list-groups`、`--list-tools`。
- `--dry-run` 只向 stdout 输出报告，不写日志/报告文件/备份；若同时传
  `--report-json` 则仅允许 `-`（stdout）或报参数错误。
- 兼容现有手动工具入口：`./setup.sh lazygit`、`./setup.sh fzf`、`./setup.sh ghostty`
  保留为别名/薄封装，内部转为对应 tool 任务；后续可扩展 `--only-tool <name>`。

分组（初版）：

- `preflight`（环境检测，不可跳过）
- `system`（apt 基础包/开发库）
- `mirrors`（apt/pip/npm/cargo/rustup/brew/go 镜像）
- `dotfiles`（软链配置）
- `shell`（bash/zsh/fish 配置与 shell 集成）
- `tmux`（tmux 配置、脚本、状态栏可选组件）
- `fonts`
- `brew`
- `proxy`（Clash Verge Rev、proxychains4、privoxy、代理链配置与验证）
- `languages` 或细分 `node`、`rust`、`go`、`python`、`java`
- `tools`（CLI 工具清单）
- `agent-tracker`
- `services`（systemd user service）
- `desktop`（Ghostty 等仅桌面环境可选）
- `agent-cli`（OpenCode/Codex CLI/ccusage/notify 等，可选分组；默认不启用）

## 4. 总体架构

### 4.1 目录结构

```text
setup.sh                         # 唯一入口：解析参数、加载 provision/、调度、输出报告
provision/
  lib/
    common.sh                    # 日志/颜色、sudo、备份、原子写、版本比较、secrets/cache
    platform.sh                  # Ubuntu 版本、WSL、arch、systemd、权限、网络检测
    task.sh                      # 任务注册、状态机、plan/apply/verify 生命周期
    pkg.sh                       # aptitude/brew/cargo/nvm/pip provider 检测与安装辅助
    mirror.sh                    # 镜像检测与写入（apt deb822/legacy、npm/pip/cargo/go/brew）
    report.sh                    # 控制台报告、JSON/Markdown、日志落盘
  tasks/
    00-preflight.sh
    10-system.sh
    20-mirrors.sh
    25-proxy.sh
    30-dotfiles.sh
    40-shell.sh
    50-tmux.sh
    60-fonts.sh
    70-brew.sh
    80-node.sh
    81-rust.sh
    82-go.sh
    83-python.sh
    84-java.sh
    90-tools.sh
    95-agent-tracker.sh
    99-services.sh
  manifests/
    apt-packages.tsv             # 基础包/开发库/可选包（含说明与适用条件）
    brew-packages.tsv            # Linuxbrew CLI 包
    cargo-tools.tsv              # cargo install 工具（包名 -> 二进制名）
    npm-globals.tsv              # 可选全局 npm 包
    tools.tsv                    # 跨来源工具总表：id、provider、selector、verify、group、notes
  templates/
    cargo-config.toml            # Cargo 镜像模板
    pip.conf                     # pip 镜像模板
    proxychains4.conf            # /etc/proxychains4.conf 受管片段模板
    privoxy-config.snippet       # /etc/privoxy/config 受管指令模板
    secrets.env.example          # 私有数据/回答文件模板（仅占位符）
    (其他镜像/配置模板)
docs/
  environment-inventory.md       # 长期维护的支持总清单（见第 8 节）
```

本地缓存与状态目录：

- `~/.cache/setup/downloads/`：可选下载缓存，支持用户提前放入 GitHub
  release/.deb/安装包（校验后复用）；下载前先检查缓存；
- `~/.config/setup/env.sh`：生成的 shell 环境片段；
- `~/.config/setup/secrets.env`：本地私有数据/回答文件（600，绝不入 git、
  不进日志/报告）；模板 `provision/templates/secrets.env.example`；
- `~/.local/state/setup/`：日志、报告、备份。

运行时的机器相关配置**不修改仓库内跟踪文件**：

- 构造环境片段 `~/.config/setup/env.sh`（PATH、GOPROXY、RUSTUP/Homebrew 镜像环境等），
  由 tracked `.bashrc`/zsh/fish 在末尾通过 `source_if_exists` 加载（该 source hook
  是仓库代码变更，由 git 管理，不在运行时改写）；
- 镜像管理的用户态配置（`~/.npmrc`、`~/.config/pip/pip.conf`、`~/.cargo/config.toml`）
  由脚本根据模板/当前策略生成为用户本地文件；已有的仓库软链目标在首次迁移时备份后
  转换为本地文件，不再通过软链修改仓库内容；
- apt 源等系统级文件属于机器状态，修改前备份、校验失败自动回滚。

### 4.2 任务生命周期

每个任务遵循统一四阶段，禁止跳过检测直接安装：

1. **check（检测）**：只读检查真实状态（`command -v`、`dpkg-query`、`cargo install --list`、
   `npm ls -g`、`go version`、`java -version`、文件 `cmp`、软链 `readlink`、
   `systemctl is-enabled/is-active` 等）。
2. **plan（计划）**：返回 `SKIP_OK` / `INSTALL` / `UPDATE` / `CONFIGURE` / `SKIP_UNSUPPORTED`。
   `--dry-run` 到此结束并输出计划报告。
3. **apply（执行）**：只执行计划中的最小变更；写入文件使用“先比较、后临时文件 + 原子改名”，
   修改已有文件前备份；安装包只安装缺失项。
4. **verify（验证）**：执行后再次检查版本/命令/配置；失败则标记 `FAILED`，不伪装成功。

状态集合：`OK`、`SKIPPED_UNSUPPORTED`、`SKIPPED_DEP_MISSING`、`INSTALLED`、`UPDATED`、
`CONFIGURED`、`REPAIRED`、`WARN`、`FAILED`、`NEEDS_USER_ACTION`；报告按状态聚合。
`NEEDS_USER_ACTION` 表示当前缺少私有数据或需要人工操作（如 Clash profile URL/首次
GUI 导入/手动安装某 deb）；对应任务暂不执行，依赖它的任务标记为跳过/等待，提示用户
完成后再执行同一脚本即可从真实状态检测并自动继续。

任务元数据（manifest/脚本声明）：

- `id` / `group` / `description`；
- `depends_on`：所需前置分组/任务；
- `required`：核心任务（失败影响退出码）或可选任务（失败记 `WARN`）；
- `provider` 与 `check_spec`：安装来源优先级、检测命令/包/文件及最低版本要求。

### 4.3 幂等与无副作用规则

- 不使用“上次执行过”的时间戳标记作为主要依据，以真实环境状态为准，避免状态文件与
  实际安装不一致。
- 已满足条件的任务在 ensure 模式下**不执行**任何安装/写入/重启命令，也不创建备份目录。
- `aptitude update`（bootstrap 阶段 `apt-get update`）仅在本次确实需要安装缺失
  apt 包或 `--update` 时执行；全部满足时跳过。
- 文件配置更新前用 `cmp` 比较内容，相同则不写；symlink 已指向正确目标则跳过；
  备份目录（`~/.local/state/setup/backups/<timestamp>/`）仅在本次确实要替换已有目标时创建。
- 批量安装只安装缺失项；例如 apt 只传缺少的包名，cargo 只处理未安装/需更新的包。
- 工具链安装器（nvm/rustup/brew）先检查安装目录与命令，已存在则不重跑安装脚本。
- 服务启用/重启仅在 unit 或二进制变化、或服务未运行时执行；ensure 模式下服务已 active
  且无变化则不重启。
- 所有联网步骤支持失败报告与退出码，不因单个可选工具失败破坏已完成的环境；
  核心任务失败时最终退出码非 0。
- 状态目录（`~/.local/state/setup/`，含日志/报告/备份）是唯一允许在无变更运行时仍可能
  写入的位置；环境本身（软链、配置内容、包、服务）保持无变化。

### 4.4 备份与回滚

- 用户目录配置文件与系统配置（如 `/etc/apt/sources.list*`、`/etc/proxychains4.conf`、
  `/etc/privoxy/config`、新建的 systemd drop-in 等）：统一备份到
  `~/.local/state/setup/backups/<timestamp>/`（保留相对路径），仅在有替换时创建，
  失败时可人工恢复；
- apt 镜像替换后立即执行 `aptitude update` 校验（若 aptitude 尚未引导安装，先
  `apt-get update` 校验并安装 aptitude）；若更新失败则自动恢复备份并报 `FAILED`；
- privoxy 配置写入前可用 `privoxy --config-test` 校验；失败恢复备份并报 `FAILED`；
- 脚本不删除用户自己的工具、虚拟环境、nvm/rustup 版本或本地密钥。

### 4.5 任务依赖与 `--only` / `--skip`

- 任务声明 `depends_on`；`--only <groups>` 自动展开并执行传递依赖（可在 dry-run
  计划中看到展开后的任务列表），避免 `--only node` 因缺少 curl/git 等直接失败；
- `--no-deps` 可选关闭自动依赖展开：此时缺少前置依赖的任务标记 `SKIPPED_DEP_MISSING`
  并提示缺失项，不擅自安装未选分组；
- `--skip <groups>` 与已选任务的必需依赖冲突时，在 preflight 阶段报错退出，用户需同时
  排除依赖它的任务或显式使用 `--no-deps`；
- 依赖缺失/前置失败时，依赖任务不执行并报告；不因跳过前置任务而破坏当前环境。

### 4.6 已存在工具、版本与 provider 策略

- 检测以真实能力为准：`command -v` + 版本/功能检查（如 `go version` 满足
  `>=1.25.1`、`java/javac` 可用、`cargo install --list` 包含包等）；
- 如果工具已由其他来源安装且满足要求（例如系统已有合格 JDK/Node/Go），ensure 模式
  **不重复安装、不删除用户工具**，报告 `OK (existing, provider=..., path=...)`；
- 若已存在但版本低于清单要求（典型：Ubuntu 18.04/20.04/22.04/24.04 apt Go 低于 1.25.1）：
  安装受管的新版本到用户目录或 Linuxbrew 前缀，并通过 `~/.config/setup/env.sh`
  把受管目录放到 PATH 前面（使新版本生效），报告中记录被遮蔽的旧路径；不卸载旧包；
- 每个工具在 `tools.tsv` 中只有一个**规范 provider**，支持有序 fallback
  （如 `brew>apt`、`brew>cargo`、`apt`、`nvm`、`rustup`、`tarball`）；首选 provider
  不可用或安装失败（如公司内网无 Homebrew 镜像、旧版 Ubuntu brew 失败）时继续尝试后续
  provider（如 `yazi`/`ya` 回退 cargo `yazi-build`）：
  - 安装前检测已存在的 provider/包（`dpkg-query`、`brew list`、`cargo install --list`、
    可执行路径）；已存在且满足要求时不重复安装到第二个 provider；
  - 不因重复安装导致 apt 与 brew 同时拥有同名命令/冲突；报告显示实际生效路径；
  - `--update` 仅更新受管 provider 安装的项（外部已存在项记录为未受管/跳过更新）；
  - 如需把外部已装工具迁移到首选 provider，提供显式 `--force-provider`（默认不启用）；
- Java/Go/Node 等版本要求以 manifest 的 `check_spec` 为准，允许用环境变量/参数覆盖目标版本。

### 4.7 私有数据、交互询问与人工步骤

- 需要用户私有数据（如 Clash profile URL；后续可扩展其他 token/配置）时按顺序：
  1. 读取 `--secrets-file` 指定文件或默认 `~/.config/setup/secrets.env`（600）；
  2. 文件缺失/键缺失且允许交互（TTY 且未 `--non-interactive`）：用隐藏输入提示用户，
     校验格式后可保存到 secrets 文件（权限 600，提示保存位置）；
  3. 非交互/用户跳过/数据无效：任务标记 `NEEDS_USER_ACTION`，跳过依赖任务并输出
     明确操作说明（例如“在 `~/.config/setup/secrets.env` 填写 `CLASH_PROFILE_URL=...`
     或按提示在 Clash Verge GUI 导入订阅后重新运行”）。
- secrets 文件模板放入 `provision/templates/secrets.env.example`（仅占位符）；
  报告/日志对 URL 与 token 做脱敏（例如只显示 `https://***`），不打印真实值。
- 只能人工完成的操作：
  - 首次打开 Clash Verge GUI 导入/激活订阅、首次登录类初始化、GUI 确认等；
  - 依赖该操作的任务标记 `NEEDS_USER_ACTION`/跳过，不影响已完成部分；
  - 用户完成后**重新执行同一脚本**，脚本按真实状态（文件、端口、进程/服务）检测并
    自动继续，不依赖人工写标记文件；
  - 可在报告中列出“待人工完成步骤 + 重新运行命令”。

### 4.8 网络策略：国内镜像、代理链与下载回退

- 一般工具优先使用国内镜像/apt 源（见 §6.2）；镜像不可达或工具仅提供 GitHub release
  时，按顺序尝试：
  1. 本地缓存 `~/.cache/setup/downloads/`（若用户已提前下载并校验通过，直接使用）；
  2. 用户配置的代理：`SETUP_PROXY_URL`（环境变量或 `secrets.env`）或标准
     `http_proxy`/`https_proxy`/`all_proxy`（大小写），以及已就绪的本地代理链
     （Clash Verge → privoxy 8118）；
  3. 直连（清除继承代理变量后带 connect/max 超时尝试；代理失败最多再直连一次，
     `SETUP_NETWORK_RETRY_DIRECT=0` 可关闭）；本地回环代理端口未监听时忽略该代理；
  4. 失败后记录 `[FAIL]`/`WARN`/`NEEDS_USER_ACTION` 并继续其余可执行任务，不无限重试，
     给出下载缓存路径或代理配置提示。
- 公司内网/受限网络下只做可做的部分：不可达资源报告错误；本地文件/配置/软链/服务等
  无需外网的任务仍继续；用户可用 `--mirror keep` 保留公司内部 apt/pip/npm 源，或用
  `--skip proxy` 跳过无需的 Clash/proxy 链配置；家庭环境无代理时保持原直连/国内镜像行为。
- 所有联网任务统一使用 `provision/lib/common.sh` 的
  `setup_run_network`/`setup_run_network_root`/`setup_curl_fetch`/`setup_curl_probe`/
  `download_cached`，代理凭证在日志 `[CMD]` 中脱敏。
- 不自动改写全局代理环境变量；`mproxy` / `munproxy` 与 `.gitconfig` 的 `8118` 代理
  继续引用本机 privoxy，由 `proxy` 组保证其配置与服务。

## 5. 环境适配与支持矩阵

### 5.1 检测项

- OS：`/etc/os-release` 读取 `ID`、`VERSION_ID`、`VERSION_CODENAME`；
  支持 Ubuntu 18.04（bionic）、20.04（focal）、22.04（jammy）、24.04（noble）、
  26.04（resolute）；未知版本 preflight 返回 2，`--allow-unsupported` 可继续。
- 环境：WSL 判定（`WSL_DISTRO_NAME`/`WSL_INTEROP`/`/proc/version` 含 Microsoft/WSL），
  架构 `x86_64`/`aarch64`（映射 Homebrew/Go 产物架构）。
- systemd：`systemctl --user show-environment` 是否可用；不可用时 agent-tracker
  跳过 service 启用并提示手动启动命令。
- 权限：root 或 `sudo -n`/交互 `sudo -v`；无 sudo 时 system/mirrors/apt/Java 等
  需要 root 的任务标记失败/跳过，用户态任务继续。
- 图形环境：`DISPLAY`/`WAYLAND_DISPLAY` 是否存在；WSL/无头环境跳过 `desktop` 组。
- 网络：镜像探测（可选），下载失败给出清晰提示；不自动修改全局代理。

### 5.2 Ubuntu 版本差异处理

| 场景 | 处理 |
|---|---|
| apt 源格式 | 18.04/20.04/22.04 常见 `/etc/apt/sources.list`；24.04/26.04 常见 `/etc/apt/sources.list.d/ubuntu.sources`（deb822）；两种都支持检测/备份/替换，保留非 Ubuntu 第三方源 |
| apt 包名/可用性差异 | 18.04 用 `libncurses5-dev`，20.04+ 用 `libncurses-dev`；`wl-clipboard` 仅 20.04+ 安装（`ubuntu>=20.04` 条件）；安装前 `apt-cache show` 校验；Java 按 `21 -> 17 -> 11 -> 8` 自动选择可用 JDK |
| Python/Go/Node 系统版本 | 系统 Python/pip 用 apt 保证基础；Go 通过 Linuxbrew（或 tarball 回退）保证 >=1.25.1 以构建 agent-tracker；Node 统一走 nvm，不依赖 apt 旧版；18.04 glibc 2.27 不能运行官方 Node >=18，默认安装 Node 16（`SETUP_NODE_VERSION` 可覆盖） |
| arm64 | 检测 `uname -m`；Homebrew/Go/下载 URL 选择 arm64/aarch64；apt 镜像映射 ubuntu-ports |
| WSL | 跳过 Ghostty 等桌面 GUI；不安装 Linux 版 Clash Verge（使用 Windows 宿主机 Clash，经 privoxy/proxychains4 转发）；系统字体安装到 Linux，并自动复制到 `/mnt/c/Windows/Fonts`（权限不足则 WARN/提示）；systemd 不可用跳过 service；使用 WSL 通知/wl/xclip 检测 |
| 非交互/容器 | `DEBIAN_FRONTEND=noninteractive`，避免 `tzdata`/needrestart 交互；检测是否需要 tty |

## 6. 各模块设计

### 6.1 Preflight / System（apt + aptitude）

- 安装基础构建与运行依赖（示例清单，最终以 `apt-packages.tsv` 为准）：
  `build-essential`、`git`、`curl`、`wget`、`ca-certificates`、`gnupg`、
  `lsb-release`、`software-properties-common`、`unzip`、`zip`、`tar`、`xz-utils`、
  `file`、`procps`、`locales`、`pkg-config`、`libssl-dev`、`zlib1g-dev`、
  `libffi-dev`、`libreadline-dev`、`libsqlite3-dev`、`libbz2-dev`、`liblzma-dev`、
  `tk-dev`、`libncurses-dev`、`jq`、`tmux`、`vim`、`xclip`、`wl-clipboard`、
  `libnotify-bin`、`htop`、`byobu`、`aptitude`、`proxychains4`、`privoxy` 等，
  以及 Python/Java 包（见对应模块）。
- **aptitude 引导与统一使用**：
  - 若系统没有 `aptitude`，仅在此 bootstrap 步骤使用 `apt-get` 安装 `aptitude`
    （`apt-get update && apt-get install -y aptitude`）；
  - 此后所有包的安装/升级统一使用 `aptitude`（利用其依赖/冲突解决能力，避免
    apt-get 升级时依赖问题）；
  - 只安装缺失包；若全部已安装且非 update 模式，直接 `OK`，不调用 aptitude/apt；
  - 更新模式：`aptitude update` 后执行 `aptitude -y safe-upgrade`（安全升级，自动
    解决依赖，不主动移除包）；如需更激进升级由用户显式传 `--apt-full-upgrade`
    执行 `aptitude -y full-upgrade`（默认关闭）；
  - 安装缺失包：`aptitude -y install <missing...>`；安装前用 `aptitude`/`apt-cache`
    校验包存在，失败报告具体包名并继续其他任务。
- 镜像替换后的校验使用 `aptitude update`（bootstrap 前用 `apt-get update`）。

### 6.2 Mirrors（国内镜像源）

统一由 `mirror.sh` 管理，每个组件独立检测+写入，内容相同不写：

| 组件 | 默认国内源 | 写入位置/方式 | 备注 |
|---|---|---|---|
| Ubuntu apt | USTC `mirrors.ustc.edu.cn/ubuntu`（可切 TUNA/Aliyun） | 替换 `/etc/apt/sources.list` 或 `ubuntu.sources` 中 Ubuntu 官方 host；保留第三方源 | 支持 arm64 `ubuntu-ports`；改后 `aptitude update` 校验（bootstrap 前用 `apt-get update`），失败回滚；备份 |
| pip | 清华 `https://pypi.tuna.tsinghua.edu.cn/simple` | 用户本地 `~/.config/pip/pip.conf`（模板在仓库 `provision/templates/`） | 保留 `trusted-host`；已有配置不同则备份后更新 |
| npm | `https://registry.npmmirror.com` | 用户本地 `~/.npmrc` registry 行（保留 token/allow-scripts 等其他行） | 不覆盖本地密钥；支持 `npm config get registry` 校验 |
| Cargo/crates | rsproxy-sparse | 用户本地 `~/.cargo/config.toml`（由模板生成/合并） | 保留 tuna/ustc/aliyun/rustcc 备选源 |
| Rustup | rsproxy | 生成 `~/.config/setup/env.sh` 中 `RUSTUP_DIST_SERVER`/`RUSTUP_UPDATE_ROOT` | 安装 rustup 时也显式 export |
| Homebrew | USTC（可 TUNA/Aliyun） | `~/.config/setup/env.sh` 中的 `HOMEBREW_*`；安装/执行 brew 时 export | 复用/参考 `brew.sh` 逻辑 |
| Go | `https://goproxy.cn,direct` | `~/.config/setup/env.sh` 中 `GOPROXY` + `go env -w GOPROXY=...` | 校验 `go env GOPROXY` |

镜像模式：

- `--mirror cn`（默认）：确保以上国内源生效；
- `--mirror official`：**主动恢复**各受管组件为官方默认（apt 官方 host、npm 官方
  registry、pip/cargo 移除受管国内覆盖、brew/go 官方环境），修改前备份；
- `--mirror keep`：只检测并保留当前配置，不写入任何镜像配置（报告当前值）；
- `--mirror auto`：探测国内镜像连通性，可用则 `cn`，否则 `official`。

其他规则：

- 公司内部镜像支持：`mirror_config_get` 统一从环境变量/`secrets.env` 读取
  `SETUP_MIRROR_APT_URI`（可选 `_SECURITY_URI`/`_PORTS_URI`）、`SETUP_MIRROR_PIP_INDEX_URL`
  （可选 `_TRUSTED_HOST`）、`SETUP_MIRROR_NPM_REGISTRY`、`SETUP_MIRROR_CARGO_INDEX`、
  `SETUP_MIRROR_RUSTUP_DIST_SERVER`/`_UPDATE_ROOT`、`SETUP_MIRROR_GOPROXY`、
  `SETUP_MIRROR_BREW_BASE_URL`；默认 `cn` 策略优先使用这些内部目标，`--mirror official`
  恢复官方、`--mirror keep` 保留现有配置；apt 内部 URI 可推导 `ubuntu-ports` 路径；
- 不修改用户自定义的非 Ubuntu 第三方源、私有源、代理配置；
- 受管配置只写用户本地生成文件，不修改仓库跟踪文件；
- 报告中逐项输出镜像生效状态与检测值。

### 6.3 Dotfiles / Shell

- 沿用现有软链模型与完整清单（见 `docs/installation.md` 第 3 节），改为统一声明式列表，
  支持 `setup` 目录/文件、悬空本地密钥目标、备份与幂等检查；路径加引号支持空格。
- shell 集成：
  - 在 tracked 的 `.bashrc`（以及 zsh/fish 的适当位置）实现时加入一次性
    `source_if_exists ~/.config/setup/env.sh`（位于仓库默认环境变量之后，使本地
    PATH/镜像设置可覆盖默认值）；运行时不改写仓库 `.bashrc`；
  - `~/.config/setup/env.sh` 由 setup 生成并维护（PATH 前置顺序、GOPROXY、
    Rustup/Homebrew 环境等），是机器相关的本地状态；
  - 保留 `.bash_path` 作为用户私有配置机制，不覆盖用户本地 `.bash_path`；
  - zsh/fish 配置继续软链，不强制切换登录 shell；
  - 现有软链列表中 `.config/pip`、`.cargo/config.toml`、`.npmrc` 改为由 setup
    管理的用户本地配置（首次迁移时备份旧软链），避免运行时写仓库；其余软链保持不变。
- 现有 `.gitconfig` 含 `http.proxy/https.proxy=127.0.0.1:8118`，`.bash_func` 中
  `mproxy`/`munproxy` 也使用 `127.0.0.1:8118`；二者依赖 privoxy 转发到 Clash Verge。
  新的 `proxy` 组负责安装/配置该代理链，并校验 8118/7897 可达性；若代理链尚未就绪，
  安装网络步骤可使用临时 `GIT_CONFIG_GLOBAL=/dev/null` 或 `-c http.proxy=` 直连/走
  镜像，同时报告警告，待代理就绪后重跑恢复。默认不删除 `.gitconfig` 中的代理项。

### 6.4 tmux / Fonts / Desktop

- tmux：部署 `.tmux.conf`、`tmux/scripts`、`tmux/tmux-status`（通过 `~/.setup`），
  保持现有键位（`C-x` prefix、`M-*` 等）。
- 状态栏可选组件：`byobu`（apt）、`rainbarf`（brew）；缺失时对应模式提示，
  不阻塞核心环境；`right-status.sh` 配置保持。
- 字体：运行 `nerdfont/install.sh`（以及可选的 `source-code-pro/install.sh`），
  只复制缺失/变化的字体，必要时 `fc-cache`；WSL 下除安装到 Linux 字体目录外，
  自动尝试复制到 `/mnt/c/Windows/Fonts`（若权限不足/目录不可写则 WARN 并给出手动
  复制提示，不阻塞其他任务）。
- Ghostty：仅在 Ubuntu 桌面环境且非 WSL 时尝试（沿用 `mkasberg/ghostty-ubuntu`）；
  WSL/无头环境明确跳过（`SKIPPED_UNSUPPORTED`），不在 WSL Linux 侧安装。
- Clash Verge 在 WSL 不安装 Linux 版；Windows 宿主机运行 Clash Verge，由
  WSL 内的 privoxy/proxychains4 转发（见 §6.8.1）。

### 6.5 语言工具链

#### Node.js（nvm / node / npm）

- 检测 `~/.nvm/nvm.sh`；缺失时安装 nvm（默认版本/仓库可用镜像配置）。
- Node 使用 LTS（默认 `lts/*`；`SETUP_NODE_VERSION` 可覆盖）；检测到 glibc < 2.28
  （Ubuntu 18.04）时默认安装 Node 16 并 WARN，避免官方 Node >=18 二进制因
  `GLIBC_2.28` 缺失无法运行；通过
  `NVM_NODEJS_ORG_MIRROR=https://npmmirror.com/mirrors/node/`；
- 已安装 node 且 ensure 模式不重复安装/切换；`--update` 时按目标版本执行
  `nvm install --lts` 或 `nvm install <version>` 并更新 default alias；
- npm registry 由 mirrors 模块设置为 npmmirror，保留 `.npmrc` 其他内容；
- 可选全局 npm 包由 `npm-globals.tsv` 管理（当前默认无强制全局包；WSL 通知等可扩展）。

#### Rust（rustup / rustc / cargo）

- 检测 `~/.cargo/bin/{rustup,rustc,cargo}`；缺失时用 rsproxy 安装
  (`https://rsproxy.cn/rustup-init.sh` 或 rustup-init 镜像)；
- 镜像：`.cargo/config.toml` 使用 `rsproxy-sparse`；`RUSTUP_DIST_SERVER` /
  `RUSTUP_UPDATE_ROOT` 已在 `.bashrc`；
- 安装现有 Rust CLI 工具集（`cargo-tools.tsv`）：
  `bat`、`eza`、`ripgrep`、`fd-find`、`du-dust`、`bottom`、`git-delta`、
  `watchexec-cli`、`hyperfine`、`starship`、`tealdeer`、`hexyl`、`zoxide`、
  `tree-sitter-cli`、`jaq`、`procs`、`just`、`cargo-edit`、`cargo-watch`；
- 逐个检测 `cargo install --list`/可执行文件，缺失才 `cargo install --locked`；
  `--update` 时对已安装工具执行更新（`--force` 或 cargo-update，见实现细节），
  不重复安装已最新版本；需要 `rustup update`。

#### Go

- 目标版本需满足 `.config/agent-tracker/go.mod`（当前 `go 1.25.1`），Ubuntu
  18.04/20.04/22.04/24.04 apt 自带版本过旧，因此默认不依赖 apt Go；
- 优先通过 Linuxbrew `brew install go`（若 brew 可用）；若禁用/不可用则回退到官方
  镜像 tarball（带 SHA256 校验，安装到用户目录并写入 PATH）；版本可由
  `SETUP_GO_VERSION` 固定，默认最新稳定；
- 设置 `GOPATH=$HOME/go`、`$HOME/go/bin` 与 `$HOME/.local/go/bin` PATH；
- Go 镜像：`go env -w GOPROXY=https://goproxy.cn,direct`（并保持 shell 环境一致）；
- `--update` 时更新 Go 工具链并验证 `go version`。

#### Java（JDK）

- 通过 apt 安装 OpenJDK；自动按可用性选择默认 LTS（优先 `openjdk-21-jdk`，依次回退
  `openjdk-17-jdk`、`openjdk-11-jdk`、`openjdk-8-jdk`，覆盖 Ubuntu 18.04/20.04 等旧版本），
  支持 `SETUP_JAVA_PACKAGES` 环境变量覆盖候选顺序；
- 检测 `java -version` / `javac -version`；已安装目标 JDK 则跳过；不擅自切换系统默认
  或覆盖用户已有 JDK；报告当前 `JAVA_HOME`/默认 java；
- 可选后续支持 Maven/Gradle 镜像（当前仓库未使用，先列入扩展项）。

#### Python（python / pip / venv）

- apt 安装 `python3`、`python3-pip`、`python3-venv`、`python3-dev` 及构建依赖；
- pip 镜像由 mirrors 模块维护（清华源）；不强制 `pip install --upgrade pip` 修改系统
  Python（Ubuntu 24.04+ PEP 668 externally-managed），`--update` 只升级受管包；
- 可选 Python 工具（如 `uv` / `ipython` / `pudb`）归入可选分组 `python-extras`，
  默认不安装，可通过 `--only python-extras` / `--include-optional` 选择。

### 6.6 Homebrew / apt / cargo 分工与工具清单

原则：**同一工具只由一个 provider 管理，避免 apt 与 Linuxbrew 重复安装/冲突**；
用户偏好 Linuxbrew（更新更快），因此通用 CLI 工具优先 brew，系统基础/库/服务用 apt，
语言工具链优先语言管理器（nvm/rustup/pip），cargo 仅用于无合适 brew formula 的
Rust 子命令工具。

#### provider 分工（初版，逐项记录在 `tools.tsv`）

| provider | 负责范围 | 典型工具 |
|---|---|---|
| **apt（系统基础/必需库/系统服务）** | brew 依赖、内核/编译库、系统服务、apt 自身与代理/剪贴板/通知等与系统集成紧密的包、OpenJDK、系统 Python | `build-essential`、`git`、`curl`、`wget`、`ca-certificates`、`gnupg`、`lsb-release`、`software-properties-common`、`unzip`、`zip`、`tar`、`xz-utils`、`file`、`procps`、`locales`、`pkg-config`、`libssl-dev`、`zlib1g-dev`、`libffi-dev`、`libreadline-dev`、`libsqlite3-dev`、`libbz2-dev`、`liblzma-dev`、`tk-dev`、`libncurses-dev`、`fontconfig`、`aptitude`、`proxychains4`、`privoxy`、`libnotify-bin`、`xclip`、`wl-clipboard`、`openjdk-<auto>-jdk`、`python3`、`python3-pip`、`python3-venv`、`python3-dev` |
| **Linuxbrew（通用 CLI 首选）** | 有 brew formula 的 CLI/用户工具与 Go 工具链，避免与 apt 重复 | `tmux`、`vim`、`neovim`、`jq`、`yq`、`fzf`、`lazygit`、`ripgrep`、`fd`、`bat`、`eza`、`dust`、`bottom`、`git-delta`、`watchexec`、`hyperfine`、`starship`、`tealdeer`、`hexyl`、`zoxide`、`tree-sitter-cli`、`jaq`、`procs`、`just`、`htop`、`byobu`、`rainbarf`、`taplo`、`yazi`、`ranger`、`fastfetch`、`go` |
| **cargo（Rust 子命令/无 brew 时 fallback）** | Rust 生态工具与 cargo 子命令；若 brew 有 formula 则 `tools.tsv` 优先 brew，cargo 仅作 fallback/无 brew 环境 | `cargo-edit`、`cargo-watch`；其余原 cargo 工具（bat/eza/ripgrep/fd-find/du-dust/bottom/git-delta/watchexec-cli/hyperfine/starship/tealdeer/hexyl/zoxide/tree-sitter-cli/jaq/procs/just/yazi-build 提供的 yazi/ya）按 manifest 优先 `brew`，brew 不可用或安装失败时 fallback `cargo` |
| **nvm** | Node.js 与 npm（不使用 apt/brew 的 node，避免版本/路径冲突） | `nvm`、`node`（LTS）、`npm`、corepack |
| **rustup** | Rust 官方工具链（不使用 apt/brew 的 rust，避免冲突） | `rustup`、`rustc`、`cargo` |
| **pip / 可选 brew** | Python 包；系统 Python 用 apt；`uv`/`ipython`/`pudb` 列 optional `python-extras`（`uv` 可用 brew 或官方安装） | `python3`/`pip`（apt），可选 `uv`/`ipython`/`pudb` |
| **release/.deb（特殊）** | 非包管理器分发或系统集成特殊项 | Ubuntu 桌面：`Clash Verge Rev`（GitHub `.deb`）、`Ghostty`（桌面安装器）；WSL 不安装 Clash Verge/Ghostty |

- Linuxbrew 默认安装到官方 `/home/linuxbrew/.linuxbrew`（需 sudo 创建目录），
  若权限/环境不允许回退用户目录并在 shell 中设置 shellenv；安装时设置国内镜像环境变量、
  `NONINTERACTIVE=1`，已存在则跳过；
- 同一工具不得同时由 apt 与 brew 安装；若检测到已存在的外部 provider 且满足要求，
  ensure 跳过并在报告标注 provider/路径（不重复安装；迁移需显式 `--force-provider`）；
- 全部工具记录到 `tools.tsv`（id、分组、provider 优先级、包名/命令、检测方式、
  是否默认/可选、WSL/桌面限制），由任务框架统一执行和报告；新增工具只改 manifest +
  清单文档即可接入。

#### 分组与分类（支持 `--only` / `--skip`）

所有工具与配置必须属于一个分组；`--only` 可传逗号分隔多个分组（自动展开依赖），
`--skip` 可排除可选/非必需分组；`--list-groups`/`--list-tools` 列出来源与分类。

| 分组 | 默认 | 内容/说明 |
|---|---|---|
| `system` | 默认 | apt 基础包/库、aptitude、proxychains4、privoxy、系统 Python/Java 包 |
| `mirrors` | 默认 | apt/pip/npm/cargo/rustup/brew/go 镜像配置 |
| `proxy` | 默认 | 代理链配置/验证：Ubuntu 桌面安装 Clash Verge Rev；WSL 不安装 Clash Verge，仅配置 proxychains4/privoxy 指向 Windows 宿主机代理；私有 profile/host 提示与手动等待 |
| `dotfiles` | 默认 | 现有软链清单与本地生成配置迁移 |
| `shell` | 默认 | bash/zsh/fish 的 env source hook 与 `~/.config/setup/env.sh` |
| `tmux` | 默认 | tmux 配置/脚本/状态栏模式；`byobu`/`rainbarf` 属于默认 CLI/状态栏组件 |
| `fonts` | 默认 | Nerd Fonts 安装；WSL 同时复制到 Windows 字体目录 |
| `brew` | 默认 | Linuxbrew 安装/镜像/shellenv |
| `node` | 默认 | nvm + Node LTS + npm + npm 镜像 |
| `rust` | 默认 | rustup/rustc/cargo + 镜像 + Rust CLI 工具 |
| `go` | 默认 | Go 工具链（保证 >=1.25.1）+ GOPROXY/PATH |
| `python` | 默认 | 系统 Python/pip/venv/dev + pip 镜像 |
| `java` | 默认 | OpenJDK JDK 自动版本选择 |
| `cli` | 默认 | 通用 CLI 工具（fzf、lazygit、yazi、ranger、fastfetch、yq、taplo 及其他已评估必需工具） |
| `agent-tracker` | 默认 | vendored Go 构建 |
| `services` | 默认 | systemd user service（不可用环境跳过） |
| `desktop` | **可选** | Ghostty（仅 Ubuntu 桌面，WSL 跳过）；桌面专属附加项 |
| `agent-cli` | **可选** | OpenCode、Codex CLI、ccusage、`@dbalabka/notify-send-wsl` 等配置引用/外部 Agent 工具 |
| `python-extras` | **可选** | `uv`、`ipython`、`pudb` 等 Python 附加工具 |
| `fonts-extra` | **可选** | Source Code Pro 字体（`source-code-pro/install.sh`）等额外字体 |

> 可选分组默认不安装；用户可 `./setup.sh --only agent-cli` 或
> `./setup.sh --include-optional`（可选参数）选择。其余未列入默认可选组的
> 配置引用项在 inventory 文档中明确标记为“仅配置引用/手动使用”。

### 6.7 agent-tracker 与服务

- 若 Go 可用：检测 `.config/agent-tracker/bin/*` 是否存在且是否比源码旧；
  仅在缺失/过期/`--update` 时执行 `./install.sh` 构建；
- systemd user：先检测 `systemctl --user show-environment`；可用则
  `daemon-reload` + 仅在未启用/未运行时 `enable --now`，配置/二进制变化时重启；
  不可用（WSL 无 systemd/容器）则跳过并提示手动启动命令；
- 不覆盖 agent-tracker 的 Linux 补丁；报告构建与服务状态。

### 6.8 网络代理链：Clash Verge Rev / proxychains4 / privoxy

目标环境参考本机现有配置，构建如下链路（不拷贝本机订阅 URL/节点/密钥）：

```text
应用 / git / curl / 下载工具
  ├─ http(s)_proxy / mproxy / .gitconfig ─→ privoxy 127.0.0.1:8118 ─┐
  └─ proxychains4 / proxychains ─────────→ 127.0.0.1:7897 ─────────┼─→ Clash Verge Rev (verge-mihomo mixed-port 7897)
                                                                   ┘
```

#### 6.8.1 Clash Verge Rev

- 来源：GitHub Releases `https://github.com/clash-verge-rev/clash-verge-rev/releases`
  的 Linux `.deb`（当前本机安装 `clash-verge 2.6.0`，包含 `/usr/bin/clash-verge`、
  `/usr/bin/clash-verge-service`、`/usr/bin/verge-mihomo`、桌面入口）；
- 安装任务：
  - 检测 `dpkg-query clash-verge` / `/usr/bin/clash-verge` / 可执行文件；
    已安装且版本满足则 ensure 跳过，`--update` 才升级；
  - 支持版本变量 `CLASH_VERGE_VERSION`（默认 latest），按 `amd64`/`arm64` 选择
    `.deb`；先检查 `~/.cache/setup/downloads/` 是否有用户预下载的匹配 `.deb`；
  - 下载安装包失败（GitHub 直连慢/被墙且代理尚未就绪）时标记
    `NEEDS_USER_ACTION`，提示用户下载 `.deb` 放到缓存目录或先配置网络后重跑，
    不阻塞其余已完成任务；
  - 桌面环境可选创建/更新 `~/.config/autostart/Clash Verge.desktop`（参考本机
    自启动项）；WSL/无头环境不强制启动 GUI；
  - 本机当前数据目录结构供参考（由 Clash Verge 自身维护，脚本不覆盖）：
    - `~/.local/share/io.github.clash-verge-rev.clash-verge-rev/`：
      `profiles/`、`profiles.yaml`、`clash-verge.yaml`（运行配置，当前
      `mixed-port: 7897`、`allow-lan: true`、`tun.enable: false`）、`verge.yaml`、
      `geoip.dat`/`geosite.dat`/`Country.mmdb` 等；
    - `~/.config/io.github.clash-verge-rev.clash-verge-rev/window_state.json`；
  - 默认仅使用 mixed-port（7897）提供 HTTP/SOCKS 代理，不启用 TUN，因此不需要
    `clash-verge-service` 特权服务；如用户自行启用 TUN/Service 模式，脚本检测
    端口/服务状态并报告。
- **WSL 特殊处理（已确认）**：
  - WSL 下 **不在 Linux 安装 Clash Verge Rev**；`clash-verge` 安装任务标记
    `SKIPPED_UNSUPPORTED` 并提示“Clash Verge 运行在 Windows 宿主机”；
  - WSL 仍安装 apt 的 `proxychains4`、`privoxy` 并生成配置，转发目标指向
    Windows 宿主机 Clash mixed-port（默认 7897）；
  - `CLASH_HOST`：允许在 `~/.config/setup/secrets.env` 预填或交互询问；默认尝试
    检测 Windows 宿主机地址（WSL 网关/`/etc/resolv.conf`/`host.docker.internal` 等
    常见地址），失败则标记 `NEEDS_USER_ACTION` 并提示填写 `CLASH_HOST`；
  - 需要用户在 Windows 侧启动 Clash Verge、允许局域网连接（allow-lan）并放行
    防火墙；重跑时检测 `${CLASH_HOST}:7897` TCP 可达后自动继续；WSL 不需要也不
    使用 `CLASH_PROFILE_URL`（该 URL 仅 Ubuntu 桌面 Linux Clash Verge 使用）；
  - WSL 的 `.gitconfig`/`mproxy` 仍使用 `127.0.0.1:8118`（WSL 内 privoxy），由
    privoxy 转发到 Windows 宿主机 Clash。
- Ubuntu 桌面私有 profile URL：
  - 支持提前写入 secrets 文件 `CLASH_PROFILE_URL=...`，或 TTY 交互隐藏输入；
    支持 `CLASH_HOST`（默认 `127.0.0.1`）与 `CLASH_MIXED_PORT`（默认 `7897`）；
  - URL 绝不写入日志/报告/命令行可见参数；报告仅显示“已配置/未配置”；
  - 有 URL 时优先尝试 Clash Verge 支持的导入方式（如协议 handler/GUI）；若首次
    运行、需要 GUI 手动导入/激活订阅或需要用户点击确认，则标记
    `NEEDS_USER_ACTION`，输出操作步骤，跳过依赖代理的任务；
  - 重跑时检测：`clash-verge`/`verge-mihomo` 进程与 7897 端口监听、配置中存在
    profile；满足后自动继续，无需人工 mark 文件；
  - 已有可用 profile/监听端口时 ensure 模式不重复导入、不重启应用。

#### 6.8.2 proxychains4

- apt 包：`proxychains4`（注意本机安装的是 `proxychains4`，提供
  `/usr/bin/proxychains4` 与 `/usr/bin/proxychains`；不是旧 `proxychains` 包）；
- 配置文件 `/etc/proxychains4.conf`（系统文件，修改前备份，保留未受管配置）：
  - 参考本机的受管设置：
    `strict_chain`、`proxy_dns`、`remote_dns_subnet 224`、
    `tcp_read_time_out 15000`、`tcp_connect_time_out 8000`，以及
    `[ProxyList]` 中的 `http 127.0.0.1 7897`（host/port 使用 `CLASH_HOST` /
    `CLASH_MIXED_PORT` 变量，默认 127.0.0.1/7897）；
  - 内容相同不写；写入后校验文件格式；报告当前代理条目；
- 用于需要通过 SOCKS/HTTP 代理执行的命令（如 `proxychains4 <cmd>`）；不自动为
  所有命令挂 proxychains，由用户/特定任务显式使用。

#### 6.8.3 privoxy

- apt 包：`privoxy`（本机当前 4.1.0），服务 `privoxy.service`；
- 配置文件 `/etc/privoxy/config`（系统文件，修改前备份，保留其他默认配置）：
  - 受管指令参考本机：
    `listen-address 127.0.0.1:8118`（可选 `[::1]:8118`）和
    `forward / 127.0.0.1:7897`（目标为 `CLASH_HOST:CLASH_MIXED_PORT`）；
  - 写入前/后使用 `privoxy --config-test` 校验；不合法则回滚并报 `FAILED`；
  - 服务管理：检测 `privoxy.service` 状态；systemd 可用时 `enable --now`，
    配置变化后 restart；systemd 不可用（部分 WSL）时尝试 `service privoxy`，
    仍不可用则标记 `NEEDS_USER_ACTION` 并给出手动启动命令；
- 与现有配置联动：
  - `.bash_func` 的 `mproxy`/`munproxy`、`.gitconfig` 的
    `http.proxy/https.proxy=127.0.0.1:8118` 保持默认 8118；
  - 代理组验证 8118（privoxy）→ 7897（Clash）链路，并报告 `git config --get
    http.proxy`、`mproxy` 是否与配置一致（不改写用户本地代理偏好）；
  - 若用户需要直连/临时关闭代理，可 `munproxy` 或脚本的 `--skip proxy` / 任务
    `needs_proxy` 回退。

#### 6.8.4 代理就绪判断与手动继续

- 代理就绪条件（用于 `needs_proxy` 任务和报告）：Clash/混合端口 7897 可连接
  （或用户显式 `CLASH_HOST` 可达）且 privoxy 8118 监听/转发正常；
- 若任一条件不满足：不尝试无限重试；依赖代理的下载/安装任务跳过并记录原因；
  提示用户完成（配置 profile URL、GUI 导入订阅、启动 Clash/privoxy）后重新执行
  `./setup.sh`；脚本按真实端口/进程/配置自动继续；
- 所有代理配置值与 profile URL 均不得出现在报告/日志敏感字段中。

## 7. 报告与错误处理

### 7.1 控制台报告（结束时）

包含：

1. **概要**：系统（Ubuntu 版本/WSL/架构）、模式（ensure/update/dry-run）、镜像策略、
   总耗时、成功/跳过/变更/警告/失败/待人工操作计数、退出码建议。
2. **已执行任务**：按分组列出 `INSTALLED`/`UPDATED`/`CONFIGURED`/`REPAIRED` 项及详情。
3. **镜像状态**：apt/pip/npm/cargo/rustup/brew/go 当前值是否符合策略。
4. **代理状态**：Clash Verge 安装/运行/mixed-port 7897 监听、privoxy 8118 服务、
   proxychains4 配置、mproxy/`.gitconfig` 代理值、profile URL 是否已配置（不显示原值）。
5. **工具可用性表**：工具名、期望版本/实际版本、状态（ready/missing/skipped/failed）、
   可执行文件路径。
6. **待人工完成/私有数据**：`NEEDS_USER_ACTION` 项的操作步骤（如填写
   `~/.config/setup/secrets.env` 中的 `CLASH_PROFILE_URL`、Clash Verge GUI 导入/激活
   订阅、手动安装 deb 到缓存目录、无 systemd 下启动 privoxy），以及完成后的重跑命令。
7. **警告/失败**：原因、回滚情况、日志文件路径。
8. **下一步**：如 `exec bash` 重载 shell、重启/解锁 systemd、补全本地密钥文件
   （`.codex/auth.json`、`.config/opencode/service.json`、`.npmrc`）等。

### 7.2 落盘与退出码

- `--dry-run`：不创建/修改任何文件（含日志、报告、备份），只输出到 stdout；
- normal/update（含 no-op）：日志 `~/.local/state/setup/logs/<timestamp>.log`；
  人类可读报告 `~/.local/state/setup/reports/<timestamp>.txt` 与 `latest.txt`
  （显式 `--report-json` 才导出 JSON），内容不含密钥；no-op 运行只会写这些状态文件；
- 任务必需性分级（manifest 可覆盖）：
  - **required（核心）**：preflight（失败 exit 2）、system 基础包、dotfiles/shell、
    语言工具链（node/nvm、rust/rustup、go、python、java）、默认 CLI 工具与
    agent-tracker 构建、镜像配置（单个镜像组件失败按任务结果计入）、`proxy` 组
    （默认启用；缺少 profile URL/GUI 手动操作时为 `NEEDS_USER_ACTION`）；
    WSL 下 `proxy` 可按环境配置，若用户跳过则任务标记跳过；
  - **optional（可选/WARN）**：桌面/GUI（Ghostty）、byobu/rainbarf、WSL 字体复制、
    配置引用的 Agent/实用工具（OpenCode/Codex/ccusage/通知包等）、非 systemd
    环境下的 service（记为 `SKIPPED_UNSUPPORTED` 而非失败）；
- 执行策略：preflight 失败立即 exit 2；单项任务失败不中断其余任务（除非
  `--fail-fast` 可选参数），最终汇总；
- 退出码：`0` 全部成功/允许的跳过；`1` 任一 required 任务 FAILED；`2` preflight/
  环境不支持；`3` 无 FAILED 但有 required 任务处于 `NEEDS_USER_ACTION`（等待用户
  完成私有数据/手工步骤后重跑；其余已完成任务保留）；optional 失败记 `WARN`，
  默认不影响 exit 0，`--strict` 时 WARN 也退出 1。

## 8. 当前仓库支持内容总清单（初始清单）

实现后将建立 `docs/environment-inventory.md` 作为长期维护的总清单，至少包含：
工具/组件、分类、安装来源、检测方式、镜像源、适用环境（Ubuntu/WSL/桌面）、
是否默认安装、备注。初始范围如下：

### 8.1 系统基础与开发依赖（apt）

- 构建/网络基础：`build-essential`、`git`、`curl`、`wget`、`ca-certificates`、
  `gnupg`、`lsb-release`、`software-properties-common`、`unzip`、`zip`、`tar`、
  `xz-utils`、`file`、`procps`、`locales`、`pkg-config`
- 编译库：`libssl-dev`、`zlib1g-dev`、`libffi-dev`、`libreadline-dev`、
  `libsqlite3-dev`、`libbz2-dev`、`liblzma-dev`、`tk-dev`、`libncurses-dev`
- 基础 CLI：`jq`、`tmux`、`vim`（可选 `neovim`）、`htop`、`byobu`、
  `libnotify-bin`、`xclip`、`wl-clipboard`
- 包管理/代理基础：`aptitude`、`proxychains4`、`privoxy`
- Python/Java 系统包：`python3`、`python3-pip`、`python3-venv`、`python3-dev`、
  `openjdk-<auto>-jdk`

### 8.2 Shell / tmux / 配置部署

- 软链清单：`.setup`、`.bashrc`、`.bash_alias`、`.bash_func`、`.inputrc`、`.vimrc`、
  `.fzfrc`、`.gitconfig`、`.gitprompt`、`.tmux.conf`、`tmux.sh`、
  `.codex/{config.toml,auth.json,AGENTS.md,notify.py}`、
  `.config/{opencode,agent-tracker,systemd/user/agent-tracker-server.service,
  ghostty,lazygit,zsh,fish,ranger,fastfetch,yazi}`、`.config/starship.toml`、
  `.config/starship-tmux.toml`
- setup 管理的用户本地生成配置：`~/.config/setup/env.sh`、`~/.npmrc`、
  `~/.config/pip/pip.conf`、`~/.cargo/config.toml`（仓库提供模板，运行时不再改写仓库内
  跟踪文件；已有旧软链首次迁移时备份）
- tmux 状态栏可选组件：`byobu`、`rainbarf`；tmux right-status 模式与 `C-x` 键位保持
- 字体：`nerdfont/*`（Nerd Fonts，含 SauceCodePro 等）、`source-code-pro/*`；
  `nerdfont/install.sh`、`source-code-pro/install.sh`

### 8.3 语言开发环境

| 生态 | 组件/工具 | 安装来源 | 镜像 |
|---|---|---|---|
| Node.js | `nvm`、`node`（LTS）、`npm`、corepack（随 node） | nvm 安装脚本/git + 镜像 node 下载 | npm `npmmirror`；node `npmmirror` mirror |
| Rust | `rustup`、`rustc`、`cargo` | rsproxy rustup-init | crates `rsproxy-sparse`；rustup rsproxy |
| Rust CLI | `bat`、`eza`、`ripgrep`、`fd-find`、`du-dust`、`bottom`、`git-delta`、`watchexec-cli`、`hyperfine`、`starship`、`tealdeer`、`hexyl`、`zoxide`、`tree-sitter-cli`、`jaq`、`procs`、`just`、`yazi-build`（`yazi`/`ya`）、`cargo-edit`、`cargo-watch` | 优先 Linuxbrew（formula 存在项），brew 不可用或安装失败/子命令工具 fallback cargo install | crates rsproxy（cargo fallback 时） |
| Go | `go`（满足 agent-tracker `go 1.25.1`）、`gofmt` | Linuxbrew `brew install go`（回退 tarball） | `GOPROXY=https://goproxy.cn,direct` |
| Java | OpenJDK JDK（自动 21/17 可用版本，可配置） | apt | apt 镜像 |
| Python | `python3`、`pip3`、`venv`、`python3-dev` | apt | pip 清华源 |
| Homebrew | Linuxbrew（`/home/linuxbrew/.linuxbrew`） | 官方安装脚本 + 镜像环境 | brew/core/bottle/api/cask USTC |

### 8.4 CLI/桌面/Agent 组件

- CLI 包管理/工具（默认 `cli`/`tmux` 组；按 §6.6 provider 表）：`fzf`、`lazygit`、
  `yq`、`rainbarf`、`byobu`、`yazi`、`ranger`、`fastfetch`、`starship`、`zoxide`、
  `taplo` 等
- 可选组 `desktop`：`ghostty`（仅 Ubuntu 桌面；WSL 跳过）
- 可选组 `agent-cli`：`OpenCode`、`Codex` CLI、`ccusage`、
  `@dbalabka/notify-send-wsl`（WSL 通知）
- 可选组 `python-extras`：`uv`、`ipython`、`pudb`
- 可选组 `fonts-extra`：`source-code-pro` 额外字体
- Agent 配置/工具（默认配置部署）：`OpenCode` 配置/插件/notifier、`Codex`
  配置/MCP/notify.py、`agent-tracker`（Go 构建 + `agent-tracker-server.service`，
  WSL/非 systemd 降级）
- 网络代理链：`Clash Verge Rev`（GitHub Releases `.deb`，可选桌面自启动；
  profile URL 通过提示或 `secrets.env` 提供）、`proxychains4`
  （`/etc/proxychains4.conf` 指向 `127.0.0.1:7897`）、`privoxy`
  （`/etc/privoxy/config` 监听 `127.0.0.1:8118` 并 `forward / 127.0.0.1:7897`，
  服务 `privoxy.service`）；`.bash_func` 的 `mproxy` 与 `.gitconfig` 的 8118 代理
  依赖该链路
- 配置模板/本地文件：`provision/templates/secrets.env.example`（占位符）、
  `~/.config/setup/secrets.env`（600，本地私有数据，不入 git）、
  `~/.cache/setup/downloads/`（可选预下载缓存）
- 其他仓库辅助：`tmux/scripts`、`tmux/tmux-status`、`brew.sh`、`git_config.sh`、
  `MySublimeCommands.py`（手动使用）、`taplo.toml`

> 清单文档会区分“默认自动安装”“可选/按环境跳过”“仅配置引用，不自动安装”，
> 避免把配置引用但未安装的工具误报为已可用。

## 9. 验证与测试方案

1. **静态检查**：`bash -n` 检查所有脚本；`shellcheck`（若可用）。
2. **dry-run 测试**：在全新容器中 `--dry-run` 不产生任何文件/包变更（含
   `~/.local/state/setup/` 日志/报告）。
3. **幂等性测试**：Docker Ubuntu 18.04/20.04/22.04/24.04/26.04 容器（x86_64，必要时 arm64）：
   - 第一次 `./setup.sh` 完成安装，退出码 0，报告工具可用；
   - 第二次 `./setup.sh`：`INSTALLED/UPDATED/CONFIGURED` 计数为 0，不创建新备份、
     不修改镜像文件、不重启服务，退出码 0；
   - 对比第二次运行前后的环境状态（软链/配置/包/服务/命令版本）一致，允许
     `~/.local/state/setup/` 下的报告/日志更新；
   - `./setup.sh --update` 能更新已安装项并正确报告；
   - 另测 `--mirror official` / `keep`、`--only` 依赖展开、`--skip` 冲突报错、
     已有外部工具与低版本 Go 的 PATH 优先级。
4. **镜像与 aptitude 测试**：验证 apt（legacy 与 deb822）、pip、npm、cargo、rustup、
   brew、go 配置值；模拟 apt 镜像失败验证回滚；验证缺失包用 `aptitude install`、
   更新模式用 `aptitude safe-upgrade`（以及 `--apt-full-upgrade` 的 `full-upgrade`）。
5. **代理与手动步骤测试**：
   - `proxychains4.conf`、`privoxy/config` 幂等写入/备份/校验与回滚；
   - mock Clash 端口 7897 / privoxy 8118 验证链路检测；
   - 有/无 TTY、`secrets.env` 预置/缺失、`--non-interactive` 下 `NEEDS_USER_ACTION`
     行为与退出码 3；
   - 预下载缓存复用、代理未就绪时 `needs_proxy` 任务等待/重跑自动继续；
   - 报告中不泄漏 profile URL/token。
6. **环境矩阵测试**：WSL 检测路径（模拟/实机）、无 systemd 路径、非 root/无 sudo 路径、
   非 Ubuntu 拒绝路径、arm64 URL 选择。
7. **文档一致性**：新增工具必须在 `docs/environment-inventory.md` 与 manifest 同步；
   最终回复列出更新文档。

## 10. 实施阶段（审批后）

- **阶段 1**：拆分 `setup.sh` 为入口 + `provision/lib` 任务框架、平台检测、备份/日志/
  报告、dry-run、现有功能等价迁移（软链、字体、Rust 工具、fzf/lazygit、agent-tracker）。
- **阶段 2**：apt 基础包与 aptitude 包管理、镜像管理、`proxy` 组（Clash Verge Rev/
  proxychains4/privoxy、secrets 提示与 `NEEDS_USER_ACTION`）、Homebrew 国内镜像安装、
  Node/nvm、Rust/rustup、Go、Python、Java 工具链及检测/更新模式。
- **阶段 3**：工具清单 manifest 化、完整工具覆盖、WSL/Ubuntu 版本差异适配、
  systemd/非 systemd 降级、预下载缓存与下载回退、手动工具入口兼容。
- **阶段 4**：建立 `docs/environment-inventory.md` 总清单；更新 `docs/installation.md`、
  `docs/tools.md`、`docs/shell.md`、`docs/architecture.md`、`docs/troubleshooting.md`、
  `README.md`、`docs/README.md`；补测试脚本并在容器矩阵验证。

## 11. 审批确认结果（2026-12-23）

用户已确认以下策略：

1. **默认执行语义**：默认 ensure（已安装则跳过）；`--update` 显式升级；
2. **镜像默认组合**：apt USTC、pip TUNA、npm npmmirror、cargo/rustup rsproxy、
   Homebrew USTC、Go goproxy.cn；
3. **版本策略**：Java 自动优先 21 回退 17、Node 默认 LTS、Go 默认最新稳定并保证
   >=1.25.1；默认跟随最新/自动，不固定具体版本（可由环境变量覆盖）；
4. **Linuxbrew 位置**：默认官方 `/home/linuxbrew/.linuxbrew`（需 sudo），权限不允许
   时回退用户目录；
5. **Agent CLI/可选工具**：OpenCode、Codex、ccusage、WSL 通知包等列为可选组；所有
   工具与配置都建立分组/分类，支持 `--only`/`--skip` 指定；合理评估默认必需项与
   可选项（见 §6.6 分组表）；
6. **WSL 代理策略**：WSL 不安装 Linux 版 Clash Verge，使用 Windows 宿主机 Clash，
   由 WSL 内 privoxy/proxychains4 转发；`CLASH_HOST` 可预填/询问/自动探测；允许首次
   交互询问 `CLASH_PROFILE_URL`（仅 Ubuntu 桌面 Linux Clash Verge 使用）并保存到
   600 权限 secrets 文件；
7. **WSL 字体与 Ghostty**：WSL 自动复制字体到 Windows 字体目录（权限不足提示）；
   Ghostty 仅 Ubuntu 桌面安装，WSL 跳过。

### 11.1 已确认的实现默认

- **apt vs Linuxbrew**：通用 CLI 优先 Linuxbrew，系统基础/编译库/系统服务/Java/系统
  Python 用 apt；语言工具链优先 nvm/rustup/pip；cargo 仅用于 Rust 子命令/brew
  不可用 fallback；同一工具只由一个 provider 管理，避免重复/冲突（见 §6.6）；
- apt 安装与升级统一用 `aptitude`（引导安装 aptitude 自身时才用 apt-get）；
  `--update` 默认 `aptitude update` + `aptitude -y safe-upgrade`，全量风险升级另用
  `--apt-full-upgrade`（`aptitude -y full-upgrade`）；
- 运行时只写用户本地生成文件（`~/.config/setup/env.sh`、`~/.config/setup/secrets.env`、
  本地 npm/pip/cargo 配置），不修改仓库跟踪文件；相关 tracked shell 配置只加一次
  source hook；
- `--only` 自动展开传递依赖，`--no-deps` 可关闭；`--skip` 与必需依赖冲突时报错；
  可选分组默认不安装（`--only` 或 `--include-optional` 选择）；
- 已有工具若满足检查（版本/命令）就不重装、不删除；低版本时安装受管新版本并通过
  `env.sh` PATH 前置生效；
- `--dry-run` 不落盘任何文件；normal/update 的日志/报告写入
  `~/.local/state/setup/`（no-op 也只写该状态目录）；幂等测试排除该状态目录；
- 必需/可选任务分级与退出码按 §7.2（`NEEDS_USER_ACTION` 为 exit 3）；
- `--mirror official` 主动恢复官方源；`keep` 保留现状；`auto` 探测后选择；
- 代理链默认参考本机：Ubuntu 桌面 Clash Verge Rev mixed-port 7897 → privoxy 8118
  → proxychains4；WSL 使用 Windows 宿主机 Clash；私有 profile URL 通过交互输入或
  `~/.config/setup/secrets.env` 提供；需要 GUI/人工操作时跳过并提示，重跑后按真实
  状态自动继续。

---

方案已确认，下一步将产出实现计划（`docs/superpowers/plans/`）并开始编码。
