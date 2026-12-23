#!/usr/bin/env bash
# Profiles without a window (see tools/tests/perf/).
#
# Usage: tools/tests/perf.sh server [enemies] [ticks]    where the server's tick goes, and a checksum of the state
#        tools/tests/perf.sh client [enemies] [frames]   CPU time of the client's scripts per frame
# GODOT=path overrides Godot. Numbers move with what else the machine does: compare two versions by several
# alternating runs and their medians.
set -uo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
source "$root/tools/tests/lib/common.sh"
case ${1:-} in
	server) count=ticks ;;
	client) count=frames ;;
	*) echo "usage: perf.sh server|client [enemies] [ticks|frames]" >&2; exit 2 ;;
esac
args=(--enemies="${2:-300}")
[ -n "${3:-}" ] && args+=(--$count="$3")
work=$(mktemp -d "${TMPDIR:-/tmp}/ddperf.XXXXXX")
trap 'rm -rf "$work"' EXIT
use_home "$work/home"
import_project
"$godot" --headless --path "$root" --script res://tools/tests/run.gd -- "res://tools/tests/perf/$1.gd" "${args[@]}"
