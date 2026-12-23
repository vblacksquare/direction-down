#!/usr/bin/env bash
# Checks a mod's source folder: mod.json, texts, files, scripts, patches, unknown fields and hooks, handlers'
# arguments and clashing ids, with the file and line and what was probably meant. Exits with 1 if there are problems.
# The same as `--check-mod` of the exported game (src/shared/mods/mod_checker.gd).
#
# Usage: tools/check_mod.sh <folder> [<folder of a mod it requires>...]
#        GODOT=/path/to/godot when godot is not on PATH.
set -uo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
if [[ $# -lt 1 || ! -f $1/mod.json ]]; then
	echo "usage: tools/check_mod.sh <folder with mod.json> [folders of required mods...]" >&2
	exit 1
fi
godot=${GODOT:-$(command -v godot || echo /Applications/Godot.app/Contents/MacOS/Godot)}
folders=""
for folder in "$@"; do
	folders+=${folders:+,}$(cd "$folder" && pwd)
done
work=$(mktemp -d "${TMPDIR:-/tmp}/ddcheck.XXXXXX")
trap 'rm -rf "$work"' EXIT
[[ -d $root/.godot ]] || "$godot" --headless --path "$root" --import > /dev/null 2>&1
# A HOME of its own: nothing of the player's settings or choice of mods.
HOME=$work "$godot" --headless --path "$root" -- --check-mod="$folders" > "$work/out.log" 2>&1
status=$?
# The checker's own lines, and what Godot says of a script that does not compile.
awk '/^SCRIPT ERROR/ { print; if (getline > 0) print; next } /^\[check\] / { sub(/^\[check\] /, ""); print }' "$work/out.log"
exit $status
