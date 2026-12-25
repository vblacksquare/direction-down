extends Node
## A throw held back (WeaponDef.charge_time) on a real server-side World: a click is still the ordinary throw, a longer
## hold makes the spear faster, a full one twice as fast, and calls ghost lightning on the first body it hits. What
## lets it down, what waits for it, and that the client counts the same. Then the pose and what shows the charge.
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/charged_throw.gd

const SKY := Vector3(0.0, 300.0, 0.0)
const DT := 1.0 / 60.0
const TICK := 1.0 / 30.0

var _world: World
var _peer := 0
var _frames := 0
var _failed := 0


func _ready() -> void:
	Mods.load_all("server")
	Content.register_item(ItemDef.new({"id": "test_spear", "charges": {"spear_throw": 1}}, "test"))
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)
	_world.ready_peers[1] = true  # nobody listening, nothing is told


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_check_speed()
	_check_lightning()
	_check_fist()
	_check_let_down()
	_check_dash()
	_check_prediction()
	_check_plain()
	_check_pose()
	_check_look()
	_check_hero()
	print("[test] charged_throw: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_speed() -> void:
	var w := _spear()
	var own: float = (Content.projectiles["spear"] as ProjectileDef).speed
	_check_near("a full charge takes three ordinary wind-ups", w.charge_time, w.throw_time * 3.0, 0.001)
	# Seconds held, the speed it flies at, seconds from the press until it leaves the hand.
	for c: Array in [[DT, 1.0, w.throw_time], [w.throw_time, 1.0, w.throw_time * (1.0 + WeaponDef.LET_GO)],
			[(w.throw_time + w.charge_time) * 0.5, 1.5, 0.8 + w.throw_time * WeaponDef.LET_GO],
			[w.charge_time + 0.05, 2.0, 1.25 + w.throw_time * WeaponDef.LET_GO],
			[w.charge_time + 2.0, 2.0, 3.2 + w.throw_time * WeaponDef.LET_GO]]:
		var p := _player()
		var gone := _throw(p, c[0])
		var name_ := "held for %.2f s: " % c[0]
		_check_near(name_ + "its speed", gone.speed / own, c[1], 0.04)
		_check_near(name_ + "it leaves the hand", gone.after, c[2], 3.0 * DT)
		_world.thrown.clear()
	var quick := _player()
	quick.stats["attack_speed_pct"] = 100.0
	_check_near("attack speed charges faster", _throw(quick, w.charge_time * 0.5 + 0.05).speed / own, 2.0, 0.01)
	_world.thrown.clear()


## Full, it brings lightning down on the first body, whether or not the spear kills it, and that runs on.
func _check_lightning() -> void:
	var full := _spear().charge_time + 0.05
	for c: Array in [["partly charged", full * 0.7, 100000.0, 0], ["fully charged", full, 100000.0, 1], ["... if it kills", full, 1.0, 1]]:
		var p := _player()
		p.stats["crit_chance"] = 0.0
		var first := _enemy(p, 10.0, c[2])
		var beside := _enemy(p, 10.0, 100000.0, 4.0)
		_world.events.clear()
		_throw(p, c[1])
		for i in 40:
			_tick(p, [])
		var bolts := _world.events.filter(func(e: Array) -> bool: return e[0] == "spear_bolt")
		_check("%s: bursts of lightning" % c[0], bolts.size(), c[3])
		_check("%s: ... each in the body, going level" % c[0],
			bolts.all(func(e: Array) -> bool: return is_zero_approx((e[2] as Vector3).y)), true)
		_check("%s: the one beside it is hurt" % c[0], _world.enemies.hp[beside] < 100000.0, c[3] == 1)
		if c[3] == 1 and c[2] > 1.0:
			var lost: float = c[2] - _world.enemies.hp[first]
			_check("%s: more than the spear's own damage (%.0f)" % [c[0], lost], lost > _spear().damage + 30.0, true)
		_world.enemies.clear()
		_world.thrown.clear()
	var p := _player()
	for k in 3:
		_enemy(p, 8.0 + 3.0 * k, 1.0)
	_world.events.clear()
	_throw(p, full)
	for i in 40:
		_tick(p, [])
	_check("one throw is one bolt, however many it goes through",
		_world.events.filter(func(e: Array) -> bool: return e[0] == "spear_bolt").size(), 1)
	_world.enemies.clear()
	_world.thrown.clear()


## The ghost grasp can be called with a throw held back, which then goes through everyone in the fist with one bolt.
func _check_fist() -> void:
	var p := _player()
	p.stats["crit_chance"] = 0.0
	var caught: Array[int] = []
	for k in 6:
		caught.append(_enemy(p, 12.0 + 0.5 * k, 100000.0))
	_hold(p, 1.0)
	_tick(p, ["spear_throw", "ghost_grasp"])
	_check("the hand is called", int(_world.counters.abilities.get("ghost_grasp", 0)), 1)
	_check("... and the throw still held back", Abilities.winding(p.ability_state), true)
	for i in caught:
		_world.enemies.hold(i, _world.enemies.pos[i], 5.0)
		Effects.apply(_world, {"kind": "player", "id": p.peer_id}, {"kind": "enemy", "id": i}, "grasped", 5.0)
	_world.events.clear()
	for i in 40:
		_tick(p, ["spear_throw"])
	for i in 60:
		_tick(p, [])
	_check("it goes through all in the fist", caught.filter(func(i: int) -> bool: return _world.enemies.hp[i] < 100000.0 - 50.0).size(), 6)
	_check("... with one bolt", _world.events.filter(func(e: Array) -> bool: return e[0] == "spear_bolt").size(), 1)
	_world.enemies.clear()
	_world.thrown.clear()


func _check_let_down() -> void:
	var p := _player()
	for how: String in ["a stun", "a pause"]:
		_hold(p, 1.0)
		_check(how + ": it is held back", [Abilities.winding(p.ability_state), Abilities.hand_empty(p.ability_state)], [true, false])
		if how == "a stun":
			Effects.apply(_world, {"kind": "none", "id": 0}, {"kind": "player", "id": p.peer_id}, "stun", 0.1)
			_tick(p, ["spear_throw"])
		else:
			p.discard_input()
		for i in 60:
			_tick(p, [])
		_check(how + " lets it down without a throw", [_world.thrown.out(p.peer_id), p.ability_state["spear_throw"][0]], [false, 3])
	var bolts := int(_world.counters.abilities.get("hand_bolt", 0))
	for i in 20:
		_tick(p, ["spear_throw", "hand_bolt"])
	_check("the other hand waits for the throw", int(_world.counters.abilities.get("hand_bolt", 0)), bolts)
	p.ability_state["spear_throw"][WeaponDef.ROUNDS] = 1
	_spear().start_reload(p.ability_state["spear_throw"])
	_check("no reload with one held back", p.ability_state["spear_throw"][WeaponDef.RELOAD], 0.0)


## A dash keeps the charge as it is; let go in it, the spear goes when it is over.
func _check_dash() -> void:
	var p := _player()
	_hold(p, 1.0)
	var before := float(p.ability_state["spear_throw"][WeaponDef.GAUGE])
	_tick(p, ["spear_throw", "dash"])
	for i in 6:
		_tick(p, [])
	_check("in a dash it waits", [PlayerMotor.carried(p.motor), p.ability_state["spear_throw"][0]], [true, 3])
	_check_near("... and keeps its charge", p.ability_state["spear_throw"][WeaponDef.GAUGE], before, 0.03)
	for i in 60:
		_tick(p, [])
	_check("after it the spear goes", _world.thrown.out(p.peer_id), true)
	_world.thrown.clear()


func _check_prediction() -> void:
	var p := _player()
	var copy := _player()
	var same := true
	for i in 900:
		# Holds of all lengths, a dash now and then.
		var pressed: Array = ["spear_throw"] if i % 130 < (i / 130) * 14 + 3 else []
		if i % 170 == 40:
			pressed = pressed + ["dash"]
		_tick(p, pressed)
		var at := copy.position
		copy._simulate(p.last_frame, DT)
		copy.position = at
		same = same and copy.ability_state["spear_throw"] == p.ability_state["spear_throw"] \
			and copy.drawn.get("spear_throw") == p.drawn.get("spear_throw")
	_check("the client counts the charge as the server does", same, true)
	_world.thrown.clear()


## Without a charge_time a throwing weapon goes at the press and repeats, as ever.
func _check_plain() -> void:
	var w := WeaponDef.new({"class": "throwing", "projectile": "spear"})
	var s := [3, 0.0, 3, 0.0, 0.0]
	_check("no charge by default", [w.charge_time, w.speed_mult(1.0), w.winding(s)], [0.0, 1.0, false])
	w.spend(s)
	_check_near("... and the whole wind-up from the press", w.leaves_in(s), w.throw_time, 0.001)


## The arm is held back as long as the button is, then throws; the polearm stays in the hand.
func _check_pose() -> void:
	var model := Models.player(Palette.solid(Color.WHITE), Palette.solid(Color.WHITE))
	if model == null:
		return  # the model is not built in this checkout
	add_child(model)
	var sk: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	sk.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	var clips := Models.animation_player(model)
	clips.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var animator := PlayerAnimator.new(clips)
	var frame := func() -> void:
		animator.update(DT, Vector3.ZERO, Vector3.FORWARD, true)
		clips.advance(DT)
		sk.advance(DT)
		sk.notification(Skeleton3D.NOTIFICATION_UPDATE_SKELETON)
	var gone := [0]
	animator.thrown.connect(func() -> void: gone[0] += 1)
	var w := _spear()
	for held: int in [3, 72, 200]:
		gone[0] = 0
		for i in held:
			animator.wind_up(w.throw_time, clampf(i / 72.0, 0.0, 1.0))
			frame.call()
		_check("%d frames held: nothing has left the hand" % held, [gone[0], animator._throw.winding()], [0, true])
		var blade := animator.weapon_pose().basis.y.normalized()
		if held > 60:
			_check("the blade points ahead (%s)" % blade, blade.dot(Vector3.FORWARD) > 0.8, true)
		var release := w.let_go_time(held * DT / w.charge_time)
		animator.throw_weapon(-1, release)
		var frames := 0
		while gone[0] == 0 and frames < 100:
			frame.call()
			frames += 1
		_check_near("%d frames held: it goes when the server lets it" % held, frames * DT, release, DT * 1.5)
		for i in 90:
			frame.call()
	animator.wind_up(w.throw_time, 0.0)
	for i in 20:
		frame.call()
	animator.let_down()
	gone[0] = 0
	for i in 30:
		frame.call()
	_check("let down, the arm is free and nothing went", [gone[0], animator._throw._keys.is_empty()], [0, true])
	model.free()


func _check_look() -> void:
	var glow := ThrowCharge.new()
	_world.add_child(glow)
	var pole := Transform3D(Basis.IDENTITY, SKY)
	glow.advance(DT, pole, 0.0, true)
	_check("an ordinary throw shows no charge", glow.visible, false)
	var told := 0
	for i in 60:
		told += int(glow.advance(DT, pole, minf(i / 40.0, 1.0), true))
	_check("it says once that it is full", told, 1)
	_check("the liquid is all the way to the blade", float(glow._look.get_shader_parameter("front")) > 100.0, true)
	_check("... and a light runs in it", float(glow._look.get_shader_parameter("charge")) > 0.2, true)
	var before := glow._strands.basis.orthonormalized()
	for i in 60:
		glow.advance(DT, pole, 1.0, true)
	var turned := before.get_rotation_quaternion().angle_to(glow._strands.basis.orthonormalized().get_rotation_quaternion())
	_check("the threads turn slowly round the shaft (%.2f rad/s)" % turned, turned > 0.3 and turned < 1.5, true)
	for i in 20:
		glow.advance(DT, pole, 0.0, false)
	_check("thrown, it is gone", glow.visible, false)
	glow.free()
	var arc := HudWidgets.ChargeArc.new()
	arc.show_charge(0.9, DT)
	arc.show_charge(1.0, DT)
	_check("the crosshair flares up when it is full", arc._flare, 1.0)
	arc.free()


## In the match: a throw held to a full charge and long after, while the mana, and with it the ghostly parts, changes.
## The splash of a full charge dries up meanwhile and must not be part of the hero's model.
func _check_hero() -> void:
	var world := World.new()
	world.set_process(false)
	world.set_physics_process(false)
	add_child(world)
	world._s_spawn_player(7, "Hero", {"spear": 1}, Vector3.ZERO, 0.0, 0.0, "navij")
	var p: Player = world.players[7]
	p.set_process(false)
	p.snaps = [[0.0, Vector3.ZERO, 0.0, 0.0]]
	p.ability_state["spear_throw"][WeaponDef.GAUGE] = 1.0
	var splashed := false
	for i in 90:
		p.mana = float(p.stats["max_mana"]) * (0.2 + 0.6 * (i % 2))
		p._show_mana_on_ghost()
		p._pose(DT)
		for splash: GhostSplash in world.find_children("*", "GhostSplash", true, false):
			splashed = true
			_check("the splash is not in the model", p.visual.is_ancestor_of(splash), false)
			splash._process(DT)
	_check("a full charge splashes", splashed, true)
	var bare := MeshInstance3D.new()
	p.visual.add_child(bare)
	p.set_ghost_presence(0.4)
	_check("a part without a mesh does no harm", Models._drawn_under(p.visual).has(bare), false)
	world.free()


# --- Helpers -------------------------------------------------------------------

func _spear() -> WeaponDef:
	return (Content.abilities["spear_throw"] as AbilityDef).weapon


func _player() -> Player:
	_peer += 1
	var p := _world._create_player(_peer + 100, "T%d" % _peer, false, SKY)
	p.items = {"spear": 1, "test_spear": 2, "ghost_hand": 1, "ghost_grasp": 1, "skill_dash": 1}
	p.recompute_stats()
	p.mana = p.stats["max_mana"]
	return p


func _enemy(p: Player, dist: float, health: float, aside: float = 0.0) -> int:
	var slot := _world.enemies.spawn("spider", p.position, {}, 100.0)
	_world.enemies.hp[slot] = health
	_world.enemies.pos[slot] = PlayerMotor.aim_origin(p.position, 0.0) + Vector3(aside, -0.35, -dist)
	_world.enemies.vel[slot] = Vector3.ZERO
	return slot


func _hold(p: Player, seconds: float) -> void:
	for i in roundi(seconds / DT):
		_tick(p, ["spear_throw"])


## Holds the button this long. {"speed": of the flight, "after": seconds from the press until it left the hand}.
func _throw(p: Player, held: float) -> Dictionary:
	_hold(p, held)
	var after := roundi(held / DT) * DT
	for i in 60:
		if _world.thrown.flights.has(p.peer_id):
			return {"speed": (_world.thrown.flights[p.peer_id][0].vel as Vector3).length(), "after": after}
		_tick(p, [])
		after += DT
	return {"speed": 0.0, "after": 0.0}


## One server tick with these abilities pressed; the player hangs where it was.
func _tick(p: Player, pressed: Array) -> void:
	var at := p.position
	p.last_received_seq += 1
	p.input_queue.append([p.last_received_seq, 0.0, 0.0, p.yaw, p.pitch, 0,
		pressed.map(func(id: String) -> int: return Abilities.index_of(id)), 0])
	p.server_tick(DT)
	p.position = at
	p.velocity = Vector3.ZERO
	_world._run_delayed(DT)
	_world.tick += 1
	if _world.tick % 2 == 0:
		_world.thrown.step(TICK)


func _check_near(what: String, got: float, want: float, tolerance: float) -> void:
	if absf(got - want) > tolerance:
		_failed += 1
		print("[test] FAILED %s: got %.4f, want %.4f" % [what, got, want])


func _check(what: String, got: Variant, want: Variant) -> void:
	if got != want:
		_failed += 1
		print("[test] FAILED %s: got %s, want %s" % [what, got, want])
