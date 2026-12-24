#!/usr/bin/env bash
# The server's modpack names a mod the client lacks: the client downloads it from a local mock of
# GitHub Releases, restarts and joins. Also checks the failure case. Run from anywhere.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
source "$root/tools/tests/lib/common.sh"
work=$(mktemp -d)
pids=()
trap 'kill "${pids[@]}" 2>/dev/null; wait 2>/dev/null; rm -rf "$work"' EXIT
owner_home=$HOME
use_home "$work/home"
port=${PORT:-$((28000 + RANDOM % 1000))}
http=${HTTP_PORT:-$((port + 1000))}

cmp "$root/tools/pack_mod.gd" "$root/templates/mod-template/tools/pack_mod.gd"
"$godot" --headless --path "$root" --import >/dev/null 2>&1
"$godot" --headless --path "$root" --script res://tools/pack_mod.gd -- "$root/mods_src/example_shock" "$work/server_mods" >/dev/null

# Mock of GET /repos/<owner>/<repo>/releases/tags/<tag> and of the asset.
mkdir -p "$work/api/repos/test/shock/releases/tags" "$work/api/assets"
cp "$work/server_mods/example_shock.pck" "$work/api/assets/"
cat > "$work/api/repos/test/shock/releases/tags/v1.0.0" <<JSON
{"assets": [{"name": "example_shock.pck", "browser_download_url": "http://127.0.0.1:$http/assets/example_shock.pck"}]}
JSON
cat > "$work/server.cfg" <<JSON
{"version": 1, "modpack": [{"id": "example_shock", "repo": "test/shock@v1.0.0", "side": "both"}]}
JSON

# (python3 may be a version manager's shim, which looks itself up under the real HOME.)
HOME="$owner_home" python3 -m http.server "$http" --bind 127.0.0.1 --directory "$work/api" >"$work/http.log" 2>&1 &
pids+=($!)
"$godot" --headless --path "$root" -- --server --no-lobby --port=$port --mods-dir="$work/server_mods" \
	--mods-cfg="$work/server_mods.cfg" --config="$work/server.cfg" >"$work/server.log" 2>&1 &
pids+=($!)
sleep 2

client() { # client <mods dir> <api url> <log>
	"$godot" --headless --path "$root" -- --connect=127.0.0.1:$port --bot --name=Tester \
		--mods-dir="$1" --mods-cfg="$work/client_mods.cfg" --mods-api="$2" --accept-mods \
		--quit-after-sec=15 >"$3" 2>&1
}

fail() {
	echo "FAIL: $1"
	tail -n 30 "$work"/*.log
	exit 1
}

# Download failure: nothing installed, not joined.
client "$work/broken_mods" "http://127.0.0.1:$http/nowhere" "$work/broken.log" && fail "failed download must exit non-zero"
grep -q "download failed" "$work/broken.log" || fail "no download error"
[ -z "$(ls -A "$work/broken_mods")" ] || fail "files left after a failed download"
grep -q "joined as" "$work/server.log" && fail "joined without the mod"

# Success: the restarted process writes to the same log.
client "$work/client_mods" "http://127.0.0.1:$http" "$work/client.log" || true
for _ in $(seq 20); do
	grep -q "\[report\] client" "$work/client.log" && break
	sleep 1
done
[ -f "$work/client_mods/example_shock.pck" ] || fail "pack not downloaded"
grep -q 'example_shock="test/shock@v1.0.0"' "$work/client_mods.cfg" || fail "where the pack came from is not kept"
grep -q "restarting with mods: example_shock" "$work/client.log" || fail "no restart"
grep -q "joined as Tester" "$work/server.log" || fail "server did not accept the client"
grep -q "\[report\] client Tester" "$work/client.log" || fail "client did not play"
grep -h "SCRIPT ERROR" "$work"/*.log && fail "script errors"
echo "PASS"
