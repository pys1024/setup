# OpenCode

配置目录：`~/.config/opencode`（软链到仓库 `.config/opencode`）。

## 1. 文件结构

```text
.config/opencode/
├── opencode.jsonc              # 主配置：plugins/provider/MCP/permissions
├── cli.json                    # CLI/TUI 终端偏好与 keybinds
├── opencode-notifier.json      # opencode-notifier 插件配置
├── AGENTS.md                   # 全局规则（所有会话生效）
├── agents/update-commit-agent.md
├── commands/update-commit.md
├── skills/update-commit/SKILL.md  # 全局 skill（~/.config/opencode/skills）
├── plugins/agent-tracker/
│   ├── server.ts               # 服务端插件
│   └── tui.ts                  # TUI bridge
├── oh-my-openagent.json        # 配置存在，但 plugin 当前被注释（未启用）
├── service.json                # 本地密钥，忽略，不跟踪
├── package.json/package-lock/bun.lock/node_modules  # 依赖/锁/安装目录
└── opencode-notifier-state.json # 运行状态，忽略
```

## 2. `opencode.jsonc`

### 2.1 插件

当前启用的 `plugins`：

- `superpowers@git+https://github.com/obra/superpowers.git`
- `@mohak34/opencode-notifier@latest`
- `oh-my-openagent@latest` **被注释**，未启用（`oh-my-openagent.json`
  仅保留配置）。

本地插件 `plugins/agent-tracker/` 会自动加载（见第 6 节）。

### 2.2 权限

```jsonc
"permissions": [
  { "action": "external_directory", "resource": "*", "effect": "allow" }
]
```

外部目录访问默认直接允许，不弹确认（`external_directory` / `read` / `edit` 按路径规则
匹配；如需恢复确认，可改为 `ask`）。其他权限按 OpenCode 默认/插件行为。

### 2.3 MCP

```jsonc
"mcp": {
  "servers": {
    "remote-email": {
      "type": "remote",
      "url": "http://127.0.0.1:4090/mcp",
      "disabled": true
    },
    "local-email": {
      "type": "local",
      "command": ["email-mcp"],
      "environment": {},
      "disabled": true
    }
  }
}
```

两个 email MCP 均处于 disabled；需要时改 `disabled: false` 并确保本地服务/命令存在。

### 2.4 Provider

```jsonc
"providers": {
  "segate": {
    "package": "@opencode/ai/providers/openai-compatible/responses",
    "name": "SEGate",
    "settings": {
      "baseURL": "http://10.18.68.250:4080/v1",
      "apiKey": "{env:SEGATE_API_KEY}"
    },
    "models": {
      "deepseek-v4-flash": { ... },
      "deepseek-v4-pro": { ... },
      "models-gemini-3.8-flash": { ... }
    }
  },
  "my-gpt": {
    "package": "@opencode/ai/providers/openai/responses",
    "name": "My OpenAI GPT",
    "settings": {
      "baseURL": "https://api.openai.com/v1",
      "apiKey": "{env:OPENAI_API_KEY}"
    },
    "models": {
      "gpt-6.3-astra": { ... },
      "gpt-6.2-astra": { ... },
      "gpt-5.3-codex": { ... }
    }
  }
}
```

模型限制：上下文 1000000、输出 16384。 Provider 的 `apiKey` 使用 OpenCode V2 的
`{env:VARIABLE}` 变量替换读取环境变量：`segate` 使用 `SEGATE_API_KEY`，`my-gpt` 使用
`OPENAI_API_KEY`。不要将真实 key 写入仓库或本地跟踪配置；启动 OpenCode 的 shell/服务环境
需预先导出对应变量（例如在本地未跟踪环境文件中 `export OPENAI_API_KEY=...`）。

## 3. `cli.json`

当前值：

- `theme.name = "opencode"`
- `diffs.wrap = "word"`、`diffs.view = "auto"`
- `session.sidebar = "auto"`、`scrollbar = true`、`thinking = "show"`
- `animations = true`、`mouse = true`
- `scroll.speed = 3`、`acceleration = false`
- `attention.notifications = true`、`sound = true`、`volume = 0.4`、
  `sound_pack = "opencode.default"`、`sounds.error = "./sounds/error.mp3"`
- `prompt.image_preview = true`
- `leader.timeout = 2250`
- `tabs.indicators = "status"`、`scope = "cwd"`、`layout = "horizontal"`

键位：

| 配置项 | 值 |
|---|---|
| leader | `ctrl+z` |
| command palette | `ctrl+p` |
| session.tab.next | `ctrl+tab, alt+down` |
| session.tab.previous | `ctrl+shift+tab, alt+up` |
| session.tab.select.1/2 | `ctrl+1/2, <leader>1/2` |
| session.tab.close | `ctrl+w, <leader>w` |
| session.tab.reopen | `ctrl+shift+t` |
| input.delete.word.backward | `ctrl+backspace, alt+backspace` |

> 按决策，上游 `.config/opencode/tui.json` 和 `.config` 的 `cli.json` 值未合并；
> 本仓库没有 `tui.json`。

## 4. `opencode-notifier.json`

控制系统通知/声音：

- 总开关：`sound: true`、`notification: true`、`bell: false`
- `timeout: 36000`、`showProjectName`、`showSessionTitle`、`showIcon`
- `suppressWhenFocused: true`（聚焦时抑制）
- `enableOnDesktop: false`
- `notificationSystem: "osascript"`（macOS 默认；Linux 下由插件自身分发逻辑处理）
- 事件级开关：`permission`/`complete`/`error`/`question` 等；`subagent_complete`/`user_cancelled` 更安静
- `messages` 模板可自定义；`command` 自定义命令默认禁用

与 agent-tracker 的关系：OpenCode 完成时 opencode-notifier 发通知；
agent-tracker 插件用 `finish_task -quiet` 避免重复通知。

## 5. `AGENTS.md`

全局规则（`~/.config/opencode/AGENTS.md`）：

- Working style：简洁回答、歧义时先问、不要过度吹捧、连续 3 次失败停下分析、保留精确技术术语；
- Coding rules：禁止改动说明式注释、重构清理 dead code、diff 最小、移除临时脚手架、用 jq/yq/python3；
- Code Mode 中对可能为 null/undefined 的值使用 `?.` 或先判断，避免链式属性访问；
- Repository documentation：仓库代码/配置/脚本/命令/路径/快捷键变化时，同一次改动中
  更新对应文档（见仓库 `AGENTS.md`/`docs/maintenance.md`）。

## 6. `plugins/agent-tracker`

详见 [agent-tracker.md](./agent-tracker.md#5-opencode-集成)。摘要：

- `server.ts` 监听 `session.execution.started/succeeded/failed/interrupted`；
- `tui.ts` 把 session→pane 注册写入 `~/.local/state/op/ses_*`；
- 开始 → `start_task`；成功/失败/中断 → `finish_task -quiet`/`delete_task`；
- 跳过子 session；event id 去重；注册文件重试；
- `AGENT_TRACKER_DEBUG=1` 写 `/tmp/agent-tracker-plugin.log`。

## 7. Global Skills、Agents 与 Commands

### 全局 skills 管理

- OpenCode 全局 skill 目录：`~/.config/opencode/skills`（本仓库
  `.config/opencode/skills` 经 `~/.config/opencode` 软链全局可用）；
- 仓库维护 skill 清单 `provision/manifests/skills.tsv`，每行包含
  `id/scope/source/default/required/description`；`setup.sh` 的默认分组 `skills`
  读取清单，校验每个 skill 的 `SKILL.md`（frontmatter 需有 `name` 与
  `description`），并在目标缺失时把仓库源目录软链/安装到
  `~/.config/opencode/skills/<id>`；
- 当前清单只有 `update-commit`：
  - 源文件：`.config/opencode/skills/update-commit/SKILL.md`；
  - 全局安装路径：`~/.config/opencode/skills/update-commit/SKILL.md`；
  - 功能：根据 HEAD 真实改动更新提交说明，只 amend message、保留 `Change-Id`
    等 trailer，与 `/update-commit` command/subagent 互补；
- 新增 skill 时：在 `.config/opencode/skills/<id>/SKILL.md` 写 frontmatter
  `name`/`description` 与说明，在 `provision/manifests/skills.tsv` 加一行，运行
  `./setup.sh --only skills`（或默认 `./setup.sh`）即可全局安装；完整步骤见
  [`development.md`](./development.md#31-新增一个全局-opencode-skill)；
- 查看清单：`./setup.sh --allow-unsupported --list-skills`；报告 Tools 表显示
  `skill:<id>` 状态/路径。

### `update-commit-agent`

- 类型：subagent；
- 描述：根据 HEAD 当前 commit 的真实改动更新提交说明，只允许 amend，保留 `Change-Id` 等 trailer；
- 权限：只允许读/glob/grep 与特定 git 只读命令；`git commit --amend --only` 为 ask；写文件/shell 大多 deny；
- 规则：读取 `git log -1`、`git show --stat`，必要时展开 diff；中文 Conventional Commit 标题 + 中文正文；保留 trailer；工作区/暂存区有改动时提示风险；merge commit 先确认。

### `/update-commit`

```text
/update-commit [额外要求]
```

调用 `update-commit-agent` 更新 HEAD 提交说明。不会修改代码/文档内容。

## 8. 使用方式

- Bash 中 `oc` 是 `opencode` 的别名；
- 可选 zsh 函数：`op`（临时 `OPENCODE_CONFIG_DIR` 启动）、`se`（`--agent Search`）、
  `co`（Codex 临时 home/overlay）；当前登录 shell 是 bash；
- 在 tmux 的 pane 中运行 OpenCode，TUI bridge 才能注册 pane，agent-tracker 才能
  记录任务；
- PowerShell/插件加载日志：
  ```bash
  ls ~/.local/share/opencode/log/
  tail -f ~/.local/share/opencode/log/opencode.log
  # 或
  opencode api get /api/info
  ```
- 如果配置修改未热加载：由于 `~/.config/opencode` 是软链，日志里可能看到
  `inotify_add_watch ... Not a directory`；可执行：
  ```bash
  opencode service restart
  ```
  （或 `/reload`）。

## 9. 安全/已知限制

- `service.json` 被 `.gitignore` 忽略；不要提交；
- `opencode.jsonc` 中的 provider key 目前内联，注意保护；
- email MCP 默认 disabled；
- board/memory/diagram/session-summary 等上游插件依赖 `~/base`/macOS，未移植；
- 按决策未合并上游 `tui.json`/`cli.json`/`opencode.json` 的其余值。
