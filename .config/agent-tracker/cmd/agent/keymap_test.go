package main

import (
	"strings"
	"testing"

	tea "github.com/charmbracelet/bubbletea"
)

func TestStatusRightPanelNavigationKeys(t *testing.T) {
	m := newStatusRightPanelModel()
	if len(m.entries) < 2 {
		t.Fatalf("expected multiple status-right entries, got %d", len(m.entries))
	}
	send := func(key string) {
		t.Helper()
		m.Update(tea.KeyMsg{Type: tea.KeyRunes, Runes: []rune(key)})
	}
	send("j")
	if m.selected != 1 {
		t.Fatalf("j selected = %d, want 1", m.selected)
	}
	send("k")
	if m.selected != 0 {
		t.Fatalf("k selected = %d, want 0", m.selected)
	}
	send("e")
	if m.selected != 1 {
		t.Fatalf("legacy e selected = %d, want 1", m.selected)
	}
	send("u")
	if m.selected != 0 {
		t.Fatalf("legacy u selected = %d, want 0", m.selected)
	}
}

func TestActionListAltJKLeavesPlainLettersForFilter(t *testing.T) {
	actions := []paletteAction{{Title: "one"}, {Title: "two"}, {Title: "three"}}
	p := newActionListPanel(actions, nil)
	if _, handled := p.handleKey("alt+j"); !handled || p.selected != 1 {
		t.Fatalf("alt+j handled=%v selected=%d, want true, 1", handled, p.selected)
	}
	if _, handled := p.handleKey("j"); !handled {
		t.Fatal("plain j should be handled as filter input")
	}
	if string(p.filter) != "j" {
		t.Fatalf("plain j filter = %q, want j", string(p.filter))
	}
}

func TestActivityMonitorHJKLAndActionKeyConflicts(t *testing.T) {
	m := &activityMonitorBT{
		rows:        []activityRow{{PID: 1}, {PID: 2}},
		selectedRow: 0,
		selectedPID: 1,
		sortKey:     activitySortCPU,
		processes:   map[int]*activityProcess{1: {PID: 1}, 2: {PID: 2}},
	}
	m.updateNormal("j")
	if m.selectedRow != 1 {
		t.Fatalf("j selectedRow = %d, want 1", m.selectedRow)
	}
	m.updateNormal("k")
	if m.selectedRow != 0 {
		t.Fatalf("k selectedRow = %d, want 0", m.selectedRow)
	}
	m.updateNormal("l")
	if m.sortKey != activitySortMemory {
		t.Fatalf("l sortKey = %v, want memory", m.sortKey)
	}
	m.updateNormal("h")
	if m.sortKey != activitySortCPU {
		t.Fatalf("h sortKey = %v, want cpu", m.sortKey)
	}
	m.updateNormal("J")
	if m.sortKey != activitySortDownload {
		t.Fatalf("J sortKey = %v, want download", m.sortKey)
	}
	m.updateNormal("K")
	if m.sortKey != activitySortUpload {
		t.Fatalf("K sortKey = %v, want upload", m.sortKey)
	}
	m.updateNormal("p")
	if !m.lockSelection {
		t.Fatal("p should toggle follow selection")
	}
}

func TestGoalPickerFilterDoesNotInterceptPlainLetters(t *testing.T) {
	m := &goalPanelModel{
		mode: goalModeSetGoal,
		picker: []goalPickerItem{
			{ID: "a", Label: "Alpha"},
			{ID: "b", Label: "Beta"},
		},
	}
	m.updatePicker("j")
	if got := string(m.pickerFilter); got != "j" {
		t.Fatalf("plain j filter = %q, want j", got)
	}
	m.pickerFilter = nil
	m.inputCursor = 0
	m.pickerCursor = 0
	m.updatePicker("u")
	if got := string(m.pickerFilter); got != "u" {
		t.Fatalf("plain u filter = %q, want u", got)
	}
	m.pickerFilter = nil
	m.inputCursor = 0
	m.pickerCursor = 0
	m.updatePicker("alt+j")
	if m.pickerCursor != 1 {
		t.Fatalf("alt+j pickerCursor = %d, want 1", m.pickerCursor)
	}
	m.updatePicker("alt+k")
	if m.pickerCursor != 0 {
		t.Fatalf("alt+k pickerCursor = %d, want 0", m.pickerCursor)
	}
}

func TestStatusRightUnavailableBatteryShowsNA(t *testing.T) {
	oldDir := statusPowerSupplyDir
	t.Cleanup(func() { statusPowerSupplyDir = oldDir })
	statusPowerSupplyDir = t.TempDir()
	if statusRightModuleAvailable(statusRightModuleBattery) {
		t.Fatal("missing power supply directory should make battery unavailable")
	}
	view := newStatusRightPanelModel().render(newPaletteStyles(), 100, 80)
	if !strings.Contains(view, "N/A") || !strings.Contains(view, "Not available on this host") {
		t.Fatalf("status-right view should mark unavailable battery, got %q", view)
	}
	if got := statusRightVisibilityText(true, false); got != "Not available on this host" {
		t.Fatalf("visibility text = %q", got)
	}
}
