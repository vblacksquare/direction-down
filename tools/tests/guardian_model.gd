extends Node
## The Guardian's model, its animations and what the client draws of it: a clip for everything it does, timed like its
## attacks in mods/core/guardian.gd, the telegraphs the server really sends drawn by BossView with every warning and
## strike of guardian_fx.gd, its arrival and its death. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/guardian_model.gd

const Guardian := preload("res://mods/core/guardian.gd")
const GuardianFx := preload("res://mods/core/guardian_fx.gd")

const DT := 1.0 / 30.0
## Every attack of the Guardian that it plays a clip for; the furnace last, whose clip loops and ends.
const ATTACKS := ["guardian_arrival", "guardian_lash", "guardian_hurl", "guardian_leap", "guardian_chains",
	"guardian_toll", "guardian_furnace"]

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
	Hooks.on("enemy.telegraph", func(ctx: Dictionary) -> void: _sent.append(ctx.telegraph))
	_world = World.new()
	add_child(_world)
	_world.setup_server(7)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_def = Content.enemies["guardian"]
	_anim = EnemyAnim.of(_def.model)
	_check("the Guardian has a model of its own", _def.model.get_file(), "guardian.glb")
	_check("... animated", _anim != null, true)
	if _anim:
		_check_model()
		_check_timings()
		_setup_view()
		_check_views()
	print("[test] guardian_model: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_model() -> void:
	var mesh := Models.mesh(_def.model)
	var triangles := mesh.get_faces().size() / 3
	var keeper := Models.mesh((Content.enemies["drowned_keeper"] as EnemyDef).model).get_faces().size() / 3
	_check("the most detailed of the bosses (%d and %d triangles)" % [triangles, keeper], triangles > keeper, true)
	_check("... and still low-poly (%d)" % triangles, triangles < 16000, true)
	_check("drawn as much bigger than it was made as its looks expect", _def.height / _anim.height, GuardianFx.SCALE,
		0.02)
	_check("... a giant: far over the Keeper",
		_def.height > 1.5 * (Content.enemies["drowned_keeper"] as EnemyDef).height, true)
	_check("the vertex animation data reads", Models.vat_texture(_anim) != null, true)


func _check_timings() -> void:
	for state: String in ["idle", "walk", "attack", "death", "arrival"]:
		_check("has its own %s" % state, _anim.clips.has(state), true)
	for id: String in ATTACKS:
		var attack: EnemyAttackDef = Content.enemy_attacks[id]
		var clip: EnemyAnim.Clip = _anim.clips.get(attack.anim)
		_check("%s names a clip" % id, clip != null, true)
		if clip == null:
			continue
		_check("... which strikes with the telegraph", _anim.socket_of(attack.anim).get("time", -1.0),
			attack.windup, 0.001)
		if id == "guardian_furnace":  # it lasts after its blow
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
	# This planet does not expect it, and its animation would come from a thread a moment later: all here is one frame.
	for type: int in _view._unloaded.keys():
		if _view._defs[type].id == _def.id:
			_view._load_animation(type)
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


func _meshes() -> int:
	return _boss_view.find_children("*", "MeshInstance3D", true, false).size()


func _check_views() -> void:
	var fight := _world.boss_fight
	var at := fight.point()
	_player.position = at + Vector3(3.0, 0.0, 0.0)
	_player.position.y = _world.level.height_at(_player.position.x, _player.position.z)
	_check("called", fight.activate({"kind": "none", "id": 0}, "guardian"), true)
	var arrival: Dictionary = _sent[-1]
	_boss_view.add_telegraph(arrival)
	var state := {"stage": "arriving", "def_id": _def.id, "slot": -1, "phase": 0, "phases": 3, "hp": 0.0,
		"max_hp": 1.0}
	_boss_view.apply(state)
	_check("it is seen coming up", _view.casts.figures.size(), 1)
	_run(float(arrival.windup) + 0.1)
	_boss_view.end_telegraphs([arrival.id])
	_check("... with the square thrown up round it", _world.fx_root().get_child_count() > 0, true)
	for i in roundi(8.0 / NetConst.PHYS_DT):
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
		var before := _meshes()
		_check("%s is cast" % id, _world.enemy_attacks.cast(attack, slot, at), true)
		if _world.enemy_attacks.casts.is_empty():
			continue
		var t: Dictionary = _sent[-1]
		_boss_view.add_telegraph(t)
		counter += 1
		_show(slot, at, counter)
		_run(0.2)
		_check("... its clip plays", _clip(slot), _anim.clips[attack.anim])
		if attack.shape != "summon":
			_check("... and something is drawn", _meshes() > before, true)
		var effects := _world.fx_root().get_child_count()
		_run(float(t.windup))
		if attack.strike_view.is_valid():
			_check("... its strike is seen", _world.fx_root().get_child_count() > effects, true)
		if id == "guardian_chains":
			_check_lying()
		if id == "guardian_furnace":
			_check_wall(t)
		if id == "guardian_furnace":  # it lasts after its blow
			_check("... and it loops while it lasts", _clip(slot), _anim.clips[attack.anim + "_loop"])
		_boss_view.end_telegraphs([t.id])
		_world.enemy_attacks.end_casts()
		ModTimers.advance(20.0)
		_run(3.0)
		_check("... then it stands again", _clip(slot), _anim.idle)

	_view._gone[slot] = _view.cur[slot]
	_view.cur.erase(slot)
	_boss_view.apply(state.merged({"stage": "dead", "slot": slot, "phase": 3}, true))
	_check("dead, its body plays its going down", _view.casts.figures.size(), 1)
	_check("... drawn as usual under what its death adds",
		_def.death_view.call(_world, {"position": at, "def_id": _def.id, "yaw": 0.0}), false)


## The chains fall and the server lays them down: links are drawn along them, for as long as they lie.
func _check_lying() -> void:
	while _world.enemy_attacks.casts[0].time > 0.0:
		_world.enemy_attacks.step(NetConst.PHYS_DT)
	var lying: Dictionary = _sent[-1]
	_check("... and they are left lying", lying.attack, "guardian_strung")
	var before := _boss_view.find_children("*", "MultiMeshInstance3D", true, false).size()
	_boss_view.add_telegraph(lying)
	_check("... drawn as links of iron", _boss_view.find_children("*", "MultiMeshInstance3D", true, false).size(),
		before + 1)
	_boss_view.end_telegraphs([lying.id])


## The wall of the furnace stands once its warning is over, and is stopped near the ground by the slabs.
func _check_wall(t: Dictionary) -> void:
	var walls := _boss_view.find_children("*", "Node3D", true, false).filter(func(n: Node) -> bool:
		return n.has_method("_curtain"))
	_check("... a wall of fire with it", walls.size(), 1)
	if walls.is_empty():
		return
	var wall: Node3D = walls[0]
	wall._process(float(t.windup) + 0.6 - float(wall._time))
	var standing := wall.get_children().filter(func(n: Node) -> bool: return n is MeshInstance3D and n.visible)
	_check("... standing once it opens (%d pieces)" % standing.size(), standing.size() > 8, true)
	var box: Array = t.cover[0]
	var origin: Vector3 = t.points[0]
	var way := Vector2((box[0] as Vector3).x - origin.x, (box[0] as Vector3).z - origin.z)
	_check("... low behind a slab it does not come", wall._reach(origin, way.normalized()) < way.length(), true)


func _check(what: String, got: Variant, want: Variant, tolerance: float = 0.0) -> void:
	var ok: bool
	if tolerance > 0.0:
		ok = absf(float(got) - float(want)) <= tolerance
	else:
		ok = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
