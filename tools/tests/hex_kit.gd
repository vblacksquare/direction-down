extends Node
## The six-legged machine of core (mods/core/hex.gd): what it starts with and does without, its guns, the rail through
## a line, the mortar, the leap onto a wall, the ultimate, its passives, and that a client draws every turret. Exits with
## code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/hex_kit.gd

const SKY := Vector3(0.0, 300.0, 0.0)
const DT := 1.0 / 60.0

var _world: World
var _frames := 0
var _failed := 0
var _peers := 1


func _ready() -> void:
	Mods.load_all("server")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)
	_world.ready_peers[1] = true  # events are only kept for someone


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	for check: Callable in [_check_character, _check_guns, _check_rail, _check_mortar, _check_leap, _check_ultimate,
			_check_deeds, _check_trapper, _check_look,
			_check_menu]:
		check.call()
		_world.enemies.clear()
		_world.projectiles.clear()
		_world.events.clear()
	print("[test] hex_kit: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_character() -> void:
	var p := _player()
	_check("no sprint, no slide, no strafe", [p.stats.sprint, p.stats.slide, p.ability_state.has("dash")], [0.0, 0.0, false])
	_check("it jumps and holds on to walls", [p.stats.jump_height > 1.0, SurfaceWalk.can(p.stats)], [true, true])
	_check("five abilities", p.ability_state.keys(), ["twin_guns", "rail_shot", "mortar_shot", "wall_leap", "overrun"])
	_check_near("one pace", StatBlock.compute({}, p.items).move_speed * 1.2, 6.0, 0.01)
	var other := _world._create_player(99, "Other", false, SKY)
	_world.set_character(other, "archer")
	_check("the others keep theirs", other.items.has("skill_slide") and other.items.has("skill_dash"), true)
	for id: String in p.ability_state:
		_check("%s has an icon and a text" % id, [ResourceLoader.exists("res://mods/core/icons/%s.png" % id),
			tr("ABILITY_%s_NAME" % id.to_upper()).begins_with("ABILITY_")], [true, false])


func _check_guns() -> void:
	var p := _player()
	var near := _enemy(p, 10.0)
	p.mana = 10.0
	_run(p, 1.0, ["twin_guns"])
	var shots := roundi(_lost(near) / 5.0)
	_check("a burst (%d hits in a second)" % shots, shots >= 6 and shots <= 7, true)
	_check("every hit gives mana back", p.mana > 10.0 + 0.4 * shots, true)
	# On a wall it hits harder.
	_world.enemies.hp[near] = 1000.0
	_run(p, 0.3)
	var g := SurfaceWalk.fresh()
	g[SurfaceWalk.NORMAL] = Vector3.RIGHT
	p.motor.grip = g
	Combat.deal(_world, _ref(p), {"kind": "enemy", "id": near}, 100.0, "pure", 0.0, {})
	_check_near("hanging it deals a twentieth more", _lost(near), 105.0, 0.1)


func _check_rail() -> void:
	var p := _player()
	var line: Array[int] = [_enemy(p, 8.0), _enemy(p, 14.0), _enemy(p, 25.0)]
	var aside := _enemy(p, 14.0)
	_world.enemies.pos[aside].x += 4.0
	_tick(p, ["rail_shot"])
	_check("the turret has to come up first", _lost(line[0]), 0.0)
	_run(p, 0.3)
	_check("through all in line, and nobody else", line.map(_lost) + [_lost(aside)], [50.0, 50.0, 50.0, 0.0])
	_check("the others see its beam", _events("shot")[0][4], "rail_beam")
	_check("then the guns are faster", Effects.stacks(_world, _ref(p), "overdrive"), 1)
	_check_near("by 30%", p.attack_speed(), 1.3, 0.01)
	_run(p, 2.2)
	_check("for two seconds", Effects.stacks(_world, _ref(p), "overdrive"), 0)


func _check_mortar() -> void:
	var p := _player()
	p.position = Vector3(0.0, _world.level.height_at(0.0, 0.0), 0.0)
	p.pitch = -0.25
	var at := _world.zone_point(_ref(p), 45.0)
	var close := _enemy(p, 5.0)
	_world.enemies.pos[close] = at + Vector3(1.0, 0.0, 0.0)
	_tick(p, ["mortar_shot"])
	_run(p, 0.25)
	_check("a shell is in the air", _world.projectiles.count, 1)
	for i in 300:
		_tick(p, [])
		_world.enemies.pos[close] = at + Vector3(1.0, 0.0, 0.0)
		if _world.projectiles.count == 0:
			break
	_check("it lands where it was aimed and hurts", _lost(close) > 25.0, true)
	_check("and slows", Effects.stacks(_world, {"kind": "enemy", "id": close}, "slow"), 2)


func _check_leap() -> void:
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(20.0, 20.0, 1.0)
	shape.shape = box
	wall.add_child(shape)
	_world.add_child(wall)
	var p := _player()
	wall.global_position = p.position + Vector3(0.0, 0.0, -9.0)
	PhysicsServer3D.body_set_state(wall.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, wall.global_transform)
	_step(p, ["wall_leap"])
	for i in 40:
		_step(p, [])
	_check("it leaps onto the wall and stays", SurfaceWalk.normal(p.motor).is_equal_approx(Vector3.BACK), true)
	_check("another cannot follow at once", int(p.ability_state.wall_leap[0]), 0)
	p.knock(Vector3(0.0, 5.0, 5.0))
	_check("a blow throws it off", SurfaceWalk.normal(p.motor), Vector3.ZERO)
	wall.free()


func _check_ultimate() -> void:
	var p := _player()
	var close := _enemy(p, 3.0)
	var far := _enemy(p, 20.0)
	_tick(p, ["overrun"])
	_check("the legs are still up", _lost(close), 0.0)
	_run(p, WalkerRig.SLAM_AT + 0.05)
	_check("the blow", [_lost(close), _lost(far)], [30.0, 0.0])
	_check("stuns", Effects.stacks(_world, {"kind": "enemy", "id": close}, "stun"), 1)
	_check("the rotary turret is up", Effects.stacks(_world, _ref(p), "rotary"), 1)
	_world.enemies.hp[close] = 1000.0
	_run(p, 1.0, ["twin_guns"])
	_check("it does more than the guns (%.0f in a second)" % _lost(close), _lost(close) > 35.0, true)
	_check("and breaks armor", Effects.stacks(_world, {"kind": "enemy", "id": close}, "armor_break") >= 4, true)
	_run(p, 4.5)
	_check("it goes down again", Effects.stacks(_world, _ref(p), "rotary"), 0)


## What the achievements of its own count: kills from a wall or a ceiling, and four on one rail.
func _check_deeds() -> void:
	var p := _player()
	var fact := func(id: String) -> int:
		return _fact(p, id)
	var kill := func() -> void:
		var slot := _enemy(p, 6.0)
		_world.enemies.hp[slot] = 1.0
		Combat.deal(_world, _ref(p), {"kind": "enemy", "id": slot}, 50.0, "pure", 0.0, {})
	kill.call()
	_check("a kill from the ground is not one from above", fact.call("core:hex_high_kills"), 0)
	var grip := SurfaceWalk.fresh()
	grip[SurfaceWalk.NORMAL] = Vector3.DOWN
	p.motor.grip = grip
	kill.call()
	kill.call()
	_check("from a ceiling it is", fact.call("core:hex_high_kills"), 2)
	p.motor.grip = SurfaceWalk.fresh()
	_world.enemies.clear()
	for dist: float in [8.0, 14.0, 20.0]:
		_enemy(p, dist)
	_tick(p, ["rail_shot"])
	_run(p, 2.0)
	_check("a rail through three is no deed", fact.call("core:hex_rail_line"), 0)
	_enemy(p, 26.0)
	p.mana = float(p.stats.max_mana)
	_tick(p, ["rail_shot"])
	_run(p, 0.3)
	_check("through four it is", fact.call("core:hex_rail_line"), 1)


## Its second starting kit (unlocks.gd): two leaps in a row, and each leaves a mine where it was from.
func _check_trapper() -> void:
	var p := _player()
	_world.unlocks.set_claim(p.peer_id, {"open": {"kit": ["hex_trapper"]},
		"loadout": {"hex": {"kit": "hex_trapper"}}})
	_world.set_character(p, "hex")
	p.stats["crit_chance"] = 0.0
	var near := _enemy(p, 2.0)
	_step(p, ["wall_leap"])
	_check("a second leap is ready", int(p.ability_state.wall_leap[0]), 1)
	for i in 70:
		_step(p, [])
	_check("the mine it left goes off (%.0f)" % _lost(near), _lost(near) >= 35.0, true)


## On a client: the model has its rig, every ability's play runs, the shots leave the muzzles.
func _check_look() -> void:
	var p := _player()
	p._build_visual()
	_check("a rig, and no animator", [p.rig != null, p.animator == null], [true, true])
	if p.rig == null:
		return
	_draw(p)
	_draw(p)
	for id: String in p.ability_state:
		var def: AbilityDef = Content.abilities[id]
		if def.play.is_valid():
			def.play.call(p)
		for i in 30:
			_draw(p)
		if p.rig._turrets.has(id):
			_check("%s has its turret up" % id, p.rig._shown, id)
	var muzzle := p.muzzle(Vector3.ZERO)
	_check("shots leave the turret (%s)" % (muzzle - p.position), muzzle.distance_to(p.position + Vector3.UP * 1.4) < 1.3, true)
	p.play_hurt(30.0)
	_check_death(p)


## Dead it does not drop: it sinks slowly, short circuits jerking it, until its belly is on the ground; revived it gets up.
func _check_death(p: Player) -> void:
	for i in roundi(1.0 / DT):
		_draw(p)
	var down := [0]
	p.rig.collapsed.connect(func() -> void: down[0] += 1)
	var stood := _belly(p)
	p.alive = false
	p.motor["grounded"] = true
	var most := 0.0
	var last := stood
	for i in roundi(WalkerRig.FALL_TIME * 0.5 / DT):
		_draw(p)
		p.rig.short_out(0.5 if i % 20 == 0 else 0.0)
		most = maxf(most, last - _belly(p))
		last = _belly(p)
	_check("half way through its fall it is still up (m: %.2f of %.2f)" % [last, stood], last > stood * 0.35 and last < stood * 0.9, true)
	_check("... and has gone down without a drop (most in a frame, m: %.3f)" % most, most < 0.02, true)
	_check("... and has not come to lie", down[0], 0)
	for i in roundi((WalkerRig.FALL_TIME * 0.5 + 1.0) / DT):
		_draw(p)
	_check("dead it lies dark", [p.rig.fallen(), p.rig._light], [1.0, 0.0])
	_check("... on its belly (m over the ground: %.3f)" % _belly(p), absf(_belly(p)) < 0.06, true)
	_check("... and has come down once", down[0], 1)
	p.alive = true
	for i in roundi(2.0 / DT):
		_draw(p)
	_check("revived it stands again (m: %.2f)" % _belly(p), absf(_belly(p) - stood) < 0.05, true)


## How high the middle of its belly is over the ground it stands on.
func _belly(p: Player) -> float:
	return p.rig.on_body(Vector3(0.0, 0.6, 0.0)).y - p.position.y


## On the pedestal of the menu it stands on its feet and shows off every turret.
func _check_menu() -> void:
	var stage := MenuStage.new()
	add_child(stage)
	stage.show_model(Models.path_of("hex"), (Content.characters["hex"] as CharacterDef).rig)
	_check("it stands on the pedestal", stage.rig != null, true)
	for i in 120:
		stage._process(DT)
	var floor_at: float = stage._pivot.global_position.y
	_check("all feet on it", stage.rig.legs.all(func(l: WalkerRig.Leg) -> bool:
		return not l.planted or absf(l.at.y - floor_at) < 0.01), true)
	for shown: Array in [["cast", "rail_shot"], ["cast", "mortar_shot"], ["attack", "twin_guns"], ["heavy", "overrun"]]:
		stage.preview(shown[0], shown[1])
		for i in 20:
			stage._process(DT)
		_check("shows off %s" % shown[1], stage.rig._shown, shown[1])
	stage.preview("heavy")
	stage.show_model(Models.PLAYER)
	_check("and makes way for another", [stage.rig == null, stage.animator != null], [true, true])
	stage.free()


func _draw(p: Player) -> void:
	p.visual.global_transform = Transform3D(Basis(Vector3.UP, p.yaw), p.position)
	p._pose(DT)


func _player() -> Player:
	_peers += 1
	var p := _world._create_player(_peers, "T%d" % _peers, false, SKY + Vector3(_peers % 5 * 40.0, 0.0, 0.0))
	_world.set_character(p, "hex")
	p.recompute_stats()
	p.stats["crit_chance"] = 0.0
	p.mana = float(p.stats.max_mana)
	return p


## What the run has counted for the player's profile.
func _fact(p: Player, id: String) -> int:
	_world.stats.tick(DT)  # it has played
	return int(_world.stats.record_for(p.peer_id, false, false).facts.get(id, 0))


func _ref(p: Player) -> Dictionary:
	return {"kind": "player", "id": p.peer_id}


func _enemy(p: Player, dist: float) -> int:
	var slot := _world.enemies.spawn("spider", p.position, {}, 100.0)
	_world.enemies.hp[slot] = 1000.0
	_world.enemies.pos[slot] = p.eye() + Vector3(0.0, -0.35, -dist)
	_world.enemies.vel[slot] = Vector3.ZERO
	return slot


func _lost(slot: int) -> float:
	return snappedf(1000.0 - _world.enemies.hp[slot], 0.01)


func _events(kind: String) -> Array:
	return _world.events.filter(func(e: Array) -> bool: return e[0] == kind)


## A tick of the server; the player stays where it is.
func _tick(p: Player, pressed: Array) -> void:
	var at := p.position
	_step(p, pressed)
	p.position = at
	p.velocity = Vector3.ZERO


func _step(p: Player, pressed: Array) -> void:
	p.last_received_seq += 1
	p.input_queue.append([p.last_received_seq, 0.0, 0.0, p.yaw, p.pitch, 0,
		pressed.map(func(id: String) -> int: return Abilities.index_of(id)), 0])
	p.server_tick(DT)
	p.stats["crit_chance"] = 0.0
	_world._run_delayed(DT)
	_world.run_time += DT
	_world.tick += 1
	if _world.tick % 2 == 0:
		_world.projectiles.step(DT * 2.0)


func _run(p: Player, seconds: float, pressed: Array = []) -> void:
	for i in roundi(seconds / DT):
		_tick(p, pressed)


func _check_near(what: String, got: float, want: float, margin: float) -> void:
	_check("%s (%.3f)" % [what, got], absf(got - want) <= margin, true)


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
