package main

import (
	"bufio"
	"fmt"
	"os"
	"os/exec"
	"regexp"
	"runtime"
	"strconv"
	"strings"
)

var ssPIDPattern = regexp.MustCompile(`pid=([0-9]+)`)

func portListenerPIDs(port int) []int {
	if port <= 0 {
		return nil
	}
	if runtime.GOOS == "linux" {
		out, err := exec.Command("ss", "-H", "-ltnp", fmt.Sprintf("sport = :%d", port)).Output()
		if err != nil {
			return nil
		}
		return parseSSListenerPIDs(string(out))
	}
	out, err := exec.Command("lsof", "-ti", fmt.Sprintf("tcp:%d", port), "-sTCP:LISTEN", "-n").Output()
	if err != nil {
		return nil
	}
	pids := []int{}
	for _, raw := range strings.Fields(string(out)) {
		if pid, err := strconv.Atoi(raw); err == nil && pid > 0 {
			pids = append(pids, pid)
		}
	}
	return pids
}

func parseSSListenerPIDs(output string) []int {
	seen := map[int]bool{}
	pids := []int{}
	for _, match := range ssPIDPattern.FindAllStringSubmatch(output, -1) {
		pid, err := strconv.Atoi(match[1])
		if err != nil || pid <= 0 || seen[pid] {
			continue
		}
		seen[pid] = true
		pids = append(pids, pid)
	}
	return pids
}

func portFree(port int) bool {
	if port <= 0 {
		return true
	}
	if runtime.GOOS == "linux" {
		return !linuxPortListening(port)
	}
	cmd := exec.Command("lsof", "-PiTCP:"+strconv.Itoa(port), "-sTCP:LISTEN", "-n")
	if err := cmd.Run(); err == nil {
		return false
	}
	return true
}

func linuxPortListening(port int) bool {
	if port <= 0 {
		return false
	}
	for _, path := range []string{"/proc/net/tcp", "/proc/net/tcp6"} {
		if procNetTCPListening(path, port) {
			return true
		}
	}
	return false
}

func procNetTCPListening(path string, port int) bool {
	file, err := os.Open(path)
	if err != nil {
		return false
	}
	defer file.Close()
	scanner := bufio.NewScanner(file)
	first := true
	for scanner.Scan() {
		if first {
			first = false
			continue
		}
		fields := strings.Fields(scanner.Text())
		if len(fields) < 4 || fields[3] != "0A" {
			continue
		}
		_, portHex, ok := strings.Cut(fields[1], ":")
		if !ok {
			continue
		}
		value, err := strconv.ParseInt(portHex, 16, 32)
		if err == nil && int(value) == port {
			return true
		}
	}
	return false
}
