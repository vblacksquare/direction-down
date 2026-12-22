#!/bin/bash
# Records the showcase film without opening a window: record.sh <out.mp4>. Needs ffmpeg and a Python with
# numpy (PYTHON, by default Blender's) for the score. WORK is where the copy of the game and the raw movie go.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
out="$1"
work="${WORK:-$(mktemp -d)}"
port="${PORT:-26500}"
numpy="${PYTHON:-$(ls /Applications/Blender.app/Contents/Resources/*/python/bin/python3* | head -1)}"
mkdir -p "$work"
"$numpy" "$here/score.py" "$work/score.wav" &
score=$!
MSAA="${MSAA:-2}" "$here/prepare.sh" "$work/game"
wait "$score"
DISPLAYED=1 MOVIE="$work/raw.avi" LOGS="$work/logs" "$here/play.sh" "$work/game" "$port" --log-camera
start="$(sed -n 's/^\[film\] starts at movie frame //p' "$work/logs/film.log")"
at="$(echo "scale=4; $start / 60" | bc)"
# Only the score is heard: the game's own sounds are left out. The raw movie begins with the loading, cut off.
ffmpeg -v error -y -ss "$at" -i "$work/raw.avi" -i "$work/score.wav" -t 90 -map 0:v -map 1:a \
	-c:v libx264 -preset slow -crf 18 -pix_fmt yuv420p -c:a aac -b:a 256k -movflags +faststart "$out"
