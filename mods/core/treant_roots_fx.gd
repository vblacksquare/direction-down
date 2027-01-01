extends RefCounted
## Client: what the Rotten Tree (boss.gd) looks like as it falls, as its roots hunt and stand, and as it goes about under
## the ground. Looks only; treant_fx.gd has what these are made of.

const Me := preload("treant_roots_fx.gd")
const Base := preload("treant_fx.gd")

## The shadow it throws on whoever it is about to fall on.
const SHADE := Color(0.008, 0.012, 0.014)
## Seconds of its windup after which it comes down (boss.gd).
const TOPPLE := 1.75
## Metres of a tree of size 1 from its foot to its crown, and how wide the crown is.
const LENGTH := 13.4
## How high the back of one of size 1 is as it lies, and how far out of it a root that runs it through stands.
const BACK := 3.0
const SPEAR := 4.5

static var _root_meshes: Dictionary = {}


static func register(api: ModApi) -> void:
	for look: Array in [["treant_pinned", _pinned], ["treant_root_breaks", _root_breaks]]:
		api.vfx({"id": look[0], "color": Base.LIGHT, "play": look[1]})


# ---------------------------------------------------------------- the fall


## It leans back: its shadow comes over the ground it will fall on, darker and darker, inside a thin rim of the danger
## colour. Wood cracks, and its roots tear at the back of its foot.
static func leans(world: World, data: Dictionary, node: Node3D) -> void:
	var at: Vector3 = data.points[0]
	var yaw: float = data.yaw
	var size := float(data.length) / LENGTH
	var shade := Shade.new()
	shade.seconds = float(data.windup)
	node.add_child(shade)
	shade.cover(node)
	var later := Base.Later.new()
	node.add_child(later)
	var behind := at - Base._way(yaw) * 2.2 * size
	for k: Array in [[0.05, -2.0], [0.55, 1.0], [1.05, 3.0]]:
		later.after(float(k[0]), func() -> void:
			Sfx.play_at("treant_creak", at + Vector3(0.0, 5.0, 0.0) * size, float(k[1]))
			Base._play(world, "treant_fall", {"position": at - Base._way(yaw) * 1.5 * size, "height": 10.0 * size, "radius": 3.0 * size,
				"count": 9.0})
			Base._play(world, "treant_tremor", {"position": at, "radius": 4.0 * size, "count": 9.0})
			Base._shake(world, at, 0.25, 50.0))
	later.after(TOPPLE, func() -> void:
		# The last of what held it tears.
		Sfx.play_at("treant_creak", at + Vector3(0.0, 3.0, 0.0) * size, 7.0)
		Sfx.play_at("treant_ridge", at, 2.0)
		Base._play(world, "treant_eruption", {"position": behind, "radius": 2.6 * size, "force": 0.7})
		Base._shake(world, at, 0.6, 70.0))


## It is down at its full length: the ground bursts all along it, and most where the crown lands.
static func falls(world: World, data: Dictionary) -> void:
	_lands(world, data.points[0], data.yaw, float(data.length) / LENGTH)


static func _lands(world: World, at: Vector3, yaw: float, size: float) -> void:
	var way := Base._way(yaw)
	var side := Base._way(yaw - PI / 2.0)
	for k: Array in [[3.4, 1.9, 0.55], [6.6, 2.4, 0.7], [10.4, 3.8, 1.15]]:
		var p := Base._floor(world, at + way * float(k[0]) * size)
		Base._play(world, "treant_eruption", {"position": p, "radius": float(k[1]) * size, "force": float(k[2])})
		GroundMarks.press(p, float(k[1]) * size * 1.2)
		world.leave_mark("crater", p, Vector2.ONE * float(k[1]) * size * 2.0, randf() * TAU)
	# Dust driven out to both sides of it, low, all along.
	var motes := FxMotes.of(world.fx_root())
	for i in FxMotes.some(70.0, at):
		var along := randf_range(0.5, LENGTH) * size
		var out := side * (1.0 if i % 2 else -1.0)
		var p := Base._floor(world, at + way * along + out * randf_range(0.5, 2.0) * size)
		motes.puff(p + Vector3(0.0, 0.4, 0.0), (out * randf_range(6.0, 13.0) + way * randf_range(-1.0, 3.0)) + Vector3(0.0, randf_range(0.3, 1.6), 0.0),
			Base.DUST if i % 3 else Base.PALE_DUST, randf_range(1.4, 2.8), 1.2, randf_range(3.5, 6.0), 2.4, 0.3)
	var crown := at + way * 10.5 * size
	Base._play(world, "treant_fall", {"position": crown, "height": 4.0 * size, "radius": 3.5 * size, "count": 46.0})
	Base._play(world, "treant_shafts", {"position": crown, "radius": 3.0 * size, "count": 7, "height": 4.0 * size, "seconds": 0.9})
	Sfx.play_at("boss_slam", crown, 4.0)
	Sfx.play_at("treant_erupt", at + way * 5.0 * size, 2.0)
	Rumble.play("roar")
	Base._shake(world, at + way * 6.0 * size, 1.0, Base.FELT)


## Run through by its own roots: each comes out of its back, taller than it stood, and the light in the tree bursts out
## there. args: position, yaw, size, roots (where their middles are), seconds (how long they hold it).
static func _pinned(parent: Node3D, args: Dictionary) -> Node:
	var motes := FxMotes.of(parent)
	var clods := Base.Clods.of(parent) as Base.Clods
	var world: Variant = args.get("world")
	var size := float(args.get("size", 1.0))
	var color: Color = args.get("color", Base.LIGHT)
	for foot: Vector3 in args.get("roots", []):
		foot = Base._floor(world, foot)
		var wound := foot + Vector3(0.0, BACK * size, 0.0)
		_spear(parent, foot, BACK * size + SPEAR, float(args.get("seconds", 6.0)))
		for i in FxMotes.some(34.0, wound):
			var a := randf() * TAU
			var out := Vector3(sin(a), 0.0, cos(a))
			motes.spark(wound + out * 0.6, out * randf_range(1.0, 6.0) + Vector3(0.0, randf_range(5.0, 14.0), 0.0), color,
				randf_range(0.8, 1.8), 0.13, 0.07, 9.0, 0.4)
			if i % 3 == 0:
				clods.fling(wound, out * randf_range(2.0, 7.0) + Vector3(0.0, randf_range(4.0, 11.0), 0.0),
					Base.WOOD.darkened(0.3) if i % 2 else Base.BARK, Vector3(0.24, 0.2, randf_range(0.6, 1.3)), 2.6, foot.y)
		motes.lamp(wound, color, 9.0, 16.0, 0.9)
	Base._shake(world, args.get("position", Vector3.ZERO), 1.0, 70.0)
	return motes


## A root that has gone through it, `tall` metres from its foot to its tip, for `seconds`.
static func _spear(parent: Node3D, foot: Vector3, tall: float, seconds: float) -> void:
	var root := MeshInstance3D.new()
	root.mesh = _root_mesh(absi(hash(foot)) % 4)
	root.material_overlay = Palette.outline(false) if Settings.values.outlines else null
	root.rotation.y = randf() * TAU
	root.scale = Vector3(1.25, tall / 9.0, 1.25)
	parent.add_child(root)
	root.global_position = foot + Vector3(0.0, -tall * 0.55, 0.0)
	var tween := root.create_tween()
	tween.tween_property(root, "global_position:y", foot.y + 0.7, 0.14).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(root, "global_position:y", foot.y, 0.3)
	tween.tween_interval(maxf(seconds - 0.44, 0.0))
	tween.tween_property(root, "global_position:y", foot.y - tall, 0.5).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_callback(root.queue_free)


## The shadow of what comes down: over what the warning is drawn of (BossView._drape), which is its area from now on.
class Shade extends Node3D:
	var seconds := 2.4
	var _time := 0.0
	var _dark: StandardMaterial3D
	var _rim: StandardMaterial3D
	var _all: Array[Node3D] = []

	func cover(node: Node3D) -> void:
		for child in node.get_children():
			var mi := child as MeshInstance3D
			if child == self:
				continue
			if mi == null or mi.mesh == null or mi.mesh.get_surface_count() == 0 or (_rim and _dark):
				# (What fills the area over the windup: here the shadow itself tells the time.)
				if child is Node3D and mi == null and not child is OmniLight3D:
					(child as Node3D).visible = false
				continue
			_all.append(mi)
			var look := StandardMaterial3D.new()
			look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			look.cull_mode = BaseMaterial3D.CULL_DISABLED
			look.disable_fog = true
			mi.material_override = look
			if _rim == null:
				_rim = look
				look.albedo_color = Color(Palette.DANGER, 0.5)
				look.render_priority = 1
			else:
				_dark = look
				look.albedo_color = Color(Me.SHADE, 0.0)

	func _process(delta: float) -> void:
		_time += delta * Dials.of("enemy_time")
		var k := clampf(_time / maxf(seconds, 0.01), 0.0, 1.0)
		if _time >= seconds:
			for mi in _all:
				mi.visible = false
			return
		if _dark:
			_dark.albedo_color.a = lerpf(0.3, 0.82, k * k)
		if _rim:
			_rim.albedo_color.a = lerpf(0.45, 1.0, k)


# ---------------------------------------------------------------- the roots


## One of its roots on its way under the ground: a mound runs from where the last came up to where this one will.
static func mound(world: World, data: Dictionary, node: Node3D) -> void:
	var to: Vector3 = data.points[0]
	var run := Mound.new()
	run.world = world
	run.from = (data.values as Dictionary).get("from", to)
	run.to = to
	run.seconds = float(data.windup) * 0.9
	node.add_child(run)


## It has broken out. What stands there then is a solid (draw_root).
static func root_out(world: World, data: Dictionary) -> void:
	var at: Vector3 = data.points[0]
	Base._play(world, "treant_eruption", {"position": at, "radius": float(data.radius), "force": 0.6})
	Base._play(world, "treant_cracks", {"position": at, "radius": float(data.radius) + 1.4, "grow": 0.15, "hold": 1.2})
	world.leave_mark("crater", at, Vector2.ONE * float(data.radius) * 1.7, randf() * TAU)
	Sfx.play_at("treant_erupt", at, -5.0)
	Base._shake(world, at, 0.55, 22.0)


## Hook "solid.draw": a root as thick as a tree, bent like a claw.
static func draw_root(ctx: Dictionary) -> void:
	var solid: Dictionary = ctx.solid
	if not (solid.data as Dictionary).has("treant_root"):
		return
	ctx.cancel = true
	var size: Vector3 = solid.size
	var root := MeshInstance3D.new()
	root.mesh = _root_mesh(absi(hash(solid.id)) % 4)
	root.material_overlay = Palette.outline(false) if Settings.values.outlines else null
	root.scale = Vector3(size.x / 1.9, size.y / 9.0, size.z / 1.9)
	(ctx.node as Node3D).add_child(root)
	root.position.y = -size.y * 1.6
	var tween := root.create_tween()
	tween.tween_property(root, "position:y", -size.y * 0.5 + 0.5, 0.13).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(root, "position:y", -size.y * 0.5, 0.18)


## A root 9 m tall, its foot at the origin: a crooked tapering stem that bends over at its tip, and a few that wind about
## its foot. `kind`: one of four.
static func _root_mesh(kind: int) -> ArrayMesh:
	if _root_meshes.has(kind):
		return _root_meshes[kind]
	var rng := RandomNumberGenerator.new()
	rng.seed = 71 + kind * 13
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lean := rng.randf() * TAU
	var over := Vector3(sin(lean), 0.0, cos(lean))
	var stem: Array = []
	for i in 9:
		var k := i / 8.0
		var p := Vector3(0.0, -1.2 + 10.2 * (k - 0.06 * k * k), 0.0) + over * (2.0 * pow(k, 3.0) - 0.45 * sin(k * PI))
		p += Vector3(rng.randf_range(-0.2, 0.2), 0.0, rng.randf_range(-0.2, 0.2)) * (1.0 - absf(k - 0.5))
		stem.append([p, lerpf(1.2, 0.1, pow(k, 0.85)) * rng.randf_range(0.9, 1.1)])
	stem.append([(stem[8][0] as Vector3) + over * 1.1 + Vector3(0.0, -0.35, 0.0), 0.02])
	_tube(st, stem, 7, rng, true)
	for n in 5:
		var a := TAU * n / 5.0 + rng.randf() * 0.7
		var out := Vector3(sin(a), 0.0, cos(a))
		var tall := rng.randf_range(1.6, 3.6)
		var limb: Array = []
		for i in 5:
			var k := i / 4.0
			limb.append([out.rotated(Vector3.UP, k * 1.3) * lerpf(1.5, 0.75, k) + Vector3(0.0, -0.7 + tall * k, 0.0),
				lerpf(0.42, 0.05, k)])
		_tube(st, limb, 5, rng, false)
	var mesh := st.commit()
	mesh.surface_set_material(0, Palette.toon(Color.WHITE, true))
	_root_meshes[kind] = mesh
	return mesh


## rings: [[middle, radius], ...]. torn: pale wood shows where it is thinnest.
static func _tube(st: SurfaceTool, rings: Array, sides: int, rng: RandomNumberGenerator, torn: bool) -> void:
	var points: Array = []
	for i in rings.size():
		var here: Vector3 = rings[i][0]
		var axis := ((rings[mini(i + 1, rings.size() - 1)][0] as Vector3) - (rings[maxi(i - 1, 0)][0] as Vector3)).normalized()
		var right := axis.cross(Vector3.FORWARD if absf(axis.z) < 0.9 else Vector3.RIGHT).normalized()
		var ahead := right.cross(axis)
		var ring := PackedVector3Array()
		for s in sides:
			var a := TAU * s / sides + i * 0.3
			# Ridged like bark: every other edge lies deeper.
			ring.append(here + (right * cos(a) + ahead * sin(a)) * float(rings[i][1]) * (1.0 if s % 2 == 0 else 0.76))
		points.append(ring)
	for i in rings.size() - 1:
		var k := float(i) / (rings.size() - 1)
		for s in sides:
			var a: Vector3 = points[i][s]
			var b: Vector3 = points[i][(s + 1) % sides]
			var c: Vector3 = points[i + 1][(s + 1) % sides]
			var d: Vector3 = points[i + 1][s]
			var tone := Base.BARK.lerp(Base.EARTH, maxf(0.5 - k * 2.0, 0.0)).lightened(rng.randf_range(0.0, 0.09))
			if torn and i >= rings.size() - 3:
				tone = Base.WOOD.darkened(0.25)
			var normal := (b - a).cross(d - a).normalized()
			if normal.dot((a + b) * 0.5 - (rings[i][0] as Vector3)) < 0.0:
				normal = -normal
			# (the engine's front faces wind clockwise)
			var around := [a, c, b, a, d, c] if (b - a).cross(c - a).dot(normal) > 0.0 else [a, b, c, a, c, d]
			# (What a vertex carries is taken as it is, not as a colour of the palette.)
			tone = tone.srgb_to_linear()
			for v: Vector3 in around:
				st.set_normal(normal)
				st.set_color(tone)
				st.add_vertex(v)


## A root falls to pieces. args: position (its foot).
static func _root_breaks(parent: Node3D, args: Dictionary) -> Node:
	var motes := FxMotes.of(parent)
	var clods := Base.Clods.of(parent) as Base.Clods
	var at := Base._floor(args.get("world"), args.get("position", Vector3.ZERO))
	for i in FxMotes.some(26.0, at):
		var a := randf() * TAU
		var out := Vector3(sin(a), 0.0, cos(a))
		var p := at + out * randf_range(0.2, 0.8) + Vector3(0.0, randf_range(0.3, 8.0), 0.0)
		clods.fling(p, out * randf_range(1.0, 5.0) + Vector3(0.0, randf_range(0.0, 5.0), 0.0),
			Base.BARK if i % 3 else Base.WOOD.darkened(0.35), Vector3(0.4, 0.34, randf_range(0.8, 1.9)), randf_range(1.6, 2.8), at.y)
		if i % 3 == 0:
			motes.puff(p, out * 1.5, Base.DUST, randf_range(1.0, 1.8), 0.7, 2.4, 2.0, 0.2)
	Sfx.play_at("treant_vines", at)
	return clods


## Earth heaped up over what runs beneath it, and the small roots it drags through the ground.
class Mound extends Node3D:
	const LUMPS := 9

	var world: World
	var from := Vector3.ZERO
	var to := Vector3.ZERO
	var seconds := 0.7
	## How large it is: 1 for a root, more for the tree itself.
	var size := 1.0
	var _time := 0.0
	var _was := Vector3.INF
	var _owed := 0.0
	var _heap := Node3D.new()
	## Whether it rolls over as it goes; otherwise it faces the way it runs.
	var _turns := true

	func _init() -> void:
		add_child(_heap)
		for i in LUMPS:
			var lump := MeshInstance3D.new()
			lump.mesh = Base._clod()
			lump.material_override = Palette.toon(Base.EARTH.lightened(0.05 * (i % 3)), true)
			var a := TAU * i / (LUMPS - 1)
			lump.position = Vector3.ZERO if i == 0 else Vector3(sin(a) * 0.95, -0.25, cos(a) * 0.95)
			lump.scale = Vector3(2.3, 1.6, 2.3) if i == 0 else Vector3(1.3, 0.9, 1.3) * randf_range(0.8, 1.2)
			lump.rotation = Vector3(randf(), randf() * TAU, randf())
			_heap.add_child(lump)
		for i in 4:
			var spike := MeshInstance3D.new()
			spike.mesh = Base._spike()
			var a := TAU * i / 4.0 + 0.4
			spike.position = Vector3(sin(a) * 0.7, 0.1, cos(a) * 0.7)
			spike.scale = Vector3(0.9, 1.3, 0.9)
			spike.rotation = Vector3(0.9, a, 0.0)
			_heap.add_child(spike)

	## The tree itself runs beneath: the claws of its arms cut through the ground over it, bent back by the speed.
	func claws() -> void:
		var kind := 0
		for k: Array in [[-0.95, 0.5, 1.5], [-0.55, 0.15, 2.1], [-0.2, -0.1, 1.7], [0.35, 0.3, 2.3], [0.8, 0.0, 1.9], [1.1, 0.55, 1.2]]:
			var claw := MeshInstance3D.new()
			kind = (kind + 1) % 4
			claw.mesh = Me._root_mesh(kind)
			claw.material_overlay = Palette.outline(false) if Settings.values.outlines else null
			claw.position = Vector3(float(k[0]), 0.1, float(k[1]))
			claw.scale = Vector3(0.27, float(k[2]) / 9.0, 0.27)
			claw.rotation = Vector3(-0.55, 0.0, float(k[0]) * -0.25)
			_heap.add_child(claw)
		_turns = false

	func _process(delta: float) -> void:
		if world.paused:
			return
		_time += delta * Dials.of("enemy_time")
		var k := clampf(_time / maxf(seconds, 0.01), 0.0, 1.0)
		go(from.lerp(to, 1.0 - pow(1.0 - k, 1.6)), delta)
		if k >= 1.0:
			# It is under its place, and heaves.
			_heap.scale = Vector3.ONE * size * (1.0 + 0.25 * absf(sin(_time * 30.0)))

	## It is at `at` now.
	func go(at: Vector3, delta: float) -> void:
		at = Base._floor(world, at)
		_heap.position = at + Vector3(0.0, 0.12 * size, 0.0)
		_heap.scale = Vector3.ONE * size
		var far := _was.distance_to(at) if _was != Vector3.INF else 0.0
		var way := _was.direction_to(at) if far > 0.01 else Vector3.ZERO
		if _turns:
			_heap.rotation.y += delta * 3.0
		elif way != Vector3.ZERO:
			_heap.rotation.y = lerp_angle(_heap.rotation.y, atan2(-way.x, -way.z), 1.0 - exp(-12.0 * delta))
		if _was == Vector3.INF:
			_was = at
		_owed += far
		var motes := FxMotes.of(world.fx_root())
		var clods := Base.Clods.of(world.fx_root()) as Base.Clods
		var step := 0.9 * size
		# The earth it throws up is no coarser for a hill than for a root, there is only more of it.
		var coarse := minf(size, 1.5)
		while _owed > step:
			_owed -= step
			var p := Base._floor(world, at - way * _owed)
			motes.puff(p + Vector3(0.0, 0.3, 0.0), Vector3(randf_range(-0.8, 0.8), randf_range(0.6, 1.8), randf_range(-0.8, 0.8)), Base.DUST,
				randf_range(0.9, 1.6), 0.6 * coarse, 2.4 * coarse, 1.8, 0.2)
			for side: float in [1.0, -1.0]:
				var out := way.cross(Vector3.UP) * side
				clods.fling(p + Vector3(0.0, 0.2, 0.0), out * randf_range(1.5, 3.5) + Vector3(0.0, randf_range(3.0, 6.5), 0.0),
					Base.EARTH if randf() < 0.7 else Base.STONE, Base._chunk(randf_range(0.12, 0.3) * coarse), randf_range(1.1, 2.0), p.y)
			# A furrow of raised earth stays behind it a while.
			for i in 1 + int(size):
				var q := Base._floor(world, p + Vector3(randf_range(-0.7, 0.7), 0.0, randf_range(-0.7, 0.7)) * size)
				clods.fling(q, Vector3(0.0, 0.6, 0.0), Base.EARTH.darkened(0.35), Base._chunk(randf_range(0.3, 0.5) * coarse), 2.4, q.y - 0.16)
			if randf() < 0.5:
				GroundMarks.press(p, 1.4 * size)
		_was = at


# ---------------------------------------------------------------- under the ground


## The whole of it goes down, and comes on as a hill that runs.
static func sinks(world: World, data: Dictionary, node: Node3D) -> void:
	var go := Going.new()
	go.world = world
	go.data = data
	node.add_child(go)


## It is right beneath: the ground opens in light before it is out.
static func breaks(world: World, data: Dictionary, node: Node3D) -> void:
	var at: Vector3 = data.points[0]
	var size := float(data.radius) / 3.7
	var windup := float(data.windup)
	var later := Base.Later.new()
	node.add_child(later)
	Sfx.play_at("treant_rumble", at, 4.0)
	Base._play(world, "treant_cracks", {"position": at, "radius": 6.0 * size, "grow": windup * 0.8, "hold": 1.6})
	Base._play(world, "treant_shafts", {"position": at, "radius": 3.6 * size, "count": 12, "height": 9.0 * size, "seconds": windup + 0.3})
	for i in 8:
		later.after(windup * i / 8.0, func() -> void:
			Base._play(world, "treant_tremor", {"position": at, "radius": 4.5 * size, "count": 8.0 + i * 2.0})
			Base._shake(world, at, 0.3 + 0.06 * i, 40.0))
	var spikes := Base.Spikes.new()
	world.fx_root().add_child(spikes)
	for i in 18:
		var a := TAU * i / 18.0 + randf() * 0.2
		var out := Vector3(sin(a), 0.0, cos(a))
		spikes.add(Base._floor(world, at + out * randf_range(3.2, 4.4) * size), out, randf_range(0.3, 0.7), randf_range(1.2, 3.2) * size,
			randf_range(1.0, 2.0) * size, randf() * windup * 0.7, 0.18, 2.4, 0.9)


class Going extends Node3D:
	var world: World
	var data: Dictionary
	var _time := 0.0
	var _owed := 0.0
	var _mound: Mound
	var _light := OmniLight3D.new()
	var _rumble := 0.0

	func _ready() -> void:
		_light.light_color = Base.LIGHT
		_light.light_energy = 0.0
		add_child(_light)

	func _process(delta: float) -> void:
		if world.paused:
			return
		_time += delta * Dials.of("enemy_time")
		var caster: Array = Base._caster(world, data)
		var at := Base._floor(world, caster[0])
		var size: float = caster[2]
		var windup := float(data.windup)
		if _time < windup:
			# It screws itself down, and the earth it pushes out heaps up round it.
			var k := _time / windup
			_owed += delta * (8.0 + 40.0 * k)
			while _owed >= 1.0:
				_owed -= 1.0
				var a := randf() * TAU
				var out := Vector3(sin(a), 0.0, cos(a))
				var p := Base._floor(world, at + out * randf_range(1.6, 3.4) * size)
				(Base.Clods.of(world.fx_root()) as Base.Clods).fling(p, out * randf_range(1.0, 5.0) + Vector3(0.0, randf_range(3.0, 9.0), 0.0),
					Base.EARTH if randf() < 0.7 else Base.STONE, Base._chunk(randf_range(0.2, 0.5)), randf_range(1.4, 2.4), p.y)
				if randf() < 0.5:
					FxMotes.of(world.fx_root()).puff(p + Vector3(0.0, 0.4, 0.0), out * randf_range(1.0, 4.0) + Vector3(0.0, 1.0, 0.0), Base.DUST,
						randf_range(1.2, 2.2), 1.0, randf_range(3.0, 5.0), 2.0, 0.3)
			Base._shake(world, at, 0.3 + 0.4 * k, 60.0)
			return
		if _mound == null:
			Base._play(world, "treant_eruption", {"position": at, "radius": 3.2 * size, "force": 0.9})
			world.leave_mark("crater", at, Vector2.ONE * 7.0 * size, randf() * TAU)
			_mound = Mound.new()
			_mound.world = world
			_mound.size = 2.1 * size
			_mound.claws()
			add_child(_mound)
			# (After it is in the tree: being ready switches it on.)
			_mound.set_process(false)
		_mound.go(at, delta)
		_light.global_position = at + Vector3(0.0, 1.5, 0.0)
		_light.omni_range = 9.0 * size
		_light.light_energy = 2.5 * (0.7 + 0.3 * sin(_time * 17.0)) * Access.flash()
		_rumble -= delta
		if _rumble <= 0.0:
			_rumble = 0.45
			Sfx.play_at("treant_ridge", at, 1.0)
			Base._play(world, "treant_cracks", {"position": at, "radius": 3.4 * size, "grow": 0.2, "hold": 0.9})
		Base._shake(world, at, 0.55, 45.0)
