#!/usr/bin/env bash
# Draws the splash anew (logo_splash.gd) with the real renderer and no window.
# Usage: tools/logo_splash.sh [frames dir]     PORT (28560) for the dummy debugger, GODOT=path.
set -uo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
godot=${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}
port=${PORT:-28560}
work=$(mktemp -d "${TMPDIR:-/tmp}/ddlogo.XXXXXX")
python3 "$root/tools/showcase/sink.py" "$port" &
sink=$!
disown
trap 'kill "$sink" 2>/dev/null; rm -rf "$work"' EXIT
sleep 0.3
mkdir -p "$work/home"
HOME=$(cd "$work/home" && pwd -P) "$godot" --embedded --remote-debug "tcp://127.0.0.1:$port" --wid 1 --editor-pid $$ --audio-driver Dummy \
	--path "$root" --script res://tools/tests/run.gd -- res://tools/logo_splash.gd ${1:+--frames="$1"} >"$work/log" 2>&1
code=$?
grep -E -A3 "SCRIPT ERROR|SHADER ERROR|^ERROR|Parse Error" "$work/log" | head -30
grep "splash.png" "$work/log"
exit $code
