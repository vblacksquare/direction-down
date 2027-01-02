#!/bin/bash
# Films a scripted boss fight from a player's camera without opening a window (tools/showcase/boss_film.gd).
#
#   boss_film.sh <out.mp4> [server and client arguments...]
#     --film-mode=away     a player far off who looks elsewhere while it arrives
#     --film-mode=under    only the way the Tree goes under the ground and comes up elsewhere
#     --film-crowd=N       N spiders round the fight
#     --film-measure       no movie: the client logs how long its frames took
#   FILM (boss_film): another director in this folder that extends boss_film.gd (guardian_film).
#   WORK (where the copy of the game and the logs go), PORT (two ports from it), FPS (30), WIDTH, HEIGHT,
#   LIMIT (seconds the client may run, 900), STALL (seconds the movie may stop growing, 90).
# The windowless client now and then deadlocks inside the engine while it loads: both limits end such a run
# with an error instead of leaving it to wait for ever. Record again when that happens.
#
# Point HOME at a scratch folder: the game writes its settings under it. Needs ffmpeg.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
out="$1"; shift
work="${WORK:-$(mktemp -d)}"
port="${PORT:-28900}"
fps="${FPS:-30}"
godot="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
film="${FILM:-boss_film}"
copy="$work/game"
logs="$work/logs"
mkdir -p "$logs"

# A throwaway copy, as prepare.sh makes for the showcase film: the wall clock is replaced by the movie's, the
# server waits for a slow client, the frame has the movie's size, and the director is an autoload.
root="$(cd "$here/../.." && pwd)"
mkdir -p "$copy"
rsync -a --delete --exclude .git --exclude .claude --exclude build "$root/" "$copy/"
grep -rl 'Time.get_ticks_msec()' "$copy/src" | while read -r f; do
	sed -i '' 's/Time\.get_ticks_msec()/ShowClock.msec()/g' "$f"
done
sed -i '' "s/\* 1000\.0 \/ 60\.0)/* 1000.0 \/ $fps.0)/" "$copy/tools/showcase/show_clock.gd"
sed -i '' -E 's/^(const PEER_TIMEOUT_M(IN|AX)_MS := ).*/\190000/' "$copy/src/game/world.gd"
sed -i '' 's#^Sfx="\*res://src/autoload/sfx.gd"#&\
BossFilm="*res://tools/showcase/'"$film"'.gd"#' "$copy/project.godot"
grep -q '^BossFilm=' "$copy/project.godot"
# The mouse is never caught without a window, and a hero whose mouse is not caught does not listen to the keys.
sed -i '' 's/elif Input\.mouse_mode == Input\.MOUSE_MODE_CAPTURED or sheet_open/elif true or sheet_open/' "$copy/src/game/player.gd"
# Seen from beside the fight, nothing is opened for the sake of a hero the camera does not follow.
sed -i '' 's/enemy_view\.watch(middle,/enemy_view.watch(middle if local.camera.current else null,/' "$copy/src/client/view_control.gd"
# --resolution does nothing without a window.
sed -i '' "s#^window/stretch/mode=#window/size/viewport_width=${WIDTH:-1280}\\
window/size/viewport_height=${HEIGHT:-720}\\
window/stretch/mode=#" "$copy/project.godot"
printf '\n[rendering]\n\nanti_aliasing/quality/msaa_3d=%s\n\n[editor]\n\nmovie_writer/video_quality=0.95\n' "${MSAA:-1}" \
	>>"$copy/project.godot"
"$godot" --headless --path "$copy" --import >"$logs/import.log" 2>&1

same=(--boss-film="$((port + 1))" "$@")
pids=()
trap 'kill "${pids[@]}" 2>/dev/null; wait 2>/dev/null' EXIT
"$godot" --headless --path "$copy" --fixed-fps 60 -- --server --port="$port" --seed=21 --invulnerable --no-lobby \
	"${same[@]}" >"$logs/server.log" 2>&1 &
pids+=($!)
for _ in $(seq 300); do grep -q listening "$logs/server.log" && break; sleep 0.1; done
python3 "$here/sink.py" "$((port + 2))" &
pids+=($!)
sleep 0.3
movie=(--write-movie "$work/raw.avi")
case " $* " in *" --film-measure "*) movie=() ;; esac
# --embedded draws without any window.
"$godot" --embedded --remote-debug "tcp://127.0.0.1:$((port + 2))" --wid 1 --editor-pid $$ --path "$copy" \
	--fixed-fps "$fps" ${movie[@]+"${movie[@]}"} -- --name=ASH --connect="127.0.0.1:$port" "${same[@]}" \
	>"$logs/film.log" 2>&1 &
client=$!
pids+=($client)
began=$SECONDS
grown=$SECONDS
size=0
while kill -0 "$client" 2>/dev/null; do
	sleep 2
	now=$(stat -f %z "$work/raw.avi" 2>/dev/null || echo 0)
	[ "$now" = "$size" ] || { size=$now; grown=$SECONDS; }
	why=""
	[ $((SECONDS - began)) -lt "${LIMIT:-900}" ] || why="ran longer than ${LIMIT:-900} s"
	[ ${#movie[@]} -eq 0 ] || [ $((SECONDS - grown)) -lt "${STALL:-90}" ] || why="wrote no picture for ${STALL:-90} s"
	if [ -n "$why" ]; then
		echo "boss_film: the client $why, see $logs/film.log" >&2
		kill -9 "$client" 2>/dev/null
		exit 1
	fi
done
wait "$client" || true
grep -E "^\[(film|measure)\]" "$logs/film.log" || true
grep -E "SCRIPT ERROR|^ERROR" "$logs/film.log" "$logs/server.log" | head -20 || true
if [ ${#movie[@]} -gt 0 ]; then
	start="$(sed -n 's/^\[film\] starts at movie frame //p' "$logs/film.log")"
	ffmpeg -v error -y -ss "$(echo "scale=4; $start / $fps" | bc)" -i "$work/raw.avi" \
		-c:v libx264 -preset medium -crf 23 -pix_fmt yuv420p -c:a aac -b:a 160k -movflags +faststart "$out"
fi
