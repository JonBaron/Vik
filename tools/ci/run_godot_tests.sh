#!/usr/bin/env bash
# Runs the same checks as CI (.github/workflows/godot-ci.yml):
#   0. Tests live in prototype/tests/: a *_test.gd / test_*.gd file or a standalone
#      `extends SceneTree` script anywhere else fails, because nothing would run it.
#   1. Import the project; any parse or compile error fails.
#   2. Every prototype/tests/test_*.gd in its own Godot process; fails on a failed check, a
#      non-zero exit code or any SCRIPT ERROR in the output.
# Usage: tools/ci/run_godot_tests.sh [test_name ...]   e.g. test_buildings
# The Godot binary is taken from $GODOT (default: godot on PATH).
set -uo pipefail

GODOT="${GODOT:-godot}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
PROJECT="$ROOT/prototype"
LOG_DIR="${TEST_LOG_DIR:-$ROOT/logs/tests}"
TIMEOUT="${TEST_TIMEOUT:-900}"
ERROR_PATTERN='SCRIPT ERROR|Parse Error|Compile Error|Failed to load script'
mkdir -p "$LOG_DIR"

if ! command -v "$GODOT" >/dev/null 2>&1; then
	echo "Godot not found: set GODOT=/path/to/Godot_v4.7.2-stable" >&2
	exit 2
fi

failed=()

echo "== test location"
misplaced="$(cd "$PROJECT" && find . -name '*.gd' -not -path './tests/*' -not -path './.godot/*' -not -path './addons/*' \
	\( -name '*_test.gd' -o -name 'test_*.gd' -o -exec grep -q '^extends SceneTree' {} \; \) -print | sed 's|^\./||' | sort)"
if [ -n "$misplaced" ]; then
	echo "Tests outside prototype/tests/ are never run by CI:"
	echo "$misplaced" | sed 's/^/  /'
	echo "Move each to prototype/tests/test_<area>.gd extending res://tests/test_suite.gd (see AGENTS.md)."
	failed+=("test-location")
fi

echo "== import (parse check)"
"$GODOT" --headless --path "$PROJECT" --import >"$LOG_DIR/import.log" 2>&1
if grep -E -A3 "$ERROR_PATTERN" "$LOG_DIR/import.log"; then
	failed+=("import")
fi

if [ $# -gt 0 ]; then
	tests=()
	for name in "$@"; do tests+=("tests/${name%.gd}.gd"); done
else
	tests=()
	for f in "$PROJECT"/tests/test_*.gd; do
		case "$(basename "$f")" in test_suite.gd|test_runner.gd) continue ;; esac
		tests+=("tests/$(basename "$f")")
	done
fi

for t in "${tests[@]}"; do
	name="$(basename "$t" .gd)"
	log="$LOG_DIR/$name.log"
	start=$SECONDS
	timeout "$TIMEOUT" "$GODOT" --headless --path "$PROJECT" res://tests/test_runner.tscn -- "res://$t" >"$log" 2>&1
	code=$?
	result="$(grep -E "^TEST $name\.gd (ok|FAILED)" "$log" | tail -1)"
	if [ $code -ne 0 ] || ! grep -q "^TEST $name\.gd ok" "$log" || grep -q -E "$ERROR_PATTERN" "$log"; then
		echo "FAIL $name (exit $code, $((SECONDS - start))s) ${result}"
		grep -E "^TEST .* FAIL " "$log" | head -20
		grep -E -A4 "$ERROR_PATTERN" "$log" | head -40
		[ $code -eq 124 ] && echo "  timed out after ${TIMEOUT}s"
		failed+=("$name")
	else
		echo "ok   $name ($((SECONDS - start))s) ${result#TEST $name.gd ok }"
	fi
done

echo
if [ ${#failed[@]} -gt 0 ]; then
	echo "FAILED: ${failed[*]} (logs in $LOG_DIR)"
	exit 1
fi
echo "All ${#tests[@]} tests passed."
