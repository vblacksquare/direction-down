#!/usr/bin/env bash
# A whole journey frame by frame (tools/tests/perf/journey.gd), run the way first_times.sh runs its profile: the real
# renderer without a window, against shaders compiled anew.
#
# Usage: tools/tests/journey_frames.sh [out.md] [switches of journey.gd]
# About ten minutes for all of it; --planet=1 (2, 3) plays one planet, three or four minutes. PORT= as in first_times.sh.
export PROFILE=res://tools/tests/perf/journey.gd
# A script error leaves the game running: one planet is given up on in time to free a lock it may hold.
limit=1500
case " $* " in *" --planet="* | *" --loading "*) limit=560 ;; esac
exec "$(dirname "$0")/first_times.sh" "$@" --timeout=$limit
