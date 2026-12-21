#!/usr/bin/env bash
# Runs every test in tools/tests/ (each <name>.gd there except run.gd) on a headless Godot: one line
# per test, plus the failed checks and script errors of a test that fails. A test fails on exit code
# != 0 or on any script error. Exits with 1 if one fails. Run from anywhere; GODOT=path overrides Godot.
set -uo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
godot=${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}
"$godot" --headless --path "$root" --import >/dev/null 2>&1
failed=0
for file in "$root"/tools/tests/*.gd; do
	name=$(basename "$file" .gd)
	[ "$name" = run ] && continue
	out=$("$godot" --headless --path "$root" --script res://tools/tests/run.gd -- "res://tools/tests/$name.gd" 2>&1)
	code=$?
	if [ $code -eq 0 ] && ! grep -q "SCRIPT ERROR" <<<"$out"; then
		echo "$name: ok"
	else
		failed=1
		grep -E "FAILED|SCRIPT ERROR|Parse Error|timed out" <<<"$out" | sed 's/^/  /'
		echo "$name: FAILED (exit $code)"
	fi
done
exit $failed
