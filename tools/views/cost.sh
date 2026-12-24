#!/usr/bin/env bash
# What a frame costs the graphics card, and what each part of it costs: the worlds and views of shoot.sh, drawn by the
# real renderer with no window (cost.gd). Numbers move with what else the machine does: run it when it is quiet, and
# compare two versions of the game by runs that take turns.
#
# Usage: tools/views/cost.sh --mode=scan|parts|presets [--planet=ID] [--views=name,name] [--size=1920x1080]
#        [--preset=low|medium|high] [--weather=clear|rain|storm] [--fight] [--parts=name,name] [--reps=3] [--frames=40]
#        PORT (28551) for the dummy debugger, GODOT=path, PROJECT=dir (another copy of the game to measure).
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
project=${PROJECT:-$(cd "$here/../.." && pwd)}
godot=${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}
port=${PORT:-28551}
work=$(mktemp -d "${TMPDIR:-/tmp}/ddcost.XXXXXX")
# Godot fails to open folders of user:// under a link (macOS's $TMPDIR).
work=$(cd "$work" && pwd -P)
python3 "$here/../showcase/sink.py" "$port" &
sink=$!
trap 'kill "$sink" 2>/dev/null; rm -rf "$work"' EXIT
sleep 0.3
HOME="$work" "$godot" --embedded --remote-debug "tcp://127.0.0.1:$port" --wid 1 --editor-pid $$ --audio-driver Dummy \
	--path "$project" --fixed-fps 60 --script res://tools/views/cost_run.gd -- --out="$work" "$@" >"$work/godot.log" 2>&1
code=$?
grep -E -A3 "SCRIPT ERROR|SHADER ERROR|^ERROR|Parse Error" "$work/godot.log" | head -30
grep "^\[cost\]" "$work/godot.log"
exit $code
