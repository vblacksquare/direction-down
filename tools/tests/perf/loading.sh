#!/usr/bin/env bash
# The picture during a loading, frame by frame, on a client that draws and shows no window, with the local server it
# starts beside it (tools/tests/perf/load_frames.gd). Needs a screen session and a graphics card: not for CI.
#
# Usage: tools/tests/perf.sh loading [busy] [options]
#        busy     processes that keep cores busy all the while (0: none; `sysctl -n hw.ncpu` for every core)
#        options  --only=first,planet,ship,rejoin,continue  --planet=ashen_coast  --rows=30  --csv=PATH  --shots=DIR
# COLD=1 empties the game's shader cache first (the driver's own cache of the machine stays as it is). HOME_DIR=path
# keeps the settings and the shader cache between runs. WIDTH, HEIGHT: the picture's size (1920x1080).
# PORT=... the server's port (and the next two).
set -uo pipefail
root=$(cd "$(dirname "$0")/../../.." && pwd)
source "$root/tools/tests/lib/common.sh"
busy=${1:-0}
[[ $busy =~ ^[0-9]+$ ]] && shift || busy=0
port=${PORT:-28300}
work=$(mktemp -d "${TMPDIR:-/tmp}/ddload.XXXXXX")
pids=()
trap 'kill "${pids[@]}" 2>/dev/null; wait 2>/dev/null; rm -rf "$work"' EXIT
use_home "${HOME_DIR:-$work/home}"
import_project
data="$HOME/Library/Application Support/Godot/app_userdata/Direction Down"
[ "$(uname)" = Darwin ] || data="$HOME/.local/share/godot/app_userdata/Direction Down"
[ -n "${COLD:-}" ] && rm -rf "$data/shader_cache"
# A window that is never shown takes its size from the project's settings, so those go into the project's override file
# for as long as this runs. SETTINGS="[section]\nkey=value" tries an engine setting out.
override="$root/override.cfg"
[ -e "$override" ] && { echo "$override is in the way" >&2; exit 2; }
trap 'kill "${pids[@]}" 2>/dev/null; wait 2>/dev/null; rm -rf "$work" "$override"' EXIT
printf '[display]\nwindow/size/viewport_width=%s\nwindow/size/viewport_height=%s\n[application]\nrun/flush_stdout_on_print=true\n' \
	"${WIDTH:-1920}" "${HEIGHT:-1080}" >"$override"
[ -n "${SETTINGS:-}" ] && printf '\n%b\n' "$SETTINGS" >>"$override"
# Godot draws without a window only as part of an editor, which it looks for: this stands in for its debugger.
# A script error then stops the game at the debugger and it sits there: run the same script headless to see it.
python3 "$root/tools/showcase/sink.py" "$((port + 2))" &
pids+=($!)
# The engine gives up at once if nothing listens yet, and a loaded machine takes its time to start Python.
for _ in $(seq 200); do
	python3 -c "import socket; socket.create_connection(('127.0.0.1', $((port + 2))), 1)" 2>/dev/null && break
	sleep 0.1
done
for ((i = 0; i < busy; i++)); do  # not seq: the macOS one counts "seq 0" as 1 0
	python3 -c 'while True: pass' &
	pids+=($!)
done
echo "load average before: $(uptime | sed 's/.*averages*: //'), busy processes: $busy"
PORT=$port "$godot" --embedded --remote-debug "tcp://127.0.0.1:$((port + 2))" --wid 1 --editor-pid $$ \
	--audio-driver Dummy --path "$root" --script res://tools/tests/run.gd -- res://tools/tests/perf/load_frames.gd \
	--timeout=600 "$@" 2>&1 | grep --line-buffered -v '^\[server\]'
