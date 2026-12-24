#!/bin/bash
# Makes the throwaway copy of the game the film of the night is shot on: prepare.sh <work dir> [tree-ish ...].
# The game is this branch's HEAD with every further tree-ish merged into it without touching any branch (the planet
# moods before they are in the integration branch: prepare.sh <work> feature/planet-moods); the tools are the ones of
# the working tree. <work>/game is the copy, <work>/home the HOME every run of it gets.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../.." && pwd)"
work="$1"; shift
mkdir -p "$work/home"
tree="$(git -C "$root" rev-parse HEAD)"
for other in "$@"; do
	merged="$(git -C "$root" merge-tree --write-tree "$tree" "$other")"
	tree="$(git -C "$root" commit-tree "$merged" -p "$tree" -p "$(git -C "$root" rev-parse "$other")" -m "film: a throwaway merge")"
done
echo "game: $(git -C "$root" rev-parse --short HEAD) + ${*:-nothing}"
rm -rf "$work/src"
mkdir -p "$work/src"
git -C "$root" archive "$tree" | tar -x -C "$work/src"
rsync -a --delete "$root/tools/" "$work/src/tools/"
cp -cR "$root/.godot" "$work/src/.godot"
export HOME="$work/home"
"$work/src/tools/trailer/prepare.sh" "$work/game"
# The menus and the lobby are filmed by a director of their own (tools/nightfilm/screens.gd).
sed -i '' 's#^Trailer="\*res://tools/trailer/trailer.gd"#&\
Screens="*res://tools/nightfilm/screens.gd"#' "$work/game/project.godot"
grep -q '^Screens=' "$work/game/project.godot"
"${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}" --headless --path "$work/game" --import >"$work/import.log" 2>&1
# A player who has seen the welcome: no offer and no opening over the menu.
user="$work/home/Library/Application Support/Godot/app_userdata/Direction Down"
mkdir -p "$user"
printf '[meta]\n\nversion=2\naccess_offered=true\n\n[screen]\n\nintro=false\nlanguage="ru"\n' >"$user/settings.cfg"
! grep -m5 "SCRIPT ERROR" "$work/import.log"
