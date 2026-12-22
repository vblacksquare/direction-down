class_name EnemyCasts
extends RefCounted
## Client: animations of enemies that the snapshots don't carry, for EnemyView to draw: the clips of
## telegraphed attacks (CastAnim), and figures that are not enemies in the snapshots (yet, or any more): a
## boss on its way down to the boss point, and one that has just died.

## A dead body stays this long, seconds.
const CORPSE_TIME := 12.0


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
	var elite := 0  # EliteDef.table() index + 1


var casts: Dictionary = {}  # slot -> Cast
var figures: Array[Figure] = []


static func make(name: String, windup: float, active: float = 0.0, time: float = 0.0) -> Cast:
	var cast := Cast.new()
	cast.name = name
	cast.windup = windup
	cast.active = active
	cast.time = time
	return cast


func step(dt: float) -> void:
	for slot: int in casts:
		(casts[slot] as Cast).time += dt
	for figure in figures:
		figure.cast.time += dt
	figures = figures.filter(func(f: Figure) -> bool: return not f.corpse or f.cast.time < CORPSE_TIME)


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


## Whether the enemy of this slot and generation already lies dead as a figure.
func is_dead(slot: int, gen: int) -> bool:
	for figure in figures:
		if figure.corpse and figure.slot == slot and figure.gen == gen:
			return true
	return false


func clear() -> void:
	casts.clear()
	figures.clear()
