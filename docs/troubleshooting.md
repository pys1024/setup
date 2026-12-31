# 故障排查

## 0. 快速诊断

```bash
# 服务/状态
systemctl --user status agent-tracker-server.service
journalctl --user -u agent-tracker-server.service -n 80 --no-pager
~/.config/agent-tracker/bin/agent tracker state

# 二进制
ls -l ~/.config/agent-tracker/bin/

# 配置校验
ghostty +validate-config --config-file="$HOME/.config/ghostty/config"
python3 - <<'PY'
import os, tomllib
for p in [os.path.expanduser("~/.codex/config.toml"), os.path.expanduser("~/.config/yazi/yazi.toml")]:
    with open(p, "rb") as f:
        tomllib.load(f)
print("TOML OK")
PY
```

## 1. agent-tracker 服务/任务

### 服务不是 active 或 socket 不存在

```bash
# 是否已构建
ls -l ~/.config/agent-tracker/bin/tracker-server

# 重构建
cd ~/.config/agent-tracker && ./install.sh

# 重启/启用
systemctl --user daemon-reload
systemctl --user enable --now agent-tracker-server.service
systemctl --user restart agent-tracker-server.service

# socket 应在
ls -l "$XDG_RUNTIME_DIR/agent-tracker.sock"
# 或 /run/user/$(id -u)/agent-tracker.sock
```

- 非 systemd 环境：手动运行
  `~/.config/agent-tracker/bin/tracker-server`。
- 如果 `setup.sh` 跳过了构建：安装 Go 后重新运行 `./setup.sh` 或
  `cd ~/.config/agent-tracker && ./install.sh`。
- 服务日志里出现 `no current client` 已忽略；若仍有其他错误看 journal。

### `agent` 命令找不到

`agent` 不在 PATH 中（P1-5 的 agent-tracker PATH 改动被跳过）。使用绝对路径：

```bash
~/.config/agent-tracker/bin/agent tracker state
```

或在你的 shell 配置里自行添加：

```bash
export PATH="$HOME/.config/agent-tracker/bin:$PATH"
```

### 任务不出现 / 不刷新

1. 检查服务：`systemctl --user is-active agent-tracker-server`；
2. 检查当前 pane 的 ID：`tmux display-message -p '#{session_id}:::#{window_id}:::#{pane_id}'`；
3. 手动测试：
   ```bash
   A=~/.config/agent-tracker/bin/agent
   $A tracker command -session-id ... -window-id ... -pane ... \
     -summary "test" start_task
   $A tracker state
   ```
4. 检查 tmux hooks 是否加载：`tmux show-hooks -g | grep -E 'after-select|pane-exited|session-created'`；
5. 如果刚修改 tmux 配置：`tmux source-file ~/.tmux.conf`。

### Goals/todos 不显示 / work-status 为空

`agent tmux work-status` 的 goal 标签显示 `⌖ goal path › thread name`，没有
goal 时回退到 thread/draft 名称；只有当前窗口完全没有 thread/draft 时才没有
`⌖`。完整工作流和键位见 [goals-todos.md](./goals-todos.md)。如果整行为空：

1. 确认当前模式是 `*+work`（`right-status.sh status`；默认 `plain` 不显示
   work-status 行）：
   ```bash
   ~/.setup/tmux/tmux-status/right-status.sh status
   ~/.setup/tmux/tmux-status/right-status.sh byobu+work   # 或 plain+work 等
   ```
2. 检查当前窗口的 thread/goal：
   ```bash
   A=~/.config/agent-tracker/bin/agent
   $A goal list
   $A goal current-thread
   ```
   - 有 thread 但没有 goal 时显示 thread 名；
   - 没有 thread 时用 `$A goal set-goal-current --name "..." --goal <id>` 或
     palette `M-r` 创建；已有 thread 改名用 `$A goal rename-current --name "..."`；
3. 检查 todo：
   ```bash
   $A todos --window @0 --open
   ```
   - setup 没有 `agent todos add` CLI；用 `M-t` → `a` 添加；
   - todo 必须在当前 window scope（不是 global）才会出现在该窗口的 work-status；
4. `last user message` 为空：检查 `~/.local/state/op/lastmsg_<window>`；setup 的
   OpenCode 插件目前不写它，属于已知限制；
5. `agent` work 状态为空：`agent start` 注册表里没有当前窗口的 agent 记录；
   普通窗口正常为空；
6. `agent` 模式的 right-status 不显示 goals/todos/tracker 任务摘要：它只显示
   `agent-config.json` 的 `status_right` 模块（Linux 已支持 CPU/network/IP/RAM/
   memory 与 load/disk/battery/uptime，另有 host/jobs/scratch）；tracker 任务看
   session/window 图标或 palette Tracker，goals/todos 看 `*+work` 行。

### status-right 的 CPU/网络/内存/系统模块为空

- 确认 tmux 模式是 `agent` 或 `agent+work`：
  `~/.setup/tmux/tmux-status/right-status.sh status`；
- 用 `M-s` → `Bottom-right Status` 打开对应模块，或检查
  `~/.config/agent-tracker/agent-config.json` 的 `status_right`（缺省键默认开启）；
- Linux CPU 首次调用只建立 `/proc/stat` 基线，下一次刷新（≥250ms）才显示；
- Linux 内存缓存在 `/tmp/tmux-mem-usage.json`，每 15 秒由内置采集刷新；确认
  `tmux list-panes` 与 `ps` 可用；`ram` 直接读取 `/proc/meminfo`；
- `ip` 取默认路由接口的 IPv4；无默认路由时回退首个非回环物理接口，无地址时隐藏；
- `battery` 在无电池硬件的机器上自动隐藏；`disk` 默认检查 `/`，可用
  `MONITORED_DISK` 指定挂载点；`load`/`uptime` 读取 `/proc/loadavg` 与
  `/proc/uptime`；
- 手动验证：
  ```bash
  ~/.config/agent-tracker/bin/agent tmux right-status 200 black dev 0 %0 @0
  cat /tmp/tmux-mem-usage.json 2>/dev/null
  ```

### 浏览器控制 / 剪贴板 / LLM quotas 在 Linux 不可用

- `agent browser`：`npx playwright install chromium` 或安装系统 Chromium/Chrome；
  Linux 使用 CDP 控制标签，需可用的图形显示环境；
- 剪贴板：Linux 需要 `xclip`/`xsel`（X11）或 `wl-clipboard`（Wayland）；检查
  `DISPLAY`/`WAYLAND_DISPLAY`，`agent clip pull/push` 的远端主机需有
  `pbpaste`/`pbcopy`；
- LLM quotas：在环境中导出 `ZAI_API_KEY`/`CLIPROXY_MANAGEMENT_KEY`，或写入
  `~/.config/setup/secrets.env`（格式 `KEY=value`）；macOS 才回退 Keychain；
- OpenCode session 查询需要 `sqlite3` CLI（apt 清单已包含，可 `./setup.sh --only system`）。

### Activity Monitor 打开后停在 Loading / 内存或网络为空

Linux 下 Activity Monitor 使用 `procps` 的 `ps` 和 `iproute2` 的 `ss`：

```bash
command -v ps ss tmux
ss -tinp | head            # 每进程 TCP 字节计数
ss -lntup | head           # 监听端口及 PID
~/.config/agent-tracker/bin/agent palette --mode activity
```

- 确认二进制已重新构建：`cd ~/.config/agent-tracker && ./install.sh`；
- 重新运行 provisioning 可补齐 `iproute2`：`./setup.sh --only system`；
- 底部若显示 `network data unavailable` / `port data unavailable`，检查 `ss` 是否可执行
  以及当前用户是否能读取目标进程的 socket 信息（其他用户进程通常需要 root）；
- 底部若显示 `Window too small`，扩大终端或 tmux popup（面板至少约 72 列 ×
  14 行）；
- 面板内按 `a` 可切换 all / 仅 tmux 进程；按 `j`/`k` 按网络上下行排序，按 `o` 按端口
  排序。

### 幽灵任务 / 旧任务残留

```bash
# 手动清理全部任务
~/.config/agent-tracker/bin/agent tracker command clear_tasks

# 清理死 pane 任务
~/.setup/tmux/scripts/prune_tracker_tasks.sh

# 新 tmux server 应自动 reset；确认 tmux 选项
tmux show-options -gqv @agent_tracker_server_id
```

如果服务重启后旧任务仍在：检查是否连到同一个 socket/服务，以及
`reset_tracker_on_new_server.sh` 是否在 `session-created` hook 中。

### 通知不弹 / 重复通知

- 检查 systemd 注入的 D-Bus：
  ```bash
  systemctl --user show agent-tracker-server -p Environment --value
  # 期望 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus
  ```
- 手动测试：`notify-send "test" "hello"`；
- 打开/关闭 tracker 通知：`~/.config/agent-tracker/bin/agent tracker command notifications_toggle`；
- 检查 `settings.json` 中 `notifications_enabled`；
- OpenCode 插件用 `finish_task -quiet`（避免和 opencode-notifier 重复）；
- 查看 journal 是否有 `notification error`。

### WSL 通知

当前机器不是 WSL，但如迁移到 WSL：

```bash
# 检查 WSL/Windows interop
echo "$WSL_DISTRO_NAME $WSL_INTEROP"
command -v powershell.exe
ls /mnt/c

# 可用通知工具
command -v notify-send notify-send-wsl wsl-notify-send.exe

# notify-send-wsl 安装（可选）
npm install -g @dbalabka/notify-send-wsl

# 手动测试
notify-send-wsl "test" "hello"
powershell.exe -NoProfile -Command "Write-Output ok"
```

- 无 D-Bus 时原生 `notify-send` 会被跳过；
- 没有 `notify-send-wsl` 时会尝试 `wsl-notify-send.exe`，再回退 PowerShell toast；
- PowerShell toast 依赖 WSL interop；若 interop 被禁用，只能安装/使用其他回退或 tmux 提示。

## 2. OpenCode

### 插件没有加载 / 不更新任务

```bash
# 查看日志中的插件加载/错误
tail -n 300 ~/.local/share/opencode/log/opencode.log | grep -iE 'plugin|agent-tracker|error'
```

- 确认文件存在：`~/.config/opencode/plugins/agent-tracker/{server,tui}.ts`；
- `server.ts` 在服务端日志应有 `loading plugin`；
- `tui.ts` 需要 OpenCode TUI 在 tmux pane 中运行才会写
  `~/.local/state/op/ses_*`；
- 调试：设置 `AGENT_TRACKER_DEBUG=1` 后重启 OpenCode，查看
  `/tmp/agent-tracker-plugin.log`；
- 如果看到 `inotify_add_watch on '/home/pys1024/.config/opencode' failed:
  Not a directory`，这是 `~/.config/opencode` 是软链导致的 watcher 限制；
  配置修改后可用：
  ```bash
  opencode service restart
  ```
  或 `/reload`。
- `opencode api get /api/info` 可确认服务运行。

### Provider / MCP / 任务问题

- `opencode.jsonc` 的 provider 配置：当前 `segate` baseURL 是内网地址；不在该网络
  会连接失败；
- email MCP 默认 `disabled: true`；需要时改 `false` 并确保
  `127.0.0.1:4090` 或 `email-mcp` 可用；
- 全局规则 `AGENTS.md` 已加载；如未生效，新开会话或重启服务；
- `service.json` 被忽略，若本地缺失不影响配置解析。

## 3. Codex

### MCP tracker / notify 不工作

```bash
# 检查二进制路径
ls -l ~/.config/agent-tracker/bin/tracker-mcp

# 校验 config.toml
python3 - <<'PY'
import os, tomllib
with open(os.path.expanduser("~/.codex/config.toml"), "rb") as f:
    tomllib.load(f)
print("OK")
PY

# 手动测试 notify.py
python3 ~/.codex/notify.py '{"type":"agent-turn-complete","last-assistant-message":"done","input_messages":["test"]}'
```

- 修改配置/二进制后需要**重启 Codex 会话**（MCP/notify 在启动时加载）；
- `[mcp_servers.tracker]` 的 `command` 路径必须存在；
- `notify.py` 通过 `TMUX_PANE` 或父进程 tty 找 tmux target；不在 tmux 中时不会记录；
- `auth.json` 被忽略；如果是从旧仓库克隆，需要按本机登录方式重新生成/拷贝；
- provider 的 `env_key`（DEEPSEEK_API_KEY/OPENCODE_API_KEY/GOOGLE_API_KEY）需在环境中设置；
- `segate` 的 `base_url` 是内网 `192.168.1.100`；不可达时切换 provider/model。

### email MCP

`mcp_servers.email` 指向 `http://127.0.0.1:4090/mcp`；需要本地服务运行且
approval 策略为 `approve`。不需要时可删除/注释该 section。

## 4. tmux

### 配置不生效 / 报错

```bash
# 先验证配置能否加载（独立 server）
TMUX_TMPDIR=/tmp/tmux-check tmux -f ~/.tmux.conf new-session -d -s check
TMUX_TMPDIR=/tmp/tmux-check tmux show-options -g default-terminal
TMUX_TMPDIR=/tmp/tmux-check tmux kill-server

# 应用到已有 server
tmux source-file ~/.tmux.conf
```

- prefix 是 `C-x`，不是 `C-b`/`C-s`；
- `M-1..9` 是选择 pane；`M-!..(` 才是 window；
- `M-b` / `M-f` 不绑定，保留给 shell/readline 等终端快捷键；
  unread 切换用 `Prefix u`，pane 最大化用 `Prefix z`；
- 如果之前加载过旧配置，`source-file` 不会移除已存在的旧 root 绑定；可执行
  `tmux unbind -T root M-b; tmux unbind -T root M-f` 或重启 tmux server；
- 鼠标默认关闭：`Prefix M` 打开、`Prefix m` 关闭；
- 若 `default-terminal` 真彩色不生效，检查 shell 中是否有
  `export TERM=screen-256color`（zsh `env.zsh` 中仍有，P1-5 被跳过）。

### 状态栏图标不显示

```bash
# 手动刷新缓存并检查
rm -f /tmp/tmux-tracker-cache.json
~/.setup/tmux/tmux-status/tracker_cache.sh
cat /tmp/tmux-tracker-cache.json | jq . 2>/dev/null | head
~/.setup/tmux/tmux-status/session_task_icon.sh '#{session_id}' # 需真实 id
```

检查 `jq` 是否可用（脚本会尝试 `/home/linuxbrew/.linuxbrew/bin/jq`），以及
`agent` 是否可执行。

### 剪贴板复制/粘贴失败

- 脚本按 `pbcopy` → `wl-copy` → `xclip` → `xsel` → `powershell.exe` 选择；
  当前 Wayland 环境需 `wl-clipboard`（`wl-copy`/`wl-paste`）或 X11 下的 xclip/xsel；
- 测试：`which wl-copy wl-paste xclip xsel`；
- 粘贴：`tmux load-buffer` + `paste-buffer -p -d`，可从 tmux buffer 验证
  `tmux show-buffer`。

### right-status 模式

```bash
~/.setup/tmux/tmux-status/right-status.sh list
~/.setup/tmux/tmux-status/right-status.sh status
tmux show-options -gv status
tmux show-options -gv status-right
tmux show-options -gv 'status-format[0]'
```

- 默认 `plain`（host + 图标 + 时间，不含 rainbarf）；模式文件在
  `~/.config/tmux/right-status.mode`，env `TMUX_RIGHT_STATUS_MODE` 会覆盖文件；
- `rainbarf` 模式要求 `command -v rainbarf`；`byobu` 模式要求
  `command -v byobu-status`；`agent` 模式要求
  `~/.config/agent-tracker/bin/agent` 且 `agent-config.json` 中对应模块开启；
- `*+work` 模式第二行依赖 goals/todos/lastmsg/agent 数据；`lastmsg_*` 当前
  没有写入时该部分为空，属于正常现象；
- `minimal+work` 是非法组合；`minimal` 仍保留 hooks；
- 修改模式后未生效：确认 tmux server 在运行，或重新
  `tmux source-file ~/.tmux.conf`；`run-shell` 会在加载时重新应用。

### 未启用的脚本

`layout_builder.sh`、`move_session.sh`、`move_window_to_session.sh`、
`switch_session_by_index.sh`、`session_created.sh`、`pane_starship_title.sh`、
`ccusage-today.sh` 当前未绑定/未引用；不要以为改它们就会影响快捷键。详见
[tmux.md](./tmux.md#42-存在但当前未被-tmuxconf-绑定启用的脚本)。

## 5. Yazi

- 版本要求：当前 `Yazi 26.9.1`；opener 必须使用 `%s`/`%s1`/`%d1`，旧 `$@`/`$1`
  在新版可能失效；
- 插件升级：
  ```bash
  cd ~/.config/yazi
  ya pkg upgrade
  ```
  如果提示 `You have modified the contents of … plugin`，删除对应
  `plugins/<name>` 后重试，或从仓库重新同步；
- 检查 `yazi.toml`/`package.toml` TOML 语法：
  ```bash
  python3 - <<'PY'
  import os, tomllib
  for name in ("yazi.toml", "package.toml"):
      path = os.path.expanduser(f"~/.config/yazi/{name}")
      with open(path, "rb") as f:
          tomllib.load(f)
  print("TOML OK")
  PY
  ```
- 如果 Yazi 里 `o`/`Enter` 无反应，先检查 opener 语法与 `package.toml` 插件；
- 启动报 `Failed to parse config ... keymap.toml` / `must be 1-20 characters in kebab-case`：
  删除 `keymap.toml`/`theme.toml` 顶层 `"$schema"` 行（Yazi 26.9+ 不接受该键）；
- 旧版自定义 keymap 中的 `tasks_show`、`close_input`、`[completion]`、`help` 的
  `filter`、`shell --confirm`、`copy dirname` 等在当前 Yazi 26.9.1 已失效/更名；当前
  `keymap.toml` 只保留 `[mgr] prepend_keymap` 的最小增量，其余使用默认键位；
- Ranger 启动报 `FileNotFoundError: .../.sconfig/ranger/rc.conf`：已移除仓库
  `rc.conf` 对 `~/.sconfig/ranger/rc.conf` 的无条件 `source`；若本地需要私有覆盖请自行
  确认文件存在；
- Ranger 单键快捷键失效或需要再按一个键（如 `l` 不能进入目录、`t` 不能切换 tag）：
  Ranger keymap 不支持同一个键同时作为单键命令和前缀，新增 `lv`/`lq`/`to`/`tu` 等
  序列会覆盖原有 `l`/`t` 单键绑定；仓库现已恢复 Ranger 默认键位，只保留 `<C-g>` 与
  `gF` 两个不冲突扩展。

## 6. Ghostty

```bash
ghostty +validate-config --config-file="$HOME/.config/ghostty/config"
```

- 主题/字体修改后新窗口生效或 reload；
- `ctrl+tab`/`ctrl+shift+tab`/`ctrl+shift+t` 被主动 unbind，这是为了让
  OpenCode/TUI 收到按键；
- `alt+1..9`（含 `alt+digit_1..9`）被 unbind，避免多 tab 时 Ghostty 捕获
  `Alt+1..9`，从而让 tmux 的 `M-1..9` 选择 pane 生效；Ghostty tab 切换用
  `Ctrl-PageUp/PageDown` 或 `Ctrl-Shift-ArrowLeft/Right`；
- `alt+b`/`alt+f` 不被 Ghostty/tmux 拦截，保留给终端/readline；
- 新建 Ghostty tab 使用 `ctrl+shift+alt+t`；
- 字体缺失：运行 `./nerdfont/install.sh`（幂等比较内容，仅变化时 `fc-cache -f`）；
  WSL 还需确认 `/mnt/c/Windows/Fonts` 可写或出现 `NEEDS_USER_ACTION` 提示。

## 7. setup.sh / 软链 / 密钥

- `setup.sh` 是幂等 provisioning 入口（默认 ensure；`--update` 升级；`--dry-run`
  不落盘）；新架构/分组/镜像/代理见 [installation.md](./installation.md) 与
  [environment-inventory.md](./environment-inventory.md)；
- 旧目标备份统一在 `~/.local/state/setup/backups/<timestamp>/`（`home/...`、
  `etc/...` 相对路径；`SETUP_BACKUP_DIR`/`SETUP_STATE_BACKUP_DIR` 可覆盖），仓库根不再
  产生 `bak_*` 目录；
- 日志与可读报告在 `~/.local/state/setup/logs/`、`reports/`（`--dry-run` 不写）；
  最新日志可直接看 `~/.local/state/setup/logs/latest.log`，其中包含任务步骤、执行过的
  命令/退出码/耗时及其 stdout/stderr 输出、文件写入/备份/软链等操作记录；最新可读报告
  为 `~/.local/state/setup/reports/latest.txt`（`--report-json` 仅显式导出 JSON）；
  退出码：0 成功，1 必需失败，2 preflight/参数/不支持，3 等待用户操作
  （`NEEDS_USER_ACTION`）；
- `~/.setup` 应指向仓库根：
  ```bash
  readlink -f ~/.setup
  ```
- `.codex/auth.json` 作为本地忽略文件仍通过软链部署（可能悬空直到本地创建）；
  `.npmrc`、`.cargo/config.toml`、`.config/pip` 不再软链进仓库，而是用户本地文件，
  首次运行会备份并复制旧软链目标内容；
- 私有 provisioning 数据放在 `~/.config/setup/secrets.env`（600，可在其中预填
  `CLASH_PROFILE_URL`/`CLASH_HOST`/`CLASH_MIXED_PORT`）；不要写进仓库/文档；
- 不要把密钥写进文档或提交；如果曾提交，执行：
  ```bash
  git rm --cached .codex/auth.json .config/opencode/service.json .npmrc jiekouai.key
  ```
  并轮换密钥；
- `git ls-files | grep -Ei 'auth|service\.json|npmrc|\.key$'` 应无敏感项。

## 8. Git 代理与代理链

`.gitconfig` 中配置了 `127.0.0.1:8118`（由 `proxy` 组管理的 privoxy 8118 →
Clash 7897 转发；WSL 下 Clash 在 Windows 宿主）。

```ini
[http]
    proxy = 127.0.0.1:8118
[https]
    proxy = 127.0.0.1:8118
```

排查：

```bash
# privoxy / Clash 状态
systemctl status privoxy --no-pager
# WSL: 检查 Windows 宿主 Clash（allow-lan/防火墙）与 CLASH_HOST
cat /etc/privoxy/config | grep -E 'listen-address|forward /'
cat /etc/proxychains4.conf
```

- 代理链未就绪时先运行 `./setup.sh --only proxy`，按报告完成 secrets/GUI/手动步骤后重跑；
  `setup.sh` 联网步骤的代理优先级为：`SETUP_PROXY_URL`（环境变量或 secrets）→ 标准
  `http_proxy`/`https_proxy`/`all_proxy`（大小写）→ 本机 privoxy 8118 → 直连；配置了代理时
  先尝试代理，失败后最多再直连一次（`SETUP_NETWORK_RETRY_DIRECT=0` 可关闭）；本地回环代理
  端口未监听则自动忽略，避免残留 `mproxy` 环境卡住；仍不可达时只报告 `[FAIL]`/任务失败并继续
  其他任务，不无限重试；`.gitconfig` 的 8118 代理仍忽略，避免代理未启动时 git 卡住；
- 需要临时直连：`munproxy` 或 `git -c http.proxy= -c https.proxy= ...`；
- 如确实不需要全局 git 代理，可取消：
  ```bash
  git config --global --unset http.proxy
  git config --global --unset https.proxy
  ```
  注意这会修改用户配置，确认不需要代理后再执行。

### 8.1 provisioning / setup.sh 常见问题

- **只读查看环境状态**：运行 `./setup.sh --check`（或 `--status`），输出当前状态报告
  且不写任何文件/不执行安装；与 `--dry-run` 的区别是 `--check` 只展示当前状态
  （含 `UPDATE_AVAILABLE`），`--dry-run` 展示将执行的计划；
- **彩色输出/进度条/耗时**：终端下底部固定 4 行：`-` 分割线 + 进度条 + 当前任务 +
  最近日志/命令与累计耗时，命令输出在上方滚动；结束报告前也会打印分割线；重定向到文件
  或 CI 时自动纯文本，日志文件不写 ANSI 颜色码；需要关闭颜色用 `--no-color`，需要关闭
  固定状态区用 `SETUP_NO_UI=1`；
- **本机 8118 代理导致 apt 频繁 502/超时**：如果启动日志显示
  `Network: configured proxy source=local`，但 WSL 内并没有可用的 Linux privoxy，
  说明 `127.0.0.1:8118` 被其他程序占用（也可能是 Windows 侧端口转发/残留代理）；
  脚本会先走它、失败后回退直连，因此看起来“apt 频繁失败但最终成功”且耗时很长。
  用 `sudo ss -ltnp 'sport = :8118'` 和 `systemctl status privoxy` 检查占用；可设
  `SETUP_USE_PROXY=0` 禁用自动使用本机 8118（显式 `SETUP_PROXY_URL`/标准代理变量仍生效），
  或释放 8118 后重跑 `./setup.sh --only proxy`；
- **公司内网/外网不可达（内部 Proxy）**：在 shell 中 `export SETUP_PROXY_URL=http://proxy.corp:8080`
  （或写入 `~/.config/setup/secrets.env` 的 `SETUP_PROXY_URL=...`），也可使用标准
  `http_proxy`/`https_proxy`/`all_proxy` 环境变量；代理失败会再直连一次，仍不可达则记录
  `[FAIL]`/任务失败并继续其余任务；日志中凭证会脱敏。公司已有 HTTP(S) Proxy 时加
  `--skip proxy` 跳过 Clash/proxychains4/privoxy 本地代理链；完整配置示例见
  [installation.md §2.4](./installation.md#24-镜像与代理)；
- **公司内部 apt/pip/npm/cargo 等镜像**：设置 `SETUP_MIRROR_APT_URI`、
  `SETUP_MIRROR_PIP_INDEX_URL`、`SETUP_MIRROR_NPM_REGISTRY`、`SETUP_MIRROR_CARGO_INDEX`
  （可选 rustup/brew/go 变量）；可 `export` 或写入 `~/.config/setup/secrets.env`
  （环境变量优先），默认 `./setup.sh` 的 `cn` 策略即使用内部镜像。示例和完整变量表见
  [installation.md §2.4.2](./installation.md#24-镜像与代理) 与
  [environment-inventory.md §3](./environment-inventory.md#3-镜像)；`--mirror official`
  会恢复官方源，管理员已手工配好内部源且不希望脚本改写时用 `./setup.sh --mirror keep`，
  纯内网但 apt 镜像未配置时可用 `--mirror auto` 探测（建议直接显式 `--mirror cn`）；
- **Ubuntu 18.04/20.04 兼容**：18.04 自动使用 `libncurses5-dev` 并跳过 `wl-clipboard`，
  Java 回退到可用 OpenJDK；18.04 的 glibc 2.27 无法运行官方 Node >=18 二进制，
  `node` 任务默认安装 Node 16（可用 `SETUP_NODE_VERSION` 覆盖）；20.04+ 使用 Node LTS，
  且 `wl-clipboard` 可用；
- **`--dry-run` 与 no-op**：`--dry-run` 不写任何文件；ensure 第二次运行应无
  `INSTALLED/UPDATED/CONFIGURED` 变化（只允许写 `~/.local/state/setup/` 报告日志）；
- **sudo 密码/中途提示**：normal/update 运行开始时会提示一次 sudo 密码并后台保活
  （`sudo -v` + `sudo -n true` keepalive），之后不再中途询问；`--dry-run`/`--list-*`
  不触发。若取消/认证失败，会警告且 root 任务直接失败、用户态任务继续；可在运行前先
  `sudo -v`，或使用 `--non-interactive` 仅在已有 sudo 时间戳时执行 root 任务；
- **退出码 3 / 待人工操作**：查看报告 `Pending manual actions`；补齐 secrets、在
  Clash Verge GUI 导入/激活订阅、放置预下载 `.deb` 到 `~/.cache/setup/downloads/`、
  启动 Windows Clash/privoxy 等，然后重新运行同一命令自动继续；
- **apt 失败/回滚**：apt 源先用备份恢复；检查 `aptitude` 是否已安装，apt 安装/升级
  统一由 aptitude 处理；查看 `~/.local/state/setup/backups/`；
- **provider 重复/冲突**：同一工具只应由一个 provider 管理；已存在的外部工具会跳过并
  在报告的 Tools 表显示实际 provider/path；如要用首选 provider 迁移，先手动卸载旧来源
  再重跑（不自动删除用户工具）；首选 provider 安装失败时会继续尝试 `provider_prefs`
  中的后续 provider（例如公司内网 Homebrew 不可用时 `yazi`/`ya` 自动回退
  `cargo install --force yazi-build`），若仍失败可检查 `brew install`/cargo 日志；
  `yazi-build` 需要 Rust >= 1.95、gcc/make、crates.io 与 GitHub 访问，纯内网不可达时
  改用预置官方 release 二进制/缓存；
- **镜像配置未生效**：先确认 `SETUP_MIRROR_*` 是在环境变量或 `~/.config/setup/secrets.env`
  中设置（不要写到会被 `mirrors` 任务重写的 `~/.config/setup/env.sh`）；运行
  `./setup.sh --only mirrors --dry-run` 查看计划，再 `./setup.sh --only mirrors` 应用；
  `env.sh` 生成的 `RUSTUP_DIST_SERVER`/`GOPROXY`/`HOMEBREW_*` 需新开 shell 或
  `source ~/.config/setup/env.sh` 才能在当前 shell 生效；
- **nvm 升级 Node 后 opencode/codex/ccusage 找不到**：`nvm install --lts` 会切换默认
  版本，而 npm 全局包装在旧版本目录下；`./setup.sh --update` 现会在版本变化后自动执行
  `nvm reinstall-packages <旧默认版本>` 迁移全局 npm 包。若已被旧流程切到新版本导致工具
  缺失，查看 `nvm ls` 找到旧版本后执行 `nvm reinstall-packages <旧版本>`，或用
  `./setup.sh --only agent-cli` 仅补装可选 CLI；`setup.sh --check` 与脚本 PATH 仅激活
  当前 `NVM_BIN` 或 default alias 对应版本，不再把 `~/.nvm/versions/node/*/bin` 全部
  加入 PATH，因此不会再把旧版本里的 `opencode` 等误报为可用；
- **WSL 误判 Windows 工具已安装（codex/opencode/npm 等）**：WSL PATH 通常包含 Windows
  挂载目录 `/mnt/<drive>/...`，其中 Windows npm 等可能生成无扩展名 shim；脚本检测命令时
  已跳过 Windows 挂载路径和 `.exe`/`.cmd`/`.bat`/`.com`/`.ps1`，只认 WSL/Linux 原生
  可执行文件，因此会重新安装 WSL 版本。可用 `type -a codex opencode` 查看实际命中路径；
  若 Windows 盘挂载在非常规目录，设置 `SETUP_WSL_WINDOWS_MOUNT_ROOT` 指向挂载根后重跑；
- **WSL 无 systemd / 无 Windows 字体权限**：对应任务跳过或返回待人工提示，不视为
  失败；按提示手动启动服务/复制字体后重跑。

## 9. Shell / zsh / 字体

- 当前登录 shell 是 bash；zsh 配置只有在切换到 zsh 后才生效；
- zsh `env.zsh` 仍有 `export TERM=screen-256color`（P1-5 被跳过），与
  `tmux-256color` 真彩色可能冲突；如使用 zsh，删除该行；
- `agent-tracker` 的 PATH 由 `~/.config/setup/env.sh` / 配置管理；如工具找不到，
  先执行 `source ~/.config/setup/env.sh`；
- `starship` / `fzf` / `zoxide` 需要对应二进制存在，否则 `.bashrc` 会跳过；
- Nerd Font 图标不显示：安装 `nerdfont/` 并 `fc-cache`。

## 10. OpenCode 内存/进程

见 [opencode-memory-management.md](./opencode-memory-management.md)。  
关键点：不要直接删除 `opencode.db`；杀进程前先确认当前 session；可用
`opencode session list` 恢复 session。

## 11. 不要做什么

- 不要用上游 `.config/agent-tracker` 覆盖本仓库的 Linux 修复；
- 不要在文档/提交中写入真实密钥；
- 不要编辑 `tmux/.tmux.conf` 期待生效（它是遗留副本）；
- 不要删除/覆盖用户未跟踪的 `a.md`、`plan.md`、`Pasted image.png` 等本地文件；
- 不要随意删除 `~/.local/share/opencode/opencode.db`（session 数据）；
- 修改功能后请按 [maintenance.md](./maintenance.md) 同步更新文档。
