extends Node
## The Warm Mire's boss (mods/core/mire_hermit.gd): registered with its model, clips and words and coming only there, and
## each of its blows doing its thing on the server: the lunge carries it down the lane, the tail takes whoever stands
## behind and nobody in front, the logs reach a player in the air, the bog bursts under feet, its lights go where the
## players are, and passing into a phase it tears its house apart and plays that house from then on. Exits with code 1
## if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/mire_hermit.gd

const ID := "ashen_coast"
const HOME := "warm_mire"
const SEED := 2
const DT := 1.0 / 30.0
const BOSS := "mire_hermit"

var _world: World
var _p: Player
var _flats := Vector3.ZERO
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
	if _frames != 3:
		return
	set_physics_process(false)
	_check("the mods have no problems", Mods.check(), [] as Array[String])
	_p = _world._create_player(1, "T1", false, Vector3(0.0, 0.1, 0.0))
	_p.set_process(false)
	_p.set_physics_process(false)
	_check_registry()
	_find_ground()
	_sea(TideClock.LOW)
	_check_lunge()
	_check_tail()
	_check_timber()
	_check_bog_and_lights()
	_check_phases()
	print("[test] mire_hermit: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_registry() -> void:
	var def: EnemyDef = Content.enemies.get(BOSS)
	_check("it is a boss with a model", [def != null and not def.boss.is_empty(),
		def != null and ResourceLoader.exists(def.model)], [true, true])
	_check("it comes only to the mire", [BOSS in BossFight.bosses(HOME), BOSS in BossFight.bosses(ID),
		BOSS in BossFight.bosses("")], [true, false, false])
	var anim := EnemyAnim.of(def.model)
	_check("standing and walking have a clip for every look of its house",
		["idle", "idle@2", "idle@3", "walk", "walk@2", "walk@3", "arrival", "death"].filter(
		func(c: String) -> bool: return not anim.clips.has(c)), [])
	var attacks: Array = Content.enemy_attacks.values().filter(
		func(a: EnemyAttackDef) -> bool: return a.id.begins_with("mire_hermit_"))
	_check("it has attacks", attacks.size() >= 12, true)
	_check("every attack and twin has a clip with a strike", attacks.filter(
		func(a: EnemyAttackDef) -> bool: return not anim.clips.has(a.anim) or anim.socket_of(a.anim).is_empty())
		.map(func(a: EnemyAttackDef) -> String: return a.id), [])
	var keys: Array = ["ENEMY_MIRE_HERMIT", "ENEMY_MIRE_HERMIT_LINE", "ENEMY_MIRE_HERMIT_LORE"]
	for phase: Dictionary in def.boss.phases:
		keys.append(phase.name_key)
		for item: String in phase.items:
			keys.append("ITEM_%s_NAME" % item.to_upper())
	keys.append("ITEM_%s_DESC" % str(def.boss.drops.keys()[0]).to_upper())
	_check("its words are there", keys.filter(func(k: String) -> bool: return tr(k) == k), [])


## The lunge: the lane is hit and the body goes down it.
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


## The tail: cast by itself at whoever gets behind it, and nothing to whoever is in front.
func _check_tail() -> void:
	var slot := _boss(_dry)
	var enemies := _world.enemies
	var ahead := PlayerMotor.aim_dir(0.0, 0.0)
	enemies.yaw[slot] = 0.0
	_place(enemies.pos[slot] - ahead * 7.0)
	var full: float = _p.hp
	_step(0.3)
	var casts := _world.enemy_attacks.casts
	var swept: bool = casts.size() == 1 and casts[0].def.id == "mire_hermit_tail"
	_check("somebody behind it: it draws its tail back", swept, true)
	_step(1.0)
	_check("... and sweeps them", _p.hp < full, true)
	_check("... without turning round first", absf(angle_difference(enemies.yaw[slot], 0.0)) < 0.7, true)
	slot = _boss(_dry)
	enemies.yaw[slot] = 0.0
	_place(enemies.pos[slot] + ahead * 7.0)
	_cast("mire_hermit_tail", slot)
	enemies.yaw[slot] = 0.0
	full = _p.hp
	_step(1.2)
	_check("in front of it the tail takes nobody", _p.hp < full, false)


## The logs reach whoever is up in the air.
func _check_timber() -> void:
	var slot := _boss(_dry)
	_place(_dry + Vector3(18.0, 12.0, 0.0))
	_cast("mire_hermit_timber", slot)
	var shots := [0]
	_step(2.2, func() -> void: shots[0] = maxi(shots[0], _world.projectiles.count))
	_check("it throws its logs at one in the air", shots[0] > 0, true)


func _check_bog_and_lights() -> void:
	var slot := _boss(_dry)
	_place(_dry + Vector3(12.0, 0.0, 0.0))
	var t := _cast("mire_hermit_bog", slot)
	_check("the mud bursts under the player and around", [(t.points as Array).size() >= 4,
		_flat((t.points[0] as Vector3) - _p.position) < 0.5], [true, true])
	var full: float = _p.hp
	_step(1.6)
	_check("... and takes them", _p.hp < full, true)
	slot = _boss(_dry)
	_place(_dry + Vector3(12.0, 9.0, 0.0))
	t = _cast("mire_hermit_lights", slot)
	_check("a light goes to where the player is, up in the air", (t.points[0] as Vector3).distance_to(_p.position) < 0.5,
		true)
	full = _p.hp
	_step(2.3)
	_check("... and bursts there", _p.hp < full, true)


## Worn down it tears its house apart, once a phase, and every blow after is played by what is left.
func _check_phases() -> void:
	var slot := _boss(_dry)
	var enemies := _world.enemies
	_place(_dry + Vector3(12.0, 0.0, 0.0))
	var casts := _world.enemy_attacks.casts
	_check("whole, it lunges whole", _cast("mire_hermit_lunge", slot).attack, "mire_hermit_lunge")
	for look: Array in [[2, 0.6], [3, 0.3]]:
		var hurt: float = enemies.hp[slot] - enemies.max_hp[slot] * float(look[1])
		Combat.deal(_world, {"kind": "player", "id": 1}, _enemy(slot), hurt, "pure", 1.0, {})
		_check("passing into phase %d it breaks off what it was at and tears its house apart" % look[0],
			casts.map(func(c: Dictionary) -> String: return c.def.id), ["mire_hermit_break%d" % look[0]])
		Combat.deal(_world, {"kind": "player", "id": 1}, _enemy(slot), 1.0, "pure", 1.0, {})
		_check("... once", casts.size(), 1)
		_step(2.6)
		_world.enemy_attacks.end_casts_of(slot)
		_check("... and lunges with that house", _cast("mire_hermit_lunge", slot).attack,
			"mire_hermit_lunge_%d" % look[0])
		_world.enemy_attacks.end_casts_of(slot)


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


## A spot under the water with open ground round it, and one above it.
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
			return h < high - 0.4 if p.y < high - 0.4 else h > high + 0.05 and absf(h - p.y) < 0.25
		var open: bool = like.call(14.0, 0.0) and like.call(-6.0, 0.0) and like.call(7.0, 0.0) and like.call(0.0, 4.0) \
			and like.call(0.0, -4.0) and like.call(3.0, 0.0)
		if not open or level.is_water(p.x, p.z):
			continue
		if p.y < high - 0.4 and _flats == Vector3.ZERO:
			_flats = p
		elif p.y > high + 0.05 and _dry == Vector3.ZERO:
			_dry = p
		if _flats != Vector3.ZERO and _dry != Vector3.ZERO:
			break
	_check("there is open ground under water and open ground that is not", [_flats != Vector3.ZERO, _dry != Vector3.ZERO],
		[true, true])


func _sea(phase: String) -> void:
	var tide := _world.level.tide
	tide.phase = phase
	tide.height = float(tide.clock.rules.high if phase == TideClock.HIGH else tide.clock.rules.low)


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
	for k in int(seconds / DT):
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
