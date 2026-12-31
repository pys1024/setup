package main

import (
	"bytes"
	"image"
	"image/color"
	"image/jpeg"
	"image/png"
	"os"
	"path/filepath"
	"testing"
)

func TestCompressScreenshotPNGScalesAndEncodesJPEG(t *testing.T) {
	src := image.NewRGBA(image.Rect(0, 0, 40, 20))
	for y := 0; y < 20; y++ {
		for x := 0; x < 40; x++ {
			src.Set(x, y, color.RGBA{R: 200, G: 100, B: 50, A: 255})
		}
	}
	var raw bytes.Buffer
	if err := png.Encode(&raw, src); err != nil {
		t.Fatal(err)
	}
	outPath := filepath.Join(t.TempDir(), "shot.jpg")
	if err := compressScreenshotPNG(raw.Bytes(), outPath, 20, 70); err != nil {
		t.Fatalf("compressScreenshotPNG: %v", err)
	}
	data, err := os.ReadFile(outPath)
	if err != nil {
		t.Fatal(err)
	}
	decoded, err := jpeg.Decode(bytes.NewReader(data))
	if err != nil {
		t.Fatal(err)
	}
	if got := decoded.Bounds().Size(); got.X != 20 || got.Y != 10 {
		t.Fatalf("decoded size = %v, want 20x10", got)
	}
}

func TestFindLinuxChromeFromPlaywrightCache(t *testing.T) {
	home := t.TempDir()
	chromePath := filepath.Join(home, ".cache", "ms-playwright", "chromium-1234", "chrome-linux", "chrome")
	if err := os.MkdirAll(filepath.Dir(chromePath), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(chromePath, []byte("#!/bin/sh\n"), 0o755); err != nil {
		t.Fatal(err)
	}
	t.Setenv("HOME", home)
	t.Setenv("PATH", t.TempDir())
	got, err := findLinuxChrome()
	if err != nil {
		t.Fatalf("findLinuxChrome: %v", err)
	}
	if got != chromePath {
		t.Fatalf("findLinuxChrome = %q, want %q", got, chromePath)
	}
}
