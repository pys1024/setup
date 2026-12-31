package main

import (
	"math"
	"strings"
	"testing"
	"time"
)

func TestActivityResidentMemoryFallsBackToRSS(t *testing.T) {
	proc := &activityProcess{RSSKB: 4096}
	if got := activityResidentMemoryMB(proc); got != 4 {
		t.Fatalf("activityResidentMemoryMB() = %v, want 4", got)
	}
	if got := activityTotalMemoryMB(proc); got != 4 {
		t.Fatalf("activityTotalMemoryMB() = %v, want 4", got)
	}
}

func TestActivityViewFitsTerminalHeight(t *testing.T) {
	m := newActivityMonitorModel("@1", true)
	m.width = 120
	m.height = 20
	view := m.View()
	if !strings.Contains(view, "Activity Monitor") {
		t.Fatalf("view missing title: %q", view)
	}
	if lines := strings.Count(view, "\n") + 1; lines > m.height {
		t.Fatalf("view height = %d lines, want <= %d", lines, m.height)
	}
}

func TestParseActivityMemoryPS(t *testing.T) {
	output := strings.Join([]string{
		"  101  4096",
		"  202  2048",
		"bad line",
		"  303 0",
	}, "\n")
	got := parseActivityMemoryPS(output)
	if len(got) != 2 {
		t.Fatalf("len(parseActivityMemoryPS) = %d, want 2: %#v", len(got), got)
	}
	if got[101].ResidentMB != 4 || got[202].ResidentMB != 2 {
		t.Fatalf("unexpected memory map: %#v", got)
	}
}

func TestParseActivityNetworkSS(t *testing.T) {
	output := strings.Join([]string{
		"State Recv-Q Send-Q Local Address:Port Peer Address:Port Process",
		`ESTAB 0 0 10.0.0.2:1234 1.2.3.4:443 users:(("app",pid=101,fd=5))`,
		"\t cubic wscale:7,7 bytes_sent:1000 bytes_received:500",
		`ESTAB 0 0 10.0.0.2:1235 1.2.3.4:443 users:(("app",pid=101,fd=6))`,
		"\t cubic wscale:7,7 bytes_sent:200 bytes_received:300",
		`ESTAB 0 0 10.0.0.2:1236 1.2.3.4:443 users:(("one",pid=202,fd=1),("two",pid=303,fd=2))`,
		"\t cubic wscale:7,7 bytes_sent:50 bytes_received:70",
		`ESTAB 0 0 10.0.0.2:1237 1.2.3.4:443 users:(("idle",pid=404,fd=7))`,
		"\t cubic wscale:7,7 bytes_sent:0 bytes_received:0",
	}, "\n")

	got := parseActivityNetworkSS(output)
	if len(got) != 4 {
		t.Fatalf("len(parseActivityNetworkSS) = %d, want 4: %#v", len(got), got)
	}
	if got[101].BytesOut != 1200 || got[101].BytesIn != 800 {
		t.Fatalf("pid 101 totals = %#v, want out=1200 in=800", got[101])
	}
	if got[202].BytesOut != 50 || got[202].BytesIn != 70 {
		t.Fatalf("pid 202 totals = %#v, want out=50 in=70", got[202])
	}
	if got[303].BytesOut != 50 || got[303].BytesIn != 70 {
		t.Fatalf("pid 303 totals = %#v, want out=50 in=70", got[303])
	}
	if got[404].BytesOut != 0 || got[404].BytesIn != 0 {
		t.Fatalf("pid 404 totals = %#v, want 0/0", got[404])
	}
}

func TestApplyActivityNetworkRates(t *testing.T) {
	previous := map[int]activityNetwork{
		101: {PID: 101, BytesIn: 500, BytesOut: 1000},
	}
	current := map[int]activityNetwork{
		101: {PID: 101, BytesIn: 2548, BytesOut: 3048},
		202: {PID: 202, BytesIn: 900, BytesOut: 900},
	}
	got := applyActivityNetworkRates(current, previous, 2)
	if math.Abs(got[101].DownKBps-1) > 0.0001 || math.Abs(got[101].UpKBps-1) > 0.0001 {
		t.Fatalf("pid 101 rates = %#v, want down=1 up=1", got[101])
	}
	if got[202].DownKBps != 0 || got[202].UpKBps != 0 {
		t.Fatalf("new pid rates = %#v, want 0/0", got[202])
	}
}

func TestParseActivityPortsSS(t *testing.T) {
	output := strings.Join([]string{
		"Netid State Recv-Q Send-Q Local Address:Port Peer Address:Port Process",
		`tcp LISTEN 0 4096 127.0.0.1:8080 0.0.0.0:* users:(("server",pid=123,fd=3))`,
		`udp UNCONN 0 0 127.0.0.53%lo:53 0.0.0.0:* users:(("resolved",pid=123,fd=4))`,
		`tcp LISTEN 0 4096 [::]:9090 [::]:* users:(("other",pid=456,fd=5))`,
		`tcp LISTEN 0 4096 0.0.0.0:22 0.0.0.0:* users:(("sshd",pid=789,fd=6))`,
	}, "\n")
	got := parseActivityPortsSS(output, map[int]bool{123: true})
	if len(got) != 1 {
		t.Fatalf("len(parseActivityPortsSS) = %d, want 1: %#v", len(got), got)
	}
	if strings.Join(got[123], ",") != "53,8080" {
		t.Fatalf("pid 123 ports = %v, want [53 8080]", got[123])
	}
}

func TestCollectActivitySnapshotLoadsPortsOnInitial(t *testing.T) {
	origTmux := activityTmuxPanesLoader
	origMemory := activityMemoryLoader
	origNetwork := activityNetworkLoader
	origProcesses := activityProcessLoader
	origPorts := activityPortsLoader
	defer func() {
		activityTmuxPanesLoader = origTmux
		activityMemoryLoader = origMemory
		activityNetworkLoader = origNetwork
		activityProcessLoader = origProcesses
		activityPortsLoader = origPorts
	}()
	activityTmuxPanesLoader = func() (map[int]*activityTmuxLocation, error) {
		return map[int]*activityTmuxLocation{}, nil
	}
	activityMemoryLoader = func() (map[int]activityMemory, error) {
		return map[int]activityMemory{123: {ResidentMB: 10}}, nil
	}
	activityNetworkLoader = func(map[int]activityNetwork, time.Time, time.Time) (map[int]activityNetwork, error) {
		return map[int]activityNetwork{}, nil
	}
	activityProcessLoader = func(map[int]activityMemory, map[int]*activityTmuxLocation) (map[int]*activityProcess, error) {
		return map[int]*activityProcess{123: {PID: 123, ResidentMB: 10}}, nil
	}
	portCalls := 0
	activityPortsLoader = func(pids []int) (map[int][]string, error) {
		portCalls++
		if len(pids) != 1 || pids[0] != 123 {
			t.Fatalf("port loader pids = %v, want [123]", pids)
		}
		return map[int][]string{123: {"8080"}}, nil
	}

	snapshot, err := collectActivitySnapshot(activityRefreshInput{Initial: true, ShowAll: true})
	if err != nil {
		t.Fatalf("collectActivitySnapshot() error = %v", err)
	}
	if portCalls != 1 {
		t.Fatalf("port loader calls = %d, want 1", portCalls)
	}
	if strings.Join(snapshot.Processes[123].Ports, ",") != "8080" {
		t.Fatalf("process ports = %v, want [8080]", snapshot.Processes[123].Ports)
	}
}

func TestOpenActivityPanelSchedulesRefreshAndTickWhenInFlight(t *testing.T) {
	runtime := &paletteRuntime{windowID: "@1"}
	model := newPaletteModel(runtime, paletteUIState{Mode: paletteModeList})
	model.activity = newActivityMonitorModel("@1", true)
	model.activity.refreshInFlight = true
	cmd, err := model.openActivityPanel()
	if err != nil {
		t.Fatalf("openActivityPanel() error = %v", err)
	}
	if cmd == nil {
		t.Fatal("openActivityPanel() did not schedule refresh/tick while refresh is in flight")
	}
	if !model.activity.pendingForce {
		t.Fatal("openActivityPanel() did not queue a force refresh while refresh is in flight")
	}
}

func TestPaletteAcceptsActivityRefreshOutsideActivityMode(t *testing.T) {
	runtime := &paletteRuntime{windowID: "@1"}
	model := newPaletteModel(runtime, paletteUIState{Mode: paletteModeList})
	model.activity = newActivityMonitorModel("@1", true)
	model.activity.refreshInFlight = true
	snapshot := &activitySnapshot{
		Processes:   map[int]*activityProcess{123: {PID: 123}},
		RefreshedAt: time.Now(),
	}
	model.Update(activityRefreshMsg{snapshot: snapshot})
	if model.activity.refreshInFlight {
		t.Fatal("activity refresh remained in flight after palette handled its message")
	}
	if len(model.activity.processes) != 1 {
		t.Fatalf("activity snapshot not applied: %d processes", len(model.activity.processes))
	}
}

func TestPaletteActivityModeStartsInitialRefresh(t *testing.T) {
	runtime := &paletteRuntime{windowID: "@1"}
	model := newPaletteModel(runtime, paletteUIState{Mode: paletteModeActivity})
	if model.initCmd == nil {
		t.Fatal("activity mode discarded initial refresh command")
	}
	if model.activity == nil || !model.activity.refreshInFlight {
		t.Fatal("activity mode did not start initial refresh")
	}
}
