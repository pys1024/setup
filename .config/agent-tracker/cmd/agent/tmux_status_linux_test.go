package main

import (
	"encoding/json"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

func TestParseProcStatCPU(t *testing.T) {
	total, idle, ok := parseProcStatCPU("cpu  100 20 30 400 50 5 6 7 0 0")
	if !ok {
		t.Fatal("expected cpu line to parse")
	}
	if total != 618 || idle != 450 {
		t.Fatalf("total/idle = %d/%d, want 618/450", total, idle)
	}
	if _, _, ok := parseProcStatCPU("intr 123"); ok {
		t.Fatal("non-cpu line should not parse")
	}
}

func TestParseProcNetDev(t *testing.T) {
	output := `Inter-|   Receive                                                |  Transmit
 face |bytes    packets errs drop fifo frame compressed multicast|bytes    packets errs drop fifo colls carrier compressed
    lo: 1000 10 0 0 0 0 0 0 2000 20 0 0 0 0 0 0
  eth0: 12345 100 0 0 0 0 0 0 67890 200 0 0 0 0 0 0
`
	counters := parseProcNetDev(output)
	if got := counters["lo"]; got.InBytes != 1000 || got.OutBytes != 2000 {
		t.Fatalf("lo counters = %+v", got)
	}
	if got := counters["eth0"]; got.InBytes != 12345 || got.OutBytes != 67890 {
		t.Fatalf("eth0 counters = %+v", got)
	}
}

func TestParseProcNetRouteDefault(t *testing.T) {
	output := `Iface	Destination	Gateway 	Flags	RefCnt	Use	Metric	Mask		MTU	Window	IRTT
eth0	00000000	0100A8C0	0003	0	0	0	00000000	0	0	0
docker0	000011AC	00000000	0001	0	0	0	0000FFFF	0	0	0
`
	if got := parseProcNetRouteDefault(output); got != "eth0" {
		t.Fatalf("default interface = %q, want eth0", got)
	}
}

func TestBuildMemoryStatusCache(t *testing.T) {
	panes := "%1\t100\tdev\t0\n%2\t200\tdev\t1\n"
	processes := `1 0 100
100 1 1000
101 100 2000
200 1 3000
201 200 500
`
	cache := buildMemoryStatusCache(panes, processes)
	if got := cache.Pane["%1"]; got != "2.9M" {
		t.Fatalf("pane %%1 = %q, want 2.9M", got)
	}
	if got := cache.Pane["%2"]; got != "3.4M" {
		t.Fatalf("pane %%2 = %q, want 3.4M", got)
	}
	if got := cache.Window["dev:0"]; got != "2.9M" {
		t.Fatalf("window dev:0 = %q, want 2.9M", got)
	}
	if got := cache.Session["dev"]; got != "6.3M" {
		t.Fatalf("session dev = %q, want 6.3M", got)
	}
	if got := cache.Total; got != "6.3M" {
		t.Fatalf("total = %q, want 6.3M", got)
	}
}

func TestParseProcMeminfo(t *testing.T) {
	used, total, ok := parseProcMeminfo("MemTotal: 8000000 kB\nMemFree: 1000000 kB\nMemAvailable: 3000000 kB\n")
	if !ok || total != 8000000 || used != 5000000 {
		t.Fatalf("parseProcMeminfo = %d/%d, %v; want 5000000/8000000, true", used, total, ok)
	}
	used, total, ok = parseProcMeminfo("MemTotal: 8000000 kB\nMemFree: 1000000 kB\nBuffers: 200000 kB\nCached: 700000 kB\n")
	if !ok || total != 8000000 || used != 6100000 {
		t.Fatalf("parseProcMeminfo fallback = %d/%d, %v; want 6100000/8000000, true", used, total, ok)
	}
	if _, _, ok := parseProcMeminfo("MemFree: 1 kB\n"); ok {
		t.Fatal("meminfo without MemTotal should fail")
	}
}

func TestReadLinuxRAMUsage(t *testing.T) {
	path := filepath.Join(t.TempDir(), "meminfo")
	if err := os.WriteFile(path, []byte("MemTotal: 8000000 kB\nMemAvailable: 3000000 kB\n"), 0o644); err != nil {
		t.Fatal(err)
	}
	oldPath := statusProcMeminfoPath
	t.Cleanup(func() { statusProcMeminfoPath = oldPath })
	statusProcMeminfoPath = path
	used, total, ok := readLinuxRAMUsage()
	if !ok || used != 5000000 || total != 8000000 {
		t.Fatalf("readLinuxRAMUsage = %d/%d, %v; want 5000000/8000000, true", used, total, ok)
	}
}

func TestFormatMemoryKB(t *testing.T) {
	cases := map[int64]string{
		999:              "999K",
		1024:             "1.0M",
		3000:             "2.9M",
		1024 * 1024:      "1.0G",
		11 * 1024 * 1024: "11G",
	}
	for kb, want := range cases {
		if got := formatMemoryKB(kb); got != want {
			t.Fatalf("formatMemoryKB(%d) = %q, want %q", kb, got, want)
		}
	}
}

func TestLoadLinuxCPUStatusLabelUsesCachedBaseline(t *testing.T) {
	tempDir := t.TempDir()
	statPath := filepath.Join(tempDir, "stat")
	cachePath := filepath.Join(tempDir, "cpu.json")
	oldStatPath, oldCachePath, oldNow := statusProcStatPath, statusCPUCachePath, statusNow
	t.Cleanup(func() {
		statusProcStatPath, statusCPUCachePath, statusNow = oldStatPath, oldCachePath, oldNow
	})
	statusProcStatPath = statPath
	statusCPUCachePath = func() string { return cachePath }
	now := time.Unix(1000, 0)
	statusNow = func() time.Time { return now }

	writeStat := func(content string) {
		t.Helper()
		if err := os.WriteFile(statPath, []byte(content), 0o644); err != nil {
			t.Fatal(err)
		}
	}
	writeStat("cpu  100 0 0 900 0 0 0 0 0 0\n")
	if got := loadLinuxCPUStatusLabel(); got != "" {
		t.Fatalf("first sample label = %q, want empty", got)
	}
	now = now.Add(500 * time.Millisecond)
	writeStat("cpu  110 0 10 1080 0 0 0 0 0 0\n")
	if got := loadLinuxCPUStatusLabel(); got != "  10% " {
		t.Fatalf("second sample label = %q, want CPU 10%%", got)
	}
}

func TestRefreshNativeMemoryStatusCache(t *testing.T) {
	tempDir := t.TempDir()
	cachePath := filepath.Join(tempDir, "mem.json")
	oldPath, oldTmux, oldPS := statusMemoryCachePath, statusMemoryTmuxCommand, statusMemoryPSCommand
	t.Cleanup(func() {
		statusMemoryCachePath, statusMemoryTmuxCommand, statusMemoryPSCommand = oldPath, oldTmux, oldPS
	})
	statusMemoryCachePath = func() string { return cachePath }
	statusMemoryTmuxCommand = func() (string, error) { return "%1\t100\tdev\t0\n", nil }
	statusMemoryPSCommand = func() (string, error) { return "100 1 2048\n", nil }

	refreshNativeMemoryStatusCache()
	data, err := os.ReadFile(cachePath)
	if err != nil {
		t.Fatal(err)
	}
	var cache statusMemoryCache
	if err := json.Unmarshal(data, &cache); err != nil {
		t.Fatal(err)
	}
	if cache.Pane["%1"] != "2.0M" {
		t.Fatalf("pane memory = %q, want 2.0M", cache.Pane["%1"])
	}
}

func TestReadLinuxBatteryStatus(t *testing.T) {
	tempDir := t.TempDir()
	oldDir := statusPowerSupplyDir
	t.Cleanup(func() { statusPowerSupplyDir = oldDir })
	statusPowerSupplyDir = tempDir

	if _, _, ok := readLinuxBatteryStatus(); ok {
		t.Fatal("empty power-supply directory should hide battery")
	}
	if _, ok := loadBatteryStatusSegment(); ok {
		t.Fatal("missing battery should not render a segment")
	}

	mkdir := func(name string) string {
		dir := filepath.Join(tempDir, name)
		if err := os.MkdirAll(dir, 0o755); err != nil {
			t.Fatal(err)
		}
		return dir
	}
	write := func(path, content string) {
		t.Helper()
		if err := os.WriteFile(path, []byte(content), 0o644); err != nil {
			t.Fatal(err)
		}
	}
	bat0 := mkdir("BAT0")
	write(filepath.Join(bat0, "type"), "Battery\n")
	write(filepath.Join(bat0, "capacity"), "80\n")
	write(filepath.Join(bat0, "status"), "Discharging\n")
	ac := mkdir("AC")
	write(filepath.Join(ac, "type"), "Mains\n")

	percent, state, ok := readLinuxBatteryStatus()
	if !ok || percent != 80 || state != "discharging" {
		t.Fatalf("single battery = %d, %q, %v; want 80, discharging, true", percent, state, ok)
	}

	bat1 := mkdir("BAT1")
	write(filepath.Join(bat1, "type"), "Battery\n")
	write(filepath.Join(bat1, "energy_now"), "3000\n")
	write(filepath.Join(bat1, "energy_full"), "10000\n")
	write(filepath.Join(bat1, "status"), "Charging\n")
	percent, state, ok = readLinuxBatteryStatus()
	if !ok || percent != 55 || state != "charging" {
		t.Fatalf("two batteries = %d, %q, %v; want 55, charging, true", percent, state, ok)
	}

	segment, ok := loadBatteryStatusSegment()
	if !ok || !strings.Contains(segment.Text, "55%") || !strings.Contains(segment.Text, "+") {
		t.Fatalf("battery segment = %+v, %v; want 55%% and charging marker", segment, ok)
	}
}

func TestLoadSystemLoadAverageAndUptimeFromProc(t *testing.T) {
	tempDir := t.TempDir()
	loadPath := filepath.Join(tempDir, "loadavg")
	uptimePath := filepath.Join(tempDir, "uptime")
	if err := os.WriteFile(loadPath, []byte("0.75 0.50 0.25 1/100 1234\n"), 0o644); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(uptimePath, []byte("90061.25 200.00\n"), 0o644); err != nil {
		t.Fatal(err)
	}
	oldLoad, oldUptime := statusLoadAvgPath, statusUptimePath
	t.Cleanup(func() {
		statusLoadAvgPath, statusUptimePath = oldLoad, oldUptime
	})
	statusLoadAvgPath, statusUptimePath = loadPath, uptimePath

	if got, ok := loadSystemLoadAverage(); !ok || got != 0.75 {
		t.Fatalf("load average = %v, %v; want 0.75, true", got, ok)
	}
	if got, ok := loadSystemUptimeSeconds(); !ok || got != 90061 {
		t.Fatalf("uptime = %d, %v; want 90061, true", got, ok)
	}
	if got := loadUptimeStatusLabel(); got != " 󰅐 1d1h " {
		t.Fatalf("uptime label = %q", got)
	}
}
