package main

import (
	"bytes"
	"fmt"
	"os"
	"os/exec"
	"runtime"
	"strings"
)

type clipboardCandidate struct {
	name string
	args []string
}

func clipboardReadCandidates() []clipboardCandidate {
	candidates := make([]clipboardCandidate, 0, 5)
	if runtime.GOOS == "linux" {
		if strings.TrimSpace(os.Getenv("WAYLAND_DISPLAY")) != "" {
			candidates = append(candidates, clipboardCandidate{name: "wl-paste", args: []string{"--no-newline"}})
			candidates = append(candidates, clipboardCandidate{name: "wl-paste"})
		}
		if strings.TrimSpace(os.Getenv("DISPLAY")) != "" {
			candidates = append(candidates,
				clipboardCandidate{name: "xclip", args: []string{"-selection", "clipboard", "-o"}},
				clipboardCandidate{name: "xsel", args: []string{"-o", "--clipboard"}},
			)
		}
	}
	candidates = append(candidates, clipboardCandidate{name: "pbpaste"})
	if runtime.GOOS == "linux" {
		candidates = append(candidates, clipboardCandidate{name: "powershell.exe", args: []string{"-NoProfile", "-Command", "Get-Clipboard"}})
	}
	return candidates
}

func clipboardWriteCandidates() []clipboardCandidate {
	candidates := make([]clipboardCandidate, 0, 5)
	if runtime.GOOS == "linux" {
		if strings.TrimSpace(os.Getenv("WAYLAND_DISPLAY")) != "" {
			candidates = append(candidates, clipboardCandidate{name: "wl-copy"})
		}
		if strings.TrimSpace(os.Getenv("DISPLAY")) != "" {
			candidates = append(candidates,
				clipboardCandidate{name: "xclip", args: []string{"-selection", "clipboard"}},
				clipboardCandidate{name: "xsel", args: []string{"--clipboard", "--input"}},
			)
		}
	}
	candidates = append(candidates, clipboardCandidate{name: "pbcopy"})
	if runtime.GOOS == "linux" {
		candidates = append(candidates, clipboardCandidate{name: "powershell.exe", args: []string{"-NoProfile", "-Command", "Set-Clipboard -Value ([Console]::In.ReadToEnd())"}})
	}
	return candidates
}

func readSystemClipboard() ([]byte, error) {
	var lastErr error
	for _, candidate := range clipboardReadCandidates() {
		bin, err := exec.LookPath(candidate.name)
		if err != nil {
			continue
		}
		cmd := exec.Command(bin, candidate.args...)
		cmd.Stderr = nil
		out, err := cmd.Output()
		if err == nil {
			return out, nil
		}
		lastErr = err
	}
	if lastErr != nil {
		return nil, fmt.Errorf("read clipboard: %w", lastErr)
	}
	return nil, fmt.Errorf("no clipboard tool found (install xclip, xsel, or wl-clipboard)")
}

func writeSystemClipboard(data []byte) error {
	var lastErr error
	for _, candidate := range clipboardWriteCandidates() {
		bin, err := exec.LookPath(candidate.name)
		if err != nil {
			continue
		}
		cmd := exec.Command(bin, candidate.args...)
		cmd.Stdin = bytes.NewReader(data)
		var stderr bytes.Buffer
		cmd.Stderr = &stderr
		if err := cmd.Run(); err == nil {
			return nil
		} else {
			message := strings.TrimSpace(stderr.String())
			if message != "" {
				lastErr = fmt.Errorf("%s: %s", err, message)
			} else {
				lastErr = err
			}
		}
	}
	if lastErr != nil {
		return fmt.Errorf("write clipboard: %w", lastErr)
	}
	return fmt.Errorf("no clipboard tool found (install xclip, xsel, or wl-clipboard)")
}
