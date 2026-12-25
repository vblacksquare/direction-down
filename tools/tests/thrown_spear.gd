extends Node
## The thrown spears. Server: one leaves the hand after the wind-up, goes through what it kills and sticks in the first
## body that lives or in the level; the next has to be taken in hand first, and the reload brings all of them back.
## Until there is one in the hand no other is thrown, while the other abilities go on, and the throw does not slow the player. Client: each
## is drawn from the hand to where it stuck and back, the hand is empty meanwhile, and the poses keep the shaft in the
## left hand. Exits with code 1 if a check fails.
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
	# One more spear in the bundle and nothing else, as an item may give it (ItemDef.charges).
	Content.register_item(ItemDef.new({"id": "test_spear", "charges": {"spear_throw": 1}}, "test"))
	# The checks act on what they spawn at once: nothing here waits for it to come into the world (enemy_appear.gd).
	Hooks.on("enemy.spawned", func(ctx: Dictionary) -> void: ctx.world.enemies.settle(ctx.enemy))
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
	_check_straight()
	_check_sticks()
	_check_magazine()
	_check_refused()
	_check_prediction()
	_check_run()
	_check_lost()
	_check_pierce_events()
	_check_view()
	_check_liquid()
	_check_poses()
	_check_loose_rope()
	print("[test] thrown_spear: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_content() -> void:
	var items: Dictionary = Content.characters["navij"].items
	var granted := Abilities.owned(items)
	_check("the spearman throws", granted.has("spear_throw"), true)
	var alone := _world._create_player(60, "T60", false, SKY)
	alone.items = items.duplicate()
	alone.recompute_stats()
	_check("he starts with one spear", alone.ability_state["spear_throw"][WeaponDef.TOP], 1)
	alone.items["test_spear"] = 3
	alone.recompute_stats()
	_check("each one more is one more", alone.ability_state["spear_throw"][WeaponDef.ROUNDS], 4)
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
	_check("held back it is still in the magazine", p.ability_state["spear_throw"][0], 3)
	_tick(p, [])
	_check("a round is spent when the button is let go", p.ability_state["spear_throw"][0], 2)
	_check("it is still in the hand", Abilities.hand_empty(p.ability_state), false)
	_check("nothing flies during the wind-up", _world.thrown.flights.is_empty(), true)
	_run(p, _spear().throw_time + DT)
	_check("then it does", _world.thrown.flights.has(1), true)
	_check("and the hand is empty", Abilities.hand_empty(p.ability_state), true)
	_run(p, 0.6)
	_check("it kills what is too weak", [_world.enemies.alive[weak], _world.enemies.alive[second]], [0, 0])
	_check("and wounds the first that is not", _world.enemies.hp[tough] < 1000.0, true)
	_check("where it stops", _world.enemies.hp[behind], 1000.0)
	_check("it shoves that one away", _world.enemies.vel[tough].z < -0.5, true)
	_check("three hits give mana", p.mana > 15.0, true)
	_check("it has landed", [_world.thrown.flights.is_empty(), _world.thrown.landed[1].size()], [true, 1])
	_run(p, 3.0)
	_check("and stays there: nothing reloads by itself", [p.ability_state["spear_throw"][0], _world.thrown.out(1)], [2, true])
	_reload(p)
	_run(p, _spear().reload_time + 0.1)
	_check("the reload brings it back", [p.ability_state["spear_throw"][0], _world.thrown.out(1)], [3, false])
	_world.enemies.clear()


## It keeps to the crosshair's line whether or not something is under the crosshair.
func _check_straight() -> void:
	var peer := 20
	for shot: Array in [[0.0, 0.0], [0.0, 20.0], [0.2, 0.0], [-0.2, 0.0]]:  # pitch, metres to an enemy (0: none)
		var p := _player(peer)
		p.position = SKY  # _player puts high numbers outside the map
		peer += 1
		if shot[1] > 0.0:
			_enemy(p, shot[1], 1000.0)
		p.pitch = shot[0]
		_tick(p, ["spear_throw"])
		var aim := _world.ref_aim({"kind": "player", "id": p.peer_id})
		var off := 0.0
		var flown := 0.0
		for i in 60:
			_tick(p, [])
			for f: ThrownWeapons.Flight in _world.thrown.flights.get(p.peer_id, []):
				var way: Vector3 = f.pos - aim.origin
				off = maxf(off, way.cross(aim.dir).length())
				flown = maxf(flown, way.length())
		_check("it flies where the crosshair points (%s: %.2f m off in %.0f m)" % [shot, off, flown],
			off < 0.1 and flown > 10.0, true)
		_world.enemies.clear()
		_world.thrown.clear()


## Everybody is told of each body it goes through, at its near side, and of the one it stays in.
func _check_pierce_events() -> void:
	var p := _player(40)
	p.position = SKY
	_enemy(p, 6.0, 1.0)
	_enemy(p, 9.0, 1.0)
	var tough := _enemy(p, 12.0, 1000.0)
	var told: Array = []
	_world.ready_peers[1] = true  # nobody listening, nothing is told
	_tick(p, ["spear_throw"])
	for i in 60:
		_world.events.clear()
		_tick(p, [])
		for e: Array in _world.events:
			if e[0] in ["pierce", "stick"]:
				told.append(e)
	_world.ready_peers.clear()
	_check("two are gone through, the third keeps it", told.map(func(e: Array) -> String: return e[0]),
		["pierce", "pierce", "stick"])
	if told.size() == 3:
		var near: float = SKY.z - (told[0][2] as Vector3).z
		_check("shown on the near side of the body (%.2f m)" % near, near < 6.0 and near > 4.5, true)
		_check("it stays in the one that lives", told[2][4], _world.encode_ref({"kind": "enemy", "id": tough}))
	_world.enemies.clear()
	_world.thrown.clear()


## The liquid it trails and what splashes off a body.
func _check_liquid() -> void:
	var trail := GhostTrail.new()
	_world.add_child(trail)
	for i in 30:
		trail.follow(Transform3D(Basis.IDENTITY, SKY + Vector3.FORWARD * i * 38.0 * DT), 1.5)
		trail.advance(DT)
	var length: float = trail._points[-1][1] - trail._points[0][1]
	_check("the trail is as long as it lives (%.1f m)" % length, absf(length - GhostTrail.LIFE * 38.0) < 1.0, true)
	_check("it begins at the blade", (trail._points[-1][0] as Vector3).distance_to(SKY + Vector3(0.0, 1.5, -29 * 38.0 * DT)) < 0.01, true)
	var over := false
	var left := 0.0
	while not over and left < 2.0:
		over = trail.advance(DT)
		left += DT
	_check("soon after the flight it is gone (%.2f s)" % left, left < 0.4, true)
	trail.free()
	var splash := GhostSplash.burst(_world, SKY, Vector3.FORWARD)
	var look := splash.material_override as ShaderMaterial
	_check("nothing has splashed yet", float(look.get_shader_parameter("thrown")), 0.0)
	splash._process(GhostSplash.RUN)
	_check("then all of it has", float(look.get_shader_parameter("thrown")) > 0.99, true)
	splash._process(GhostSplash.HOLD + GhostSplash.DRY)
	_check("it dries up", float(look.get_shader_parameter("dry")) > 0.99, true)
	splash._process(GhostLightning.DROPS_TIME)
	_check("and is gone", splash.is_queued_for_deletion(), true)


## Into the ground, from where a player really stands.
func _check_sticks() -> void:
	var p := _player(2)
	p.teleport(_world.level.player_spawn_point(_world.rng))
	p.pitch = -0.5
	var state := _throw_and_land(p)
	_check("it sticks in the ground", state.landed, true)
	_check("at the ground", absf(state.at.y - _world.level.height_at(state.at.x, state.at.z)) < 1.0, true)


## Click after click it throws the whole magazine, one by one, then reloads by itself.
func _check_magazine() -> void:
	var w: WeaponDef = Content.abilities["spear_throw"].weapon
	var p := _player(3)
	p.pitch = 1.4
	var times: Array[float] = []
	var clock := 0.0
	var before := int(_world.counters.abilities.get("spear_throw", 0))
	while times.size() < 4 and clock < 10.0:
		_tick(p, ["spear_throw"] if roundi(clock / DT) % 2 == 0 else [])
		if int(_world.counters.abilities["spear_throw"]) > before:
			times.append(clock)
		before = int(_world.counters.abilities["spear_throw"])
		clock += DT
	_check_near("the second goes after the throw and the draw", times[1] - times[0], w.throw_time + w.draw_time, 2.5 * DT)
	_check_near("... and the third", times[2] - times[1], w.throw_time + w.draw_time, 2.5 * DT)
	_check_near("the fourth after the reload", times[3] - times[2], w.throw_time + w.reload_time, 3.5 * DT)
	_check("thrown at the sky they came back too", _world.thrown.landed.has(3), false)
	_world.thrown.clear()
	# Attack speed shortens all of it.
	var fast := _player(10)
	fast.stats["attack_speed_pct"] = 100.0
	_tick(fast, ["spear_throw"])
	_run(fast, w.throw_time * 0.5 + DT)
	_check("twice as fast out of the hand", _world.thrown.out(10), true)
	_run(fast, w.draw_time * 0.5)
	_tick(fast, ["spear_throw"])
	_tick(fast, [])
	_check("and the next one in it", fast.ability_state["spear_throw"][0], 1)
	_world.thrown.clear()


func _check_refused() -> void:
	var p := _player(4)
	_tick(p, ["spear_throw"])
	_tick(p, [])
	var shots := int(_world.counters.abilities.get("hand_bolt", 0))
	var throws := int(_world.counters.abilities.get("spear_throw", 0))
	var dashes := 0
	var early := 0
	while int(_world.counters.abilities.get("hand_bolt", 0)) == shots and early < 60:
		_check("no bolt before the throw is out of the hand", Abilities.throwing(p.ability_state), true)
		_tick(p, ["hand_bolt"])
		early += 1
	_check("... and at once when it is", [early > 1, Abilities.throwing(p.ability_state), Abilities.hand_empty(p.ability_state)],
		[true, false, true])
	for i in 10:
		_tick(p, ["spear_throw", "hand_bolt"])
	_check("without a spear in the hand no second throw", int(_world.counters.abilities.get("spear_throw", 0)), throws)
	_check("... but the bolt goes from the other one", [Abilities.hand_empty(p.ability_state),
		int(_world.counters.abilities.get("hand_bolt", 0))], [true, shots + 1])
	# The last one is out: all the way through the reload every other ability is his.
	var last := _player(41)
	last.items["ghost_grasp"] = 1
	last.recompute_stats()
	last.ability_state["spear_throw"][WeaponDef.ROUNDS] = 1
	_tick(last, ["spear_throw"])
	_tick(last, [])
	_run(last, _spear().throw_time + DT)
	for id: String in ["hand_bolt", "ghost_grasp", "dash"]:
		last.mana = last.stats["max_mana"]
		var before := int(_world.counters.abilities.get(id, 0))
		_tick(last, [id])
		_check("no spear left, reloading: %s goes" % id, [float(last.ability_state["spear_throw"][WeaponDef.RELOAD]) > 0.0,
			int(_world.counters.abilities.get(id, 0))], [true, before + 1])
		_tick(last, [])
	dashes = int(_world.counters.abilities.get("dash", 0))
	_tick(p, ["dash"])
	_check("... and the dash goes", int(_world.counters.abilities.get("dash", 0)), dashes + 1)
	_run(p, 1.0)
	shots = int(_world.counters.abilities.get("hand_bolt", 0))
	_tick(p, ["hand_bolt"])
	_check("with it the bolt goes again", int(_world.counters.abilities.get("hand_bolt", 0)), shots + 1)


## The client counts to the same frame as the server, through throws, draws and the reload.
func _check_prediction() -> void:
	var p := _player(5)
	var copy := _player(12)
	var same := true
	for i in 400:
		var pressed := ["spear_throw"] if i % 7 < 5 else []
		_tick(p, pressed)
		copy._simulate(p.last_frame, DT)
		same = same and copy.ability_state["spear_throw"] == p.ability_state["spear_throw"]
	_check("the client knows when it can throw", same, true)
	_world.thrown.clear()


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
	_run(p, _spear().throw_time + 0.1)
	p.alive = false
	_world.thrown.step(TICK)
	_check("the dead get nothing back", _world.thrown.flights.has(8), false)
	p.alive = true
	p.reset_status()
	p.recompute_stats()
	_check("a new life starts with all of them", p.ability_state["spear_throw"][0], 3)
	_tick(p, ["spear_throw"])
	_run(p, _spear().throw_time + 0.1)
	_world.thrown.clear()


## The drawn spear: from the hand to where it stuck and back into the hand.
func _check_view() -> void:
	var p := _world._create_player(9, "T9", false, SKY)
	p.items = {"spear": 1, "test_spear": 2}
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
	var from := SKY + Vector3(0.6, 1.6, 0.0)
	var state: Array = p.ability_state["spear_throw"]
	state[WeaponDef.ROUNDS] = 1
	view.launch(p, def, from, Vector3(0.0, 0.0, -38.0))
	_check("it is out", view.out(9), 1)
	var node: Node3D = view._weapons[0].node
	_check("it starts from the hand", node.global_position.distance_to(p.weapon_pose().origin) < 0.05, true)
	var drawn := node.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var box := drawn.transform * drawn.mesh.get_aabb()
	_check("the polearm alone is drawn, along its bone (%s)" % box,
		box.size.y > 2.0 and box.size.y < 2.8 and box.size.x < 0.6 and box.size.z < 0.6, true)
	for i in 12:
		view._process(DT)
	_check("it flies", node.global_position.z < SKY.z - 4.0, true)
	view.launch(p, def, from, Vector3(0.0, 0.0, -38.0))
	var second: Node3D = view._weapons[1].node
	view._process(DT)
	var at := SKY + Vector3(0.0, 0.0, -10.0)
	view.stick(9, at, Vector3(0.0, -0.3, -1.0).normalized(), 0, false)
	view._process(DT)
	_check("the one that is there stays where it stuck", node.global_position.distance_to(at) < 1.5, true)
	_check("... and not the other", second.global_position.distance_to(at) > 3.0, true)
	view.stick(9, at + Vector3.RIGHT, Vector3(0.0, -0.3, -1.0).normalized(), 0, false)
	for i in 60:
		view._process(DT)
	var stuck := node.global_position
	for i in 60:
		view._process(DT)
	_check("... until the reload", [node.global_position.distance_to(stuck) < 0.1, view.out(9)], [true, 2])
	state[WeaponDef.ROUNDS] = 0
	state[WeaponDef.WAIT] = 0.0
	state[WeaponDef.RELOAD] = _spear().recall_at() + 0.1
	_check("the bundle is empty by then", view.stock(p), 0)
	var near := INF
	var lowest := INF
	var stocks: Array = []
	var away_at := -1.0
	while float(state[WeaponDef.RELOAD]) > 0.0:
		Abilities.recharge(p.ability_state, DT)
		view._process(DT)
		p.animator.set_stock(view.stock(p))
		p.animator.set_empty(Abilities.hand_empty(p.ability_state))
		p.animator.update(DT, SKY, Vector3.FORWARD, true)
		for hand in view._hands:
			lowest = minf(lowest, hand.spot().y - SKY.y - p.animator.shoulder_height())
		if view.out(9) > 0:
			near = (view._weapons[0].node as Node3D).global_position.distance_to(p.animator.stow_pose().origin)
		elif away_at < 0.0:
			away_at = state[WeaponDef.RELOAD]
		if stocks.is_empty() or stocks[-1] != view.stock(p):
			stocks.append(view.stock(p))
	_check("a ghost hand waits for each above the shoulders (%.2f m)" % lowest, lowest > 0.25 and lowest < 1.0, true)
	_check("it puts them into the bundle (%.2f m)" % near, near < 0.3, true)
	_check("one after the other, then one is in the hand", stocks, [0, 1, 2])
	_check_near("in time for the hand to take one out", away_at, _spear().stowed_at(), 3.0 * DT)
	_check("nothing is left outside", [view.out(9), Abilities.hand_empty(p.ability_state)], [0, false])
	p.items = {"spear": 1, "test_spear": 7}
	p.recompute_stats()
	p.animator.set_stock(view.stock(p))
	p.animator.update(DT, SKY, Vector3.FORWARD, true)
	_check("of seven in store five are drawn", [view.stock(p), p.animator._throw._bundle.count()], [7, 5])
	p.items = {"spear": 1, "test_spear": 2}
	p.recompute_stats()
	state[WeaponDef.ROUNDS] = 2
	view.launch(p, def, SKY, Vector3(0.0, 0.0, -38.0))
	view.unthrow(9, SKY)
	_check("one that was not thrown is taken away", view.out(9), 0)
	view.launch(p, def, SKY, Vector3(0.0, 0.0, -38.0))
	for i in roundi((def.life + ThrownView.WAIT + 0.2) / DT):
		view._process(DT)
	_check("one the server never spoke of goes too", view.out(9), 0)
	view.launch(p, def, SKY, Vector3(0.0, 0.0, -38.0))
	p.alive = false
	view._process(DT)
	_check("a dead player's spear is gone", view.out(9), 0)
	_world.thrown_view = null


## The hero's bones through every throw, empty hands and the draw, and through every cast, standing and running.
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
	_check_cast_without_spear()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--dump="):
			FileAccess.open(arg.trim_prefix("--dump="), FileAccess.WRITE).store_string(JSON.stringify(dump))


## The bolt leaves an outstretched right hand with no polearm in the left one too, and while that one takes the next.
func _check_cast_without_spear() -> void:
	for speed: float in [0.0, 2.0, 6.0]:
		for drawn: float in [-1.0, 0.0, 0.1, 0.3]:  # seconds of the draw before the cast, below 0: none
			var stage := Stage.new(self, speed)
			if stage.model == null:
				return
			stage.animator.set_empty(true)
			for i in 30:
				stage.frame()
			if drawn >= 0.0:
				stage.animator.draw_weapon(_spear().draw_time)
				for i in int(drawn / DT):
					stage.frame()
			var started := stage.animator.cast(0)
			for i in roundi(CastLayer.RELEASE / DT):
				stage.frame()
			var out: float = stage.probe.poses["chest"].origin.z - stage.probe.poses["hand.R"].origin.z
			_check("%.0f m/s, %.1f s into the draw: the casting hand is out in front (%.2f m)" % [speed, drawn, out],
				started and out > 0.3, true)
			stage.free_all()


## No two of the hand's paths are the same: somewhere they are a hand's breadth apart.
func _check_different(what: String, paths: Array) -> void:
	for a in paths.size():
		for b in a:
			var most := 0.0
			for i in paths[a].size():
				most = maxf(most, (paths[a][i] as Vector3).distance_to(paths[b][i]))
			_check("%s %d and %d differ (%.2f m)" % [what, b, a, most], most > 0.1, true)


## With nothing in the bundle its rope hangs down, trails behind a runner and stays off the leg; with something in it
## it is tied round that.
func _check_loose_rope() -> void:
	for speed: float in [0.0, 6.0]:
		var stage := Stage.new(self, speed)
		if stage.model == null:
			return
		var bundle: WeaponBundle = stage.animator._throw._bundle
		stage.animator.set_stock(1)
		stage.frame()
		_check("tied round a spear", [bundle._rope.visible, bundle._loose.visible], [true, false])
		stage.animator.set_stock(0)
		for i in 180:
			stage.model.position = stage._at
			stage.frame()
		_check("an empty bundle is a loose rope", [bundle.visible, bundle._rope.visible, bundle._loose.visible],
			[true, false, true])
		var down := -bundle._loose.global_basis.y.normalized()
		_check("at %.0f m/s it hangs (%s)" % [speed, down], down.y < (-0.98 if speed == 0.0 else -0.8), true)
		_check("at %.0f m/s it stays off the leg" % speed, down.x < 0.01, true)
		if speed > 0.0:
			_check("it trails behind him", down.z > 0.05, true)
		stage.free_all()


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
	animator.set_stock(2)
	animator.throw_weapon(which)
	var path: Array[Vector3] = []
	var fastest := 0.0
	var whip := 0.0
	var grip := 0.0
	var ahead := 1.0
	for i in 130:
		if i == 66:
			animator.draw_weapon(ThrowLayer.DRAW_TIME)
		if i == 66 + roundi(ThrowLayer.DRAW_TIME / DT):
			_check(name_ + "the next one is out of the bundle before the draw is over", animator._throw._bundle.count(), 1)
			animator.set_empty(false)
			animator.set_stock(1)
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


func _spear() -> WeaponDef:
	return Content.abilities["spear_throw"].weapon


# --- Helpers -------------------------------------------------------------------

func _player(peer: int) -> Player:
	var p := _world._create_player(peer, "T%d" % peer, false, SKY + Vector3(peer * 50.0, 0.0, 0.0))
	p.items = {"spear": 1, "test_spear": 2, "ghost_hand": 1, "skill_dash": 1, "skill_sprint": 1}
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


func _reload(p: Player) -> void:
	p.last_received_seq += 1
	p.input_queue.append([p.last_received_seq, 0.0, 0.0, p.yaw, p.pitch, NetConst.BTN_RELOAD, [], 0])
	var at := p.position
	p.server_tick(DT)
	p.position = at


func _run(p: Player, seconds: float) -> void:
	for i in roundi(seconds / DT):
		_tick(p, [])


func _throw_and_land(p: Player) -> Dictionary:
	_tick(p, ["spear_throw"])
	var at := Vector3.ZERO
	for i in 300:
		_tick(p, [])
		if _world.thrown.flights.has(p.peer_id):
			at = _world.thrown.flights[p.peer_id][0].pos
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
