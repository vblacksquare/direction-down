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
# The game's own sound over the score: up for the lone run, down for the fight of hundreds, away for the title.
# The raw movie begins with the loading, which is cut off.
game="if(lt(t,22),2.2,if(lt(t,26),2.2-(t-22)*0.45,if(lt(t,58),0.4,max(0.05,0.4-(t-58)*0.05))))"
ffmpeg -v error -y -ss "$at" -i "$work/raw.avi" -i "$work/score.wav" -t 74 -filter_complex \
	"[0:a]asetpts=PTS-STARTPTS,volume='$game':eval=frame,afade=in:d=1.5,afade=out:st=71.5:d=2.5[game];[1:a]volume=0.75[score];[game][score]amix=inputs=2:normalize=0,volume=0.8,alimiter=limit=0.84:level=0,aresample=48000[a]" \
	-map 0:v -map "[a]" -c:v libx264 -preset slow -crf 17 -pix_fmt yuv420p -c:a aac -b:a 256k -movflags +faststart "$out"
