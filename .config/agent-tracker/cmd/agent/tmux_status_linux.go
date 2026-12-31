package main

import (
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"time"
)

var (
	statusProcStatPath     = "/proc/stat"
	statusProcMeminfoPath  = "/proc/meminfo"
	statusProcNetDevPath   = "/proc/net/dev"
	statusProcNetRoutePath = "/proc/net/route"
)

var statusCPUCachePath = func() string {
	return filepath.Join(os.TempDir(), "agent-tmux-cpu-rate.json")
}

var statusMemoryTmuxCommand = func() (string, error) {
	out, err := statusCommandOutput("tmux", "list-panes", "-a", "-F", "#{pane_id}\t#{pane_pid}\t#{session_name}\t#{window_index}")
	return string(out), err
}

var statusMemoryPSCommand = func() (string, error) {
	out, err := statusCommandOutput("ps", "axww", "-o", "pid=,ppid=,rss=")
	return string(out), err
}

type statusCPUSample struct {
	Total     uint64  `json:"total"`
	Idle      uint64  `json:"idle"`
	Percent   float64 `json:"percent"`
	SampledAt int64   `json:"sampled_at_unix_ms"`
}

func readLinuxCPUTotals() (uint64, uint64, bool) {
	data, err := os.ReadFile(statusProcStatPath)
	if err != nil {
		return 0, 0, false
	}
	for _, line := range strings.Split(string(data), "\n") {
		if strings.HasPrefix(strings.TrimSpace(line), "cpu ") {
			return parseProcStatCPU(line)
		}
	}
	return 0, 0, false
}

func parseProcStatCPU(line string) (uint64, uint64, bool) {
	fields := strings.Fields(strings.TrimSpace(line))
	if len(fields) < 5 || fields[0] != "cpu" {
		return 0, 0, false
	}
	limit := len(fields)
	if limit > 9 {
		limit = 9
	}
	var total uint64
	var idle uint64
	for i := 1; i < limit; i++ {
		value, err := strconv.ParseUint(fields[i], 10, 64)
		if err != nil {
			return 0, 0, false
		}
		total += value
		if i == 4 || i == 5 {
			idle += value
		}
	}
	if total == 0 {
		return 0, 0, false
	}
	return total, idle, true
}

func readStatusCPUSample() statusCPUSample {
	data, err := os.ReadFile(statusCPUCachePath())
	if err != nil {
		return statusCPUSample{}
	}
	var sample statusCPUSample
	if json.Unmarshal(data, &sample) != nil {
		return statusCPUSample{}
	}
	return sample
}

func writeStatusCPUSample(sample statusCPUSample) {
	data, err := json.Marshal(sample)
	if err != nil {
		return
	}
	path := statusCPUCachePath()
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		return
	}
	tmp := path + ".tmp"
	if err := os.WriteFile(tmp, data, 0o644); err != nil {
		return
	}
	_ = os.Rename(tmp, path)
}

func loadLinuxCPUStatusLabel() string {
	total, idle, ok := readLinuxCPUTotals()
	if !ok {
		return ""
	}
	now := statusNow().UnixMilli()
	previous := readStatusCPUSample()
	current := statusCPUSample{Total: total, Idle: idle, Percent: -1, SampledAt: now}
	if previous.SampledAt > 0 {
		current.Percent = previous.Percent
	}
	if previous.SampledAt > 0 && now > previous.SampledAt && total >= previous.Total && idle >= previous.Idle {
		elapsed := now - previous.SampledAt
		if elapsed < networkRateMinWindowMS {
			current = previous
		} else if deltaTotal := total - previous.Total; deltaTotal > 0 {
			deltaIdle := idle - previous.Idle
			if deltaIdle > deltaTotal {
				deltaIdle = deltaTotal
			}
			current.Percent = float64(deltaTotal-deltaIdle) * 100 / float64(deltaTotal)
		} else {
			current = previous
		}
	}
	writeStatusCPUSample(current)
	if current.Percent < 0 {
		return ""
	}
	return fmt.Sprintf(" %s %s ", statusIconCPU, formatUsagePercent(current.Percent))
}

func loadLinuxNetworkCounters() (map[string]statusNetworkCounter, error) {
	data, err := os.ReadFile(statusProcNetDevPath)
	if err != nil {
		return nil, err
	}
	return parseProcNetDev(string(data)), nil
}

func parseProcNetDev(output string) map[string]statusNetworkCounter {
	counters := map[string]statusNetworkCounter{}
	for _, line := range strings.Split(output, "\n") {
		name, rest, ok := strings.Cut(line, ":")
		if !ok {
			continue
		}
		name = strings.TrimSpace(name)
		fields := strings.Fields(rest)
		if name == "" || len(fields) < 9 {
			continue
		}
		inBytes, err := strconv.ParseUint(fields[0], 10, 64)
		if err != nil {
			continue
		}
		outBytes, err := strconv.ParseUint(fields[8], 10, 64)
		if err != nil {
			continue
		}
		counters[name] = statusNetworkCounter{InBytes: inBytes, OutBytes: outBytes}
	}
	return counters
}

func loadLinuxDefaultInterface() string {
	data, err := os.ReadFile(statusProcNetRoutePath)
	if err != nil {
		return ""
	}
	return parseProcNetRouteDefault(string(data))
}

func parseProcNetRouteDefault(output string) string {
	for _, line := range strings.Split(output, "\n") {
		fields := strings.Fields(line)
		if len(fields) < 8 || strings.EqualFold(fields[0], "Iface") {
			continue
		}
		if fields[1] == "00000000" && fields[7] == "00000000" {
			return fields[0]
		}
	}
	return ""
}

func refreshNativeMemoryStatusCache() {
	path := statusMemoryCachePath()
	if info, err := os.Stat(path); err == nil && time.Since(info.ModTime()) < memoryCacheFreshFor {
		return
	}
	cache, ok := collectNativeMemoryStatusCache()
	if !ok {
		return
	}
	data, err := json.Marshal(cache)
	if err != nil {
		return
	}
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		return
	}
	tmp := path + ".tmp"
	if err := os.WriteFile(tmp, data, 0o644); err != nil {
		return
	}
	_ = os.Rename(tmp, path)
}

func collectNativeMemoryStatusCache() (statusMemoryCache, bool) {
	panesOutput, err := statusMemoryTmuxCommand()
	if err != nil {
		return statusMemoryCache{}, false
	}
	psOutput, err := statusMemoryPSCommand()
	if err != nil {
		return statusMemoryCache{}, false
	}
	return buildMemoryStatusCache(panesOutput, psOutput), true
}

type memoryProcessInfo struct {
	ppid     int
	rssKB    int64
	children []int
}

func buildMemoryStatusCache(panesOutput, psOutput string) statusMemoryCache {
	processes := map[int]*memoryProcessInfo{}
	for _, line := range strings.Split(psOutput, "\n") {
		fields := strings.Fields(strings.TrimSpace(line))
		if len(fields) < 3 {
			continue
		}
		pid, pidErr := strconv.Atoi(fields[0])
		ppid, ppidErr := strconv.Atoi(fields[1])
		rss, rssErr := strconv.ParseInt(fields[2], 10, 64)
		if pidErr != nil || ppidErr != nil || rssErr != nil || pid <= 0 {
			continue
		}
		if rss < 0 {
			rss = 0
		}
		processes[pid] = &memoryProcessInfo{ppid: ppid, rssKB: rss}
	}
	for pid, info := range processes {
		if parent := processes[info.ppid]; parent != nil && info.ppid != pid {
			parent.children = append(parent.children, pid)
		}
	}
	subtree := map[int]int64{}
	visiting := map[int]bool{}
	var sumSubtree func(int) int64
	sumSubtree = func(pid int) int64 {
		if value, ok := subtree[pid]; ok {
			return value
		}
		info := processes[pid]
		if info == nil || visiting[pid] {
			return 0
		}
		visiting[pid] = true
		total := info.rssKB
		for _, child := range info.children {
			total += sumSubtree(child)
		}
		delete(visiting, pid)
		subtree[pid] = total
		return total
	}

	paneMemory := map[string]int64{}
	windowMemory := map[string]int64{}
	sessionMemory := map[string]int64{}
	var totalMemory int64
	for _, line := range strings.Split(panesOutput, "\n") {
		parts := strings.Split(strings.TrimSuffix(line, "\r"), "\t")
		if len(parts) < 4 {
			continue
		}
		paneID := strings.TrimSpace(parts[0])
		pid, err := strconv.Atoi(strings.TrimSpace(parts[1]))
		session := strings.TrimSpace(parts[2])
		windowIndex := strings.TrimSpace(parts[3])
		if paneID == "" || err != nil || pid <= 0 {
			continue
		}
		kb := sumSubtree(pid)
		paneMemory[paneID] += kb
		windowKey := session + ":" + windowIndex
		windowMemory[windowKey] += kb
		sessionMemory[session] += kb
		totalMemory += kb
	}

	cache := statusMemoryCache{
		Pane:    map[string]string{},
		Window:  map[string]string{},
		Session: map[string]string{},
	}
	for key, value := range paneMemory {
		cache.Pane[key] = formatMemoryKB(value)
	}
	for key, value := range windowMemory {
		cache.Window[key] = formatMemoryKB(value)
	}
	for key, value := range sessionMemory {
		cache.Session[key] = formatMemoryKB(value)
	}
	cache.Total = formatMemoryKB(totalMemory)
	return cache
}

func readLinuxRAMUsage() (uint64, uint64, bool) {
	data, err := os.ReadFile(statusProcMeminfoPath)
	if err != nil {
		return 0, 0, false
	}
	return parseProcMeminfo(string(data))
}

func parseProcMeminfo(output string) (uint64, uint64, bool) {
	var totalKB, freeKB, buffersKB, cachedKB, availableKB uint64
	hasAvailable := false
	for _, line := range strings.Split(output, "\n") {
		key, rest, ok := strings.Cut(line, ":")
		if !ok {
			continue
		}
		fields := strings.Fields(rest)
		if len(fields) == 0 {
			continue
		}
		value, err := strconv.ParseUint(fields[0], 10, 64)
		if err != nil {
			continue
		}
		switch strings.TrimSpace(key) {
		case "MemTotal":
			totalKB = value
		case "MemFree":
			freeKB = value
		case "Buffers":
			buffersKB = value
		case "Cached":
			cachedKB = value
		case "MemAvailable":
			availableKB = value
			hasAvailable = true
		}
	}
	if totalKB == 0 {
		return 0, 0, false
	}
	if !hasAvailable {
		availableKB = freeKB + buffersKB + cachedKB
	}
	if availableKB > totalKB {
		availableKB = totalKB
	}
	return totalKB - availableKB, totalKB, true
}

func formatMemoryKB(kb int64) string {
	if kb < 0 {
		kb = 0
	}
	if kb < 1024 {
		return fmt.Sprintf("%dK", kb)
	}
	mb := float64(kb) / 1024
	if mb < 10 {
		return fmt.Sprintf("%.1fM", mb)
	}
	if mb < 1024 {
		return fmt.Sprintf("%.0fM", mb)
	}
	gb := mb / 1024
	if gb < 10 {
		return fmt.Sprintf("%.1fG", gb)
	}
	return fmt.Sprintf("%.0fG", gb)
}
