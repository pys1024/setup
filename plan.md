tmux
真彩色	screen-256color	tmux-256color + *256col*:Tc
插件	无	TPM + resurrect + continuum
hooks	全部注释，且指向不存在的 ~/.setup/agent-tracker	完整、带 set-hook -gu 去重
脚本	15 个	28 个

.config 新增且值得移植的脚本：
tmux/scripts/clear_window_state.sh
tmux/scripts/focus_pane_by_position.sh
tmux/scripts/open_shell_here.sh
tmux/scripts/rename_window.sh
tmux/scripts/swap_window_in_session.sh
tmux/scripts/watch_pane.sh
tmux/scripts/restart_opencode_pane.sh
tmux/scripts/post_resurrect_restore.sh
.config 的状态栏脚本：
tmux-status/window_task_icon.sh      # 可移植（纯 tmux 变量 + jq）
tmux-status/session_task_icon.sh     # 依赖 agent-tracker，可选
tmux-status/mem_usage_cache.py       # ps 实现，Linux 可移植
tmux-status/power.sh                 # macOS SMC，跳过
tmux-status/smc-pstr                 # macOS 二进制，跳过
注意 setup/.tmux.conf 的两个问题：
第 229 行设置 status-right 为 right.sh，第 232 行又被 byobu-status 覆盖，前者实际失效。
第 88–90 行引用 ~/.setup/agent-tracker/...，但 setup 仓库里没有 agent-tracker 目录，属于死引用。
setup/tmux/.tmux.conf 是未被 setup.sh 链接的遗留副本（300 行），容易混淆。

opencode
全局规则	无 AGENTS.md	opencode/AGENTS.md（9KB 规则）
插件	无	plugins/（memory/board/tracker/diagram/session-summary）

6. 终端主题：kitty → ghostty

7. yazi / ranger / neofetch / starship

8. 部署与工具脚本（值得大搬）
.config/bin/upgrade-all 是完整的并行升级器，setup.sh 只做软链和 Rust 工具安装。可借鉴：
ParallelTaskRunner：多任务并行 + spinner + 汇总失败；
brew 包清单（htop/dust/ncdu/fswatch/pipx/uv/ripgrep/fd/fzf/bat/tree/jq/yq/yazi/sevenzip/git-delta/lazygit/gh/ffmpeg/imagemagick/poppler/yt-dlp/wget/tmux/neovim/starship/tldr/awscli/azure-cli/terraform 等）；
npm 全局包清单：
@anthropic-ai/claude-code ccusage @ccusage/codex ccstatusline
@openai/codex instant-markdown-d mcp-proxy opencode-ai yarn @google/gemini-cli
ya pkg upgrade（yazi 插件升级）；
~/.ripgreprc 软链；
~/.zshrc 自动追加 source ~/.config/zsh/zshrc；
ensure_system_build_tools() 在 Linux 上 apt-get install build-essential（这个很适合 setup）。
.config/bin 里其他可移植工具：
脚本	用途	Linux 可移植
ai-agent	临时 CODEX_HOME 的 Codex 包装器	✅
ask	隔离配置的问答 agent	✅
ai-mem-usage	opencode/dart 内存统计	⚠️ 部分 macOS 逻辑
git-pull-all	批量跟踪远程分支	✅
myip	公网 IPv4 查询	✅
tmux-resurrect	无会话时安全恢复	✅
nvim-lazy-reset	重置 lazy.nvim 插件	✅
ciu / fimg / ncon	小众工具	⚠️ 按需
yabaigap/yabainogap	macOS yabai	❌


