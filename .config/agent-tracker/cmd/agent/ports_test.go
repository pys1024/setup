package main

import (
	"net"
	"os"
	"path/filepath"
	"runtime"
	"testing"
)

func TestParseSSListenerPIDs(t *testing.T) {
	output := `LISTEN 0 4096 127.0.0.1:9224 0.0.0.0:* users:(("chrome",pid=1234,fd=42),("chrome",pid=1235,fd=43))
LISTEN 0 128 0.0.0.0:3000 0.0.0.0:* users:(("node",pid=99,fd=20))
`
	pids := parseSSListenerPIDs(output)
	if len(pids) != 3 || pids[0] != 1234 || pids[1] != 1235 || pids[2] != 99 {
		t.Fatalf("pids = %v, want [1234 1235 99]", pids)
	}
}

func TestProcNetTCPListening(t *testing.T) {
	path := filepath.Join(t.TempDir(), "tcp")
	content := `  sl  local_address rem_address   st tx_queue rx_queue tr tm->when retrnsmt   uid  timeout inode
   0: 0100007F:2380 00000000:0000 0A 00000000:00000000 00:00000000 00000000  1000        0 12345 1 0000000000000000 100 0 0 10 0
   1: 0100007F:2381 00000000:0000 01 00000000:00000000 00:00000000 00000000  1000        0 12346 1 0000000000000000 100 0 0 10 0
`
	if err := os.WriteFile(path, []byte(content), 0o644); err != nil {
		t.Fatal(err)
	}
	if !procNetTCPListening(path, 0x2380) {
		t.Fatal("expected port 9088 to be listening")
	}
	if procNetTCPListening(path, 0x2381) {
		t.Fatal("established socket should not count as listening")
	}
}

func TestPortFreeLinux(t *testing.T) {
	if runtime.GOOS != "linux" {
		t.Skip("linux /proc socket check")
	}
	listener, err := net.Listen("tcp4", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	defer listener.Close()
	port := listener.Addr().(*net.TCPAddr).Port
	if portFree(port) {
		t.Fatalf("port %d should be reported busy", port)
	}
}
