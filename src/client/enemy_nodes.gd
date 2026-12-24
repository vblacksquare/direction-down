class_name EnemyNodes
extends Node3D
## Client: the enemies drawn as nodes of their own (EnemyDef.view), for EnemyView. At most `view_limit` of a type at
## once, those within `view_range` of the camera, nearest first; the others stay with EnemyView's MultiMesh. The node is
## told what the body does: on_state(clip, time), on_hit(), on_effect({effect id: stacks}), on_rate(rate), on_death.

## Seconds between two looks at who is nearest, for a type that has more bodies than nodes.
const RERANK := 0.25
## A node is kept a little past the range that makes one, and a holder of one is taken for nearer.
const KEEP := 1.15
## Faster than this many times its own speed it runs.
const RUN_OVER := 1.25
## A blow without a length of its own (clip_length) is shown this long, seconds.
const ONE_SHOT := 0.5
## A telegraphed attack is shown this long past its strike.
const CAST_TAIL := 0.5
## An enemy the snapshots dropped keeps its node this long: the word that it died may come after them.
const LOST := 0.5


class Entry:
	var type := 0
	var gen := 0
	var holder: Node3D
	var clip := ""
	var attack := 0
	var left := 0.0  # of a clip that plays once
	var effects := PackedByteArray()
	var rate := 1.0
	var shown := 1.0
	var frame := 0
	var lost := 0.0  # seconds it has been out of the snapshots


var _defs: Dictionary = {}  # type index -> EnemyDef
var _entries: Dictionary = {}  # slot -> Entry
var _counts: Dictionary = {}  # type index -> nodes out
var _frame := 0
var _wait := 0.0
var _eye := Vector3.ZERO
var _seeing := false
var _full: Dictionary = {}  # type index -> true: at its limit at the last look, only the nearest get nodes
var _wanted: Dictionary = {}  # slot -> true: those


func add_type(type: int, def: EnemyDef) -> void:
	_defs[type] = def
	_counts[type] = 0


func takes(type: int) -> bool:
	return _defs.has(type)


func has(slot: int) -> bool:
	return _entries.has(slot)


func count() -> int:
	return _entries.size()


## The node of the enemy in a slot (the holder of the mod's), or null.
func node_of(slot: int) -> Node3D:
	var e: Entry = _entries.get(slot)
	return e.holder if e else null


## The start of a frame. cur: EnemyView.cur; camera: null without one (then nothing is too far).
func begin(cur: Dictionary, camera: Camera3D, delta: float) -> void:
	_frame += 1
	_seeing = camera != null
	_eye = camera.global_position if camera else Vector3.ZERO
	_wait -= delta
	if _wait <= 0.0:
		_wait = RERANK
		_rerank(cur)


## The nodes of enemies that were not drawn this frame are gone. `dropped`: EnemyView._gone.
func end(dropped: Dictionary, delta: float) -> void:
	for slot: int in _entries.keys():
		var e: Entry = _entries[slot]
		if e.frame == _frame:
			continue
		var last: Variant = dropped.get(slot)
		if last != null and last[0] == e.gen and e.lost < LOST:
			e.lost += delta
		else:
			_free(slot)


## Draws the enemy of record `c` as its node, at `at` (feet, facing, unscaled) `size` times as big. False: it is one for
## the MultiMesh (too far, over the limit, or its view gave no node).
func draw(world: Node, slot: int, c: Array, at: Transform3D, size: float, elite: String, frozen: bool, delta: float,
		rate: float, casts: EnemyCasts, effects: PackedByteArray) -> bool:
	var type: int = c[1]
	var def: EnemyDef = _defs[type]
	var far := _eye.distance_squared_to(at.origin) if _seeing else 0.0
	var e: Entry = _entries.get(slot)
	if e and (e.gen != c[0] or e.type != type or far > pow(def.view_range * KEEP, 2.0)):
		_free(slot)
		e = null
	if e == null:
		if _counts[type] >= def.view_limit or far > def.view_range * def.view_range \
				or (_full.has(type) and not _wanted.has(slot)):
			return false
		e = _make(world, slot, c, def, elite)
		if e == null:
			return false
	e.frame = _frame
	e.lost = 0.0
	var holder := e.holder
	holder.visible = true
	holder.transform = Transform3D(at.basis.scaled(Vector3.ONE * size), at.origin)
	var mode := Node.PROCESS_MODE_DISABLED if frozen else Node.PROCESS_MODE_INHERIT
	if holder.process_mode != mode:
		holder.process_mode = mode
	if rate != e.rate:
		e.rate = rate
		ViewNodes.tell(holder, &"on_rate", [rate])
	if effects != e.effects:
		e.effects = effects
		var named := {}
		var defs := Effects.defs()
		for k in range(0, effects.size() - 1, 2):
			if effects[k] < defs.size():
				named[defs[effects[k]].id] = effects[k + 1]
		ViewNodes.tell(holder, &"on_effect", [named])
	_animate(e, slot, c, def, casts, 0.0 if frozen else delta)
	return true


## How much of the enemy in `slot` shows (EnemyVeil), 1 all of it.
func fade(slot: int, shown: float) -> void:
	var e: Entry = _entries.get(slot)
	if e == null or is_equal_approx(e.shown, shown):
		return
	e.shown = shown
	for part: GeometryInstance3D in e.holder.find_children("*", "GeometryInstance3D", true, false):
		part.transparency = 1.0 - shown


## An enemy out of sight keeps its node, hidden and still.
func hide_slot(slot: int, gen: int) -> void:
	var e: Entry = _entries.get(slot)
	if e and e.gen == gen:
		e.frame = _frame
		e.attack = -1  # what it did unseen is not played when it is seen again
		e.holder.visible = false
		e.holder.process_mode = Node.PROCESS_MODE_DISABLED


func hurt(slot: int) -> void:
	var e: Entry = _entries.get(slot)
	if e:
		ViewNodes.tell(e.holder, &"on_hit")


## It died: its node is told and goes. False when it had none. `death`: as for EnemyDef.death_view.
func die(slot: int, gen: int, death: Dictionary) -> bool:
	var e: Entry = _entries.get(slot)
	if e == null or e.gen != gen:
		return false
	_entries.erase(slot)
	_counts[e.type] -= 1
	ViewNodes.die(e.holder, death)
	return true


func drop(slot: int) -> void:
	if _entries.has(slot):
		_free(slot)


func clear() -> void:
	for slot: int in _entries.keys():
		_free(slot)
	for child in get_children():  # the dead still lying
		child.queue_free()


func _make(world: Node, slot: int, c: Array, def: EnemyDef, elite: String) -> Entry:
	var holder := ViewNodes.make(def.view, world, {"kind": "enemy", "def_id": def.id, "slot": slot, "elite": elite,
		"height": def.height, "radius": def.radius, "color": def.color})
	if holder == null:
		def.view = Callable()  # the type is drawn as usual from now on
		_defs.erase(c[1])
		return null
	add_child(holder)
	var e := Entry.new()
	e.type = c[1]
	e.gen = c[0]
	e.holder = holder
	e.attack = c[10]
	_entries[slot] = e
	_counts[e.type] += 1
	return e


func _free(slot: int) -> void:
	var e: Entry = _entries[slot]
	_entries.erase(slot)
	_counts[e.type] -= 1
	e.holder.queue_free()


## A type at its limit gives its nodes to the nearest.
func _rerank(cur: Dictionary) -> void:
	_full.clear()
	_wanted.clear()
	var full: Dictionary = {}  # type -> [[distance, slot], ...]
	for type: int in _defs:
		if _counts[type] > 0 and _counts[type] >= (_defs[type] as EnemyDef).view_limit:
			full[type] = []
	if full.is_empty() or not _seeing:
		return
	for slot: int in cur:
		var c: Array = cur[slot]
		if full.has(c[1]):
			var held: Entry = _entries.get(slot)
			full[c[1]].append([_eye.distance_squared_to(c[2]) * (0.8 if held else 1.0), slot])
	for type: int in full:
		var all: Array = full[type]
		all.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		var limit: int = (_defs[type] as EnemyDef).view_limit
		_full[type] = true
		for i in all.size():
			if i < limit:
				_wanted[all[i][1]] = true
			else:
				drop(all[i][1])


func _animate(e: Entry, slot: int, c: Array, def: EnemyDef, casts: EnemyCasts, delta: float) -> void:
	var cast: EnemyCasts.Cast = casts.casts.get(slot) if casts.casts.has(slot) else null
	if cast and (cast.gen < 0 or cast.gen == c[0]):
		cast.gen = c[0]
		if cast.time > cast.windup + maxf(cast.active, 0.0) + CAST_TAIL:
			casts.casts.erase(slot)
		else:
			e.attack = c[10]
			if e.clip != cast.name:
				_play(e, cast.name, cast.time)
			return
	if e.attack != c[10]:
		var missed := e.attack < 0
		e.attack = c[10]
		if not missed:
			_play(e, "attack", 0.0)
			return
	e.left -= delta
	if e.left > 0.0:
		return
	var want := _moving(e, c, def)
	if want != e.clip:
		_play(e, want, fposmod(slot * 0.618, 1.0))


func _play(e: Entry, clip: String, time: float) -> void:
	e.clip = clip
	var length: Variant = ViewNodes.tell(e.holder, &"clip_length", [clip]) if clip == "attack" else null
	e.left = (float(length) if length is float and length > 0.0 else ONE_SHOT) if clip == "attack" else 0.0
	ViewNodes.tell(e.holder, &"on_state", [clip, time])


func _moving(e: Entry, c: Array, def: EnemyDef) -> String:
	var speed: float = c[11]
	var moving := speed > (EnemyView.STOP_SPEED if e.clip in ["walk", "run"] else EnemyView.WALK_SPEED)
	if def.fly_height > 0.0:
		var climb: float = ((c[2] as Vector3).y - (c[5] as Vector3).y) / maxf(float(c[8]), 0.001)
		if climb > EnemyView.FLY_CLIMB_FROM:
			return "fly_up"
		if climb < -EnemyView.FLY_CLIMB_FROM:
			return "fly_down"
		return "walk" if moving else "hover"
	if not moving:
		return "idle"
	return "run" if speed > def.speed * RUN_OVER else "walk"
