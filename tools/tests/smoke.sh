#!/usr/bin/env bash
# Smoke test: a headless server and two bots play for a minute. Fails on a script error, a bot that did
# not join, a missing [report] line or a match that does not end.
#
# Usage: tools/tests/smoke.sh      PORT (27130), DURATION (seconds of play, 60), TEST_LOGS=dir keeps the logs.
set -uo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
source "$root/tools/tests/lib/common.sh"
port=${PORT:-27130}
duration=${DURATION:-60}
work=$(mktemp -d "${TMPDIR:-/tmp}/ddsmoke.XXXXXX")
logs=${TEST_LOGS:-$work}
mkdir -p "$logs"
trap 'stop_match; rm -rf "$work"' EXIT
use_home "$work/home"

fail() {
	echo "smoke: FAILED: $1"
	local log
	for log in "$logs"/smoke_*.log; do
		echo "--- $(basename "$log") (last lines)"
		tail -n 30 "$log"
	done
	exit 1
}

import_project
# The server outlives the bots by some seconds, so that it sees the whole of their match.
start_server "$port" "$logs/smoke_server.log" --seed=1 --quit-after-sec=$((duration + 15)) || fail "the server did not start"
start_bot "$port" "$duration" BotA "$logs/smoke_BotA.log"
start_bot "$port" "$duration" BotB "$logs/smoke_BotB.log"
wait_match $((duration + 90)) || fail "the match did not end in time"

grep -h -E -A3 "SCRIPT ERROR|Parse Error" "$logs"/smoke_*.log && fail "script errors"
for bot in BotA BotB; do
	grep -q "joined as $bot\$" "$logs/smoke_server.log" || fail "$bot did not join"
	grep -q "\[server\] $bot entered the world" "$logs/smoke_server.log" || fail "$bot did not enter the world"
	grep -q "\[report\] client $bot " "$logs/smoke_$bot.log" || fail "no [report] line from $bot"
done
grep -q "\[report\] server " "$logs/smoke_server.log" || fail "no [report] line from the server"
grep -h "\[report\]" "$logs"/smoke_*.log
echo "smoke: ok"
