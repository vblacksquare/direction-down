extends Node
## Enemies coming into the world (EnemyAppear): how long it takes, that a fresh spawn neither moves nor harms and can
## be killed, who does not play it (camp garrisons, bosses, enemies a client hears of late), what a mod sets, and how
## clients show it with and without a model's "appear" clip. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/enemy_appear.gd

const DT := 1.0 / 30.0

var _world: World
var _view: EnemyView
var _player: Player
var _at := Vector3.ZERO
var _frames := 0
var _failed := 0
var _tick := 0
var _now := 10.0
var _director_off := true


func _ready() -> void:
	Mods.load_all("server")
	# Two whose model has no "appear" clip; registered before the world, which fixes the enemy type table.
	var bare: String = Content.enemies["drowned_keeper"].model
	Content.register_enemy(EnemyDef.new({"id": "test_bare", "height": 1.9, "model": bare}, "test"))
	Content.register_enemy(EnemyDef.new({"id": "test_bare_flyer", "fly_height": 5.0, "model": bare}, "test"))
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = _director_off)
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	Settings.values = Settings.defaults()
	_at = _world.level.ground_point(_world.rng)
	_player = _world._join_player(1, "Anna", "")
	_check_times()
	_check_mod_values()
	_check_server()
	_check_shoves()
	_check_camp_and_boss()
	_check_packet()
	_view = EnemyView.new()
	_world.add_child(_view)
	_view.set_process(false)  # stepped by hand
	_view.setup(true, _world.level)
	_check_client()
	_check_client_common()
	print("[test] enemy_appear: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_times() -> void:
	for id: String in ["spider", "golem", "wisp"]:
		var def: EnemyDef = Content.enemies[id]
		var clip := EnemyAppear.clip_of(EnemyAnim.of(def.model))
		_check("%s has a clip of its own" % id, clip != null, true)
		_check("... 0.6 to 1.2 s of it, which is its time", clip != null and clip.duration() >= 0.6
			and clip.duration() <= 1.2 and EnemyAppear.time_of(def, EnemyAnim.of(def.model)) == clip.duration(), true)
	var plain := EnemyDef.new({"id": "t_plain", "height": 2.0}, "test")
	_check("without a clip: by its height", EnemyAppear.time_of(plain, null), 0.7 + 0.18 * 2.0, 0.001)
	plain.height = 9.0
	_check("... up to a limit", EnemyAppear.time_of(plain, null), 1.2, 0.001)
	_check("a boss has its own arrival", EnemyAppear.time_of(Content.enemies["rotten_treant"], null), 0.0)
	_check("walkers rise", [EnemyAppear.effect_of(plain), EnemyAppear.sound_of(plain)], ["enemy_rise", "enemy_rise"])
	_check("flyers condense", EnemyAppear.effect_of(Content.enemies["wisp"]), "enemy_condense")


func _check_mod_values() -> void:
	var none := EnemyDef.new({"id": "t_none", "appear": "none"}, "test")
	_check("appear \"none\": simply there", EnemyAppear.time_of(none, null), 0.0)
	var own := EnemyDef.new({"id": "t_own", "appear": {"time": 2.0, "effect": "gain", "sound": ""}}, "test")
	_check("a mod's own time, effect and no sound",
		[EnemyAppear.time_of(own, null), EnemyAppear.effect_of(own), EnemyAppear.sound_of(own)], [2.0, "gain", ""])
	_check("... its time holds over a model's clip",
		EnemyAppear.time_of(own, EnemyAnim.of((Content.enemies["spider"] as EnemyDef).model)), 2.0)
	_check("... and a later start of them, for a body that lands later",
		EnemyAppear.after_of(EnemyDef.new({"id": "t_drop", "appear": {"after": 0.3}}, "test")), 0.3, 0.001)
	_check("good values have no problems", EnemyAppear.problems({"time": 0.5, "effect": "", "sound": "x"}).size(), 0)
	_check("... nor does nothing at all", EnemyAppear.problems(null).size(), 0)
	for bad: Variant in [{"time": 60}, {"time": "soon"}, {"tmie": 1.0}, 3, {"effect": 1}, {"after": -1}]:
		_check("%s is reported" % [bad], EnemyAppear.problems(bad).size() > 0, true)
	_check("... and left out", EnemyAppear.read({"time": 60, "tmie": 1.0}), {})


func _check_server() -> void:
	var e := _world.enemies
	_player.teleport(_at)
	_player.hp = _player.stats.max_health
	var near := e.spawn("spider", _at + Vector3(1.0, 0.0, 0.0), {}, 1.0)
	var walker := e.spawn("army_bulwark", _world.level.clamp_inside(_at + Vector3(0.0, 0.0, 12.0)), {}, 1.0)
	var from := [e.pos[near], e.pos[walker]]
	var time := e.appearing[near]
	_check("a fresh spider is still coming", time, EnemyAppear.time_of(Content.enemies["spider"],
		EnemyAnim.of((Content.enemies["spider"] as EnemyDef).model)), 0.001)
	_step(time - 2.0 * DT)
	_check("... and does not move", [e.pos[near], e.pos[walker]], from)
	_check("... nor hurt anyone", _player.hp, _player.stats.max_health)
	var before := e.hp[walker]
	Combat.deal(_world, {"kind": "none"}, {"kind": "enemy", "id": walker}, 10.0, "pure")
	_check("... but can be hurt", e.hp[walker] < before, true)
	_step(2.5)
	_check("then it is there", [e.appearing[near], e.appearing[walker]], [0.0, 0.0])
	_check("... walks", e.pos[walker].distance_to(from[1]) > 1.0, true)
	_check("... and bites", _player.hp < _player.stats.max_health, true)
	e.clear()
	var doomed := e.spawn("golem", _at + Vector3(5.0, 0.0, 0.0), {}, 1.0)
	var alive := e.alive_count
	Combat.deal(_world, {"kind": "none"}, {"kind": "enemy", "id": doomed}, 99999.0, "pure")
	_check("one still appearing can be killed", [e.alive[doomed], e.alive_count], [0, alive - 1])
	e.clear()


func _check_shoves() -> void:
	var e := _world.enemies
	_player.teleport(_at + Vector3(30.0, 0.0, 0.0))
	var i := e.spawn("spider", _at, {}, 1.0)
	var at := e.pos[i]
	e.knock(i, Vector3(20.0, 0.0, 0.0))
	_check("not knocked, tossed or held while it appears",
		[e.toss(i, Vector3(0.0, 9.0, 0.0)), e.hold(i, at + Vector3(0.0, 3.0, 0.0), 1.0, 0.1),
		e.throw_at(i, at + Vector3(4.0, 0.0, 0.0), 1.0)], [false, false, false])
	_step(3.0 * DT)
	_check("... it stays where it came up", e.pos[i], at)
	_check("... but vines pull it out of the ground", e.pull_out(i, at + Vector3(0.0, 3.0, 0.0), 3.0, 0.2), true)
	_step(0.5)
	_check("... and lift it as it appears", e.pos[i].y > at.y + 2.0, true)
	e.settle(i)
	_check("settle(): there at once", e.appearing[i], 0.0)
	e.clear()


func _check_camp_and_boss() -> void:
	var e := _world.enemies
	var camp := {"members": [], "center": _at}
	_director_off = false
	_world.camps._recruit(camp, "golem", _at + Vector3(3.0, 0.0, 0.0), {})
	_world.camps._recruit(camp, "golem", _at + Vector3(-3.0, 0.0, 0.0), {"called": true})
	_check("a camp's garrison has been there all along", e.appearing[camp.members[0].slot], 0.0)
	_check("... those called into the fight appear", e.appearing[camp.members[1].slot] > 0.0, true)
	_director_off = true
	var boss := e.spawn("rotten_treant", _at, {}, 1.0)
	_check("a boss does not appear this way", e.appearing[boss], 0.0)
	e.clear()


func _check_packet() -> void:
	var records := []
	for fresh: bool in [false, true]:
		var bytes := EnemyCodec.encode_record(_world.level, 3, 2, 0, _at, 0.0, 1.0, 0, 0, EnemyCodec.CODE_ONE,
			EnemyCodec.CODE_ONE, fresh)
		var packet := PackedByteArray()
		packet.resize(EnemyCodec.HEADER_SIZE)
		packet.encode_u16(1, 1)
		packet.append_array(bytes)
		var decoded: Array = EnemyCodec.decode(_world.level, packet).records
		records.append([bytes.size(), decoded[0][10]])
	_check("the record says it is fresh", [records[0][1], records[1][1]], [false, true])
	_check("... at the cost of at most a byte", records[1][0] - records[0][0] <= 1, true)


## The snapshot as the server would send it now, given to the view.
func _snapshot() -> void:
	_tick += 2
	_now += 2.0 * DT
	_world.replicator.forget(1)
	_world.replicator.prepare()
	for packet in _world.replicator.packets_for(1, _player, _tick):
		_view.push(packet, _tick, _now)


func _check_client() -> void:
	var e := _world.enemies
	e.clear()
	_player.teleport(_at)
	e.spawn("spider", _at + Vector3(4.0, 0.0, 0.0), {}, 1.0)
	_snapshot()
	_check("joining: what is there, however fresh, is simply there", _view.appearances.active.size(), 0)
	_now += 1.0
	var late := e.spawn("golem", _at + Vector3(-4.0, 0.0, 0.0), {}, 1.0)
	e.settle(late)
	var fresh := e.spawn("spider", _at + Vector3(0.0, 0.0, 4.0), {}, 1.0)
	_snapshot()
	_check("heard of late but long there: not played", _view.appearances.active.has(late), false)
	_check("a fresh one is", _view.appearances.active.keys(), [fresh])
	var born: EnemyAppearView.Appearance = _view.appearances.active.get(fresh)
	if born == null:
		return
	var clip := born.clip
	_check("... with its model's clip", clip != null and clip == _view._anims[e.etype[fresh]].clips[EnemyAppear.CLIP], true)
	_run(DT * 3)
	_check("... which plays", _view._poses[fresh].clip == clip, true)
	_snapshot()
	_check("... once, whatever the snapshots go on saying", _view.appearances.active[fresh] == born
		and born.time > 0.0, true)
	_run(born.length + 0.1)
	_check("... and ends", _view.appearances.active.size(), 0)
	_check("... standing as usual", _view._poses[fresh].clip != clip, true)
	# Killed half way.
	var doomed := e.spawn("golem", _at + Vector3(0.0, 0.0, -6.0), {}, 1.0)
	_snapshot()
	_run(0.3)
	var figures := _view.casts.figures.size()
	_view.die(doomed, e.gen[doomed])
	_check("killed while appearing: it burns where it was",
		[_view.appearances.active.has(doomed), _view.casts.figures.size() - figures], [false, 1])
	_check("... without a death of its own", _view.casts.figures[-1].cast.name, "")
	e.clear()
	_view.cur.clear()
	_view.casts.clear()
	_run(DT)
	_check("nothing is left once they are gone", _view.appearances.active.size(), 0)


func _check_client_common() -> void:
	var e := _world.enemies
	_now += 1.0
	var walker := e.spawn("test_bare", _at + Vector3(4.0, 0.0, 0.0), {}, 1.0)
	var flyer := e.spawn("test_bare_flyer", _at + Vector3(-4.0, 5.0, 0.0), {}, 1.0)
	_snapshot()
	var type: int = e.etype[walker]
	var air: int = e.etype[flyer]
	_check("models without a clip appear too", _view.appearances.active.size(), 2)
	_run(DT)
	# (The headless renderer keeps no instance transforms: the body's own motion is asked instead.)
	var born: EnemyAppearView.Appearance = _view.appearances.active[walker]
	var under: Vector3 = EnemyAppearView.body(born, walker)[0]
	_check("a flyer gathers on a layer of its own", [_view.appearances.layers.has(air),
		_view._layers[air].multimesh.visible_instance_count,
		(_view.appearances.layers[air] as MultiMeshInstance3D).multimesh.visible_instance_count], [true, 0, 1])
	_run(born.length * 0.8)
	_check("a walker comes up from under the ground",
		[under.y < -1.0, is_zero_approx((EnemyAppearView.body(born, walker)[0] as Vector3).y)], [true, true])
	_check("... and a flyer is then drawn as usual", [_view._layers[air].multimesh.visible_instance_count,
		(_view.appearances.layers[air] as MultiMeshInstance3D).multimesh.visible_instance_count], [1, 0])
	e.clear()

	# One whose body lands later starts its effect and sound then, not as it spawns.
	var dropper := EnemyDef.new({"id": "t_dropper", "appear": {"time": 1.0, "after": 0.3}}, "test")
	var later := EnemyAppearView.new()
	later.heard(0.0)
	later.begin(1, 1, 0, dropper, null, Vector3.ZERO, 1.0, _view, 10.0, false)
	var entry: Array = [1]
	entry.resize(15)
	entry[14] = 1.0  # its own pace of time
	later.step(0.2, {1: entry}, 1.0)
	_check("a later start is waited for", later.of(1, 1).announce.is_valid(), true)
	later.step(0.2, {1: entry}, 1.0)
	_check("... and then comes", later.of(1, 1).announce.is_valid(), false)


func _step(seconds: float) -> void:
	for i in roundi(seconds / DT):
		_world.enemies.step(DT)


func _run(seconds: float) -> void:
	for i in roundi(seconds / DT):
		_view._process(DT)


func _check(what: String, got: Variant, want: Variant, tolerance: float = 0.0) -> void:
	var good: bool = absf(got - want) <= tolerance if tolerance > 0.0 else got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if good else "FAILED", what, got, want])
	if not good:
		_failed += 1
