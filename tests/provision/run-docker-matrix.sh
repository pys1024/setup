#!/usr/bin/env bash
# Optional Docker integration matrix for Ubuntu 18.04 / 20.04 / 22.04 / 24.04 / 26.04.
# Requires: docker daemon access + network (for image pull).
# Default runs fast --dry-run / no-side-effect checks; --full also runs a real ensure
# (slow, needs network/sudo inside container; proxy/user-action steps may exit 3).
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
FULL=0
for arg in "$@"; do
    case "$arg" in
        --dry-run-only) FULL=0 ;;
        --full) FULL=1 ;;
        -h|--help)
            echo "Usage: $0 [--dry-run-only|--full]"
            echo "  --dry-run-only  run dry-run/no-write checks in Ubuntu 18.04/20.04/22.04/24.04/26.04 containers (default)"
            echo "  --full          additionally run a real ensure inside containers (network/sudo/long)"
            exit 0
            ;;
        *)
            echo "Unknown option: $arg" >&2
            exit 2
            ;;
    esac
done

if ! command -v docker >/dev/null 2>&1; then
    echo "SKIP: docker not installed; skipping Docker matrix (run unit suite: bash tests/provision/run.sh)"
    exit 0
fi
if ! docker info >/dev/null 2>&1; then
    echo "SKIP: docker daemon not accessible; skipping Docker matrix"
    exit 0
fi

IMAGES="${SETUP_DOCKER_IMAGES:-ubuntu:18.04 ubuntu:20.04 ubuntu:22.04 ubuntu:24.04 ubuntu:26.04}"
failures=0
for image in $IMAGES; do
    echo "=== Docker matrix: $image ==="
    if ! docker pull "$image" >/dev/null 2>&1; then
        echo "SKIP: cannot pull $image (network/registry?)"
        continue
    fi
    if docker run --rm -v "$ROOT:/src:ro" "$image" bash -lc '
        set -euo pipefail
        export HOME=/tmp/setup-home
        export XDG_CONFIG_HOME="$HOME/.config" XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
        mkdir -p "$HOME"
        cp -a /src /work
        chmod -R u+w /work
        cd /work
        snapshot() {
            { find /work -mindepth 1 -maxdepth 6 -not -path "/work/.git/*" -printf "%y %p\n" 2>/dev/null || true
              find "$HOME" -mindepth 1 -maxdepth 6 -printf "%y %p\n" 2>/dev/null || true
            } | sort
        }
        before="$(snapshot)"
        out="$(./setup.sh --dry-run 2>&1)" || { echo "$out" | tail -60; echo "FAIL: dry-run exit nonzero"; exit 1; }
        after="$(snapshot)"
        if [[ "$before" != "$after" ]]; then
            echo "FAIL: --dry-run modified files"
            diff -u <(printf "%s\n" "$before") <(printf "%s\n" "$after") | head -80
            exit 1
        fi
        echo "$out" | grep -q "Summary" || { echo "FAIL: report summary missing"; exit 1; }
        echo "$out" | grep -q "Status counts" || { echo "FAIL: status counts missing"; exit 1; }

        out="$(./setup.sh --only system --dry-run 2>&1)" || { echo "$out" | tail -60; echo "FAIL: system dry-run exit nonzero"; exit 1; }
        echo "$out" | grep -q "system" || { echo "FAIL: system task not reported"; exit 1; }

        out="$(./setup.sh --only node,rust --dry-run 2>&1)" || { echo "$out" | tail -60; echo "FAIL: node,rust dry-run exit nonzero"; exit 1; }
        echo "$out" | grep -q "node" || { echo "FAIL: node task not reported"; exit 1; }
        echo "$out" | grep -q "rust" || { echo "FAIL: rust task not reported"; exit 1; }

        out="$(./setup.sh --allow-unsupported --list-groups 2>&1)" || { echo "$out" | tail -30; echo "FAIL: list-groups"; exit 1; }
        echo "$out" | grep -q "optional" || { echo "FAIL: optional groups not listed"; exit 1; }

        if ./setup.sh --definitely-unknown >/dev/null 2>&1; then
            echo "FAIL: unknown option should fail"
            exit 1
        fi
        echo "PASS dry-run matrix"
    '; then
        echo "PASS: $image dry-run"
    else
        echo "FAIL: $image dry-run"
        failures=$((failures + 1))
    fi

    if [[ "$FULL" == "1" ]]; then
        echo "--- $image full ensure (may exit 3 for manual proxy/profile steps) ---"
        if docker run --rm -v "$ROOT:/src:ro" "$image" bash -lc '
            set -euo pipefail
            export HOME=/tmp/setup-home XDG_CONFIG_HOME="$HOME/.config" XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
            mkdir -p "$HOME"
            cp -a /src /work
            chmod -R u+w /work
            cd /work
            rc=0
            SETUP_NON_INTERACTIVE=1 ./setup.sh > /tmp/first.log 2>&1 || rc=$?
            echo "first ensure exit=$rc"
            if [[ "$rc" != "0" && "$rc" != "3" ]]; then tail -80 /tmp/first.log; exit 1; fi
            # second ensure must not report new installs/updates/config changes
            rc2=0
            SETUP_NON_INTERACTIVE=1 ./setup.sh > /tmp/second.log 2>&1 || rc2=$?
            echo "second ensure exit=$rc2"
            if [[ "$rc2" != "0" && "$rc2" != "3" ]]; then tail -80 /tmp/second.log; exit 1; fi
            if grep -Eq "INSTALLED=([1-9]|[1-9][0-9])|UPDATED=([1-9]|[1-9][0-9])|CONFIGURED=([1-9]|[1-9][0-9])" /tmp/second.log; then
                echo "FAIL: second ensure changed environment"
                tail -80 /tmp/second.log
                exit 1
            fi
            echo "PASS full ensure idempotence"
        '; then
            echo "PASS: $image full"
        else
            echo "FAIL: $image full"
            failures=$((failures + 1))
        fi
    fi
done

if [[ "$failures" -ne 0 ]]; then
    echo "Docker matrix failures: $failures"
    exit 1
fi
echo "Docker matrix done (failures: 0)"
