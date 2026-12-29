extends Node
## The creatures of the Great Roots: registered, their models and clips there, at home on their planet; the shaggy
## thicket turns slowly, covers its front, holds with roots that can be jumped and sweeps; the long-eared rootling
## crouches and leaps at whoever looks away and springs back, and alone gets behind a thicket. Exits with code 1 if a
## check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/roots_fauna.gd

const ID := "great_roots"
const CLIPS := {
	"roots_shaggy": ["idle", "idle@2", "move", "move@2", "attack", "roots", "roar", "appear", "death"],
	"roots_imp": ["idle", "move", "attack", "crouch", "appear", "death"],
}
const SOCKETS := {"roots_shaggy": ["strike", "plant"], "roots_imp": ["strike", "spring"]}
const SEED := 2
const DT := 1.0 / 30.0
const HERO := {"kind": "player", "id": 1}

var _world: World
var _p: Player
var _flat := Vector3.ZERO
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
	_world.ready_peers[1] = true  # events are only kept for someone


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	set_physics_process(false)
	_check("the mods have no problems", Mods.check(), [] as Array[String])
	_p = _world._create_player(1, "T1", false, Vector3(0.0, 0.1, 0.0))
	_p.set_process(false)
	_p.set_physics_process(false)
	_find_ground()
	_check_registry()
	_check_models()
	_check_shield()
	_check_roots()
	_check_sweep()
	_check_shedding()
	_check_pounce()
	_check_cover()
	_check_pair()
	print("[test] roots_fauna: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_registry() -> void:
	for id: String in CLIPS:
		var def: EnemyDef = Content.enemies.get(id)
		_check(id + " is a creature with a model, a name and a line", [def != null and def.faction == "fauna",
			def != null and ResourceLoader.exists(def.model), tr("ENEMY_" + id.to_upper()) != "ENEMY_" + id.to_upper(),
			tr("ENEMY_%s_LORE" % id.to_upper()) != "ENEMY_%s_LORE" % id.to_upper()], [true, true, true, true])
	_check("both live on their planet and nowhere by their own weight", [Fauna.of(ID).get("roots_shaggy", 0.0) > 0.0,
		Fauna.of(ID).get("roots_imp", 0.0) > 0.0, Fauna.of("ashen_coast").has("roots_imp"), Content.enemies["roots_imp"].weight],
		[true, true, false, 0.0])
	_check("the hold and the captions have names", ["EFFECT_ROOTS_HELD_NAME", "CAPTION_ROOTS_SWING",
		"CAPTION_ROOTS_CREAK", "CAPTION_ROOTS_HISS"].filter(func(k: String) -> bool: return tr(k) == k), [])


func _check_models() -> void:
	for id: String in CLIPS:
		var path: String = (Content.enemies[id] as EnemyDef).model.get_basename() + ".anim.json"
		var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		var missing: Array = CLIPS[id].filter(func(c: String) -> bool: return not meta.clips.has(c))
		missing.append_array(SOCKETS[id].filter(func(s: String) -> bool: return not meta.sockets.has(s)))
		_check(id + " has its clips and sockets", missing, [])


## The most level spot near the middle of the map.
func _find_ground() -> void:
	var level := _world.level
	var best := INF
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for k in 600:
		var p := Vector3(rng.randf_range(-60.0, 60.0), 0.0, rng.randf_range(-60.0, 60.0))
		p.y = level.height_at(p.x, p.z)
		var rough := 0.0
		for dx: float in [-9.0, -4.0, 0.0, 4.0, 9.0]:
			for dz: float in [-9.0, -4.0, 0.0, 4.0, 9.0]:
				rough = maxf(rough, absf(level.height_at(p.x + dx, p.z + dz) - p.y))
		if rough < best and not level.is_water(p.x, p.z):
			best = rough
			_flat = p


func _clear() -> void:
	_world.enemies.clear()
	_world.enemy_roles.clear()
	_world.enemy_attacks.clear()
	_world.projectiles.clear()
	_world.events.clear()


## Puts the player down at `p`, whole, looking towards `look_at`.
func _place(p: Vector3, look_at: Vector3) -> void:
	_p.position = p
	_p.velocity = Vector3.ZERO
	_p.effects.clear()
	_p.hp = float(_p.stats["max_health"])
	_p.yaw = PlayerMotor.yaw_to(p, look_at)


func _at(dx: float, dz: float) -> Vector3:
	var p := _flat + Vector3(dx, 0.0, dz)
	p.y = _world.level.height_at(p.x, p.z)
	return p


## Spawns one looking towards `towards`.
func _spawn(id: String, at: Vector3, towards: Vector3) -> int:
	var slot := _world.enemies.spawn(id, at, {}, 1.0)
	_world.enemies.yaw[slot] = PlayerMotor.yaw_to(at, towards)
	return slot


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


## Lets it come into the world: it stands and does nothing while its `appear` plays.
func _born(slot: int) -> void:
	while _world.enemies.appearing[slot] > 0.0:
		_step(DT)


func _held() -> bool:
	return Effects.stacks(_world, HERO, "roots_held") > 0


func _off(slot: int) -> float:
	var to := _p.position - _world.enemies.pos[slot]
	return Vector2(to.x, to.z).length()


## What one blow of 40 from the player takes off the thicket.
func _blow(slot: int) -> float:
	var before: float = _world.enemies.hp[slot]
	Combat.deal(_world, HERO, {"kind": "enemy", "id": slot}, 40.0, "physical")
	return before - _world.enemies.hp[slot]


func _check_shield() -> void:
	_clear()
	_place(_at(0.0, 6.0), _flat)
	var slot := _spawn("roots_shaggy", _at(0.0, 0.0), _p.position)
	_born(slot)
	_world.enemies.yaw[slot] = PlayerMotor.yaw_to(_world.enemies.pos[slot], _p.position)
	var front := _blow(slot)
	_world.enemies.yaw[slot] += PI
	var back := _blow(slot)
	_check("it covers its front: less gets through from there than from behind", [front > 0.0, front < back * 0.8],
		[true, true])
	# Its back to the player, far off: it comes round, but not at once.
	_clear()
	_place(_at(0.0, 9.0), _flat)
	slot = _spawn("roots_shaggy", _at(0.0, 0.0), _at(0.0, -9.0))
	_born(slot)
	# (Arriving, it looks at them: turned away again here.)
	_world.enemies.yaw[slot] = PlayerMotor.yaw_to(_world.enemies.pos[slot], _at(0.0, -9.0))
	var was := _world.enemies.yaw[slot]
	_step(1.0)
	var turned := absf(angle_difference(was, _world.enemies.yaw[slot]))
	_check("it turns slowly", [turned > 0.5, turned < 1.9], [true, true])


func _check_roots() -> void:
	_clear()
	var full := float(_p.stats["max_health"])
	_place(_at(0.0, 4.0), _flat)
	_born(_spawn("roots_shaggy", _at(0.0, 0.0), _p.position))
	_step(0.6)
	_check("near it, the ground warns and hurts nobody yet", [_world.enemy_attacks.casts.size(), _p.hp, _held()],
		[1, full, false])
	var held := [false]
	_step(1.2, func() -> void: held[0] = held[0] or _held())
	_check("standing there: the roots hurt and hold", [_p.hp < full, held[0]], [true, true])
	_clear()
	_place(_at(0.0, 4.0), _flat)
	_born(_spawn("roots_shaggy", _at(0.0, 0.0), _p.position))
	_step(1.2)
	_p.position.y += 1.4
	held[0] = false
	_step(0.5, func() -> void: held[0] = held[0] or _held())
	_check("jumped over, they take nothing", [_p.hp, held[0]], [full, false])


func _check_sweep() -> void:
	_clear()
	var full := float(_p.stats["max_health"])
	_place(_at(0.0, 2.8), _flat)
	var slot := _spawn("roots_shaggy", _at(0.0, 0.0), _p.position)
	_world.enemies.cool_down(slot, "roots_hold", 60.0)
	_born(slot)
	_step(0.6)
	_check("close in front, it draws back and hurts nobody yet", [_world.enemy_attacks.casts.size(), _p.hp], [1, full])
	_step(0.6)
	_check("... then sweeps them", _p.hp < full, true)


func _check_shedding() -> void:
	_clear()
	_place(_at(0.0, 14.0), _flat)
	var slot := _spawn("roots_shaggy", _at(0.0, 0.0), _p.position)
	_born(slot)
	_step(0.3)
	_check("whole, it keeps its leaves", _world.enemies.memories[slot].has("shed"), false)
	_world.enemies.hp[slot] = _world.enemies.max_hp[slot] * 0.4
	_world.events.clear()
	_step(0.5)
	var shed: Array = _world.events.filter(func(ev: Array) -> bool: return ev[0] == "vfx" and ev[1] == "roots_leaves")
	_check("badly hurt, it sheds them once", [shed.size(), Content.enemies["roots_shaggy"].bearings], [1, [0.5]])


func _check_pounce() -> void:
	_clear()
	var full := float(_p.stats["max_health"])
	_place(_at(0.0, 6.0), _at(0.0, 0.0))
	var slot := _spawn("roots_imp", _at(0.0, 0.0), _p.position)
	_born(slot)
	var cast := [false]
	_step(0.8, func() -> void: cast[0] = cast[0] or not _world.enemy_attacks.casts.is_empty())
	_check("looked at, it does not leap", cast[0], false)

	_clear()
	_place(_at(0.0, 6.0), _at(0.0, 12.0))
	slot = _spawn("roots_imp", _at(0.0, 0.0), _p.position)
	_world.enemies.memories[slot].rest = 0.0
	_born(slot)
	_step(0.3)
	_check("with their back to it, it crouches first", [_world.enemy_attacks.casts.size(), _off(slot) > 5.0],
		[1, true])
	var near := [INF]
	_step(1.0, func() -> void: near[0] = minf(near[0], _off(slot)))
	_check("... then lands on them and bites", [near[0] < 1.6, _p.hp < full], [true, true])
	_step(1.2)
	_check("... and springs back", _off(slot) > 2.5, true)

	# Whoever it crouched at is far off, or high above it, by the end of the crouch: it lets them be.
	for moved: Array in [["far off", _at(0.0, 30.0)], ["high above", _at(0.0, 6.0) + Vector3.UP * 4.0]]:
		_clear()
		_place(_at(0.0, 6.0), _at(0.0, 12.0))
		slot = _spawn("roots_imp", _at(0.0, 0.0), _p.position)
		_world.enemies.memories[slot].rest = 0.0
		_born(slot)
		_step(0.3)
		var crouching := not _world.enemy_attacks.casts.is_empty()
		_p.position = moved[1]
		var flew := [false]
		_step(0.6, func() -> void: flew[0] = flew[0] or _world.enemies.hunt.flight[slot] > 0.0)
		_check("they are %s when its crouch ends: no leap" % moved[0], [crouching, flew[0]], [true, false])


func _check_cover() -> void:
	_clear()
	_place(_at(0.0, 12.0), _flat)
	var thicket := _spawn("roots_shaggy", _at(0.0, 0.0), _p.position)
	var slot := _spawn("roots_imp", _at(5.0, 3.0), _p.position)
	_born(thicket)
	_step(3.0)
	var imp := _world.enemies.pos[slot]
	var shaggy := _world.enemies.pos[thicket]
	_check("alone, it gets behind the thicket", [imp.distance_to(shaggy) < 4.0,
		imp.distance_to(_p.position) > shaggy.distance_to(_p.position)], [true, true])
	# With another of its kind by, it has no use for the thicket.
	_clear()
	_place(_at(0.0, 12.0), _flat)
	_born(_spawn("roots_shaggy", _at(0.0, 0.0), _p.position))
	slot = _spawn("roots_imp", _at(5.0, 3.0), _p.position)
	_spawn("roots_imp", _at(6.0, 3.0), _p.position)
	_born(slot)
	_step(0.2)
	_check("in company, it does not hide", _world.enemies.memories[slot].get("cover", -2), -1)


## Five rootlings and a thicket against one hero who stands and does nothing: they all get to work, and a new player
## has seconds to answer.
func _check_pair() -> void:
	_clear()
	_place(_at(0.0, 9.0), _flat)
	var slots := [_spawn("roots_shaggy", _at(0.0, -2.0), _p.position)]
	for k in 5:
		slots.append(_spawn("roots_imp", _at(-4.0 + 2.0 * k, 0.0), _p.position))
	for slot: int in slots:
		_born(slot)
	var start: Array = slots.map(func(s: int) -> float: return _off(s))
	var full := float(_p.stats["max_health"])
	var first := [0.0]
	var clock := [0.0]
	_step(6.0, func() -> void:
		clock[0] += DT
		if first[0] == 0.0 and _p.hp < full:
			first[0] = clock[0])
	var closer := 0
	for k in slots.size():
		closer += int(_off(slots[k]) < start[k] - 1.0)
	print("[test] roots_fauna: five rootlings and a thicket: first hit after %.1f s, %.0f of %.0f health left after 6 s"
		% [first[0], _p.hp, full])
	_check("they all come on, and the first blow takes more than a second", [closer, first[0] > 1.0], [6, true])


func _check(what: String, got: Variant, want: Variant) -> void:
	if str(got) == str(want):
		return
	_failed += 1
	printerr("[test] roots_fauna: %s: got %s, want %s" % [what, got, want])
