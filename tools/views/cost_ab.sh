#!/usr/bin/env bash
# The game now against an older copy of it, by turns, three times: one command for one comparison of at most ten
# minutes on a quiet machine. Take the shared lock round it where others work (lockf -k /private/tmp/dd-heavy.lock).
#
# Usage: tools/views/cost_ab.sh <what> [old ref]
#   1080, 1440  graphics card ms of the low, medium and high presets at that size, quiet, dearest and fight views
#   match       processor ms of each script in a real match with 300 enemies (match.sh)
#   steps       whether a step of the dynamic resolution is a hitch (the game now only)
#   counts      draw calls, triangles and nodes of every view and preset: the same however busy the machine is
# The old ref is, unless told otherwise, where this branch last took in integration/night-december-24.
# Work and results are kept in COST_WORK (a folder under TMPDIR); GODOT=path.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
new=$(cd "$here/../.." && pwd)
godot=${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}
what=${1:?"1080, 1440, match, steps or counts"}
ref=${2:-$(git -C "$new" merge-base HEAD integration/night-december-24)} || exit 1
ref=$(git -C "$new" rev-parse --short "$ref") || exit 1
work=${COST_WORK:-${TMPDIR:-/tmp}/dd-cost-ab}
old=$work/old-$ref
out=$work/results/$what
rm -rf "$out"
mkdir -p "$out" "$work/home"

if [ ! -f "$old/.ready" ]; then
	mkdir -p "$old"
	git -C "$new" archive "$ref" | tar -x -C "$old"
	# A clone of the import cache where the disk can (macOS), else a copy.
	cp -cR "$new/.godot" "$old/.godot" 2>/dev/null || cp -R "$new/.godot" "$old/.godot"
fi
mkdir -p "$old/tools/views"
# The same tool measures both.
cp "$here"/cost.gd "$here"/cost_run.gd "$here"/cost.sh "$here"/match.gd "$here"/match_run.gd "$here"/match.sh \
	"$old/tools/views/"
if [ ! -f "$old/.ready" ]; then
	HOME="$work/home" "$godot" --headless --path "$old" --import >"$work/import.log" 2>&1
	touch "$old/.ready"
fi

tree() { [ "$1" = old ] && echo "$old" || echo "$new"; }

# cost <old|new> <file> <cost.sh arguments>
cost() {
	local v=$1 file=$2
	shift 2
	PORT=${PORT:-28830} "$(tree "$v")/tools/views/cost.sh" "$@" >"$out/${v}_$file.txt" 2>&1
}

# presets <old|new> <turn> <size> <frames> <reps>: the four launches that cover quiet, dearest and fight views.
presets() {
	local v=$1 i=$2
	local common=(--mode=presets --size="$3" --frames="$4" --reps="$5")
	cost "$v" "p1_$i" "${common[@]}" --planet=planet1 --views=cliff,spawn_north
	cost "$v" "coast_$i" "${common[@]}" --planet=ashen_coast --views=light,wreck
	cost "$v" "p1fight_$i" "${common[@]}" --planet=planet1 --views=spawn_north --fight
	cost "$v" "coastfight_$i" "${common[@]}" --planet=ashen_coast --views=wreck --fight
}

case $what in
1080 | 1440)
	size=1920x1080
	[ "$what" = 1440 ] && size=2560x1440
	for i in 1 2 3; do
		for v in old new; do presets "$v" "$i" "$size" 20 1; done
		echo "[ab] turn $i of 3 done, load $(uptime | sed 's/.*averages*: //')"
	done
	;;
counts)
	for v in old new; do
		cost "$v" scan --mode=scan --size=1920x1080 --frames=2
		presets "$v" 1 1920x1080 2 1
	done
	;;
match)
	for i in 1 2 3; do
		for v in old new; do
			PORT=${PORT:-28830} "$(tree "$v")/tools/views/match.sh" 300 450 >"$out/${v}_match_$i.txt" 2>&1
		done
		echo "[ab] turn $i of 3 done, load $(uptime | sed 's/.*averages*: //')"
	done
	;;
steps)
	cost new steps --mode=steps --reps=3 --frames=30 --size=1920x1080 --planet=planet1 --views=spawn_north --fight
	grep "^\[cost\]" "$out/new_steps.txt"
	;;
*)
	echo "1080, 1440, match, steps or counts" >&2
	exit 2
	;;
esac
grep -h -E "SCRIPT ERROR|SHADER ERROR|Parse Error" "$out"/*.txt | sort | uniq -c | head
python3 "$here/cost_ab.py" "$what" "$out"
echo "[ab] old is $ref, results in $out"
