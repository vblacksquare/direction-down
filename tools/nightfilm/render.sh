#!/bin/bash
# render.sh <work dir> [part ...]: renders the film's footage into <work dir>/raw, one part at a time under the shared
# lock of heavy work. Parts: menu lobby plains mist fight coast city escape ending (all by default). The work dir is
# the one prepare.sh made. Each part is a real match filmed without a window. "guardian" is the two shots at the
# Guardian alone, which "city" films too: the cut takes them from here.
set -uo pipefail
W="$(cd "$(dirname "$0")" && pwd)"
S="$(cd "$1" && pwd)"
shift
export HOME="$S/home"
mkdir -p "$S/raw" "$S/logs"
parts=("$@")
[ ${#parts[@]} -eq 0 ] && parts=(menu lobby plains mist fight coast city guardian escape ending)
locked() { lockf -k /private/tmp/dd-heavy.lock "$@"; }
# The lock is held for ten minutes at most.
export PLAY_TIMEOUT=590

# A queue of shots in one match: <part> <session> <queue> <port>.
match() {
	rm -rf "$S/logs/$1"
	locked python3 "$W/../trailer/play.py" "$S/game" "$2" "$W/queues/$3.txt" --spec "$W" \
		--movie "$S/raw/$1.avi" --port "$4" --logs "$S/logs/$1"
}

for part in "${parts[@]}"; do
	echo "== $part $(date +%H:%M:%S)"
	case $part in
		menu | lobby)
			# A run saved by an earlier match would put "Continue" into the menu.
			rm -f "$HOME/Library/Application Support/Godot/app_userdata/Direction Down"/run_save.json*
			locked python3 "$W/screens.py" "$S/game" "$part" --movie "$S/raw/$part.avi" --port 28670 --logs "$S/logs/$part" ;;
		plains) match plains sun sun 28650 ;;
		mist) match mist mist mist 28655 ;;
		fight) match fight fight fight 28650 ;;
		coast) match coast coast coast 28665 ;;
		city) match city city city 28660 ;;
		guardian) match guardian city guardian 28660 ;;
		escape) match escape sun escape 28650 ;;
		ending) match ending city ending 28660 ;;
	esac
	grep -hE "SCRIPT ERROR|does not compile|\[trailer\] no |never got" "$S/logs/$part"/*.log | sort | uniq -c | head
done
echo "== done $(date +%H:%M:%S)"
