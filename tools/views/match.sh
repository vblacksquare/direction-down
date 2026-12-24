#!/usr/bin/env bash
# What a frame of a real match costs the processor, script by script (match.gd): a headless server with a crowd, three
# bots and a client that plays by itself and draws with no window. Numbers move with what else the machine does.
#
# Usage: tools/views/match.sh [enemies] [frames]     300 enemies, 600 frames
#        PORT (28555) for the server, PORT+1 for the dummy debugger, GODOT=path, PROJECT=dir, PRESET=low|medium|high.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=${PROJECT:-$(cd "$here/../.." && pwd)}
source "$here/../tests/lib/common.sh"
port=${PORT:-28555}
work=$(mktemp -d "${TMPDIR:-/tmp}/ddmatch.XXXXXX")
# Godot fails to open folders of user:// under a link (macOS's $TMPDIR).
work=$(cd "$work" && pwd -P)
python3 "$here/../showcase/sink.py" "$((port + 1))" &
sink=$!
trap 'stop_match; kill "$sink" 2>/dev/null; rm -rf "$work"' EXIT
use_home "$work/home"
start_server "$port" "$work/server.log" --no-lobby --invulnerable --bench-enemies="${1:-300}" --seed=21 \
	--quit-after-sec=300 || { echo "match: the server did not start"; tail -n 20 "$work/server.log"; exit 1; }
for bot in BotA BotB BotC; do
	start_bot "$port" 240 "$bot" "$work/$bot.log"
done
"$godot" --embedded --remote-debug "tcp://127.0.0.1:$((port + 1))" --wid 1 --editor-pid $$ --audio-driver Dummy \
	--path "$root" --fixed-fps 60 --script res://tools/views/match_run.gd -- --connect="127.0.0.1:$port" --autoplay \
	--name=LOOK --frames="${2:-600}" ${SETTLE:+--settle="$SETTLE"} ${PRESET:+--preset="$PRESET"} >"$work/client.log" 2>&1
code=$?
grep -E -A3 "SCRIPT ERROR|SHADER ERROR|^ERROR|Parse Error" "$work/client.log" | head -30
grep "^\[match\]" "$work/client.log"
exit $code
