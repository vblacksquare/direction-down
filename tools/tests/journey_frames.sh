#!/usr/bin/env bash
# A whole journey frame by frame (tools/tests/perf/journey.gd), run the way first_times.sh runs its profile: the real
# renderer without a window, against shaders compiled anew.
#
# Usage: tools/tests/journey_frames.sh [out.md] [switches of journey.gd]
# About ten minutes for all of it; --planet=1 (2, 3) plays one planet, three or four minutes. PORT= as in first_times.sh.
export PROFILE=res://tools/tests/perf/journey.gd
exec "$(dirname "$0")/first_times.sh" "$@"
