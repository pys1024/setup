package main

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestParseSecretFile(t *testing.T) {
	data := `# comment
export FOO=bar
QUOTED="hello world"
SINGLE='s value'
SPACED = trimmed
`
	for key, want := range map[string]string{
		"FOO":     "bar",
		"QUOTED":  "hello world",
		"SINGLE":  "s value",
		"SPACED":  "trimmed",
		"MISSING": "",
	} {
		if got := parseSecretFile(data, key); got != want {
			t.Fatalf("parseSecretFile(%q) = %q, want %q", key, got, want)
		}
	}
}

func TestLoadSecretFallsBackToSecretsFile(t *testing.T) {
	tempDir := t.TempDir()
	secretsPath := filepath.Join(tempDir, "secrets.env")
	if err := os.WriteFile(secretsPath, []byte("TEST_SECRET_FILE=from-file\n"), 0o600); err != nil {
		t.Fatal(err)
	}
	t.Setenv("SETUP_SECRETS_FILE", secretsPath)
	t.Setenv("XDG_CONFIG_HOME", filepath.Join(tempDir, "xdg"))
	t.Setenv("TEST_SECRET_FILE", "")

	value, err := loadSecret("TEST_SECRET_FILE", "service", "account")
	if err != nil || value != "from-file" {
		t.Fatalf("loadSecret = %q, %v; want from-file", value, err)
	}
	t.Setenv("TEST_SECRET_FILE", "from-env")
	value, err = loadSecret("TEST_SECRET_FILE", "service", "account")
	if err != nil || value != "from-env" {
		t.Fatalf("loadSecret env = %q, %v; want from-env", value, err)
	}
	t.Setenv("TEST_SECRET_FILE", "")
	if _, err := loadSecret("MISSING_SECRET_FILE", "service", "account"); err == nil || !strings.Contains(err.Error(), "secrets.env") {
		t.Fatalf("missing secret error = %v, want secrets.env hint", err)
	}
}
