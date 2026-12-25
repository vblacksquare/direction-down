#!/usr/bin/env bash
# Repeatable pictures of the world: the same levels seen from the same points, drawn by the real renderer with no
# window (views.gd). Shoot before a change and after it, and compare the sheets.
#
# Usage: tools/views/shoot.sh <out dir> [--planet=ID] [--weather=clear,rain,storm] [--only=name,name] [--map] [--perf]
#        tools/views/shoot.sh <out dir> --ship [--only=name,name] [--perf]    the ship's hall instead (ship.gd)
#        PORT (28550) for the dummy debugger, GODOT=path, PROJECT=dir (another copy of the game to shoot).
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
project=${PROJECT:-$(cd "$here/../.." && pwd)}
godot=${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}
port=${PORT:-28550}
mkdir -p "${1:?out dir}"
out=$(cd "$1" && pwd)
shift
mkdir -p "$out/home"
python3 "$here/../showcase/sink.py" "$port" &
sink=$!
trap 'kill "$sink" 2>/dev/null' EXIT
sleep 0.3
HOME="$out/home" "$godot" --embedded --remote-debug "tcp://127.0.0.1:$port" --wid 1 --editor-pid $$ --audio-driver Dummy --path "$project" \
	--fixed-fps 60 --script res://tools/views/run.gd -- --out="$out" "$@" >"$out/godot.log" 2>&1
code=$?
grep -E -A3 "SCRIPT ERROR|SHADER ERROR|^ERROR|Parse Error" "$out/godot.log" | head -30
grep "^\[views\]" "$out/godot.log"
exit $code
