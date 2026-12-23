extends Node
## The weight of blows. Server: a push goes by the body's mass, lifts and interrupts light enemies no more often
## than it may, never moves a boss, hurts against walls and after falls, keeps out of the fog, and goes out with
## the "dmg" event. Client: the struck body flinches and holds, the attacker's animation stops, the dead are
## flung by the last blow, and the settings switch each off. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/combat_feel.gd

const DT := 1.0 / 30.0
## Far from anything: flat ground is looked for round it.
const AWAY := Vector3(400.0, 0.0, 400.0)

var _world: World
var _view: EnemyView
var _frames := 0
var _failed := 0
var _flat := Vector3.ZERO


func _ready() -> void:
	Mods.load_all("server")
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
	Settings.values = Settings.defaults()
	_flat = _find_flat()
	_check_weights()
	_check_launch()
	_check_interrupt()
	_check_falls_and_walls()
	_check_border()
	_check_event_and_hook()
	_view = EnemyView.new()
	_world.add_child(_view)
	_view.set_process(false)  # stepped by hand
	_view.setup(true, _world.level)
	_world.enemy_view = _view
	_world.feel = CombatFeel.new(_world)
	_check_view()
	_check_bodies()
	_check_hit_stop()
	_check_kill_event()
	_check_camera()
	print("[test] combat_feel: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check(what: String, got: Variant, want: Variant) -> void:
	if got != want:
		_failed += 1
		printerr("[test] FAILED %s: got %s, want %s" % [what, got, want])


# --- Server ------------------------------------------------------------------

## A place with level ground ten metres round, to push things about on.
func _find_flat() -> Vector3:
	var level := _world.level
	for x in range(-60, 61, 5):
		for z in range(-60, 61, 5):
			var h := level.height_at(x, z)
			var flat := true
			for dx in range(-10, 11, 2):
				for dz in range(-10, 11, 2):
					flat = flat and absf(level.height_at(x + dx, z + dz) - h) < 0.05
			if flat:
				return Vector3(x, h, z)
	_failed += 1
	printerr("[test] FAILED no flat ground in the level")
	return Vector3.ZERO


func _spawn(id: String, at: Vector3, elite := "") -> int:
	var i := _world.enemies.spawn(id, at, {}, 50.0, elite)  # tough enough to live through the blows
	_world.enemies.attack_cd[i] = 100.0
	return i


## One spear blow along +X.
func _spear(i: int) -> Dictionary:
	return Combat.deal(_world, {"kind": "none"}, {"kind": "enemy", "id": i}, 5.0, "physical", 1.0,
		{"source": "spear_throw", "dir": Vector3.RIGHT})


func _steps(seconds: float) -> void:
	_world.enemies_frozen = true  # nobody to walk to
	for n in ceili(seconds / DT):
		_world.enemies.step(DT)
	_world.enemies_frozen = false


func _check_weights() -> void:
	var e := _world.enemies
	var spider := _spawn("spider", _flat)
	var golem := _spawn("golem", _flat + Vector3(0.0, 0.0, 5.0))
	var boss := _spawn("rotten_treant", _flat + Vector3(0.0, 0.0, -6.0))
	_check("a spider weighs one", e.shoves.mass_of(spider), 1.0)
	_check("a golem by its definition", e.shoves.mass_of(golem), 6.0)
	_check("a boss is not to be moved", e.shoves.mass_of(boss), INF)
	_check("light: the spider only", [e.shoves.light(spider), e.shoves.light(golem), e.shoves.light(boss)],
		[true, false, false])
	var start := [e.pos[spider], e.pos[golem], e.pos[boss]]
	for i: int in [spider, golem, boss]:
		_spear(i)
	_steps(1.2)
	var moved := [e.pos[spider].x - start[0].x, e.pos[golem].x - start[1].x, e.pos[boss].x - start[2].x]
	_check("the spider flies", moved[0] > 1.5, true)
	_check("the golem hardly notices", moved[1] > 0.0 and moved[1] < 0.3, true)
	_check("the boss stands", absf(moved[2]) < 0.001, true)
	e.knock(boss, Vector3(20.0, 0.0, 0.0))
	_check("... shoved as well", e.vel[boss].x, 0.0)
	e.clear()


func _check_launch() -> void:
	var e := _world.enemies
	var i := _spawn("spider", _flat)
	_spear(i)
	_check("lifted off the ground", e.tossed[i], EnemyWorld.BLOWN)
	var up := e.vel[i].y
	_spear(i)
	_check("not again in the air", e.vel[i].y, up)
	_steps(0.9)
	_check("down again", e.tossed[i], 0)
	_spear(i)
	_check("... and not lifted again so soon", e.tossed[i], 0)
	_check("... only pushed", e.vel[i].x > 1.0, true)
	_steps(EnemyShoves.LAUNCH_GAP)
	_spear(i)
	_check("after a while it flies again", e.tossed[i], EnemyWorld.BLOWN)
	var elite := _spawn("spider", _flat + Vector3(0.0, 0.0, 4.0), "fast")
	_spear(elite)
	_check("an elite is only pushed", [e.tossed[elite], e.vel[elite].x > 0.5], [0, true])
	Dials.set_value("knockback", 0.0, "test")
	var still := _spawn("spider", _flat + Vector3(0.0, 0.0, -4.0))
	_spear(still)
	_check("the knockback dial takes it away", [e.tossed[still], e.vel[still]], [0, Vector3.ZERO])
	Dials.set_value("knockback", 1.0, "test")
	var dot := _spawn("spider", _flat + Vector3(0.0, 0.0, 8.0))
	Combat.deal(_world, {"kind": "none"}, {"kind": "enemy", "id": dot}, 1.0, "magical", 0.0,
		{"dot": true, "source": "spear_throw"})
	_check("damage over time pushes nothing", e.vel[dot], Vector3.ZERO)
	e.clear()


func _check_interrupt() -> void:
	var e := _world.enemies
	var i := _spawn("spider", _flat)
	var golem := _spawn("golem", _flat + Vector3(0.0, 0.0, 5.0))
	var elite := _spawn("spider", _flat + Vector3(0.0, 0.0, -5.0), "fast")
	for k: int in [i, golem, elite]:
		e.strike_wait[k] = 0.4
		Combat.deal(_world, {"kind": "none"}, {"kind": "enemy", "id": k}, 1.0, "physical", 1.0,
			{"impact": {"force": "heavy"}})
	_check("a heavy blow breaks off a light one's attack", e.strike_wait[i], -1.0)
	_check("... not a heavy one's, nor an elite's", [e.strike_wait[golem], e.strike_wait[elite]].map(
		func(w: float) -> bool: return w > 0.0), [true, true])
	e.strike_wait[i] = 0.4
	_check("... and not again so soon", e.shoves.interrupt(i), false)
	_steps(EnemyShoves.INTERRUPT_GAP + 0.1)
	e.strike_wait[i] = 0.4
	Combat.deal(_world, {"kind": "none"}, {"kind": "enemy", "id": i}, 1.0, "physical", 1.0,
		{"impact": {"force": "normal"}})
	_check("a normal blow breaks off nothing", e.strike_wait[i] > 0.0, true)
	e.clear()


func _check_falls_and_walls() -> void:
	var e := _world.enemies
	var i := _spawn("spider", _flat)
	_spear(i)
	var hp := e.hp[i]
	e.pos[i] = _flat + Vector3(0.0, 9.0, 0.0)  # as if it had been thrown down from there
	_steps(2.0)
	var lost := (hp - e.hp[i]) / e.max_hp[i]
	_check("a fall hurts a little", lost > 0.1 and lost <= EnemyShoves.FALL_MOST + 0.001, true)
	var j := _spawn("spider", _flat)
	_spear(j)
	hp = e.hp[j]
	_steps(2.0)
	_check("an ordinary flight does not", e.hp[j], hp)
	var k := _spawn("spider", _flat)
	_spear(k)
	hp = e.hp[k]
	e.shoves.walled(k, EnemyShoves.WALL_SPEED + 1.0)
	e.shoves.walled(k, EnemyShoves.WALL_SPEED + 1.0)
	_check("a wall hurts once in a flight", is_equal_approx(hp - e.hp[k], e.max_hp[k] * EnemyShoves.WALL_DAMAGE), true)
	e.clear()


func _check_border() -> void:
	var e := _world.enemies
	var level := _world.level
	var edge := Vector3(level.map_half + 0.5, 0.0, 0.0)
	var i := _spawn("spider", edge)
	_spear(i)
	_check("nothing is pushed further into the fog", e.vel[i].x, 0.0)
	var back := _spawn("spider", edge)
	Combat.deal(_world, {"kind": "none"}, {"kind": "enemy", "id": back}, 1.0, "physical", 1.0,
		{"source": "spear_throw", "dir": Vector3.LEFT})
	_check("... but back out of it", e.vel[back].x < -1.0, true)
	e.clear()


func _check_event_and_hook() -> void:
	var e := _world.enemies
	var i := _spawn("spider", _flat)
	_world.ready_peers[1] = true
	_world.events.clear()
	_spear(i)
	var sent: Array = _world.events.filter(func(ev: Array) -> bool: return ev[0] == "dmg")[0]
	var code: int = sent[8]
	_check("the event tells of the blow", [Impact.force_of(code), Impact.ability_of(code).id,
		code & Impact.LAUNCHED != 0], [Impact.HEAVY, "spear_throw", true])
	_world.events.clear()
	Combat.deal(_world, {"kind": "none"}, {"kind": "enemy", "id": i}, 1.0, "magical", 0.0)
	sent = _world.events.filter(func(ev: Array) -> bool: return ev[0] == "dmg")[0]
	_check("a blow that says nothing adds nothing", sent.size(), 8)
	_world.ready_peers.clear()
	_check("half a shotgun's pellets are no heavy blow",
		Impact.of({"source": "shotgun_blast", "push_share": 0.4}).force, Impact.NORMAL)
	_check("a charged spear pushes harder", Impact.of({"source": "spear_throw", "charge": 1.0}).push
		> Impact.of({"source": "spear_throw"}).push, true)
	var stop := func(about: Dictionary) -> void:
		about.cancel = true
	Hooks.on("enemy.push", stop)
	var j := _spawn("spider", _flat + Vector3(0.0, 0.0, 4.0))
	_spear(j)
	_check("a mod can cancel the push", [e.tossed[j], e.vel[j]], [0, Vector3.ZERO])
	Hooks.off("enemy.push", stop)
	e.clear()


# --- Client ------------------------------------------------------------------

## Draws one enemy of type `id` in `slot`, as a snapshot would.
func _show(slot: int, id: String, at := Vector3.INF) -> int:
	var type: int = _world.enemies.type_of[id]
	var p := _flat if at == Vector3.INF else at
	var now := Time.get_ticks_msec() / 1000.0 - 1.0
	_view.cur[slot] = [1, type, p, 0.0, 1.0, p, 0.0, now, 0.1, 100, 0, 0.0, 0, 1.0, 1.0]
	_view._dead.erase(slot)
	return type


func _run(seconds: float) -> void:
	for n in ceili(seconds / DT):
		_view._process(DT)


func _check_view() -> void:
	# The headless renderer keeps no instance transforms: the offset is asked for as the drawing asks for it.
	var type := _show(3, "spider")
	_run(DT)
	_view.flinch(3, Vector3.RIGHT, 0.8)
	var jolt := _view._jolted(3, 1, type, 0.06, 1.0)
	_check("a flinch gives way along the blow", [(jolt[0] as Vector3).x > 0.02, jolt[2]], [true, false])
	_run(EnemyView.JOLT_TIME)
	_check("... and comes back", _view._jolts.has(3), false)
	_view.hold(3, 0.1)
	var time: float = _view._poses[3].time
	_run(2 * DT)
	_check("a hit stop holds the pose", _view._poses[3].time, time)
	_run(0.2)
	_check("... and lets it go on", _view._poses[3].time > time, true)
	_view._poses[3].clip = _view._anims[type].attack
	_view.interrupt(3)
	_run(DT)
	_check("a broken-off attack is let go of", _view._poses[3].clip != _view._anims[type].attack, true)
	_view.cur.clear()


func _check_bodies() -> void:
	var blow := {"dir": Vector3.RIGHT, "force": Impact.HEAVY, "power": 1.0, "stop": 0.0}
	_show(5, "spider")
	_view.die(5, 1, blow)
	var figure := _view.casts.figures[-1]
	_check("the dead are flung", figure.flight != null, true)
	if figure.flight == null:
		return
	var landing := figure.flight.landing()
	_check("... away from the blow", landing.x - _flat.x > 1.0, true)
	_check("... down to the ground", absf(landing.y - _world.level.height_at(landing.x, landing.z)) < 0.05, true)
	_check("... and lie there before they burn", figure.burn_from > figure.flight.flight(), true)
	_check("one in the air", _view.flying(), 1)
	_run(figure.flight.flight() * 0.5)
	var middle: Vector3 = figure.flight.pose(figure.cast.time)[2]
	_check("... on the way as the figure's time runs", middle.x > _flat.x + 0.5 and middle.y > _flat.y + 0.1, true)
	_view.casts.clear()
	Settings.values.thrown_bodies = 0.0
	_show(6, "spider")
	_view.die(6, 1, blow)
	_check("the setting switches it off", _view.casts.figures[-1].flight, null)
	Settings.values.thrown_bodies = 1.0
	_view.casts.clear()
	_show(7, "rotten_treant")
	_view.die(7, 1, blow)
	_check("a boss is not flung", _view.casts.figures[-1].flight, null)
	_view.casts.clear()
	_view.cur.clear()
	_check("the low preset throws none", Graphics.preset_values("low").thrown_bodies, 0.0)


func _check_hit_stop() -> void:
	var p := _world._join_player(1, "a", "")
	p.set_process(false)
	p.set_physics_process(false)
	_world.local_player = p
	var model := Models.player(Palette.solid(Color.WHITE), Palette.solid(Color.WHITE))
	if model:
		add_child(model)
		p.animator = PlayerAnimator.new(Models.animation_player(model))
	var feel := _world.feel
	var at := p.position + Vector3(3.0, 0.0, 0.0)
	_show(8, "spider", at)
	_run(DT)
	var hit := func(ability: String, code_flags: int = 0) -> void:
		var profile := Impact.of({"source": ability})
		feel._stopped_at = -1.0
		feel.hurt(["dmg", at, 5.0, 0, 1, 8, "physical", 0, Impact.code(profile, code_flags)])
	var before := feel.stops
	hit.call("heat_beam")
	_check("a stream never stops", [feel.stops - before, _view._holds.has(8)], [0, false])
	hit.call("spear_throw")
	_check("a heavy blow holds the struck body", _view._holds.has(8), true)
	if p.animator:
		_check("... and the attacker", [feel.stops - before, p.animator.stopped()], [1, true])
		var clips: AnimationPlayer = p.animator.player
		p.animator.update(DT, p.position, Vector3.FORWARD, true)
		_check("... whose clips all but stand", clips.speed_scale <= PlayerAnimator.STOPPED_PACE * 2.0, true)
		for n in 6:
			p.animator.update(DT, p.position, Vector3.FORWARD, true)
		_check("... for a moment", clips.speed_scale > 0.5, true)
	_view._holds.clear()
	Settings.values.hit_stop = 0.0
	hit.call("spear_throw")
	_check("the setting switches it off", _view._holds.has(8), false)
	Settings.values.hit_stop = 1.0
	var throw := feel.killed(8, 1)
	_check("the kill takes the last blow", [(throw.dir as Vector3).x > 0.9, throw.force], [true, Impact.HEAVY])
	_check("... only once", feel.killed(8, 1), {})
	var seen: Array = []
	var softer := func(about: Dictionary) -> void:
		seen.append(about.ability.id)
		about.flinch = 0.0
	Hooks.on("blow.felt", softer)
	_view._jolts.clear()
	feel._shown.clear()
	hit.call("spear_throw")
	_check("a mod sees the blow and can take the flinch away", [seen, _view._jolts.has(8)], [["spear_throw"], false])
	Hooks.off("blow.felt", softer)
	_view.cur.clear()


## The server's "kill" as a client takes it: the body goes the way of the blow that the client saw before it.
func _check_kill_event() -> void:
	var at: Vector3 = _world.players[1].position + Vector3(3.0, 0.0, 0.0)
	_view.casts.clear()
	_show(9, "spider", at)
	# Stepped by hand within one frame: what the view noted of the bodies of this frame is of the last check.
	_view._bodies_frame = -1
	_run(DT)
	var profile := Impact.of({"source": "spear_throw"})
	_world.feel.hurt(["dmg", at, 500.0, 0, 1, 9, "physical", 0, Impact.code(profile)])
	_world._client_event(["kill", at, "spider", 1, 9, _view.cur[9][0]])
	_check("the kill's event throws the body", _view.casts.figures.size() > 0 and _view.casts.figures[-1].flight != null,
		true)
	_view.casts.clear()
	_view.cur.clear()


func _check_camera() -> void:
	var p: Player = _world.players[1]
	p.is_local = true
	Settings.values.camera_kick = 0.5
	p._kick_speed = Vector3.ZERO
	p.kick_camera(Vector3(10.0, 0.0, 0.0))
	_check("the recoil is as strong as the setting says", p._kick_speed.x, 5.0)
	p.position = Vector3.ZERO
	p.shake = 0.0
	CombatFeel.quake(_world, Vector3(5.0, 0.0, 0.0), 0.5, 10.0)
	_check("what lands near shakes", is_equal_approx(p.shake, 0.25), true)
	CombatFeel.quake(_world, Vector3(50.0, 0.0, 0.0), 1.0, 10.0)
	_check("... not from far away", is_equal_approx(p.shake, 0.25), true)
