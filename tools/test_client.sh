#!/usr/bin/env bash
# The client's tests (client/tests/*.gd), each against its own local stand-in for GitHub. Needs python3.
# Usage: tools/test_client.sh [test name...]     PORT: the first port used (28200). TEST_LOGS=dir keeps the logs.
set -uo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
source "$root/tools/tests/lib/common.sh"
client="$root/client"
work=$(mktemp -d "${TMPDIR:-/tmp}/ddclient.XXXXXX")
work=$(cd "$work" && pwd -P)
server=
trap '[ -n "$server" ] && kill "$server" 2>/dev/null; rm -rf "$work"' EXIT
owner_home=$HOME
use_home "$work/home"
logs=${TEST_LOGS:-$work/logs}
mkdir -p "$logs"
"$client/sync.sh" || exit 1
"$godot" --headless --path "$client" --import >"$logs/import.log" 2>&1 || { cat "$logs/import.log"; exit 1; }

names=("$@")
if [ ${#names[@]} -eq 0 ]; then
	for file in "$client"/tests/*.gd; do
		name=$(basename "$file" .gd)
		[ "$name" = run ] || names+=("$name")
	done
fi
port=${PORT:-28200}
failed=0
for name in "${names[@]}"; do
	mock="$work/$name/github"
	mkdir -p "$mock" "$work/$name/tmp"
	# (python3 may be a version manager's shim, which looks itself up under the real HOME.)
	HOME="$owner_home" python3 "$client/tests/mock_github.py" "$mock" "$port" >"$logs/$name.mock.log" 2>&1 &
	server=$!
	for _ in $(seq 50); do
		grep -q "mock GitHub on" "$logs/$name.mock.log" 2>/dev/null && break
		sleep 0.1
	done
	"$godot" --headless --path "$client" --script res://tests/run.gd -- \
		--test="$name" --mock-root="$mock" --work="$work/$name/tmp" --data-dir="$work/$name/data" --platform=linux \
		--repo=owner/repo --github-web="http://127.0.0.1:$port" --github-api="http://127.0.0.1:$port" \
		--mods-api="http://127.0.0.1:$port" --game-user-dir="$work/$name/game-user" >"$logs/$name.log" 2>&1
	code=$?
	kill "$server" 2>/dev/null
	wait "$server" 2>/dev/null
	server=
	if [ $code -eq 0 ] && grep -q "all checks passed" "$logs/$name.log" && ! grep -q "SCRIPT ERROR" "$logs/$name.log"; then
		echo "$name: ok"
	else
		failed=1
		grep -E -A2 "FAILED|SCRIPT ERROR|Parse Error" "$logs/$name.log" | head -40 | sed 's/^/  /'
		echo "$name: FAILED (exit $code)"
	fi
	port=$((port + 1))
done
exit $failed
