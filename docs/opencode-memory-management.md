# OpenCode Memory Management (Linux)

> 来源：`.config/docs/opencode-memory-management.md`，已按 Linux 和当前 OpenCode v2.4.2 环境改写。

## Problem

OpenCode sessions 会随着时间累积内存。一个 session 可能包含多个进程：

- 1 个主 `opencode` 进程（500MB–3GB）
- 1+ 个 `dart` / `opencode.exe` / LSP 进程（200MB–1GB）
- 1+ 个 `node` / `opencode-pty` 辅助进程（通常较小）

旧 session、孤儿进程和未关闭的 TUI 会一直占用内存/swap。

## 内存构成

```text
opencode (主进程)
├── opencode.exe / dart (语言服务/工具)
├── opencode-pty
└── node (插件/辅助)
```

Linux 下用 RSS 看常驻内存；被换出的部分看 `VmSwap`/`free`。没有 macOS 的 compressed memory 指标。

## 诊断命令

### 1. 查看 OpenCode / Dart 进程及总 RSS

```bash
ps -eo pid,comm,rss | awk '
$2 ~ /opencode|dart/ {
  total += $3
  count++
  printf "%-8s %-20s %8.1f MB\n", $1, $2, $3/1024
}
END {
  printf "----------------------------------------\n"
  printf "TOTAL: %d processes\n", count
  printf "RSS:   %.2f GB\n", total/1024/1024
}'
```

### 2. 查看单个进程的 RSS + Swap

```bash
for pid in $(pgrep -f 'opencode|dart'); do
  rss=$(awk '/VmRSS/{print $2}' /proc/$pid/status 2>/dev/null)
  swap=$(awk '/VmSwap/{print $2}' /proc/$pid/status 2>/dev/null)
  comm=$(ps -o comm= -p "$pid" 2>/dev/null)
  printf "PID:%-8s %-18s RSS:%-9s KB  Swap:%s KB\n" \
    "$pid" "${comm:-?}" "${rss:-0}" "${swap:-0}"
done
```

### 3. 查看系统内存和 swap

```bash
free -h
swapon --show
cat /proc/swaps
```

### 4. 按 RSS 排序

```bash
ps -eo pid,ppid,etime,rss,comm --sort=-rss |
  awk 'NR==1 || $5 ~ /opencode|dart/ {printf "%-8s %-8s %-12s %8.1f MB %s\n", $1, $2, $3, $4/1024, $5}'
```

### 5. 列出 OpenCode 进程及其 tmux 位置

```bash
for pid in $(ps -eo pid,comm | grep -E 'opencode|dart' | awk '{print $1}'); do
  ppid=$(ps -o ppid= -p "$pid" 2>/dev/null | tr -d ' ')
  tty=$(ps -o tty= -p "$ppid" 2>/dev/null | tr -d ' ')
  tmux_info="N/A"
  if [ -n "$tty" ] && [ "$tty" != "??" ]; then
    tmux_info=$(tmux list-panes -a -F '#{pane_tty} #{session_name}:#{window_name}' 2>/dev/null |
      grep "/dev/$tty" | awk '{print $2}')
  fi
  etime=$(ps -o etime= -p "$pid" 2>/dev/null | tr -d ' ')
  rss=$(ps -o rss= -p "$pid" 2>/dev/null | awk '{printf "%.0fMB", $1/1024}')
  printf "PID:%-8s Age:%-15s RSS:%-8s Tmux:%s\n" \
    "$pid" "$etime" "$rss" "${tmux_info:-N/A}"
done
```

### 6. 查找孤儿进程（PPID=1）

```bash
ps -eo pid,ppid,etime,rss,comm |
  awk '$2 == 1 && $5 ~ /opencode|dart/ {
    printf "PID:%s Age:%s RSS:%.0fMB (orphaned) %s\n", $1, $3, $4/1024, $5
  }'
```

> Linux 上孤儿进程可能被 PID 1 或 subreaper 接管；kill 前先确认它确实不是当前 session。

## 清理步骤

### 关闭所有 OpenCode/Dart，除了当前 session

```bash
# 先找到当前 tmux pane 的 shell PID，再找它的 opencode 子进程
tmux list-panes -t "YOUR-SESSION:WINDOW" -F '#{pane_pid}'
pstree -p <pane-pid> | grep -E 'opencode|dart'

# 确认当前 pid 后，杀掉其余进程
current_pid=XXXXX
ps -eo pid,comm | grep -E 'opencode|dart' |
  awk -v cur="$current_pid" '$1 != cur {print $1}' |
  xargs -r kill
```

> 不要直接 `kill -9`；先 `kill`，等待几秒，仍不退出再考虑强制。

### 只杀孤儿进程

```bash
ps -eo pid,ppid,comm |
  awk '$2 == 1 && $3 ~ /opencode|dart/ {print $1}' |
  xargs -r kill
```

### 杀掉运行超过 N 天的进程

```bash
# 例：opencode 进程运行超过 1 天（etime 含 "-"）
ps -eo pid,etime,comm |
  awk '$3 ~ /opencode/ && $2 ~ /-/ {print $1}' |
  xargs -r kill
```

## Session 恢复

Session 数据在 SQLite/存储目录中持久化，**杀进程不会丢失对话历史**。

### 恢复当前目录的最后一个 session

```bash
opencode -c
# 或
opencode --continue
```

### 按 session ID 恢复

```bash
opencode -s ses_XXXXXX
# 或
opencode --session ses_XXXXXX
```

### 列出 session

```bash
opencode session list
opencode session list --max-count 10
opencode session list --format json
```

### 从 TUI 内

- 使用 session 列表/切换入口，或输入 `/sessions`

### 数据位置（当前机器）

```text
Config:   ~/.config/opencode/
主数据库: ~/.local/share/opencode/opencode.db
WAL:      ~/.local/share/opencode/opencode.db-wal
SQLite SHM: ~/.local/share/opencode/opencode.db-shm
旧/辅助数据: ~/.local/share/opencode/storage/
日志:     ~/.local/share/opencode/log/opencode.log
```

> 不同 OpenCode 版本可能使用 `opencode-v2` 路径；先 `ls ~/.local/share/opencode*` 确认。不要随意删除/编辑 `opencode.db`。

## 限制

- 从外部没有内置方式把运行中的 PID 精确映射到 session ID；
- `opencode -c` 只恢复该目录**最近**的 session；
- 同一目录有多个 session 时，需要 session ID；
- 修改数据库前必须备份。

## 预防

1. 用完关闭 OpenCode session，不要连续挂很多天；
2. 不同任务用不同目录，便于 `-c`；
3. 定期检查孤儿进程；
4. 可选 cron 定期清理超过 2 天的进程：

```cron
# 每 6 小时清理超过 2 天的旧 opencode 进程
0 */6 * * * ps -eo pid,etime,comm | awk '$3 ~ /opencode/ && ($2 ~ /^[2-9]-/ || $2 ~ /^[0-9][0-9]-/) {print $1}' | xargs -r kill 2>/dev/null
```

> 如果进程很多，先用 `ps` 检查，避免误杀正在运行的任务。
