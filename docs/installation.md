# 安装与部署

## 1. 前置条件

- 支持系统：Ubuntu 22.04 / 24.04 / 26.04（含 WSL Ubuntu）；非 Ubuntu 默认 preflight
  返回 2，可用 `--allow-unsupported` 尽力执行；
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
  libnotify-bin、xclip/wl-clipboard、fontconfig、OpenJDK、系统 Python/pip/venv/dev；
  安装/升级统一使用 `aptitude`（仅 bootstrap 安装 aptitude 自身时用 apt-get）；更新模式
  默认 `aptitude update` + `aptitude -y safe-upgrade`；
- **Linuxbrew（通用 CLI 首选）**：`tmux`、`vim`/`neovim`、`jq`、`fzf`、`lazygit`、
  `yq`、`rainbarf`、`byobu`、`yazi`、`ranger`、`fastfetch`、`taplo`、Rust CLI 有 brew
  formula 的工具以及 `go` 等；Linuxbrew 默认安装 `/home/linuxbrew/.linuxbrew`
  （权限不允许回退 `~/.linuxbrew`）；
- **nvm**：Node.js/npm（Node LTS，节点下载/registry 使用 npmmirror；不使用 apt/brew node）；
- **rustup**：Rust（rsproxy；不使用 apt/brew rust）；Rust 子命令/无 brew fallback 才用 cargo；
- **release/.deb**：Clash Verge Rev（仅 Ubuntu 桌面）、Ghostty（仅 Ubuntu 桌面）；
- 同一工具只由一个 provider 管理；已有外部工具满足检测则跳过并报告实际 provider/path，
  不删除旧工具；低版本时通过 `env.sh` PATH 前置受管新版本。

### 2.4 镜像与代理

- 镜像：apt（默认 USTC）、pip（TUNA）、npm（npmmirror）、cargo（rsproxy-sparse）、
  rustup（rsproxy）、Homebrew（USTC）、Go（goproxy.cn）；`--mirror official/keep/auto`
  可切换/保留/探测（`keep` 只读取并报告当前配置，不写文件）；详见 [`environment-inventory.md`](./environment-inventory.md#3-镜像)；
- 代理链：`--only proxy` 或默认组配置 `proxychains4`/`privoxy`；
  - Ubuntu 桌面：安装 Clash Verge Rev（mixed-port 7897），私有订阅 URL 可通过交互或
    `secrets.env` 的 `CLASH_PROFILE_URL` 提供；需要 GUI 导入/激活订阅时标记
    `NEEDS_USER_ACTION`；
  - WSL：**不安装 Linux Clash Verge**，Clash 运行在 Windows 宿主；WSL 内只配置
    privoxy（8118）和 proxychains4 转发到 `CLASH_HOST:CLASH_MIXED_PORT`（默认 7897），
    需要 Windows 开启 allow-lan/防火墙；`CLASH_HOST` 可自动探测、secrets 预填或交互询问；
  - 配置文件：`/etc/proxychains4.conf`、`/etc/privoxy/config`（写入前备份，privoxy
    配置用 `privoxy --config-test` 以 `privoxy` 服务用户校验，避免普通用户无权写
    `/var/log/privoxy/logfile` 导致误判，失败回滚）；`.gitconfig`/`mproxy` 仍使用
    `127.0.0.1:8118`；
- 详见 [`environment-inventory.md`](./environment-inventory.md#4-代理链)。

### 2.5 私有数据与人工步骤

- 私有数据文件：`~/.config/setup/secrets.env`（600，默认模板
  `provision/templates/secrets.env.example`；支持 `CLASH_PROFILE_URL`、`CLASH_HOST`、
  `CLASH_MIXED_PORT`）；可选 TTY 隐藏输入提问；`--non-interactive` 禁止提问；
- 无法自动完成的步骤（Clash profile GUI 导入/激活、手动放置预下载 `.deb`、非 systemd
  启动 privoxy 等）标记 `NEEDS_USER_ACTION`，跳过依赖任务并提示；完成后再运行
  `./setup.sh`，脚本按真实端口/进程/文件状态自动继续，不需要手工写标记；
- 报告/日志不输出 URL/token 等敏感值。

### 2.6 报告与退出码

- 执行过程输出为彩色（TTY 自动启用；`--no-color` 可关闭）：`[INFO]` 青色、`[ OK ]`
  绿色、`[WARN]` 黄色、`[FAIL]` 红色，每行带当前累计耗时 `[HH:MM:SS]`；
- TTY 下使用固定底部状态区（3 行，滚动区域之外）：第一行实时进度条
  `[HH:MM:SS] [####----] 6/18 (33%)`，第二行当前任务 `Current: <id> [<group>] <desc>`，
  第三行最近日志/动作/正在执行的命令 `Last: ...`；命令输出和普通日志在上面滚动，不会冲乱进度条；
  状态栏每秒刷新累计耗时，并在任务/日志/命令事件时刷新任务与最近信息；终端过小或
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

- 用户目录被替换文件/软链：`bak_<YYYYmmddHHMMSS>/`（仓库根除非覆盖；
  `SETUP_BACKUP_DIR` 可覆盖）；
- 系统配置（apt 源、proxychains4/privoxy 等）：`~/.local/state/setup/backups/<timestamp>/`；
- 仅在确实需要替换/写入时才创建备份和临时文件；不变时不创建备份目录。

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
- 系统配置改动：从 `~/.local/state/setup/backups/<timestamp>/` 恢复；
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

- 仅支持 Ubuntu（22.04/24.04/26.04，含 WSL）；其他发行版需 `--allow-unsupported`；
- WSL 不安装 Linux 版 Clash Verge 和 Ghostty（Clash 在 Windows 宿主，Ghostty 仅桌面）；
- WSL 无 systemd 时 agent-tracker service/privoxy 服务需手动启动；
- 需要 GUI（Clash Verge 订阅导入/激活）或手动放置 deb 的步骤会等待用户操作后重跑；
- 非交互环境缺少 secrets 时相关任务为 `NEEDS_USER_ACTION`；
- 已知设计决定/限制见 [`provisioning-design-2026-12-23.md`](./provisioning-design-2026-12-23.md)；
- `tmux/.tmux.conf` 是遗留副本，不要使用。
