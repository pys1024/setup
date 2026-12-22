#!/usr/bin/env python3

import json
import os
import re
import shutil
import subprocess
import sys


def main() -> int:
    if len(sys.argv) != 2:
        print("Usage: notify.py <NOTIFICATION_JSON>", file=sys.stderr)
        return 1

    try:
        notification = json.loads(sys.argv[1])
    except json.JSONDecodeError:
        return 1

    if notification.get("type") != "agent-turn-complete":
        return 0

    assistant_message = notification.get("last-assistant-message") or "Turn Complete!"
    input_messages = notification.get("input_messages", [])
    body = "\n".join(input_messages)
    body = "\n".join(line for line in body.splitlines() if line.strip()).strip() or assistant_message

    tmux_path = shutil.which("tmux") or "tmux"
    tmux_ids = None
    title_names = None

    def query(args: list[str]) -> str:
        try:
            return subprocess.check_output(args, text=True, stderr=subprocess.DEVNULL).strip()
        except Exception:
            return ""

    pane = os.environ.get("TMUX_PANE", "").strip()
    if pane:
        out = query([tmux_path, "display-message", "-p", "-t", pane, "#{session_id}:::#{window_id}:::#{pane_id}"])
        parts = out.split(":::")
        if len(parts) == 3:
            tmux_ids = tuple(parts)
        name_out = query([tmux_path, "display-message", "-p", "-t", pane, "#{session_name}:::#{window_name}"])
        name_parts = name_out.split(":::")
        if len(name_parts) == 2:
            title_names = (name_parts[0].strip(), name_parts[1].strip())

    if tmux_ids is None:
        try:
            ppid = os.getppid()
            tty = query(["ps", "-o", "tty=", "-p", str(ppid)]).lstrip("?")
            if tty:
                out = query([tmux_path, "display-message", "-p", "-c", f"/dev/{tty}", "#{session_id}:::#{window_id}:::#{pane_id}"])
                parts = out.split(":::")
                if len(parts) == 3:
                    tmux_ids = tuple(parts)
                name_out = query([tmux_path, "display-message", "-p", "-c", f"/dev/{tty}", "#{session_name}:::#{window_name}"])
                name_parts = name_out.split(":::")
                if len(name_parts) == 2:
                    title_names = (name_parts[0].strip(), name_parts[1].strip())
        except Exception:
            tmux_ids = None

    title = "Codex"
    if title_names is not None:
        session_name, window_name = title_names
        session_name = re.sub(r"^\d+\s*-\s*", "", session_name).strip()
        combined = " - ".join(part for part in (session_name, window_name) if part)
        if combined:
            title = combined

    if tmux_ids is not None:
        try:
            run_dir = os.path.join(os.path.expanduser("~"), ".config", "agent-tracker", "run")
            os.makedirs(run_dir, exist_ok=True)
            tmp_path = os.path.join(run_dir, ".latest_notified.tmp")
            final_path = os.path.join(run_dir, "latest_notified.txt")
            with open(tmp_path, "w", encoding="utf-8") as f:
                f.write("%s:::%s:::%s\n" % tmux_ids)
            os.replace(tmp_path, final_path)
        except Exception:
            pass

    tracked = False
    agent_bin = os.path.join(os.path.expanduser("~"), ".config", "agent-tracker", "bin", "agent")
    if tmux_ids is not None and os.path.exists(agent_bin):
        session_id, window_id, pane_id = tmux_ids
        result = subprocess.run(
            [
                agent_bin,
                "tracker",
                "command",
                "-session-id",
                session_id,
                "-window-id",
                window_id,
                "-pane",
                pane_id,
                "-summary",
                assistant_message,
                "finish_task",
            ],
            capture_output=True,
            text=True,
        )
        tracked = result.returncode == 0

    if not tracked:
        send_fallback_notification(title, body)

    return 0


TOAST_SCRIPT = r"""
$ErrorActionPreference = "Stop"
$title = $env:AGENT_TRACKER_TITLE
$message = $env:AGENT_TRACKER_MESSAGE
[Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime] > $null
$template = [Windows.UI.Notifications.ToastNotificationManager]::GetTemplateContent([Windows.UI.Notifications.ToastTemplateType]::ToastText02)
$textNodes = $template.GetElementsByTagName("text")
$textNodes.Item(0).AppendChild($template.CreateTextNode($title)) > $null
$textNodes.Item(1).AppendChild($template.CreateTextNode($message)) > $null
$toast = [Windows.UI.Notifications.ToastNotification]::new($template)
[Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier("Microsoft.Windows.PowerShell").Show($toast)
"""


def is_wsl() -> bool:
    if os.environ.get("WSL_DISTRO_NAME") or os.environ.get("WSL_INTEROP"):
        return True
    try:
        with open("/proc/version", encoding="utf-8", errors="ignore") as f:
            version = f.read().lower()
    except OSError:
        return False
    if "microsoft" not in version and "wsl" not in version:
        return False
    return bool(
        shutil.which("powershell.exe")
        or shutil.which("wsl.exe")
        or os.path.exists("/mnt/c")
    )


def run_ok(command: list[str], env: dict[str, str] | None = None) -> bool:
    try:
        result = subprocess.run(command, capture_output=True, text=True, env=env)
        return result.returncode == 0
    except Exception:
        return False


def find_powershell() -> str | None:
    for name in ("powershell.exe", "pwsh.exe"):
        path = shutil.which(name)
        if path:
            return path
    for path in (
        "/mnt/c/Windows/System32/WindowsPowerShell/v1.0/powershell.exe",
        "/mnt/c/Program Files/PowerShell/7/pwsh.exe",
    ):
        if os.path.exists(path):
            return path
    return None


def send_powershell_toast(title: str, body: str) -> bool:
    powershell = find_powershell()
    if not powershell:
        return False
    env = os.environ.copy()
    env["AGENT_TRACKER_TITLE"] = title
    env["AGENT_TRACKER_MESSAGE"] = body
    return run_ok(
        [
            powershell,
            "-NoProfile",
            "-NonInteractive",
            "-ExecutionPolicy",
            "Bypass",
            "-WindowStyle",
            "Hidden",
            "-Command",
            TOAST_SCRIPT,
        ],
        env=env,
    )


def send_fallback_notification(title: str, body: str) -> bool:
    if is_wsl():
        has_dbus = bool(os.environ.get("DBUS_SESSION_BUS_ADDRESS"))
        if not has_dbus:
            runtime_dir = os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}"
            has_dbus = os.path.exists(os.path.join(runtime_dir, "bus"))
        if has_dbus and run_ok(["notify-send", title, body]):
            return True
        for name in ("notify-send-wsl", "wsl-notify-send.exe", "wsl-notify-send"):
            binary = shutil.which(name)
            if not binary:
                continue
            if name.endswith(".exe"):
                if run_ok([binary, "--category", title, body]):
                    return True
            else:
                if run_ok([binary, title, body]):
                    return True
                if run_ok([binary, "--category", title, body]):
                    return True
        if send_powershell_toast(title, body):
            return True
    elif run_ok(["notify-send", title, body]):
        return True

    tmux = shutil.which("tmux")
    if tmux:
        return run_ok([tmux, "display-message", "-d", "5000", f"{title}: {body}"])
    return False


if __name__ == "__main__":
    sys.exit(main())
