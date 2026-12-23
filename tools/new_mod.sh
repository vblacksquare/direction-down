#!/usr/bin/env bash
# Makes a new mod from templates/mod-template.
#
# Usage: tools/new_mod.sh <id> [folder]     the folder defaults to mods_src/<id>
# The id is lowercase letters, digits and _, starting with a letter.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
id=${1:-}
if [[ ! $id =~ ^[a-z][a-z0-9_]*$ ]]; then
	echo "usage: tools/new_mod.sh <id> [folder]   (id: lowercase letters, digits, _; starts with a letter)" >&2
	exit 1
fi
dest=${2:-$root/mods_src/$id}
if [[ -e $dest ]]; then
	echo "new_mod: $dest is there already" >&2
	exit 1
fi
version=$(sed -n 's/^const API_VERSION := "\(.*\)"/\1/p' "$root/src/shared/mods/mod_requirements.gd")
upper=$(printf '%s' "$id" | tr '[:lower:]' '[:upper:]')
name=$(printf '%s' "$id" | awk -F_ '{for (i = 1; i <= NF; i++) $i = toupper(substr($i, 1, 1)) substr($i, 2); print}' OFS=' ')
mkdir -p "$(dirname "$dest")"
cp -R "$root/templates/mod-template" "$dest"
for file in mod.json main.gd lang/ru.json README.md; do
	sed -e "s/my_mod/$id/g" -e "s/MY_MOD/$upper/g" -e "s/My Mod/$name/g" \
		-e "s/\"api\": \"[0-9.]*\"/\"api\": \"$version\"/" "$dest/$file" > "$dest/$file.new"
	mv "$dest/$file.new" "$dest/$file"
done
echo "made $dest"
echo "run it:    godot --path \"$root\" -- --mod-dev=\"$(cd "$dest" && pwd)\"    (then \`reload\` in the console)"
echo "check it:  tools/check_mod.sh \"$dest\""
