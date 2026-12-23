#!/usr/bin/env bash
# Records the real frame rate: a server with a crowd and a game window that plays by itself, on your own settings and
# screen. Don't touch mouse or keyboard meanwhile. The result is printed and written to user://fps_report.txt.
#
# Usage: tools/fps.sh [enemies] [seconds]      300 enemies for 60 s; GODOT=path, PORT=27140
set -uo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
source "$root/tools/tests/lib/common.sh"
port=${PORT:-27140}
log=$(mktemp "${TMPDIR:-/tmp}/ddfps.XXXXXX")
trap 'stop_match; rm -f "$log"' EXIT
import_project
start_server "$port" "$log" --no-lobby --invulnerable --bench-enemies="${1:-300}" --quit-after-sec=$((${2:-60} + 120)) ||
	{ echo "fps: the server did not start"; tail -n 20 "$log"; exit 1; }
"$godot" ${FPS_HEADLESS:+--headless} --path "$root" -- --connect="127.0.0.1:$port" --autoplay --name=FPS --fps-report="${2:-60}"
