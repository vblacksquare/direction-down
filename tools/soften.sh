#!/bin/sh
# Takes the sharp edges off finished level models (tools/blender/soft_edges.py). Run it over what the Blender builders
# wrote: they leave every stone sharp.
#
#   tools/soften.sh mods/core/level/planet1 [more folders or files] [--normals-only] [--again]
#
# First `<model>.sharp.res` is written next to every model of a level piece that is still sharp: what it is solid as
# (src/shared/piece_solid.gd). Its bevels are only drawn, so a level of a given seed plays as it did before them.
# GODOT, BLENDER: the binaries to use.
set -eu
cd "$(dirname "$0")/.."
godot=${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}
blender=${BLENDER:-/Applications/Blender.app/Contents/MacOS/Blender}
"$godot" --headless --audio-driver Dummy --path . --import > /dev/null 2>&1
SHARP_MODELS="$*" "$godot" --headless --audio-driver Dummy --path . --script res://tools/tests/run.gd -- res://tools/sharp_solids.gd
"$blender" --background --factory-startup --python-exit-code 1 --python tools/blender/soft_edges.py -- "$@"
