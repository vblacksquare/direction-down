#!/bin/bash
# Makes a throwaway copy of the game for recording: prepare.sh <copy dir>. The game's own files stay as they
# are; in the copy the wall clock is replaced by the movie's, input comes from the script and the showcase
# autoload is added.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
copy="$1"
godot="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
mkdir -p "$copy"
rsync -a --delete --exclude .git --exclude .claude --exclude build "$root/" "$copy/"
grep -rl 'Time.get_ticks_msec()' "$copy/src" | while read -r f; do
	sed -i '' 's/Time\.get_ticks_msec()/ShowClock.msec()/g' "$f"
done
# Loading with the movie writer on may take longer than the game waits for a silent client.
sed -i '' -E 's/^(const PEER_TIMEOUT_M(IN|AX)_MS := ).*/\190000/' "$copy/src/game/world.gd"
grep -q 'PEER_TIMEOUT_MAX_MS := 90000' "$copy/src/game/world.gd"
# Every client plays by the script (--showcase): the bot's brain is replaced.
sed -i '' 's/^func _bot_input(delta: float) -> Array:$/func _bot_input(delta: float) -> Array:\
	if Net.has_arg("showcase"):\
		return Showcase.input(self, delta)/' "$copy/src/game/player.gd"
sed -i '' 's#^Sfx="\*res://src/autoload/sfx.gd"#&\
Showcase="*res://tools/showcase/showcase.gd"#' "$copy/project.godot"
grep -q '^Showcase=' "$copy/project.godot"
grep -q 'Showcase.input' "$copy/src/game/player.gd"
# The movie's frame size (--resolution does nothing without a window).
sed -i '' "s#^window/stretch/mode=#window/size/viewport_width=${WIDTH:-1920}\\
window/size/viewport_height=${HEIGHT:-1080}\\
window/stretch/mode=#" "$copy/project.godot"
cat >>"$copy/project.godot" <<END

[rendering]

anti_aliasing/quality/msaa_3d=${MSAA:-0}

[editor]

movie_writer/video_quality=0.95
END
"$godot" --headless --path "$copy" --import >/dev/null 2>&1
