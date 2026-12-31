class_name EnemyCasts
extends RefCounted
## Client: animations of enemies that the snapshots don't carry, for EnemyView to draw: the clips of
## telegraphed attacks (CastAnim), and figures that are not enemies in the snapshots (yet, or any more): a
## boss on its way down to the boss point, and one that has just died.

## A body that played its own death lies until this long after it, seconds; then it burns away (EnemyBurn).
const CORPSE_TIME := 12.0
## More dead bodies than this at once are not drawn: the oldest goes.
const MAX_CORPSES := 128


class Cast:
	var gen := -1  # -1: taken from the enemy first drawn in the slot
	var name := ""
	var windup := 0.0
	var active := 0.0
	var time := 0.0


## A figure drawn outside the snapshots: it plays one cast.
class Figure:
	var type := 0  # EnemyWorld.type_table index
	var at := Vector3.ZERO
	var yaw := 0.0
	var cast: Cast
	var slot := -1  # an arrival: the enemy it becomes. A corpse: the enemy it was
	var gen := -1
	var corpse := false
	# A corpse that is not counted with the dead, so that no other pushes it out (World.lay_body).
	var kept := false
	var elite := 0  # EliteDef.table() index + 1
	var size := 1.0  # beside the elite's (EnemyView._size)
	# A corpse: its turn beside the yaw (a climber's), and when it starts to burn and how long that takes.
	var tilt := 0.0
	var burn_from := 0.0
	var burn_time := 1.0
	var frames := Color()  # the pose it burns in when it plays no clip: EnemyView's instance data
	var flight: BodyThrow  # a corpse thrown by the blow that killed it, null for one that just drops
	# A boss that sleeps where it will arrive (EnemyView.lie) plays `cast` until the arrival wakes this same figure.
	var dormant := false
	var prelude := ""  # woken: the clip it gets up with, before the arrival's takes over at the same pose
	var turn_from := NAN  # woken: the yaw it lay at, turned to `yaw` while it gets up

	## How much of it has burnt, 0..1.
	func burnt() -> float:
		return clampf((cast.time - burn_from) / burn_time, 0.0, 1.0) if corpse else 0.0


var casts: Dictionary = {}  # slot -> Cast
var figures: Array[Figure] = []


static func make(name: String, windup: float, active: float = 0.0, time: float = 0.0) -> Cast:
	var cast := Cast.new()
	cast.name = name
	cast.windup = windup
	cast.active = active
	cast.time = time
	return cast


## rate: slot -> how fast the time of the enemy in it runs (-1: of enemies at large). The dead lie by the match's.
func step(dt: float, rate := Callable()) -> void:
	for slot: int in casts:
		(casts[slot] as Cast).time += dt * (float(rate.call(slot)) if rate.is_valid() else 1.0)
	for figure in figures:
		figure.cast.time += dt * (float(rate.call(-1)) if rate.is_valid() and not figure.corpse else 1.0)
	figures = figures.filter(func(f: Figure) -> bool: return not f.corpse or f.burnt() < 1.0)


## [clip, time] the enemy in `slot` shows for its cast, or [] when it casts nothing its model can show.
func pose(slot: int, gen: int, anim: EnemyAnim) -> Array:
	var cast: Cast = casts.get(slot)
	if cast == null:
		return []
	if cast.gen < 0:
		cast.gen = gen
	var out := CastAnim.at(anim, cast.name, cast.windup, cast.active, cast.time) if cast.gen == gen else []
	if out.is_empty():
		casts.erase(slot)
	return out


## The attack stopped: one that stays active goes on to its end clip.
func stop(slot: int, name: String) -> void:
	var cast: Cast = casts.get(slot)
	if cast and cast.name == name and cast.active > 0.0:
		cast.active = clampf(cast.time - cast.windup, 0.001, cast.active)


func add_corpse(figure: Figure) -> void:
	figure.corpse = true
	figures.append(figure)
	var corpses := figures.filter(func(f: Figure) -> bool: return f.corpse and not f.kept)
	if corpses.size() > MAX_CORPSES:
		figures.erase(corpses[0])


func clear() -> void:
	casts.clear()
	figures.clear()
