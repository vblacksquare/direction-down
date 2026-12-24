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
	src/shared/mods/mod_set.gd src/shared/mods/mod_library.gd src/shared/mods/modpack.gd; do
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
