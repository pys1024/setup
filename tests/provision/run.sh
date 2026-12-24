#!/usr/bin/env bash
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"

total=0
failures=0
for test_file in tests/provision/test_*.sh; do
    [[ -e "$test_file" ]] || continue
    total=$((total + 1))
    if bash "$test_file"; then
        echo "PASS $test_file"
    else
        echo "FAIL $test_file"
        failures=$((failures + 1))
    fi
done

echo "Tests: $total, failures: $failures"
[[ "$failures" -eq 0 ]]
