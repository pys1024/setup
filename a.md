已完成对比。结论先说：/home/pys1024/workspace/git-repo/.config 是更完整、更新更频繁的上游 dotfiles 仓库；setup 是它的 Linux 裁剪分支，保留了 fish/zsh/ranger/yazi/neofetch/tmux 的一部分，但缺少大量 tmux 脚本、opencode 插件/AGENTS、部署自动化和密钥管理策略。
一、总体关系
维度	setup	.config
定位	Linux 开发环境安装脚本 + 配置子集	完整个人 dotfiles（macOS 为主，混有 Linux i3/alacritty）
部署方式	setup.sh 把仓库内文件软链到 $HOME，仓库自身链到 ~/.setup	bin/upgrade-all 安装/更新包 + 软链，仓库就在 ~/.config
路径约定	脚本里写 ~/.setup/...	脚本里写 ~/.config/...、/Users/david/...
最近活跃度	少量 Linux 适配提交	高频提交（tmux/agent-tracker/opencode）
密钥处理	会跟踪 auth.json、service.json、.npmrc、jiekouai.key	默认全部忽略，只白名单放行，并明确“local secrets, never track”
最重要的差异不是某个配置值，而是 .config 的“默认拒绝 + 白名单”忽略模型和密钥隔离设计。
二、关键差异（按模块）
1. 安全与密钥（P0，最该借鉴）
setup 当前被 git 跟踪的敏感文件：
.codex/auth.json
.config/opencode/service.json
.npmrc
jiekouai.key
.config 的 .gitignore 开头是：
# ignore everything
/*
/*/
# ... but these:
!/i3/
...
# local secrets, never track
/opencode/service.json
差异：
.config 用“忽略一切、只放行明确文件”的模型，setup 用“只忽略 bak/pycache”的模型。
.config 的 opencode 配置不写死密钥，用 {env:CLIPROXY_BASE_URL} + "env": ["CLIPROXY_API_KEY"]；setup 的 opencode.jsonc 里直接写了 "apiKey": "sk-1234" 和内网 IP。
.config 明确把 service.json 排除；setup 反而跟踪了它。
移植建议：把 .config 的 allowlist .gitignore 模式搬过来；把 auth.json/service.json/.npmrc/*.key 移出 git 并改用环境变量。
2. tmux（P0，差异最大）
项	setup/.tmux.conf	.config/.tmux.conf
行数	233	374
prefix	c-x	C-s
鼠标	mouse off	mouse on
透传	无	allow-passthrough on
默认 shell	未设	default-shell /bin/zsh
真彩色	screen-256color	tmux-256color + *256col*:Tc
base-index	1	1 + pane-base-index 1
状态栏	单行，byobu-status	status 2 双行 + 自定义 format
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
3. Shell
zsh：大部分文件相同（completion/mappings/plugins/prompt/tmux/vi/zimrc/fzf 全同），差异集中在：
env.zsh：.config 多了
export HOMEBREW_NO_REQUIRE_TAP_TRUST=1
export OPENCODE_EXPERIMENTAL_DISABLE_FILEWATCHER=true
以及 agent-tracker PATH。注意 .config 这行有 bug：
export PATH="$XDG_CONFIG_HOME/agent-tracker/bin$PATH"   # 少了冒号
不要原样照抄，应为 "$XDG_CONFIG_HOME/agent-tracker/bin:$PATH"。
functions/：.config 多了 cl.zsh、_cl_common.zsh、droid.zsh、opr.zsh、ppr.zsh；setup 有 se.zsh。co.zsh 已分叉（setup 是 Codex 包装器，.config 是 jcode 包装器）。
zshrc：.config source 了 opr/ppr，setup source 了 se。
fish：几乎全同，唯一差异是 .config 里一段 macOS LM Studio PATH，无需移植。
fzf_key_bindings.fish 两边都是指向 /home/david/.fzf/... 的失效软链，不要移植。
bash：setup 独有 .bashrc/.bash_func/.bash_alias，.config 没有，属于 setup 的优势方向，反向不需要同步。
4. OpenCode（架构差异大）
项	setup	.config
主配置	opencode.jsonc（oh-my-openagent + segate）	opencode.json（多 provider + 权限 + MCP + LSP）
全局规则	无 AGENTS.md	opencode/AGENTS.md（9KB 规则）
TUI 配置	无	tui.json
插件	无	plugins/（memory/board/tracker/diagram/session-summary）
密钥	硬编码 sk-1234	{env:...}
cli.json	leader ctrl+z、tabs 横向、thinking show	dracula、thinking hide、tabs 关闭、半页滚动快捷键
值得移植的值（不依赖 agent-tracker 的部分）：
// opencode.json
"autoupdate": false,
"compaction": { "auto": false },
"permissions": [
  { "action": "webfetch", "resource": "*", "effect": "deny" },
  { "action": "external_directory", "resource": "*", "effect": "allow" }
],
"disabled_providers": ["amazon-bedrock","cloudflare-ai-gateway","cloudflare-workers-ai","zhipuai","zhipuai-coding-plan"],
"lsp": { "biome": { "disabled": true } }
// tui.json
{
  "keybinds": {
    "messages_half_page_up": "ctrl+alt+u",
    "messages_half_page_down": "ctrl+alt+e",
    "messages_line_down": "none",
    "messages_line_up": "none",
    "model_cycle_favorite": "<leader>f"
  }
}
// cli.json 可借鉴项
"diffs": { "tree": true, "single": false },
"session": { "thinking": "hide", "new_location": "launch" },
"terminal": { "copy": "select" },
"prompt": { "editor": false },
"attention": { "enabled": false }
opencode/AGENTS.md 里的通用规则也值得搬：
禁止写“改动说明式注释”（removed/legacy/cleanup/hotfix）；
重构时不保留废弃代码；
回复默认一句话、多层级用不同 bullet；
Code Mode 里禁止对可能为 null 的值直接链式取属性。
.config/opencode/plugins/ 多数只是转发到 /Users/david/base/scripts/*.ts，不可直接移植；tracker-bridge/tracker-notify 依赖 agent-tracker，也建议先不搬。
5. Codex
setup/.codex/config.toml 侧重 provider（segate/deepseek/opencode/google）和项目 trust；.config/codex/config.toml 侧重 TUI/feature/超时/MCP。
可借鉴的值：
exec_timeout_ms = 900000
rmcp_client = true

[features]
web_search_request   = false
streamable_shell     = true
apply_patch_freeform = true
unified_exec         = false

[notice]
hide_gpt5_1_migration_prompt = true

[tui]
theme = { name = "dark-zen-garden" }
spinner = { name = "brailleDotsClassic" }
alternate_screen = true
notifications = true
codex/AGENTS.md 的“禁止改动说明注释 / 3 次失败后停下来分析 / 用 jq、yq”等规则可移植。
codex/notify.py 依赖 macOS terminal-notifier，跳过；Linux 可改写为 notify-send。
6. 终端主题：kitty → ghostty
setup 只用 ghostty，且 ghostty/config 目前只有 keybind，没有主题；.config 有完整的 kitty 配色。可直接把 kitty 的 Dracula 色板移植到 ghostty：
font-family = SauceCodePro Nerd Font
font-size = 16

background = #1e1f29
foreground = #e6e6e6
cursor-color = #bbbbbb
cursor-text = #ffffff
selection-foreground = #ffffff
selection-background = #44475a

# color0..15
#000000 #ff5555 #50fa7b #f1fa8c #bd93f9 #ff79c6 #8be9fd #bbbbbb
#555555 #ff5555 #50fa7b #f1fa8c #bd93f9 #ff79c6 #8be9fd #ffffff
macos-*、hide_window_decorations、tab_bar 的 macOS 专用项不要搬。
7. yazi / ranger / neofetch / starship
ranger、neofetch、starship-tmux.toml：完全相同，无需动作。
yazi：.config 更新，主要差异：
opener 占位符从旧语法 "$@"/$1 → 新语法 %s/%s1/%d1；
删除 $schema 行；
prepend_fetchers 用 group = "git"；
插件 rev/hash 更新；
init.lua 的 separator_style 由 curvy 改为 empty。
移植前先确认本机 yazi 版本支持 %s 语法。
starship.toml：只有 setup 有，.config 没有；而 .config/yazi/starship.toml 是精简版（禁用 aws/gcloud/lua）。无需反向移植。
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
9. 文档 / skills / 其他
docs/opencode-memory-management.md：很有价值，但命令是 macOS 的 top -l 1、sysctl vm.swapusage；移植时改成 Linux 的 ps/smem/free。
agents/skills/find-skills/SKILL.md：通用，可直接放进 opencode skills 目录。
agents/skills/terminal-browser：是指向 /Users/david/... 的失效软链，不要移植。
taplo.toml：TOML 格式化配置，setup 有大量 TOML（yazi/codex/cargo/starship），值得加：
[formatting]
align_entries = true
column_width = 120
indent_tables = true
indent_entries = false
claude/、raycast-scripts/、ccstatusline/、BTT*.bttpreset、.yabairc、.Xmodmap*、vimium-options.json：macOS/Claude 专属，setup 当前不涉及，跳过。
i3/、polybar/、i3status/、alacritty/：Linux 桌面配置，如果 setup 机器跑 GUI 可考虑；否则跳过。
my-packages.txt：Arch 包清单，Ubuntu 需改写为 apt。
joshuto/、lmk/、pudb/、mutt/、llpp.conf：小众，低优先级。
三、建议移植清单（按优先级）
P0 — 立即做
改造 .gitignore 为 allowlist 模式，并把 auth.json/service.json/.npmrc/*.key 移出 git。
opencode 密钥改用环境变量，去掉 sk-1234 和内网 IP 硬编码。
修掉 setup/.tmux.conf 的死引用和 status-right 覆盖问题。
tmux 核心值：mouse on、allow-passthrough on、tmux-256color + Tc、base-index 1、pane-base-index 1、status 2、TPM resurrect/continuum。
P1 — 高价值
移植 tmux 通用脚本：open_shell_here.sh、rename_window.sh、swap_window_in_session.sh、focus_pane_by_position.sh、clear_window_state.sh、watch_pane.sh（路径 ~/.config → ~/.setup）。
移植 tui.json 与 cli.json 中的通用项（半页滚动、diffs.tree、terminal.copy、session.new_location）。
移植 opencode/AGENTS.md 的通用编码/回复规则。
移植 ghostty Dracula 色板。
移植 taplo.toml。
在 setup.sh 中补 ya pkg upgrade、npm 全局包、build-essential。
P2 — 按需
yazi 新语法与插件版本升级（先验证版本）。
bin/upgrade-all 的并行任务框架。
bin/ai-agent、ask、git-pull-all、myip、tmux-resurrect。
docs/opencode-memory-management.md Linux 版。
agents/skills/find-skills。
四、不建议移植
所有 /Users/david/... 路径和 ~/.config/... 路径（需改写为 ~/.setup/...）。
macOS 专属：terminal-notifier、yabai、SMC power、caffeinate、BTT、Raycast、.Xmodmap。
失效软链：fish/functions/fzf_key_bindings.fish、agents/skills/terminal-browser。
opencode/plugins/ 中转发到 /Users/david/base/scripts 的插件。
claude/、ccstatusline/（除非开始用 Claude Code）。
fish 里的 LM Studio mac 路径。
五、两个额外风险点
setup 的 .config/opencode/opencode.jsonc 含明文 API key，且 .codex/auth.json 被跟踪；如果仓库已推到远端，建议轮换密钥。
setup.sh 链接的是整个 .config/opencode 目录，因此新增文件会自动生效；但如果要新增 bin/、agents/、docs/ 这类顶层目录，需要同步在 setup.sh 里加 setup 行。
如果要继续，我建议先做 P0（密钥与 .gitignore + tmux 核心值），这部分收益最大且风险最低。需要我直接开始改吗？
