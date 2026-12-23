#!/bin/bash
# Makes a throwaway copy of the game for filming: prepare.sh <copy dir>. That of the showcase film (tools/showcase),
# with the trailer's stage in place of its script. Run again it brings the copy up to date.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
copy="$1"
"$here/../showcase/prepare.sh" "$copy"
sed -i '' 's#^Showcase="\*res://tools/showcase/showcase.gd"#Trailer="*res://tools/trailer/trailer.gd"#' "$copy/project.godot"
sed -i '' 's/if Net.has_arg("showcase"):/if Net.has_arg("trailer"):/; s/return Showcase.input(self, delta)/return Trailer.input(self, delta)/' \
	"$copy/src/game/player.gd"
# Plants, rain and the fog of the border go by the camera, not by the hero.
sed -i '' 's/level.update_local(view_player().position, delta, run_time)/level.update_local(Trailer.eye(view_player().position), delta, run_time)/' "$copy/src/game/world.gd"
grep -q 'Trailer.eye' "$copy/src/game/world.gd"
rm -rf "$copy/tools/showcase/showcase.gd" "$copy/tools/showcase/film.gd"
grep -q 'Trailer.input' "$copy/src/game/player.gd"
grep -q '^Trailer=' "$copy/project.godot"
