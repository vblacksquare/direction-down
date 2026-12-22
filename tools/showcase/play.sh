#!/bin/bash
# Runs the showcase match on a prepared copy: play.sh <copy dir> <port> <film args...>. The last arguments
# go to the client that films (ASH). Without DISPLAYED=1 that client draws nothing (a rehearsal).
set -uo pipefail
copy="$1"; port="$2"; shift 2
godot="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
logs="${LOGS:-$copy/logs}"
mkdir -p "$logs"
same=(--infinite-mana --showcase="$((port + 1))")
pids=()
trap 'kill "${pids[@]}" 2>/dev/null; wait 2>/dev/null' EXIT
"$godot" --headless --path "$copy" --fixed-fps 60 -- --server --port="$port" --seed=21 --invulnerable --max-enemies=0 \
	--enemy-budget=24000 --test-items=leg_servos:2,chain_discharger:2,incendiary_rounds:3,targeting_module:2 \
	"${same[@]}" >"$logs/server.log" 2>&1 &
pids+=($!)
for _ in $(seq 100); do grep -q listening "$logs/server.log" && break; sleep 0.1; done
film=(--name=ASH --connect="127.0.0.1:$port" --film "${same[@]}" "$@")
if [ -n "${DISPLAYED:-}" ]; then
	python3 "$copy/tools/showcase/sink.py" "$((port + 2))" &
	pids+=($!)
	sleep 0.3
	# --embedded draws without any window.
	"$godot" --embedded --remote-debug "tcp://127.0.0.1:$((port + 2))" --wid 1 --editor-pid $$ --path "$copy" \
		--fixed-fps 60 ${MOVIE:+--write-movie "$MOVIE"} -- --autoplay "${film[@]}" >"$logs/film.log" 2>&1 &
else
	"$godot" --headless --path "$copy" --fixed-fps 60 -- --bot "${film[@]}" >"$logs/film.log" 2>&1 &
fi
main=$!
pids+=("$main")
for name in KORA VOLT MIRA; do
	"$godot" --headless --path "$copy" --fixed-fps 60 -- --bot --name="$name" --connect="127.0.0.1:$port" "${same[@]}" \
		>"$logs/$name.log" 2>&1 &
	pids+=($!)
done
wait "$main"
