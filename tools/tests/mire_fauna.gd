extends Node
## The creatures of the Warm Mire (mods/core/mire_fauna.gd): registered with their models, clips and names, living on
## their planet only, and each doing its one thing on the server: the turtle's shell turns what comes from behind, it
## lies in the water until somebody is near, and it answers a beating by drawing in and falling on both claws; the
## fisher throws its spear, drags whoever it hits and walks up to take it back. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/mire_fauna.gd

## A coast has water to stand in and dry ground, whether or not the mire itself is in the game yet.
const ID := "ashen_coast"
const HOME := "warm_mire"
const SEED := 2
const DT := 1.0 / 30.0
const TURTLE := "mire_turtle"
const FISHER := "mire_fisher"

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
	_sea(TideClock.HIGH)
	_check_turtle_waits()
	_check_turtle_shell()
	_check_turtle_slam()
	_check_turtle_out_of_reach()
	_check_fisher_throw()
	_check_fisher_carried_off()
	_check_fisher_blocked()
	_check_fisher_water()
	print("[test] mire_fauna: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_registry() -> void:
	_known(TURTLE, ["idle", "idle@2", "move", "attack", "slam", "appear", "death"], ["attack", "slam"])
	_known(FISHER, ["idle", "move", "attack", "throw", "throw_loop", "throw_end", "appear", "death"], ["attack", "throw"])
	_check("the captions have words", ["CAPTION_MIRE_TURTLE", "CAPTION_MIRE_FISHER"].filter(
		func(k: String) -> bool: return tr(k) == k), [])


## A creature with a model, clips, a socket at each blow, a name and a line, that lives in the mire and nowhere else.
func _known(id: String, clips: Array, blows: Array) -> void:
	var def: EnemyDef = Content.enemies.get(id)
	if def == null:
		_check(id + " is registered", false, true)
		return
	var anim := EnemyAnim.of(def.model)
	_check(id + " has a model, a name and a line", [def.faction == "fauna", ResourceLoader.exists(def.model), anim != null,
		tr("ENEMY_" + id.to_upper()) != "ENEMY_" + id.to_upper(),
		tr("ENEMY_%s_LORE" % id.to_upper()) != "ENEMY_%s_LORE" % id.to_upper()], [true, true, true, true, true])
	if anim == null:
		return
	_check(id + ": its clips", clips.filter(func(c: String) -> bool: return not anim.clips.has(c)), [])
	_check(id + ": a socket at each blow", blows.filter(func(c: String) -> bool: return anim.socket_of(c).is_empty()), [])
	_check(id + " lives in the mire, and nowhere by its own weight", [Fauna.weight(def, HOME) > 0.0, Fauna.weight(def, ""),
		def.weight], [true, 0.0, 0.0])


## Lying sunk in the water until somebody comes near.
func _check_turtle_waits() -> void:
	_clear()
	var def: EnemyDef = Content.enemies[TURTLE]
	var enemies := _world.enemies
	_check("the turtle is quicker in water than out of it", [enemies.pace_at(def, _flats), enemies.pace_at(def, _dry)],
		[1.35, 0.85])
	_place(_flats + Vector3(14.0, 0.0, 0.0))
	var slot := enemies.spawn(TURTLE, _flats, {}, 1.0)
	enemies.settle(slot)
	var from := enemies.pos[slot]
	_step(3.0)
	_check("far off, it lies where it is, whole", [_flat(enemies.pos[slot] - from) < 0.2,
		enemies.hp[slot] == enemies.max_hp[slot]], [true, true])
	_place(_flats + Vector3(5.0, 0.0, 0.0))
	_step(2.0)
	var share := enemies.hp[slot] / enemies.max_hp[slot]
	_check("near, it gets up and comes, and is drawn standing", [_flat(enemies.pos[slot] - from) > 0.5,
		roundi(share * EnemyCodec.HEALTH_MAX) / float(EnemyCodec.HEALTH_MAX) < float(def.bearings[0])], [true, true])


## What comes from behind glances off the shell; from in front it does not.
func _check_turtle_shell() -> void:
	_clear()
	var enemies := _world.enemies
	var slot := enemies.spawn(TURTLE, _dry, {}, 10.0)
	enemies.settle(slot)
	enemies.yaw[slot] = 0.0
	var ahead := PlayerMotor.aim_dir(0.0, 0.0)
	var hurt := func(at: Vector3) -> float:
		_place(at)
		var before := enemies.hp[slot]
		Combat.deal(_world, {"kind": "player", "id": 1}, _enemy(slot), 100.0, "physical", 1.0, {})
		return before - enemies.hp[slot]
	var front: float = hurt.call(enemies.pos[slot] + ahead * 4.0)
	var side: float = hurt.call(enemies.pos[slot] + ahead.rotated(Vector3.UP, PI * 0.45) * 4.0)
	var back: float = hurt.call(enemies.pos[slot] - ahead * 4.0)
	_check("in front and at the side a blow is whole", [front > 50.0, is_equal_approx(front, side)], [true, true])
	_check("behind, most of it glances off", is_equal_approx(back, front * 0.22), true)
	# It swings round slowly: whoever gets behind it has a moment there.
	_place(enemies.pos[slot] - ahead * 6.0)
	_step(0.3)
	_check("it turns slowly", [absf(angle_difference(enemies.yaw[slot], 0.0)) > 0.1,
		absf(angle_difference(enemies.yaw[slot], 0.0)) < 1.0], [true, true])


## A beating from in front: it draws in, then falls forward on whoever stands there.
func _check_turtle_slam() -> void:
	for gone in [false, true]:
		_clear()
		var enemies := _world.enemies
		var slot := enemies.spawn(TURTLE, _dry, {}, 1.0)
		enemies.settle(slot)
		var ahead := PlayerMotor.aim_dir(0.0, 0.0)
		enemies.yaw[slot] = 0.0
		_place(enemies.pos[slot] + ahead * 3.0)
		_step(0.2)
		Combat.deal(_world, {"kind": "player", "id": 1}, _enemy(slot), enemies.max_hp[slot] * 0.25, "physical", 1.0, {})
		_step(0.3)
		var casts := _world.enemy_attacks.casts
		var drawn: bool = casts.size() == 1 and casts[0].def.id == "mire_slam"
		_check("struck hard, it draws in", drawn, true)
		if not drawn:
			return
		var before := enemies.hp[slot]
		Combat.deal(_world, {"kind": "player", "id": 1}, _enemy(slot), 40.0, "physical", 1.0, {})
		_check("drawn in, its shell turns a blow from in front too", before - enemies.hp[slot] < 20.0, true)
		if gone:
			_place(enemies.pos[slot] - ahead * 3.0)
		var full: float = _p.hp
		_step(1.3)
		_check("... behind it the fall takes nothing" if gone else "... then falls on whoever stands before it",
			_p.hp < full, not gone)


## Shot from far off or from high over it, it has nobody to fall on: it does not draw in, and its shell stays as it is.
func _check_turtle_out_of_reach() -> void:
	for off in [Vector3(30.0, 0.0, 0.0), Vector3(2.0, 12.0, 0.0)]:
		_clear()
		var enemies := _world.enemies
		var slot := enemies.spawn(TURTLE, _dry, {}, 1.0)
		enemies.settle(slot)
		enemies.yaw[slot] = -PI * 0.5  # facing +X, where the player is
		_place(_dry + off)
		_step(0.2)
		var shot := func(amount: float) -> float:
			var before := enemies.hp[slot]
			Combat.deal(_world, {"kind": "player", "id": 1}, _enemy(slot), amount, "physical", 1.0, {})
			return before - enemies.hp[slot]
		var whole: float = shot.call(enemies.max_hp[slot] * 0.25)
		_step(0.3)
		_check("shot from %s, it does not fall on empty air" % off, _world.enemy_attacks.casts.size(), 0)
		_check("... and its front takes the next blow whole", is_equal_approx(shot.call(whole * 0.5), whole * 0.5), true)


## Whatever takes hold of the fisher takes it off its line too: a toss lifts it, a hold hangs it where it says.
func _check_fisher_carried_off() -> void:
	var slot := _hauling()
	if slot < 0:
		return
	var enemies := _world.enemies
	enemies.toss(slot, Vector3(0.0, 14.0, 0.0))
	var top := [0.0]
	var from := enemies.pos[slot].y
	_step(0.6, func() -> void: top[0] = maxf(top[0], enemies.pos[slot].y - from))
	_check("tossed while it hauls, it flies", top[0] > 1.0, true)
	for k in 90:
		if enemies.tossed[slot] == 0:
			break
		_step(DT)
	_step(DT)
	_check("... and takes a moment to get up, as anything does", enemies.rooted[slot] > 0.0, true)
	slot = _hauling()
	if slot < 0:
		return
	var at := enemies.pos[slot] + Vector3(0.0, 5.0, 0.0)
	_check("it can be held while it hauls", enemies.hold(slot, at, 2.0, 0.3), true)
	_step(1.0)
	_check("... and hangs where it is held", enemies.pos[slot].distance_to(at) < 0.3, true)


## It walks after its spear like anything that walks: not through what stands in the way, nor down a drop.
func _check_fisher_blocked() -> void:
	for rise in [6.0, -6.0]:
		var slot := _hauling()
		if slot < 0:
			return
		var enemies := _world.enemies
		var from := enemies.pos[slot]
		var was := _world.level.heights.duplicate()
		# A strip across its way, 3 to 5 m ahead: a wall standing on the ground, or a ditch.
		var half := _world.level.outer_half
		var x := 3.0
		while x <= 5.0:
			var z := -5.0
			while z <= 5.0:
				var i := floori((from.z + z + half) / Level.HCELL) * _world.level._hsize \
					+ floori((from.x + x + half) / Level.HCELL)
				_world.level.heights[i] = from.y + rise
				z += Level.HCELL * 0.5
			x += Level.HCELL * 0.5
		var low := [from.y]
		var high := [from.y]
		var reached := [from.x]
		# While it hauls only: let go, it walks on as it pleases.
		var casts := _world.enemy_attacks.casts
		_step(3.5, func() -> void:
			if casts.is_empty():
				return
			reached[0] = enemies.pos[slot].x
			low[0] = minf(low[0], enemies.pos[slot].y)
			high[0] = maxf(high[0], enemies.pos[slot].y))
		var what := "a wall" if rise > 0.0 else "a ditch"
		_check("hauling, it stops short of %s" % what, [reached[0] - from.x < 3.6, high[0] - from.y < 1.0,
			from.y - low[0] < 1.3], [true, true, true])
		_check("... lets the line go at %s and is free" % what, _world.enemy_attacks.casts.size(), 0)
		_world.level.heights = was


## A fisher whose spear has just landed 10 m ahead of it (+X), on flat dry ground; -1 if it did not throw.
func _hauling() -> int:
	_clear()
	var enemies := _world.enemies
	var slot := enemies.spawn(FISHER, _dry, {}, 1.0)
	enemies.settle(slot)
	var stood := _dry + Vector3(10.0, 0.0, 0.0)
	stood.y = _world.level.height_at(stood.x, stood.z)
	_place(stood)
	var casts := _world.enemy_attacks.casts
	for k in 90:
		if not casts.is_empty():
			break
		_step(DT)
	_check("it throws again", casts.size(), 1)
	if casts.is_empty():
		return -1
	_place(stood + Vector3(0.0, 0.0, 4.0))  # out of its way: the spear misses
	_step(float(casts[0].time) + DT * 2.0)
	return slot


## The spear: thrown at where a player stands, it drags the one it hits towards the thrower, which then has to walk up
## to take it and does nothing else the while.
func _check_fisher_throw() -> void:
	for dodged in [false, true]:
		_clear()
		var enemies := _world.enemies
		var slot := enemies.spawn(FISHER, _dry, {}, 1.0)
		enemies.settle(slot)
		var stood := _dry + Vector3(10.0, 0.0, 0.0)
		stood.y = _world.level.height_at(stood.x, stood.z)
		_place(stood)
		var casts := _world.enemy_attacks.casts
		for k in 90:
			if not casts.is_empty():
				break
			_step(DT)
		var thrown: bool = casts.size() == 1 and casts[0].def.id == "mire_harpoon"
		_check("at a throw's distance it throws", thrown, true)
		if not thrown:
			return
		var spear: Vector3 = casts[0].telegraph.points[0]
		_check("the spear comes down where the player stands", _flat(spear - stood) < 0.5, true)
		var from := enemies.pos[slot]
		if dodged:
			_place(stood + Vector3(0.0, 0.0, 4.0))
		var full: float = _p.hp
		_step(1.35)
		var drag := enemies.pos[slot] - _p.position
		drag.y = 0.0
		var toward := _p.velocity.dot(drag.normalized())
		if dodged:
			_check("a step aside and it misses", [_p.hp < full, toward > 1.0], [false, false])
		else:
			_check("it hits, and drags whoever it hit a step towards itself", [_p.hp < full, toward > 6.0], [true, true])
		_place(stood + Vector3(0.0, 0.0, 6.0))
		_step(0.8)
		_check("it walks after its spear", [_flat(spear - from) - _flat(spear - enemies.pos[slot]) > 1.5,
			casts.size()], [true, 1])
		_step(3.0)
		_check("... and is free once it stands over it", [_flat(spear - enemies.pos[slot]) < 2.0, casts.size()],
			[true, 0])


## Between throws it keeps to the water.
func _check_fisher_water() -> void:
	_clear()
	var enemies := _world.enemies
	var def: EnemyDef = Content.enemies[FISHER]
	_check("the fisher is quicker in water than out of it", [enemies.pace_at(def, _flats), enemies.pace_at(def, _dry)],
		[1.25, 0.85])
	var slot := enemies.spawn(FISHER, _flats, {}, 1.0)
	enemies.settle(slot)
	_place(_flats + Vector3(9.0, 0.0, 0.0))
	enemies.cool_down(slot, "mire_harpoon", 60.0)
	_world.enemy_attacks.watch(slot)
	var from := enemies.pos[slot]
	_step(2.0)
	_check("in the water and waiting for its next throw, it stands", _flat(enemies.pos[slot] - from) < 0.4, true)
	# Throws that never get it anywhere (here they are never brought down) do not keep it there for ever.
	_clear()
	slot = enemies.spawn(FISHER, _flats, {}, 1.0)
	enemies.settle(slot)
	_place(_flats + Vector3(9.0, 0.0, 0.0))
	from = enemies.pos[slot]
	for k in int(20.0 / DT):
		_world.tick += 1
		_world.run_time += DT
		enemies.step(DT)
	_check("after two throws that bring it nowhere, it comes on", [_world.enemy_attacks.casts.size(),
		_flat(enemies.pos[slot] - from) > 4.0], [2, true])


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
	printerr("[test] mire_fauna: %s: got %s, want %s" % [what, got, want])
