extends Node
## The planet guardian's model and its animations: a clip for everything it does, timed like the attacks in
## mods/core, and the client choosing them from the telegraphs (EnemyCasts, BossView), for any enemy with an
## animated model. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/boss_model.gd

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
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_def = Content.enemies["planet_guardian"]
	_anim = EnemyAnim.of(_def.model)
	_check("the guardian has a model of its own", _def.model.get_file(), "guardian.glb")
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
	_check("... and still low-poly", triangles < 6000, true)
	_check("stands as tall as modelled", _anim.height, _def.height, 0.05)
	_check("its collision is what it was", [_def.radius, _def.height], [2.0, 5.5])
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
	_check("glows in several colours", colored >= 4, true)


func _check_timings() -> void:
	for state: String in ["idle", "walk", "run", "attack", "roar", "death"]:
		_check("has its own %s" % state, _anim.has_own(state), true)
	var golem := EnemyAnim.of((Content.enemies["golem"] as EnemyDef).model)
	_check("the basic attack lands when it did", _anim.attack_socket().time, golem.attack_socket().time, 0.001)
	_check("... and ends before the next one", _anim.attack.duration() <= _def.attack_cooldown, true)
	_check("walks at its own speed", _def.speed < _anim.move.speed * EnemyView.RUN_FROM, true)
	_check("... and runs when enraged", _def.speed * 1.4 > _anim.move.speed * EnemyView.RUN_FROM, true)
	var seen := 0
	for attack: EnemyAttackDef in Content.enemy_attacks.values():
		if not attack.id.begins_with("guardian_"):
			continue
		seen += 1
		_check("%s names a clip" % attack.id, _anim.clips.has(attack.anim), true)
		var clip: EnemyAnim.Clip = _anim.clips.get(attack.anim)
		if clip == null:
			continue
		_check("... which strikes with the telegraph", _anim.socket_of(attack.anim).get("time", -1.0),
			attack.windup, 0.001)
		if attack.shape == "beams":
			var loop: EnemyAnim.Clip = _anim.clips.get(attack.anim + "_loop")
			var end: EnemyAnim.Clip = _anim.clips.get(attack.anim + "_end")
			_check("... loops while active", loop != null and loop.loop, true)
			_check("... and ends in the recovery", end.duration() if end else -1.0, attack.recover, 0.05)
		else:
			_check("... and lasts until it has recovered", clip.duration(), attack.windup + attack.recover, 0.05)
	_check("every guardian attack checked", seen, 7)


func _check_cast_anim() -> void:
	var slam: EnemyAnim.Clip = _anim.clips["slam"]
	_check("a cast starts at the clip's start", CastAnim.at(_anim, "slam", 1.1, 0.0, 0.0), [slam, 0.0])
	_check("... strikes on time", CastAnim.at(_anim, "slam", 1.1, 0.0, 1.1)[1], 1.1, 0.001)
	_check("... a longer windup stretches it", CastAnim.at(_anim, "slam", 2.2, 0.0, 1.1)[1], 0.55, 0.001)
	_check("... and it ends", CastAnim.at(_anim, "slam", 1.1, 0.0, 1.6), [])
	_check("beams loop while active", CastAnim.at(_anim, "beams", 1.8, 6.0, 4.0)[0], _anim.clips["beams_loop"])
	_check("... then end", CastAnim.at(_anim, "beams", 1.8, 6.0, 8.0)[0], _anim.clips["beams_end"])
	_check("... and are over", CastAnim.at(_anim, "beams", 1.8, 6.0, 8.3), [])
	_check("a joiner mid-beams sees the loop", CastAnim.at(_anim, "beams", 0.0, 3.0, 0.5)[0],
		_anim.clips["beams_loop"])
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


func _check_view() -> void:
	_show(5, "planet_guardian")
	_run(0.2)
	_check("standing, it idles", _clip(5), _anim.idle)
	_view.casts.casts[5] = EnemyCasts.make("slam", 1.1)
	_show(5, "planet_guardian", 1)  # the server counts the cast as an attack
	_run(0.5)
	_check("a cast plays its clip, not the basic attack", _clip(5), _anim.clips["slam"])
	_run(1.2)
	_check("... and gives way to standing", _clip(5), _anim.idle)
	_show(5, "planet_guardian", 2)
	_run(0.2)
	_check("a blow without a telegraph swipes", _clip(5), _anim.attack)
	_run(2.0)
	_view.react(5, "roar")
	_run(0.2)
	_check("a new phase: it roars", _clip(5), _anim.clips["roar"])
	_run(1.6)
	_show(5, "planet_guardian", 2, 4.2)
	_run(0.2)
	_check("enraged, it runs", _clip(5), _anim.clips["run"])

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
	_check("the guardian leaves one body", _view.casts.figures.size(), 1)
	_run(3.0)
	_check("... drawn once, over the golem's layer", _view._layers[_view.cur[5][1]].multimesh.visible_instance_count, 1)
	_run(EnemyCasts.CORPSE_TIME)
	_check("... for a while", _view.casts.figures.size(), 0)
	_view.cur.clear()
	_view.casts.clear()


func _check_boss_view() -> void:
	_boss_view = BossView.new()
	_world.add_child(_boss_view)
	_boss_view.set_process(false)
	_boss_view.setup(_world)
	var at := _world.boss_fight.point()
	var state := {"stage": "arriving", "def_id": "planet_guardian", "slot": -1, "phase": 0, "phases": 3, "hp": 0.0,
		"max_hp": 1.0}
	var telegraph := func(id: int, attack: String, slot: int, windup: float, active: float) -> Dictionary:
		return {"id": id, "attack": attack, "enemy": slot, "shape": Content.enemy_attacks[attack].shape,
			"points": [at], "yaw": 0.0, "radius": 5.0, "reach": 8.0, "angle": 45.0, "count": 3, "length": 30.0,
			"width": 1.2, "spin": 0.5, "beam_height": 0.7, "windup": windup, "active": active, "sound": ""}
	# Telegraph first, state after, as the server sends them.
	_boss_view.add_telegraph(telegraph.call(1, "guardian_arrival", -1, 2.5, 0.0))
	_boss_view.apply(state)
	_check("the boss is seen arriving", _view.casts.figures.size(), 1)
	_run(2.5)
	state = state.merged({"stage": "fight", "slot": 3, "phase": 1}, true)
	_boss_view.apply(state)
	_show(3, "planet_guardian")
	_run(0.1)
	_check("... and lands as the boss", [_view.casts.figures.size(), _clip(3)], [0, _anim.clips["arrival"]])
	_run(1.0)
	_boss_view.end_telegraphs([1])
	_boss_view.add_telegraph(telegraph.call(2, "guardian_beams", 3, 1.8, 6.0))
	_run(3.0)
	_check("a telegraph starts the caster's clip", _clip(3), _anim.clips["beams_loop"])
	_boss_view.end_telegraphs([2])
	_run(0.1)
	_check("beams cut short: it rises", _clip(3), _anim.clips["beams_end"])
	_run(1.0)
	_boss_view.apply(state.merged({"phase": 2}, true))
	_run(0.2)
	_check("a new phase makes it roar", _clip(3), _anim.clips["roar"])
	# The snapshot without it may come before the news that it died.
	_view._gone[3] = _view.cur[3]
	_view.cur.erase(3)
	_boss_view.apply(state.merged({"stage": "dead"}, true))
	_check("dead, it lies there", _view.casts.figures.size(), 1)
	_boss_view.apply(state.merged({"stage": "idle", "def_id": "", "slot": -1, "phase": 0}, true))
	_check("a new run clears it", _view.casts.figures.size(), 0)


func _check(what: String, got: Variant, want: Variant, tolerance: float = 0.0) -> void:
	var ok: bool
	if tolerance > 0.0:
		ok = absf(float(got) - float(want)) <= tolerance
	else:
		ok = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
