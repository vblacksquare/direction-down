extends Node
## The Last Sower (mods/core/fields_sower.gd): what its model and its definition bring, and its fight on the server: one
## phase with every blow from the first, each of which lands and can be got out of; its furrows stay and slow; its seed
## reaches who flies and comes up as stalks that bar the way and can be broken by any hero; the reaping mows them and is
## wider for each; turned away from, it comes on fast; and what it leaves on the field goes with it. Exits with code 1 if a
## check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/fields_sower.gd

const Sower := preload("res://mods/core/fields_sower.gd")
const SowerFx := preload("res://mods/core/fields_sower_fx.gd")
const ID := "fields_sower"
const STALK := "fields_stalk"
const CLIPS := ["idle", "walk", "idle@2", "walk@2", "idle@3", "walk@3", "attack", "arrival", "roar", "death", "sweep",
	"furrow", "rows", "seed", "seed_loop", "seed_end", "march", "march_loop", "march_end", "harvest"]
const SOCKETS := ["sweep", "attack", "furrow", "rows", "seed", "march", "arrival", "harvest"]
const ATTACKS := ["fields_arrival", "fields_sweep", "fields_tread", "fields_furrow", "fields_open", "fields_seed",
	"fields_sprout", "fields_take_root", "fields_march", "fields_chaff", "fields_harvest"]
## What it picks among, all of it from the first second.
const OWN := ["fields_sweep", "fields_tread", "fields_furrow", "fields_seed", "fields_march"]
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
	_check_one_phase()
	_check_sweep()
	_check_tread()
	_check_furrow()
	_check_open_furrows()
	_check_seed()
	_check_crowd_of_seeds()
	_check_stalks()
	_check_march()
	_check_reaping()
	_check_moves()
	_check_unwatched()
	_check_choice()
	_check_death_clears()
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
	_check("its lines are named", ["ITEM_FIELDS_BEAM_NAME", "ITEM_FIELDS_BEAM_DESC", "EFFECT_FIELDS_MIRED_NAME",
		"EFFECT_FIELDS_MIRED_DESC", "ENTITY_FIELDS_STALK_NAME", "CAPTION_FIELDS_SOWER_CALL",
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
		_world.entities.step(DT)
		_world._run_delayed(DT)
		if watch.is_valid():
			watch.call()


## The boss on its own on the flat ground, up and doing nothing of its own accord.
func _fresh() -> void:
	_world.enemies.clear()
	_world.enemy_roles.clear()
	_world.enemy_attacks.clear()
	_world.projectiles.clear()
	_world.entities.clear(false)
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


func _whole() -> void:
	_p.hp = float(_p.stats["max_health"])


func _stalks() -> Array:
	return _world.entities.list.values().filter(func(e: Dictionary) -> bool: return e.def == STALK)


func _casts(id: String) -> Array:
	return _world.enemy_attacks.casts.filter(func(c: Dictionary) -> bool: return c.def.id == id)


## The real fight, from the arrival down to a sliver: one phase, and everything it has from the start.
func _check_one_phase() -> void:
	_world.enemies.clear()
	_place(_flat + Vector3(30.0, 0.0, 0.0))
	var fight := _world.boss_fight.call_boss(ID, _flat)
	_check("it can be called", fight >= 0, true)
	_step(5.0, _whole)
	var there := _world.boss_fight.fight(fight)
	var slot: int = there.slot
	_check("and it comes, with every blow of its at once", [there.get("stage", ""), there.get("phases", 0),
		_world.enemy_attacks.attacks_of(slot)], ["fight", 1, OWN as Array[String]])
	var seen := {}
	for share: float in [0.6, 0.3, 0.02]:
		_world.enemies.hp[slot] = _world.enemies.max_hp[slot] * share
		_step(0.3, _whole)
		seen[share] = [_world.boss_fight.fight(fight).phase, _world.enemy_attacks.attacks_of(slot).size()]
	_check("... worn down to a sliver it is the same fight", seen.values(), [[1, 5], [1, 5], [1, 5]])
	# Left to itself with somebody to fight who never falls: it uses what it has.
	_world.enemies.hp[slot] = _world.enemies.max_hp[slot] * 0.9
	var used := {}
	var around := func() -> void:
		_whole()
		for c: Dictionary in _world.enemy_attacks.casts:
			used[c.def.id] = true
	for spot: Vector3 in [Vector3(18.0, 0.0, 0.0), Vector3(5.0, 0.0, 0.0), Vector3(20.0, 12.0, 0.0),
			Vector3(14.0, 0.0, 8.0), Vector3(6.0, 0.0, -3.0), Vector3(24.0, 0.0, 0.0)]:
		for k in 3:
			_p.position = _world.enemies.pos[slot] + spot
			_step(5.0, around)
	_check("in a minute and a half it has used all five", OWN.filter(func(id: String) -> bool: return not used.has(id)), [])
	_world.enemies.hp[slot] = 0.0
	Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": slot}, 1.0e7, "physical", 0.0, {})
	_step(0.3, _whole)


func _check_sweep() -> void:
	var near := _flat + Vector3(7.0, 0.0, 0.0)
	_check("the beam strikes who stands before it", _hurts("fields_sweep", near, 2.0), true)
	_check("... and passes under one who jumps", _hurts("fields_sweep", near, 2.0, near + Vector3(0.0, 1.6, 0.0)), false)
	_check("... and misses one who has got behind it", _hurts("fields_sweep", near, 2.0, _flat + Vector3(-7.0, 0.0, 0.0)),
		false)


func _check_tread() -> void:
	var under := _flat + Vector3(-5.0, 0.0, 0.0)
	_check("the share turned underfoot catches who is at its back", _hurts("fields_tread", under, 1.6), true)
	_check("... a jump does not clear it", _hurts("fields_tread", under, 1.6, under + Vector3(0.0, 1.6, 0.0)), true)
	_check("... but getting away from its legs does", _hurts("fields_tread", under, 1.6,
		_flat + Vector3(-8.5, 0.0, 0.0)), false)


func _check_furrow() -> void:
	var far := _flat + Vector3(18.0, 0.0, 0.0)
	_check("the furrow runs out to its prey", _hurts("fields_furrow", far, 2.0), true)
	_check("... which can step off it", _hurts("fields_furrow", far, 2.0, far + Vector3(0.0, 0.0, 4.0)), false)
	_check("of the three, the side ones strike too", _hurts("fields_furrow", far, 2.0,
		_flat + Vector3.RIGHT.rotated(Vector3.UP, 0.5) * 18.0), true)
	# The knock the blow carries: towards the Sower.
	_fresh()
	_place(far)
	var push := [Vector3.ZERO]
	var note := func(ctx: Dictionary) -> void:
		if ctx.tags.get("enemy_attack", "") == "fields_furrow":
			push[0] = ctx.tags.get("knock", Vector3.ZERO)
	Hooks.on("damage.after", note)
	_world.enemy_attacks.cast(Content.enemy_attacks["fields_furrow"], _slot, _flat)
	_step(2.0, _whole)
	Hooks.off("damage.after", note)
	_check("... and whoever it catches is dragged towards it", (push[0] as Vector3).x < -10.0, true)


func _check_open_furrows() -> void:
	_fresh()
	var far := _flat + Vector3(18.0, 0.0, 0.0)
	_place(far)
	_world.enemy_attacks.cast(Content.enemy_attacks["fields_furrow"], _slot, _flat)
	_place(far + Vector3(0.0, 0.0, 4.0))
	_step(2.0, _whole)
	var mired := Effects.index_of("fields_mired")
	_check("the furrows stay open", _casts("fields_open").size(), 1)
	_place(far)
	_step(0.6, _whole)
	_check("... and slow who wades them", _p.effects.has(mired), true)
	_p.effects.clear()
	_place(far + Vector3(0.0, 1.5, 0.0))
	_step(0.6, _whole)
	_check("... not who is over them", _p.effects.has(mired), false)
	_place(far + Vector3(0.0, 0.0, 4.0))
	_step(0.6, _whole)
	_check("... nor who stands between them", _p.effects.has(mired), false)
	_step(19.0, _whole)
	_check("and they close again", _casts("fields_open").size(), 0)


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


func _check_stalks() -> void:
	# A volley over open furrows: seed goes into them and comes up to stay.
	_fresh()
	var far := _flat + Vector3(18.0, 0.0, 0.0)
	_place(far)
	_world.enemy_attacks.cast(Content.enemy_attacks["fields_furrow"], _slot, _flat)
	_step(2.0, _whole)
	_place(_flat + Vector3(0.0, 0.0, 25.0))
	_world.enemy_attacks.cast(Content.enemy_attacks["fields_seed"], _slot, _flat)
	_step(6.0, _whole)
	var grown := _stalks()
	_check("seed sown into an open furrow comes up and stays", grown.size() >= 3, true)
	var apart := true
	var in_furrows := true
	for e: Dictionary in grown:
		var rel: Vector3 = e.position - _flat
		# Within a furrow of the three: its half width off the middle line.
		in_furrows = in_furrows and [-0.5, 0.0, 0.5].any(func(a: float) -> bool:
			var way := Vector3.RIGHT.rotated(Vector3.UP, a)
			return absf(rel.x * way.z - rel.z * way.x) <= 2.0 and rel.dot(way) > 0.0)
		for other: Dictionary in grown:
			apart = apart and (other.id == e.id or e.position.distance_to(other.position) >= 2.7)
	_check("... in the furrows, with room to pass between any two", [in_furrows, apart], [true, true])
	_step(31.0, _whole)
	_check("and it withers", _stalks().size(), 0)

	# One stalk, what it does and what breaks it.
	_fresh()
	var at := _flat + Vector3(10.0, 0.0, 0.0)
	_place(_flat + Vector3(14.0, 0.1, 0.0))
	var id: int = _sower().plant(_world, _slot, at)
	_check("a stalk has health of its own, with the Sower's", [id >= 0, absf(float(_world.entities.info(id).health)
		- _world.enemies.max_hp[_slot] * 0.012) < 0.5], [true, true])
	var from := _p.position + Vector3(0.0, 0.3, 0.0)
	_check("nobody walks through it", _p.test_move(Transform3D(Basis.IDENTITY, from), Vector3(-6.0, 0.0, 0.0)), true)
	var shot := _world.shot_ray({"kind": "player", "id": 1}, _p.position + Vector3(0.0, 1.4, 0.0), Vector3.LEFT, 40.0)
	_check("a shot or a beam meets it", shot.body, Entities.ref(id))
	_p.yaw = PI * 0.5  # facing -X
	_p.position = at + Vector3(2.0, 0.1, 0.0)
	_check("a blow meets it", Entities.ref(id) in _world.melee_bodies(_p, 3.0, 60.0), true)
	Combat.deal(_world, {"kind": "player", "id": 1}, Entities.ref(id), 1.0e6, "physical", 0.0, {})
	_check("... and it breaks", _stalks().size(), 0)
	var last := -1
	for k in 14:
		last = _sower().plant(_world, _slot, _flat + Vector3(12.0 + 3.0 * k, 0.0, 6.0))
		if k < 10:
			_world.enemy_attacks.cast(Content.enemy_attacks["fields_take_root"], -1, _flat)
	_check("... and it can be told how many stand", _sower()._stalks_of(_world, _slot).size(), _stalks().size())


func _sower() -> Object:
	return (Content.enemies[ID] as EnemyDef).behavior.get_object()


func _check_march() -> void:
	var far := _flat + Vector3(20.0, 0.0, 0.0)
	_fresh()
	_place(far)
	_world.enemy_attacks.cast(Content.enemy_attacks["fields_march"], _slot, _flat)
	var full: float = _p.hp
	_step(3.2)
	var e := _world.enemies
	_check("setting off hurts nobody far down the row", _p.hp, full)
	var hits := [0]
	# Only the share's own blows: the last cut may follow.
	var share := func(ctx: Dictionary) -> void:
		if ctx.tags.get("enemy_attack", "") == "fields_march":
			hits[0] += 1
	Hooks.on("damage.after", share)
	_step(5.0, _whole)
	Hooks.off("damage.after", share)
	_check("the share meets who stayed in the row, once", hits[0], 1)
	_check("and it has walked most of the way to them", e.pos[_slot].distance_to(_flat) > 14.0, true)
	_check("the march over, only the last cut is left to fall", _world.enemy_attacks.casts.filter(
		func(c: Dictionary) -> bool: return c.def.id != "fields_harvest").size(), 0)
	_step(5.0, _whole)
	_check("and then it is free again", _world.enemy_attacks.casts.size(), 0)
	_check("stepped out of the row, the march takes nothing", _hurts("fields_march", far, 7.5,
		far + Vector3(0.0, 0.0, 9.0)), false)
	# The row drawn is all it takes: a step past its end is safe, for a long row and for one cut short at once.
	_fresh()
	_place(far)
	_world.enemy_attacks.cast(Content.enemy_attacks["fields_march"], _slot, _flat)
	var long := float(_world.enemy_attacks.casts[0].telegraph.values.length)
	_check("past the end of the drawn row it takes nothing", _hurts("fields_march", far, 7.5,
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
	var hurt := [false]
	var past := func(ctx: Dictionary) -> void:
		if ctx.tags.get("enemy_attack", "") == "fields_march":
			hurt[0] = true
	Hooks.on("damage.after", past)
	_step(7.0, _whole)
	Hooks.off("damage.after", past)
	_check("... and nobody past it", hurt[0], false)


## Three stalks stand by the way; one is broken while it creaks. The other two are mown, their chaff reaches up, and the
## last cut is the wider for them.
func _check_reaping() -> void:
	_fresh()
	var far := _flat + Vector3(20.0, 0.0, 0.0)
	_place(far)
	var spots: Array[Vector3] = [_flat + Vector3(0.0, 0.0, 9.0), _flat + Vector3(0.0, 0.0, -13.0),
		_flat + Vector3(-12.0, 0.0, 0.0)]
	var ids: Array = spots.map(func(at: Vector3) -> int: return _sower().plant(_world, _slot, at))
	_world.enemy_attacks.cast(Content.enemy_attacks["fields_march"], _slot, _flat)
	_check("the reaping shows where each stalk's chaff will fly", _casts("fields_chaff").size(), 3)
	var windups: Array = _casts("fields_chaff").map(func(c: Dictionary) -> float: return snappedf(c.telegraph.windup, 0.01))
	windups.sort()
	_check("... one after another, the nearest first", windups, [3.2, 3.35, 3.5])
	_world.entities.hurt(ids[2], 1.0e6, {"kind": "player", "id": 1})
	_check("a stalk broken in time flings nothing", _casts("fields_chaff").size(), 2)
	# Up over a stalk that is left, as the mage hangs.
	_place(spots[0] + Vector3(2.0, 9.0, 0.0))
	var hurt := [0]
	_step(3.6, func() -> void:
		if _p.hp < float(_p.stats["max_health"]):
			hurt[0] += 1
		_whole())
	_check("its chaff reaches who flies over it", hurt[0], 1)
	_place(_flat + Vector3(0.0, 0.0, 40.0))
	var wide := [0.0, -1]
	_step(6.0, func() -> void:
		_whole()
		for c: Dictionary in _casts("fields_harvest"):
			wide[0] = float(c.telegraph.values.radius) / float(c.telegraph.size)
			wide[1] = int(c.telegraph.values.reaped))
	_check("the two that stood are mown", _stalks().size(), 0)
	_check("... and the last cut is wider for them", [wide[1], snappedf(wide[0], 0.01)], [2, 9.4])
	_check("... and heavier", [Sower.harvest_share(0), Sower.harvest_share(2) > 1.3, snappedf(Sower.harvest_share(99), 0.01)],
		[1.0, true, snappedf(32.0 / 14.0, 0.01)])

	# Four stalks round one hero, all within reach of them.
	_fresh()
	var among := _flat + Vector3(0.0, 0.0, 14.0)
	_place(among)
	for by: Vector3 in [Vector3(2.0, 0.0, 0.0), Vector3(-2.0, 0.0, 0.0), Vector3(0.0, 0.0, 2.0), Vector3(0.0, 0.0, -2.0)]:
		_sower().plant(_world, _slot, among + by)
	var bursts := [0]
	var count := func(ctx: Dictionary) -> void:
		if ctx.tags.get("enemy_attack", "") == "fields_chaff":
			bursts[0] += 1
	Hooks.on("damage.after", count)
	_world.enemy_attacks.cast(Content.enemy_attacks["fields_march"], _slot, _flat)
	var shown := _casts("fields_chaff").size()
	_step(4.0, func() -> void:
		_p.position = among
		_whole())
	Hooks.off("damage.after", count)
	_check("chaff from all sides reaches one hero twice and no more", [shown, bursts[0]], [4, 2])

	var near := _flat + Vector3(7.0, 0.0, 0.0)
	var dealt: Array = []
	var note := func(ctx: Dictionary) -> void:
		if ctx.tags.get("enemy_attack", "") == "fields_harvest":
			dealt.append(float(ctx.amount))
	Hooks.on("damage.after", note)
	for reaped: int in [0, 4]:
		_fresh()
		_sower()._reaped[_slot] = reaped
		_place(near)
		_world.enemy_attacks.cast(Content.enemy_attacks["fields_harvest"], _slot, _flat)
		_step(1.8, _whole)
	Hooks.off("damage.after", note)
	_sower()._reaped.clear()
	_check("four mown stalks make the blow itself harder", [dealt.size(), dealt.size() == 2
		and is_equal_approx(snappedf(dealt[1] / dealt[0], 0.01), snappedf(24.0 / 14.0, 0.01))], [2, true])
	_check("the last cut strikes who stands by it", _hurts("fields_harvest", near, 1.8), true)
	_check("... and passes under one who jumps", _hurts("fields_harvest", near, 1.8, near + Vector3(0.0, 1.6, 0.0)), false)
	_sower()._reaped.clear()
	_check("... and with nothing mown there is room to stand farther out", _hurts("fields_harvest", _flat + Vector3(13.0, 0.0, 0.0), 1.8),
		false)


## It walks on in the light blows, and stands in the heavy.
func _check_moves() -> void:
	var gone := {}
	for id: String in ["fields_sweep", "fields_seed", "fields_furrow", "fields_tread"]:
		_fresh()
		_place(_flat + Vector3(25.0, 0.0, 0.0))
		_world.enemy_attacks.cast(Content.enemy_attacks[id], _slot, _flat)
		var from := _world.enemies.pos[_slot]
		_step(1.1, _whole)
		gone[id] = _world.enemies.pos[_slot].distance_to(from) > 0.3
	_check("it walks as it sweeps and as it sows, and stands for the furrow and the tread", gone.values(),
		[true, true, false, false])


func _check_unwatched() -> void:
	_fresh()
	# Nothing to cast: how it walks is what is looked at.
	_world.enemy_attacks.carriers.clear()
	_place(_flat + Vector3(25.0, 0.0, 0.0))
	_p.yaw = PI * 0.5  # facing -X: at it
	var slot := _slot
	_step(1.0, _whole)
	var from := _world.enemies.pos[slot]
	_step(2.0, _whole)
	var watched := _world.enemies.pos[slot].distance_to(from)
	_p.yaw = -PI * 0.5  # its back to it
	_world.enemies.pos[slot] = _flat
	_step(1.0, _whole)
	from = _world.enemies.pos[slot]
	_step(2.0, _whole)
	var turned := _world.enemies.pos[slot].distance_to(from)
	_check("watched it is slow, turned away from it is not", [watched < 5.5, turned > watched * 2.0], [true, true])
	_p.yaw = PI * 0.5
	_world.enemies.pos[slot] = _flat
	_step(0.5, _whole)
	from = _world.enemies.pos[slot]
	_step(2.0, _whole)
	_check("... and looked at again it is slow again", _world.enemies.pos[slot].distance_to(from) < 5.5, true)


## The common head's choice, moved by what the field and the hero are doing.
func _check_choice() -> void:
	_fresh()
	var weigh := func(at: Vector3) -> Dictionary:
		_place(at)
		var scores := {}
		var targets := {}
		for id: String in OWN:
			scores[id] = 1.0
			targets[id] = 1
		var ctx := {"world": _world, "enemy": _slot, "def_id": ID, "last": "", "scores": scores, "targets": targets}
		Hooks.emit("boss.choose", ctx)
		return ctx.scores
	_world.enemies.yaw[_slot] = -PI * 0.5  # facing +X
	var back: Dictionary = weigh.call(_flat + Vector3(-5.0, 0.0, 0.0))
	var off: Dictionary = weigh.call(_flat + Vector3(18.0, 0.0, 0.0))
	_check("who is at its back is for the tread", back.fields_tread > back.fields_sweep and back.fields_tread
		> off.fields_tread * 2.0, true)
	_check("with nothing sown the reaping is worth little", off.fields_march < 0.5, true)
	var up: Dictionary = weigh.call(_flat + Vector3(18.0, 12.0, 0.0))
	_check("... and none at all at one who flies over bare ground", up.fields_march < 0.15, true)
	for k in 6:
		_sower().plant(_world, _slot, _flat + Vector3(10.0 + 3.0 * k, 0.0, 8.0))
	_check("... and with the field full much", (weigh.call(_flat + Vector3(18.0, 0.0, 0.0)) as Dictionary).fields_march
		> 1.9, true)


## What it left on the field goes with it: the open furrows, the stalks and the chaff they were to fling.
func _check_death_clears() -> void:
	_fresh()
	var far := _flat + Vector3(18.0, 0.0, 0.0)
	_place(far)
	_world.enemy_attacks.cast(Content.enemy_attacks["fields_furrow"], _slot, _flat)
	_step(2.0, _whole)
	_sower().plant(_world, _slot, _flat + Vector3(0.0, 0.0, 9.0))
	_world.enemy_attacks.cast(Content.enemy_attacks["fields_march"], _slot, _flat)
	_check("there is a field to clear", [_casts("fields_open").size(), _stalks().size(), _casts("fields_chaff").size()],
		[1, 1, 1])
	_world.enemies.kill(_slot)
	_step(0.5, _whole)
	_check("it dies, and its field with it", [_casts("fields_open").size(), _stalks().size(), _casts("fields_chaff").size(),
		_casts("fields_march").size()], [0, 0, 0, 0])
