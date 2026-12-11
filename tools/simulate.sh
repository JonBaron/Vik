#!/usr/bin/env bash
# Console mode: plays AI-only games without graphics and prints a table per year.
# Usage: tools/simulate.sh [--seed N[,N...]] [--turns N] [--grid N] [--players N] [--csv PATH] [--events PATH] [--log]
#   e.g. tools/simulate.sh --seed 1,2,3 --turns 400 --csv logs/sim/run.csv
# Options are documented in prototype/dev_tools/simulate.gd. The Godot binary is taken from $GODOT.
set -uo pipefail

GODOT="${GODOT:-godot}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
args=()
while [ $# -gt 0 ]; do
	if { [ "$1" = "--csv" ] || [ "$1" = "--events" ]; } && [ $# -gt 1 ]; then
		args+=("$1" "$(realpath -m "$2")")
		shift 2
	else
		args+=("$1")
		shift
	fi
done
"$GODOT" --headless --path "$ROOT/prototype" res://dev_tools/simulate.tscn -- "${args[@]}" 2>&1 \
	| grep -v -E "^(Godot Engine|TileWorld|GameSession|Screenshot:)|C:/Source|^ +at: |GDScript backtrace|observer_log\.gd|^$"
exit "${PIPESTATUS[0]}"
