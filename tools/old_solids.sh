#!/bin/sh
# Writes what the remade trees are solid as: `<model>.solid.res` next to each model (piece_solid.gd) and
# tools/blender/solids/<model>.npz, which the Blender builders fit the drawn wood to (tree_kit.py). Both are the
# model as it was at BASE, the commit before the trees were remade, so a level of a given seed plays as it did then.
#
#   tools/old_solids.sh                       every model that has a .solid.res
#   tools/old_solids.sh mods/x/level/y.glb    those, and the named ones, which must exist at BASE
#
# BASE, GODOT: the commit and the editor binary to use. A file whose faces are already right is left as it is.
set -eu
repo=$(cd "$(dirname "$0")/.." && pwd)
base=${BASE:-ce04cd39d}
godot=${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir "$work/old" "$work/home"
git -C "$repo" archive "$base" | tar -x -C "$work/old"
cp "$repo/tools/old_solids.gd" "$work/old/tools/tests/old_solids.gd"
{
	(cd "$repo" && find mods -name '*.solid.res' | sed 's/\.solid\.res$/.glb/')
	for model in "$@"; do echo "$model"; done
} | sort -u > "$work/models"
echo "importing $base ($(wc -l < "$work/models" | tr -d ' ') models)"
HOME="$work/home" "$godot" --headless --path "$work/old" --import > "$work/import.log" 2>&1 || { tail -20 "$work/import.log"; exit 1; }
HOME="$work/home" SOLIDS_MODELS="$work/models" SOLIDS_REPO="$repo" "$godot" --headless --path "$work/old" \
	--script res://tools/tests/run.gd -- res://tools/tests/old_solids.gd
