#!/usr/bin/env bash
# Server benchmark: 300 enemies, two bots that cannot die. Fails when the server's physics tick is longer
# than MAX_TICK_MS.
#
# The number compared is the median of the `physics_tick` samples of `--perf` (one every 5 s: the longest
# physics step of the last second) taken while both bots play, the first of them left out as warm-up.
# The median, so that one hiccup of a shared CI machine does not fail the run.
#
# The default limit, 25 ms: on an M-series Mac (18 cores, other work running) four runs gave medians of
# 5.1, 5.3, 6.8 and 7.5 ms and single samples up to 10.9 ms. A shared CI runner can be two to three times
# slower, so the limit leaves about 3x. It is above the 16.7 ms a tick has at 60 Hz on purpose: this check
# catches a server that got several times slower, not one that misses real time on a slow machine. Lower it
# on known hardware.
#
# This measures the server only. A headless client renders nothing, so client FPS cannot be measured
# here; check it by hand with a window (`godot --path . -- --connect=... --perf`).
#
# Usage: tools/tests/bench.sh      ENEMIES (300), PORT (27130), DURATION (seconds of play, 45), MAX_TICK_MS,
#                                  TEST_LOGS=dir keeps the logs.
set -uo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
source "$root/tools/tests/lib/common.sh"
port=${PORT:-27130}
duration=${DURATION:-45}
max_tick=${MAX_TICK_MS:-25}
enemies=${ENEMIES:-300}
work=$(mktemp -d "${TMPDIR:-/tmp}/ddbench.XXXXXX")
logs=${TEST_LOGS:-$work}
mkdir -p "$logs"
trap 'stop_match; rm -rf "$work"' EXIT
use_home "$work/home"

fail() {
	echo "bench: FAILED: $1"
	local log
	for log in "$logs"/bench_*.log; do
		echo "--- $(basename "$log") (last lines)"
		tail -n 30 "$log"
	done
	exit 1
}

import_project
start_server "$port" "$logs/bench_server.log" --seed=1 --bench-enemies=$enemies --invulnerable --perf \
	--quit-after-sec=$((duration + 15)) || fail "the server did not start"
start_bot "$port" "$duration" BotA "$logs/bench_BotA.log"
start_bot "$port" "$duration" BotB "$logs/bench_BotB.log"
wait_match $((duration + 90)) || fail "the match did not end in time"

grep -h -E -A3 "SCRIPT ERROR|Parse Error" "$logs"/bench_*.log && fail "script errors"
for bot in BotA BotB; do
	grep -q "\[server\] $bot entered the world" "$logs/bench_server.log" || fail "$bot did not join"
done

# The [perf server] lines from the second bot's arrival to the first one's departure.
window=$(awk '/\[server\] .* entered the world/ { in_world++ }
	/\[server\] .* left \(/ { exit }
	in_world >= 2 && /^\[perf server\]/' "$logs/bench_server.log" | tail -n +2)
[ -n "$window" ] || fail "no [perf server] line while both bots played (DURATION too short?)"
echo "$window"
grep -v -q "enemies=$enemies " <<<"$window" && fail "fewer than $enemies enemies alive"
ticks=$(sed -n 's/.* physics_tick=\([0-9.]*\)ms.*/\1/p' <<<"$window" | sort -n)
median=$(awk '{ v[NR] = $1 } END { if (NR) printf "%.2f", (v[int((NR + 1) / 2)] + v[int(NR / 2) + 1]) / 2 }' <<<"$ticks")
[ -n "$median" ] || fail "no physics_tick in the [perf server] lines"
echo "bench: server tick median ${median} ms, highest $(tail -n 1 <<<"$ticks") ms, limit ${max_tick} ms (client FPS not measured: headless)"
awk -v got="$median" -v max="$max_tick" 'BEGIN { exit !(got <= max) }' || fail "the server tick is over the limit"
echo "bench: ok"
