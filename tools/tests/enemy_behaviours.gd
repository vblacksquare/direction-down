extends Node
## What mods can teach enemies, on a real server-side World: a behaviour of their own (EnemyDef.behavior), abilities
## (AbilityDef.enemy_range), and shapes of telegraphed attacks (AttackShapeDef) that hit what they show.
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/enemy_behaviours.gd

const DT := 1.0 / 30.0
const HOME := Vector3(0.0, 0.0, 20.0)

var _world: World
var _api: ModApi
var _p: Player
var _frames := 0
var _failed := 0
## What the test's behaviour does, and the turns it was given.
var _mind := Callable()
var _turns := 0
var _used: Array = []
var _hurt: Array = []
var _struck: Array = []
## How long the last held attack was asked to go on, and how long it wants to, seconds.
var _held := 0.0
var _grip := 0.0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("server")
	# The checks act on what they spawn at once: nothing here waits for it to come into the world (enemy_appear.gd).
	Hooks.on("enemy.spawned", func(ctx: Dictionary) -> void: ctx.world.enemies.settle(ctx.enemy))
	var info := ModInfo.new()
	info.id = "test"
	_api = ModApi.new(info)
	_register()
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	Hooks.on("damage.after", func(ctx: Dictionary) -> void:
		if ctx.target.kind == "player":
			_hurt.append(ctx.tags.get("enemy_attack", "")))
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_flatten()
	_p = _world._create_player(1, "T1", false, HOME)
	_check_moves()
	_check_attacks()
	_check_gone()
	_check_abilities()
	_check_apart()
	_check_shape()
	_check_hold()
	_check_drawing()
	_check_cost()
	print("[test] enemy_behaviours: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _register() -> void:
	var known := Mods.problems.size()
	_api.enemy({"id": "t_mind", "speed": 5.0, "damage": 5.0, "attack_range": 2.0, "attack_cooldown": 1.0,
		"behavior": func(turn: EnemyTurn) -> bool:
			_turns += 1
			return _mind.call(turn)})
	_api.enemy({"id": "t_apart", "speed": 5.0, "damage": 5.0, "attack_range": 2.0, "attack_cooldown": 1.0,
		"behavior": func(turn: EnemyTurn) -> bool: return _mind.call(turn), "behavior_apart": true})
	_api.enemy({"id": "t_plain", "speed": 5.0, "damage": 5.0, "attack_range": 2.0})
	_api.ability({"id": "t_zap", "cooldown": 2.0, "enemy_range": 12.0, "use": _zap})
	_api.ability({"id": "t_players_only", "cooldown": 1.0, "use": _zap})
	_api.item({"id": "t_wand", "ability": "t_zap"})
	_api.item({"id": "t_staff", "ability": "t_players_only"})
	_api.attack_shape({"id": "t_cross", "outline": _cross,
		"aim": func(_w: World, t: Dictionary) -> void: t.yaw = 0.0,
		"strike": func(_w: World, t: Dictionary, enemy: int) -> void: _struck.append([t.values.arm, enemy])})
	_api.enemy_attack({"id": "t_slam", "shape": "t_cross", "values": {"arm": 6.0}, "windup": 0.5, "cooldown": 3.0,
		"damage": 1.0})
	_check("what the mod registers is fine", Mods.problems.size(), known)
	_api.attack_shape({"id": "t_long", "drape": true, "outline": func(_t: Dictionary) -> Array:
		return [PackedVector2Array([Vector2(-1, 0), Vector2(1, 0), Vector2(1, 30), Vector2(-1, 30)])]})
	_api.enemy_attack({"id": "t_line", "shape": "t_long", "windup": 0.5})
	_api.attack_shape({"id": "t_grip", "outline": func(_t: Dictionary) -> Array: return [],
		"hold": func(_w: World, _t: Dictionary, _enemy: int, dt: float) -> bool:
			_held += dt
			return _held < _grip})
	_api.enemy_attack({"id": "t_hold", "shape": "t_grip", "windup": 0.5, "duration": 2.0, "recover": 0.5, "cooldown": 3.0})
	_api.enemy_attack({"id": "t_typo", "shape": "t_cros"})
	_check("a wrong shape is reported with a hint", Mods.problems[-1],
		"test: enemy attack t_typo: unknown shape \"t_cros\" (did you mean \"t_cross\"?)")
	_api.attack_shape({"id": "circle", "outline": _cross})
	_check("... and so is a shape named like the game's", Content.attack_shapes.has("circle"), false)


func _zap(world: World, caster: Dictionary, stacks: int) -> void:
	var aim := world.ref_aim(caster)
	var hit := world.shot_ray(caster, aim.origin, aim.dir, 20.0)
	_used.append([caster.kind, stacks, hit.body])


func _cross(t: Dictionary) -> Array:
	var arm: float = t.values.arm
	return [PackedVector2Array([Vector2(-1, -1), Vector2(1, -1), Vector2(1, arm), Vector2(-1, arm)]),
		PackedVector2Array([Vector2(-1, -1), Vector2(arm, -1), Vector2(arm, 1), Vector2(-1, 1)])]


func _check_moves() -> void:
	_mind = func(turn: EnemyTurn) -> bool:
		turn.memory.turns = int(turn.memory.get("turns", 0)) + 1
		turn.direction = -turn.to_target()
		turn.facing = turn.to_target()
		return true
	var i := _spawn("t_mind", 5.0)
	_steps(1.0)
	_check("it runs from the player", _away(i) > 7.5, true)
	_check("... looking at them", absf(angle_difference(_world.enemies.yaw[i], 0.0)) < 0.05, true)
	_check("it remembers", _world.enemies.memories[i].turns, 30)
	_mind = func(turn: EnemyTurn) -> bool:
		turn.direction = turn.way()
		return true
	_steps(1.0)
	_check("the way leads back", _away(i) < 6.5, true)
	_mind = func(_turn: EnemyTurn) -> bool: return false
	_steps(2.0)
	_check("undecided, it does what any enemy does", [_away(i) < 2.0, _hurt.size() > 0], [true, true])
	_world.enemies.clear()
	i = _spawn("t_mind", 5.0)
	_check("the next in its place remembers nothing", _world.enemies.memories[i], {})
	_turns = 0
	_world.enemies.fx_stun[i] = 1
	_steps(0.2)
	_check("stunned, it is not asked", _turns, 0)


func _check_attacks() -> void:
	_mind = func(turn: EnemyTurn) -> bool:
		turn.memory.hits = int(turn.memory.get("hits", 0)) + int(turn.attack())
		return true
	var i := _spawn("t_mind", 1.5)
	_world.enemies.attack_cd[i] = 0.0
	_hurt.clear()
	_steps(1.5)
	_check("it strikes at its own pace", [_world.enemies.memories[i].hits, _hurt.size()], [2, 2])
	i = _spawn("t_mind", 5.0)
	_world.enemies.attack_cd[i] = 0.0
	_steps(0.5)
	_check("... and only in reach", _world.enemies.memories[i].hits, 0)
	_mind = func(turn: EnemyTurn) -> bool:
		turn.memory.casts = int(turn.memory.get("casts", 0)) + int(turn.cast("t_slam"))
		turn.direction = turn.to_target()
		return true
	i = _spawn("t_mind", 5.0)
	_steps(0.5)
	_check("casting, it stands", _away(i) > 4.9, true)
	_steps(2.0)
	_check("it casts once in its cooldown", _world.enemies.memories[i].casts, 1)
	_steps(1.0)
	_check("... and then again", _world.enemies.memories[i].casts, 2)


## A behaviour may kill its enemy and spawn others, which take over the slot.
func _check_gone() -> void:
	_mind = func(turn: EnemyTurn) -> bool:
		turn.world.enemies.kill(turn.enemy)
		turn.world.enemies.spawn("t_plain", HOME + Vector3(9.0, 0.0, 0.0), {}, 1.0)
		return true
	var i := _spawn("t_mind", 4.0)
	_world.enemies.step(DT)
	_check("an enemy that splits leaves its heir alone", [_world.enemies.alive_count, _world.enemies.pos[i].x], [1, 9.0])


func _check_abilities() -> void:
	_mind = func(turn: EnemyTurn) -> bool:
		turn.use_ability("t_players_only")
		return true
	_spawn("t_mind", 6.0)
	_used.clear()
	_steps(0.5)
	_check("a behaviour uses an ability at the player", _used, [["enemy", 1, {"kind": "player", "id": 1}]])
	var i := _spawn("t_plain", 10.0, {"t_wand": 2, "t_staff": 1})
	_world.enemies.speed[i] = 0.0
	_used.clear()
	_steps(1.5)
	_check("an item's ability made for enemies is used", _used, [["enemy", 2, {"kind": "player", "id": 1}]])
	_steps(2.0)
	_check("... again after its cooldown", _used.size(), 2)
	i = _spawn("t_plain", 14.0, {"t_wand": 1})
	_world.enemies.speed[i] = 0.0
	_used.clear()
	_steps(3.0)
	_check("... not from too far", _used.size(), 0)
	_spawn("t_plain", 6.0, {"t_staff": 1})
	_check("an ability for players only makes no caster", _world.enemy_attacks.carriers.size(), 0)


## One that keeps to itself (EnemyDef.behavior_apart) is asked with the sums of all, on any core, and does the same.
func _check_apart() -> void:
	var def: EnemyDef = Content.enemies["t_apart"]
	_check("a behaviour that says so is asked apart, others are not",
		[def.thinks_apart(), Content.enemies["t_mind"].thinks_apart()], [true, false])
	for what: Array in [
		["walks and strikes", func(turn: EnemyTurn) -> bool:
			turn.memory.hits = int(turn.memory.get("hits", 0)) + int(turn.attack())
			turn.memory.at = [turn.position, turn.yaw, turn.reach, turn.pace]
			turn.direction = turn.way()
			turn.facing = -turn.to_target()
			return true],
		["casts", func(turn: EnemyTurn) -> bool:
			turn.memory.casts = int(turn.memory.get("casts", 0)) + int(turn.cast("t_slam"))
			turn.direction = turn.to_target()
			return true],
		["uses abilities", func(turn: EnemyTurn) -> bool:
			turn.memory.used = int(turn.memory.get("used", 0)) + int(turn.use_ability("t_zap"))
			return true],
		["leaves it to the game", func(turn: EnemyTurn) -> bool:
			turn.memory.turns = int(turn.memory.get("turns", 0)) + 1
			return false],
		["asks for what there is not", func(turn: EnemyTurn) -> bool:
			turn.memory.got = [turn.cast("t_none"), turn.use_ability("t_none")]
			return true],
	]:
		_mind = what[1]
		var seen := []
		for id: String in ["t_mind", "t_apart"]:
			_world.rng.seed = 5
			_used.clear()
			_hurt.clear()
			var i := _spawn(id, 5.0)
			_world.enemies.attack_cd[i] = 0.0
			_steps(4.0)
			seen.append([_world.enemies.pos[i], _world.enemies.yaw[i], _world.enemies.memories[i].duplicate(), _hurt.duplicate(),
				_used.size()])
		_check("apart it %s all the same" % what[0], seen[1], seen[0])
	# An attack that a mod forbids does not leave it standing there and wishing for it.
	_mind = func(turn: EnemyTurn) -> bool:
		if not turn.cast("t_slam"):
			turn.direction = turn.to_target()
		return true
	var forbid := func(ctx: Dictionary) -> void: ctx.cancel = true
	Hooks.on("enemy.telegraph", forbid)
	var kept := _spawn("t_apart", 9.0)
	_steps(1.0)
	_check("forbidden to cast, it goes on", _away(kept) < 5.5, true)
	Hooks.off("enemy.telegraph", forbid)
	_steps(1.0)
	_check("... and casts once it may", float(_world.enemies._ready_at[kept].t_slam) - _world.enemies._clock > 1.0, true)
	var last := []
	for count: int in [1, 4]:
		_world.cores.most = count
		_world.cores.take(count)
		_world.enemies = EnemyWorld.new(_world)
		_world.rng.seed = 5
		_mind = func(turn: EnemyTurn) -> bool:
			turn.memory.threads = OS.get_thread_caller_id() != OS.get_main_thread_id() or turn.memory.get("threads", false)
			turn.direction = turn.way()
			if not turn.attack():
				turn.cast("t_slam")
			return true
		_spawn("t_apart", 3.0)
		for k in 60:
			_world.enemies.spawn("t_apart", HOME + Vector3(k % 10 - 5.0, 0.0, 4.0 + k / 10), {}, 1.0)
		_hurt.clear()
		_steps(3.0)
		var elsewhere := 0
		for i in 61:
			elsewhere += int(_world.enemies.memories[i].threads)
		_check("on %d cores, asked on other threads" % count, elsewhere > 0, count > 1)
		last.append(hash([_world.enemies.pos, _world.enemies.yaw, _world.enemies.attack_cd, _hurt]))
	_check("... with the same outcome", last[1], last[0])
	_world.cores.stop()
	_world.cores.changed = true  # as with a patch of EnemyWorld.try_attack, which it would pass by
	_spawn("t_apart", 5.0)
	_steps(0.1)
	_check("with a mod's patch in the way it is asked like any other", _world.enemies.kinds.behaves[_world.enemies.type_of["t_apart"]], 1)
	_world.cores.changed = false
	def.behavior = func(_turn: EnemyTurn) -> bool: return true
	_check("one put in its place has promised nothing", def.thinks_apart(), false)


func _check_shape() -> void:
	var i := _spawn("t_plain", 5.0)
	var at := _world.enemies.pos[i]
	var hit := func(offset: Vector3) -> bool:
		_hurt.clear()
		_world.enemy_attacks.end_casts()
		_p.hp = 1000.0
		_p.position = at + offset
		_world.enemy_attacks.cast(Content.enemy_attacks["t_slam"], i, at)
		for k in 20:
			_world.enemy_attacks.step(DT)
		return "t_slam" in _hurt
	_check("ahead is hit", hit.call(Vector3(0.0, 0.0, -5.5)), true)
	_check("the right arm too", hit.call(Vector3(5.5, 0.0, 0.0)), true)
	_check("not behind, left or between", [hit.call(Vector3(0.0, 0.0, 3.0)), hit.call(Vector3(-3.0, 0.0, 0.0)),
		hit.call(Vector3(3.0, 0.0, -3.0))], [false, false, false])
	_check("a body on the edge is", hit.call(Vector3(1.3, 0.0, -4.0)), true)
	_check("the shape's own strike ran", _struck[-1], [6.0, i])


## An attack that goes on after its blow (AttackShapeDef.hold).
func _check_hold() -> void:
	var i := _spawn("t_plain", 5.0)
	# Whether it lasted `want` seconds after its windup when asked for `seconds`, to a few ticks.
	var lasts := func(seconds: float, want: float) -> bool:
		_world.enemy_attacks.end_casts()
		_held = 0.0
		_grip = seconds
		_world.enemies.rooted[i] = 0.0
		_world.enemy_attacks.cast(Content.enemy_attacks["t_hold"], i, _world.enemies.pos[i])
		var steps := 0
		while not _world.enemy_attacks.casts.is_empty() and steps < 200:
			_world.enemy_attacks.step(DT)
			steps += 1
		return absf(steps * DT - 0.5 - want) < 0.1 and absf(_held - want) < 0.1
	_check("held as long as it says", lasts.call(1.0, 1.0), true)
	_check("... and the caster is soon free", _world.enemies.rooted[i] <= 0.5, true)
	_check("... but no longer than the attack lasts", lasts.call(60.0, 2.0), true)


func _check_drawing() -> void:
	var view := BossView.new()
	view.world = _world
	add_child(view)
	_world.enemy_attacks.end_casts()
	_world.enemy_attacks.cast(Content.enemy_attacks["t_slam"], -1, HOME)
	var t: Dictionary = bytes_to_var(var_to_bytes(_world.enemy_attacks.casts[-1].telegraph))
	view.add_telegraph(t)
	var box := AABB()
	for mi: MeshInstance3D in view.telegraphs[t.id].node.get_children().filter(
			func(n: Node) -> bool: return n is MeshInstance3D):
		box = box.merge(mi.mesh.get_aabb())
	_check("clients draw the cross", [box.position.z < -5.9, box.end.x > 5.9, box.end.z < 1.2], [true, true, true])
	_check("... growing to it", view.telegraphs[t.id].fill.get_child_count(), 2)
	_check_drape(view)
	view.free()
	_world.enemy_attacks.end_casts()


## A long shape lies on the ground as it goes up and down, and fills from the enemy outwards (AttackShapeDef.drape).
func _check_drape(view: BossView) -> void:
	_world.enemy_attacks.end_casts()
	_world.enemy_attacks.cast(Content.enemy_attacks["t_line"], -1, HOME)
	var t: Dictionary = bytes_to_var(var_to_bytes(_world.enemy_attacks.casts[-1].telegraph))
	view.add_telegraph(t)
	var entry: Dictionary = view.telegraphs[t.id]
	var off := 0.0
	var far := 0.0
	for mi: MeshInstance3D in entry.node.get_children().filter(func(n: Node) -> bool: return n is MeshInstance3D):
		for v: Vector3 in mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			off = maxf(off, absf(v.y - _world.level.ground_along(HOME, v.x, v.z) - BossView.LIFT))
			far = maxf(far, v.distance_to(HOME))
	_check("a long shape lies on the ground all along", [off < 0.01, absf(far - 30.0) < 1.5], [true, true])
	view._process(0.25)
	var bands: Array = entry.fill.get_children()
	var shown := bands.filter(func(n: Node3D) -> bool: return n.visible).size()
	_check("... half filled at half its windup", absf(shown - bands.size() * 0.5) <= 2.0, true)
	var cast: Dictionary = _world.enemy_attacks.casts[-1].telegraph.duplicate()
	var there := HOME + Vector3(-sin(float(cast.yaw)), 0.0, -cos(float(cast.yaw))) * 25.0
	there.y = _world.level.ground_along(HOME, there.x, there.z)
	cast.points = [HOME - Vector3(0.0, 9.0, 0.0)]
	var def: EnemyAttackDef = Content.enemy_attacks["t_line"]
	_check("... and strikes on ground far above the enemy, but not who is above that",
		[_world.enemy_attacks._inside(def, cast, there, 0.4), _world.enemy_attacks._inside(def, cast, there + Vector3(0.0, 4.0, 0.0), 0.4)],
		[true, false])
	_check("... from the enemy on", [bands[0].visible, bands[-1].visible], [true, false])


## A horde with minds of their own against one without.
func _check_cost() -> void:
	_p.position = HOME
	_mind = func(turn: EnemyTurn) -> bool:
		turn.direction = turn.way()
		turn.attack()
		return true
	var took := {}
	for id: String in ["t_plain", "t_mind"]:
		_world.enemies.clear()
		for k in 300:
			_world.enemies.spawn(id, HOME + Vector3(k % 20 - 10.0, 0.0, 3.0 + k / 20), {}, 1.0)
		var from := Time.get_ticks_usec()
		for k in 60:
			_p.hp = 1000.0
			_world.enemies.step(DT)
		took[id] = (Time.get_ticks_usec() - from) / 60000.0
	print("  300 enemies: %.2f ms a step, with behaviours %.2f ms" % [took.t_plain, took.t_mind])


# --- Helpers -------------------------------------------------------------------

## An enemy alone in the world, `away` metres behind the player, who is whole again.
func _spawn(id: String, away: float, items: Dictionary = {}) -> int:
	_world.enemies.clear()
	_world.enemy_attacks.clear()
	_p.position = HOME
	_p.hp = 1000.0
	return _world.enemies.spawn(id, HOME + Vector3(0.0, 0.0, away), items, 1.0)


func _steps(seconds: float) -> void:
	for k in roundi(seconds / DT):
		_world.enemies.step(DT)
		_world.enemy_attacks.step(DT)


func _away(i: int) -> float:
	return _world.enemies.pos[i].distance_to(_p.position)


func _flatten() -> void:
	var level := _world.level
	for z in range(0, 50):
		for x in range(-20, 21):
			var cx := floori((x + level.outer_half) / Level.HCELL)
			var cz := floori((z + level.outer_half) / Level.HCELL)
			level.heights[cz * level._hsize + cx] = 0.0


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
