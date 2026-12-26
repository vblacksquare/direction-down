extends Node
## The Last Sower (mods/core/fields_sower.gd): what its model and its definition bring, and its fight on the server: it
## arrives, the beam can be jumped and the furrows stepped off, its seed reaches who flies and comes up where it falls,
## it gets its blows phase by phase, and in the last it walks its row. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/fields_sower.gd

const SowerFx := preload("res://mods/core/fields_sower_fx.gd")
const ID := "fields_sower"
const CLIPS := ["idle", "walk", "idle@2", "walk@2", "idle@3", "walk@3", "attack", "arrival", "roar", "death", "sweep",
	"furrow", "rows", "seed", "seed_loop", "seed_end", "march", "march_loop", "march_end"]
const SOCKETS := ["sweep", "attack", "furrow", "rows", "seed", "march", "arrival"]
const ATTACKS := ["fields_arrival", "fields_sweep", "fields_furrow", "fields_seed", "fields_sprout", "fields_rows",
	"fields_march"]
const SEED := 2
const DT := 1.0 / 30.0

var _world: World
var _p: Player
var _flat := Vector3.ZERO
var _slot := -1
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("client")
	_world = World.new()
	_world.name = "World"
	add_child(_world)
	_world.setup_server(SEED)
	_world.set_physics_process(false)
	_world.set_process(false)
	_world.set_rule("enemy_mood_time", 0.0, "test")


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	set_physics_process(false)
	_check("the mods have no problems", Mods.check(), [] as Array[String])
	_p = _world._create_player(1, "T1", false, Vector3(0.0, 0.1, 0.0))
	_p.set_process(false)
	_p.set_physics_process(false)
	_check_registry()
	_find_ground()
	_check_arrival()
	_check_sweep()
	_check_furrow()
	_check_seed()
	_check_crowd_of_seeds()
	_check_phases()
	_check_march()
	print("[test] fields_sower: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check(what: String, got: Variant, want: Variant) -> void:
	var same: bool = typeof(got) == typeof(want) and got == want
	if not same:
		_failed += 1
	print("[test] %s %s%s" % ["ok  " if same else "FAIL", what, "" if same else ": got %s, want %s" % [got, want]])


func _check_registry() -> void:
	var def: EnemyDef = Content.enemies.get(ID)
	_check("it is a boss with a model, a name and a line", [def != null and not def.boss.is_empty(),
		def != null and ResourceLoader.exists(def.model), tr("ENEMY_FIELDS_SOWER") != "ENEMY_FIELDS_SOWER",
		tr("ENEMY_FIELDS_SOWER_LINE") != "ENEMY_FIELDS_SOWER_LINE"], [true, true, true, true])
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://mods/core/models/%s.anim.json" % ID))
	_check("it has its clips", CLIPS.filter(func(c: String) -> bool: return not data.clips.has(c)), [])
	_check("and its sockets", SOCKETS.filter(func(c: String) -> bool: return not data.sockets.has(c)), [])
	_check("its blows are registered, their clips and sounds too", ATTACKS.filter(func(id: String) -> bool:
		var a: EnemyAttackDef = Content.enemy_attacks.get(id)
		return a == null or (a.anim != "" and not data.clips.has(a.anim)) or (a.warn_sound != ""
			and not Content.sounds.has(a.warn_sound)) or (a.hit_sound != "" and not Content.sounds.has(a.hit_sound))), [])
	_check("its phases and lines are named", ["PHASE_FIELDS_FURROW", "PHASE_FIELDS_SHEAF", "PHASE_FIELDS_REAPING",
		"ITEM_FIELDS_BEAM_NAME", "ITEM_FIELDS_SHEAF_NAME", "ITEM_FIELDS_REAPING_NAME", "CAPTION_FIELDS_SOWER_CALL",
		"CAPTION_FIELDS_SOWER_ROAR", "CAPTION_FIELDS_SOWER_WARN", "CAPTION_FIELDS_SOWER_SPROUT"].filter(
		func(k: String) -> bool: return tr(k) == k), [])
	_check("the director never buys it", [def.bought(), Fauna.of("barren_fields").has(ID)], [false, false])


## Open level ground, 30 m every way of it.
func _find_ground() -> void:
	var level := _world.level
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for k in 60000:
		var p := Vector3(rng.randf_range(-150.0, 150.0), 0.0, rng.randf_range(-150.0, 150.0))
		p.y = level.height_at(p.x, p.z)
		var open := not level.is_water(p.x, p.z)
		for way in 8:
			for far: float in [8.0, 18.0, 30.0]:
				var q := p + Vector3.FORWARD.rotated(Vector3.UP, TAU * way / 8.0) * far
				open = open and absf(level.height_at(q.x, q.z) - p.y) < 0.5
		if open:
			_flat = p
			break
	_check("there is open level ground to fight it on", _flat != Vector3.ZERO, true)


func _place(p: Vector3) -> void:
	_p.position = p
	_p.velocity = Vector3.ZERO
	_p.effects.clear()
	_p.hp = float(_p.stats["max_health"])


func _step(seconds: float, watch: Callable = Callable()) -> void:
	for k in int(seconds / DT):
		_world.tick += 1
		_world.run_time += DT
		_world.enemies.step(DT)
		_world.enemy_roles.step(DT)
		_world.boss_fight.step(DT)
		_world.enemy_attacks.step(DT)
		_world.projectiles.step(DT)
		if watch.is_valid():
			watch.call()


## The boss on its own on the flat ground, up and doing nothing of its own accord.
func _fresh() -> void:
	_world.enemies.clear()
	_world.enemy_roles.clear()
	_world.enemy_attacks.clear()
	_world.projectiles.clear()
	_world.events.clear()
	_slot = _world.enemies.spawn(ID, _flat, {}, 1.0)
	_world.enemies.appearing[_slot] = 0.0


## One blow of its at the player, and whether it hurt them: cast now, then the seconds it takes.
func _hurts(id: String, at: Vector3, seconds: float, moved: Vector3 = Vector3.INF) -> bool:
	_fresh()
	_place(at)
	_world.enemy_attacks.cast(Content.enemy_attacks[id], _slot, _world.enemies.pos[_slot])
	if moved.is_finite():
		_place(moved)
	var full: float = _p.hp
	var hurt := [false]
	_step(seconds, func() -> void:
		hurt[0] = hurt[0] or _p.hp < full
		_p.hp = full)
	return hurt[0]


func _check_arrival() -> void:
	_world.enemies.clear()
	_place(_flat + Vector3(30.0, 0.0, 0.0))
	var fight := _world.boss_fight.call_boss(ID, _flat)
	_check("it can be called", fight >= 0, true)
	_step(5.0)
	var there := _world.boss_fight.fight(fight)
	_check("and it comes: in its first phase, with its blows", [there.get("stage", ""), there.get("phase", 0),
		_world.enemy_attacks.attacks_of(there.slot)], ["fight", 1,
		["fields_sweep", "fields_furrow", "fields_seed"] as Array[String]])
	_world.enemies.hp[there.slot] = 0.0
	Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": there.slot}, 1.0e7, "physical", 0.0, {})
	_step(0.2)


func _check_sweep() -> void:
	var near := _flat + Vector3(7.0, 0.0, 0.0)
	_check("the beam strikes who stands before it", _hurts("fields_sweep", near, 2.0), true)
	_check("... and passes under one who jumps", _hurts("fields_sweep", near, 2.0, near + Vector3(0.0, 1.6, 0.0)), false)
	_check("... and misses one who has got behind it", _hurts("fields_sweep", near, 2.0, _flat + Vector3(-7.0, 0.0, 0.0)),
		false)


func _check_furrow() -> void:
	var far := _flat + Vector3(18.0, 0.0, 0.0)
	_check("the furrow runs out to its prey", _hurts("fields_furrow", far, 2.0), true)
	_check("... which can step off it", _hurts("fields_furrow", far, 2.0, far + Vector3(0.0, 0.0, 4.0)), false)
	_check("of the three furrows, the side ones too", _hurts("fields_rows", far, 2.5,
		_flat + Vector3.RIGHT.rotated(Vector3.UP, 0.5) * 18.0), true)
	_check("... and between two of them is safe", _hurts("fields_rows", far, 2.5,
		_flat + Vector3.RIGHT.rotated(Vector3.UP, 0.25) * 18.0), false)


func _check_seed() -> void:
	var up := _flat + Vector3(20.0, 12.0, 0.0)
	_check("the seed reaches one 12 m up", _hurts("fields_seed", up, 6.0), true)
	_fresh()
	_place(_flat + Vector3(20.0, 0.0, 0.0))
	_world.enemy_attacks.cast(Content.enemy_attacks["fields_seed"], _slot, _flat)
	var came := {}
	_step(5.0, func() -> void:
		_p.hp = float(_p.stats["max_health"])
		for c: Dictionary in _world.enemy_attacks.casts:
			if c.def.id == "fields_sprout":
				came[c.telegraph.id] = c.telegraph.points[0])
	_check("where seeds fall, stalks come up", came.size() >= 5, true)
	_check("... round the one they were thrown at", came.values().filter(
		func(at: Vector3) -> bool: return at.distance_to(_flat + Vector3(20.0, 0.0, 0.0)) > 9.0), [])


## Eight players draw eight times the seed, but no more than so many clumps of stalks come of one volley.
func _check_crowd_of_seeds() -> void:
	var crowd: Array[Player] = []
	for k in range(2, 9):
		var other := _world._create_player(k, "T%d" % k, false, _flat)
		other.set_process(false)
		other.set_physics_process(false)
		crowd.append(other)
	var most := 0
	var all := {}
	var reached := 0
	for volley in 2:
		_fresh()
		_place(_flat + Vector3(20.0, 0.0, 0.0))
		for k in crowd.size():
			crowd[k].position = _flat + Vector3(20.0, 0.0, 0.0).rotated(Vector3.UP, TAU * (k + 1) / 8.0)
			crowd[k].velocity = Vector3.ZERO
		_world.enemy_attacks.cast(Content.enemy_attacks["fields_seed"], _slot, _flat)
		var came := {}
		_step(6.0, func() -> void:
			for p: Player in _world.players.values():
				p.hp = float(p.stats["max_health"])
			for c: Dictionary in _world.enemy_attacks.casts:
				if c.def.id == "fields_sprout":
					came[c.telegraph.id] = c.telegraph.points[0])
		most = maxi(most, came.size())
		all[volley] = came.size()
		reached = _world.players.values().filter(func(p: Player) -> bool: return came.values().any(
			func(at: Vector3) -> bool: return at.distance_to(p.position) < 7.0)).size()
	_check("with eight players a volley still sows no more than 18", [most <= 18, all[0] >= 12, all[1] >= 12],
		[true, true, true])
	_check("... and not all of them round one player", reached >= 5, true)
	for other: Player in crowd:
		_world.players.erase(other.peer_id)
		other.queue_free()

	var before := _world.fx_root().get_child_count()
	SowerFx.sprout(_world, {"points": [_flat], "radius": 1.5})
	var clump: Node = _world.fx_root().get_child(before)
	var drawn := clump.find_children("*", "MultiMeshInstance3D", true, false)
	if clump is MultiMeshInstance3D:
		drawn = [clump]
	_check("a clump of stalks is one draw, not a node a stalk", [drawn.size(), clump.get_child_count() <= 1,
		(drawn[0] as MultiMeshInstance3D).multimesh.instance_count if drawn.size() == 1 else 0], [1, true, 30])


func _check_phases() -> void:
	_world.enemies.clear()
	_world.enemy_attacks.clear()
	_place(_flat + Vector3(30.0, 0.0, 0.0))
	var fight := _world.boss_fight.call_boss(ID, _flat)
	_step(5.0, func() -> void: _p.hp = float(_p.stats["max_health"]))
	var slot: int = _world.boss_fight.fight(fight).slot
	_world.enemies.hp[slot] = _world.enemies.max_hp[slot] * 0.5
	_step(0.3)
	_check("worn down to half it has the three furrows", "fields_rows" in _world.enemy_attacks.attacks_of(slot), true)
	_world.enemies.hp[slot] = _world.enemies.max_hp[slot] * 0.2
	_step(0.3)
	_check("and at the end the march", ["fields_march" in _world.enemy_attacks.attacks_of(slot),
		_world.boss_fight.fight(fight).phase], [true, 3])
	Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": slot}, 1.0e7, "physical", 0.0, {})
	_step(0.2)


func _check_march() -> void:
	var far := _flat + Vector3(20.0, 0.0, 0.0)
	_fresh()
	_place(far)
	_world.enemy_attacks.cast(Content.enemy_attacks["fields_march"], _slot, _flat)
	var full: float = _p.hp
	_step(2.2)
	var e := _world.enemies
	_check("setting off hurts nobody far down the row", _p.hp, full)
	var hits := [0]
	_step(5.0, func() -> void:
		if _p.hp < full:
			hits[0] += 1
		_p.hp = full)
	_check("the share meets who stayed in the row, once", hits[0], 1)
	_check("and it has walked most of the way to them", e.pos[_slot].distance_to(_flat) > 14.0, true)
	_check("the march over, it is free again", _world.enemy_attacks.casts.size(), 0)
	_check("stepped out of the row, the march takes nothing", _hurts("fields_march", far, 7.0,
		far + Vector3(0.0, 0.0, 9.0)), false)
	# The row drawn is all it takes: a step past its end is safe, for a long row and for one cut short at once.
	_fresh()
	_place(far)
	_world.enemy_attacks.cast(Content.enemy_attacks["fields_march"], _slot, _flat)
	var long := float(_world.enemy_attacks.casts[0].telegraph.values.length)
	_check("past the end of the drawn row it takes nothing", _hurts("fields_march", far, 7.0,
		_flat + Vector3(long + 0.6, 0.0, 0.0)), false)
	_fresh()
	_place(far)
	_world.enemy_attacks.cast(Content.enemy_attacks["fields_march"], _slot, _flat)
	var t: Dictionary = _world.enemy_attacks.casts[0].telegraph
	t.values.length = 4.0  # as when the ground ends at once
	_place(_flat + Vector3(3.0, 0.0, 0.0))
	full = _p.hp
	var met := [false]
	_step(7.0, func() -> void:
		met[0] = met[0] or _p.hp < full
		_p.hp = full)
	_check("... a short one still meets who stands in it", met[0], true)
	_fresh()
	_place(far)
	_world.enemy_attacks.cast(Content.enemy_attacks["fields_march"], _slot, _flat)
	_world.enemy_attacks.casts[0].telegraph.values.length = 4.0
	_place(_flat + Vector3(5.5, 0.0, 0.0))
	full = _p.hp
	var hurt := [false]
	_step(7.0, func() -> void:
		hurt[0] = hurt[0] or _p.hp < full
		_p.hp = full)
	_check("... and nobody past it", hurt[0], false)
