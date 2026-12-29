extends Node
## The Keeper's model, its animations and what the client draws of it: a clip for everything it does, timed like its
## attacks in mods/core/keeper.gd, the telegraphs the server really sends drawn by BossView (the dry circles of the
## ninth wave, the lamp's beam and the pilings, a whirlpool and its current, the water of each strike), its arrival and
## its going down.
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/keeper_model.gd

const DT := 1.0 / 30.0
const PLANET := "ashen_coast"
const KeeperFx := preload("res://mods/core/keeper_fx.gd")
## Every attack of the Keeper with a clip; those of LASTING go on for a while, so their clip loops and ends.
const ATTACKS := ["keeper_arrival", "keeper_claw", "keeper_anchor", "keeper_haul", "keeper_spout", "keeper_surge",
	"keeper_lamp", "keeper_flares"]
const LASTING := ["keeper_lamp", "keeper_flares"]

var _world: World
var _player: Player
var _view: EnemyView
var _boss_view: BossView
var _def: EnemyDef
var _anim: EnemyAnim
var _sent: Array = []  # telegraphs the server has made
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("server")
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	Hooks.on("level.choose", func(ctx: Dictionary) -> void: ctx.planet = PLANET)
	Hooks.on("enemy.telegraph", func(ctx: Dictionary) -> void: _sent.append(ctx.telegraph))
	_world = World.new()
	add_child(_world)
	_world.setup_server(7)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_def = Content.enemies["drowned_keeper"]
	_anim = EnemyAnim.of(_def.model)
	_check("the Keeper has a model of its own", _def.model.get_file(), "keeper.glb")
	_check("... animated", _anim != null, true)
	if _anim:
		_check_model()
		_check_timings()
		_setup_view()
		_check_views()
	print("[test] keeper_model: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_model() -> void:
	var mesh := Models.mesh(_def.model)
	var triangles := 0
	for i in mesh.get_surface_count():
		triangles += (mesh.surface_get_arrays(i)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	var treant := Models.mesh((Content.enemies["rotten_treant"] as EnemyDef).model).get_faces().size() / 3
	_check("more detailed than the Rotten Tree (%d and %d triangles)" % [triangles, treant], triangles > treant, true)
	_check("... and still low-poly", triangles < 11000, true)
	_check("stands as tall as its definition says", _anim.height, _def.height, 0.8)
	_check("... a giant: over three golems tall", _def.height > 3.0 * (Content.enemies["golem"] as EnemyDef).height, true)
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
	_check("its lamp and seams glow, little else", colored >= 1 and colored <= 4, true)


func _check_timings() -> void:
	for state: String in ["idle", "walk", "attack", "death", "roar"]:
		_check("has its own %s" % state, _anim.clips.has(state), true)
	_check("walks at its own speed", _def.speed, _anim.move.speed, 0.15)
	for id: String in ATTACKS:
		var attack: EnemyAttackDef = Content.enemy_attacks[id]
		var clip: EnemyAnim.Clip = _anim.clips.get(attack.anim)
		_check("%s names a clip" % id, clip != null, true)
		if clip == null:
			continue
		_check("... which strikes with the telegraph", _anim.socket_of(attack.anim).get("time", -1.0),
			attack.windup, 0.001)
		if id in LASTING:
			var loop: EnemyAnim.Clip = _anim.clips.get(attack.anim + "_loop")
			var end: EnemyAnim.Clip = _anim.clips.get(attack.anim + "_end")
			_check("... loops while active", loop != null and loop.loop, true)
			_check("... and ends in the recovery", end.duration() if end else -1.0, attack.recover, 0.15)
		else:
			_check("... and lasts until it has recovered", clip.duration(), attack.windup + attack.recover, 0.15)


func _setup_view() -> void:
	_view = EnemyView.new()
	_world.add_child(_view)
	_view.set_process(false)  # stepped by hand
	_view.setup(true, _world.level)
	_world.enemy_view = _view
	_boss_view = BossView.new()
	_world.add_child(_boss_view)
	_boss_view.set_process(false)
	_boss_view.setup(_world)
	_world.tracks = GroundTracks.new()  # without it no strike is shown
	_world.add_child(_world.tracks)
	_world.tracks.setup(_world)
	_player = Player.new()
	_player.setup(_world, 1, "p1", false, false)
	_world.get_node("Players").add_child(_player)
	_world.players[1] = _player
	_player.hp = _player.stats.max_health
	_player.alive = true
	_player.set_physics_process(false)


## One enemy as the snapshots would give it: [gen, type, ..., attack counter, speed].
func _show(slot: int, at: Vector3, attacks: int = 0) -> void:
	var type := 0
	var table := EnemyWorld.type_table()
	for i in table.size():
		if table[i].id == _def.id:
			type = i
	_view.cur[slot] = [1, type, at, 0.0, 1.0, at, 0.0, 0.0, 1.0, 0, attacks, 0.0, 0]


func _run(seconds: float) -> void:
	for i in roundi(seconds / DT):
		_view._process(DT)
		_boss_view._process(DT)


func _clip(slot: int) -> EnemyAnim.Clip:
	return (_view._poses[slot] as EnemyView.Pose).clip


func _meshes() -> Array:
	return _boss_view.find_children("*", "MeshInstance3D", true, false)


func _check_views() -> void:
	var fight := _world.boss_fight
	var at := fight.point()
	_player.position = at + Vector3(3.0, 0.0, 0.0)
	_player.position.y = _world.level.height_at(_player.position.x, _player.position.z)
	_check("the player is told whose lamp they light", tr(_def.name_key) in _boss_view.prompt(_player), true)
	_check("activated", fight.try_activate(_player), true)
	var arrival: Dictionary = _sent[-1]
	_boss_view.add_telegraph(arrival)
	var state := {"stage": "arriving", "def_id": _def.id, "slot": -1, "phase": 0, "phases": 1, "hp": 0.0,
		"max_hp": 1.0}
	_boss_view.apply(state)
	_check("the Keeper is seen coming up", _view.casts.figures.size(), 1)
	_run(float(arrival.windup) + 0.1)
	_boss_view.end_telegraphs([arrival.id])
	_check("... with water thrown up round it", _world.fx_root().get_child_count() > 0, true)
	for i in roundi(5.0 / NetConst.PHYS_DT):
		_world._server_tick(NetConst.PHYS_DT)
		if fight.stage == "fight":
			break
	_check("it is there", fight.stage, "fight")
	var slot := fight.slot
	_boss_view.apply(state.merged({"stage": "fight", "slot": slot, "phase": 1}, true))
	at = _world.enemies.pos[slot]
	_show(slot, at)
	_run(0.1)
	_world.enemy_attacks.end_casts()

	var counter := 1
	for id: String in ATTACKS.slice(1):
		var attack: EnemyAttackDef = Content.enemy_attacks[id]
		var before := _meshes().size()
		_check("%s is cast" % id, _world.enemy_attacks.cast(attack, slot, at), true)
		var t: Dictionary = _sent[-1]
		_boss_view.add_telegraph(t)
		counter += 1
		_show(slot, at, counter)
		_run(0.2)
		_check("... its clip plays", _clip(slot), _anim.clips[attack.anim])
		_check("... and something is drawn", _meshes().size() > before, true)
		match id:
			"keeper_surge":
				var cut := _meshes().filter(func(m: MeshInstance3D) -> bool: return m.material_override is ShaderMaterial)
				_check("... its red leaves the dry circles out", [(t.safe as Array).size() >= 3, cut.size() > 0], [true, true])
			"keeper_lamp":
				var light := _boss_view.find_child("Searchlight", true, false)
				_check("... its beam", light != null, true)
				if light:
					light.draw_at(0.5)
					_check("... lies where it will begin, not yet burning", [light._marks.visible, light._shaft.visible],
						[true, false])
					light.draw_at(float(t.windup) + 0.5)
					_check("... then burns", [light._marks.visible, light._shaft.visible], [false, true])
		var effects := _world.fx_root().get_child_count()
		_run(float(t.windup))
		if attack.strike_view.is_valid():
			_check("... its strike is seen", _world.fx_root().get_child_count() > effects, true)
		if id in LASTING:
			_check("... and it loops while it lasts", _clip(slot), _anim.clips[attack.anim + "_loop"])
		_boss_view.end_telegraphs([t.id])
		_world.enemy_attacks.end_casts()
		_run(3.0)
		_check("... then it stands again", _clip(slot), _anim.idle)

	_check_pool(at)
	_check_piling()
	var drawn := _world.fx_root().get_child_count()
	_view._gone[slot] = _view.cur[slot]
	_view.cur.erase(slot)
	_boss_view.apply(state.merged({"stage": "dead", "slot": slot, "phase": 1}, true))
	_check("dead, its body plays its going down", _view.casts.figures.size(), 1)
	_check("... and the sea is left to close over it",
		_def.death_view.call(_world, {"position": at, "def_id": _def.id}), false)
	_check("... drawn so far", _world.fx_root().get_child_count() >= drawn, true)


func _check_pool(at: Vector3) -> void:
	var before := _meshes().size()
	var middle := at + Vector3(0.0, 0.0, 14.0)
	_world.enemy_attacks.cast(Content.enemy_attacks.keeper_pool, -1, middle)
	var t: Dictionary = _sent[-1]
	_boss_view.add_telegraph(t)
	_run(float(t.windup) + 0.1)
	_check("a whirlpool is drawn", _meshes().size() > before, true)
	var pull := _boss_view.current_at(middle + Vector3(3.0, 0.0, 0.0))
	_check("... and the client is carried as the server carries", pull.x < -0.5, true)
	_boss_view.end_telegraphs([t.id])
	_world.enemy_attacks.end_casts()


## A solid of the Keeper's is drawn as its timbers, any other is left to the game.
func _check_piling() -> void:
	var node := Node3D.new()
	add_child(node)
	var ctx := {"world": _world, "node": node, "cancel": false,
		"solid": {"id": 1, "size": Vector3(2.6, 5.0, 2.6), "data": {"keeper": "piling"}}}
	KeeperFx.draw_piling(ctx)
	_check("a piling is drawn as timbers", [ctx.cancel, node.find_children("*", "MeshInstance3D", true, false).size() > 5],
		[true, true])
	var other := {"world": _world, "node": node, "cancel": false, "solid": {"id": 2, "size": Vector3.ONE, "data": {}}}
	KeeperFx.draw_piling(other)
	_check("... and nothing else is taken for one", other.cancel, false)
	node.free()


func _check(what: String, got: Variant, want: Variant, tolerance: float = 0.0) -> void:
	var ok: bool
	if tolerance > 0.0:
		ok = absf(float(got) - float(want)) <= tolerance
	else:
		ok = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
