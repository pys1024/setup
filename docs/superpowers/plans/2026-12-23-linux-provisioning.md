# Linux 环境 Provisioning Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 将 `setup.sh` 重构为可重复执行、默认 ensure / `--update` 升级、支持 Ubuntu 22.04/24.04/26.04 与 WSL、覆盖镜像/代理链/语言工具链/CLI/服务的环境 provisioning 脚本，并输出结构化报告和维护总清单文档。

**Architecture:** `setup.sh` 仅做参数解析与调度；`provision/lib/` 提供平台检测、任务生命周期、包管理 provider、镜像、secrets/缓存、报告；`provision/tasks/` 按分组注册 `check/apply` 任务；`provision/manifests/` 声明工具与包；运行时只写用户本地生成文件与明确的系统配置文件（先备份、先比较、失败回滚）。

**Tech Stack:** Bash 4+（`set -euo pipefail`）、aptitude/apt、Linuxbrew、nvm、rustup、pip、curl；纯 bash 测试框架 + 可选 Docker 矩阵验证。

**Spec:** `docs/provisioning-design-2026-12-23.md`

## Global Constraints

- 只支持 Ubuntu（22.04/24.04/26.04，含 WSL）；非 Ubuntu 默认 preflight 失败（exit 2）；`--allow-unsupported` 才继续。
- 默认 `ensure` 模式：真实状态满足则跳过，不做安装/写入/重启/备份；`--update` 才升级受管项。
- apt 安装/升级统一使用 `aptitude`；仅在 bootstrap 安装 aptitude 自身时用 `apt-get`；`--update` 默认 `aptitude update` + `aptitude -y safe-upgrade`，`--apt-full-upgrade` 才 `aptitude -y full-upgrade`。
- provider 分工：通用 CLI 优先 Linuxbrew；系统基础/库/服务/OpenJDK/系统 Python 用 apt；Node 用 nvm；Rust 用 rustup；cargo 只做 Rust 子命令或无 brew fallback；同一工具不同时安装 apt/brew 两份。
- Linuxbrew 默认 `/home/linuxbrew/.linuxbrew`，权限不允许时回退用户目录。
- 运行时不得修改仓库跟踪文件（`setup.sh`、`.bashrc`、`.gitconfig`、`.tmux.conf` 等仅通过 git 修改）；机器配置写入 `~/.config/setup/env.sh`、`~/.config/setup/secrets.env`（600）、`~/.npmrc`、`~/.config/pip/pip.conf`、`~/.cargo/config.toml`；模板在 `provision/templates/`。
- 私有数据只来自 `--secrets-file` / `~/.config/setup/secrets.env` 或 TTY 隐藏输入；不进入日志、报告、命令行可见参数；TEMPLATE 不得含真实值。
- 需要 GUI/私有数据/用户安装 deb 等人工步骤时：状态 `NEEDS_USER_ACTION`，跳过依赖任务，提示后返回；重跑根据真实状态（文件/端口/进程）自动继续；必需任务 pending 时退出码 3。
- 退出码：0 成功/允许跳过；1 有 required FAILED；2 preflight/环境不支持；3 required NEEDS_USER_ACTION；optional 失败记 WARN（`--strict` 时退出 1）。
- `--dry-run` 不写任何文件（含日志/报告/备份）；normal/update 的日志/报告写入 `~/.local/state/setup/`；no-op 只允许写该状态目录。
- WSL：不安装 Linux 版 Clash Verge 和 Ghostty；字体同时复制到 `/mnt/c/Windows/Fonts`（权限不足提示）；Clash 在 Windows 宿主机，WSL 内只配置 proxychains4/privoxy 转发。
- 不修改 `.gitconfig` 的 `127.0.0.1:8118` 代理与 `.bash_func` 的 mproxy 默认值。
- 不自动 git commit，除非用户明确要求。

## Review Focus

1. **干净机器 + 不可用 8118 代理**：`.gitconfig` 含 8118 但 privoxy 未启动时，安装/下载步骤不能挂死；应支持缓存/直连回退，并在依赖代理时标记 `NEEDS_USER_ACTION`；测试用 mock 代理拒绝连接。
2. **已存在的外部 provider 工具**：如系统已有 apt 安装的 `jq`/`tmux` 或低版本 Go，ensure 不得重复装 brew 或卸载旧工具；应跳过并在报告标注 provider/path，低版本通过 env PATH 前置受管版本；测试 mock `dpkg-query`/`brew list`/`command -v`。
3. **dry-run 与 no-op 无副作用**：`--dry-run` 不产生任何文件；第二次 ensure 不改动仓库文件、配置、包、服务、备份；测试对比 HOME/仓库快照（排除 `~/.local/state/setup/`）。
4. **WSL + 无 systemd + Windows 代理不可达**：必须跳过 Clash Verge/Ghostty、配置 `/etc/proxychains4.conf` 与 `/etc/privoxy/config` 指向 `CLASH_HOST:7897`、systemd 缺失时提示手动启动、返回 `NEEDS_USER_ACTION`/exit 3 而非失败或挂起；测试 mock WSL/无 systemd/端口关闭。
5. **secrets 特殊字符与脱敏**：`CLASH_PROFILE_URL` 含 `?a=1&b=$x` 或引号时不能被 eval 破坏；日志/报告不得出现 URL/token；测试 secrets 读写与日志/JSON 输出。
6. **系统配置回滚**：apt 源或 privoxy 配置校验失败时恢复备份并报 FAILED；测试 mock `aptitude`/`privoxy --config-test` 失败。

---

### Task 1: 测试框架、CLI 解析与平台检测

**Files:**
- Create: `tests/provision/lib.sh`, `tests/provision/run.sh`, `tests/provision/test_cli.sh`, `tests/provision/test_platform.sh`
- Create: `provision/lib/common.sh`, `provision/lib/platform.sh`, `provision/lib/task.sh`, `provision/lib/report.sh`
- Modify: `setup.sh`

**Interfaces:**
- `setup_log_{info,warn,error,success} <msg>` 写 stdout/stderr，并在 `SETUP_LOG_FILE` 存在时追加（敏感值由调用方负责不传）。
- `platform_detect` 设置：`OS_ID`、`OS_VERSION_ID`、`OS_CODENAME`、`IS_WSL`、`ARCH`、`IS_DESKTOP`、`HAS_SYSTEMD_USER`、`HAS_SYSTEMD_SYSTEM`、`IS_ROOT`、`HAS_SUDO`。
- `platform_require_supported`：非 Ubuntu 或未知版本返回 2（`--allow-unsupported` 时 warning 并返回 0）。
- `task_register <id> <group> <required:0|1> <deps_csv> <description>`，维护 `TASK_IDS` 及关联数组元数据。
- `report_record <id> <group> <status> <required> <detail>`；`report_print`；`report_json_write <path>`；`report_exit_code`。
- CLI 解析产出全局：`SETUP_MODE=ensure|update`、`SETUP_DRY_RUN=0|1`、`SETUP_ONLY`、`SETUP_SKIP`、`SETUP_NO_DEPS`、`SETUP_INCLUDE_OPTIONAL`、`SETUP_MIRROR=cn|official|keep|auto`、`SETUP_STRICT`、`SETUP_NON_INTERACTIVE`、`SETUP_SECRETS_FILE`、`SETUP_REPORT_JSON`、`SETUP_APT_FULL_UPGRADE`、`SETUP_ALLOW_UNSUPPORTED`、`SETUP_LIST_GROUPS`、`SETUP_LIST_TOOLS`。

- [ ] Step 1: 创建 `tests/provision/lib.sh`（`test_tmp_home`、`assert_eq`、`assert_contains`、`assert_status`、`mock_cmd` 在临时 `PATH` 放 stub）和 `run.sh`（发现并运行 `test_*.sh`，汇总失败退出非 0）。
- [ ] Step 2: 写 `test_cli.sh`：`./setup.sh --help` 输出包含 `--update`/`--dry-run`/`--only`/`--skip`/`--mirror`/`--non-interactive`；未知参数 exit 2；默认 `SETUP_MODE=ensure`；`--update` 为 update；legacy `lazygit`/`fzf`/`ghostty` 被接受并设置 `SETUP_ONLY=tool:<name>`；`--dry-run --report-json /tmp/x` 参数错误。
- [ ] Step 3: 写 `test_platform.sh`：mock `/etc/os-release` 路径参数/环境 `SETUP_OS_RELEASE_FILE`（默认 `/etc/os-release`）分别测试 22.04/24.04/26.04、非 Ubuntu、WSL 检测（`SETUP_PROC_VERSION_FILE` 可 mock）、x86_64/aarch64、无 systemd。
- [ ] Step 4: 实现 `common.sh` 日志/颜色/路径初始化（`SETUP_STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/setup"`、`SETUP_CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/setup"`、`SETUP_CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/setup"`、`SETUP_BACKUP_DIR`）与 `platform.sh`；`report.sh` 用纯 bash 写 JSON 转义（无 python3 依赖）。
- [ ] Step 5: 重写 `setup.sh` 为薄入口：解析参数、`source provision/lib/*.sh`、preflight 输出；保留 legacy 位置参数。
- [ ] Step 6: 运行 `bash tests/provision/run.sh` 与 `bash -n setup.sh provision/lib/*.sh`；预期全部通过。

### Task 2: 任务生命周期、分组过滤、secrets 与下载缓存

**Files:**
- Modify: `provision/lib/task.sh`, `provision/lib/report.sh`, `provision/lib/common.sh`
- Create: `provision/templates/secrets.env.example`
- Create: `tests/provision/test_task_runner.sh`, `tests/provision/test_secrets.sh`, `tests/provision/test_report.sh`

**Interfaces:**
- `task_<id>_check` 返回：0 OK、1 MISSING、2 UNSUPPORTED、3 NEEDS_USER_ACTION、4 UPDATE_AVAILABLE；可选 `task_<id>_verify` 返回 0/非 0。
- `task_run_selected`：展开 `--only` 传递依赖（`no_deps` 时跳过），`--skip` 与依赖冲突返回 preflight 错误（exit 2）；默认跳过非 `default` 分组除非 `--only`/`--include-optional`；dry-run 只调用 check/plan；每个任务记录 status；apply 后运行 verify（若定义）或再次 check 必须返回 0。
- `write_if_changed <dest> <mode> <stdin-content>`：stdin 读取新内容，`cmp -s` 相同返回 1 且不创建备份/临时文件；不同则备份已有文件（`backup_path`）并原子写入，返回 0。
- `ensure_managed_block <file> <name> <snippet_file> [root:0|1]`：用 `# >>> setup:<name> >>>` / `# <<< setup:<name> <<<` 标记替换受管块；相同不变；写前备份；失败返回非 0。
- `secrets_get <key>` / `secrets_set <key> <value>` / `ensure_secret <key> <prompt> [default]`：解析 `KEY=VALUE` 不做 `eval`；secrets 文件权限强制 0600；`ensure_secret` 输出值并返回 0，无值且非交互/TTY 不可用返回 1。
- `download_cached <url> <filename> [sha256]`：优先 `${SETUP_CACHE_DIR}/downloads/<filename>`；校验非空/可选 sha256；下载使用 `curl -fL --connect-timeout 10 --max-time 300`；允许环境变量 `SETUP_USE_PROXY=1` 时带 `http_proxy/https_proxy=http://127.0.0.1:8118`；失败返回非 0。
- 报告输出：`report_print` 输出概要/任务表/工具表（若注册）/待人工操作/警告失败；`report_json_write` 输出稳定 JSON（`schema_version=1`、`status_counts`、`tasks`、`pending_actions`、`dry_run`、`mode`）。

- [ ] Step 1: 写 `test_task_runner.sh`：构造 mock 任务（OK/MISSING/UNSUPPORTED/USER_ACTION/UPDATE），断言 ensure 跳过 OK 任务不调用 apply、missing 调用 apply 并 verify、update 模式调用 UPDATE_AVAILABLE 的 apply、`--only node` 自动包含依赖 `brew`/`system`、`--skip system` 与依赖冲突报错、`--no-deps` 缺依赖标记 `SKIPPED_DEP_MISSING`、optional 分组默认不运行。
- [ ] Step 2: 写 `test_secrets.sh`：secrets 文件含 `CLASH_PROFILE_URL="https://example.test/sub?a=1&b=\$x'q"` 时 `secrets_get` 原样返回；`secrets_set` 创建 600 文件且保留其他键；非交互 `ensure_secret` 返回缺失；日志/报告不包含该值。
- [ ] Step 3: 写 `test_report.sh`：状态计数正确；无 Python3 时 JSON 合法（用 `python3 -m json.tool` 仅在测试环境校验）；退出码映射 0/1/2/3；`--strict` 使 WARN→1；dry-run 不调用 `report_json_write` 写文件。
- [ ] Step 4: 实现 task runner、依赖展开、report、secrets/download helpers 与模板 `secrets.env.example`（仅占位符 `CLASH_PROFILE_URL=...`、`CLASH_HOST=...`）。
- [ ] Step 5: 运行 `tests/provision/run.sh`，全部通过。

### Task 3: 系统基础包与 aptitude 管理

**Files:**
- Create: `provision/lib/pkg.sh`, `provision/manifests/apt-packages.tsv`, `provision/tasks/10-system.sh`
- Create: `tests/provision/test_apt.sh`
- Modify: `provision/lib/platform.sh` (若需要 architecture/package detection)

**Interfaces:**
- manifest `apt-packages.tsv` 列：`package<TAB>group<TAB>required<TAB>condition<TAB>note`；`condition` 可为空、`ubuntu>=22.04`、`desktop`、`non-wsl` 等简单条件（由 `manifest_condition_ok` 解析）。
- `aptitude_bootstrap`：若 `command -v aptitude` 缺失，`run_root apt-get update` + `run_root apt-get install -y aptitude`；否则 no-op。
- `aptitude_install_missing <pkg...>`：用 `dpkg-query -W -f='${Status}'` 检测已安装；空列表返回 0；否则 `run_root aptitude -y install <missing...>`（`DEBIAN_FRONTEND=noninteractive`），`--dry-run` 不执行；返回 0 成功、非 0 失败。
- `aptitude_upgrade <safe|full>`：`run_root aptitude update` + `run_root aptitude -y safe-upgrade` 或 `full-upgrade`；记录前/后包变更摘要（通过 `aptitude` 输出或 `dpkg-query` 差异）。
- 任务 `system`：check → 所有条件适用包是否都已安装且 aptitude 存在；缺失返回 1；apply 安装缺失并 bootstrap；update 模式执行 safe/full upgrade；verify 检查所有必需包已安装。
- 默认包清单至少包括：`build-essential libssl-dev zlib1g-dev libffi-dev libreadline-dev libsqlite3-dev libbz2-dev liblzma-dev tk-dev libncursesw5-dev git curl wget ca-certificates gnupg lsb-release software-properties-common unzip zip tar xz-utils file procps locales pkg-config fontconfig aptitude proxychains4 privoxy libnotify-bin xclip wl-clipboard python3 python3-pip python3-venv python3-dev`，Java 包由 java 任务动态选择（`condition` 排除静态包名）。

- [ ] Step 1: 写 `test_apt.sh`（全部 mock PATH，无真实安装）：缺少 aptitude 时 bootstrap 调用一次 `apt-get install -y aptitude`；已装 aptitude + 缺失包时只传缺失包给 `aptitude -y install`；全部已装时 ensure 不调用 aptitude/apt-get；update 模式调用 `aptitude update` + `safe-upgrade`；`--apt-full-upgrade` 调 `full-upgrade`；mock 失败返回 FAILED 且后续任务继续（runner 集成测试）。
- [ ] Step 2: 创建 `apt-packages.tsv` 与 `pkg.sh`、`10-system.sh` 注册 `system` 任务（group=`system`，required=1，deps=`preflight`，default=1）。
- [ ] Step 3: 在 `setup.sh` 加载 tasks，验证 `--only system --dry-run` 列出缺失包不执行。
- [ ] Step 4: 运行 `tests/provision/run.sh`，全部通过。

### Task 4: 镜像源管理（apt/pip/npm/cargo/rustup/brew/go）与本地 env

**Files:**
- Create: `provision/lib/mirror.sh`, `provision/tasks/20-mirrors.sh`
- Create: `provision/templates/cargo-config.toml`, `provision/templates/pip.conf`
- Create: `tests/provision/test_mirror.sh`
- Modify: `provision/lib/common.sh`（`write_if_changed` 支持 root 文件）

**Interfaces:**
- `mirror_policy` 由 `SETUP_MIRROR` 决定：`cn` / `official` / `keep` / `auto`；`auto` 用 `mirror_probe` 探测 USTC/TUNA endpoint 超时 3s 选择 cn 或 official。
- `mirror_apt_apply`：支持 `/etc/apt/sources.list` 与 `/etc/apt/sources.list.d/ubuntu.sources`（deb822），只替换 Ubuntu 官方 host（archive/security/ports），保留第三方源；port 映射到 `ubuntu` 或 `ubuntu-ports`；`official` 恢复 `archive.ubuntu.com`/`security.ubuntu.com`；改后校验（有 aptitude 用 `aptitude update`，否则 `apt-get update`），失败恢复备份并返回非 0；内容相同返回 unchanged 不备份。
- `mirror_pip_apply`：从模板生成 `~/.config/pip/pip.conf`（`cn` 用清华，`official` 移除受管文件或写官方默认——实现选删除 setup 管理的本地文件恢复默认）；保留未知键；无变化跳过。
- `mirror_npm_apply`：`~/.npmrc` 只维护 `registry=` 行，保留 token/allow-scripts 等；`cn` 写 `https://registry.npmmirror.com`，`official` 写 `https://registry.npmjs.org/`；文件权限保持/600。
- `mirror_cargo_apply`：从模板生成 `~/.cargo/config.toml`（cn=rsproxy-sparse，official=不替换 crates-io）；已有旧软链备份迁移；无变化跳过。
- `mirror_env_apply`：写 `~/.config/setup/env.sh`（managed 块或完整生成，0600/0644 可读），包含 PATH 前置顺序（`$HOME/.local/bin`、`$HOME/.cargo/bin`、`$HOME/go/bin`、`$HOME/.local/go/bin`、`/home/linuxbrew/.linuxbrew/bin`、`$HOME/.linuxbrew/bin`、`$HOME/.nvm/versions/node/*/bin` 由 nvm source 处理）、`RUSTUP_DIST_SERVER=https://rsproxy.cn`、`RUSTUP_UPDATE_ROOT=https://rsproxy.cn/rustup`、`HOMEBREW_*` USTC 或 official 值、`GOPROXY=https://goproxy.cn,direct` 或 official；不覆盖用户 secrets。
- 任务 `mirrors`：group=`mirrors`，required=1，deps=`preflight,system,dotfiles,shell`? （实际执行顺序在任务脚本排序；依赖声明 `system` 可选，因为仅有 apt 文件需要 root；manifest deps 设为 `system` 以保证 sudo 与 aptitude 可用，允许 `--no-deps` 时检测跳过）。组件逐一 record 状态（可记录在任务 detail，或子任务 `mirrors:apt` 等分别 register；实现选择：注册 `mirrors` 单任务，detail 列出各组件 changed/unchanged；但报告需镜像状态表：由 `mirror_report_json`/`report_set_mirror_status` 提供 `apt/pip/npm/cargo/rustup/brew/go` 当前值）。
- `report_set_mirror <component> <value> <compliant:0|1>` 记录报告镜像状态。

- [ ] Step 1: 写 `test_mirror.sh`：mock root/sudo、apt 源临时目录（通过环境覆盖 `SETUP_APT_SOURCES_DIR`/`SETUP_APT_SOURCES_LIST` 便于测试）；验证 legacy 与 deb822 cn→ustc、official 恢复、第三方源保留、二次运行 unchanged 且不备份、apt update 失败回滚；验证 npm `.npmrc` 合并保留 `allow-scripts`、pip/cargo 本地文件生成、`env.sh` 内容与幂等；验证 `--mirror keep` 不写任何镜像文件。
- [ ] Step 2: 实现 `mirror.sh`、模板与 `20-mirrors.sh`；镜像状态写入报告。
- [ ] Step 3: 运行 `tests/provision/run.sh`，全部通过。

### Task 5: 代理链（Clash Verge Rev / proxychains4 / privoxy）与人工等待

**Files:**
- Create: `provision/tasks/25-proxy.sh`
- Create: `provision/templates/proxychains4.conf`, `provision/templates/privoxy-config.snippet`
- Create: `tests/provision/test_proxy.sh`
- Modify: `provision/lib/common.sh`（`port_tcp_open`、`run_root` 写系统文件）

**Interfaces:**
- `proxy_detect_state`：检测 `CLASH_HOST`/`CLASH_MIXED_PORT`（默认从 secrets/env，回退 `127.0.0.1`/`7897`；WSL 未设置时尝试候选 Windows 宿主地址）；输出/设置 `PROXY_CLASH_HOST`、`PROXY_CLASH_PORT`、`PROXY_CLASH_READY`（`port_tcp_open "$host" "$port"`）、`PROXY_PRIVOXY_READY`、`PROXY_PROFILE_CONFIGURED`。
- `proxychains_apply <host> <port>`：确保 `/etc/proxychains4.conf` 受管块包含 `strict_chain`、`proxy_dns`、`remote_dns_subnet 224`、`tcp_read_time_out 15000`、`tcp_connect_time_out 8000`、`[ProxyList] http <host> <port>`；保留非受管行；相同不变；写前备份。
- `privoxy_apply <host> <port>`：确保 `/etc/privoxy/config` 受管块/行包含 `listen-address 127.0.0.1:8118`、`listen-address [::1]:8118`、`forward / <host> <port>`；写后 `privoxy --config-test /etc/privoxy/config` 校验失败回滚；服务管理：systemd 可用 `systemctl enable --now privoxy`（有变更才 restart），否则尝试 `service privoxy start`，失败返回 `NEEDS_USER_ACTION` 并提示命令。
- Clash Verge 任务：
  - 非 WSL 桌面：`command -v clash-verge`/`dpkg-query -W clash-verge` 已装且满足版本则 OK；缺失则从 GitHub releases 下载 `.deb`（先 `download_cached`；URL 根据 `CLASH_VERGE_VERSION` 或 latest API；架构 amd64/arm64；`run_root apt-get install -y <deb>` 或 `dpkg -i` + `aptitude -f install` 修复依赖；失败 `NEEDS_USER_ACTION` 并提示手动下载放置 `~/.cache/setup/downloads/clash-verge_<arch>.deb`）。桌面创建 `~/.config/autostart/Clash Verge.desktop`（内容参考本机，幂等）；profile URL：已有端口 7897 监听则 OK；缺失则 `ensure_secret CLASH_PROFILE_URL`，拿到 URL 后若无安全非命令行导入方式则标记 `NEEDS_USER_ACTION`（说明在 Clash Verge GUI 导入并激活订阅；给出 secrets 文件位置但不打印 URL）；若 URL 缺失且交互不可用同样 `NEEDS_USER_ACTION`；不打印 URL。
  - WSL：不安装 Clash Verge，检测到 WSL 时 `clash-verge` 子任务返回 2（SKIPPED_UNSUPPORTED，Detail 说明使用 Windows 宿主机代理）；仍执行 proxychains/privoxy 配置指向 `CLASH_HOST:7897`；若端口不可达 → 整个 proxy 组 `NEEDS_USER_ACTION`（exit 3）并提示检查 Windows Clash、allow-lan/防火墙、填写 `CLASH_HOST`；端口可达则继续并 report ready。
  - 任务 `proxy`：group=`proxy`，required=1，deps=`system,dotfiles,shell`，default=1；记录子状态；`--skip proxy` 允许跳过；若 `--only proxy` 自动包含 system/dotfiles/shell；不把 profile URL 写入日志/报告。
- 报告：更新 `report_set_proxy_status`（或 detail 字段）输出 Clash/privoxy/proxychains/mproxy/git 代理状态。

- [ ] Step 1: 写 `test_proxy.sh`：mock `run_root` 指向临时目录（支持 `SETUP_ETC_DIR` 测试环境变量），验证 proxychains/privoxy 配置首次写入、二次 unchanged、保留非受管行、privoxy 测试失败回滚；mock WSL（`IS_WSL=1`）断言不调用 Clash 下载/安装且 `proxychains/privoxy` 仍配置；mock 端口不可达断言 `NEEDS_USER_ACTION` 且没有错误标记；mock secrets 含 profile URL 断言日志/报告无明文 URL；模拟缓存中已有 `.deb` 时非 WSL 路径不调用 curl。
- [ ] Step 2: 实现 `25-proxy.sh`、模板、报告字段；`port_tcp_open` 用 bash `/dev/tcp` + `timeout`（不可用工具时安全返回 1）。
- [ ] Step 3: 运行 `tests/provision/run.sh`，全部通过。

### Task 6: Dotfiles、shell 集成、字体与 tmux

**Files:**
- Create: `provision/tasks/30-dotfiles.sh`, `provision/tasks/40-shell.sh`, `provision/tasks/50-tmux.sh`, `provision/tasks/60-fonts.sh`
- Create: `tests/provision/test_dotfiles.sh`, `tests/provision/test_fonts.sh`
- Modify: tracked `.bashrc`（及可选 zsh/fish 入口）加入 `source_if_exists ~/.config/setup/env.sh`（实现时仅此一次仓库修改）
- Modify: `nerdfont/install.sh`（幂等/支持 WSL Windows 字体复制调用或由任务调用）

**Interfaces:**
- 软链清单从现有 `setup.sh` 迁移：`.setup`、`.bashrc`、`.bash_alias`、`.bash_func`、`.inputrc`、`.vimrc`、`.fzfrc`、`.gitconfig`、`.gitprompt`、`.tmux.conf`、`tmux.sh`、`.codex/{config.toml,auth.json,AGENTS.md,notify.py}`、`.config/{opencode,agent-tracker,systemd/user/agent-tracker-server.service,ghostty,lazygit,zsh,fish,ranger,neofetch,yazi}`、`.config/starship.toml`、`.config/starship-tmux.toml`；不再软链 `.npmrc`、`.cargo/config.toml`、`.config/pip`（迁移旧软链：备份链接，若目标不存在可复制到本地模板生成路径，之后由 mirrors 生成）。
- `symlink_ensure <repo_rel> <home_rel>`：已指向正确目标跳过；不同则备份已有目标到本次 `bak_<timestamp>/` 再 `ln -s`；dry-run 不执行；返回 changed。
- 任务 `dotfiles`（group=dotfiles, required=1, deps=`preflight`）；任务 `shell`（deps=`dotfiles`）检查/加载 env hook 是否存在（若不存在返回更新？实现上 `.bashrc` tracked 已含 hook，任务 check 验证 `source_if_exists ~/.config/setup/env.sh` 存在；缺失时 FAILED 提示仓库需含 hook），并确保 `~/.config/setup/env.sh` 至少存在（由 mirrors 生成；空则创建空片段 0644？避免与 mirrors 冲突：mirrors 负责内容，shell 只在缺失时创建空文件并可写）。任务 `tmux` 验证 tmux 命令/配置软链/脚本可执行；`--update` 不重写配置。
- `fonts`（group=fonts, required=1, deps=`system`）：调用 `nerdfont/install.sh`（幂等比较/复制，不重复 `fc-cache` 若无变化）；WSL 下 `IS_WSL=1` 时同时复制 `nerdfont/*.{ttf,otf}` 到 `/mnt/c/Windows/Fonts`（允许 `SETUP_WINDOWS_FONTS_DIR` 覆盖测试；目录不可写返回 `NEEDS_USER_ACTION`/WARN 提示手动复制，不失败）；`fonts-extra` optional 任务调用 `source-code-pro/install.sh`（同样 WSL 复制）。
- 旧 `manual_tool` 位置参数由入口映射到 `--only tool:<name>`，由各工具任务处理或已存在时直接 report。

- [ ] Step 1: 写 `test_dotfiles.sh`：mock HOME/临时仓库；已有正确软链不变且不创建 bak；不同软链/普通文件备份后替换；旧 `.npmrc`/`.cargo/config.toml`/`.config/pip` 软链迁移后不再指向仓库；dry-run 不产生任何改动；`.bashrc` 含 `~/.config/setup/env.sh` source 行。
- [ ] Step 2: 写 `test_fonts.sh`：mock `fc-cache`；字体已存在不重复复制/fc-cache；新增字体只复制差异；WSL 下 mock `/mnt/c/Windows/Fonts` 路径（通过 `SETUP_WINDOWS_FONTS_DIR`）复制缺失字体；不可写目录返回 pending/warn 且不失败。
- [ ] Step 3: 实现任务脚本与 tracked `.bashrc` hook；保留现有 tmux 键位与配置不变。
- [ ] Step 4: 运行 `tests/provision/run.sh`，全部通过。

### Task 7: Linuxbrew 与 CLI 工具（provider 分工、避免重复）

**Files:**
- Create: `provision/tasks/70-brew.sh`, `provision/tasks/90-tools.sh`
- Create: `provision/manifests/brew-packages.tsv`, `provision/manifests/tools.tsv`, `provision/manifests/cargo-tools.tsv`
- Create: `tests/provision/test_brew_tools.sh`
- Modify: `provision/lib/pkg.sh`（brew/cargo/provider 检测辅助）

**Interfaces:**
- `brew_ensure_installed`：检测 `command -v brew` 或 `/home/linuxbrew/.linuxbrew/bin/brew`；已装确保 shellenv（env.sh）并跳过；缺失执行官方 installer（`NONINTERACTIVE=1`、`HOMEBREW_*` 镜像 env、`--prefix` 默认 `/home/linuxbrew/.linuxbrew`；权限失败回退 `$HOME/.linuxbrew`）；`--update` 执行 `brew update && brew upgrade`（受管包清单传入 `brew upgrade <formulas>`，不升级无关包）。
- `provider_detect <tool>`：返回 `brew|apt|cargo|nvm|rustup|none`、路径、版本；优先检查 manifest 的 provider 顺序；不因 apt 已装而再装 brew；报告中记录 provider。
- `brew_install_missing <formula...>`：用 `brew list --formula` 检测；空跳过；否则 `HOMEBREW_NO_AUTO_UPDATE=1 brew install <missing...>`；`--dry-run` 不执行；update 模式只升级受管且 `brew outdated --formula` 中的项。
- `tools.tsv` 列：`id<TAB>group<TAB>default(0|1)<TAB>required(0|1)<TAB>provider_prefs(comma)<TAB>selector<TAB>verify_cmd<TAB>wsl(ok|skip)<TAB>desktop(ok|skip)<TAB>note`；`brew-packages.tsv` 列 `formula<TAB>group<TAB>required<TAB>binary<TAB>note`；`cargo-tools.tsv` 列 `crate<TAB>binary<TAB>group<TAB>required<TAB>note`。
- 默认 `cli` 工具初版：`fzf lazygit jq yq rainbarf byobu yazi ranger neofetch starship zoxide taplo` + 现有 Rust CLI 工具（`bat eza ripgrep fd du-dust bottom git-delta watchexec hyperfine tealdeer hexyl tree-sitter-cli jaq procs just`，manifest 优先 `brew,cargo`）；`cargo-edit cargo-watch` 用 cargo；`tmux/vim/neovim/htop` 放 brew/system manifest 去重（`tmux`/`vim`/`neovim`/`htop` 由 brew 安装，`byobu/rainbarf` 由 brew；若 brew 无 formula fallback apt? manifest 显式 `brew,apt` 仅当 apt 有可靠包；测试覆盖 fallback）。
- 任务 `brew`（group=brew, required=1, deps=`system,mirrors`）、`cli`（group=cli, required=1, deps=`brew,dotfiles,shell`）；optional 工具由对应 optional 任务/分组处理（Task 9）。
- `--only cli` 自动依赖 `brew/system/mirrors/dotfiles/shell`；`--only desktop` 等由 Task 9。

- [ ] Step 1: 写 `test_brew_tools.sh`：mock `brew`/`dpkg-query`/`cargo`：已存在 apt `jq` 时 `provider=apt` 且不调用 `brew install jq`；brew 缺失时安装 env 包含镜像变量；已安装 brew 工具 ensure 不重复；update 模式只 `brew upgrade` 受管 outdated；brew 不可用 fallback cargo；manifest 中同一工具不会同时有 apt+brew 默认安装调用；`--only cli` 依赖展开。
- [ ] Step 2: 实现 `70-brew.sh`、`90-tools.sh`、manifests、`pkg.sh` 辅助；`tools.tsv` 同时驱动报告工具表。
- [ ] Step 3: 运行 `tests/provision/run.sh`，全部通过。

### Task 8: 语言工具链（Node/Rust/Go/Python/Java）

**Files:**
- Create: `provision/tasks/80-node.sh`, `provision/tasks/81-rust.sh`, `provision/tasks/82-go.sh`, `provision/tasks/83-python.sh`, `provision/tasks/84-java.sh`
- Create: `tests/provision/test_languages.sh`
- Modify: `provision/manifests/tools.tsv`（登记语言工具）、`.config/setup/env` 生成模板（如需要）

**Interfaces:**
- Node 任务 `node`（deps=`system,mirrors,shell`）：检查 `~/.nvm/nvm.sh` 与 node/npm；缺失 nvm 时从其安装脚本/仓库安装（`NVM_DIR=$HOME/.nvm`，node 下载设置 `NVM_NODEJS_ORG_MIRROR=https://npmmirror.com/mirrors/node/`）；缺失 node 时 `source ~/.nvm/nvm.sh; nvm install --lts; nvm alias default 'lts/*'`；已有可用 node ensure 跳过不切换；`--update` 执行 `nvm install --lts` 更新 default；verify `node --version && npm --version`；不调用 apt/brew 安装 node。
- Rust 任务 `rust`: 检查 `~/.cargo/bin/{rustup,rustc,cargo}`；缺失用 rsproxy `rustup-init.sh`（环境 `RUSTUP_DIST_SERVER/UPDATE_ROOT`）；`--update` 执行 `rustup update stable`；verify `rustc --version && cargo --version`；rust CLI 工具安装由 `cli`（brew/cargo manifest）管理，不在此重复安装。
- Go 任务 `go`: 检查 `go version` 满足 `>=1.25.1`（`SETUP_MIN_GO_VERSION`）；满足即跳过（记录 provider/path）；缺失/低版本优先 `brew install go`（若 brew 可用），否则回退官方 tarball（`SETUP_GO_VERSION` 或 latest，checksum 校验，安装 `$HOME/.local/go`，通过 env.sh PATH 前置）；`--update` 更新 Go（brew upgrade go 或 tarball 版本比较）；`go env -w GOPROXY=...` 仅当值不同；verify version/PATH。
- Python 任务 `python`: system apt packages 已由 system 安装；check `python3/pip3/venv` 可用 + pip 镜像配置由 mirrors 管理；不改系统 pip 包；可选 `python-extras` 任务由 Task 9 实现。
- Java 任务 `java`: 自动选择可用 JDK 包（候选 `openjdk-21-jdk`、`openjdk-17-jdk`，Ubuntu 26.04 可扩展候选；通过 `apt-cache show` 检测存在），已安装任一候选且 `java/javac` 可用 ensure 跳过并报告；缺失则 `aptitude -y install <selected>`；`--update` 通过 `aptitude safe-upgrade`（system update 已处理）或仅报告；verify `java -version`/`javac -version`；不更改默认替代方案如果已有。

- [ ] Step 1: 写 `test_languages.sh`（全部 mock `nvm`/`rustup`/`cargo`/`go`/`apt-cache`/`java`/`javac`）：各工具已满足时 ensure 无安装调用；缺失时走对应 provider/mirror env；Go 低版本触发安装并通过 env PATH 前置；Go 满足版本跳过；Node 已存在不切换；Java 自动回退候选；`--update` 调用对应更新命令；verify 失败标记 FAILED。
- [ ] Step 2: 实现 5 个任务脚本及所需 helpers；确保 `--only node` 依赖展开到 `system,mirrors,shell`。
- [ ] Step 3: 运行 `tests/provision/run.sh`，全部通过。

### Task 9: agent-tracker、可选分组与遗留手动入口

**Files:**
- Create: `provision/tasks/95-agent-tracker.sh`, `provision/tasks/99-services.sh`, optional tasks inside `provision/tasks/91-optional.sh`（或按分组拆文件）
- Create: `tests/provision/test_agent_optional.sh`
- Modify: `provision/manifests/tools.tsv`（可选组登记）、`setup.sh` 兼容入口

**Interfaces:**
- `agent-tracker`（group=agent-tracker, required=1, deps=`go,system`）：检查 `.config/agent-tracker/bin/{tracker-server,tracker-client,tracker-mcp,agent}` 存在且不旧于源码（`find ... -newer`/最新 mtime 比较）；缺失/过期/update 执行 `(cd .config/agent-tracker && ./install.sh)`；verify 二进制存在；不改 vendored 代码。
- `services`（group=services, required=0? 核心任务但 SE 环境不支持时 skip；设定 required=0，失败记 WARN，系统支持时 failures? 设计：required=1 但无 systemd 返回 2 SKIPPED_UNSUPPORTED；有 systemd 但 enable 失败 FAILED；WSL 无 systemd 返回 2）：检测 `HAS_SYSTEMD_USER`；可用时 `systemctl --user daemon-reload`（仅 unit 变化/缺失时）与 `enable --now agent-tracker-server.service`（已 enabled+active 跳过；更新后 restart 若二进制变化）；不可用返回 2 并提示手动 `~/.config/agent-tracker/bin/tracker-server`。
- 可选分组任务：
  - `desktop`：Ghostty；WSL 或非桌面返回 2 `SKIPPED_UNSUPPORTED`；桌面按需调用 `mkasberg/ghostty-ubuntu` 或 `--only ghostty` 旧入口；已存在跳过；依赖 `system,brew?` 可定义 deps=`system,shell`；默认 optional（default=0）。
  - `agent-cli`：OpenCode、Codex CLI、ccusage、`@dbalabka/notify-send-wsl`；通过 npm/官方安装命令（具体 provider 在 manifest 中 `npm`/`brew`/`curl`，缺省先检测已存在；包安装失败 WARN；WSL 可装 notify-send-wsl，其他跳过 note）；默认 optional。
  - `python-extras`：`uv`（brew 优先/官方 fallback）、`ipython`、`pudb`（pip user/venv/uv? 设计：uv 安装后用 `uv tool install ipython pudb` 或 pipx/brew；实现前在测试中确定 provider：`uv` brew/官方；`ipython`/`pudb` 由 `uv tool` 或 `pip3 install --user` 仅在非 externally managed 时，否则用 `uv tool`；manifest 记录）。默认 optional。
  - `fonts-extra`：调用 `source-code-pro/install.sh` + WSL Windows copy；默认 optional。
- legacy 位置参数：`./setup.sh lazygit|fzf|ghostty` → `--only tool:<name>`，tool 不存在 return 2/输入错误；`ghostty` WSL skip；保持旧文档兼容说明。
- `--list-groups`/`--list-tools` 输出分组默认/可选与工具 provider；报告工具表包含所有已注册工具（ready/missing/skipped）。

- [ ] Step 1: 写 `test_agent_optional.sh`：agent-tracker 二进制存在且最新时不重建；二进制过期/缺失调用 `install.sh`；无 systemd 时 services skip 提示；有 systemd 已 active 不重启、未启用则 enable；WSL `desktop` 返回 SKIPPED；`--list-groups` 含全部 group 且标注 optional；legacy `lazygit`/`fzf`/`ghostty` 映射正确；可选组默认全量不含，`--include-optional`/`--only` 包含。
- [ ] Step 2: 实现任务脚本与入口映射；`--list-*` 输出；报告工具表读取 manifest 并运行安全检测（dry-run/ensure 共用）。
- [ ] Step 3: 运行 `tests/provision/run.sh`，全部通过。

### Task 10: 文档、总清单与集成验证

**Files:**
- Create: `docs/environment-inventory.md`
- Create: `tests/provision/run-docker-matrix.sh`, `tests/provision/test_docs_consistency.sh`
- Modify: `docs/installation.md`, `docs/tools.md`, `docs/shell.md`, `docs/architecture.md`, `docs/troubleshooting.md`, `README.md`, `docs/README.md`, `docs/maintenance.md`（如需）

**Interfaces:**
- `docs/environment-inventory.md` 必须包含：分组表（default/optional）、工具/配置总表（id/group/provider/detect/default/optional/WSL/desktop/notes）、镜像表、代理链说明、私有数据 keys（`CLASH_PROFILE_URL`、`CLASH_HOST`、`CLASH_MIXED_PORT` 等，不含真实值）、手动步骤与验证命令、更新/卸载/回滚说明。
- `test_docs_consistency.sh`：解析 `provision/manifests/*.tsv` 中所有 id/package/formula/tool 名，断言都出现在 `docs/environment-inventory.md`；断言不存在真实 secret/URL token（匹配 `sk-`、`https://...?...authorization` 等）；文档内部链接有效。
- `run-docker-matrix.sh`：可选 Docker 集成测试（需 docker+网络+sudo），构建/启动 Ubuntu 22.04/24.04/26.04 容器，挂载仓库，运行：`--dry-run` 无文件变化；`--only system --dry-run`；全量首次/二次 ensure（mock/manual-proxy 可选，测试代理失败分支）；`--only node,rust --dry-run`；失败非 0；脚本输出清晰跳过原因若 docker 不可用。
- 更新文档为当前真实实现状态：`docs/installation.md`（新 `setup.sh` 模式/参数/分组/provider/备份/报告/代理）、`docs/tools.md`（apt/brew 分工、镜像、代理链、Ghostty/Clash WSL 说明）、`docs/shell.md`（env.sh/镜像/代理）、`docs/architecture.md`（provision 架构替代旧 setup 描述）、`docs/troubleshooting.md`（常见故障/回退/代理/报告日志位置）、`README.md`（快速入口/文档索引/当前功能）、`docs/README.md`（新增 inventory 索引；更新 provisioning design status 已完成）。

- [ ] Step 1: 写 `test_docs_consistency.sh`（先失败，因为 docs 未更新）；创建 `docs/environment-inventory.md` 初始内容覆盖 §8 + 分组/provider 表与所有 manifest 条目。
- [ ] Step 2: 实现 `run-docker-matrix.sh`（可本地执行；若无 docker 打印 skip 且退出 0? 测试脚本自身应可运行；文档说明需 docker）。
- [ ] Step 3: 更新上述文档；运行 `bash tests/provision/run.sh` 全通过；运行 `bash tests/provision/run-docker-matrix.sh --dry-run-only`（若 docker 可用）。
- [ ] Step 4: 本地实际验证：`./setup.sh --dry-run`（不写文件）检查报告；`bash -n`；`shellcheck`（若可用）；`ghostty +validate-config ...` 等既有配置校验不受影响。
- [ ] Step 5: 最终验证清单：所有单元测试通过、文档链接/清单一致、dry-run 无落盘；向用户报告改动的文档与实际验证结果。
