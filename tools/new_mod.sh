#!/usr/bin/env bash
# Makes a new mod from templates/mod-template, with the API stubs for the editor. The same as `--new-mod` of the
# exported game (src/shared/mods/mod_scaffold.gd).
#
# Usage: tools/new_mod.sh <id> [folder]     the folder defaults to mods_src/<id>
# The id is lowercase letters, digits and _, starting with a letter.
#        GODOT=/path/to/godot when godot is not on PATH.
set -uo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
id=${1:-}
if [[ ! $id =~ ^[a-z][a-z0-9_]*$ ]]; then
	echo "usage: tools/new_mod.sh <id> [folder]   (id: lowercase letters, digits, _; starts with a letter)" >&2
	exit 1
fi
dest=${2:-$root/mods_src/$id}
[[ $dest == /* ]] || dest=$PWD/$dest
godot=${GODOT:-$(command -v godot || echo /Applications/Godot.app/Contents/MacOS/Godot)}
work=$(mktemp -d "${TMPDIR:-/tmp}/ddnew.XXXXXX")
trap 'rm -rf "$work"' EXIT
[[ -d $root/.godot ]] || "$godot" --headless --path "$root" --import > /dev/null 2>&1
HOME=$work "$godot" --headless --path "$root" -- --new-mod="$id" --out="$dest" > "$work/out.log" 2>&1
status=$?
if [[ $status -ne 0 ]]; then
	grep -E '^\[mods\]|ERROR' "$work/out.log" >&2
	exit $status
fi
echo "made $dest"
echo "run it:    godot --path \"$root\" -- --mod-dev=\"$dest\"    (then \`reload\` in the console)"
echo "check it:  tools/check_mod.sh \"$dest\""
