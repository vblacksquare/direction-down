extends Node
## Shots of light that the graphics card flies (ShotFlights): the same way as those moved by hand (ProjectileMotion), from
## the launch to the server's word, a wall or their end, through a hit they survive and a turn back; a mod that bends
## the flight gets them back; none is lost as they come and go by the hundred. And what a crowd's volleys leave: one
## mark in one place, and no more bursts on the player than can be told apart. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/shot_flights.gd

const TICK := 1.0 / 60.0
const SMALL := {"map_blocks": 15, "ring_blocks": 2, "target_min_distance": 40.0}
const MANY := 300

var _failed := 0
var _level: Level
var _view: ProjectileView
var _type := 0
var _sky := Vector3(0.0, 200.0, 0.0)


func _ready() -> void:
	Mods.load_all("client")
	Hooks.on("level.rules", func(ctx: Dictionary) -> void: ctx.rules.merge(SMALL, true))
	_level = Level.new()
	add_child(_level)
	_level.build(5, false, {})
	_view = ProjectileView.new()
	add_child(_view)
	_view.set_process(false)
	_view.setup(_level)
	_type = _index("fireball")
	_check_who()
	_check_path()
	_check_ground()
	_check_end()
	_check_hit()
	_check_back()
	_check_many()
	_check_mod()
	_check_view()
	_check_bursts()
	_check_marks()
	print("[test] shot_flights: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _index(id: String) -> int:
	return _view._defs.map(func(d: ProjectileDef) -> String: return d.id).find(id)


func _flights() -> ShotFlights:
	return _view._flights[_type]


func _run(seconds: float) -> void:
	for n in roundi(seconds / TICK):
		_view._process(TICK)


func _shot(id: int, velocity := Vector3(18.0, 0.0, 0.0), gravity := 0.0, life := 2.5, from := _sky) -> ProjectileView.Shot:
	_view.launch(id, _type, from, velocity, gravity, life, -1)
	return _view._flying[id]


## Where the graphics card draws it, by what is written of it (shot_flight.gdshader).
func _drawn(id: int) -> Vector3:
	var flights := _flights()
	var w: Transform3D = flights._written[flights.ids.find(id)]
	var t := clampf(_view._clock - w.basis.y.z, 0.0, w.basis.z.x)
	return w.origin + w.basis.x * t - Vector3(0.0, 0.5 * w.basis.y.x * t * t, 0.0)


func _check_who() -> void:
	_check("a fireball flies by itself", _flights() != null, true)
	_check("a rock and a shell with a trail do not",
		[_view._flights[_index("boulder")], _view._flights[_index("mortar_shell")]], [null, null])


func _check_path() -> void:
	var f := _shot(1, Vector3(12.0, 5.0, -3.0), 9.0)
	var at := f.pos
	var velocity := f.vel
	for n in 60:
		_view._process(TICK)
		var step := ProjectileMotion.advance(at, velocity, 9.0, TICK)
		at = step[0]
		velocity = step[1]
	_check("it flies as the server flies it (%.4f m off)" % _drawn(1).distance_to(at), _drawn(1).distance_to(at) < 0.01, true)
	_check("... and is nobody's work by hand", _view._by_hand.size(), 0)
	_view.stop(1, at, 0.0)
	_check("the server's word ends it", [_view._flying.size(), _flights().ids.size(), _flights().visible], [0, 0, false])


## Down into the ground: it stops there, not under it, and waits.
func _check_ground() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var foot := _level.ground_point(rng)
	var high: float = _level.height_at(foot.x, foot.z)
	_shot(2, Vector3(0.0, -18.0, 0.0), 0.0, 2.5, Vector3(foot.x, high + 4.0, foot.z))
	_run(0.45)
	var off := _drawn(2).y - high
	_check("it stops where it ran into the ground (%.2f m over it)" % off, off >= 0.0 and off < 0.2, true)
	_check("... and waits", _view._flying.has(2), true)
	_run(ProjectileView.WAIT + 0.2)
	_check("but not for ever", _view._flying.has(2), false)


func _check_end() -> void:
	_shot(3, Vector3(18.0, 0.0, 0.0), 0.0, 0.5)
	_run(0.6)
	_check("at the end of its life it stands", _drawn(3).distance_to(_sky + Vector3(9.0, 0.0, 0.0)) < 0.01, true)
	_run(ProjectileView.WAIT + 0.2)
	_check("... and is gone", _view._flying.size(), 0)


func _check_hit() -> void:
	var f := _shot(4)
	_run(0.5)
	var at := _drawn(4)
	_view.hit(4, at, 0.0, Vector3(0.0, 0.0, 10.0))
	_run(0.5)
	_check("it flies on from a hit", _drawn(4).distance_to(at + Vector3(0.0, 0.0, 5.0)) < 0.02, true)
	_check("... for the rest of its life", absf(f.ends - 2.0) < 0.02, true)
	_view.vanish(4)


func _check_back() -> void:
	_shot(5)
	_run(0.5)
	var at := _drawn(5)
	_view.turn_back(5, at)
	_check("on its way back it is led by hand", [_view._by_hand.has(5), _flights().ids.size()], [true, 0])
	_view.vanish(5)
	_check("... to its end", [_view._flying.size(), _view._by_hand.size()], [0, 0])


func _check_many() -> void:
	for id in MANY:
		_shot(id, Vector3(0.0, 0.0, 10.0), 0.0, 5.0, _sky + Vector3(id * 0.1, 0.0, 0.0))
	_run(0.5)
	for id in range(0, MANY, 3):
		_view.vanish(id)
	var wrong := 0
	for id: int in _view._flying:
		if _drawn(id).distance_to(_sky + Vector3(id * 0.1, 0.0, 5.0)) > 0.02:
			wrong += 1
	_check("hundreds come and go, each keeps its own way", [_view._flying.size(), _flights().ids.size(), wrong],
		[MANY - MANY / 3, MANY - MANY / 3, 0])
	_check("... and all are drawn", _flights().multimesh.visible_instance_count, MANY - MANY / 3)
	var costs: Array[int] = []
	for n in 60:
		var t := Time.get_ticks_usec()
		_view._process(TICK)
		costs.append(Time.get_ticks_usec() - t)
	costs.sort()
	print("[test] %d shots: %d us a frame" % [_view._flying.size(), costs[15]])
	_check("... cheaply", costs[15] < 400, true)
	for id in MANY:
		_view.vanish(id)
	_check("none is left", [_view._flying.size(), _flights().ids.size()], [0, 0])


## A handler of "projectile.draw" added in the middle of a flight has it from there on.
func _check_mod() -> void:
	var f := _shot(6)
	_run(0.5)
	var at := _drawn(6)
	Hooks.on("projectile.draw", func(ctx: Dictionary) -> void: ctx.velocity = Vector3.UP * 10.0)
	_view._process(TICK)
	_check("a mod that bends flights gets those in the air", [f.flights, _view._by_hand.has(6)], [null, true])
	_run(0.5)
	_check("... from where they are", f.pos.distance_to(at + Vector3.UP * 5.0) < 0.5, true)
	var fresh := _shot(7)
	_check("... and the new ones", fresh.flights, null)
	_view.vanish(6)
	_view.vanish(7)
	Hooks.clear()


func _check_view() -> void:
	var def := ProjectileDef.new({"id": "t_own"})
	_check("a plain shot of a mod flies by itself too", ShotFlights.can_fly(def), true)
	def.view = func(_ctx: Dictionary) -> Node3D: return Node3D.new()
	_check("... not one with a view of its own", ShotFlights.can_fly(def), false)


func _check_bursts() -> void:
	var auto: bool = Settings.values.auto_effects
	Settings.values.auto_effects = true
	EffectLoad.reset()
	EffectLoad.focus = Vector3.ZERO
	var shown := 0
	for n in 60:
		EffectLoad.update(TICK, 0, 1.0)
		for k in 8:
			shown += int(EffectLoad.roll_hit(Vector3.ZERO))
	var most := EffectLoad.HITS_AT_ONCE + EffectLoad.HITS_A_SECOND
	_check("of 480 hits on the player in a second a few dozen are shown (%d)" % shown, shown > 20 and shown <= most + 1.0, true)
	EffectLoad.reset()
	shown = 0
	for n in 60:
		EffectLoad.update(TICK, 0, 1.0)
		if n % 5 == 0:
			shown += int(EffectLoad.roll_hit(Vector3.ZERO))
	_check("in a common fight all of them", shown, 12)
	Settings.values.auto_effects = false
	shown = 0
	for k in 100:
		shown += int(EffectLoad.roll_hit(Vector3.ZERO))
	_check("switched off: all, whatever comes", shown, 100)
	Settings.values.auto_effects = auto
	EffectLoad.reset()


func _check_marks() -> void:
	var world := World.new()
	world.level = _level
	var tracks := GroundTracks.new()
	add_child(tracks)
	tracks.setup(world)
	tracks.set_process(false)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var soil := _level.ground_point(rng)
	while _level.layout.is_water(soil.x, soil.z):
		soil = _level.ground_point(rng)
	var fire: ProjectileDef = Content.projectiles.fireball
	for n in 200:
		var at := soil + Vector3(rng.randf_range(-0.4, 0.4), 0.0, rng.randf_range(-0.4, 0.4))
		at.y = _level.layout.terrain_at(at.x, at.z) + 0.5
		tracks.shot_hit(fire, at, 0.0)
	_check("200 hits in one place leave a few marks (%d)" % tracks.count("scorch"), tracks.count("scorch") in range(1, 10), true)
	var spot: GroundTracks.Spot = tracks._spots.values()[0]
	var laid := spot.laid
	spot.layer.clock += 2.0
	var before := tracks.count("scorch")
	for spot_at: Array in tracks._spots:
		var side: float = (Content.ground_marks.scorch as GroundMarkDef).size.x * GroundTracks.SPOT
		var at := Vector3((spot_at[1] + 0.5) * side, 0.0, (spot_at[2] + 0.5) * side)
		at.y = _level.layout.terrain_at(at.x, at.z)
		tracks.shot_hit(fire, at, 0.0)
	_check("hit again later it glows anew", [spot.laid > laid + 1.0, tracks.count("scorch")], [true, before])
	spot.layer.clock += 100.0
	_check("once it has faded it no longer lies there", spot.lies(), false)
	tracks.free()
	world.level = null
	world.free()


func _check(what: String, got: Variant, want: Variant) -> void:
	if got != want:
		_failed += 1
		print("[test] FAILED %s: got %s, want %s" % [what, got, want])
