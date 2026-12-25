#!/usr/bin/env bash
# A fight with a crowd that shoots, on a client that draws and shows no window, with the local server it starts beside
# it (tools/tests/perf/shots.gd). Needs a screen session and a graphics card: not for CI.
#
# Usage: tools/tests/perf.sh shots [enemies] [options of shots.gd]
# WIDTH, HEIGHT: the picture's size (1920x1080). PORT=... the server's port (and the next two).
# PROJECT=dir measures another copy of the game with this same profile (its own files stay as they are).
set -uo pipefail
here=$(cd "$(dirname "$0")/../../.." && pwd)
root=$(cd "${PROJECT:-$here}" && pwd)
source "$here/tools/tests/lib/common.sh"
enemies=1000
[[ ${1:-} =~ ^[0-9]+$ ]] && { enemies=$1; shift; }
port=${PORT:-28310}
work=$(mktemp -d "${TMPDIR:-/tmp}/ddshots.XXXXXX")
work=$(cd "$work" && pwd -P)
override="$root/override.cfg"
[ -e "$override" ] && { echo "$override is in the way" >&2; exit 2; }
sink=""
trap '[ -n "$sink" ] && { kill "$sink"; wait "$sink"; } 2>/dev/null; rm -rf "$work" "$override"' EXIT
use_home "$work/home"
import_project
printf '[display]\nwindow/size/window_width_override=%s\nwindow/size/window_height_override=%s\n[application]\nrun/flush_stdout_on_print=true\n' \
	"${WIDTH:-1920}" "${HEIGHT:-1080}" >"$override"
python3 "$here/tools/showcase/sink.py" "$((port + 2))" &
sink=$!
for _ in $(seq 200); do
	python3 -c "import socket; socket.create_connection(('127.0.0.1', $((port + 2))), 1)" 2>/dev/null && break
	sleep 0.1
done
PORT=$port "$godot" --embedded --remote-debug "tcp://127.0.0.1:$((port + 2))" --wid 1 --editor-pid $$ \
	--audio-driver Dummy --path "$root" --script "$root/tools/tests/run.gd" -- "$here/tools/tests/perf/shots.gd" \
	--timeout=600 --enemies="$enemies" "$@" >"$work/log" 2>&1
status=$?
grep -E "^\[shots\]|^\[perf server\]" "$work/log"
grep -E -A4 "SCRIPT ERROR|SHADER ERROR|Parse Error" "$work/log" | head -40
[ -n "${LOG:-}" ] && cp "$work/log" "$LOG"
exit $status
