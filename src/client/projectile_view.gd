class_name ProjectileView
extends Node3D
## Client side of ProjectileWorld: flies every launched projectile itself (ProjectileMotion)
## and draws each type with one MultiMesh (ProjectileLook). The glowing ones, which a crowd fires by the hundred, are
## flown by the graphics card (ShotFlights) and only looked after here; the rest, and all of them once a mod bends their
## flight ("projectile.draw"), are moved by hand every frame. The server's "pend" event stops it where it really hit;
## "phit" and "pback" send it on from a hit or back to its shooter, "ppace" slows it in a field. At the ground or when its life runs out a
## projectile waits for that word, and vanishes if none comes. What is drawn between those events is only a picture:
## the server decides the hits.

const IMPACT_TIME := 0.25
const SPLASH_TIME := 0.55
const SPLASH_RING: Shader = preload("res://src/client/splash_ring.gdshader")
## Drawn bigger than the hit radius, so a shot reads at a distance; a glowing ball is stretched along the flight too.
const DRAW_SCALE := 1.6
const STRETCH_PER_SPEED := 0.12
## Seconds a projectile waits for the server's word where its own flight ended.
const WAIT := 0.4
## Seconds between two puffs of a trail (ProjectileDef.trail_vfx).
const TRAIL_EVERY := 0.022
## Seconds between two looks at whether a shot the graphics card flies has run into something, and how often the way
## since the last look is halved to find where.
const LOOK_EVERY := 0.1
const HALVINGS := 5

var world: World
var paused := false
var _level: Level
var _defs: Array[ProjectileDef] = []
var _layers: Array[MultiMeshInstance3D] = []
var _graphics_revision := 0
## Shots of types with a view of their own, null while there are none.
var _own: ShotNodes
## By type, null for those moved by hand.
var _flights: Array[ShotFlights] = []
## By type: which of its flights is looked at next.
var _turns := PackedInt32Array()
## The clock the flights go by (seconds, as fast as the "projectile_time" dial says), and the real one.
var _clock := 0.0
var _seconds := 0.0
## network id -> Shot: all of them, and those moved by hand.
var _flying: Dictionary = {}
var _by_hand: Dictionary = {}


class Shot:
	var type := 0
	var pos := Vector3.ZERO
	var vel := Vector3.ZERO
	var gravity := 0.0
	var life := 0.0
	var size := 1.0
	var age := 0.0
	var shooter := 0  # World.encode_ref
	var data: Dictionary = {}  # for "projectile.draw" handlers
	var waited := 0.0  # for the server's word, where its flight ended
	var trail := 0.0  # seconds of flight its trail is behind
	var spin := Vector3.RIGHT  # the axis a rock tumbles about
	var turned := 0.0  # radians it had turned when it was thrown
	var back := false
	var pace := 1.0  # how fast its own time runs
	var node: Node3D  # of its type's view, in ShotNodes
	# Flown by the graphics card: by whom, since when on the view's clock, for how many seconds, how far of that was
	# free when last looked at, and when it stopped (_seconds; below 0: it flies). `pos` and `vel` are where it set out.
	var flights: ShotFlights
	var born := 0.0
	var ends := 0.0
	var free := 0.0
	var stopped := -1.0

	## Where it is `t` seconds after it set out.
	func at(t: float) -> Vector3:
		return pos + vel * t - Vector3(0.0, 0.5 * gravity * t * t, 0.0)


## The server dropped everything in flight along with the last level.
func level_changed(level: Level) -> void:
	_level = level
	for id: int in _flying.keys():
		_end(id, false)
	_flying.clear()
	_by_hand.clear()


## Takes a shot off the list; `seen`: its node is told it ended, else it just goes.
func _end(id: int, seen: bool = true) -> void:
	var f: Shot = _flying.get(id)
	if f == null:
		return
	_flying.erase(id)
	if f.flights:
		f.flights.take(id)
	else:
		_by_hand.erase(id)
	if f.node:
		if seen:
			_own.end(f.node, f.pos)
		else:
			_own.drop(f.node)


func setup(level: Level) -> void:
	_level = level
	_defs = ProjectileMotion.type_table()
	for def in _defs:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = ProjectileLook.mesh(def, def.radius)
		mm.instance_count = 32
		mm.visible_instance_count = 0
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		ProjectileLook.dress(mmi, def)
		add_child(mmi)
		_layers.append(mmi)
		var flights := ShotFlights.new(def) if ShotFlights.can_fly(def) else null
		if flights:
			add_child(flights)
		_flights.append(flights)
	_turns.resize(_defs.size())
	_graphics_revision = Settings.graphics_revision


## `shooter`: World.encode_ref of whoever fired it.
func launch(id: int, type: int, from: Vector3, velocity: Vector3, gravity: float, life: float, shooter: int,
		size: float = 1.0) -> void:
	if type >= _defs.size():
		return
	var f := Shot.new()
	f.type = type
	f.pos = from
	f.vel = velocity
	f.gravity = gravity
	f.life = life
	f.size = size
	f.shooter = shooter
	_end(id, false)
	_flying[id] = f
	# (A type may have been given a view of its own since.)
	if _flights[type] and ShotFlights.can_fly(_defs[type]) and not Hooks.has_handlers("projectile.draw"):
		f.flights = _flights[type]
		_set_out(id, f, life)
		return
	# By its id, so that no two stones in the air turn alike.
	var turn := id * 2.4
	f.spin = Vector3(cos(turn), 0.5 * sin(turn * 1.7), sin(turn)).normalized()
	f.turned = turn
	_by_hand[id] = f


## The graphics card flies it from f.pos on with f.vel, for `ends` seconds at most.
func _set_out(id: int, f: Shot, ends: float) -> void:
	f.born = _clock
	f.ends = maxf(ends, 0.0)
	f.free = 0.0
	f.stopped = -1.0
	f.flights.put(id, f.pos, f.vel, f.gravity, f.size, f.born, f.ends)


## From now on it is moved by hand, from where it is.
func _take_over(id: int, f: Shot) -> void:
	if f.flights == null:
		return
	f.flights.take(id)
	f.flights = null
	var t := clampf(_clock - f.born, 0.0, f.ends)
	f.pos = f.at(t)
	f.vel.y -= f.gravity * t
	f.age += t
	f.waited = maxf(_seconds - f.stopped, 0.001) if f.stopped >= 0.0 else 0.0
	_by_hand[id] = f


static func _ref_of(shooter: int) -> Dictionary:
	if shooter <= -Entities.REF_BASE:
		return Entities.ref(Entities.id_of(shooter))
	return {"kind": "player", "id": shooter} if shooter >= 0 else {"kind": "enemy", "id": (-shooter - 1) % 65536}


func stop(id: int, at: Vector3, splash: float) -> void:
	hit(id, at, splash, Vector3.ZERO)
	_end(id)


## It hit something at `at` and flies on with `velocity`.
func hit(id: int, at: Vector3, splash: float, velocity: Vector3) -> void:
	var f: Shot = _flying.get(id)
	var color := Color.WHITE
	var look := ""
	var came := Vector3.ZERO
	if f != null:
		var def := _defs[f.type]
		color = def.color
		look = def.impact_vfx
		came = f.vel
		if def.hit_sound != "":
			Sfx.play_at(def.hit_sound, at)
		var flown := clampf(_clock - f.born, 0.0, f.ends) if f.flights else 0.0
		came.y -= f.gravity * flown
		f.pos = at
		f.vel = velocity
		f.waited = 0.0
		if velocity != Vector3.ZERO:
			if f.flights:
				f.age += flown
				_set_out(id, f, f.life - f.age)
			ViewNodes.tell(f.node, &"on_hit", [at])
		if def.mark != "" and world and world.tracks:
			world.tracks.shot_hit(def, at, splash)
	if look != "":
		# Its own effect, where it really hit: an area's is never left out.
		if splash > 0.0 or EffectLoad.roll_hit(at):
			Fx.show(look, self, {"position": at, "color": color, "radius": splash, "dir": came, "shine": EffectLoad.shine([at])})
	else:
		_impact(at, color, splash)
	# A burst that lands near shakes the view.
	if splash > 0.0:
		CombatFeel.quake(world, at, 0.35, splash * 5.0)


## It turned back at `at`, to whoever fired it.
func turn_back(id: int, at: Vector3) -> void:
	var f: Shot = _flying.get(id)
	if f == null:
		return
	_take_over(id, f)
	f.pos = at
	f.gravity = 0.0
	f.life = f.age + ProjectileWorld.RETURN_TIME
	f.waited = 0.0
	f.back = true
	ViewNodes.tell(f.node, &"on_state", ["return", 0.0])


## A field slows it down from `at` on, or lets it go (ProjectileWorld.FIELD). The graphics card knows one clock for all
## of its shots, so from here on this one is moved by hand.
func slow(id: int, pace: float, at: Vector3, velocity: Vector3) -> void:
	var f: Shot = _flying.get(id)
	if f == null:
		return
	_take_over(id, f)
	f.pace = pace
	f.pos = at
	f.vel = velocity
	f.waited = 0.0


## It is back with its shooter, or lost: gone without an impact.
func vanish(id: int) -> void:
	_end(id)


## An explosion (ProjectileWorld.explode). look: an effect (Fx) that draws it, in place of the ring and the scorch.
func burst(at: Vector3, radius: float, color: Color, look: String = "") -> void:
	if look != "":
		Fx.show(look, self, {"position": at, "color": color, "radius": radius, "shine": EffectLoad.shine([at])})
		return
	_impact(at, color, radius)
	if world and world.tracks:
		world.tracks.burst(at, radius)


## The burst of a shell that only flew to be seen (EnemyAttackDef.lob), where the blow it stood for lands. The blow
## leaves its own mark on the ground.
func shell_burst(def: ProjectileDef, at: Vector3, radius: float) -> void:
	if def.impact_vfx != "":
		Fx.show(def.impact_vfx, self, {"position": at, "color": def.color, "radius": radius, "dir": Vector3.DOWN,
			"shine": EffectLoad.shine([at])})
	else:
		_impact(at, def.color, radius)
	# A shell of fire flashes and throws sparks over the dust; a rock only breaks.
	if def.glow > 0.0:
		var motes := FxMotes.of(self)
		# High enough that the ground does not cut the flash off in a straight line.
		var above := at + Vector3(0.0, maxf(0.5, radius * 0.36), 0.0)
		motes.star(above, Color(def.color, 0.8 * Access.flash()), radius * 0.8, 0.13)
		for n in FxMotes.some(16.0, at):
			var way := Vector3(randf_range(-1.0, 1.0), randf_range(0.15, 1.0), randf_range(-1.0, 1.0)).normalized()
			motes.spark(above, way * randf_range(5.0, 11.0), def.color, randf_range(0.25, 0.55), 0.035)
	CombatFeel.quake(world, at, 0.35, radius * 5.0)


## What "projectile.draw" gets, for shots and thrown weapons (ThrownView): the same keys as "projectile.fly" on the
## server, so one handler can bend both.
static func draw_context(p_world: World, def: ProjectileDef, shooter: Dictionary, data: Dictionary) -> Dictionary:
	return {"world": p_world, "projectile": def.id, "thrown": false, "owner": shooter, "data": data,
		"returning": false}


## Moves a shot on. False once it waited too long for the server's word.
func _advance(f: Shot, delta: float) -> bool:
	var ended := f.waited > 0.0
	var real := delta
	delta *= Dials.of("projectile_time") * f.pace
	if not ended:
		if f.back:
			var home: Variant = _home(_ref_of(f.shooter))
			if home != null:
				var speed := _defs[f.type].return_speed
				ended = f.pos.distance_to(home) <= ProjectileWorld.CATCH_RADIUS + speed * delta
				f.vel = ProjectileMotion.homeward(f.pos, home, speed)
		f.age += delta
		if Hooks.has_handlers("projectile.draw"):
			var ctx := draw_context(world, _defs[f.type], _ref_of(f.shooter), f.data)
			ctx.merge({"position": f.pos, "velocity": f.vel, "age": f.age, "dt": delta, "returning": f.back}, true)
			Hooks.emit("projectile.draw", ctx)
			f.pos = ctx.position
			f.vel = ctx.velocity
		var m := ProjectileMotion.advance(f.pos, f.vel, f.gravity, delta)
		ended = ended or f.age > f.life or (not f.back and ProjectileMotion.blocked(_level, m[0]))
		if not ended:
			f.pos = m[0]
			f.vel = m[1]
	if ended:
		f.waited += real
	return f.waited <= WAIT


## Where the middle of the shooter is drawn now, or null.
func _home(shooter: Dictionary) -> Variant:
	if world == null:
		return null
	if shooter.kind == "enemy":
		return world.enemy_view.centre_of(shooter.id)
	if shooter.kind == "entity":
		return world.entities.center_of(shooter.id) if world.entities.list.has(shooter.id) else null
	var p: Player = world.players.get(shooter.id)
	return p.middle() if p else null


func _process(delta: float) -> void:
	if _own:
		_own.process_mode = Node.PROCESS_MODE_DISABLED if paused else Node.PROCESS_MODE_INHERIT
	if paused:
		return
	if _graphics_revision != Settings.graphics_revision:
		_graphics_revision = Settings.graphics_revision
		for t in _layers.size():
			ProjectileLook.dress(_layers[t], _defs[t])
	_look_after(delta)
	var counts: Array[int] = []
	counts.resize(_layers.size())
	for id: int in _by_hand.keys():
		var f: Shot = _by_hand[id]
		if not _advance(f, delta):
			_end(id)
			continue
		var trail := _defs[f.type].trail_vfx
		if trail != "" and f.waited == 0.0:
			f.trail += delta
			if f.trail >= TRAIL_EVERY:
				f.trail = fmod(f.trail, TRAIL_EVERY)
				Fx.play(trail, self, {"position": f.pos, "dir": f.vel})
		var def := _defs[f.type]
		if def.view.is_valid():
			if _own == null:
				_own = ShotNodes.new()
				add_child(_own)
			f.node = _own.place(world, def, f.node,
				Transform3D(ShotNodes.along(f.vel).scaled(Vector3.ONE * f.size), f.pos))
			if f.node:
				continue
		var mm := _layers[f.type].multimesh
		var n := counts[f.type]
		if n >= mm.instance_count:
			mm.instance_count *= 2
		mm.set_instance_transform(n, Transform3D(_pose(f, _defs[f.type]), f.pos))
		counts[f.type] = n + 1
	for t in _layers.size():
		_layers[t].multimesh.visible_instance_count = counts[t]
	Perf.value("projectiles", _flying.size())


## The shots the graphics card flies: moves their clock on and looks at some of them in turn.
func _look_after(delta: float) -> void:
	if _flying.size() == _by_hand.size():
		_clock = 0.0  # none in the air: a small number keeps its precision
		return
	_clock += delta * Dials.of("projectile_time")
	_seconds += delta
	var bent := Hooks.has_handlers("projectile.draw")
	for t in _flights.size():
		var flights := _flights[t]
		if flights == null or flights.ids.is_empty():
			continue
		if bent:
			# A mod bends their flight from now on.
			for id in flights.ids.duplicate():
				_take_over(id, _flying[id])
			continue
		flights.set_clock(_clock)
		for n in mini(ceili(flights.ids.size() * delta / LOOK_EVERY), flights.ids.size()):
			_turns[t] += 1
			if _turns[t] >= flights.ids.size():
				_turns[t] = 0
			var id := flights.ids[_turns[t]]
			if not _look_at(id, _flying[id]):
				_end(id)
				if flights.ids.is_empty():
					break


## Whether it has run into something or is over: then it stops there and waits for the server's word. False once it
## has waited too long.
func _look_at(id: int, f: Shot) -> bool:
	if f.stopped >= 0.0:
		return _seconds - f.stopped <= WAIT
	var t := _clock - f.born
	if t >= f.ends:
		f.stopped = _seconds
	elif ProjectileMotion.blocked(_level, f.at(t)):
		var inside := t
		for n in HALVINGS:
			var middle := (f.free + inside) * 0.5
			if ProjectileMotion.blocked(_level, f.at(middle)):
				inside = middle
			else:
				f.free = middle
		f.ends = f.free
		f.stopped = _seconds
		f.flights.put(id, f.pos, f.vel, f.gravity, f.size, f.born, f.ends)
	else:
		f.free = t
	return true


## How a shot moved by hand is turned and scaled now.
func _pose(f: Shot, def: ProjectileDef) -> Basis:
	if def.shape == "rock":
		return ProjectileLook.tumble(f.spin, f.turned, f.age).scaled(Vector3.ONE * DRAW_SCALE * f.size)
	if def.glow <= 0.0:
		return Basis().scaled(Vector3.ONE * DRAW_SCALE * f.size)
	return _stretch(f.vel).scaled(Vector3.ONE * f.size)


## Scales the ball into a streak along the velocity.
func _stretch(v: Vector3) -> Basis:
	var speed := v.length()
	if speed < 0.01:
		return Basis().scaled(Vector3.ONE * DRAW_SCALE)
	var up := Vector3.UP if absf(v.y) < speed * 0.99 else Vector3.RIGHT
	var b := Basis.looking_at(v / speed, up)
	return b * Basis().scaled(Vector3(DRAW_SCALE, DRAW_SCALE, DRAW_SCALE * maxf(1.0, speed * STRETCH_PER_SPEED)))


## The impacts on screen now.
func impact_count() -> int:
	var kept := _layers.size() + _flights.size() - _flights.count(null)
	return get_child_count() - kept - (1 if has_node(FxMotes.NAME) else 0) - (1 if _own else 0)


## A flash and sparks where it hit; for area shots a wave of dust as wide as the splash.
func _impact(at: Vector3, color: Color, splash: float) -> void:
	# The wave of an area shot shows where it hurt: it is never left out.
	if splash <= 0.0 and not EffectLoad.roll_hit(at):
		return
	var normal := Vector3.UP
	if splash > 0.0:
		at.y = _level.height_at(at.x, at.z) + 0.05
		normal = _lie_of(at, splash * 0.7)
	Fx.show("projectile_impact", self, {"position": at, "color": color, "radius": splash, "normal": normal,
		"shine": EffectLoad.shine([at])})


## Which way the ground faces round `at`, taken `reach` metres off on every side.
func _lie_of(at: Vector3, reach: float) -> Vector3:
	var x := _level.height_at(at.x - reach, at.z) - _level.height_at(at.x + reach, at.z)
	var z := _level.height_at(at.x, at.z - reach) - _level.height_at(at.x, at.z + reach)
	return Vector3(x, 2.0 * reach, z).normalized()


## The game's own look of it (Fx "projectile_impact"). radius 0: a flash, sparks and a wisp of smoke, above: a wave of
## dust of that size on ground that faces `normal`.
static func draw_impact(parent: Node3D, at: Vector3, color: Color, radius: float, size: float, time: float,
		shine: float, normal: Vector3 = Vector3.UP) -> Node:
	if radius > 0.0:
		return _draw_splash(parent, at, color, radius, size, time, normal)
	# All in FxMotes: a volley costs no node or material of its own.
	var motes := FxMotes.of(parent)
	motes.star(at, Color(color, 0.75 * shine * Access.flash()), 1.15 * size, IMPACT_TIME * 0.55 * time)
	for i in FxMotes.some(9.0, at):
		motes.spark(at, _any_way() * randf_range(3.0, 8.0) * size, Color(color, shine),
			IMPACT_TIME * randf_range(0.7, 1.6) * time, 0.022 * size)
	for i in FxMotes.some(4.0, at):
		var way := _any_way()
		motes.puff(at + way * 0.12 * size, way * randf_range(0.6, 1.5) + Vector3.UP * 0.5, Color(color * 0.6, 0.45),
			IMPACT_TIME * randf_range(1.4, 2.4) * time, 0.16 * size, randf_range(0.45, 0.7) * size, 4.0, 0.4, 0.5)
	return motes


## A direction off a hit, more often up than down.
static func _any_way() -> Vector3:
	return Vector3(randf_range(-1.0, 1.0), randf_range(-0.4, 1.0), randf_range(-1.0, 1.0)).normalized()


static func _draw_splash(parent: Node3D, at: Vector3, color: Color, radius: float, size: float, time: float,
		normal: Vector3) -> Node:
	var mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * radius * 2.0
	mi.mesh = plane
	var mat := ShaderMaterial.new()
	mat.shader = SPLASH_RING
	mat.set_shader_parameter("color", Color(color * 0.8, 1.0))
	mat.set_shader_parameter("radius", radius)
	mat.set_shader_parameter("seed", randf() * 100.0)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.position = at + normal * 0.04
	mi.quaternion = Quaternion(Vector3.UP, normal)
	var tw := mi.create_tween()
	tw.tween_method(func(age: float) -> void: mat.set_shader_parameter("age", age), 0.0, 1.0, SPLASH_TIME * time)
	tw.tween_callback(mi.queue_free)
	# The dust it throws up: low, outwards, and thin enough to see the fight through.
	var motes := FxMotes.of(parent)
	for i in FxMotes.some(9.0, at):
		var out := (mi.quaternion * Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU))
		motes.puff(at + out * radius * randf_range(0.1, 0.45) + normal * 0.15,
			out * radius * randf_range(1.2, 2.6) + normal * randf_range(0.4, 1.4), Color(color * randf_range(0.5, 0.8), 0.42),
			randf_range(0.45, 0.85) * time, 0.22 * radius * size, randf_range(0.5, 0.75) * radius * size, 4.0, 0.3)
	return mi
