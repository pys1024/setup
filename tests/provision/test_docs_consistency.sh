#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"

INV="$PROJECT_ROOT/docs/environment-inventory.md"
[[ -f "$INV" ]] || fail "docs/environment-inventory.md is missing"

python3 - "$PROJECT_ROOT" <<'PY'
import glob
import os
import re
import sys

root = sys.argv[1]
inv_path = os.path.join(root, "docs/environment-inventory.md")
text = open(inv_path, encoding="utf-8").read()

def rows(path):
    out = []
    with open(path, encoding="utf-8") as f:
        for line in f:
            line = line.rstrip("\n")
            if not line or line.startswith("#"):
                continue
            out.append(line.split("\t"))
    return out

required = {}
def add(name, source):
    if name and name != "-":
        required.setdefault(name, source)

for r in rows(os.path.join(root, "provision/manifests/apt-packages.tsv")):
    add(r[0], "apt")
for r in rows(os.path.join(root, "provision/manifests/tools.tsv")):
    add(r[0], "tools.id")
    if len(r) > 6:
        add(r[6], "tools.verify_cmd")
for r in rows(os.path.join(root, "provision/manifests/brew-packages.tsv")):
    add(r[0], "brew.formula")
    if len(r) > 3:
        add(r[3], "brew.binary")
for r in rows(os.path.join(root, "provision/manifests/cargo-tools.tsv")):
    add(r[0], "cargo.crate")
    if len(r) > 1:
        add(r[1], "cargo.binary")
for r in rows(os.path.join(root, "provision/manifests/skills.tsv")):
    add(r[0], "skills.id")

missing = [f"{name}({src})" for name, src in sorted(required.items()) if name not in text]
if missing:
    print("missing from environment-inventory.md:", ", ".join(missing))
    sys.exit(1)

# Basic section/keyword coverage
for needle in [
    "## 1. 分组", "## 2. 工具与组件", "## 3. 镜像", "## 4. 代理链",
    "## 5. 私有数据与人工步骤", "## 6. 常用命令", "## 7. 更新、备份与回滚",
    "CLASH_PROFILE_URL", "CLASH_HOST", "CLASH_MIXED_PORT",
    "aptitude", "proxychains4", "privoxy", "Clash Verge", "--update", "--dry-run", "--only", "--skip",
]:
    if needle not in text:
        print("missing expected section/keyword:", needle)
        sys.exit(1)

# Required documentation set and agent onboarding coverage
required_docs = [
    "architecture.md", "installation.md", "environment-inventory.md", "development.md",
    "maintenance.md", "opencode.md", "tools.md", "troubleshooting.md", "shell.md",
    "tmux.md", "keybindings.md", "codex.md", "agent-tracker.md",
]
for name in required_docs:
    path = os.path.join(root, "docs", name)
    if not os.path.isfile(path):
        print("missing required doc:", name)
        sys.exit(1)
dev_path = os.path.join(root, "docs/development.md")
dev_text = open(dev_path, encoding="utf-8").read()
for needle in [
    "新增一个全局 OpenCode skill", "新增一个 CLI 工具", "新增一个任务或分组",
    "新增 dotfile", "provision/manifests/tools.tsv", "provision/manifests/skills.tsv",
    "tests/provision/run.sh", "--check",
]:
    if needle not in dev_text:
        print("development.md missing quick-start content:", needle)
        sys.exit(1)
readme_index = open(os.path.join(root, "docs/README.md"), encoding="utf-8").read()
for f in sorted(glob.glob(os.path.join(root, "docs/*.md"))):
    base = os.path.basename(f)
    if base == "README.md":
        continue
    if f"(./{base}" not in readme_index:
        print("docs/README.md missing index link:", base)
        sys.exit(1)

# Secret/token leakage check (inventory and newly maintained provisioning docs)
secret_paths = [
    inv_path,
    dev_path,
    os.path.join(root, "docs/installation.md"),
    os.path.join(root, "docs/tools.md"),
    os.path.join(root, "docs/shell.md"),
    os.path.join(root, "docs/architecture.md"),
    os.path.join(root, "docs/troubleshooting.md"),
    os.path.join(root, "README.md"),
]
patterns = [
    r"sk-[A-Za-z0-9]{8,}",
    r"ghp_[A-Za-z0-9]{10,}",
    r"github_pat_[A-Za-z0-9_]{10,}",
    r"AKIA[0-9A-Z]{12,}",
    r"https?://[^\s)]*[?&](?:token|key|authorization|access_token)=[A-Za-z0-9_-]{6,}",
]
for p in secret_paths:
    if not os.path.exists(p):
        continue
    content = open(p, encoding="utf-8").read()
    for pat in patterns:
        m = re.search(pat, content, re.IGNORECASE)
        if m:
            print(f"possible secret pattern in {os.path.relpath(p, root)}: {m.group(0)[:20]}...")
            sys.exit(1)

# Internal markdown links
files = sorted(glob.glob(os.path.join(root, "docs/*.md")))
files += [os.path.join(root, "README.md"), os.path.join(root, "AGENTS.md")]
files += sorted(glob.glob(os.path.join(root, "docs/superpowers/plans/*.md")))
for f in files:
    s = open(f, encoding="utf-8").read()
    if len(re.findall(r"^```", s, re.M)) % 2:
        print("odd code fence:", os.path.relpath(f, root))
        sys.exit(1)
    for m in re.finditer(r"\[[^\]]*\]\(([^)]+)\)", s):
        link = m.group(1).split("#")[0].strip()
        if not link or link.startswith(("http://", "https://", "mailto:")):
            continue
        if link.startswith("<") and link.endswith(">"):
            link = link[1:-1]
        target = os.path.normpath(os.path.join(os.path.dirname(f), link))
        if not os.path.exists(target):
            print("broken link:", os.path.relpath(f, root), "->", link)
            sys.exit(1)

print("PASS test_docs_consistency")
PY
