#!/usr/bin/env bash
# The frames of a journey on an older game and on this checkout, side by side: the first two planets, which both have,
# and the third and the way home on this one. Each run holds the machine's shared lock by itself, five minutes or so.
#
# Usage: tools/tests/journey_compare.sh out.md [old commit, default 6e616333]     (not under lockf: it takes it itself)
# PORT= as in first_times.sh. The full tables of every run stay next to out.md, in <out>.runs/.
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
[ $# -gt 0 ] || { echo "usage: $0 out.md [old commit]" >&2; exit 2; }
out=$(cd "$(dirname "$1")" && pwd)/$(basename "$1")
old=${2:-6e616333}
runs=${out%.md}.runs
mkdir -p "$runs"
work=$(mktemp -d "${TMPDIR:-/tmp}/ddjourney.XXXXXX")
trap 'rm -rf "$work"' EXIT
git -C "$root" archive "$old" | tar -x -C "$work"
# The measuring tools are this checkout's; the game under them is the old one.
for f in tools/tests/journey_frames.sh tools/tests/first_times.sh tools/tests/run.gd tools/tests/lib/common.sh \
		tools/tests/lib/heartbeat.gd tools/tests/perf/journey.gd tools/tests/perf/journey_server.gd tools/showcase/sink.py; do
	mkdir -p "$work/$(dirname "$f")"
	cp -p "$root/$f" "$work/$f"
done

run() { # build, checkout, planet
	echo "== $1, planet $3"
	lockf -k /private/tmp/dd-heavy.lock "$2/tools/tests/journey_frames.sh" "$runs/$1_$3.md" --planet="$3" \
		>"$runs/$1_$3.log" 2>&1 || echo "   failed, see $runs/$1_$3.log"
}
for planet in 1 2; do
	run old "$work" "$planet"
	run new "$root" "$planet"
done
run new "$root" 3

{
	echo "| Part | Build | Frames | Typical, ms | Over 33 ms | Over 50 ms | Over 100 ms | Longest, ms | Over 33 the machine's |"
	echo "|---|---|---:|---:|---:|---:|---:|---:|---:|"
	for planet in 1 2 3; do
		for build in old new; do
			[ -f "$runs/${build}_$planet.md" ] || continue
			name=$([ "$build" = old ] && echo "$old" || git -C "$root" rev-parse --short HEAD)
			# Loading screens are listed under the planet whose run they were part of.
			awk -F' *[|] *' -v name="$name" -v planet="$planet" 'BEGIN { OFS = " | " }
				/^\|/ && ($2 ~ /^(planet|ship|loading|entrance|way home)/) && NF >= 10 && $3 ~ /^[0-9]+$/ {
					part = $2 == "loading" ? "loading before planet " planet : $2
					print "| " part, name, $3, $4, $5, $6, $7, $8, $9 " |"
				}' "$runs/${build}_$planet.md"
		done
	done
} >"$out"
cat "$out"
