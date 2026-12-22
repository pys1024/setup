package main

import (
	"context"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"
	"time"
)

const toastScript = `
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
`

func sendLinuxNotification(title, message string) error {
	if isWSL() {
		if hasDBus() && runNotifySend(title, message) == nil {
			return nil
		}
		if runNotifySendWSL(title, message) == nil {
			return nil
		}
		if runWSLNotifySend(title, message) == nil {
			return nil
		}
		if runPowerShellToast(title, message) == nil {
			return nil
		}
	} else if runNotifySend(title, message) == nil {
		return nil
	}

	return runTmuxNotification(title, message)
}

func isWSL() bool {
	if strings.TrimSpace(os.Getenv("WSL_DISTRO_NAME")) != "" || strings.TrimSpace(os.Getenv("WSL_INTEROP")) != "" {
		return true
	}
	version, err := os.ReadFile("/proc/version")
	if err != nil {
		return false
	}
	return detectWSL(string(version), windowsInteropAvailable(), fileExists("/mnt/c"))
}

func detectWSL(version string, hasWindowsInterop, hasMntC bool) bool {
	lower := strings.ToLower(version)
	if !strings.Contains(lower, "microsoft") && !strings.Contains(lower, "wsl") {
		return false
	}
	return hasWindowsInterop || hasMntC
}

func windowsInteropAvailable() bool {
	for _, name := range []string{"powershell.exe", "wsl.exe"} {
		if _, err := exec.LookPath(name); err == nil {
			return true
		}
	}
	return fileExists("/mnt/c/Windows/System32/WindowsPowerShell/v1.0/powershell.exe")
}

func hasDBus() bool {
	if strings.TrimSpace(os.Getenv("DBUS_SESSION_BUS_ADDRESS")) != "" {
		return true
	}
	dir := strings.TrimSpace(os.Getenv("XDG_RUNTIME_DIR"))
	if dir == "" {
		dir = filepath.Join("/run/user", strconv.Itoa(os.Getuid()))
	}
	return fileExists(filepath.Join(dir, "bus"))
}

func runNotifySend(title, message string) error {
	bin, err := exec.LookPath("notify-send")
	if err != nil {
		return err
	}
	return exec.Command(bin, title, message).Run()
}

func runNotifySendWSL(title, message string) error {
	bin, err := exec.LookPath("notify-send-wsl")
	if err != nil {
		return err
	}
	return exec.Command(bin, title, message).Run()
}

func runWSLNotifySend(title, message string) error {
	for _, name := range []string{"wsl-notify-send.exe", "wsl-notify-send"} {
		bin, err := exec.LookPath(name)
		if err != nil {
			continue
		}
		if err := exec.Command(bin, "--category", title, message).Run(); err == nil {
			return nil
		}
		if err := exec.Command(bin, message).Run(); err == nil {
			return nil
		}
	}
	return fmt.Errorf("wsl-notify-send not available")
}

func runPowerShellToast(title, message string) error {
	bin := findPowerShell()
	if bin == "" {
		return fmt.Errorf("powershell not available")
	}
	ctx, cancel := context.WithTimeout(context.Background(), 7*time.Second)
	defer cancel()
	cmd := exec.CommandContext(
		ctx,
		bin,
		"-NoProfile",
		"-NonInteractive",
		"-ExecutionPolicy", "Bypass",
		"-WindowStyle", "Hidden",
		"-Command", toastScript,
	)
	cmd.Env = append(os.Environ(),
		"AGENT_TRACKER_TITLE="+title,
		"AGENT_TRACKER_MESSAGE="+message,
	)
	if err := cmd.Run(); err != nil {
		return err
	}
	return nil
}

func findPowerShell() string {
	for _, name := range []string{"powershell.exe", "pwsh.exe"} {
		if bin, err := exec.LookPath(name); err == nil {
			return bin
		}
	}
	for _, path := range []string{
		"/mnt/c/Windows/System32/WindowsPowerShell/v1.0/powershell.exe",
		"/mnt/c/Program Files/PowerShell/7/pwsh.exe",
	} {
		if fileExists(path) {
			return path
		}
	}
	return ""
}

func runTmuxNotification(title, message string) error {
	bin, err := exec.LookPath("tmux")
	if err != nil {
		return err
	}
	return exec.Command(bin, "display-message", "-d", "5000", title+": "+message).Run()
}

func fileExists(path string) bool {
	_, err := os.Stat(path)
	return err == nil
}
