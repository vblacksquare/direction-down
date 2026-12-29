extends Node
## The Warm Mire's boss (mods/core/mire_hermit.gd, docs/bosses/mire_hermit.md): one phase from full health to none,
## registered with its clips and words, and each of its blows landing and being got away from on the server: the lunge,
## the tail, the logs it throws as it walks, the mud that bursts and lies in pools, the window that draws in whoever looks
## at it, and the dive, its light going after somebody, coming up under them, or shot down. Exits with code 1 if a check
## fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/mire_hermit.gd

const ID := "ashen_coast"
const HOME := "warm_mire"
const SEED := 2
const DT := 1.0 / 30.0
const BOSS := "mire_hermit"
const LIGHT := "mire_hermit_light"
const FIGHT := ["mire_hermit_lunge", "mire_hermit_timber", "mire_hermit_bog", "mire_hermit_lure", "mire_hermit_dive"]

var _world: World
var _p: Player
var _dry := Vector3.ZERO
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("client")
	Hooks.on("level.choose", func(ctx: Dictionary) -> void:
		ctx.planet = ID
		ctx.seed = SEED)
	_world = World.new()
	_world.name = "World"
	add_child(_world)
	_world.setup_server(SEED)
	_world.set_physics_process(false)
	_world.set_process(false)
	_world.set_rule("enemy_mood_time", 0.0, "test")


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames == 3:
		_p = _world._create_player(1, "T1", false, Vector3(0.0, 0.1, 0.0))
		_p.set_process(false)
		_p.set_physics_process(false)
		_find_ground()
		_build_wall()
	if _frames != 6:  # the wall is in the physics space by now
		return
	set_physics_process(false)
	_check("the mods have no problems", Mods.check(), [] as Array[String])
	_check_registry()
	_check_one_phase()
	_check_lunge()
	_check_leads()
	_check_tail()
	_check_timber()
	_check_walks()
	_check_bog_and_pools()
	_check_lure()
	_check_dive()
	_check_choice()
	print("[test] mire_hermit: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_registry() -> void:
	var def: EnemyDef = Content.enemies.get(BOSS)
	_check("it is a boss with a model", [def != null and not def.boss.is_empty(),
		def != null and ResourceLoader.exists(def.model)], [true, true])
	_check("it comes only to the mire", [BOSS in BossFight.bosses(HOME), BOSS in BossFight.bosses(ID),
		BOSS in BossFight.bosses("")], [true, false, false])
	var anim := EnemyAnim.of(def.model)
	var wanted: Array = []
	for name: String in ["idle", "walk"]:
		wanted.append_array([name, name + "@2", name + "@3"])
	for look: String in ["", "@2", "@3"]:
		wanted.append_array(["dive%s_loop" % look, "choke%s_loop" % look, "choke%s_end" % look])
	wanted.append_array(["arrival", "death"])
	_check("it has the clips it stands, walks and holds with",
		wanted.filter(func(c: String) -> bool: return not anim.clips.has(c)), [])
	var attacks: Array = Content.enemy_attacks.values().filter(func(a: EnemyAttackDef) -> bool:
		return a.id.begins_with("mire_hermit_") and a.id != "mire_hermit_pool")
	_check("every attack and every look of it has a clip with a strike", [attacks.size(), attacks.filter(
		func(a: EnemyAttackDef) -> bool: return not anim.clips.has(a.anim) or anim.socket_of(a.anim).is_empty())
		.map(func(a: EnemyAttackDef) -> String: return a.id)], [25, []])
	var keys: Array = ["ENEMY_MIRE_HERMIT", "ENEMY_MIRE_HERMIT_LINE", "ENEMY_MIRE_HERMIT_LORE",
		"ENEMY_MIRE_HERMIT_LIGHT", "ENEMY_MIRE_HERMIT_LIGHT_LORE", "EFFECT_MIRE_MUD_NAME", "EFFECT_MIRE_MUD_DESC",
		"CAPTION_MIRE_HERMIT_LURE", "CAPTION_MIRE_HERMIT_DARK", "CAPTION_MIRE_HERMIT_RISE",
		"CAPTION_MIRE_HERMIT_CHOKE", "CAPTION_MIRE_HERMIT_LIGHT_GONE"]
	for item: String in def.boss.phases[0].items:
		keys.append_array(["ITEM_%s_NAME" % item.to_upper(), "ITEM_%s_DESC" % item.to_upper()])
	keys.append("ITEM_%s_DESC" % str(def.boss.drops.keys()[0]).to_upper())
	_check("its words are there", keys.filter(func(k: String) -> bool: return tr(k) == k), [])


## One phase: everything it has it has from the first, and being worn down changes its looks and nothing else.
func _check_one_phase() -> void:
	var def: EnemyDef = Content.enemies[BOSS]
	var phases: Array = def.boss.phases
	_check("one phase, unnamed, from full health", [phases.size(), float(phases[0].below), phases[0].has("name_key")],
		[1, 1.0, false])
	var has: Array = []
	for item: String in phases[0].items:
		has.append_array((Content.items[item] as ItemDef).enemy_attacks)
	_check("with every ability in it", FIGHT.filter(func(id: String) -> bool: return id not in has), [])
	var slot := _boss(_dry)
	var enemies := _world.enemies
	var casts := _world.enemy_attacks.casts
	_check("whole, it lunges whole", _cast("mire_hermit_lunge", slot).attack, "mire_hermit_lunge")
	for look: Array in [[2, 0.6], [3, 0.3]]:
		_world.enemy_attacks.end_casts_of(slot)
		_world.events.clear()
		_world.ready_peers[1] = true  # events are only kept for someone
		var hurt: float = enemies.hp[slot] - enemies.max_hp[slot] * float(look[1])
		Combat.deal(_world, {"kind": "player", "id": 1}, _enemy(slot), hurt, "pure", 1.0, {})
		_check("worn to look %d it breaks off into nothing" % look[0], casts.size(), 0)
		var told := str(_world.events).count("mire_hermit_splinters")
		Combat.deal(_world, {"kind": "player", "id": 1}, _enemy(slot), 1.0, "pure", 1.0, {})
		_check("... pieces of its house fly, once", [told, str(_world.events).count("mire_hermit_splinters")], [1, 1])
		_world.ready_peers.clear()
		for id: String in FIGHT:
			_check("... and %s is played by what is left" % id, _cast(id, slot).attack, "%s_%d" % [id, look[0]])
			_world.enemy_attacks.end_casts_of(slot)


func _check_lunge() -> void:
	for dodged in [false, true]:
		var slot := _boss(_dry)
		var enemies := _world.enemies
		_place(_dry + Vector3(10.0, 0.0, 0.0))
		_cast("mire_hermit_lunge", slot)
		var from := enemies.pos[slot]
		if dodged:
			_place(_dry + Vector3(10.0, 0.0, 8.0))
		var full: float = _p.hp
		_step(1.7)
		var went := enemies.pos[slot] - from
		_check("it goes down its lane", [went.x > 2.0, absf(went.z) < 1.0], [true, true])
		_check("a step off the lane and it misses" if dodged else "who stands in the lane is hit", _p.hp < full,
			not dodged)


## A hero on the run is aimed ahead of, also by the smart mind, which leads none of these shapes itself.
func _check_leads() -> void:
	for id: String in ["mire_hermit_lunge", "mire_hermit_bog"]:
		var slot := _boss(_dry)
		_place(_dry + Vector3(10.0, 0.0, -3.0))
		_step(1.0, func() -> void: _p.position.z += 4.0 * DT)
		var cast := _cast(id, slot)
		var from: Vector3 = _world.enemies.pos[slot]
		var way := PlayerMotor.aim_dir(float(cast.yaw), 0.0)
		var aimed: Vector3 = cast.points[0] if id == "mire_hermit_bog" \
			else from + way * ((_p.position.x - from.x) / way.x)
		_check("%s goes ahead of one who runs" % id, aimed.z - _p.position.z > 1.5, true)


func _check_tail() -> void:
	var slot := _boss(_dry)
	var enemies := _world.enemies
	var ahead := PlayerMotor.aim_dir(0.0, 0.0)
	enemies.yaw[slot] = 0.0
	_place(enemies.pos[slot] - ahead * 7.0)
	var full: float = _p.hp
	_step(0.3)
	var casts := _world.enemy_attacks.casts
	_check("somebody behind it: it draws its tail back",
		casts.size() == 1 and casts[0].def.id == "mire_hermit_tail", true)
	_step(1.0)
	_check("... and sweeps them", _p.hp < full, true)
	_check("... without turning round first", absf(angle_difference(enemies.yaw[slot], 0.0)) < 0.7, true)
	for where: Array in [["in front of it the tail takes nobody", ahead * 7.0],
			["a jump clears the sweep", -ahead * 7.0 + Vector3(0.0, 2.2, 0.0)]]:
		slot = _boss(_dry)
		enemies.yaw[slot] = 0.0
		_place(enemies.pos[slot] + (where[1] as Vector3))
		_cast("mire_hermit_tail", slot)
		full = _p.hp
		_step(1.2)
		_check(where[0], _p.hp < full, false)


## The logs reach whoever is up in the air, and miss whoever does not wait for them.
func _check_timber() -> void:
	for dodged in [false, true]:
		var slot := _boss(_dry)
		_place(_dry + Vector3(18.0, 12.0, 0.0))
		_cast("mire_hermit_timber", slot)
		var full: float = _p.hp
		_step(3.2, func() -> void:
			if dodged:
				_p.position.z += 12.0 * DT)
		_check("one on the move gets away from its logs" if dodged else "its logs reach one 12 m up", _p.hp < full,
			not dodged)


## Some of its blows it walks through.
func _check_walks() -> void:
	for id: String in ["mire_hermit_timber", "mire_hermit_lure"]:
		var slot := _boss(_dry)
		var enemies := _world.enemies
		enemies.yaw[slot] = -PI * 0.5  # facing +x
		_place(_dry + Vector3(30.0, 0.0, 0.0))
		_step(0.2)
		_cast(id, slot)
		var from := enemies.pos[slot]
		_step(1.0)
		_check("it walks on as it casts %s" % id, enemies.pos[slot].x - from.x > 0.7, true)


func _check_bog_and_pools() -> void:
	var slot := _boss(_dry)
	_place(_dry + Vector3(12.0, 0.0, 0.0))
	var t := _cast("mire_hermit_bog", slot)
	var points: Array = t.points
	_check("the mud bursts under the player and around",
		[points.size() >= 4, _flat((points[0] as Vector3) - _p.position) < 0.5], [true, true])
	var full: float = _p.hp
	_step(1.6)
	_check("... and takes them", _p.hp < full, true)
	_check("... and leaves a pool where each came up", _count("mire_hermit_pool"), points.size())
	_world.enemy_attacks.end_casts_of(slot)
	slot = _boss(_dry)
	_place(_dry + Vector3(12.0, 0.0, 0.0))
	points = _cast("mire_hermit_bog", slot).points
	_p.position += Vector3(0.0, 0.0, 30.0)
	full = _p.hp
	_step(2.2)
	_check("stepped off, the mud takes nobody", _p.hp < full, false)
	var at: Vector3 = points[0]
	var def: EnemyAttackDef = Content.enemy_attacks["mire_hermit_pool"]
	for i in 3:
		_world.enemy_attacks.cast(def, -1, at)
	_step(0.6)
	_place(at + Vector3(0.0, 2.0, 0.0))
	full = _p.hp
	_step(0.5)
	_check("over a pool nothing holds them", [_p.hp < full, _mudded()], [false, false])
	_place(at)
	full = _p.hp
	_step(1.5)
	var taken: float = full - _p.hp
	_check("in one the legs stick", _mudded(), true)
	_check("... and it bites about once a second, however many pools lie there: %.1f" % taken,
		taken > 4.0 and taken < 11.0, true)
	_step(8.0)
	_check("the pools drain", _count("mire_hermit_pool"), 0)
	slot = _boss(_dry)
	_place(_dry + Vector3(12.0, 0.0, 0.0))
	_cast("mire_hermit_bog", slot)
	_step(1.6)
	Combat.deal(_world, {"kind": "player", "id": 1}, _enemy(slot), 1.0e7, "pure", 1.0, {})
	_check("... and go with it", [_world.enemies.alive[slot] == 0, _count("mire_hermit_pool")], [true, 0])


## The window draws in whoever looks at it with nothing between, and nobody else.
func _check_lure() -> void:
	for case: Array in [["looking at it, one is hit and dragged towards it", Vector3(14.0, 0.0, 0.0), false, true],
			["12 m up as well", Vector3(14.0, 12.0, 0.0), false, true],
			["looking away, nothing happens", Vector3(14.0, 0.0, 0.0), true, false],
			["behind a wall, nothing happens", Vector3(0.0, 0.0, -14.0), false, false]]:
		var slot := _boss(_dry)
		var enemies := _world.enemies
		_place(_dry + (case[1] as Vector3))
		var to := enemies.pos[slot] - _p.position
		_p.yaw = atan2(-to.x, -to.z) + (PI if case[2] else 0.0)
		_cast("mire_hermit_lure", slot)
		var full: float = _p.hp
		_step(1.8)
		var towards := (enemies.pos[slot] - _p.position) * Vector3(1.0, 0.0, 1.0)
		_check(case[0], [_p.hp < full, _p.velocity.dot(towards.normalized()) > 4.0], [case[3], case[3]])


func _check_dive() -> void:
	# It does not open the fight with it.
	_clear()
	var enemies := _world.enemies
	var slot := enemies.spawn(BOSS, _dry, {"mire_hermit_lamp": 1}, 1.0)
	enemies.settle(slot)
	_place(_dry + Vector3(14.0, 0.0, 0.0))
	_step(0.3)
	var carrier: Dictionary = _world.enemy_attacks.carriers.get(slot, {})
	_check("the dark is held back at the start", float(carrier.get("cooldowns", {}).get("mire_hermit_dive", 0.0)) > 12.0,
		true)
	# Left to get there, the light brings the jaws up: who stays is taken, who leaves is not, high up too.
	for case: Array in [["who waits for the light is taken", 0.0, false, true],
			["12 m up too", 12.0, false, true],
			["who leaves the circle is not", 0.0, true, false]]:
		slot = _boss(_dry)
		_place(_dry + Vector3(14.0, case[1], 0.0))
		_cast("mire_hermit_dive", slot)
		_step(2.0)
		var under := enemies.pos[slot].y < _dry.y - 10.0
		var before := enemies.hp[slot]
		Combat.deal(_world, {"kind": "player", "id": 1}, _enemy(slot), 100.0, "pure", 1.0, {})
		_check("gone under, nothing reaches it, and its light is out on the bog",
			[under, enemies.hp[slot] == before, _lights()], [true, true, 1])
		var surface := _until_cast("mire_hermit_surface", 7.0)
		_check("the light gets to them and it comes up there",
			not surface.is_empty() and _flat((surface.points[0] as Vector3) - _p.position) < 3.5, true)
		_check("... the light gone back", _lights(), 0)
		if case[2]:
			_p.position += Vector3(0.0, 0.0, 12.0)
		var full: float = _p.hp
		_step(1.6)
		_check(case[0], _p.hp < full, case[3])
	# Shot down, the light brings it up choking.
	slot = _boss(_dry)
	_place(_dry + Vector3(14.0, 0.0, 0.0))
	var plain := _taken(slot)
	_cast("mire_hermit_dive", slot)
	_step(2.0)
	var light := _light()
	_check("its light can be shot", light >= 0, true)
	if light >= 0:
		Combat.deal(_world, {"kind": "player", "id": 1}, _enemy(light), 1.0e6, "pure", 1.0, {})
	_step(0.7)
	_check("... and it comes up choking, not snapping",
		[_count("mire_hermit_choke"), _count("mire_hermit_surface"), enemies.pos[slot].y > _dry.y - 2.0], [1, 0, true])
	_check("... open to every blow", snappedf(_taken(slot) / plain, 0.01), 1.3)
	var full: float = _p.hp
	_step(3.5)
	_check("... hurting nobody, and not for long", [_p.hp < full, snappedf(_taken(slot) / plain, 0.01)], [false, 1.0])
	# A light whose owner is no more goes out.
	slot = _boss(_dry)
	_place(_dry + Vector3(30.0, 0.0, 0.0))
	_cast("mire_hermit_dive", slot)
	_step(2.0)
	enemies.kill(slot)
	_step(1.5)
	_check("a light with no one behind it goes out", _lights(), 0)
	# A dive called off (a lost fight, a truce) does not leave it under the bog.
	slot = _boss(_dry)
	_place(_dry + Vector3(30.0, 0.0, 0.0))
	_cast("mire_hermit_dive", slot)
	_step(2.0)
	_world.enemy_attacks.end_casts_of(slot)
	_step(1.5)
	_check("a dive called off leaves it above ground, its light out",
		[enemies.pos[slot].y > _dry.y - 2.0, _lights()], [true, 0])


## How a thinking one weighs its blows.
func _check_choice() -> void:
	var slot := _boss(_dry)
	_place(_dry + Vector3(15.0, 0.0, 0.0))
	var weigh := func() -> Dictionary:
		var ctx := {"world": _world, "enemy": slot, "def_id": BOSS, "last": "", "scores": {}, "targets": {}}
		for id: String in FIGHT:
			ctx.scores[id] = 1.0
			ctx.targets[id] = 1
		Hooks.emit("boss.choose", ctx)
		return ctx.scores
	_world.enemies.yaw[slot] = -PI * 0.5
	var seen: Dictionary = weigh.call()
	_check("in the open the light is worth trying", seen["mire_hermit_lure"] > 0.0, true)
	_place(_dry + Vector3(0.0, 0.0, -14.0))  # behind the wall
	var hidden: Dictionary = weigh.call()
	_check("at one who hides it sends the light round instead",
		[hidden["mire_hermit_lure"], hidden["mire_hermit_dive"] > 1.5], [0.0, true])
	_place(_dry + Vector3(6.0, 0.0, 0.0))
	var near: Dictionary = weigh.call()
	_check("at its legs: the mud, not the light",
		[near["mire_hermit_lure"], near["mire_hermit_bog"] > 1.0], [0.0, true])
	var ready: float = near["mire_hermit_lunge"]
	_p.ability_state = {"dash": [0, 3.0]}
	_check("an ability just spent, and the jaws are worth more", weigh.call()["mire_hermit_lunge"] > ready, true)
	_p.ability_state = {}


## Steps until a cast of `id` begins; its telegraph, or nothing after `seconds`.
func _until_cast(id: String, seconds: float) -> Dictionary:
	for k in int(seconds / DT):
		for c: Dictionary in _world.enemy_attacks.casts:
			if c.def.id == id:
				return c.telegraph
		_step(DT)
	return {}


## The health it loses to a blow of 100.
func _taken(slot: int) -> float:
	var before := _world.enemies.hp[slot]
	Combat.deal(_world, {"kind": "player", "id": 1}, _enemy(slot), 100.0, "pure", 0.0, {})
	return before - _world.enemies.hp[slot]


func _count(id: String) -> int:
	return _world.enemy_attacks.casts.filter(func(c: Dictionary) -> bool: return c.def.id == id).size()


func _light() -> int:
	var e := _world.enemies
	for slot in e.size:
		if e.alive[slot] == 1 and e.defs[e.etype[slot]].id == LIGHT:
			return slot
	return -1


func _lights() -> int:
	var e := _world.enemies
	return range(e.size).filter(func(slot: int) -> bool:
		return e.alive[slot] == 1 and e.defs[e.etype[slot]].id == LIGHT).size()


func _mudded() -> bool:
	return Effects.stacks(_world, {"kind": "player", "id": 1}, "mire_mud") > 0


## A boss alone on the ground, its own behaviour and nothing of its items'.
func _boss(at: Vector3) -> int:
	_clear()
	var slot := _world.enemies.spawn(BOSS, at, {}, 1.0)
	_world.enemies.settle(slot)
	return slot


## The telegraph of an attack begun now.
func _cast(id: String, slot: int) -> Dictionary:
	_world.enemy_attacks.end_casts_of(slot)
	var begun := _world.enemy_attacks.cast(Content.enemy_attacks[id], slot, _world.enemies.pos[slot])
	_check(id + " can be cast", begun, true)
	return _world.enemy_attacks.casts.back().telegraph if begun else {"points": [Vector3.ZERO], "attack": ""}


## A spot with open, dry, even ground round it.
func _find_ground() -> void:
	var level := _world.level
	var high := float(level.tide.clock.rules.high)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for k in 20000:
		var p := Vector3(rng.randf_range(-150.0, 150.0), 0.0, rng.randf_range(-150.0, 150.0))
		p.y = level.height_at(p.x, p.z)
		var like := func(dx: float, dz: float) -> bool:
			var h := level.height_at(p.x + dx, p.z + dz)
			return h > high + 0.05 and absf(h - p.y) < 0.25
		var open: bool = like.call(14.0, 0.0) and like.call(-6.0, 0.0) and like.call(7.0, 0.0) and like.call(0.0, 4.0) \
			and like.call(0.0, -4.0) and like.call(3.0, 0.0)
		if open and not level.is_water(p.x, p.z) and p.y > high + 0.05:
			_dry = p
			break
	_check("there is open dry ground", _dry != Vector3.ZERO, true)
	var tide := level.tide
	tide.phase = TideClock.LOW
	tide.height = float(tide.clock.rules.low)


## Something to hide behind, to one side of where the fights are: 7 m along -z.
func _build_wall() -> void:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(10.0, 30.0, 1.0)
	shape.shape = box
	wall.add_child(shape)
	wall.collision_layer = 1
	_world.add_child(wall)
	wall.position = _dry + Vector3(0.0, 5.0, -7.0)


func _clear() -> void:
	_world.enemies.clear()
	_world.enemy_roles.clear()
	_world.enemy_attacks.clear()
	_world.projectiles.clear()
	_world.events.clear()


func _place(p: Vector3) -> void:
	_p.position = p
	_p.velocity = Vector3.ZERO
	_p.effects.clear()
	_p.hp = float(_p.stats["max_health"])


## Steps the enemies, as a tick of the server does; `watch` is called after each step.
func _step(seconds: float, watch: Callable = Callable()) -> void:
	for k in maxi(int(round(seconds / DT)), 1):
		_world.tick += 1
		_world.run_time += DT
		_world.enemies.step(DT)
		_world.enemy_roles.step(DT)
		_world.enemy_attacks.step(DT)
		_world.projectiles.step(DT)
		if watch.is_valid():
			watch.call()


func _enemy(slot: int) -> Dictionary:
	return {"kind": "enemy", "id": slot}


func _flat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()


func _check(what: String, got: Variant, want: Variant) -> void:
	if str(got) == str(want):
		return
	_failed += 1
	printerr("[test] mire_hermit: %s: got %s, want %s" % [what, got, want])
