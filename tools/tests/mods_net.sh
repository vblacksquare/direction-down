#!/usr/bin/env bash
# A mod of mods_src (or of the tests, tools/tests/mods) played over the network: a headless server and two bots, the mod from its folder on all three.
# Fails on a script error, a bot that did not join or a missing [report] line.
#
# Usage: tools/tests/mods_net.sh <mod folder name> <seconds> [server arguments...]
#        PORT (28600), TEST_LOGS=dir keeps the logs, BOT_ARGS adds arguments to the bots (--character=<id>).
set -uo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
source "$root/tools/tests/lib/common.sh"
[ $# -ge 2 ] || { echo "usage: mods_net.sh <mod folder> <seconds> [server arguments...]" >&2; exit 2; }
mod=$1
duration=$2
shift 2
port=${PORT:-28600}
work=$(mktemp -d "${TMPDIR:-/tmp}/ddmodsnet.XXXXXX")
logs=${TEST_LOGS:-$work}
mkdir -p "$logs"
trap 'stop_match; rm -rf "$work"' EXIT
use_home "$work/home"

fail() {
	echo "mods_net $mod: FAILED: $1"
	local log
	for log in "$logs"/"$mod"_*.log; do
		echo "--- $(basename "$log") (last lines)"
		tail -n 30 "$log"
	done
	exit 1
}

import_project
folder="$root/mods_src/$mod"
[ -d "$folder" ] || folder="$root/tools/tests/mods/$mod"
start_server "$port" "$logs/${mod}_server.log" --mod-dev="$folder" --seed=1 --quit-after-sec=$((duration + 15)) "$@" \
	|| fail "the server did not start"
for bot in BotA BotB; do
	"$godot" --headless --path "$root" -- --connect="127.0.0.1:$port" --bot --name="$bot" --mod-dev="$folder" \
		--quit-after-sec="$duration" ${BOT_ARGS:-} >"$logs/${mod}_$bot.log" 2>&1 &
	match_pids+=("$!")
done
wait_match $((duration + 90)) || fail "the match did not end in time"

grep -h -E -A3 "SCRIPT ERROR|Parse Error|\[mods\] .*error" "$logs"/"$mod"_*.log && fail "script errors"
for bot in BotA BotB; do
	grep -q "\[server\] $bot entered the world" "$logs/${mod}_server.log" || fail "$bot did not enter the world"
	grep -q "\[report\] client $bot " "$logs/${mod}_$bot.log" || fail "no [report] line from $bot"
done
grep -h -E "\[report\]|run over|\[server\] new run" "$logs"/"$mod"_*.log
echo "mods_net $mod: ok"
