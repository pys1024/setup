# Codex

配置目录：`~/.codex`（仓库中软链 `config.toml`、`AGENTS.md`、`notify.py`；
`auth.json` 是本地密钥，忽略不跟踪）。

## 1. 文件

```text
.codex/
├── config.toml   # 模型/provider/MCP/notify/超时/TUI/features
├── AGENTS.md     # tracker 调用约定 + 通用编码/工作风格规则
├── notify.py     # Codex turn 结束 → agent-tracker finish_task
└── auth.json     # 本地认证（忽略，不提交）
```

## 2. config.toml 主要配置

### 2.1 模型与执行

```toml
personality = "pragmatic"
model_provider = "segate"
model_reasoning_effort = "low"
approval_policy = { granular = { sandbox_approval = false, rules = false, mcp_elicitations = false, request_permissions = false, skill_approval = false } }
sandbox_mode = "danger-full-access"
model = "deepseek-v4-flash"
model_catalog_json = "/home/pys1024/.codex/models.json"
notify = ["/usr/bin/python3", "/home/pys1024/.codex/notify.py"]
exec_timeout_ms = 900000
rmcp_client = true
```

- `exec_timeout_ms = 900000`：15 分钟超时（本轮新增）；
- `rmcp_client = true`：启用 RMCP 客户端（本轮新增）；
- `approval_policy` 全部 granular=false；`sandbox_mode=danger-full-access`
  （个人环境策略，注意安全）；
- `model_catalog_json` 指向本机 `models.json`。

### 2.2 Providers

| provider | base_url | 认证 |
|---|---|---|
| `segate` | `http://192.168.1.100/v1` | `requires_openai_auth = true`（本地内网） |
| `deepseek` | `https://api.deepseek.com` | env `DEEPSEEK_API_KEY` |
| `opencode` | `https://opencode.ai/openai/v1` | env `OPENCODE_API_KEY` |
| `google` | `https://generativelanguage.googleapis.com/v1beta/openai/` | env `GOOGLE_API_KEY` |

`segate` 里还有被注释的 `http://127.0.0.1:4080/v1`。

### 2.3 Projects trust

`[projects."..."]` 列出的目录为 `trust_level = "trusted"`，包括
`/home/pys1024`、当前 setup 仓库、`segate-node-1.0`、`/home/pys1024/tmp`。

### 2.4 TUI / 插件 / 其他

- `[tui]`：`status_line` 包含 model/context/tokens/run-state/permissions/approval/
  codex-version；`pet="codex"`、`status_line_use_colors=true`；
- `[tui.model_availability_nux]`：`gpt-5.6-sol`/`gpt-6.1-sol` 计数；
- `[plugins]`：`github@openai-curated`、`codex-app-tools@openai-bundled`、
  `visualize@openai-bundled` 启用；
- `[notice.model_migrations]`：`gpt-5.4 = gpt-5.6-terra`；
- `[desktop]`：steer/steps_commands/locale zh-CN/browser full url/avatar 等；
- `[marketplaces.openai-bundled]`：本地 bundled marketplace 路径；
- `[features]`：`local_thread_store_compression=false`、
  `api_key_model_discovery=false`、`daemon_auto_start=false`。

### 2.5 MCP

```toml
[mcp_servers.email]
url = "http://127.0.0.1:4090/mcp"
startup_timeout_ms = 30000
tool_timeout_sec = 180
default_tools_approval_mode = "approve"

[mcp_servers.cua_repl]
command = "/usr/lib/chatgpt/ChatGPT"
enabled = false

[mcp_servers.tracker]
command = "/home/pys1024/.config/agent-tracker/bin/tracker-mcp"
startup_timeout_ms = 20000
```

- `email`：需要本地 `127.0.0.1:4090` 的 MCP 服务；
- `cua_repl`：禁用；
- `tracker`：agent-tracker MCP；需要先构建
  `~/.config/agent-tracker/bin/tracker-mcp`。

## 3. notify.py

触发链：Codex turn 结束 → 执行 `notify.py <JSON>`（JSON 由 Codex 传入）。

处理：

1. 仅处理 `type == "agent-turn-complete"`；
2. 从 `last-assistant-message` 取摘要，`input_messages` 拼 body；
3. 解析 tmux target：
   - 优先 `TMUX_PANE`；
   - 否则父进程 tty → `tmux display-message -c /dev/<tty>`；
4. 写 `~/.config/agent-tracker/run/latest_notified.txt`（`M-m` 跳转用）；
5. 调用：
   ```bash
   ~/.config/agent-tracker/bin/agent tracker command \
     -session-id ... -window-id ... -pane ... \
     -summary "<assistant message>" finish_task
   ```
6. 若 tracker 不可用/命令失败：走系统通知回退（WSL 链/notify-send/tmux），
   避免 tracker 已经通知时重复。

> `config.toml` 的 `notify` 使用 `/usr/bin/python3`；如果路径不同请调整。

## 4. AGENTS.md

- 开头是 Agent tracker 约定：开始实质工作前调用
  `tracker_mark_start_working(summary, tmux_id)`；turn 结束时 notify.py 完成；
- 通用工作风格：简洁、歧义先问、不过度肯定、连续 3 次失败停下分析、编号选项；
- 编码规则：禁止改动说明式注释、重构清理死代码、diff 最小、移除临时脚手架、
  用 jq/yq/python3；
- Repository documentation：仓库行为/配置/脚本/快捷键变化时，同一次改动中更新
  对应文档（见仓库 `AGENTS.md`/`docs/maintenance.md`）。

## 5. 使用方式

- 在 tmux pane 中启动 Codex；MCP 工具会记录任务，turn 结束自动 finish；
- 修改 `config.toml` 后重启 Codex 会话以重新加载 MCP/notify/provider；
- 启用 email MCP：将 `[mcp_servers.email]` 保留并启动本地服务；不需要时删除/注释；
- 切换 provider/model：修改 top-level 或 `[model_providers.*]`，按需设置环境变量；
- 校验 TOML：
  ```bash
  python3 - <<'PY'
  import os, tomllib
  with open(os.path.expanduser("~/.codex/config.toml"), "rb") as f:
      tomllib.load(f)
  print("OK")
  PY
  ```

## 6. 安全/已知限制

- `auth.json` 本地忽略，不提交；如果曾 push，轮换凭据；
- `segate` 使用内网 `192.168.1.100`；离开该网络不可用；
- `sandbox_mode=danger-full-access` + `approval_policy` 全 false 是宽松策略，
  注意命令风险；
- `[desktop]`/`marketplaces` 等字段依赖 Codex 版本/本机安装；
- `notify.py` 的 `ps -o tty=` 回退在没有 tty 的环境中可能找不到 tmux target，
  此时不会记录任务完成（不会报错）。
