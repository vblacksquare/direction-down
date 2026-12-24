#!/usr/bin/env bash
# The client's tests (client/tests/*.gd), each against its own local stand-in for GitHub. Needs python3.
# Usage: tools/test_client.sh [test name...]     PORT: the first port used (28200). TEST_LOGS=dir keeps the logs.
# SHOTS=dir tools/test_client.sh screens draws the client without a window and saves a picture of every screen
# there (SIZE=1280x720 for another size, SHOT_LANG=en for English; macOS).
# REAL_BUILD=<exported game of this system> tools/test_client.sh real: installs and starts the real game (needs the
# game project imported).
set -uo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
source "$root/tools/tests/lib/common.sh"
client="$root/client"
work=$(mktemp -d "${TMPDIR:-/tmp}/ddclient.XXXXXX")
work=$(cd "$work" && pwd -P)
server=
sink=
trap '[ -n "$server" ] && kill "$server" 2>/dev/null; [ -n "$sink" ] && kill "$sink" 2>/dev/null; rm -rf "$work"' EXIT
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
	draw=(--headless)
	if [ -n "${SHOTS:-}" ] && [ "$name" = screens ]; then
		# Godot's embedded mode draws with no window of its own; it insists on a debugger, which sink.py plays.
		mkdir -p "$SHOTS"
		port=$((port + 1))
		HOME="$owner_home" python3 "$root/tools/showcase/sink.py" "$port" >"$logs/$name.sink.log" 2>&1 &
		sink=$!
		# The game connects at once and gives up at once: not before the sink listens.
		for _ in $(seq 100); do
			nc -z 127.0.0.1 "$port" 2>/dev/null && break
			sleep 0.1
		done
		draw=(--embedded --wid 1 --editor-pid $$ --remote-debug "tcp://127.0.0.1:$port" --fixed-fps 60)
		port=$((port - 1))
	fi
	"$godot" "${draw[@]}" --path "$client" --script res://tests/run.gd -- \
		${SHOTS:+--shots="$SHOTS" --size="${SIZE:-1920x1080}"} ${SHOT_LANG:+--lang="$SHOT_LANG"} --test="$name" --mock-root="$mock" --work="$work/$name/tmp" --data-dir="$work/$name/data" --platform=linux \
		--repo=owner/repo --github-web="http://127.0.0.1:$port" --github-api="http://127.0.0.1:$port" \
		--mods-api="http://127.0.0.1:$port" --game-user-dir="$work/$name/game-user" \
		${REAL_BUILD:+--real-build="$REAL_BUILD" --godot="$godot" --game-root="$root" --game-port="$((port + 60))"} \
		>"$logs/$name.log" 2>&1
	code=$?
	[ -n "$sink" ] && kill "$sink" 2>/dev/null && wait "$sink" 2>/dev/null
	sink=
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
