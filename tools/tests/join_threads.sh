#!/usr/bin/env bash
# Joins a match as computers of few cores do: a client that draws with the real renderer (--embedded, no window) and
# has the given number of worker threads. It must go on drawing. With every worker thread at a file of its own, all of
# them wait for shaders that nobody is left to compile, and the game hangs on the loading screen (FileLoads).
#
# Usage: tools/tests/join_threads.sh [threads ...]     1 2 3 4 by default
# TRIES= times each (3: a hang is a matter of luck), PORT= the server's port (the debugger takes PORT+1).
# macOS only, and Python 3 for tools/showcase/sink.py. TEST_LOGS=dir keeps the logs.
set -uo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
source "$root/tools/tests/lib/common.sh"
[ $# -gt 0 ] || set -- 1 2 3 4
port=${PORT:-28500}
tries=${TRIES:-3}
override="$root/override.cfg"
[ -e "$override" ] && { echo "$override is in the way" >&2; exit 2; }
work=$(mktemp -d "${TMPDIR:-/tmp}/ddjoin.XXXXXX")
trap 'stop_match; rm -rf "$work" "$override"' EXIT
use_home "$work/home"
import_project
failed=0
for threads in "$@"; do
	printf '[threading]\nworker_pool/max_threads=%s\n' "$threads" >"$override"
	for try in $(seq "$tries"); do
		client="$work/client_${threads}_$try.log"
		python3 "$root/tools/showcase/sink.py" $((port + 1)) &
		match_pids+=("$!")
		if ! start_server "$port" "$work/server_${threads}_$try.log" --seed=3 --no-lobby --invulnerable --max-enemies=20; then
			echo "join_threads: the server did not start" >&2
			exit 2
		fi
		"$godot" --embedded --remote-debug "tcp://127.0.0.1:$((port + 1))" --wid 1 --editor-pid $$ --audio-driver Dummy \
			--path "$root" -- --name=CAM --connect="127.0.0.1:$port" --perf >"$client" 2>&1 &
		pid=$!
		match_pids+=("$pid")
		# --perf writes a line every five seconds, so one after joining says that frames go on.
		verdict=HANGS
		deadline=$((SECONDS + 60))
		while [ $SECONDS -lt $deadline ]; do
			sleep 0.5
			grep -q "\[perf client\]" "$client" && { verdict=ok; break; }
			kill -0 "$pid" 2>/dev/null || { verdict="ended by itself"; break; }
		done
		kill -9 "$pid" 2>/dev/null  # one that hangs does not listen to anything less
		stop_match
		wait 2>/dev/null
		[ "$verdict" = ok ] || failed=1
		echo "$threads worker threads, try $try: $verdict"
	done
done
if [ -n "${TEST_LOGS:-}" ]; then
	mkdir -p "$TEST_LOGS"
	cp "$work"/*.log "$TEST_LOGS/"
fi
[ $failed = 0 ] && echo "join_threads: ok" || echo "join_threads: FAILED"
exit $failed
