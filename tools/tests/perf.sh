#!/usr/bin/env bash
# Profiles without a window (see tools/tests/perf/).
#
# Usage: tools/tests/perf.sh server [enemies] [ticks] [players]   where the server's tick goes, and a checksum of the state
#        tools/tests/perf.sh spikes [enemies] [ticks] [players]   a full match with full hands of cards, then what makes single ticks long
#        tools/tests/perf.sh client [enemies] [frames]   CPU time of the client's scripts per frame
#        tools/tests/perf.sh overload [enemies] [ms added]     what gives way when the server falls behind, and whether it returns
#        tools/tests/perf.sh render                                what is in front of the camera on each planet
#        tools/tests/perf.sh level [enemies] [stages]    a change of level: what stops, and the first ticks
#        tools/tests/perf.sh loading [busy processes] [options]   how long the picture stands still while a level loads,
#                                                          on a client that draws with no window (tools/tests/perf/loading.sh)
#        tools/tests/perf.sh shots [enemies] [options]    a fight with a crowd that shoots, on a client that draws with no
#                                                          window: the frame, the card, each view, each part of the picture
#                                                          (tools/tests/perf/shots.gd; WIDTH, HEIGHT)
#        tools/tests/perf.sh first_times [out.md] [--only=text]   the longest frame at every first sight of a match
#                                                          (draws without a window, needs a Mac and Python)
#        tools/tests/perf.sh horde [last size] [players]   the server's tick with a growing pack of spiders after running
#                                                          players, the best of RUNS=3 runs, as CSV
#        tools/tests/perf.sh horde_client [enemies] [frames]   the client's scripts a frame with such a pack
# Arguments after the third that are no player count go to the profile, such as --planet=ashen_coast.
# GODOT=path overrides Godot. Numbers move with what else the machine does: compare two versions by several
# alternating runs and their medians.
set -uo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
source "$root/tools/tests/lib/common.sh"
name=${1:-}
[ "$name" = loading ] && exec "$root/tools/tests/perf/loading.sh" "${@:2}"
[ "$name" = shots ] && exec "$root/tools/tests/perf/shots.sh" "${@:2}"
case ${1:-} in
	server | spikes) count=ticks ;;
	client) count=frames ;;
	horde) count=none ;;
	horde_client) count=frames ;;
	level) count=stages ;;
	levelhash) count=seeds ;;
	render) count=none ;;
	overload) count=added ;;
	first_times) count=none ;;
	*) echo "usage: perf.sh server|client|shots|loading|level|levelhash|overload|render|horde|horde_client [enemies] [ticks|frames|stages] [players]" >&2; exit 2 ;;
esac
args=(--enemies="${2:-300}")
[ "$name" = spikes ] && args=(--enemies="${2:-500}" --players=8)
if [ "$name" = horde ]; then
	# The third argument is how many play, not a count.
	args=(--enemies="${2:-10000}" --players="${3:-1}" "${@:4}")
else
	[ -n "${3:-}" ] && args+=(--$count="$3")
fi
# A number as the fourth argument is how many play; anything else goes through as it is (--planet=ashen_coast).
extra=("${@:4}")
[[ ${4:-} =~ ^[0-9]+$ ]] && extra=(--players="$4" "${@:5}")
[ "$name" = horde ] || args+=(${extra[@]+"${extra[@]}"})
[ "$name" = levelhash ] && { args=(--seeds="${2:-4}"); name=level_hash; }
if [ "$name" = first_times ]; then
	exec "$root/tools/tests/first_times.sh" "${@:2}"
fi
work=$(mktemp -d "${TMPDIR:-/tmp}/ddperf.XXXXXX")
trap 'rm -rf "$work"' EXIT
use_home "$work/home"
import_project
# spikes runs the players' own physics: one physics frame to each frame, whatever the machine does, or no two runs
# play alike.
engine=()
[ "$name" = spikes ] && engine=(--fixed-fps 60)
profile() {
	"$godot" --headless ${engine[@]+"${engine[@]}"} --path "$root" --script res://tools/tests/run.gd -- "res://tools/tests/perf/$name.gd" "${args[@]}"
}
if [ "$name" = horde ]; then
	for run in $(seq "${RUNS:-3}"); do
		profile >"$work/run$run.csv"
	done
	awk -f "$root/tools/tests/perf/horde_table.awk" "$work"/run*.csv
else
	profile
fi
