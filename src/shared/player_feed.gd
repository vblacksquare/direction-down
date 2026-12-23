class_name PlayerFeed
## What each client is told of the players (Player.snapshot). Its own it gets whole, every time: prediction needs all of
## it. Of the others it gets where they are every time, and their motor and abilities, which only their drawing and a
## spectator's screen read, every FULL_EVERY'th snapshot. With eight players this is half of what everybody would cost.

const FULL_EVERY := 3
## Places in Player.snapshot() of what another's screen never reads: velocity, the input acknowledged, teleports ...
const OWN_ONLY: Array[int] = [2, 7, 15]
## ... and of what may wait: the motor's state and the abilities.
const NOW_AND_THEN: Array[int] = [5, 6]


## `snapshots` as the others are told them at this tick.
static func of_others(snapshots: Array, tick: int) -> Array:
	@warning_ignore("integer_division")
	var full := (tick / NetConst.SNAPSHOT_EVERY) % FULL_EVERY == 0
	return snapshots.map(func(s: Array) -> Array:
		var out := s.duplicate()
		for at in OWN_ONLY:
			out[at] = null
		if not full:
			for at in NOW_AND_THEN:
				out[at] = null
		return out)


## The list for `peer`: `others` with its own record whole in its place.
static func for_peer(snapshots: Array, others: Array, peer: int) -> Array:
	var out := others.duplicate()
	for k in snapshots.size():
		if snapshots[k][0] == peer:
			out[k] = snapshots[k]
	return out
