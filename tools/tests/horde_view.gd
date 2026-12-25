extends Node
## A client's view of a horde (EnemyView, EnemyHordeView, EnemyCells, EnemyBars), without a window: that those with
## nothing going on are drawn by the horde's view and put where the view says they are, that whatever happens to one
## brings it back and it returns after, that the questions asked about the few near a point have the same answers as
## over everyone, that bars are bounded, that one heard of seldom far off is carried on along its way, and that a crowd
## that thins is drawn as ever. What the graphics card makes of it is not tested here.
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/horde_view.gd

const DT := 1.0 / 30.0
const AREA := Rect2(-70.0, -70.0, 140.0, 140.0)
const SPIDERS := 900
const PEER := 1

var _world: World
var _view: EnemyView
var _player: Player
var _camera: Camera3D
var _tick := 0
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("server")
	Settings.values = Settings.defaults()
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)
	_world.set_process(false)
	_world.invulnerable = true
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	Hooks.on("enemy.spawned", func(ctx: Dictionary) -> void: ctx.world.enemies.settle(ctx.enemy))


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	set_physics_process(false)
	_set_up()
	_check_who_draws_them()
	_check_placed_where_drawn()
	_check_woken()
	_check_flyers()
	_check_shadows()
	_check_heights()
	_check_questions()
	_check_bars()
	_check_carried_on()
	_check_thinning()
	print("[test] horde_view: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _set_up() -> void:
	seed(1)
	_world.rng.seed = 1
	_box(AREA, 0.0)
	var old := _world.enemies
	_world.enemies = EnemyWorld.new(_world)
	old.clear()
	_player = _world._create_player(PEER, "T", false, Vector3.ZERO)
	_player.position = Vector3.ZERO
	_player.set_physics_process(false)
	_player.set_process(false)
	_world.local_player = _player
	_world.director.max_enemies = SPIDERS
	_world.replicator.budget = 100000
	for k in SPIDERS:
		var a := k * 2.39996
		var r := sqrt(lerpf(4.0, 3600.0, fposmod(k * 0.618034, 1.0)))
		_world.enemies.spawn("spider", Vector3(cos(a) * r, 0.0, sin(a) * r), {}, 1.0)
	_camera = Camera3D.new()
	add_child(_camera)
	_camera.current = true
	_camera.position = Vector3(0.0, 4.0, 7.0)
	_camera.look_at(Vector3(0.0, 1.0, 0.0))
	_view = EnemyView.new()
	_world.enemy_view = _view
	_world.add_child(_view)
	_view.setup(true, _world.level)
	_view.set_process(false)


func _check_who_draws_them() -> void:
	_run(20)
	_check("nine hundred are a horde", _view.crowded(), true)
	_check("... all of them known", _view.cur.size(), SPIDERS)
	_check("... and drawn by the horde's view but for a few (%d)" % _view._horde.size(),
		_view._horde.size() > SPIDERS * 9 / 10, true)
	var instances := 0
	for child: MultiMeshInstance3D in _view._horde.get_children():
		instances += child.multimesh.visible_instance_count
	_check("... each with one instance", instances, _view._horde.size())
	_check("... and none of them twice, in the type's own layer too",
		_view._layers[_type()].multimesh.visible_instance_count <= _view.cur.size() - _view._horde.size(), true)


## The graphics card moves an instance back from where it is placed by what is in the data: by the same sum as here it
## must come to where the view says the body is drawn, which is where hits are foreseen.
func _check_placed_where_drawn() -> void:
	var horde := _view._horde
	var worst := 0.0
	for slot: int in _view.cur:
		if not horde.has(slot):
			continue
		var k := slot * EnemyHordeView.FLOATS
		var data := horde._data
		var most := EnemyView.SPARSE_OVERSHOOT \
			if data[k + 5] >= EnemyView.SPARSE_STEP and data[k + 5] <= EnemyView.MAX_STEP_TIME + 0.001 \
			else EnemyView.MAX_OVERSHOOT
		var drawn: Vector3 = _view.drawn(slot).position
		var now := Time.get_ticks_msec() / 1000.0
		var left := 1.0 - clampf((now - horde.base - data[k + 4]) / data[k + 5], 0.0, most)
		var placed: Transform3D = horde._placed[slot]
		var at := placed.origin + Vector3(data[k], data[k + 1] if left > 0.0 else 0.0, data[k + 2]) \
			* Vector3(left, maxf(left, 0.0) if left > 0.0 else 1.0, left)
		var lift := placed.origin.y - (_view.cur[slot][2] as Vector3).y  # a model's feet above its place
		worst = maxf(worst, (at - Vector3(0.0, lift, 0.0)).distance_to(drawn))
	_check("an instance comes to where the view draws its enemy (%.3f m off at worst)" % worst, worst < 0.05, true)


func _check_woken() -> void:
	var horde := _view._horde
	var members := _members()
	var flashed: int = members[0]
	var flinched: int = members[1]
	var killed: int = members[2]
	_view.flash(flashed)
	_view.flinch(flinched, Vector3.FORWARD, 1.0)
	_check("one that is hit leaves the horde's view", [horde.has(flashed), horde.has(flinched)], [false, false])
	_view._process(1.0 / 60.0)
	_check("... and stays out while it shows", [horde.has(flashed), horde.has(flinched)], [false, false])
	for n in 40:
		_view._process(1.0 / 60.0)
	_check("... and is back after", [horde.has(flashed), horde.has(flinched)], [true, true])
	_view.die(killed)
	_view._process(1.0 / 60.0)
	_check("one that dies leaves it for good", horde.has(killed), false)
	# An attack: the server's counter goes up, the next word of it tells.
	var attacking := _nearest_member()
	_check("one that has not attacked is not said to", _into_attack(attacking), -1.0)
	_world.enemies.attack_count[attacking] = (_world.enemies.attack_count[attacking] + 1) & 0xFF
	_run(2, false)
	_check("one that attacks stays with the horde's view", horde.has(attacking), true)
	_check("... which plays the attack", _into_attack(attacking) >= 0.0, true)
	OS.delay_msec(200)
	var into := _into_attack(attacking)
	_view.flash(attacking)
	var p: EnemyView.Pose = _view._poses[attacking]
	_check("one that is hit in the middle of it goes on with it here (%.2f s in, %.2f)" % [p.time, into],
		[p.clip == _view._anims[_type()].attack, absf(p.time - into) < 0.05, p.fade], [true, true, 1.0])
	for n in 120:
		_view._process(1.0 / 60.0)
	_check("... and is back after, done with it", [horde.has(attacking), _into_attack(attacking)], [true, -1.0])


func _into_attack(slot: int) -> float:
	return _view._horde.into_attack(slot, Time.get_ticks_msec() / 1000.0 - _view._horde.base)


## Flyers are drawn by the horde's view as well, hovering or on their way.
func _check_flyers() -> void:
	var wisp := _view.types().find(Content.enemies.wisp)
	var e := _world.enemies
	var some: Array = []
	for k in 12:
		some.append(e.spawn("wisp", Vector3(3.0 + k, 3.5, -12.0), {}, 1.0))
	_run(4, false)
	for n in 60:
		_view._process(1.0 / 60.0)
	_check("flyers are drawn by the horde's view", some.all(func(slot: int) -> bool:
		return _view._horde.has(slot) and _view.cur[slot][1] == wisp), true)
	for slot: int in some:
		e.kill(slot)
	_run(2, false)


## Past where one was heard to go it goes on over the ground, never up or down.
func _check_heights() -> void:
	var slot := _nearest_member()
	var c: Array = _view.cur[slot]
	var kept: Array = c.duplicate()
	c[5] = Vector3(0.0, 0.0, 0.0)
	c[2] = Vector3(1.0, 2.0, 0.0)
	c[7] = Time.get_ticks_msec() / 1000.0 - 10.0
	c[8] = 0.2
	var at: Vector3 = _view.drawn(slot).position
	_check("one that climbed goes on along the ground, at the height it reached", [at.x, at.y], [2.0, 2.0])
	_view.cur[slot] = kept


## Only those near the camera cast shadows, and which those are goes with the camera.
func _check_shadows() -> void:
	_check("near the camera they cast shadows, far off they do not (%d wrong)" % _shadowed_wrong(), _shadowed_wrong(), 0)
	var at := _camera.position
	_camera.position = at + Vector3(45.0, 0.0, 0.0)
	OS.delay_msec(300)
	_view._process(1.0 / 60.0)
	_check("... and after it has moved on (%d wrong)" % _shadowed_wrong(), _shadowed_wrong(), 0)
	_camera.position = at
	OS.delay_msec(300)
	_view._process(1.0 / 60.0)


func _shadowed_wrong() -> int:
	var horde := _view._horde
	var wrong := 0
	for slot: int in _view.cur:
		if not horde.has(slot):
			continue
		var at: Vector3 = (horde._placed[slot] as Transform3D).origin
		var away := Vector2(at.x - _camera.position.x, at.z - _camera.position.z).length()
		var casts: bool = (horde._chunk_of[slot] as EnemyHordeView.Chunk).node.cast_shadow \
			== GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		wrong += int((away < EnemyHordeView.SHADOW_WITHIN - 1.0 and not casts)
			or (away > EnemyHordeView.SHADOW_WITHIN + EnemyHordeView.SHADOW_SLACK + 1.0 and casts))
	return wrong


func _check_questions() -> void:
	# Still: nothing may move between two askings.
	for slot: int in _view.cur:
		var c: Array = _view.cur[slot]
		c[5] = c[2]
		_view._place(slot, c)
	var from := Vector3(0.0, 1.2, 0.0)
	var rays := 0
	var same := 0
	var hits := 0
	for k in 24:
		var to := from + Vector3(cos(k * 0.262), 0.0, sin(k * 0.262)) * 40.0 + Vector3(0.0, -0.8, 0.0)
		var fast := _view.ray_hit(from, to)
		var all := _asked_of_everyone(func() -> Variant: return _view.ray_hit(from, to)) as Array
		rays += 1
		same += int(fast[1] == all[1])
		hits += int(all[1] >= 0)
	_check("a ray meets the same enemy (%d of %d, %d hit one)" % [same, rays, hits], same, rays)
	var cone := _view.in_cone(from, Vector3.FORWARD, 9.0, 0.5).keys()
	var cone_all: Array = (_asked_of_everyone(func() -> Variant: return _view.in_cone(from, Vector3.FORWARD, 9.0, 0.5))
		as Dictionary).keys()
	cone.sort()
	cone_all.sort()
	_check("a swing catches the same ones (%d)" % cone_all.size(), cone, cone_all)
	var near := _view.living(from, 12.0).keys()
	var near_all: Array = (_asked_of_everyone(func() -> Variant: return _view.living(from, 12.0)) as Dictionary).keys()
	near.sort()
	near_all.sort()
	_check("the same are within twelve metres (%d)" % near_all.size(), near, near_all)


func _check_bars() -> void:
	var bars := EnemyBars.new()
	bars.world = _world
	bars.size = Vector2(1920, 1080)
	add_child(bars)
	var out := bars.build(_camera.global_position, true)
	var named := {}
	for bar: Dictionary in out:
		for slot: int in bar.slots:
			named[slot] = true
	_check("bars are of a bounded number of a horde (%d)" % named.size(),
		named.size() <= EnemyBars.HORDE_BARS + EnemyView.STRUCK_MOST + 2 and named.size() > 20, true)
	var nearest := _nearest_member()
	_check("... the nearest among them", named.has(nearest), true)
	var picked := _view.notable(_camera.global_position, EnemyBars.REACH, EnemyBars.HORDE_BARS)
	var bodies := _view.living(_camera.global_position, EnemyBars.REACH, picked)
	var rest := bars._count_rest(bodies)
	var others := 0
	for count: int in rest.values():
		others += count
	var missed := 0
	for slot: int in _view.cur:
		var at: Vector3 = _view.cur[slot][2]
		if not bodies.has(slot) and bars.crowds.crowds.any(func(c: EnemyCrowds.Crowd) -> bool:
				return c.members.size() >= EnemyCrowds.BIG_UNTIL and Vector2(at.x - c.centre.x, at.z - c.centre.z).length() < 6.0):
			missed += 1
	var counted := 0
	for bar: Dictionary in out:
		counted += int(bar.count)
	_check("... yet crowds count those about them that are not looked at (%d, at least %d; %d in all bars)"
		% [others, missed, counted], others >= missed and others > 0 and counted <= _view.cur.size(), true)
	# With the camera's sides, the nearest are those of the picture, not those behind it.
	var planes := EnemyView.sides_of(_camera)
	var seen := 0
	var unseen := 0
	for slot: int in _view.notable(_camera.global_position, EnemyBars.REACH, 40, planes):
		var at: Vector3 = _view.cur[slot][2]
		if EnemyView.in_sight(planes, at + Vector3.UP, _camera.global_position.distance_squared_to(at), 0.0):
			seen += 1
		else:
			unseen += 1
	_check("... of those in the picture when its sides are given (%d, %d out)" % [seen, unseen],
		[seen >= 40, unseen <= EnemyView.STRUCK_MOST], [true, true])
	bars.queue_free()


func _check_carried_on() -> void:
	# A minute's worth of snapshots as a far one gets them: one a second.
	var slot := -1
	var e := _world.enemies
	for s: int in _view.cur:
		if e.alive[s] == 1 and e.pos[s].distance_to(_camera.position) > 45.0:
			slot = s
			break
	var before := e.pos[slot]
	var ahead := Vector3(1.0, 0.0, 0.0)
	for n in 2:
		_tick += 60
		e.pos[slot] += ahead * 4.0
		_world.tick = _tick
		_world.replicator.forget(PEER)
		_world.replicator.prepare()
		for b in _world.replicator.packets_for(PEER, _player, _tick):
			_view.push(b, _tick, Time.get_ticks_msec() / 1000.0)
		_view._process(1.0 / 60.0)
	var goal: Vector3 = _view.cur[slot][2]
	_check("one heard of seldom far off goes on along its way (%.1f m past what was heard)"
		% (goal.x - e.pos[slot].x), goal.x - e.pos[slot].x > 2.0 and e.pos[slot].x - before.x > 7.0, true)


func _check_thinning() -> void:
	var e := _world.enemies
	var left := 0
	for i in e.size:
		if e.alive[i] == 1:
			left += 1
			if left > 300:
				e.kill(i)
	_run(12)
	_check("three hundred left are no horde", [_view.crowded(), _view._horde.size()], [false, 0])
	_check("... and are all drawn as ever", _view.cur.size(), 300)


# --- Helpers -----------------------------------------------------------------------------------------

## `n` snapshots, two frames each; the enemies step unless told not to.
func _run(n: int, stepping := true) -> void:
	for k in n:
		_tick += NetConst.SNAPSHOT_EVERY
		_world.tick = _tick
		if stepping:
			_world.enemies.step(DT)
		_world.replicator.prepare()
		for b in _world.replicator.packets_for(PEER, _player, _tick):
			_view.push(b, _tick, Time.get_ticks_msec() / 1000.0)
		for frame in 2:
			_view._process(1.0 / 60.0)


func _asked_of_everyone(ask: Callable) -> Variant:
	_view._crowded = false
	var out: Variant = ask.call()
	_view._crowded = true
	return out


func _type() -> int:
	return _world.enemies.etype[0]


func _members() -> Array:
	return _view.cur.keys().filter(func(slot: int) -> bool: return _view._horde.has(slot))


func _nearest_member() -> int:
	var best := -1
	var best_d := INF
	for slot: int in _members():
		var d := (_view.cur[slot][2] as Vector3).distance_squared_to(_camera.position)
		if d < best_d:
			best_d = d
			best = slot
	return best


## Flat ground at `top` over `area`, as far as enemies care.
func _box(area: Rect2, top: float) -> void:
	var level := _world.level
	var z := area.position.y + Level.HCELL * 0.5
	while z < area.end.y:
		var x := area.position.x + Level.HCELL * 0.5
		while x < area.end.x:
			var cx := floori((x + level.outer_half) / Level.HCELL)
			var cz := floori((z + level.outer_half) / Level.HCELL)
			level.heights[cz * level._hsize + cx] = top
			x += Level.HCELL
		z += Level.HCELL


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	if not ok:
		_failed += 1
	print("  %s %s (got %s, want %s)" % ["ok  " if ok else "FAIL", what, got, want])
