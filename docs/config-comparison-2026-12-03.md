# setup × .config 配置对比与移植建议

- **日期**：2026-12-03
- **对比对象**
  - 当前仓库：`/home/pys1024/workspace/git-repo/setup`
  - 上游参考：`/home/pys1024/workspace/git-repo/.config`
- **目的**：找出两个仓库的差异，评估 `.config` 中哪些值/功能值得借鉴到 `setup`，供 review 后决定是否移植。
- **当前状态**：本文档只做分析和建议，**尚未执行任何移植**。`setup` 仓库里已有上一轮 agent-tracker/OpenCode/Codex/tmux/WSL 相关改动，其中一部分尚未提交。
- **重要前提**：`.config` 是 macOS 主环境 + 个人工作流的 dotfiles，不是“永远更新更好”的上游；`setup` 是 Linux 分支，并且部分模块已经领先 `.config`。

---

## 0. 阅读方式与决策图例

每个建议条目都有唯一 ID（如 `P0-1`），末尾第 10 节有对应的 review 决策表。

| 标记                                          | 含义                                 |
| --------------------------------------------- | ------------------------------------ |
| **价值：高 / 中 / 低**                  | 对 setup 的 Linux 开发环境的实际收益 |
| **必要性：必须 / 建议 / 可选 / 不需要** | 不做会不会影响功能、安全或明显体验   |
| **✅ 推荐**                             | 建议移植                             |
| **◐ 选择性**                           | 只移植其中一部分，或按需启用         |
| **❌ 跳过**                             | 不建议移植                           |

---

## 1. 结论摘要

1. **`setup` 已经不是 `.config` 的简单子集**：agent-tracker、systemd、OpenCode 插件、Codex notify、tmux 集成、WSL 通知都是 setup 独有且更完善，**不要用 `.config` 覆盖**。
2. 真正值得从 `.config` 移植的高价值项集中在 6 类：
   - 密钥与 `.gitignore` 安全模型（**必须**）
   - Yazi 26 的新 opener 语法（**必须/接近必须**）
   - tmux 真彩色 + `allow-passthrough`（**推荐**）
   - Ghostty 主题/字体（**推荐**）
   - Codex/OpenCode 的通用规则与少量 UX 配置（**推荐**）
   - taplo、docs、`upgrade-all` 中的少量工具链（**可选**）
3. 其余大部分是 macOS、个人工作流、个人服务或未安装工具，**不建议为了“同步”而搬**。
4. `.config` 最近的提交主要是 agent-tracker 的 board/timeline/Apple Reminders、fish 的 LM Studio 路径，这些对 Linux setup 价值很低。
5. 当前登录 shell 是 `/bin/bash`，所以 zsh 的大部分差异只有在你实际使用 zsh 时才有意义。
6. 当前环境已安装 **Yazi 26.1.4** 和 **Ghostty 1.3.0-dev**，未安装 kitty/i3/polybar/alacritty/joshuto/lmk/mutt/pudb/llpp。

---

## 2. 环境与前提

| 项         | 当前值                                                        |
| ---------- | ------------------------------------------------------------- |
| 系统       | Ubuntu Linux，内核 `7.0.0-44-generic`，非 WSL               |
| 桌面       | GNOME / Wayland                                               |
| 登录 shell | `/bin/bash`                                                 |
| Yazi / Ya  | `26.1.4`                                                    |
| Ghostty    | `1.3.0-dev`                                                 |
| 未安装     | kitty、i3、polybar、alacritty、joshuto、lmk、mutt、pudb、llpp |
| 通知       | 原生 `notify-send` 可用；WSL 通知链已实现                   |

---

## 3. 当前状态总览

### 3.1 已经一致 / 无需动作

| 项                                                    | 状态                                |
| ----------------------------------------------------- | ----------------------------------- |
| `ranger`、`neofetch`、`starship-tmux.toml`      | 完全相同                            |
| fish functions / config                               | 仅差 macOS LM Studio PATH，无需移植 |
| zsh `fzf/plugins/vi/completion/zimrc`               | 相同                                |
| tmux 基础脚本（copy/paste/layout/session_manager 等） | 相同                                |
| OpenCode `tracker-bridge/tui.ts`                    | 已移植进 `agent-tracker` 插件     |
| agent-tracker 核心                                    | 已移植，并修复了上游 bug            |
| Codex tracker MCP                                     | 已配置                              |
| tmux 状态图标 / hooks / palette                       | 已移植                              |
| WSL 通知                                              | setup 独有，`.config` 没有        |

### 3.2 setup 独有 / 更优，不要覆盖

| 项                                             | 说明                                                                                                                                            |
| ---------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------- |
| `setup/.config/agent-tracker/`（vendored）   | 包含上游没有的 Linux 修复：`startTask` 多任务 key、`-quiet`、`clear_tasks`、dead-pane delete、WSL 通知、tmux server 重启清理、prune/reset |
| `systemd` user unit                          | Linux 服务管理；`.config` 用 brew service                                                                                                     |
| `agent-tracker` OpenCode 插件                | `server.ts` + `tui.ts`；`.config` 的 `tracker-notify.ts` 是坏软链                                                                       |
| `codex/notify.py`                            | WSL-aware；`.config` 版本是 macOS `terminal-notifier` 链                                                                                    |
| tmux 集成                                      | 已含图标、acknowledge/prune/reset、palette                                                                                                      |
| `.bashrc/.bash_func/.bash_alias`             | setup 的 bash 工作流；`.config` 主要是 zsh                                                                                                    |
| `ghostty`、`pip`、`starship.toml`、fonts | setup 自身需要                                                                                                                                  |

### 3.3 `.config` 独有 / 差异总表

| 类别            | 主要差异                                                              | 参考章节           |
| --------------- | --------------------------------------------------------------------- | ------------------ |
| 安全/仓库治理   | `.gitignore` allowlist + secret 忽略                                | P0-1               |
| Yazi            | 新 `%s/%s1/%d1` opener 语法、插件 rev                               | P0-2               |
| tmux            | 真彩色、passthrough、鼠标、TPM、双行状态栏、更多脚本                  | P1-1 / P2-1 / P2-2 |
| Ghostty / kitty | kitty 色板/字体；setup 的 ghostty 无主题                              | P1-2               |
| Codex           | exec timeout、rmcp、features、TUI、AGENTS 规则                        | P1-3 / P2-9        |
| OpenCode        | `tui.json`、`cli.json`、`opencode.json`、`AGENTS.md`、plugins | P1-4 / P2-8        |
| zsh             | TERM、agent-tracker PATH、opr/prompt/mappings                         | P1-5 / P2-3        |
| 工具/文档       | taplo、docs、bin、skills、lazygit                                     | P1-6/7/8、P2-4/5/6 |
| agent-tracker   | 上游 board/timeline/reminders                                         | 第 8 节            |
| 桌面/X11/mac    | i3、polybar、alacritty、BTT、yabai、raycast、claude 等                | 第 7 节            |

---

## 4. P0：必须 / 强烈建议

### P0-1 密钥与 `.gitignore` 安全模型

**价值：高　必要性：必须　推荐：✅ 立即处理**

#### `.config` 的做法

```gitignore
# ignore everything
/*
/*/

# ... but these:
!/i3/
!/polybar/
...
# local secrets, never track
/opencode/service.json
```

#### setup 现状

```gitignore
bak_*
__pycache__
.bash_path
.omo
```

并且以下文件仍被 git 跟踪：

```text
.codex/auth.json
.config/opencode/service.json
.npmrc
jiekouai.key
```

#### 风险

- `.codex/auth.json` 可能包含 OAuth/API 凭据；
- `.npmrc` 可能包含 registry token；
- `jiekouai.key`、`service.json` 可能是 API key/本地服务密钥；
- 如果仓库曾 push 到远端，密钥已经泄露，单纯加 `.gitignore` 不够。

#### 建议

1. 至少增加显式忽略：

   ```gitignore
   .codex/auth.json
   .config/opencode/service.json
   .npmrc
   *.key
   *.pem
   *.token
   .env*
   ```
2. 把已跟踪文件移出索引：

   ```bash
   git rm --cached .codex/auth.json .config/opencode/service.json .npmrc jiekouai.key
   ```
3. 如果这些文件曾 push 过，**轮换 token/key**。
4. 更严格的做法是采用 `.config` 的 allowlist 模型（默认忽略一切，只放行明确文件）；但维护成本更高。对 setup 来说，**显式 secret 忽略 + 定期检查**已经能覆盖主要风险。

#### 验证

```bash
git ls-files | grep -Ei 'auth|key|service|token|secret|npmrc|pem'
# 期望：不再出现敏感文件
```

---

### P0-2 Yazi 26 的 opener 语法与插件版本

**价值：高　必要性：建议/接近必须　推荐：✅ 移植**

#### `.config` 的值（Yazi 26 新语法）

```toml
[opener]
edit = [{ run = '${EDITOR:-vi} %s', desc = "$EDITOR", block = true, for = "unix" }]
open = [{ run = 'xdg-open %s1', desc = "Open", for = "linux" }]
reveal = [{ run = 'xdg-open %d1', desc = "Reveal", for = "linux" }]
extract = [{ run = 'ya pub extract --list %s', desc = "Extract here", for = "unix" }]
```

#### setup 现状（旧语法）

```toml
edit = [{ run = '${EDITOR:-vi} "$@"', ... }]
open = [{ run = 'xdg-open "$1"', ... }]
reveal = [{ run = 'xdg-open "$(dirname "$1")"', ... }]
extract = [{ run = 'ya pub extract --list "$@"', ... }]
```

#### 依据

```text
Yazi 26.1.4
Ya   26.1.4
```

新版 Yazi 使用 `%s`/`%s1`/`%d1` 占位符；setup 的旧 `$@`/`$1` 语法在新版下可能不再生效或行为异常。

#### 建议

1. 以 `.config/yazi/yazi.toml` 的 `[opener]` 为准，替换 setup 的 opener。
2. 同时更新 `prepend_fetchers` 的新 `group = "git"` 语法。
3. 运行插件升级：

   ```bash
   ya pkg upgrade
   ```

   或直接同步 `.config/yazi/package.toml` 的新 rev/hash。
4. `init.lua` 的 `separator_style = "empty"` 只是外观，**可选**。
5. 删除 `$schema` 行没有功能价值，**不需要**。

#### 验证

```bash
yazi
# 在 yazi 中测试 Enter / o / r / x
```

#### 风险

- 如果当前 Yazi 版本仍兼容旧语法，替换不会有害；
- 如果插件 rev 与 Yazi 版本不匹配，先用 `ya pkg upgrade`，不要手工拼 hash。

---

## 5. P1：推荐 / 值得做

### P1-1 tmux 真彩色 + allow-passthrough

**价值：高　必要性：建议　推荐：✅ 推荐**

| 差异项                                                                  | `.config` 值                                                               | setup 现状                      | 建议                         |
| ----------------------------------------------------------------------- | ---------------------------------------------------------------------------- | ------------------------------- | ---------------------------- |
| 真彩色                                                                  | `default-terminal "tmux-256color"` + `terminal-overrides ",*256col*:Tc"` | `screen-256color` + Tc 被注释 | ✅ 推荐                      |
| 透传                                                                    | `allow-passthrough on`                                                     | 无                              | ✅ 推荐                      |
| 鼠标                                                                    | `mouse on`                                                                 | `mouse off`                   | ◐ 取决于是否要鼠标选中/滚动 |
| 默认 shell                                                              | `/bin/zsh`                                                                 | 当前 shell 是 bash              | ❌ 不建议照搬                |
| 双行状态栏                                                              | `status 2` + `agent tmux work-status`                                    | 已用图标集成，单行              | ◐ 非必要                    |
| TPM resurrect/continuum                                                 | 有                                                                           | 无，但有自定义 session_manager  | ◐ 见 P2-1                   |
| prefix `C-s`、renumber、automatic-rename、popup-style、copy-mode 映射 | 有                                                                           | 不同                            | ❌ 个人偏好，不建议整体搬    |

**推荐动作：**

```tmux
set -g default-terminal "tmux-256color"
set -as terminal-overrides ",*256col*:Tc"
set -g allow-passthrough on
```

如果采用 `tmux-256color`，同时删除 zsh 里的：

```zsh
export TERM=screen-256color
```

否则 shell 会覆盖 tmux 的 TERM，真彩色可能失效。

---

### P1-2 Ghostty 主题/字体（从 kitty 移植）

**价值：高（外观一致性）　必要性：可选　推荐：✅ 推荐**

`.config` 的 kitty 值：

```text
font_family SauceCodePro Nerd Font
font_size 16
background #1e1f29
foreground #e6e6e6
cursor #bbbbbb
selection_background #44475a
color0..15 ...
```

setup 现状：

```text
setup/.config/ghostty/config 只有 OpenCode 的 keybind，没有字体/颜色
```

建议翻译为 Ghostty 语法：

```ini
font-family = SauceCodePro Nerd Font
font-size = 16
background = #1e1f29
foreground = #e6e6e6
cursor-color = #bbbbbb
cursor-text = #ffffff
selection-foreground = #ffffff
selection-background = #44475a
palette = 0=#000000
palette = 1=#ff5555
palette = 2=#50fa7b
palette = 3=#f1fa8c
palette = 4=#bd93f9
palette = 5=#ff79c6
palette = 6=#8be9fd
palette = 7=#bbbbbb
palette = 8=#555555
palette = 9=#ff5555
palette = 10=#50fa7b
palette = 11=#f1fa8c
palette = 12=#bd93f9
palette = 13=#ff79c6
palette = 14=#8be9fd
palette = 15=#ffffff
```

`kitty` 里的 `macos_*`、`hide_window_decorations` 等不要搬。

---

### P1-3 Codex 配置与 AGENTS 规则

**价值：中/高　必要性：建议/可选　推荐：◐ 选择性**

#### 推荐值

```toml
exec_timeout_ms = 900000
rmcp_client = true
```

| 项                                                                          | 价值                        | 必要性    | 推荐                     |
| --------------------------------------------------------------------------- | --------------------------- | --------- | ------------------------ |
| `exec_timeout_ms = 900000`                                                | 高（长任务）                | 建议      | ✅                       |
| `rmcp_client = true`                                                      | 中（MCP 使用）              | 可选/建议 | ◐ 确认 MCP 工具正常时加 |
| `[features] streamable_shell / apply_patch_freeform / unified_exec=false` | 中                          | 版本相关  | ◐ 可选                  |
| `[notice] hide_gpt5_1_migration_prompt`                                   | 低                          | 可选      | ◐                       |
| `[tui] theme/spinner/alternate_screen/notifications`                      | 低（外观）                  | 可选      | ◐                       |
| `model_verbosity / xhigh / show_raw_agent_reasoning`                      | 低/个人                     | 不需要    | ❌                       |
| `approval_policy / sandbox`                                               | 个人/安全策略               | 不需要    | ❌                       |
| `notify`                                                                  | setup 的 WSL-aware 版本更好 | 不需要    | ❌ 不要覆盖              |
| `[mcp_servers.tracker]`                                                   | 已移植                      | —        | ✅ 保持                  |
| `[mcp_servers.web]`                                                       | 依赖 `mctrl-mcp`          | 不需要    | ❌                       |

#### `.config/codex/AGENTS.md` 值得合并的规则

- 禁止“改动说明式注释”（removed/legacy/cleanup/hotfix）；
- 不保留废弃代码；
- 保持 diff 最小；
- 连续 3 次失败后停下来分析；
- 用 `jq`/`yq`/`python3`；
- 回复简洁、先问清歧义。

**不要搬：**

- “用户叫 David”；
- 全局 memory / board / tracker 的 personal 规则；
- “There is no python command” 这类 macOS 环境假设（setup 有 `python3`）。

---

### P1-4 OpenCode 的少量 UX/规则

**价值：中　必要性：可选　推荐：◐ 选择性**

#### P1-4a `tui.json`（推荐）

`.config` 的 `tui.json` 完全是通用键位：

```json
{
  "keybinds": {
    "messages_half_page_up": "ctrl+alt+u",
    "messages_half_page_down": "ctrl+alt+e",
    "messages_line_down": "none",
    "messages_line_up": "none",
    "model_cycle_favorite": "<leader>f"
  }
}
```

建议直接加入 `setup/.config/opencode/tui.json`，风险低。

#### P1-4b `cli.json` 选择性合并

| 值                                 | 价值                  | 必要性 | 推荐 |
| ---------------------------------- | --------------------- | ------ | ---- |
| `diffs.tree: true`               | 中                    | 可选   | ◐   |
| `session.new_location: "launch"` | 中                    | 可选   | ◐   |
| `terminal.copy: "select"`        | 中                    | 可选   | ◐   |
| `prompt.editor: false`           | 低/中                 | 可选   | ◐   |
| `session.thinking: "hide"`       | 个人偏好              | 不需要 | ❌   |
| `tabs.enabled:false / vertical`  | 个人偏好              | 不需要 | ❌   |
| `attention.enabled:false`        | 与 setup 通知目标冲突 | 不需要 | ❌   |
| 主题 / 自定义键位                  | 个人                  | 不需要 | ❌   |

#### P1-4c `opencode.json` 选择性合并

| 值                                                  | 价值                | 必要性 | 推荐                                            |
| --------------------------------------------------- | ------------------- | ------ | ----------------------------------------------- |
| `autoupdate: false`                               | 中                  | 可选   | ◐ 想固定版本再加                               |
| `compaction.auto: false`                          | 中                  | 可选   | ◐ 手动控制上下文时再加                         |
| `permissions.webfetch: deny`                      | 中                  | 可选   | ◐ 看你是否用 web                               |
| `permissions.external_directory: allow`           | 中                  | 可选   | ◐ setup 现在是 `ask`，更安全；不建议直接放开 |
| `disabled_providers`                              | 低                  | 可选   | ◐                                              |
| `lsp.biome.disabled`                              | 低                  | 可选   | ◐                                              |
| `lsp.dart`                                        | 低                  | 不需要 | ❌                                              |
| `providers`（lmstudio/pcc/cliproxy）              | 低/mac 本地         | 不需要 | ❌                                              |
| `mcp.servers`（web/zai/board/memory）             | 个人服务            | 不需要 | ❌ 除非本地有对应服务                           |
| `agent` 颜色 / `explore.disabled`               | 低/个人             | 不需要 | ❌                                              |
| `plugins`（board/memory/diagram/session-summary） | 依赖 `~/base`/mac | 不需要 | ❌                                              |

#### P1-4d `opencode/AGENTS.md`

建议只合并通用编码规则（同 P1-3），**不要**搬 memory/board/个人称呼相关的内容。

---

### P1-5 zsh 的 TERM 与 agent-tracker PATH

**价值：中　必要性：建议（仅用 zsh 时）　推荐：✅/◐**

当前登录 shell 是 bash；以下只在 zsh 中使用时生效。

| 项                 | `.config` 值                                                                      | setup 现状                           | 建议                                                        |
| ------------------ | ----------------------------------------------------------------------------------- | ------------------------------------ | ----------------------------------------------------------- |
| `TERM`           | 已删除 `export TERM=screen-256color`                                              | 仍有 `export TERM=screen-256color` | ✅ 删除，避免覆盖 tmux 的 `tmux-256color`                 |
| agent-tracker PATH | `export PATH="$XDG_CONFIG_HOME/agent-tracker/bin$PATH"`（**少了一个冒号**） | 无                                   | ✅ 增加，但写成 `"$HOME/.config/agent-tracker/bin:$PATH"` |
| file watcher       | `OPENCODE_EXPERIMENTAL_DISABLE_FILEWATCHER=true`                                  | 无                                   | ◐ 资源紧张时再加                                           |
| Homebrew           | `HOMEBREW_NO_REQUIRE_TAP_TRUST=1`                                                 | 无                                   | ◐ 可选                                                     |
| PI/JCODE           | `PI_CODING_AGENT_DIR`、`JCODE_HOME`                                             | 无                                   | ❌ 个人工具                                                 |

---

### P1-6 taplo.toml

**价值：中　必要性：可选　推荐：✅ 推荐**

`.config`：

```toml
[formatting]
align_entries = true
column_width = 120
indent_tables = true
indent_entries = false
```

setup 有大量 TOML（yazi/codex/cargo/starship），建议直接加入 `setup/taplo.toml`，低风险。

---

### P1-7 setup.sh 的工具链缺口（来自 `bin/upgrade-all`）

**价值：中/高　必要性：建议/可选　推荐：◐ 选择性**

setup.sh 目前做软链、nerdfont、Homebrew、Rust 工具、fzf/lazygit；缺少：

| 建议块                                                   | 价值            | 必要性 | 推荐            |
| -------------------------------------------------------- | --------------- | ------ | --------------- |
| `apt-get update && apt-get install -y build-essential` | 高              | 建议   | ✅（需要 sudo） |
| `ya pkg upgrade`                                       | 高（Yazi 已装） | 建议   | ✅              |
| npm 全局包（Codex/OpenCode/ccusage 等）                  | 中/高           | 可选   | ◐              |
| brew 包清单（htop/dust/ncdu/uv 等）                      | 中              | 可选   | ◐              |
| `~/.ripgreprc` 软链                                    | 低              | 可选   | ◐              |
| 并行任务 runner（`upgrade-all` 的实现）                | 低/中           | 可选   | ◐              |

`upgrade-all` 整体是 macOS 导向的，**不要整文件复制**，只借上述块。

---

### P1-8 docs/opencode-memory-management.md

**价值：中/高　必要性：可选　推荐：◐ 建议移植**

`.config/docs/opencode-memory-management.md` 对排查 OpenCode 内存/进程很有价值，但命令是 macOS 的：

- `top -l 1 ...` → Linux 用 `ps`/`top -bn1`
- `sysctl vm.swapusage` → Linux 用 `free`/`swapon`
- 数据路径 `~/.local/share/opencode/storage/...` 需要按当前 OpenCode v2 实际路径核对

建议移植并改成 Linux 版，放到 `setup/docs/`。

---

## 6. P2：可选 / 按需

### P2-1 tmux TPM + resurrect/continuum

| 价值 | 必要性 | 推荐              |
| ---- | ------ | ----------------- |
| 中   | 可选   | ◐ 想会话恢复再上 |

`.config` 的值：

```tmux
set -g @plugin 'tmux-plugins/tpm'
set -g @plugin 'tmux-plugins/tmux-resurrect'
set -g @plugin 'tmux-plugins/tmux-continuum'
set -g @resurrect-capture-pane-contents 'on'
set -g @resurrect-processes 'script lazygit yazi'
set -g @resurrect-hook-post-restore-all '~/.config/tmux/scripts/post_resurrect_restore.sh'
set -g @continuum-save-interval '5'
set -g @continuum-restore 'off'
run '~/.tmux/plugins/tpm/tpm'
```

风险：setup 已有自定义 `session_manager.py` / `session_created.sh`，可能与 continuum 冲突。建议先评估再上。
另外 `.config` 的 `@resurrect-hook-post-restore-all` 指向 `~/.config/tmux/...`；setup 需要改为 `~/.setup/tmux/...` 或建立对应软链。

### P2-2 tmux 其余脚本/键位

| 项                                               | 价值  | 必要性 | 推荐                                               |
| ------------------------------------------------ | ----- | ------ | -------------------------------------------------- |
| `focus_pane_by_position.sh` + `M-a/M-r/M-g`  | 中    | 可选   | ◐                                                 |
| `open_shell_here.sh`                           | 中    | 可选   | ◐                                                 |
| `clear_window_state.sh` + `window-unlinked`  | 中    | 可选   | ◐                                                 |
| `rename_window.sh`                             | 低    | 可选   | ◐                                                 |
| `restart_opencode_pane.sh`                     | 低/中 | 可选   | ◐                                                 |
| `swap_window_in_session.sh`                    | 低    | 可选   | ◐                                                 |
| `goal_pick_goal.sh` / `goal_pick_blocker.sh` | 低/中 | 可选   | ◐                                                 |
| `mem_usage_cache.py`                           | 低    | 可选   | ◐ 只有用 `agent tmux right-status` 内存段才需要 |
| `power.sh` / `smc-pstr`                      | 低    | 不需要 | ❌ macOS                                           |
| `post_resurrect_restore.sh` / `restore_*`    | 低    | 可选   | ◐ 只有上 TPM resurrect 才需要                     |

### P2-3 zsh 其余项（仅用 zsh 时）

| 项                                       | 价值  | 必要性 | 推荐                                                    |
| ---------------------------------------- | ----- | ------ | ------------------------------------------------------- |
| `mappings.zsh` 的 precmd rebind        | 低    | 可选   | ◐ fzf 键位被覆盖时再加                                 |
| `prompt.zsh` 的 USER_LEVEL 颜色检测    | 低    | 可选   | ◐ 需去掉 macOS `defaults`                            |
| `opr.zsh`（恢复上次 OpenCode session） | 中    | 可选   | ◐ 与 setup 的 `op` 兼容再上                          |
| `op.zsh` 的 v2 重写                    | 低/中 | 不需要 | ❌ setup 的 `op` + 我们的 TUI bridge 已覆盖 pane 注册 |
| `cl.zsh` / `droid.zsh` / `ppr.zsh` | 低    | 不需要 | ❌ 不同 agent                                           |

### P2-4 bin 脚本

| 脚本                                                                   | 价值                                  | 必要性 | 推荐                           |
| ---------------------------------------------------------------------- | ------------------------------------- | ------ | ------------------------------ |
| `ai-agent`                                                           | 中（隔离 CODEX_HOME 的 Codex 包装器） | 可选   | ◐                             |
| `ask`                                                                | 中（隔离配置的问答 agent）            | 可选   | ◐                             |
| `git-pull-all`                                                       | 低                                    | 可选   | ◐                             |
| `myip`                                                               | 低                                    | 可选   | ◐                             |
| `tmux-resurrect`                                                     | 低/中                                 | 可选   | ◐ 只有上 TPM resurrect 才需要 |
| `nvim-lazy-reset`                                                    | 低                                    | 可选   | ◐ setup 没有 nvim 配置        |
| `ai-mem-usage`                                                       | 低（部分 macOS 逻辑）                 | 不需要 | ❌                             |
| `ciu` / `fimg` / `ncon` / `imggen` / `pinchtab-up`           | 低/小众                               | 不需要 | ❌                             |
| `agent-browser-*` / `dart-structure-analyzer` / `yabaigap/nogap` | 低/mac                                | 不需要 | ❌                             |

### P2-5 lazygit 主题合并

setup 的 lazygit 配置是自定义 Gerrit push 命令；`.config` 是完整的 lazygit 主题/delta 配置。

| 价值 | 必要性 | 推荐                                                    |
| ---- | ------ | ------------------------------------------------------- |
| 中   | 可选   | ◐ 只合并 delta/theme，保留 setup 的 `customCommands` |

### P2-6 find-skills 技能

| 价值 | 必要性 | 推荐                           |
| ---- | ------ | ------------------------------ |
| 中   | 可选   | ✅ 推荐用 CLI 安装，而不是复制 |

```bash
npx skills add vercel-labs/skills@find-skills -g -y
```

`imagegen` 依赖自定义 `imagegen` 工具；`terminal-browser` 是指向 `/Users/david/...` 的坏软链，**跳过**。

### P2-7 setup README 扩展

setup 的 `README.md` 目前只有一行；`.config` 的 README 有部署、应用、Linux 说明。

| 价值       | 必要性 | 推荐                                                           |
| ---------- | ------ | -------------------------------------------------------------- |
| 中（文档） | 可选   | ◐ 建议写清安装、结构、键位、agent-tracker/OpenCode/Codex 集成 |

### P2-8 OpenCode 的 autoupdate/compaction/permissions

已在 P1-4c 列出；如果 review 后只想做最小改动，可以先跳过，保持 setup 当前的 `external_directory: ask`。

### P2-9 Codex features/TUI/notice

已在 P1-3 列出；属于版本相关或外观项，按需。

### P2-10 setup 自身的清理项（非 .config）

| 项                                                                | 建议                                         |
| ----------------------------------------------------------------- | -------------------------------------------- |
| `setup/tmux/.tmux.conf`（300 行、未被 setup.sh 链接的遗留副本） | 建议删除或合并，避免与根 `.tmux.conf` 混淆 |
| `setup` 已跟踪的密钥                                            | 见 P0-1                                      |
| `setup` 的 `a.md`、`plan.md`、`Pasted image.png`          | 用户文件，保持不动                           |

---

## 7. 不建议移植（明确跳过）

| 项                                                                                                             | 原因                                          |
| -------------------------------------------------------------------------------------------------------------- | --------------------------------------------- |
| `BTT.bttpreset`、`Default.bttpreset`                                                                       | macOS BetterTouchTool                         |
| `.yabairc`、`yabaigap/nogap`                                                                               | macOS yabai                                   |
| `raycast-scripts/`                                                                                           | macOS Raycast                                 |
| `smc-pstr`、`power.sh`                                                                                     | macOS SMC 电源                                |
| `.Xmodmap` / `.Xmodmap-cn`                                                                                 | X11 键盘映射，当前 GNOME/Wayland              |
| `i3/`、`polybar/`、`i3status/`、`alacritty/`                                                           | 当前 Wayland/GNOME，工具未安装；除非切 X11/i3 |
| `kitty/` 本体                                                                                                | 你用 Ghostty；只借色板/字体                   |
| `claude/`、`ccstatusline/`                                                                                 | 当前用 OpenCode/Codex；除非以后用 Claude Code |
| `joshuto/`、`lmk/`、`mutt/`、`pudb/`、`llpp.conf`                                                    | 对应工具未安装/非当前工作流                   |
| `omf/`                                                                                                       | OMF 生成状态，不是手写配置                    |
| `my-packages.txt`                                                                                            | Arch 包列表，setup 是 Ubuntu                  |
| `vimium-options.json`                                                                                        | 浏览器扩展，非开发环境                        |
| `bin/agent-browser-*`、`dart-structure-analyzer`、`pinchtab-up`、`fimg`、`ncon`、`ciu`、`imggen` | macOS/小众/依赖特定服务                       |
| `.config` OpenCode 的 board/memory/diagram/session-summary 插件                                              | 依赖 `~/base`、memory 工具或 macOS          |
| `.config` OpenCode 的 lmstudio/pcc/cliproxy provider、web/zai/board/memory MCP                               | 个人本地服务/模型                             |
| `.config` Codex 的 model/provider/approval/sandbox                                                           | 个人模型与安全策略                            |
| `.config` fish 的 LM Studio 路径、`fzf_key_bindings.fish` 坏软链                                           | macOS/失效                                    |

---

## 8. agent-tracker：特别说明

`.config` 的 agent-tracker 最近提交主要是：

- board panel / Apple Reminders / timeline；
- `~/base` 相关工作流；
- 少量 gofmt。

而 setup 的 vendored 版本包含**上游没有的 Linux 关键修复**：

- `startTask` 多任务覆盖 bug；
- `-quiet`；
- `clear_tasks`；
- dead-pane `delete_task`；
- WSL 通知；
- tmux server 重启清理；
- prune/reset 脚本。

**结论：不要用 `.config/agent-tracker` 覆盖 setup 的版本。**

只有在你确实需要 board/timeline 且愿意适配 `~/base`/macOS 时，才 cherry-pick 对应 UI 提交；否则保持现状。

---

## 9. 建议执行顺序

### 第一步：P0

1. P0-1 密钥与 `.gitignore`。
2. P0-2 Yazi 26 opener 语法 + `ya pkg upgrade`。

### 第二步：P1

3. P1-1 tmux 真彩色 + `allow-passthrough`（同时处理 zsh 的 TERM）。
4. P1-2 Ghostty 主题/字体。
5. P1-3 Codex `exec_timeout_ms` / `rmcp_client` / AGENTS 规则。
6. P1-4 OpenCode `tui.json` + 选择性 `cli.json`/`opencode.json`/AGENTS。
7. P1-5 agent-tracker PATH（注意冒号）。
8. P1-6 taplo.toml。
9. P1-7 setup.sh 增加 `build-essential` 和 `ya pkg upgrade`。
10. P1-8 docs Linux 版。

### 第三步：P2

11. P2-1 TPM resurrect/continuum（先评估与自定义 session_manager 冲突）。
12. P2-2 tmux 其余脚本。
13. P2-3 zsh 其余项。
14. P2-4 ~ P2-7 工具/文档/技能。

---

## 10. Review 决策表

请在每个条目的“决定”列勾选或备注。默认全部为“待定”。

| ID    | 项目                                       | 推荐      | 决定                          |
| ----- | ------------------------------------------ | --------- | ----------------------------- |
| P0-1  | 密钥与 `.gitignore` 安全模型             | ✅ 必须   | [✅] 移植　[ ] 跳过　[ ] 待定 |
| P0-2  | Yazi 26 opener 语法 + 插件升级             | ✅ 推荐   | [✅] 移植　[ ] 跳过　[ ] 待定 |
| P1-1  | tmux 真彩色 + `allow-passthrough`        | ✅ 推荐   | [✅] 移植　[ ] 跳过　[ ] 待定 |
| P1-2  | Ghostty 主题/字体（从 kitty）              | ✅ 推荐   | [✅] 移植　[ ] 跳过　[ ] 待定 |
| P1-3  | Codex exec timeout / rmcp / AGENTS         | ◐ 选择性 | [✅] 移植　[ ] 跳过　[ ] 待定 |
| P1-4a | OpenCode `tui.json`                      | ✅ 推荐   | [ ] 移植　[✅] 跳过　[ ] 待定 |
| P1-4b | OpenCode `cli.json` 选择性合并           | ◐ 选择性 | [ ] 移植　[✅] 跳过　[ ] 待定 |
| P1-4c | OpenCode `opencode.json` 选择性合并      | ◐ 选择性 | [ ] 移植　[✅] 跳过　[ ] 待定 |
| P1-4d | OpenCode `AGENTS.md` 通用规则            | ◐ 选择性 | [✅] 移植　[ ] 跳过　[ ] 待定 |
| P1-5  | zsh TERM / agent-tracker PATH              | ✅/◐     | [ ] 移植　[✅] 跳过　[ ] 待定 |
| P1-6  | taplo.toml                                 | ✅ 推荐   | [✅] 移植　[ ] 跳过　[ ] 待定 |
| P1-7  | setup.sh 工具链（build-essential/ya pkg）  | ◐ 选择性 | [ ] 移植　[✅] 跳过　[ ] 待定 |
| P1-8  | OpenCode memory 文档 Linux 版              | ◐ 建议   | [✅] 移植　[ ] 跳过　[ ] 待定 |
| P2-1  | tmux TPM resurrect/continuum               | ◐ 可选   | [ ] 移植　[✅] 跳过　[ ] 待定 |
| P2-2  | tmux 其余脚本/键位                         | ◐ 可选   | [ ] 移植　[ ] 跳过　[✅] 待定 |
| P2-3  | zsh opr/prompt/mappings                    | ◐ 可选   | [ ] 移植　[✅] 跳过　[ ] 待定 |
| P2-4  | bin 脚本（ai-agent/ask 等）                | ◐ 可选   | [ ] 移植　[✅] 跳过　[ ] 待定 |
| P2-5  | lazygit 主题合并                           | ◐ 可选   | [ ] 移植　[✅] 跳过　[ ] 待定 |
| P2-6  | find-skills                                | ◐ 可选   | [ ] 移植　[✅] 跳过　[ ] 待定 |
| P2-7  | setup README 扩展                          | ◐ 可选   | [✅] 移植　[ ] 跳过　[ ] 待定 |
| P2-8  | OpenCode autoupdate/compaction/permissions | ◐ 可选   | [ ] 移植　[✅] 跳过　[ ] 待定 |
| P2-9  | Codex features/TUI/notice                  | ◐ 可选   | [ ] 移植　[✅] 跳过　[ ] 待定 |
| P2-10 | setup 遗留 `tmux/.tmux.conf` 清理        | ◐ 可选   | [ ] 移植　[✅] 跳过　[ ] 待定 |

### 确认跳过（如果你同意，可在 review 时标注）

- [ ] BTT / yabai / raycast / `.Xmodmap` / i3 / polybar / alacritty / kitty 本体 / claude / ccstatusline / joshuto / lmk / mutt / pudb / llpp / omf / my-packages / vimium
- [ ] `.config` OpenCode 的 board/memory/diagram/session-summary 插件
- [ ] `.config` OpenCode 的 provider/MCP/agents 个人配置
- [ ] `.config` Codex 的 model/provider/approval/sandbox
- [ ] 上游 agent-tracker 的 board/timeline/reminders
- [ ] `.config` fish 的 LM Studio 路径 / 坏软链

---

## 11. 附录

### 11.1 关键文件路径

| 项            | setup                            | .config                       |
| ------------- | -------------------------------- | ----------------------------- |
| tmux          | `setup/.tmux.conf`             | `.config/.tmux.conf`        |
| tmux 脚本     | `setup/tmux/scripts/`          | `.config/tmux/scripts/`     |
| tmux 状态     | `setup/tmux/tmux-status/`      | `.config/tmux/tmux-status/` |
| zsh           | `setup/.config/zsh/`           | `.config/zsh/`              |
| fish          | `setup/.config/fish/`          | `.config/fish/`             |
| yazi          | `setup/.config/yazi/`          | `.config/yazi/`             |
| opencode      | `setup/.config/opencode/`      | `.config/opencode/`         |
| codex         | `setup/.codex/`                | `.config/codex/`            |
| agent-tracker | `setup/.config/agent-tracker/` | `.config/agent-tracker/`    |
| ghostty       | `setup/.config/ghostty/`       | 无（用 kitty）                |
| kitty         | 无                               | `.config/kitty/`            |
| skills        | 无                               | `.config/agents/skills/`    |
| docs          | `setup/docs/`                  | `.config/docs/`             |

### 11.2 复现对比的命令

```bash
# 镜像配置对比
diff -rq setup/.config .config \
  --exclude=.git --exclude=node_modules --exclude=bin --exclude=run \
  --exclude=.build --exclude=__pycache__ --exclude='*.pyc'

# 关键文件 diff
diff -u setup/.tmux.conf .config/.tmux.conf
diff -u setup/.config/zsh/env.zsh .config/zsh/env.zsh
diff -u setup/.config/opencode/cli.json .config/opencode/cli.json
diff -u setup/.codex/config.toml .config/codex/config.toml
diff -u setup/.config/yazi/yazi.toml .config/yazi/yazi.toml
```

### 11.3 路径适配（从 `.config` 搬到 setup 时）

| `.config` 里的路径            | setup 对应路径 / 处理                                     |
| ------------------------------- | --------------------------------------------------------- |
| `~/.config/tmux/...`          | `~/.setup/tmux/...`（setup 的 tmux 脚本目录）           |
| `~/.config/agent-tracker/...` | `~/.config/agent-tracker/...`（由 setup.sh 软链到仓库） |
| `~/.config/opencode/...`      | `~/.config/opencode/...`（由 setup.sh 软链）            |
| `~/.codex/...`                | `~/.codex/...`（config/AGENTS/notify 由 setup.sh 软链） |
| `~/.config/zsh/...`           | `~/.config/zsh/...`（setup 已有）                       |
| `/Users/david/...`            | **不要照搬**，改为 `$HOME/...` 或 Linux 实际路径  |
| `~/base/...`                  | setup 没有对应目录，相关插件/面板不要移植                 |
| `/opt/homebrew/...`           | Linux 用 `/home/linuxbrew/.linuxbrew/...` 或 PATH 查找  |

### 11.4 风险与回滚

- 所有建议都是配置/脚本级改动，建议**逐项小提交**，不要一次全搬。
- 修改 `.tmux.conf` / zsh / opencode / codex 后，先在独立 tmux server 或新会话验证，再应用到当前会话。
- 涉及密钥的改动（P0-1）需要**轮换**，不是只改 `.gitignore`。
- Yazi/tmux/OpenCode/Codex 的配置值对版本敏感，移植前先记录当前版本。
- 回滚方式：使用 git diff / 备份文件；涉及 `~/.config` 的改动由 `setup.sh` 软链管理，回滚仓库文件即可。

---

## 12. 执行记录（2026-12-22）

### 12.1 已执行

| ID | 决策 | 执行结果 |
|---|---|---|
| P0-1 | 移植 | 已更新 `.gitignore`；已 `git rm --cached` 移除 `.codex/auth.json`、`.config/opencode/service.json`、`.npmrc`、`jiekouai.key`（工作区文件保留）。**如曾 push，请轮换密钥。** |
| P0-2 | 移植 | 已同步 `.config/yazi/yazi.toml`/`package.toml` 与插件；已运行 `ya pkg upgrade` 成功（插件/package 更新到当前最新）。`init.lua` 的 `separator_style` 未改（可选外观项）。 |
| P1-1 | 移植 | `.tmux.conf` 已改为 `tmux-256color` + `*256col*:Tc`，并启用 `allow-passthrough on`。`mouse` 保持 `off`。 |
| P1-2 | 移植 | `.config/ghostty/config` 已加入 SauceCodePro Nerd Font 16 与 kitty Dracula 色板；`ghostty +validate-config` 通过。 |
| P1-3 | 移植 | `.codex/config.toml` 增加 `exec_timeout_ms = 900000`、`rmcp_client = true`；`.codex/AGENTS.md` 已合并通用编码/工作风格规则（保留 tracker 集成）。 |
| P1-4d | 移植 | 新增 `.config/opencode/AGENTS.md`（通用工作风格 + 编码规则 + Code Mode null guard）。 |
| P1-6 | 移植 | 新增 `setup/taplo.toml`。 |
| P1-8 | 移植 | 新增 `docs/opencode-memory-management.md`（Linux 版，含当前 v2 数据路径）。 |
| P2-7 | 移植 | 扩展 `README.md`，补充安装、目录结构、agent-tracker/OpenCode/Codex、tmux 键位和 docs 链接。 |

### 12.2 已跳过

P1-4a、P1-4b、P1-4c、P1-5、P1-7、P2-1、P2-3、P2-4、P2-5、P2-6、P2-8、P2-9、P2-10。

> 注意：P1-5（zsh `TERM`/PATH）被跳过，因此 zsh 的 `TERM=screen-256color` 仍未删除；当前登录 shell 是 bash，暂不影响。若以后使用 zsh + `tmux-256color`，建议再处理。

### 12.3 待定

- P2-2（tmux 其余脚本/键位）：保持待定，未执行。

### 12.4 验证

- TOML 解析：`taplo.toml`、`.config/yazi/yazi.toml`、`.config/yazi/package.toml`、`.codex/config.toml` 全部通过。
- Ghostty：`ghostty +validate-config` 通过。
- tmux：新 server 加载 `.tmux.conf` 成功，`default-terminal=tmux-256color`、`allow-passthrough=on`、`*256col*:Tc` 生效。
- Yazi：`ya pkg upgrade` 成功；`yazi.toml` 与 `.config` 一致，插件已更新。
- Secrets：`git ls-files` 不再包含 `.codex/auth.json`、`.config/opencode/service.json`、`.npmrc`、`*.key`。

---

**文档状态：已按 2026-12-22 决策执行；P2-2 仍待定。**
