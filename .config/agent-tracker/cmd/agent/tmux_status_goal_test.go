package main

import (
	"os"
	"path/filepath"
	"testing"
)

func TestLoadGoalWorkStatusLabelIncludesThreadName(t *testing.T) {
	home := t.TempDir()
	t.Setenv("HOME", home)
	goalDir := filepath.Join(home, ".cache", "agent")
	if err := os.MkdirAll(goalDir, 0o755); err != nil {
		t.Fatal(err)
	}
	data := `{
  "version": 1,
  "goals": {
    "ship-v2": {"id":"ship-v2","title":"Ship V2","created_at":"2026-01-01T00:00:00Z"}
  },
  "threads": {
    "th_1": {"id":"th_1","name":"drag-drop","goal_id":"ship-v2","window_id":"@0","created_at":"2026-01-01T00:00:00Z","updated_at":"2026-01-01T00:00:00Z"},
    "th_2": {"id":"th_2","name":"inbox","window_id":"@1","created_at":"2026-01-01T00:00:00Z","updated_at":"2026-01-01T00:00:00Z"}
  }
}`
	if err := os.WriteFile(filepath.Join(goalDir, "goals.json"), []byte(data), 0o644); err != nil {
		t.Fatal(err)
	}

	if got, want := loadGoalWorkStatusLabel("@0"), "Ship V2 › drag-drop"; got != want {
		t.Fatalf("goal thread label = %q, want %q", got, want)
	}
	if got, want := loadGoalWorkStatusLabel("@1"), "inbox"; got != want {
		t.Fatalf("ungoaled thread label = %q, want %q", got, want)
	}
}
