# Shared by the shell checks in tools/ (sourced, not run). The caller sets `root` first.

# GODOT=path overrides; else the macOS app, else `godot` on the PATH (CI).
godot=${GODOT:-}
if [ -z "$godot" ]; then
	godot=/Applications/Godot.app/Contents/MacOS/Godot
	[ -x "$godot" ] || godot=godot
fi

# Godot's user:// lives under HOME. A check gets a HOME of its own in $1, a folder its caller removes at the end, so it
# never reads or writes the settings, profile and logs of whoever runs it.
use_home() {
	mkdir -p "$1"
	# The physical path: under a link (macOS's $TMPDIR) Godot fails to open folders of user:// and lists res:// instead.
	HOME=$(cd "$1" && pwd -P)
	export HOME
	unset XDG_DATA_HOME XDG_CONFIG_HOME XDG_CACHE_HOME
}

import_project() {
	"$godot" --headless --path "$root" --import >/dev/null 2>&1
}

# Kills a process of ours and its children, and nothing else.
kill_tree() {
	local child
	for child in $(pgrep -P "$1" 2>/dev/null); do
		kill_tree "$child"
	done
	kill "$1" 2>/dev/null
}

# --- A match: a headless server and two bots -----------------------------------------------------------

match_pids=()

# Kills what a match started. Call from an EXIT trap.
stop_match() {
	local pid
	for pid in ${match_pids[@]+"${match_pids[@]}"}; do
		kill_tree "$pid"
	done
	match_pids=()
}

# Starts a server on $1 (port), logging to $2; the rest are its arguments. Returns once it listens.
# It never eases off under load (--tick-budget=0), so a busy machine does not change what a check sees.
start_server() {
	local port=$1 log=$2
	shift 2
	"$godot" --headless --path "$root" -- --server --port="$port" --tick-budget=0 "$@" >"$log" 2>&1 &
	server_pid=$!
	match_pids+=("$server_pid")
	local deadline=$((SECONDS + 90))
	until grep -q "\[server\] listening on $port" "$log"; do
		kill -0 "$server_pid" 2>/dev/null && [ $SECONDS -lt $deadline ] || return 1
		sleep 0.2
	done
}

# Starts a bot called $3 on port $1, playing for $2 seconds, logging to $4.
start_bot() {
	"$godot" --headless --path "$root" -- --connect="127.0.0.1:$1" --bot --name="$3" --quit-after-sec="$2" >"$4" 2>&1 &
	match_pids+=("$!")
}

# Waits for the server and the bots to quit by themselves, for at most $1 seconds.
wait_match() {
	local deadline=$((SECONDS + $1)) pid
	for pid in "${match_pids[@]}"; do
		while kill -0 "$pid" 2>/dev/null; do
			[ $SECONDS -lt $deadline ] || return 1
			sleep 0.5
		done
	done
}
