package main

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestDetectWSL(t *testing.T) {
	cases := []struct {
		name       string
		version    string
		interop    bool
		mountC     bool
		want       bool
	}{
		{name: "plain linux", version: "Linux version 7.0.0-44-generic", want: false},
		{name: "wsl with interop", version: "Linux version 5.15.90.1-microsoft-standard-WSL2", interop: true, want: true},
		{name: "wsl with /mnt/c", version: "Linux version 5.15.90.1-microsoft-standard-WSL2", mountC: true, want: true},
		{name: "wsl without interop", version: "Linux version 5.15.90.1-microsoft-standard-WSL2", want: false},
		{name: "docker on wsl kernel", version: "Linux version 5.15.90.1-microsoft-standard-WSL2", want: false},
	}
	for _, tc := range cases {
		if got := detectWSL(tc.version, tc.interop, tc.mountC); got != tc.want {
			t.Errorf("%s: detectWSL() = %v, want %v", tc.name, got, tc.want)
		}
	}
}

func fakeNotificationBinary(t *testing.T, dir, name string) string {
	t.Helper()
	out := filepath.Join(dir, "out.txt")
	script := "#!/bin/sh\nprintf '%s\\n' \"$@\" > \"$OUT\"\n"
	path := filepath.Join(dir, name)
	if err := os.WriteFile(path, []byte(script), 0o755); err != nil {
		t.Fatal(err)
	}
	t.Setenv("OUT", out)
	return out
}

func assertArgs(t *testing.T, out string, want ...string) {
	t.Helper()
	data, err := os.ReadFile(out)
	if err != nil {
		t.Fatalf("read notification args: %v", err)
	}
	for _, value := range want {
		if !strings.Contains(string(data), value) {
			t.Fatalf("notification args %q do not contain %q", string(data), value)
		}
	}
}

func TestSendLinuxNotificationNative(t *testing.T) {
	dir := t.TempDir()
	out := fakeNotificationBinary(t, dir, "notify-send")
	t.Setenv("PATH", dir)
	t.Setenv("WSL_DISTRO_NAME", "")
	t.Setenv("WSL_INTEROP", "")

	if err := sendLinuxNotification("Native Title", "Native Message"); err != nil {
		t.Fatal(err)
	}
	assertArgs(t, out, "Native Title", "Native Message")
}

func TestSendLinuxNotificationWSLNotifySendWSL(t *testing.T) {
	dir := t.TempDir()
	out := fakeNotificationBinary(t, dir, "notify-send-wsl")
	t.Setenv("PATH", dir)
	t.Setenv("WSL_DISTRO_NAME", "Ubuntu")
	t.Setenv("DBUS_SESSION_BUS_ADDRESS", "")
	t.Setenv("XDG_RUNTIME_DIR", t.TempDir())

	if err := sendLinuxNotification("WSL Title", "WSL Message"); err != nil {
		t.Fatal(err)
	}
	assertArgs(t, out, "WSL Title", "WSL Message")
}

func TestSendLinuxNotificationWSLNotifySendExe(t *testing.T) {
	dir := t.TempDir()
	out := fakeNotificationBinary(t, dir, "wsl-notify-send.exe")
	t.Setenv("PATH", dir)
	t.Setenv("WSL_DISTRO_NAME", "Ubuntu")
	t.Setenv("DBUS_SESSION_BUS_ADDRESS", "")
	t.Setenv("XDG_RUNTIME_DIR", t.TempDir())

	if err := sendLinuxNotification("Toast Title", "Toast Message"); err != nil {
		t.Fatal(err)
	}
	assertArgs(t, out, "--category", "Toast Title", "Toast Message")
}
