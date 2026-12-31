package main

import (
	"os"
	"path/filepath"
	"runtime"
	"testing"
)

func TestClipboardCommandFallbackOnLinux(t *testing.T) {
	if runtime.GOOS != "linux" {
		t.Skip("linux clipboard candidates")
	}
	tempDir := t.TempDir()
	statePath := filepath.Join(tempDir, "clipboard.txt")
	script := "#!/bin/sh\n" +
		"if [ \"$1\" = \"-selection\" ] && [ \"$3\" = \"-o\" ]; then\n" +
		"  /bin/cat \"" + statePath + "\"\n" +
		"else\n" +
		"  /bin/cat > \"" + statePath + "\"\n" +
		"fi\n"
	xclipPath := filepath.Join(tempDir, "xclip")
	if err := os.WriteFile(xclipPath, []byte(script), 0o755); err != nil {
		t.Fatal(err)
	}
	t.Setenv("PATH", tempDir+":"+os.Getenv("PATH"))
	t.Setenv("DISPLAY", ":99")
	t.Setenv("WAYLAND_DISPLAY", "")

	if err := writeSystemClipboard([]byte("from-agent")); err != nil {
		t.Fatalf("writeSystemClipboard: %v", err)
	}
	got, err := readSystemClipboard()
	if err != nil {
		t.Fatalf("readSystemClipboard: %v", err)
	}
	if string(got) != "from-agent" {
		t.Fatalf("clipboard = %q, want from-agent", string(got))
	}
}
