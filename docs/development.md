# 开发与扩展指南（Agent Quick Start）

本页面向后续维护仓库的 agent/开发者：先读本页，再按需读
[`architecture.md`](./architecture.md)、[`environment-inventory.md`](./environment-inventory.md)
和目标功能页。目标是新增 skill、工具、apt 包或任务时能立即定位要改的文件与验证命令。

## 1. 一分钟理解工作原理

```text
./setup.sh [options]
  ├─ 解析参数：provision/lib/cli.sh
  ├─ 加载：provision/lib/{common,platform,task,report,pkg,mirror}.sh
  ├─ 自动 source：provision/tasks/*.sh（每文件注册 check/apply/verify 任务）
  ├─ 平台检测：provision/lib/platform.sh
  ├─ 列清单/帮助（--list-*/--help）→ 直接退出
  ├─ 可写模式才初始化日志、sudo 保活、状态区
  └─ task_run_selected
       ├─ 按 --only/--skip/default 选择任务
       ├─ 按 task_register 声明的 deps 拓扑排序（不依赖文件名顺序）
       ├─ 每任务 check()：
       │    0=OK，1=需 apply，2=跳过不支持，3=待人工，4=可更新
       ├─ apply()/verify()（--dry-run/--check 不执行 apply）
       └─ 记录状态/彩色报告/日志（以及 normal/update 的文本报告）
```

关键运行时约定：

- 所有 CLI 参数均同时支持短/长格式（如 `-c/--check`、`-u/--update`、`-d/--dry-run`、
  `-o/--only`、`-s/--skip`），带值参数支持 `-x value`/`-x=value`/`--long value`/
  `--long=value`；完整映射见 `./setup.sh -h`；
- 默认 ensure；`--update` 升级受管项；`--dry-run` 只给出计划（不落盘）；
- `--check`（别名 `--status`）只检测当前状态并输出报告，等同只读检查：不写日志/报告/
  备份、不执行 apply、不触发 sudo 密码提示；
- 任务按 `check` 结果状态收集：`OK`/`MISSING`/`UPDATE_AVAILABLE`/`SKIPPED_UNSUPPORTED`/
  `SKIPPED_DEP_MISSING`/`NEEDS_USER_ACTION`/`FAILED`/`WARN` 等；
- 退出码：0 成功/允许跳过；1 required 失败（或 `--strict` 下可选 WARN）；2 preflight/
  参数/不支持；3 无失败但存在必需人工步骤；
- 机器相关配置只写本地文件（`~/.config/setup/`、`~/.npmrc`、`~/.config/pip/pip.conf`、
  `~/.cargo/config.toml`），不修改仓库跟踪文件；setup 管理的 PATH/镜像环境唯一来源是
  `~/.config/setup/env.sh`（`.bashrc` 只保留通用 shell 初始化 + source hook，不重复定义
  mirror 变量；env.sh 的 PATH 生成去重，重复 source 幂等）；
- secrets 不入日志/报告，`ensure_secret`/`secrets_set` 只记录脱敏信息；
- 所有脚本输出与注释使用英文；文档使用中文描述 + 英文技术名词/路径/命令。

## 2. 文件地图（改哪里）

| 目标 | 主要文件 |
|---|---|
| CLI 参数、默认值 | `provision/lib/cli.sh`、`setup.sh` |
| 任务注册/依赖/执行/进度 | `provision/lib/task.sh` |
| 公共日志/进度/UI/secrets/备份/下载 | `provision/lib/common.sh` |
| 平台检测/系统支持 | `provision/lib/platform.sh` |
| 报告/JSON 可选导出/退出码 | `provision/lib/report.sh` |
| apt/aptitude/brew/cargo/provider 检测 | `provision/lib/pkg.sh` |
| 镜像文件/环境变量写入 | `provision/lib/mirror.sh` |
| 任务实现 | `provision/tasks/NN-*.sh` |
| apt 包清单 | `provision/manifests/apt-packages.tsv` |
| brew formula 清单 | `provision/manifests/brew-packages.tsv` |
| cargo fallback/子命令清单 | `provision/manifests/cargo-tools.tsv` |
| 通用 CLI 工具/provider 清单 | `provision/manifests/tools.tsv` |
| 全局 OpenCode skills 清单 | `provision/manifests/skills.tsv` |
| 配置模板 | `provision/templates/` |
| dotfiles 软链表 | `provision/tasks/30-dotfiles.sh` |
| 全局 OpenCode skill 源 | `.config/opencode/skills/<id>/SKILL.md` |
| 项目级 OpenCode skill | `.opencode/skills/<id>/SKILL.md` |
| 单元/Docker 测试 | `tests/provision/` |
| 总清单/使用/架构文档 | `docs/environment-inventory.md`、`installation.md`、`architecture.md` |
| 文档维护规则 | `AGENTS.md`、`docs/maintenance.md` |

## 3. 常见扩展任务

### 3.1 新增一个全局 OpenCode skill

1. 创建 `.config/opencode/skills/<skill-id>/SKILL.md`，frontmatter 至少包含：
   `name`、`description`；支持文件放在同一目录；
2. 在 `provision/manifests/skills.tsv` 增加一行（列：`id`、`scope`、`source`、
   `default`、`required`、`description`），例如：
   ```text
   <skill-id>	opencode	.config/opencode/skills/<skill-id>	1	1	Description
   ```
3. `.config/opencode` 已软链为 `~/.config/opencode`，源目录会全局出现在
   `~/.config/opencode/skills/<skill-id>`；`skills` 任务会校验 frontmatter 并在目标缺失时
   补软链；
4. 如新增行为/约束，在 `tests/provision/test_skills.sh` 增加断言或新 skill 验证；
5. 更新 `docs/opencode.md`（Global Skills 一节）与 `docs/environment-inventory.md`
   （skill 清单表）；manifest id 必须出现在 inventory 中（`test_docs_consistency.sh` 检查）；
6. 运行：
   ```bash
   ./setup.sh --check --only skills
   ./setup.sh --only skills
   bash tests/provision/run.sh
   ```
   如果 skill 新增/修改文档路径/命令，仍需遵循 `docs/maintenance.md`。

### 3.2 新增一个 CLI 工具

先遵守 provider 分工：

- **brew**：通用 CLI 首选（`/home/linuxbrew/.linuxbrew`，回退 `~/.linuxbrew`）；
- **apt**：系统基础/库/服务、系统 Python/OpenJDK 或 apt 有可靠包且无 brew 的场景；
- **cargo**：仅 Rust 子命令或 brew 不可用时的 fallback；
- **nvm / rustup**：Node / Rust 固定 provider，不要用 apt/brew 重复安装；
- **npm/uv/pip**：可选 agent CLI/Python extras 的 provider。

步骤：

1. 在 `provision/manifests/tools.tsv` 增加行：
   `id、group、default、required、provider_prefs、selector、verify_cmd、wsl、desktop、note`；
   - `selector` 是 brew formula / apt 包名 / cargo selector；
   - `verify_cmd` 是实际检测的二进制/命令（如 `ripgrep` 的 `rg`）；工具探测统一使用
     `command_exists`/`setup_command_path`（不要裸用 `command -v`），WSL 下会自动忽略
     Windows 挂载路径与 `.exe`/`.cmd`/`.bat`/`.com`/`.ps1`。
2. 需要 brew 安装/升级管理：同步在 `provision/manifests/brew-packages.tsv` 增加
   `formula、group、required、binary、note`；
3. 需要 cargo fallback：同步在 `provision/manifests/cargo-tools.tsv` 增加
   `crate、binary、group、required、note`；确认 `pkg.sh` 中 `_cargo_crate_for_binary`
   能映射 binary 到 crate；`provider_prefs` 中靠后的 provider 会在首选不可用或
   `brew/apt/cargo install` 失败时自动尝试（例如 `brew,cargo` 的 yazi/ya）；一个 crate
   提供多个二进制时可在 `cargo-tools.tsv` 多行映射同一 crate（如 `yazi-build` →
   `yazi`/`ya`），特殊安装参数（如 `yazi-build` 用 `--force` 而非 `--locked`）需在
   `pkg.sh` 的 `cargo_install_missing` 中处理；
4. 如果是系统必需 apt 包：在 `apt-packages.tsv` 增加
   `package、group、required、condition、note`（condition 支持 `desktop`/`wsl`/
   `non-wsl`/`ubuntu>=...` 等，见 `manifest_condition_ok`）；
5. Ubuntu apt 包名/二进制与 id 不同时，更新 `provision/lib/pkg.sh` 中的
   `_tool_apt_package` / `_tool_apt_binary`（已有 `fd-find`/`du-dust`/`batcat`）；
   provider 选择会用 `apt-cache show` 检查包是否存在，避免选中已移除的包；
6. 不要把同一工具同时设为 apt/brew 默认安装；已有外部工具满足检测时应跳过并报告
   provider/path；
7. 更新 `docs/environment-inventory.md` 的 tools/brew/cargo 表（一致性测试检查每个
   manifest id/verify/brew formula/cargo crate 都在 inventory 出现）及对应使用文档
   （如 `docs/tools.md`/`docs/shell.md`/`docs/installation.md`）；
8. 在 `tests/provision/test_brew_tools.sh` / `test_apt.sh` / `test_languages.sh` 增加
   或复用 mock 测试；
9. 验证：`./setup.sh --check --only cli`、`./setup.sh --dry-run`、
   `bash tests/provision/run.sh`。

### 3.3 新增一个任务或分组

1. 在 `provision/tasks/` 新建 `NN-<group>.sh`（`setup.sh` 自动 source 全部 `*.sh`）；
2. 实现：
   - `task_<id>_check()`：只读检测，返回 0/1/2/3/4（见第 1 节）；设置 `TASK_DETAIL`；
   - `task_<id>_apply()`：只在需要时执行，设置 `TASK_RESULT_STATUS`/`TASK_DETAIL`；
   - `task_<id>_verify()`：可省略（回退 check）；失败时把原因写 `TASK_DETAIL`；
3. 注册：
   ```bash
   task_register <id> <group> <required:0|1> "<deps>" "Description" <default:0|1>
   ```
   - `deps` 逗号分隔 group 或 task id；runner 会拓扑排序；
   - task id 中的 `-` 会映射为 `_` 查找函数（如 `agent-tracker` →
     `task_agent_tracker_check`）；
   - optional 分组 `default=0`、`required=0`（配合 `--include-optional`/`--only`）；
   - 依赖关系不要依赖文件名顺序；任务失败会阻塞依赖它的任务（`SKIPPED_DEP_MISSING`）；
4. 跨任务共享配置用 `provision/templates/` + `write_if_changed`；系统文件用
   `run_root` 并确保目录可写性判断（原子写需要目录可写，不能只检查文件 `-w`）；
5. 更新 `docs/environment-inventory.md` 分组表/命令，及 `docs/installation.md` 分组/
   参数说明；如新增组名，更新 `tests/provision/test_agent_optional.sh` 中
   `--list-groups` 列表；
6. 新增/修改行为加单元测试 `tests/provision/test_*.sh`（`run.sh` 会自动发现
   `test_*.sh`），并运行 `bash tests/provision/run.sh`。

### 3.4 新增 dotfile/配置软链

1. 文件放在仓库对应相对路径（`.config/foo`、`.bash_*` 等）；
2. 在 `provision/tasks/30-dotfiles.sh` 的 `_dotfiles_links` 增加
   `"<repo_rel>|<home_rel>"`；
3. 更新 `docs/installation.md` 的软链清单表及 `docs/environment-inventory.md` 配置部署段；
4. 测试 `tests/provision/test_dotfiles.sh`（含 mock repo fixture 目录）；
5. 机器相关值不要提交进仓库：用 `~/.config/setup/env.sh`、`secrets.env` 或本地生成
   配置；`~/.setup` 路径通过 `pwd -P` 规范化，`symlink_ensure` 用 realpath 比较目标，
   避免把仓库软链自己备份成自引用。

### 3.5 新增 apt 包/系统服务/代理配置

- apt 包：更新 `apt-packages.tsv`，注意 Ubuntu 18.04/20.04/22.04/24.04/26.04 包名/可用性
  差异（例如 18.04 用 `libncurses5-dev`，20.04+ 用 `libncurses-dev`；`wl-clipboard`
  仅 20.04+ 可用；用 `ubuntu>=20.04` / `ubuntu<20.04` 条件区分）；apt 安装/升级统一经
  `aptitude`，仅 bootstrap aptitude 自身用 `apt-get`；`DEBIAN_FRONTEND=noninteractive`；
- 代理：`provision/tasks/25-proxy.sh` + `provision/templates/{proxychains4,privoxy-config}.*`；
  `/etc/privoxy/config` 写入后用 `privoxy` 服务用户执行 `--config-test`（普通用户无法
  访问 `/var/log/privoxy/logfile` 会误判）；失败回滚须保持原文件 owner/权限；
- 系统文件写入/恢复：使用 `write_if_changed`/`run_root`；所有用户/系统备份统一在
  `~/.local/state/setup/backups/<timestamp>/`（保留相对路径），不再写入仓库根
  `bak_*`。

## 4. 报告、日志与控制台

- `--check`/`--status`：只读状态报告；不写日志/报告/备份；显示 `Check-only: 1`，
  列出 `OK`、`MISSING`、`UPDATE_AVAILABLE`、`NEEDS_USER_ACTION` 等状态；
- `--dry-run`：计划/预演，同样不写文件，但 `MISSING`/`UPDATE_AVAILABLE` 表示将执行的
  计划；
- normal/update：
  - 控制台：彩色日志 + 底部固定状态区（4 行：与上方滚动输出之间的 `-` 分割线、进度条/
    Current 任务/Last 命令或日志/累计耗时）；结束报告前也会打印一条分割线；
  - 镜像配置通过 `mirror.sh` 的 `mirror_config_get` 读取环境变量或 `secrets.env`
    （`SETUP_MIRROR_APT_URI`、`SETUP_MIRROR_PIP_INDEX_URL`、`SETUP_MIRROR_NPM_REGISTRY`、
    `SETUP_MIRROR_CARGO_INDEX`、`SETUP_MIRROR_RUSTUP_*`、`SETUP_MIRROR_GOPROXY`、
    `SETUP_MIRROR_BREW_BASE_URL` 等），新增镜像组件沿用该约定并在 `20-mirrors.sh` 报告；
  - 联网步骤统一走 `setup_network_refresh` 选择代理（`SETUP_PROXY_URL`/secrets → 标准
    `*_proxy` 环境变量 → 本机 privoxy 8118 → 直连），使用 `setup_run_network` /
    `setup_run_network_root` / `setup_curl_fetch` / `setup_curl_probe` / `download_cached`
    执行；代理失败后最多重试一次直连，凭证在 `[CMD]` 日志中脱敏为 `<redacted>`；
    新增联网任务不要直接裸调 `curl`/`npm`/`aptitude`；
  - 详细日志：`~/.local/state/setup/logs/<timestamp>.log` + `latest.log`，包含
    `[START]/[END]`、`[TASK]`（start/check/apply/verify/done）、`[CMD]`（命令、
    退出码、耗时及 stdout/stderr 原始输出）、`[ACTION]`（写入/备份/软链/secret 脱敏）；
  - 报告：默认可读文本 `~/.local/state/setup/reports/<timestamp>.txt` + `latest.txt`；
    `--report-json <path>` 仅显式导出 JSON；
  - 日志/报告不写 ANSI 颜色码，不记录 secrets 值。

## 5. 验证命令

```bash
bash tests/provision/run.sh                    # unit tests (all test_*.sh)
bash tests/provision/test_docs_consistency.sh  # manifest/docs/link/secret checks
bash -n setup.sh provision/lib/*.sh provision/tasks/*.sh tests/provision/*.sh
./setup.sh --check                             # read-only environment status report
./setup.sh --dry-run                           # plan report, no writes
./setup.sh --list-groups --allow-unsupported
./setup.sh --list-tools --allow-unsupported
./setup.sh --list-skills --allow-unsupported
bash tests/provision/run-docker-matrix.sh --dry-run-only
```

## 6. 评审/维护注意事项

- `docs/environment-inventory.md` 是长期总清单；改 manifest/task/默认值/命令必须同步
  更新，`test_docs_consistency.sh` 会检查 manifest 覆盖、章节关键词、内部链接与敏感
  模式；
- 文档描述当前真实状态，不写“本次改动”流水账；历史对比保留日期文档；不删无关本地
  未提交工作；
- 密钥文件（`.codex/auth.json`、`.config/opencode/service.json`、`.npmrc`、`*.key`、
  `*.pem`、`*.token`、`.env*` 除 `.env.example`）禁止提交/写入文档；
- `.config/agent-tracker/` 是 vendored + Linux patched，不要直接用上游覆盖；
- `tmux` prefix 是 `C-x`，键位以 `docs/keybindings.md` 为准；
- 新增脚本/工具时先想清楚 provider 归属、是否需要 root、是否写系统文件、是否需要
  secrets、在 WSL/桌面/无 systemd 下如何降级，并补测试与 docs。
