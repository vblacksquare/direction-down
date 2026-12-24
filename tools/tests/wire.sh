#!/usr/bin/env bash
# What the host of a match uploads: a server with 300 enemies and N bots, and the bytes ENet puts on the wire to each.
#
# Usage: tools/tests/wire.sh [players]      4 by default; PORT (27132), DURATION (seconds of play, 45), ENEMIES (300),
#                                           CARDS (0: how many cards each player joins with)
set -uo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
source "$root/tools/tests/lib/common.sh"
players=${1:-4}
port=${PORT:-27132}
duration=${DURATION:-45}
work=$(mktemp -d "${TMPDIR:-/tmp}/ddwire.XXXXXX")
trap 'stop_match; rm -rf "$work"' EXIT
use_home "$work/home"
import_project
hand=()
if [ "${CARDS:-0}" -gt 0 ]; then
	hand=(--test-items="$("$godot" --headless --path "$root" --script res://tools/tests/run.gd -- res://tools/tests/perf/hand.gd \
		--cards="$CARDS" 2>/dev/null | sed -n 's/^\[hand\] //p')")
fi
start_server "$port" "$work/server.log" --seed=1 --bench-enemies="${ENEMIES:-300}" --invulnerable --max-players="$players" --perf \
	--quit-after-sec=$((duration + 30)) ${hand[@]+"${hand[@]}"} || { echo "wire: the server did not start"; exit 1; }
for k in $(seq 1 "$players"); do
	start_bot "$port" "$duration" "Bot$k" "$work/bot$k.log"
done
wait_match $((duration + 100))
echo "players $players, joined $(grep -c 'entered the world' "$work/server.log")"
sed -n 's/^\[perf server\].*physics_tick=\([0-9.]*\)ms.*wire_kB_per_s_per_client avg \([0-9]*\) .*/  tick \1 ms, \2 KB\/s to each client/p' "$work/server.log" | tail -n 6
