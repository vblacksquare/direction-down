extends Node
## The Rotten Tree's model and its animations: a clip for everything it does, timed like the attacks in
## mods/core, and the client choosing them from the telegraphs (EnemyCasts, BossView), for any enemy with an
## animated model. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/boss_model.gd

const Walker := preload("res://tools/tests/lib/walking_boss.gd")
const DT := 1.0 / 30.0

var _world: World
var _view: EnemyView
var _boss_view: BossView
var _def: EnemyDef
var _anim: EnemyAnim
var _frames := 0
var _failed := 0


func _ready() -> void:
	Mods.load_all("server")
	Walker.install()  # the shapes "vines" and "wave" are checked with its attacks
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_def = Content.enemies["rotten_treant"]
	_anim = EnemyAnim.of(_def.model)
	_check("the boss has a model of its own", _def.model.get_file(), "treant.glb")
	_check("... animated", _anim != null, true)
	if _anim:
		_check_model()
		_check_timings()
		_check_cast_anim()
		_setup_view()
		_check_view()
		_check_boss_view()
	print("[test] boss_model: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_model() -> void:
	var mesh := Models.mesh(_def.model)
	var triangles := 0
	for i in mesh.get_surface_count():
		triangles += (mesh.surface_get_arrays(i)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	var golem := Models.mesh((Content.enemies["golem"] as EnemyDef).model).get_faces().size() / 3
	_check("more detailed than a golem (%d and %d triangles)" % [triangles, golem], triangles > golem * 3 / 2, true)
	_check("... and still low-poly", triangles < 9000, true)
	_check("stands as tall as modelled", _anim.height, _def.height, 0.05)
	_check("towers over a golem", [_def.radius, _def.height], [1.9, 10.6])
	_check("the vertex animation data reads", Models.vat_texture(_anim) != null, true)
	var colored := 0
	for i in mesh.get_surface_count():
		var mat := mesh.surface_get_material(i) as ShaderMaterial
		if mat == null:
			continue
		var glow: Variant = mat.get_shader_parameter("emission")
		if glow is Color and (mat.get_shader_parameter("emission_energy") as float) > 0.0:
			colored += 1
			_check("%s is not danger red" % mat.resource_name, (glow as Color).g > 0.2 or (glow as Color).b > 0.4, true)
	_check("only rot glows on it", colored, 2)
	_check("... and both lights can wax and wane", range(mesh.get_surface_count()).filter(func(i: int) -> bool:
		var mat := mesh.surface_get_material(i) as ShaderMaterial
		return mat != null and mat.resource_name.begins_with("charge")).size(), 2)


func _check_timings() -> void:
	for state: String in ["idle", "attack", "death"]:
		_check("has its own %s" % state, _anim.has_own(state), true)
	_check("it stands where it grew", [_anim.has_own("walk"), _def.speed], [false, 0.0])
	var seen := 0
	for attack: EnemyAttackDef in Content.enemy_attacks.values():
		if not attack.id.begins_with("treant_") or attack.anim == "":
			continue
		seen += 1
		_check("%s names a clip" % attack.id, _anim.clips.has(attack.anim), true)
		var clip: EnemyAnim.Clip = _anim.clips.get(attack.anim)
		if clip == null:
			continue
		_check("... which strikes with the telegraph", _anim.socket_of(attack.anim).get("time", -1.0),
			attack.windup, 0.001)
		if attack.id in ["treant_fall", "treant_roots", "treant_sink"]:
			var loop: EnemyAnim.Clip = _anim.clips.get(attack.anim + "_loop")
			var end: EnemyAnim.Clip = _anim.clips.get(attack.anim + "_end")
			_check("... loops while active", loop != null and loop.loop, true)
			if attack.id == "treant_sink":
				_check("... and does not rise from there", end, null)
			else:
				_check("... and ends in the recovery", end.duration() if end else -1.0, attack.recover, 0.05)
		else:
			_check("... and lasts until it has recovered", clip.duration(), attack.windup + attack.recover, 0.05)
	_check("every attack with a clip checked", seen, 5)


func _check_cast_anim() -> void:
	var burst: EnemyAnim.Clip = _anim.clips["burst"]
	_check("a cast starts at the clip's start", CastAnim.at(_anim, "burst", 1.6, 0.0, 0.0), [burst, 0.0])
	_check("... strikes on time", CastAnim.at(_anim, "burst", 1.6, 0.0, 1.6)[1], 1.6, 0.001)
	_check("... a longer windup stretches it", CastAnim.at(_anim, "burst", 3.2, 0.0, 1.6)[1], 0.8, 0.001)
	_check("... and it ends", CastAnim.at(_anim, "burst", 1.6, 0.0, 3.0), [])
	_check("fallen, it lies", CastAnim.at(_anim, "fall", 2.4, 6.0, 5.0)[0], _anim.clips["fall_loop"])
	_check("... then rises", CastAnim.at(_anim, "fall", 2.4, 6.0, 8.9)[0], _anim.clips["fall_end"])
	_check("... and is over it", CastAnim.at(_anim, "fall", 2.4, 6.0, 10.3), [])
	_check("a joiner sees it lie", CastAnim.at(_anim, "fall", 0.0, 3.0, 0.5)[0], _anim.clips["fall_loop"])
	_check("no clip, no cast", CastAnim.at(_anim, "nothing", 1.0, 0.0, 0.0), [])


func _setup_view() -> void:
	_view = EnemyView.new()
	_world.add_child(_view)
	_view.set_process(false)  # stepped by hand
	_view.setup(true, _world.level)
	_world.enemy_view = _view


## One enemy as the snapshots would give it: [gen, type, ..., attack counter, speed].
func _show(slot: int, id: String, attacks: int = 0, speed: float = 0.0) -> void:
	var type := 0
	var table := EnemyWorld.type_table()
	for i in table.size():
		if table[i].id == id:
			type = i
	var at := _world.boss_fight.point()
	_view.cur[slot] = [1, type, at, 0.0, 1.0, at, 0.0, 0.0, 1.0, 0, attacks, speed, 0]


func _run(seconds: float) -> void:
	for i in roundi(seconds / DT):
		_view._process(DT)


func _clip(slot: int) -> EnemyAnim.Clip:
	return (_view._poses[slot] as EnemyView.Pose).clip


## How bright the light inside the enemy in `slot` is drawn (EnemyDef.charge).
func _light(slot: int) -> float:
	var t: int = _view.cur[slot][1]
	return _view._charge(t, _view._bearing_of(t, _view.cur[slot][4]), _view.casts.casts.get(slot), _view._poses.get(slot), slot)


func _check_view() -> void:
	_show(5, "rotten_treant")
	_run(0.2)
	_check("standing, it idles", _clip(5), _anim.idle)
	_view.casts.casts[5] = EnemyCasts.make("burst", 1.6)
	_show(5, "rotten_treant", 1)  # the server counts the cast as an attack
	_run(1.0)
	_check("a cast plays its clip, not the basic attack", _clip(5), _anim.clips["burst"])
	var rest: float = _def.charge.rest[0]
	_check("... and its light rises to the blow", _light(5) > rest * 1.2, true)
	_run(2.2)
	_check("... and gives way to standing", _clip(5), _anim.idle)
	_check("... the light sunk again", _light(5), rest, rest * 0.2)
	_show(5, "rotten_treant", 2)
	_run(0.2)
	_check("a blow without a telegraph has a clip too", _clip(5), _anim.attack)
	_run(2.0)
	_view.react(5, "roar")
	_run(0.2)
	_check("a new phase: it roars", _clip(5), _anim.clips["roar"])
	_run(3.0)
	_check("... and stands again", _clip(5), _anim.idle)
	_check_bearings()

	_show(6, "golem")
	_run(0.2)
	_view.casts.casts[6] = EnemyCasts.make("slam", 1.1)
	_show(6, "golem", 1)
	_run(0.2)
	var golem := EnemyAnim.of((Content.enemies["golem"] as EnemyDef).model)
	_check("a model without the clip attacks as ever", _clip(6), golem.attack)
	_check("... and forgets the cast", _view.casts.casts.has(6), false)

	_view.die(6)
	_check("no death clip: it burns away", _view.casts.figures.map(
		func(f: EnemyCasts.Figure) -> String: return f.cast.name), [""])
	_run(EnemyBurn.MAX_TIME)
	_check("... and is gone", _view.casts.figures.size(), 0)
	_view.die(5)
	_view.die(5)
	_check("the boss leaves one body", _view.casts.figures.size(), 1)
	_run(3.0)
	_check("... drawn once, over the golem's layer", _view._layers[_view.cur[5][1]].multimesh.visible_instance_count, 1)
	_run(EnemyCasts.CORPSE_TIME)
	_check("... for a while", _view.casts.figures.size(), 0)
	_view.cur.clear()
	_view.casts.clear()


## The treant worn down (EnemyDef.bearings) and hit hard.
func _check_bearings() -> void:
	_view.jolt(5, Vector3.FORWARD, 1.0)
	_run(0.1)
	_check("a light blow does not make it reel", _clip(5), _anim.idle)
	_view.jolt(5, Vector3.FORWARD, EnemyView.STAGGER_FROM)
	_run(0.1)
	_check("a heavy one does", _clip(5), _anim.clips["stagger"])
	_run(2.0)
	_view.jolt(5, Vector3.FORWARD, EnemyView.STAGGER_FROM)
	_run(0.1)
	_check("... but not again at once", _clip(5), _anim.idle)

	_view.cur[5][4] = 0.5
	_run(0.1)
	_check("worn down, it roars", _clip(5), _anim.clips["roar"])
	_run(3.0)
	_check("... and stoops", _clip(5), _anim.clips["idle@2"])
	_view.cur[5][4] = 0.2
	_run(0.1)
	_check("nearly dead, it roars again", _clip(5), _anim.clips["roar"])
	_run(3.0)
	_check("... and can barely stand", _clip(5), _anim.clips["idle@3"])
	_view.cur[5][4] = 1.0
	_run(0.1)
	_check("healed, it stands up", _clip(5), _anim.idle)


func _check_boss_view() -> void:
	_boss_view = BossView.new()
	_world.add_child(_boss_view)
	_boss_view.set_process(false)
	_boss_view.setup(_world)
	var at := _world.boss_fight.point()
	var state := {"stage": "arriving", "def_id": "rotten_treant", "slot": -1, "phase": 0, "phases": 1, "hp": 0.0,
		"max_hp": 1.0}
	var telegraph := func(id: int, attack: String, slot: int, windup: float, active: float) -> Dictionary:
		return {"id": id, "attack": attack, "enemy": slot, "shape": Content.enemy_attacks[attack].shape,
			"points": [at], "yaw": 0.0, "radius": 5.0, "reach": 8.0, "angle": 45.0, "count": 3, "length": 30.0,
			"width": 1.2, "spin": 0.5, "beam_height": 0.7, "windup": windup, "active": active, "sound": "",
			"height": 0.8, "from": 4.5, "held": [[4, 1, at + Vector3(4.0, 5.0, 0.0)], [7, 1, at]]}
	# Telegraph first, state after, as the server sends them.
	_boss_view.add_telegraph(telegraph.call(1, "treant_arrival", -1, 2.6, 0.0))
	_boss_view.apply(state)
	_check("the boss is seen arriving", _view.casts.figures.size(), 1)
	_run(2.6)
	state = state.merged({"stage": "fight", "slot": 3, "phase": 1}, true)
	_boss_view.apply(state)
	_show(3, "rotten_treant")
	_run(0.1)
	_check("... and lands as the boss", [_view.casts.figures.size(), _clip(3)], [0, _anim.clips["arrival"]])
	_run(1.0)
	_boss_view.end_telegraphs([1])
	_boss_view.add_telegraph(telegraph.call(2, "walker_vines", 3, 1.5, 6.0))
	_show(4, "spider")
	_run(3.0)
	_check_vines()
	_boss_view.end_telegraphs([2])
	_boss_view.add_telegraph(telegraph.call(4, "treant_fall", 3, 2.4, 3.0))
	_run(3.0)
	_check("a telegraph starts the caster's clip", _clip(3), _anim.clips["fall_loop"])
	_boss_view.end_telegraphs([4])
	_run(0.1)
	_check("cut short: it rises", _clip(3), _anim.clips["fall_end"])
	_run(2.0)
	_boss_view.add_telegraph(telegraph.call(3, "walker_slam", 3, 1.35, 1.5))
	_check_wave()
	_boss_view.end_telegraphs([3])
	_view.cur.erase(4)
	# The snapshot without it may come before the news that it died.
	_view._gone[3] = _view.cur[3]
	_view.cur.erase(3)
	_boss_view.apply(state.merged({"stage": "dead"}, true))
	_check("dead, it lies there", _view.casts.figures.size(), 1)
	_boss_view.apply(state.merged({"stage": "idle", "def_id": "", "slot": -1, "phase": 0}, true))
	_check("a new run clears it", _view.casts.figures.size(), 0)


## A vine to the enemy it holds, none to one that is not there; thrown, it is let go.
func _check_vines() -> void:
	_boss_view._process(1.0)
	var entry: Dictionary = _boss_view.telegraphs[2]
	var vines: GrabVines = entry.vines
	_check("a vine for every enemy seized", vines.vines.map(func(v: GrabVines.Vine) -> bool: return v.tip != Vector3.INF),
		[true, false])
	_check("... out of the ground, thorns and all", vines._mesh.get_surface_count(), 2)
	_check("... ending round it", vines._path(vines.vines[0], 1.0)[-1].distance_to(vines.vines[0].tip) < 1.0, true)
	_boss_view.add_telegraph({"id": 9, "attack": "walker_throw", "enemy": 4, "shape": "circle", "flown": true,
		"points": [_world.boss_fight.point()], "yaw": 0.0, "radius": 3.0, "windup": 0.9, "active": 0.0, "sound": ""})
	_check("thrown, it is let go", vines.vines[0].freed >= 0.0, true)
	_boss_view._process(GrabVines.SINK + 0.1)
	_check("... and sinks back", vines._mesh.get_surface_count(), 0)
	_boss_view.end_telegraphs([9])


## The ring is drawn where the server's wave is.
func _check_wave() -> void:
	var entry: Dictionary = _boss_view.telegraphs[3]
	var wave: GroundWave = entry.wave
	_boss_view._process(1.0)
	_check("before the blow only how far it will run", wave._mesh.get_aabb().size.y < 7.0 and wave._mesh.get_aabb().size.x > 50.0, true)
	_boss_view._process(1.1)
	var r := EnemyAttacks.wave_radius(entry.data, entry.time - 1.35)
	_check("then the ring runs", wave._mesh.get_aabb().size.x * 0.5, r + 0.6, 0.1)
	_check("... past the blow", r > 4.5, true)


func _check(what: String, got: Variant, want: Variant, tolerance: float = 0.0) -> void:
	var ok: bool
	if tolerance > 0.0:
		ok = absf(float(got) - float(want)) <= tolerance
	else:
		ok = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
