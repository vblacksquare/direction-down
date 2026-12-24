#!/usr/bin/env bash
# The longest frame at every first sight of a match (tools/tests/perf/first_times.gd): a client that draws with the
# real renderer and opens no window (--embedded, with a dummy debugger), and its own headless server.
#
# Usage: tools/tests/first_times.sh [out.md] [switches of first_times.gd]
# PORT= the server's port (the debugger takes PORT+1). macOS only, and Python 3 for tools/showcase/sink.py.
# The shaders are compiled anew on every run: user:// is a new folder, and on macOS the system keeps what Metal
# compiled by the program's identifier, so the runs go under a copy of Godot with an identifier of its own, whose
# cache is removed first. COLD=0 runs the Godot at hand as it is.
set -uo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
source "$root/tools/tests/lib/common.sh"
out=""
[ $# -gt 0 ] && [[ $1 != --* ]] && { out=$(cd "$(dirname "$1")" && pwd)/$(basename "$1"); shift; }
work=$(mktemp -d "${TMPDIR:-/tmp}/ddfirst.XXXXXX")
sink=""
trap '[ -n "$sink" ] && kill "$sink" 2>/dev/null; rm -rf "$work"' EXIT
port=${PORT:-27190}
use_home "$work/home"
import_project
if [ "${COLD:-1}" = 1 ] && [ "$(uname)" = Darwin ]; then
	app=${godot%/Contents/MacOS/*}
	id=org.godotengine.godot.ddfirst$port
	cp -cR "$app" "$work/Godot.app"
	/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier $id" "$work/Godot.app/Contents/Info.plist"
	codesign --force --deep --sign - "$work/Godot.app" >/dev/null 2>&1
	cache=$(getconf DARWIN_USER_CACHE_DIR)
	rm -rf "${cache:?}/$id"
	godot="$work/Godot.app/Contents/MacOS/Godot"
fi
python3 "$root/tools/showcase/sink.py" $((port + 1)) &
sink=$!
sleep 0.3
PORT=$port "$godot" --embedded --remote-debug "tcp://127.0.0.1:$((port + 1))" --wid 1 --editor-pid $$ --path "$root" \
	--script res://tools/tests/run.gd -- "${PROFILE:-res://tools/tests/perf/first_times.gd}" --timeout=2400 ${out:+--out="$out"} "$@"
status=$?
[ -n "${cache:-}" ] && rm -rf "${cache:?}/$id"
exit $status
