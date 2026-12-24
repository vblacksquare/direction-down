#!/usr/bin/env bash
# Releases the next version of this mod: writes it into mod.json, gives it a section in CHANGELOG.md (from the commits
# since the last tag, unless you wrote one), commits and tags. It pushes nothing: it prints the two commands that do.
#
# Usage: tools/release.sh [patch|minor|major|<version>]     (no word: patch)
# Such as: tools/release.sh            1.2.0 -> 1.2.1
#          tools/release.sh minor      1.2.1 -> 1.3.0
#          tools/release.sh 2.0.0-beta a pre-release, which players are not offered
set -euo pipefail
cd "$(dirname "$0")/.."
fail() { echo "release.sh: $*" >&2; exit 1; }
usage="usage: tools/release.sh [patch|minor|major|<version>]"
[ $# -le 1 ] || fail "$usage"
step=${1:-patch}

[ -f mod.json ] || fail "there is no mod.json here"
[ "$(git rev-parse --show-toplevel 2>/dev/null)" = "$(pwd -P)" ] || fail "the mod's folder has to be a git repository of its own"
branch=$(git symbolic-ref --quiet --short HEAD) || fail "not on a branch"
dirty=$(git status --porcelain -- . ':!mod.json' ':!CHANGELOG.md')
[ -z "$dirty" ] || fail "commit your changes first, the release is what is committed:
$dirty"

[ "$(grep -cE '"version"[[:space:]]*:' mod.json)" = 1 ] || fail 'mod.json needs one "version"'
old=$(sed -nE 's/.*"version"[[:space:]]*:[[:space:]]*"([^"]*)".*/\1/p' mod.json)
form='^([0-9]+)(\.([0-9]+))?(\.([0-9]+))?(-[0-9A-Za-z.-]+)?$'
case $step in
patch | minor | major)
	[[ $old =~ $form ]] || fail "\"version\" of mod.json is \"$old\": give the new one, such as tools/release.sh 1.0.0"
	major=$((10#${BASH_REMATCH[1]}))
	minor=$((10#${BASH_REMATCH[3]:-0}))
	patch=$((10#${BASH_REMATCH[5]:-0}))
	suffix=${BASH_REMATCH[6]}
	case $step in
	# 1.3.0-beta is released as 1.3.0.
	patch) [ -n "$suffix" ] || patch=$((patch + 1)) ;;
	minor) minor=$((minor + 1)) patch=0 ;;
	major) major=$((major + 1)) minor=0 patch=0 ;;
	esac
	new="$major.$minor.$patch"
	;;
*)
	new=${step#v}
	[[ $new =~ $form ]] || fail "$usage"
	;;
esac
git rev-parse --quiet --verify "refs/tags/v$new" >/dev/null && fail "there is a tag v$new already"

work=$(mktemp)
trap 'rm -f "$work"' EXIT
sed -E "s/(\"version\"[[:space:]]*:[[:space:]]*\")[^\"]*(\")/\1$new\2/" mod.json >"$work"
cat "$work" >mod.json

escaped=${new//./\\.}
if ! grep -qE "^## +\[?v?$escaped\]?( |$)" CHANGELOG.md 2>/dev/null; then
	before=$(git describe --tags --abbrev=0 --match 'v*' 2>/dev/null || true)
	lines=$(git log --no-merges --max-count=50 --format='- %s' "${before:+$before..}HEAD" --)
	[ -f CHANGELOG.md ] || printf '# Changelog\n' >CHANGELOG.md
	# Above the newest section, or at the end if there is none yet.
	section="## $new

${lines:-- Version $new}" awk '
		!done && /^## / { print ENVIRON["section"] "\n"; done = 1 }
		{ print }
		END { if (!done) print "\n" ENVIRON["section"] }' CHANGELOG.md >"$work"
	cat "$work" >CHANGELOG.md
fi

git add -- mod.json CHANGELOG.md
git diff --cached --quiet || git commit --quiet -m "Release $new"
git tag -a "v$new" -m "v$new"

echo "Made v$new. Nothing is pushed yet. The notes are its section of CHANGELOG.md; to reword them: edit, then"
echo "    git commit -a --amend --no-edit && git tag -f -a v$new -m v$new"
echo "Then push the branch first and the tag on its own, or the release does not start:"
echo "    git push origin $branch"
echo "    git push origin v$new"
