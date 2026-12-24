#!/usr/bin/env bash
# Runs the tests in tools/tests/ (each <name>.gd there except run.gd) on headless Godot, several at a
# time: one line per test, plus the failed checks and script errors of a test that fails. A test fails on
# exit code != 0 or on any script error. Exits with 1 if one fails.
#
# Usage: tools/tests/run_all.sh [-j N] [test name...]     (no names: every test)
# Run from anywhere. GODOT=path overrides Godot, JOBS=N the number of processes (default 4),
# TEST_LOGS=dir keeps every test's full output in that folder.
# Every test gets a HOME of its own, so a user:// of its own. One that leaves a settings.cfg or a profile.json at
# the default path fails: it has to name a file of its own, or it would write the owner's when run by hand.
set -uo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
source "$root/tools/tests/lib/common.sh"
jobs=${JOBS:-4}
names=()
while [ $# -gt 0 ]; do
	case $1 in
		-j) jobs=${2:-}; shift ;;
		-j*) jobs=${1#-j} ;;
		-*) echo "usage: run_all.sh [-j N] [test name...]" >&2; exit 2 ;;
		*) name=${1##*/}; names+=("${name%.gd}") ;;
	esac
	shift
done
[[ $jobs =~ ^[1-9][0-9]*$ ]] || { echo "run_all.sh: bad number of jobs: $jobs" >&2; exit 2; }
if [ ${#names[@]} -eq 0 ]; then
	for file in "$root"/tools/tests/*.gd; do
		name=$(basename "$file" .gd)
		[ "$name" = run ] || names+=("$name")
	done
else
	for name in "${names[@]}"; do
		if [ "$name" = run ] || [ ! -f "$root/tools/tests/$name.gd" ]; then
			echo "run_all.sh: no test named $name" >&2
			exit 2
		fi
	done
fi

work=$(mktemp -d "${TMPDIR:-/tmp}/ddtests.XXXXXX")
logs=${TEST_LOGS:-$work}
mkdir -p "$logs"
pool=
trap 'rm -rf "$work"' EXIT
trap '[ -n "$pool" ] && kill_tree "$pool"; exit 130' INT TERM

use_home "$work/home"

# One import before the processes start: they must not import at the same time.
import_project

# Runs one test with a port of its own and leaves its report in $work/<name>.result (renamed there once complete).
run_test() {
	local own="$HOME/$1"
	if [ "$2" = - ]; then unset PORT; else export PORT="$2"; fi
	HOME="$own" "$godot" --headless --path "$root" --script res://tools/tests/run.gd \
		-- "res://tools/tests/$1.gd" >"$logs/$1.log" 2>&1
	local code=$?
	local left
	left=$(find "$own" 2>/dev/null | grep -E '/app_userdata/[^/]+/(settings\.cfg|profile\.json)$' | head -n 1)
	{
		if [ -n "$left" ]; then
			touch "$work/failed"
			echo "$1: FAILED (wrote ${left##*/} at the default path: give the test a file of its own)"
		elif [ $code -eq 0 ] && ! grep -q "SCRIPT ERROR" "$logs/$1.log"; then
			echo "$1: ok"
		else
			touch "$work/failed"
			grep -E "FAILED|SCRIPT ERROR|Parse Error|timed out" "$logs/$1.log" | sed 's/^/  /'
			echo "$1: FAILED (exit $code)"
		fi
	} >"$work/$1.part"
	mv "$work/$1.part" "$work/$1.result"
}
export -f run_test
export godot root work logs

# "<name> <port>" for every test. PORT=... is the first of the ports: each test that takes its port from there gets the
# next one, or two of them side by side would meet on one server.
with_ports() {
	local name next=${PORT:--}
	for name in "${names[@]}"; do
		echo "$name $next"
		if [ -n "${PORT:-}" ] && grep -q 'environment("PORT")' "$root/tools/tests/$name.gd"; then
			next=$((next + 1))
		fi
	done
}

with_ports | xargs -P "$jobs" -n 2 bash -c 'run_test "$0" "$1"' &
pool=$!
# Print in the order of the names, each as soon as it and those before it are done.
for name in "${names[@]}"; do
	while [ ! -f "$work/$name.result" ] && kill -0 "$pool" 2>/dev/null; do
		sleep 0.2
	done
	if [ -f "$work/$name.result" ]; then
		cat "$work/$name.result"
	else
		touch "$work/failed"
		echo "$name: FAILED (not run)"
	fi
done
wait "$pool" || touch "$work/failed"
pool=
[ ! -f "$work/failed" ]
