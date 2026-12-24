# 文档维护规则

本仓库把文档视为代码的一部分：**任何功能、配置、脚本、命令、路径、默认值、
依赖、集成或快捷键的变更，都必须在同一次修改中更新对应文档**。只改配置不改文档
视为未完成。

这条规则同时保存在：

- 仓库根目录 [`AGENTS.md`](../AGENTS.md)
- OpenCode 项目 skill [`.opencode/skills/setup-docs/SKILL.md`](../.opencode/skills/setup-docs/SKILL.md)
- 本文件 `docs/maintenance.md`

## 文档地图

| 改动区域 | 需要更新的文档 |
|---|---|
| 安装、软链、systemd、`setup.sh`、provisioning | `docs/installation.md`、`docs/environment-inventory.md` |
| 扩展仓库（新增工具/skill/task/dotfile/配置）、Agent 快速上手 | `docs/development.md` 及对应功能页 |
| 总体架构、数据流、安全模型 | `docs/architecture.md` |
| bash/zsh/fish、别名、函数、prompt、git、fzf | `docs/shell.md` |
| tmux 配置、脚本、hooks、状态栏、会话管理 | `docs/tmux.md`、`docs/keybindings.md` |
| agent-tracker 服务/CLI/MCP/palette/goals/todos/通知 | `docs/agent-tracker.md`、`docs/goals-todos.md` |
| OpenCode 配置、插件、agent/command、global skills、notifier | `docs/opencode.md` |
| Codex 配置、MCP、notify、AGENTS | `docs/codex.md` |
| Ghostty、Yazi、Ranger、Fastfetch、Starship、Lazygit、字体、Sublime、镜像 | `docs/tools.md` |
| 任意快捷键 | `docs/keybindings.md` 及所属页面 |
| 常见故障与诊断 | `docs/troubleshooting.md` |
| 文档结构/维护规则 | `docs/maintenance.md` |
| 历史对比/决策 | 保留既有日期文档（如 `docs/config-comparison-2026-12-03.md`）；新对比另建日期文档 |
| OpenCode 内存诊断 | `docs/opencode-memory-management.md` |

## 每次改动的最小流程

1. 先读 `docs/development.md`、`docs/maintenance.md` 和要修改的文档页。
2. 把文档更新为**当前真实状态**，不要只追加“本次改了什么”。
3. 新增/删除文档时更新 `docs/README.md`。
4. 快捷键变化时更新 `docs/keybindings.md` 和对应功能页。
5. 新增脚本/配置/工具时写清：作用、原理、用法、文件路径、限制/未启用状态。
6. 删除或修正过时、矛盾的内容。
7. 验证命令、路径、内部链接；文档中不得出现真实密钥。
8. 最终回复中列出更新了哪些文档。

## 快捷键核对

修改快捷键后，至少核对来源文件：

```bash
# tmux
grep -nE '^bind|^set-hook|^unbind' .tmux.conf

# agent-tracker palette
jq '.keys' .config/agent-tracker/agent-config.json

# OpenCode CLI keybinds
jq '.keybinds' .config/opencode/cli.json

# Yazi
grep -n 'on =' .config/yazi/keymap.toml
```

## 文档风格

- 中文描述 + 保留精确的英文技术名词、路径、命令。
- 命令必须可直接复制执行；不确定的命令标注“示例/需按环境调整”。
- 新增历史对比使用 `docs/<topic>-YYYY-MM-DD.md`，从 `docs/README.md` 链接。
- 说明“已生效”和“未启用/已跳过/依赖外部服务”的区别，避免误导。
- 不要复述真实密钥/token；只写文件位置与获取方式。

## 验证清单

- [ ] `docs/README.md` 已包含/更新相关链接
- [ ] 改动涉及快捷键时，`docs/keybindings.md` 与实际配置一致
- [ ] 改动涉及 `setup.sh` 时，`docs/installation.md` 的软链表一致
- [ ] 新增/删除功能时，对应页已更新，过时描述已删除
- [ ] 没有把 `.codex/auth.json`、`.config/opencode/service.json`、`.npmrc`、`*.key`、`.env*` 的真实内容写进文档
- [ ] 新增历史文档时使用了日期并加入索引
