#!/usr/bin/env bash
# Makes a release of the game that the client can download, and publishes it. The workflow release.yml
# does it for a tag; on your own computer the same commands do it without one.
#
#   tools/release.sh make VERSION [COMMIT]   exports COMMIT (HEAD) for every system and makes the files of the release
#                                            in build/release-VERSION. Nothing leaves this computer.
#   tools/release.sh publish VERSION         uploads what `make` made to the client's repository
#
# NOTES=file     what players read: the title on the first line, an empty line, then Markdown.
# SYSTEMS="windows macos"  only for these of windows, linux, macos and server (the Linux server); all four by default.
#                For `make`; `publish` uploads what it made.
# CLIENT=folder  the client's sources, whose tools make the files (../direction-down-client beside the game).
# GH_REPO=owner/name  the client's repository, for `publish`, which needs `gh` with write access to it.
# Needs the export templates of this Godot, and jq.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
source "$root/tools/tests/lib/common.sh"
usage="usage: tools/release.sh make VERSION [COMMIT] | publish VERSION"
command=${1:?$usage}
version=${2:?$usage}
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.]+)?$ ]] || { echo "release: $version is no version" >&2; exit 2; }
tag="v$version"
out="$root/build/release-$version"
main=$(cd "$(git -C "$root" rev-parse --path-format=absolute --git-common-dir)/.." && pwd)
client=${CLIENT:-$main/../direction-down-client}
[ -f "$client/tools/make_release.gd" ] || { echo "release: no client in $client (CLIENT=folder)" >&2; exit 2; }
client=$(cd "$client" && pwd -P)
systems=${SYSTEMS:-windows linux macos server}
for system in $systems; do
	case "$system" in
		windows | linux | macos | server) ;;
		*) echo "release: SYSTEMS names $system, which is none of windows, linux, macos, server" >&2; exit 2 ;;
	esac
done

made_for() { # made_for <system>
	[[ " $systems " == *" $1 "* ]]
}

make_it() {
	local commit source exports build
	commit=$(git -C "$root" rev-parse --verify "${1:-HEAD}^{commit}")
	[ ! -e "$out" ] || { echo "release: $out is there already, remove it first" >&2; exit 2; }
	source="$out/source" exports="$out/exports"
	mkdir -p "$source" "$exports" "$out/files" "$out/index"
	# What is committed, not what lies about in the folder.
	git -C "$root" archive "$commit" | tar -x -C "$source"
	echo "release: $version of $(git -C "$root" log -1 --format='%h %s' "$commit")"
	"$godot" --headless --path "$source" --import >"$out/import.log" 2>&1 || true
	# (Twice: the first time scripts are read before all the classes they name are known.)
	"$godot" --headless --path "$source" --import >"$out/import.log" 2>&1
	if grep -E "SCRIPT ERROR|Parse Error" "$out/import.log"; then
		echo "release: the scripts do not compile" >&2
		exit 1
	fi
	export_preset() { # export_preset <preset> <output file>
		mkdir -p "$(dirname "$2")"
		"$godot" --headless --path "$source" --export-release "$1" "$2" >"$out/export.log" 2>&1
		# Godot can report a failed export and still exit with 0.
		test -s "$2" || { tail -n 20 "$out/export.log" >&2; exit 1; }
		echo "release: exported $1"
	}
	! made_for windows || export_preset "Windows" "$exports/windows/direction-down.exe"
	! made_for linux || export_preset "Linux" "$exports/linux/direction-down.x86_64"
	if made_for macos; then
		# (A commit from before the script has a preset that does without it.)
		[ ! -f "$source/tools/ci/macos_template.py" ] || python3 "$source/tools/ci/macos_template.py"
		export_preset "macOS" "$exports/macos/direction-down.zip"
	fi
	! made_for server || export_preset "Linux Server" "$exports/server/direction-down-server.x86_64"
	# What a mod author needs beside the game.
	for build in $systems; do
		mkdir -p "$exports/$build/docs"
		cp "$source"/docs/{modding,modding-tutorial,stable-api}.md "$exports/$build/docs/"
	done
	if made_for macos; then
		(cd "$exports/macos" && zip -qr direction-down.zip docs)
		cp "$exports/macos/direction-down.zip" "$out/files/direction-down-$tag-macos.zip"
	fi
	! made_for windows || (cd "$exports/windows" && zip -qr "$out/files/direction-down-$tag-windows.zip" .)
	! made_for linux || tar -C "$exports/linux" -czf "$out/files/direction-down-$tag-linux.tar.gz" .
	! made_for server || tar -C "$exports/server" -czf "$out/files/direction-down-$tag-linux-server.tar.gz" .
	: >"$out/title.txt"
	: >"$out/notes.md"
	if [ -n "${NOTES:-}" ]; then
		head -n 1 "$NOTES" >"$out/title.txt"
		sed '1d' "$NOTES" | sed '1{/^$/d;}' >"$out/notes.md"
	fi
	echo "$commit" >"$out/commit"
	rm -rf "$source"
	"$godot" --headless --path "$client" --import >/dev/null 2>&1
	files_for_client
	echo "release: ready in $out ($(du -sh "$out/files" | cut -f1), $(find "$out/files" -type f | wc -l | tr -d ' ') files)"
}

# The files the client downloads one by one, and the list of versions with this one in it: "$out/index" holds the list
# as it is published now, or nothing.
files_for_client() {
	# Classes the client got since it was last opened are unknown to its scripts until it is imported.
	"$godot" --headless --path "$client" --import >/dev/null 2>&1 || true
	# By what `make` exported, which `publish` is not told.
	local exported=()
	[ ! -d "$out/exports/windows" ] || exported+=("--windows=$out/exports/windows")
	[ ! -d "$out/exports/linux" ] || exported+=("--linux=$out/exports/linux")
	[ ! -d "$out/exports/macos" ] || exported+=("--macos=$out/exports/macos/direction-down.zip")
	"$godot" --headless --path "$client" --script res://tools/make_release.gd -- \
		--version="$version" --tag="$tag" --out="$out/files" --index="$out/index" \
		--notes="$out/notes.md" --title="$(cat "$out/title.txt")" "${exported[@]}"
	# A script that fails in Godot can still exit with 0.
	test -s "$out/files/manifest.json"
	test -s "$out/index/versions.json"
}

publish_it() {
	export GH_REPO=${GH_REPO:?set GH_REPO to the repository of the client}
	[ -s "$out/files/manifest.json" ] || { echo "release: run tools/release.sh make $version first" >&2; exit 2; }
	[ "$(gh api "repos/$GH_REPO" --jq .permissions.push)" = true ] \
		|| { echo "release: this account of gh may not write to $GH_REPO" >&2; exit 1; }
	if gh release view "$tag" >/dev/null 2>&1; then
		echo "release: $GH_REPO has a release $tag already" >&2
		exit 1
	fi
	# The list may have got other versions since `make`: this one is added to what is there now.
	rm -rf "$out/index"
	"$client/tools/ci/release_index.sh" fetch "$out/index" versions.json
	mkdir -p "$out/index"
	files_for_client
	local kind=() title
	case "$version" in *-*) kind+=(--prerelease) ;; esac
	title=$(cat "$out/title.txt")
	[ -s "$out/notes.md" ] || echo "Direction Down $version" >"$out/notes.md"
	# A draft until every file is there: nobody sees half a release, and one that broke off can be thrown away.
	gh release create "$tag" --draft --title "${title:-$tag}" --notes-file "$out/notes.md" ${kind[@]+"${kind[@]}"}
	local file
	for file in "$out"/files/*; do
		gh release upload "$tag" "$file" --clobber
	done
	gh release edit "$tag" --draft=false
	"$client/tools/ci/release_index.sh" publish "$out/index"
	echo "release: $version is out, https://github.com/$GH_REPO/releases/tag/$tag"
}

case "$command" in
	make) make_it "${3:-}" ;;
	publish) publish_it ;;
	*) echo "$usage" >&2; exit 2 ;;
esac
