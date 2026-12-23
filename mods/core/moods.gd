extends RefCounted
## How an enemy on its own acts for a few seconds at a time (MoodDef, EnemyTactics): it presses on, circles, follows
## without striking, hangs back, runs off from a charge; a ranged one moves between its shots, a flyer drifts and swoops.
## An enemy picks by these weights unless it names its own (EnemyDef.tactics "moods").

## How far off a melee enemy stays while it only follows, and while it looks for an angle, metres past its reach.
const FOLLOW_BACK := 2.0
const ANGLE_BACK := 4.0


func _init(api: ModApi) -> void:
	# Straight on; a melee one sidesteps round its prey between bites, and comes round a little faster for it.
	api.mood({"id": "press", "seconds": [3.0, 6.0], "haste": 1.22, "steer": _press,
		"weights": {"melee": 5.0, "ranged": 0.7}})
	api.mood({"id": "circle", "seconds": [1.5, 3.0], "haste": 1.15, "steer": _circle,
		"weights": {"melee": 2.5, "ranged": 2.5, "flyer": 2.0}})
	api.mood({"id": "follow", "seconds": [1.5, 2.5], "strikes": false, "steer": _follow,
		"weights": {"melee": 0.6, "ranged": 0.4, "flyer": 0.3}})
	api.mood({"id": "angle", "seconds": [1.2, 2.2], "haste": 1.2, "steer": _angle, "weights": {"melee": 1.2}})
	api.mood({"id": "flee", "seconds": [0.8, 1.4], "strikes": false, "on_charge": true, "steer": _flee,
		"weights": {"melee": 1.0, "ranged": 1.0, "flyer": 1.0}})
	api.mood({"id": "reposition", "seconds": [2.5, 5.0], "steer": _reposition, "weights": {"ranged": 6.0}})
	api.mood({"id": "drift", "seconds": [2.5, 5.0], "steer": _drift, "weights": {"flyer": 5.0}})
	api.mood({"id": "swoop", "seconds": [1.6, 2.6], "haste": 1.1, "steer": _swoop, "weights": {"flyer": 2.0}})


static func _press(turn: EnemyTurn) -> void:
	var to := turn.to_target()
	if turn.keep > 0.0:
		# A ranged one comes in closer than it likes to be.
		turn.direction = to * clampf((turn.distance - turn.keep * 0.65) * 0.5, -0.5, 1.0) + to.cross(Vector3.UP) * turn.side * 0.3
		return
	turn.direction = to
	if turn.distance <= turn.reach * 1.3 and turn.world.enemies.attack_cd[turn.enemy] > 0.3:
		turn.direction = to * 0.5 + to.cross(Vector3.UP) * turn.side * 0.5


## Round its prey: a melee one within its bite, so it snaps as it goes.
static func _circle(turn: EnemyTurn) -> void:
	var to := turn.to_target()
	var ring := turn.keep if turn.keep > 0.0 else turn.reach * 0.95
	turn.direction = (to.cross(Vector3.UP) * turn.side + to * clampf((turn.distance - ring) * 0.6, -0.7, 1.0)).limit_length(1.0)
	turn.facing = to
	# Its bite is ready: in it goes (going round would take it out of reach).
	if turn.keep <= 0.0 and turn.world.enemies.attack_cd[turn.enemy] <= 0.3:
		turn.direction = (to + to.cross(Vector3.UP) * turn.side * 0.35).normalized()


## Walks after its prey and does not strike; it shifts about rather than stand.
static func _follow(turn: EnemyTurn) -> void:
	var to := turn.to_target()
	var ring := turn.keep * 0.9 if turn.keep > 0.0 else turn.reach + FOLLOW_BACK
	turn.direction = to * clampf((turn.distance - ring) * 0.5, -0.4, 0.8) \
		+ to.cross(Vector3.UP) * turn.side * (0.45 if int(turn.mood_time / 0.9) % 2 == 0 else -0.45)
	turn.facing = to


## Hangs back and goes round, then dashes in from where it got to.
static func _angle(turn: EnemyTurn) -> void:
	var to := turn.to_target()
	if turn.mood_time > 0.9:
		turn.direction = to
		return
	var ring := turn.reach + ANGLE_BACK
	turn.direction = (to.cross(Vector3.UP) * turn.side + to * clampf((turn.distance - ring) * 0.4, -0.7, 0.8)).limit_length(1.0)


## A short way off from one who charges it, a little to the side.
static func _flee(turn: EnemyTurn) -> void:
	var to := turn.to_target()
	turn.direction = (-to + to.cross(Vector3.UP) * turn.side * 0.35).normalized()


## Between shots: to the side, holding its range; a shot turns it round.
static func _reposition(turn: EnemyTurn) -> void:
	var to := turn.to_target()
	var off := clampf((turn.distance - turn.keep) / 3.0, -1.0, 1.0)
	turn.direction = (to * off + to.cross(Vector3.UP) * turn.side * (1.0 - absf(off) * 0.4)).limit_length(1.0)
	turn.facing = to


## Flyers: a slow weave round the target, bobbing.
static func _drift(turn: EnemyTurn) -> void:
	var to := turn.to_target()
	var keep := turn.keep if turn.keep > 0.0 else 8.0
	var weave := sin(turn.mood_time * 2.2 + turn.enemy)
	turn.direction = (to * clampf((turn.distance - keep) / 4.0, -0.8, 1.0)
		+ to.cross(Vector3.UP) * turn.side * (0.5 + 0.4 * weave)).limit_length(1.0)
	turn.lift = weave * 0.6
	turn.facing = to


## Flyers: down and past the target, then up again.
static func _swoop(turn: EnemyTurn) -> void:
	var to := turn.to_target()
	turn.direction = (to * clampf((turn.distance - 4.0) / 3.0, 0.0, 1.0) + to.cross(Vector3.UP) * turn.side * 0.7).limit_length(1.0)
	turn.lift = -2.0 if turn.mood_time < 1.4 else 0.0
	turn.facing = to
