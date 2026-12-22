class_name RestartVote
extends RefCounted
## Server: after a run, the next one starts when everybody connected has asked for it, or when the time
## runs out, so that an absent player cannot hold the server.

## Seconds the players have (--restart-timeout=SEC).
const DEFAULT_TIMEOUT := 60.0

var time_left := 0.0
## Peer id -> whether it asked for the lobby rather than just the next run.
var _ready: Dictionary = {}


func begin(timeout: float) -> void:
	time_left = maxf(timeout, 0.0)
	_ready.clear()


func add(peer: int, to_lobby: bool = false) -> void:
	_ready[peer] = to_lobby


## Somebody asked to go back to the lobby.
func wants_lobby() -> bool:
	return true in _ready.values()


func forget(peer: int) -> void:
	_ready.erase(peer)


## How many of `peers` have asked.
func count(peers: Array) -> int:
	var n := 0
	for peer: int in peers:
		if _ready.has(peer):
			n += 1
	return n


## Counts the time down; true when the next run has to start. With nobody connected there is nobody to
## wait for.
func step(delta: float, peers: Array) -> bool:
	time_left -= delta
	return time_left <= 0.0 or count(peers) >= peers.size()
