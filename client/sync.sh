#!/usr/bin/env bash
# Copies into client/ what the client shares with the game: the look of the menus, the mod classes, the fonts and
# sounds. The copies are generated (see .gitignore) and never edited: the originals stay the one source. Run it
# after a checkout and after the game's files change; the tests, the release script and CI run it themselves.
set -euo pipefail
client=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$client/.." && pwd)
shared="$client/shared"

rm -rf "$shared" "$client/assets" "$client/mods"
mkdir -p "$shared/sounds" "$shared/lang" "$client/assets/fonts" "$client/mods/core"

for file in \
	src/client/ink.gd src/client/ink_box.gd src/client/ink_panel.gd src/client/ink_rule.gd \
	src/client/ui_style.gd src/client/ui_theme.gd src/client/hud_style.gd src/client/mod_downloader.gd \
	src/shared/mods/mod_info.gd src/shared/mods/mod_requirements.gd src/shared/mods/pck_reader.gd \
	src/shared/mods/mod_set.gd src/shared/mods/mod_library.gd src/shared/mods/modpack.gd \
	src/shared/mods/mod_start.gd; do
	cp "$root/$file" "$shared/"
	# Keeps the script's id, so that opening the project in the editor does not rewrite anything.
	[ -f "$root/$file.uid" ] && cp "$root/$file.uid" "$shared/"
done
cp "$root"/assets/fonts/*.ttf "$root"/assets/fonts/OFL*.txt "$client/assets/fonts/"
for sound in ui_hover_01 ui_click_01 ui_click_02 ui_back_01 ui_error_01 ui_slider_01; do
	cp "$root/mods/core/sounds/ui/$sound.wav" "$shared/sounds/"
done
for lang in "$root"/mods/core/lang/*.json; do
	cp "$lang" "$shared/lang/"
done
# The base game, as far as the client needs it: mods name it in "requires".
cp "$root/mods/core/mod.json" "$client/mods/core/"
cp "$root/icon.svg" "$client/icon.svg"

# A copy that names something of the game the client does not have does not compile, and Godot says so and still
# exits with 0: so every script is loaded here, and one that fails ends this with an error.
source "$root/tools/tests/lib/common.sh"
if ! command -v "$godot" >/dev/null 2>&1; then
	echo "client/sync.sh: no Godot (GODOT=path), so the scripts were not checked" >&2
	exit 0
fi
log=$(mktemp "${TMPDIR:-/tmp}/ddsync.XXXXXX")
trap 'rm -f "$log"' EXIT
{
	"$godot" --headless --path "$client" --import &&
		"$godot" --headless --path "$client" --quit-after 3600 --script res://tools/check_scripts.gd
} >"$log" 2>&1 || true
if grep -qE "SCRIPT ERROR|Parse Error" "$log" || ! grep -q "check_scripts: ok" "$log"; then
	grep -E -A1 "SCRIPT ERROR|Parse Error|check_scripts" "$log" >&2 || tail -20 "$log" >&2
	echo "client/sync.sh: the client's scripts do not compile" >&2
	exit 1
fi
