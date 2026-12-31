package main

import (
	"strings"
	"testing"
)

func TestMemoryScopeToggleOverridesAggregateSetting(t *testing.T) {
	modules := []string{
		statusRightModuleWindowMemory,
		statusRightModuleSessionMemory,
		statusRightModuleTotalMemory,
	}

	for _, module := range modules {
		t.Run(module, func(t *testing.T) {
			cfg := statusRightConfig{MemoryTotals: boolPtr(false)}

			cfg.setModuleEnabled(module, true)
			if !cfg.moduleEnabled(module) {
				t.Fatalf("expected %s to override disabled memory totals", module)
			}

			cfg.setModuleEnabled(module, false)
			if cfg.moduleEnabled(module) {
				t.Fatalf("expected %s to inherit disabled memory totals", module)
			}
		})
	}
}

func TestMemoryScopeToggleOverridesEnabledAggregateSetting(t *testing.T) {
	modules := []string{
		statusRightModuleWindowMemory,
		statusRightModuleSessionMemory,
		statusRightModuleTotalMemory,
	}

	for _, module := range modules {
		t.Run(module, func(t *testing.T) {
			cfg := statusRightConfig{MemoryTotals: boolPtr(true)}

			cfg.setModuleEnabled(module, false)
			if cfg.moduleEnabled(module) {
				t.Fatalf("expected %s to override enabled memory totals", module)
			}

			cfg.setModuleEnabled(module, true)
			if !cfg.moduleEnabled(module) {
				t.Fatalf("expected %s to inherit enabled memory totals", module)
			}
		})
	}
}

func TestParseLoadAverage(t *testing.T) {
	if got, ok := parseLoadAverage("0.42 0.38 0.31 1/234 5678\n"); !ok || got != 0.42 {
		t.Fatalf("parseLoadAverage(/proc/loadavg) = %v, %v; want 0.42, true", got, ok)
	}
	if got, ok := parseLoadAverage("{ 1.25 1.10 0.90 }"); !ok || got != 1.25 {
		t.Fatalf("parseLoadAverage(sysctl) = %v, %v; want 1.25, true", got, ok)
	}
	if _, ok := parseLoadAverage("not a number"); ok {
		t.Fatal("expected invalid load average to fail")
	}
}

func TestParseDFUsage(t *testing.T) {
	output := strings.Join([]string{
		"Filesystem 1024-blocks Used Available Capacity Mounted on",
		"/dev/sda1 100000 42000 53000 45% /",
	}, "\n")
	percent, totalKB, ok := parseDFUsage(output)
	if !ok || percent != 45 || totalKB != 100000 {
		t.Fatalf("parseDFUsage = %d, %d, %v; want 45, 100000, true", percent, totalKB, ok)
	}
	if _, _, ok := parseDFUsage("Filesystem 1024-blocks Used Available Capacity Mounted on"); ok {
		t.Fatal("expected header-only df output to fail")
	}
}

func TestParsePmsetBattery(t *testing.T) {
	output := "Now drawing from 'Battery Power'\n -InternalBattery-0 (id=123)\t85%; discharging; 2:10 remaining present: true\n"
	percent, state, ok := parsePmsetBattery(output)
	if !ok || percent != 85 || state != "discharging" {
		t.Fatalf("parsePmsetBattery = %d, %q, %v; want 85, discharging, true", percent, state, ok)
	}
	if percent, state, ok := parsePmsetBattery("-InternalBattery-0 (id=123)\t100%; charged; 0:00 remaining"); !ok || percent != 100 || state != "full" {
		t.Fatalf("charged battery = %d, %q, %v; want 100, full, true", percent, state, ok)
	}
	if _, _, ok := parsePmsetBattery("Now drawing from 'AC Power'"); ok {
		t.Fatal("expected AC-only pmset output to fail")
	}
}

func TestParseBootTime(t *testing.T) {
	output := "{ sec = 1700000000, usec = 123456 } Thu Nov 14 22:13:20 2023"
	boot, ok := parseBootTime(output)
	if !ok || boot != 1700000000 {
		t.Fatalf("parseBootTime = %d, %v; want 1700000000, true", boot, ok)
	}
	if _, ok := parseBootTime("invalid"); ok {
		t.Fatal("expected invalid boottime to fail")
	}
}

func TestFormatUptime(t *testing.T) {
	cases := map[int64]string{
		-1:               "0s",
		45:               "45s",
		125:              "2m",
		7500:             "2h5m",
		2*86400 + 3*3600: "2d3h",
	}
	for seconds, want := range cases {
		if got := formatUptime(seconds); got != want {
			t.Fatalf("formatUptime(%d) = %q, want %q", seconds, got, want)
		}
	}
}

func TestPickPrimaryIPv4(t *testing.T) {
	entries := []statusInterfaceAddress{
		{Name: "lo", IPv4: []string{"127.0.0.1"}},
		{Name: "docker0", IPv4: []string{"172.17.0.1"}},
		{Name: "enp7s0", IPv4: []string{"10.42.0.1"}},
		{Name: "wlp8s0", IPv4: []string{"not-an-ip", "10.18.69.107"}},
	}
	if got := pickPrimaryIPv4(entries, "wlp8s0"); got != "10.18.69.107" {
		t.Fatalf("preferred IPv4 = %q, want 10.18.69.107", got)
	}
	if got := pickPrimaryIPv4(entries, ""); got != "10.42.0.1" {
		t.Fatalf("fallback IPv4 = %q, want 10.42.0.1", got)
	}
	if got := pickPrimaryIPv4(entries, "missing0"); got != "10.42.0.1" {
		t.Fatalf("missing preferred IPv4 = %q, want 10.42.0.1", got)
	}
	if got := pickPrimaryIPv4(nil, "wlp8s0"); got != "" {
		t.Fatalf("empty interfaces IPv4 = %q, want empty", got)
	}
}

func TestFormatRAMUsage(t *testing.T) {
	const gigabyteKB = 1024 * 1024
	got := formatRAMUsage(2*gigabyteKB, 8*gigabyteKB)
	want := " 󰍛 25% "
	if got != want {
		t.Fatalf("formatRAMUsage = %q, want %q", got, want)
	}
	if got := formatRAMUsage(1, 0); got != "" {
		t.Fatalf("zero total should be empty, got %q", got)
	}
}

func TestParseDarwinVMStat(t *testing.T) {
	output := `Mach Virtual Memory Statistics: (page size of 16384 bytes)
Pages free:                               100.
Pages active:                             500.
Pages inactive:                           200.
Pages speculative:                        100.
Pages wired down:                          50.
`
	totalBytes := uint64(1000 * 16384)
	used, ok := parseDarwinVMStat(output, totalBytes)
	if !ok || used != 600*16384 {
		t.Fatalf("parseDarwinVMStat = %d, %v; want %d, true", used, ok, 600*16384)
	}
	if _, ok := parseDarwinVMStat("Pages active: 1.", totalBytes); ok {
		t.Fatal("vm_stat without Pages free should fail")
	}
}

func TestStatusRightNewModulesDefaultAndToggle(t *testing.T) {
	modules := []string{
		statusRightModuleLoad,
		statusRightModuleIP,
		statusRightModuleRAM,
		statusRightModuleDisk,
		statusRightModuleBattery,
		statusRightModuleUptime,
	}
	for _, module := range modules {
		if !isValidStatusRightModule(module) {
			t.Fatalf("%s should be a valid status-right module", module)
		}
		if !defaultStatusRightModuleEnabled(module) {
			t.Fatalf("%s should be enabled by default", module)
		}
		cfg := statusRightConfig{}
		if !cfg.moduleEnabled(module) {
			t.Fatalf("%s should be enabled with empty config", module)
		}
		cfg.setModuleEnabled(module, false)
		if cfg.moduleEnabled(module) {
			t.Fatalf("%s should be disabled after setModuleEnabled(false)", module)
		}
		cfg.setModuleEnabled(module, true)
		if !cfg.moduleEnabled(module) || !cfg.isDefault() {
			t.Fatalf("%s should return to its default-enabled state", module)
		}
	}
}
