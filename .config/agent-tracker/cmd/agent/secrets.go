package main

import (
	"os"
	"path/filepath"
	"strings"
)

func secretFilePaths() []string {
	paths := make([]string, 0, 2)
	if custom := strings.TrimSpace(os.Getenv("SETUP_SECRETS_FILE")); custom != "" {
		paths = append(paths, custom)
	}
	configDir := strings.TrimSpace(os.Getenv("XDG_CONFIG_HOME"))
	if configDir == "" {
		if home, err := os.UserHomeDir(); err == nil {
			configDir = filepath.Join(home, ".config")
		}
	}
	if configDir != "" {
		path := filepath.Join(configDir, "setup", "secrets.env")
		if len(paths) == 0 || paths[0] != path {
			paths = append(paths, path)
		}
	}
	return paths
}

func parseSecretFile(data, key string) string {
	for _, rawLine := range strings.Split(data, "\n") {
		line := strings.TrimSpace(rawLine)
		if line == "" || strings.HasPrefix(line, "#") {
			continue
		}
		line = strings.TrimSpace(strings.TrimPrefix(line, "export "))
		name, value, ok := strings.Cut(line, "=")
		if !ok || strings.TrimSpace(name) != key {
			continue
		}
		value = strings.TrimSpace(value)
		if len(value) >= 2 {
			if (value[0] == '"' && value[len(value)-1] == '"') || (value[0] == '\'' && value[len(value)-1] == '\'') {
				value = value[1 : len(value)-1]
			}
		}
		return strings.TrimSpace(value)
	}
	return ""
}

func loadSecretFromFiles(key string) string {
	for _, path := range secretFilePaths() {
		data, err := os.ReadFile(path)
		if err != nil {
			continue
		}
		if value := parseSecretFile(string(data), key); value != "" {
			return value
		}
	}
	return ""
}
