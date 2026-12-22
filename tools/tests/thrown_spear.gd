extends Node
## The thrown spear. Server: it leaves the hand after the wind-up, goes through what it kills, sticks in the first
## body that lives or in the level, and is back later the farther it flew; until then nothing that needs it in hand
## goes off, and the throw does not slow the player. Client: it is drawn from the hand to where it stuck and back,
## the hand is empty meanwhile, and the poses keep the shaft in the left hand. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/thrown_spear.gd
## --dump=FILE writes the hero's bones through a throw and a catch as JSON, to look at them in Blender.

const SKY := Vector3(0.0, 300.0, 0.0)
const DT := 1.0 / 60.0
const TICK := 1.0 / 30.0

var _palm := Vector3.FORWARD  # which way the right palm faces, in the hand's space
var _world: World
var _frames := 0
var _failed := 0


func _ready() -> void:
	Mods.load_all("server")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_check_content()
	_check_throw()
	_check_sticks()
	_check_distance()
	_check_refused()
	_check_prediction()
	_check_run()
	_check_lost()
	_check_view()
	_check_poses()
	print("[test] thrown_spear: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_content() -> void:
	var items: Dictionary = Content.characters["spearman"].items
	var granted := Abilities.owned(items)
	_check("the spearman throws", granted.has("spear_throw"), true)
	for id: String in granted:
		var def: AbilityDef = Content.abilities[id]
		_check("%s is no melee blow" % id, def.reach > 5.0, true)


func _check_throw() -> void:
	var p := _player(1)
	var weak := _enemy(p, 6.0, 1.0)
	var second := _enemy(p, 9.0, 1.0)
	var tough := _enemy(p, 12.0, 1000.0)
	var behind := _enemy(p, 15.0, 1000.0)
	p.mana = 0.0
	_tick(p, ["spear_throw"])
	_check("the charge is spent at the click", p.ability_state["spear_throw"][0], 0)
	_check("nothing flies during the wind-up", _world.thrown.flights.is_empty(), true)
	_run(p, ThrowLayer.RELEASE + DT)
	_check("then it does", _world.thrown.flights.has(1), true)
	_check("in the air nobody knows when it is back", p.ability_state["spear_throw"][1], Abilities.OUT)
	_run(p, 0.6)
	_check("it kills what is too weak", [_world.enemies.alive[weak], _world.enemies.alive[second]], [0, 0])
	_check("and wounds the first that is not", _world.enemies.hp[tough] < 1000.0, true)
	_check("where it stops", _world.enemies.hp[behind], 1000.0)
	_check("it shoves that one away", _world.enemies.vel[tough].z < -0.5, true)
	_check("three hits give mana", p.mana > 15.0, true)
	_check("it has landed", _world.thrown.flights.is_empty(), true)
	_run(p, 2.0)
	_check("and it is back", p.ability_state["spear_throw"][0], 1)
	_world.enemies.clear()


## Into the ground, from where a player really stands.
func _check_sticks() -> void:
	var p := _player(2)
	p.teleport(_world.level.player_spawn_point(_world.rng))
	p.pitch = -0.5
	var state := _throw_and_land(p)
	_check("it sticks in the ground", state.landed, true)
	_check("at the ground", absf(state.at.y - _world.level.height_at(state.at.x, state.at.z)) < 1.0, true)


func _check_distance() -> void:
	var p := _player(3)
	var times: Array = []
	for dist: float in [4.0, 14.0, 24.0]:
		_world.enemies.clear()
		_enemy(p, dist, 1000.0)
		_tick(p, ["spear_throw"])
		var time := DT
		while p.ability_state["spear_throw"][0] == 0 and time < 10.0:
			_tick(p, [])
			time += DT
		times.append(time)
	_check("the farther it flies, the longer it is away %s" % [times],
		times[0] + 0.2 < times[1] and times[1] + 0.2 < times[2], true)
	_check("but never for long", times[2] < 3.0, true)
	_world.enemies.clear()
	p.pitch = 1.4
	_tick(p, ["spear_throw"])
	_run(p, 6.0)
	_check("thrown at the sky it comes back too", p.ability_state["spear_throw"][0], 1)


func _check_refused() -> void:
	var p := _player(4)
	_tick(p, ["spear_throw"])
	var shots := int(_world.counters.abilities.get("hand_bolt", 0))
	var throws := int(_world.counters.abilities.get("spear_throw", 0))
	var dashes := int(_world.counters.abilities.get("dash", 0))
	for i in 20:
		_tick(p, ["spear_throw", "hand_bolt"])
	_check("without the spear no second throw", int(_world.counters.abilities.get("spear_throw", 0)), throws)
	_check("... and no bolt", int(_world.counters.abilities.get("hand_bolt", 0)), shots)
	_tick(p, ["dash"])
	_check("... but the dash goes", int(_world.counters.abilities.get("dash", 0)), dashes + 1)
	_run(p, 6.0)
	_tick(p, ["hand_bolt"])
	_check("with it the bolt goes again", int(_world.counters.abilities.get("hand_bolt", 0)), shots + 1)


## From the moment it lands the client counts down to the same frame as the server.
func _check_prediction() -> void:
	var p := _player(5)
	_enemy(p, 8.0, 1000.0)
	_tick(p, ["spear_throw"])
	while float(p.ability_state["spear_throw"][1]) >= Abilities.OUT:
		_tick(p, [])
	var copy := p.ability_state.duplicate(true)
	var frames := [0, 0]
	while p.ability_state["spear_throw"][0] == 0:
		_tick(p, [])
		frames[0] += 1
	while copy["spear_throw"][0] == 0:
		Abilities.recharge(copy, DT)
		frames[1] += 1
	_check("the client knows when it is back", frames[1], frames[0])
	_world.enemies.clear()


## The throw takes nothing from the run.
func _check_run() -> void:
	var went: Array = []
	for throws in [false, true]:
		var p := _player(6 if throws else 7)
		p.teleport(_world.level.player_spawn_point(_world.rng))
		p.motor = PlayerMotor.new_state()
		for i in 60:
			p._simulate([0, 0.0, -1.0, 0.0, 0.0, NetConst.BTN_SPRINT,
				[Abilities.index_of("spear_throw")] if throws and i == 20 else [], 0], DT)
			if i == 40:
				went.append(Vector2(p.velocity.x, p.velocity.z).length())
	_check("as fast with a throw as without (%s)" % [went], absf(went[0] - went[1]) < 0.3, true)


func _check_lost() -> void:
	var p := _player(8)
	_tick(p, ["spear_throw"])
	_run(p, 0.3)
	p.alive = false
	_world.thrown.step(TICK)
	_check("the dead get nothing back", _world.thrown.flights.has(8), false)
	p.alive = true
	p.reset_status()
	p.recompute_stats()
	_check("a new life starts with the spear", p.ability_state["spear_throw"][0], 1)
	_tick(p, ["spear_throw"])
	_run(p, 0.3)
	_world.thrown.clear()


## The drawn spear: from the hand to where it stuck and back into the hand.
func _check_view() -> void:
	var p := _world._create_player(9, "T9", false, SKY)
	p.items = {"spear": 1}
	p.recompute_stats()
	p._build_visual()
	if p.animator == null:
		return  # the model is not built in this checkout
	p.visual.global_position = SKY
	_world.enemy_view = EnemyView.new()
	_world.add_child(_world.enemy_view)
	_world.enemy_view.setup(false, _world.level)
	var view := ThrownView.new()
	view.world = _world
	view.set_process(false)
	_world.thrown_view = view
	_world.add_child(view)
	var def: ProjectileDef = Content.projectiles["spear"]
	p.ability_state["spear_throw"][0] = 0
	view.launch(p, def, SKY + Vector3(0.6, 1.6, 0.0), Vector3(0.0, 0.0, -38.0))
	_check("the hand is empty", view.out(9), true)
	var node: Node3D = view._weapons[9].node
	_check("it starts from the hand", node.global_position.distance_to(p.weapon_pose().origin) < 0.05, true)
	var drawn := node.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var box := drawn.transform * drawn.mesh.get_aabb()
	_check("the polearm alone is drawn, along its bone (%s)" % box,
		box.size.y > 2.0 and box.size.y < 2.8 and box.size.x < 0.6 and box.size.z < 0.6, true)
	for i in 12:
		view._process(DT)
	_check("it flies", node.global_position.z < SKY.z - 4.0, true)
	var at := SKY + Vector3(0.0, 0.0, -10.0)
	view.stick(9, at, Vector3(0.0, -0.3, -1.0).normalized(), 0, 0.4, 0.3)
	view._process(DT)
	_check("it stays where it stuck", node.global_position.distance_to(at) < 1.5, true)
	var stuck := node.global_position
	for i in 18:
		view._process(DT)
	_check("... for a while", node.global_position.distance_to(stuck) < 0.1, true)
	var near := INF
	for i in 40:
		if view.out(9):
			view._process(DT)
			if is_instance_valid(node) and view.out(9):
				near = node.global_position.distance_to(p.weapon_pose().origin)
	_check("it comes back to the hand (%.2f m)" % near, near < 1.0, true)
	_check("and is in it", view.out(9), false)
	view.launch(p, def, SKY, Vector3(0.0, 0.0, -38.0))
	p.alive = false
	view._process(DT)
	_check("a dead player's spear is gone", view.out(9), false)
	_world.thrown_view = null


## The hero's bones through every throw, empty hands and a catch, and through every cast, standing and running.
func _check_poses() -> void:
	var seen := {}
	for i in 200:
		var now := AnimStates.another(5, int(seen.get("last", -1)))
		_check("not the same one twice in a row", now != int(seen.get("last", -1)), true)
		seen["last"] = now
		seen[now] = true
	_check("every variation comes up", seen.size(), 6)
	var dump: Array = []
	for speed: float in [0.0, 5.0]:
		var throws: Array = range(ThrowLayer.THROWS.size()).map(_film_throw.bind(speed, dump))
		var casts: Array = range(CastLayer.CASTS.size()).map(_film_cast.bind(speed, dump))
		if throws[0] == null:
			return  # no model
		_check("five throws", throws.size(), 5)
		_check("five casts", casts.size(), 5)
		_check_different("throws", throws)
		_check_different("casts", casts)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--dump="):
			FileAccess.open(arg.trim_prefix("--dump="), FileAccess.WRITE).store_string(JSON.stringify(dump))


## No two of the hand's paths are the same: somewhere they are a hand's breadth apart.
func _check_different(what: String, paths: Array) -> void:
	for a in paths.size():
		for b in a:
			var most := 0.0
			for i in paths[a].size():
				most = maxf(most, (paths[a][i] as Vector3).distance_to(paths[b][i]))
			_check("%s %d and %d differ (%.2f m)" % [what, b, a, most], most > 0.1, true)


## The left hand's path through one of the throws.
func _film_throw(which: int, speed: float, dump: Array) -> Variant:
	var stage := Stage.new(self, speed)
	if stage.model == null:
		return null
	var name_ := "throw %d at %.0f m/s: " % [which, speed]
	var animator := stage.animator
	_check(name_ + "the body moves on its own", String(stage.clips.assigned_animation), "run" if speed > 0.0 else "idle")
	var released := [-1.0]
	animator.thrown.connect(func() -> void:
		released[0] = stage.clock
		animator.set_empty(true))
	stage.clock = 0.0
	animator.throw_weapon(which)
	var path: Array[Vector3] = []
	var fastest := 0.0
	var whip := 0.0
	var grip := 0.0
	var ahead := 1.0
	for i in 100:
		if i == 66:
			animator.catch_weapon()
		if i == 66 + int(ThrowLayer.CATCH_AT / DT):
			animator.set_empty(false)
		stage.frame()
		var hand: Vector3 = stage.probe.poses["hand.L"].origin
		if not path.is_empty():
			var hand_speed := hand.distance_to(path[-1]) / DT
			if stage.clock > 0.14 and stage.clock < ThrowLayer.RELEASE + DT * 1.5:
				whip = maxf(whip, hand_speed)
			else:
				fastest = maxf(fastest, hand_speed)
		path.append(hand)
		var pole: Transform3D = stage.probe.poses["polearm"]
		if animator._throw.empty():
			_check(name_ + "no polearm while it is away", pole.basis.get_scale().x < 0.01, true)
		else:
			grip = maxf(grip, pole.origin.distance_to(hand))
			if released[0] < 0.0:
				ahead = pole.basis.y.normalized().dot(Vector3.FORWARD)
		dump.append(stage.shot("throw", which, i * DT))
	_check_near(name_ + "it leaves the hand when the server launches it", released[0], ThrowLayer.RELEASE, DT * 1.5)
	_check(name_ + "the blade points ahead when it goes (%.2f)" % ahead, ahead > 0.95, true)
	_check(name_ + "the shaft stays in the left hand (%.2f m)" % grip, grip < 0.2, true)
	_check(name_ + "the hand does not jump (%.1f m/s)" % fastest, fastest < 22.0, true)
	_check(name_ + "the arm whips the spear away (%.1f m/s)" % whip, whip > 15.0 and whip < 35.0, true)
	stage.free_all()
	return path


## The right hand's path through one of the casts.
func _film_cast(which: int, speed: float, dump: Array) -> Variant:
	var stage := Stage.new(self, speed)
	if stage.model == null:
		return null
	var name_ := "cast %d at %.0f m/s: " % [which, speed]
	stage.clock = 0.0
	_check(name_ + "starts", stage.animator.cast(which), true)
	var path: Array[Vector3] = []
	var fastest := 0.0
	for i in 45:
		stage.frame()
		var hand: Transform3D = stage.probe.poses["hand.R"]
		if not path.is_empty():
			fastest = maxf(fastest, hand.origin.distance_to(path[-1]) / DT)
		path.append(hand.origin)
		if absf(stage.clock - CastLayer.RELEASE) < DT * 0.5:
			var out: float = stage.probe.poses["chest"].origin.z - hand.origin.z
			_check(name_ + "the hand is out in front when the bolt leaves it (%.2f m)" % out, out > 0.3, true)
			# the palm's side of the hand, as it is in the plain cast
			var turn := hand.basis.get_rotation_quaternion()
			if which == 0:
				_palm = turn.inverse() * Vector3.FORWARD
			var facing := (turn * _palm).dot(Vector3.FORWARD)
			_check(name_ + "the palm faces the target (%.2f)" % facing, facing > 0.85, true)
		dump.append(stage.shot("cast", which, i * DT))
	_check(name_ + "the hand does not jump (%.1f m/s)" % fastest, fastest < 22.0, true)
	stage.free_all()
	return path


## The hero moving straight ahead at a steady speed, drawn frame by frame by hand.
class Stage:
	var model: Node3D
	var animator: PlayerAnimator
	var clips: AnimationPlayer
	var probe := PoseProbe.new()
	var clock := 0.0
	var _speed := 0.0
	var _at := Vector3.ZERO
	var _sk: Skeleton3D

	func _init(parent: Node, speed: float) -> void:
		model = Models.player(Palette.solid(Color.WHITE), Palette.solid(Color.WHITE))
		if model == null:
			return
		parent.add_child(model)
		_speed = speed
		_sk = model.find_children("*", "Skeleton3D", true, false)[0]
		_sk.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
		clips = Models.animation_player(model)
		clips.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		animator = PlayerAnimator.new(clips)
		# Modifiers undo what they did after the frame: the pose is read from inside, by one that comes last.
		_sk.add_child(probe)
		for i in 60:
			frame()

	func frame() -> void:
		_at += Vector3.FORWARD * _speed * DT
		clock += DT
		animator.update(DT, _at, Vector3.FORWARD, true)
		clips.advance(DT)
		_sk.advance(DT)
		_sk.notification(Skeleton3D.NOTIFICATION_UPDATE_SKELETON)

	func shot(what: String, which: int, t: float) -> Dictionary:
		return {"what": what, "which": which, "speed": _speed, "t": t, "bones": probe.packed()}

	func free_all() -> void:
		model.free()


class PoseProbe:
	extends SkeletonModifier3D
	var poses: Dictionary = {}

	func _process_modification() -> void:
		var sk := get_skeleton()
		for i in sk.get_bone_count():
			poses[sk.get_bone_name(i)] = sk.get_bone_global_pose(i)

	func packed() -> Dictionary:
		var out := {}
		for bone: String in poses:
			var t: Transform3D = poses[bone]
			out[bone] = [t.basis.x.x, t.basis.x.y, t.basis.x.z, t.basis.y.x, t.basis.y.y, t.basis.y.z,
				t.basis.z.x, t.basis.z.y, t.basis.z.z, t.origin.x, t.origin.y, t.origin.z]
		return out


# --- Helpers -------------------------------------------------------------------

func _player(peer: int) -> Player:
	var p := _world._create_player(peer, "T%d" % peer, false, SKY + Vector3(peer * 50.0, 0.0, 0.0))
	p.items = {"spear": 1, "ghost_hand": 1, "skill_dash": 1, "skill_sprint": 1}
	p.recompute_stats()
	p.mana = p.stats["max_mana"]
	return p


## An enemy straight under the crosshair, `dist` metres away.
func _enemy(p: Player, dist: float, health: float) -> int:
	var slot := _world.enemies.spawn("spider", p.position, {}, 100.0)
	_world.enemies.hp[slot] = health
	_world.enemies.pos[slot] = PlayerMotor.aim_origin(p.position, 0.0) + Vector3(0.0, -0.35, -dist)
	_world.enemies.vel[slot] = Vector3.ZERO
	return slot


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


func _run(p: Player, seconds: float) -> void:
	for i in roundi(seconds / DT):
		_tick(p, [])


func _throw_and_land(p: Player) -> Dictionary:
	_tick(p, ["spear_throw"])
	var at := Vector3.ZERO
	for i in 300:
		_tick(p, [])
		if _world.thrown.flights.has(p.peer_id):
			at = _world.thrown.flights[p.peer_id].pos
		elif at != Vector3.ZERO:
			return {"landed": true, "at": at}
	return {"landed": false, "at": at}


func _check_near(what: String, got: float, want: float, tolerance: float) -> void:
	if absf(got - want) > tolerance:
		_failed += 1
		print("[test] FAILED %s: got %.4f, want %.4f" % [what, got, want])


func _check(what: String, got: Variant, want: Variant) -> void:
	if got != want:
		_failed += 1
		print("[test] FAILED %s: got %s, want %s" % [what, got, want])
