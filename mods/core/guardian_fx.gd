extends RefCounted
## Client: what the Guardian (guardian.gd) looks like when it comes and strikes: the paving of the square heaving and
## flung, warm light in the cracks under it, its chains lying across the square, its bells seen as rings in the air,
## smoke from its chimneys, the wall of fire out of the furnace in its chest. Looks only, and nothing here is the danger colour: the
## telegraphs alone are. Its attacks call here (EnemyAttackDef.warn_view, strike_view and wave_view); the looks are
## VfxDefs, so a mod can redraw them.

const Treant := preload("treant_fx.gd")
## This script, so the inner classes reach its constants and static functions.
const Me := preload("guardian_fx.gd")

## The natives' warm light; values under 1, or the air turns it cream.
const GLOW := Color(0.95, 0.5, 0.1)
const EMBER := Color(1.0, 0.42, 0.06)
const DUST := Color(0.19, 0.17, 0.155, 0.46)
const PALE_DUST := Color(0.27, 0.245, 0.22, 0.32)
const SMOKE := Color(0.075, 0.07, 0.072, 0.58)
const STONE := Color(0.105, 0.098, 0.09)
const PAVING := Color(0.07, 0.068, 0.07)
const IRON := Color(0.12, 0.13, 0.15)
## How far away its coming is still felt by the camera, metres.
const FELT := 130.0
## The Guardian of ordinary size is this much bigger than its model was made (height 16.4 in guardian.gd); what makes one
## bigger still comes on top (_caster).
const SCALE := 1.29
## Where its parts are, metres in its own space (x right, y up, z behind), from tools/blender/guardian.py.
const CHIMNEYS: Array[Vector3] = [Vector3(-0.4, 7.9, 2.6) * SCALE, Vector3(0.65, 7.45, 2.0) * SCALE]
const FURNACE := Vector3(0.0, 2.7, -3.2) * SCALE
const BELLS: Array[Vector3] = [Vector3(-1.15, 8.7, 1.2) * SCALE, Vector3(1.45, 7.75, 0.55) * SCALE]
## The wall of heat: how high its flames stand, the low part (which the slabs stop) and all of it, metres; how many
## curtains trail behind its front, and how far apart, radians.
const WALL_LOW := 2.1
const WALL_HIGH := 7.0
const CURTAINS := 5
const TRAIL := 0.055

const SHADERS := {
	"ring": """shader_type spatial;
// The voice of a bell: a thin band of warm light in the air that widens and dies.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec4 light : source_color;
uniform float fade = 1.0;
void fragment() {
	float across = 1.0 - abs(UV.y * 2.0 - 1.0);
	ALBEDO = light.rgb;
	ALPHA = across * across * fade * 0.55;
}
""",
	"wall": """shader_type spatial;
// A curtain of flame out of the furnace: thick at the ground, licking and thinning upwards.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec4 light : source_color;
instance uniform float strength = 0.6;
instance uniform float long_way = 8.0;
void fragment() {
	float up = 1.0 - UV.y;
	float along = UV.x * long_way;
	float lick = 0.5 * sin(along * 1.7 - TIME * 9.0) + 0.5 * sin(along * 0.61 + TIME * 13.0);
	float top = 0.74 + 0.26 * lick;
	ALBEDO = mix(light.rgb, vec3(0.95, 0.7, 0.25), smoothstep(0.45, 0.0, up));
	ALPHA = smoothstep(top, top * 0.15, up) * strength;
}
""",
}

static var _shaders: Dictionary = {}
static var _slab_mesh: ArrayMesh
static var _ring_mesh: ArrayMesh
static var _link_mesh: TorusMesh


static func register(api: ModApi) -> void:
	for look: Array in [["guardian_eruption", _eruption], ["guardian_cracks", _cracks], ["guardian_ring", _bell_ring],
			["guardian_dust", _column]]:
		api.vfx({"id": look[0], "color": GLOW, "play": look[1]})
	# Everything it is drawn with, made once before the first fight (EffectWarmup): no frame waits for it.
	api.vfx({"id": "guardian_warm", "play": _warm})
	api.on("boss.changed", _boss_changed)
	api.on("solid.draw", _draw_slab)


static func _material(name: String) -> ShaderMaterial:
	if not _shaders.has(name):
		var shader := Shader.new()
		shader.code = SHADERS[name]
		_shaders[name] = shader
	var m := ShaderMaterial.new()
	m.shader = _shaders[name]
	m.set_shader_parameter("light", GLOW)
	return m


## One of each mesh and material, shaders and all.
static func _warm(parent: Node3D, _args: Dictionary) -> Node:
	var root := Node3D.new()
	parent.add_child(root)
	var heave := Heave.new()
	root.add_child(heave)
	heave.add(Vector3.ZERO, 0.0, Vector3.ONE, Vector3.RIGHT, 0.2, 0.0, 0.1, 0.5, 0.2)
	var ring := Ring.new()
	ring.setup(Vector3.UP, 1.0, 3.0, 0.3, 0.0)
	root.add_child(ring)
	var slab := MeshInstance3D.new()
	slab.mesh = _slab()
	slab.material_override = Palette.toon(Color(0.13, 0.12, 0.11), true)
	root.add_child(slab)
	var link := MeshInstance3D.new()
	link.mesh = _link()
	link.material_override = Palette.toon(IRON)
	root.add_child(link)
	var flame := MeshInstance3D.new()
	flame.mesh = QuadMesh.new()
	flame.material_override = _material("wall")
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(flame)
	var cracks := Treant.Cracks.new()
	root.add_child(cracks)
	cracks.setup({"position": Vector3.ZERO, "radius": 2.0, "grow": 0.1, "hold": 0.1, "color": GLOW})
	Treant.Clods.of(root).call("fling", Vector3.UP, Vector3.UP, STONE, Vector3.ONE * 0.2, 0.3, 0.0)
	return root


# --- Tools --------------------------------------------------------------------------------------------------------------

## A link of chain lying flat: long, thick iron.
static func _link() -> TorusMesh:
	if _link_mesh:
		return _link_mesh
	_link_mesh = TorusMesh.new()
	_link_mesh.inner_radius = 0.2
	_link_mesh.outer_radius = 0.44
	_link_mesh.rings = 10
	_link_mesh.ring_segments = 6
	return _link_mesh


## A dressed stone of paving a metre across: bevelled, every face its own shade. Stretched, it is a slab or a block.
static func _slab() -> ArrayMesh:
	if _slab_mesh:
		return _slab_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var ring := func(half: float, y: float) -> Array:
		var out: Array = []
		for c: Vector2 in [Vector2(-1, -0.72), Vector2(-0.72, -1), Vector2(0.72, -1), Vector2(1, -0.72), Vector2(1, 0.72),
				Vector2(0.72, 1), Vector2(-0.72, 1), Vector2(-1, 0.72)]:
			out.append(Vector3(c.x * half * rng.randf_range(0.9, 1.08), y + rng.randf_range(-0.04, 0.04),
				c.y * half * rng.randf_range(0.9, 1.08)))
		return out
	var rings: Array = [ring.call(0.44, -0.5), ring.call(0.5, -0.34), ring.call(0.5, 0.36), ring.call(0.42, 0.5)]
	var face := func(corners: Array) -> void:
		var shade := rng.randf_range(0.7, 1.08)
		var normal: Vector3 = ((corners[1] - corners[0]) as Vector3).cross(corners[2] - corners[0]).normalized()
		var middle := Vector3.ZERO
		for c: Vector3 in corners:
			middle += c / corners.size()
		if normal.dot(middle) < 0.0:
			normal = -normal
		var order: Array = corners.duplicate()
		# (the engine's front faces wind clockwise)
		if ((order[1] - order[0]) as Vector3).cross(order[2] - order[0]).dot(normal) > 0.0:
			order.reverse()
		for i in range(1, order.size() - 1):
			for v: Vector3 in [order[0], order[i], order[i + 1]]:
				st.set_normal(normal)
				st.set_color(Color(shade, shade, shade))
				st.add_vertex(v)
	for j in 3:
		for i in 8:
			face.call([rings[j][i], rings[j][(i + 1) % 8], rings[j + 1][(i + 1) % 8], rings[j + 1][i]])
	face.call(rings[3])
	face.call(rings[0])
	_slab_mesh = st.commit()
	return _slab_mesh


static func _way(yaw: float) -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


static func _floor(world: Variant, p: Vector3) -> Vector3:
	return Treant._floor(world, p)


static func _shake(world: Variant, at: Vector3, strength: float, reach: float) -> void:
	Treant._shake(world, at, strength, reach)


static func _play(world: World, id: String, args: Dictionary) -> void:
	args["world"] = world
	args["important"] = true
	Fx.play(id, world.fx_root(), args)


static func _later(world: World) -> Treant.Later:
	var later := Treant.Later.new()
	world.fx_root().add_child(later)
	return later


## [where it stands, which way it faces, how large it is] for a telegraph of its own.
static func _caster(world: World, data: Dictionary) -> Array:
	return Treant._caster(world, data)


## A point of its body in the world.
static func _part(caster: Array, local: Vector3) -> Vector3:
	return (caster[0] as Vector3) + Basis(Vector3.UP, float(caster[1])) * local * float(caster[2])


static func _scorch(world: World, p: Vector3, size: float) -> void:
	world.leave_mark("crater", _floor(world, p), Vector2.ONE * size, randf() * TAU)
	GroundMarks.press(p, size * 0.6)


# --- The looks ----------------------------------------------------------------------------------------------------------

## The paving bursting: slabs heaved up and let fall, stones, dust. args: position, radius, force.
static func _eruption(parent: Node3D, args: Dictionary) -> Node:
	var motes := FxMotes.of(parent)
	var clods: Variant = Treant.Clods.of(parent)
	var at: Vector3 = args.get("position", Vector3.ZERO)
	var radius := float(args.get("radius", 4.0))
	var force := float(args.get("force", 1.0))
	var world: Variant = args.get("world")
	var heave := Heave.new()
	parent.add_child(heave)
	var count := int(8 + radius * 1.6)
	for i in count:
		var a := TAU * i / count + randf() * 0.4
		var out := Vector3(sin(a), 0.0, cos(a))
		var p := _floor(world, at + out * radius * randf_range(0.3, 0.95))
		var size := Vector3(randf_range(0.8, 1.7), randf_range(0.35, 0.6), randf_range(0.7, 1.4)) * clampf(radius / 5.0, 0.6, 1.5)
		heave.add(p, a + randf_range(-0.5, 0.5), size, out, randf_range(0.35, 0.95) * force, randf() * 0.06,
			randf_range(0.09, 0.16), randf_range(0.5, 1.2), randf_range(0.5, 0.9))
	for i in FxMotes.some(30.0 * force, at):
		var a := randf() * TAU
		var out := Vector3(sin(a), 0.0, cos(a))
		var p := _floor(world, at + out * radius * randf_range(0.1, 0.95))
		motes.puff(p + Vector3(0.0, 0.5, 0.0), out * randf_range(2.0, 7.0) * force + Vector3(0.0, randf_range(0.6, 4.5), 0.0),
			DUST if i % 3 else PALE_DUST, randf_range(1.6, 3.4), 1.4, randf_range(2.6, 4.6) * force, 1.9, 0.5)
	for i in FxMotes.some(40.0 * force, at):
		var a := randf() * TAU
		var out := Vector3(sin(a), 0.0, cos(a))
		var p := _floor(world, at + out * radius * sqrt(randf()) * 0.9)
		clods.fling(p + Vector3(0.0, 0.2, 0.0), out * randf_range(1.0, 8.0) + Vector3(0.0, randf_range(5.0, 15.0) * force, 0.0),
			STONE if i % 3 else PAVING, Treant._chunk(randf_range(0.14, 0.46) * sqrt(force)), randf_range(1.8, 3.0), p.y)
	motes.lamp(at + Vector3(0.0, 1.8, 0.0), args.get("color", GLOW), 7.0 * force, radius * 3.0, 0.45)
	return heave


## Cracks of warm light running out over the ground. args: position, radius, grow, hold.
static func _cracks(parent: Node3D, args: Dictionary) -> Node:
	var cracks := Treant.Cracks.new()
	parent.add_child(cracks)
	var all := args.duplicate()
	all["color"] = args.get("color", GLOW)
	cracks.setup(all)
	return cracks


## A bell's voice as rings in the air. args: position, radius.
static func _bell_ring(parent: Node3D, args: Dictionary) -> Node:
	var at: Vector3 = args.get("position", Vector3.ZERO)
	var radius := float(args.get("radius", 10.0))
	var root := Node3D.new()
	parent.add_child(root)
	for i in 3:
		var ring := Ring.new()
		# (the loading's warm-up draws them all at once)
		ring.setup(at + Vector3(0.0, 1.0, 0.0), 1.0, radius * (1.0 - 0.14 * i), 0.8,
			0.0 if args.has("warmup") else 0.16 * i)
		root.add_child(ring)
	var motes := FxMotes.of(parent)
	motes.lamp(at + Vector3(0.0, 1.5, 0.0), args.get("color", GLOW), 4.0, radius, 0.4)
	return root


## A column of dust thrown up from one place. args: position, radius, height.
static func _column(parent: Node3D, args: Dictionary) -> Node:
	var motes := FxMotes.of(parent)
	var at: Vector3 = args.get("position", Vector3.ZERO)
	var radius := float(args.get("radius", 1.5))
	var height := float(args.get("height", 8.0))
	for i in FxMotes.some(14.0, at):
		var from := at + Vector3(randf_range(-radius, radius), randf_range(0.0, 1.0), randf_range(-radius, radius))
		motes.puff(from, Vector3(randf_range(-0.8, 0.8), height * randf_range(0.5, 1.4), randf_range(-0.8, 0.8)),
			DUST if i % 2 else PALE_DUST, randf_range(1.8, 3.0), 1.2, randf_range(3.0, 5.0), 1.7, 0.2)
	return null


# --- The solids it raises -----------------------------------------------------------------------------------------------

## Hook "solid.draw": a slab of paving stood on end, coming up out of the ground.
static func _draw_slab(ctx: Dictionary) -> void:
	var solid: Dictionary = ctx.solid
	if solid.get("data", {}).get("guardian", "") != "slab":
		return
	ctx.cancel = true
	var node: Node3D = ctx.node
	var size: Vector3 = solid.size
	var rising := Node3D.new()
	node.add_child(rising)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(solid.id) * 131 + 7
	# three courses of broken paving, the whole as large as the box that stops the beams
	for j in 3:
		var stone := MeshInstance3D.new()
		stone.mesh = _slab()
		var h := size.y / 3.0
		stone.basis = Basis.from_euler(Vector3(rng.randf_range(-0.05, 0.05), rng.randf_range(-0.07, 0.07),
			rng.randf_range(-0.05, 0.05))).scaled_local(Vector3(size.x * rng.randf_range(0.94, 1.04), h * 1.18,
			size.z * rng.randf_range(0.95, 1.15)))
		stone.position = Vector3(rng.randf_range(-0.14, 0.14), -size.y * 0.5 + h * (j + 0.5), 0.0)
		stone.material_override = Palette.toon(Color(0.13, 0.12, 0.11) * (1.0 - 0.08 * j), true)
		rising.add_child(stone)
	rising.position.y = -size.y - 0.4
	var tween := rising.create_tween()
	tween.tween_property(rising, "position:y", 0.0, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var world: World = ctx.world
	if world.fx_root():
		var foot := (solid.center as Vector3) - Vector3(0.0, size.y * 0.5, 0.0)
		_play(world, "guardian_dust", {"position": foot, "radius": size.x * 0.5, "height": 4.0})
		var motes := FxMotes.of(world.fx_root())
		var clods: Variant = Treant.Clods.of(world.fx_root())
		for i in FxMotes.some(18.0, foot):
			var off := Vector3(randf_range(-2.4, 2.4), 0.2, randf_range(-1.4, 1.4))
			clods.fling(foot + off, Vector3(off.x, randf_range(4.0, 9.0), off.z), STONE, Treant._chunk(randf_range(0.14, 0.34)),
				1.8, foot.y)
		motes.lamp(foot + Vector3(0.0, 1.0, 0.0), GLOW, 3.0, 7.0, 0.5)
		GroundMarks.press(foot, 3.5)


# --- What the attacks call ----------------------------------------------------------------------------------------------

## The build-up of a blow: the ground shivers and dust lifts round it, the furnace glows.
static func gather(world: World, data: Dictionary, node: Node3D) -> void:
	var build := Gather.new()
	build.world = world
	build.data = data
	node.add_child(build)
	_knell(world, data, node)


## Its bells ring by themselves before a blow, once as it begins and once as it is about to fall: the sound to fear.
static func _knell(world: World, data: Dictionary, node: Node3D) -> void:
	var bell := _part(_caster(world, data), BELLS[0])
	Sfx.play_at("guardian_bell", bell, -2.0)
	_play(world, "guardian_ring", {"position": bell, "radius": 14.0})
	var later := Treant.Later.new()
	node.add_child(later)
	later.after(maxf(float(data.windup) - 0.5, 0.3), func() -> void:
		var high := _part(_caster(world, data), BELLS[1])
		Sfx.play_at("guardian_bell", high, 2.0)
		_play(world, "guardian_ring", {"position": high, "radius": 20.0}))


## The arrival, over the windup: the square trembles and cracks with warm light, the paving heaves, its towers come up,
## and dust stands round them.
static func emerge(world: World, data: Dictionary, node: Node3D) -> void:
	var at: Vector3 = data.points[0]
	var windup: float = data.windup
	var size: float = _caster(world, data)[2]
	var coming := Coming.new()
	coming.world = world
	coming.data = data
	node.add_child(coming)
	_play(world, "guardian_cracks", {"position": at, "radius": 16.0 * size, "grow": windup * 0.6, "hold": 6.0})
	Sfx.play_at("guardian_bell", at, 0.0)
	Sfx.play("guardian_bell", -8.0)
	var dim := Treant.Dim.new()
	dim.seconds = windup + 1.0
	world.fx_root().add_child(dim)
	var later := _later(world)
	# [share of the windup, what]: as the arrival clip has it (towers, the hump, the fists, the leap)
	later.after(windup * 0.2, func() -> void:
		_play(world, "guardian_eruption", {"position": at, "radius": 4.0 * size, "force": 0.7})
		Sfx.play_at("guardian_bell", at, 2.0)
		Sfx.play_at("guardian_burst", at)
		_shake(world, at, 0.7, FELT))
	later.after(windup * 0.4, func() -> void:
		_play(world, "guardian_eruption", {"position": at, "radius": 7.5 * size, "force": 0.8})
		Sfx.play_at("guardian_burst", at, 1.0)
		Sfx.play_at("guardian_bell", at, 1.0)
		_shake(world, at, 0.85, FELT))
	later.after(windup * 0.62, func() -> void:
		var caster := _caster(world, data)
		for side: float in [-1.0, 1.0]:
			var p := _floor(world, _part(caster, Vector3(side * 3.6, 0.0, -2.4) * SCALE))
			_play(world, "guardian_eruption", {"position": p, "radius": 2.8 * size, "force": 1.0})
			_play(world, "guardian_dust", {"position": p, "radius": 1.6 * size, "height": 11.0 * size})
			_scorch(world, p, 5.0 * size)
		Sfx.play_at("guardian_burst", at, 2.0)
		_shake(world, at, 1.0, FELT))
	later.after(windup * 0.85, func() -> void:
		_play(world, "guardian_eruption", {"position": at, "radius": 6.0 * size, "force": 1.3})
		Sfx.play_at("guardian_roar", at + Vector3(0.0, 8.0, 0.0), 1.0)
		Sfx.play("guardian_roar", -7.0)
		Rumble.play("roar")
		_shake(world, at, 1.0, FELT))


## The strike of its arrival: it comes down on its fists and the square breaks under it.
static func arrival(world: World, data: Dictionary) -> void:
	var at: Vector3 = data.points[0]
	var radius: float = data.radius
	_play(world, "guardian_eruption", {"position": at, "radius": radius, "force": 1.35})
	_play(world, "guardian_cracks", {"position": at, "radius": radius + 8.0, "grow": 0.35, "hold": 3.0})
	Treant._play(world, "treant_roar", {"position": at, "radius": 42.0, "color": GLOW})
	for i in 10:
		var a := TAU * i / 10.0
		_scorch(world, at + _way(a) * radius * 0.7, radius * 0.5)
	Sfx.play_at("guardian_slam", at, 3.0)
	Sfx.play_at("guardian_bell", at, 3.0)
	_shake(world, at, 1.0, FELT)
	var later := _later(world)
	later.after(0.75, func() -> void: _snapped(world, data))


## It tears its chains out as it rears: links fly and the bells ring out.
static func _snapped(world: World, data: Dictionary) -> void:
	var caster := _caster(world, data)
	var at: Vector3 = caster[0]
	_play(world, "guardian_ring", {"position": at + Vector3(0.0, 8.0, 0.0) * float(caster[2]), "radius": 36.0})
	var clods: Variant = Treant.Clods.of(world.fx_root())
	var motes := FxMotes.of(world.fx_root())
	for i in FxMotes.some(70.0, at):
		var a := randf() * TAU
		var out := Vector3(sin(a), 0.0, cos(a))
		var from := at + (out * randf_range(3.0, 6.0) + Vector3(0.0, randf_range(0.5, 6.0), 0.0)) * float(caster[2])
		clods.fling(from, out * randf_range(5.0, 16.0) + Vector3(0.0, randf_range(3.0, 11.0), 0.0), IRON,
			Vector3(0.18, 0.14, randf_range(0.5, 0.9)), 2.4, at.y)
		motes.spark(from, out * randf_range(6.0, 18.0) + Vector3(0.0, randf_range(1.0, 8.0), 0.0), EMBER, 0.7, 0.07, 0.1)
	Sfx.play_at("guardian_snap", at + Vector3(0.0, 8.0, 0.0), 2.0)
	Sfx.play_at("guardian_roar", at + Vector3(0.0, 8.0, 0.0), 1.0)
	_shake(world, at, 1.0, FELT)


## The chain sweeps the arc: stones and dust along it, and the gouge it leaves.
static func lash(world: World, data: Dictionary) -> void:
	var at: Vector3 = data.points[0]
	var yaw: float = data.yaw
	var half := deg_to_rad(float(data.angle))
	var reach: float = data.reach
	var later := _later(world)
	for i in 9:
		var k := i / 8.0
		later.after(0.025 * i, func() -> void:
			var a := yaw + lerpf(half, -half, k)
			var motes := FxMotes.of(world.fx_root())
			var clods: Variant = Treant.Clods.of(world.fx_root())
			for r: float in [0.45, 0.68, 0.9]:
				var p := _floor(world, at + _way(a) * reach * r)
				motes.puff(p + Vector3(0.0, 0.6, 0.0), _way(a - PI / 2.0) * 5.0 + Vector3(0.0, 1.5, 0.0), DUST, 1.4, 1.0, 3.2,
					2.4, 0.3)
				clods.fling(p + Vector3(0.0, 0.3, 0.0), _way(a - PI / 2.0) * randf_range(3.0, 8.0)
					+ Vector3(0.0, randf_range(3.0, 7.0), 0.0), STONE if r > 0.5 else PAVING,
					Treant._chunk(randf_range(0.14, 0.3)), 1.6, p.y)
				GroundMarks.press(p, 1.7)
			var mark := _floor(world, at + _way(a) * reach * 0.82)
			world.leave_mark("crater", mark, Vector2(1.2, 4.2), a + PI / 2.0)
			motes.spark(mark + Vector3(0.0, 0.5, 0.0), Vector3(randf_range(-3.0, 3.0), randf_range(2.0, 5.0),
				randf_range(-3.0, 3.0)), EMBER, 0.6, 0.05, 0.08))
	_shake(world, at + _way(yaw) * reach * 0.6, 0.9, 26.0)


## Where it comes down after a leap.
static func landing(world: World, data: Dictionary) -> void:
	var at: Vector3 = data.points[0]
	var radius: float = data.radius
	_play(world, "guardian_eruption", {"position": at, "radius": radius, "force": 1.4})
	_play(world, "guardian_cracks", {"position": at, "radius": radius + 6.0, "grow": 0.2, "hold": 2.5})
	Treant._play(world, "treant_roar", {"position": at, "radius": 24.0, "color": GLOW})
	for i in 7:
		var a := TAU * i / 7.0 + randf() * 0.5
		_scorch(world, at + _way(a) * radius * 0.6, radius * 0.7)
	Sfx.play_at("guardian_bell", at, 1.0)
	_shake(world, at, 1.0, 60.0)


## The bells before it calls: rings go out from the towers.
static func tolling(world: World, data: Dictionary, _node: Node3D) -> void:
	var later := _later(world)
	for i in 3:
		later.after(0.15 + 0.56 * i, func() -> void:
			var caster := _caster(world, data)
			var bell := _part(caster, BELLS[i % 2])
			Sfx.play_at("guardian_bell", bell)
			_play(world, "guardian_ring", {"position": bell, "radius": 22.0 + 4.0 * i}))


## What answers comes out of the ground in bursts of dust.
static func tolled(world: World, data: Dictionary) -> void:
	for s: Array in data.get("summon", []):
		var p: Vector3 = s[1]
		_play(world, "guardian_eruption", {"position": p, "radius": 1.6, "force": 0.5})
		_play(world, "guardian_cracks", {"position": p, "radius": 2.2, "grow": 0.15, "hold": 0.8})


## Chains flung across the square: the paving breaks along every line they fall on.
static func flung(world: World, data: Dictionary) -> void:
	var clods: Variant = Treant.Clods.of(world.fx_root())
	var motes := FxMotes.of(world.fx_root())
	for line: Array in _lines(data):
		var a: Vector3 = line[0]
		var b: Vector3 = line[1]
		var count := maxi(int(a.distance_to(b) / 2.2), 1)
		for i in count + 1:
			var p := _floor(world, a.lerp(b, float(i) / count))
			motes.puff(p + Vector3(0.0, 0.5, 0.0), Vector3(randf_range(-2.0, 2.0), randf_range(1.0, 4.0),
				randf_range(-2.0, 2.0)), DUST if i % 2 else PALE_DUST, randf_range(1.0, 2.0), 0.8, 2.8, 2.0, 0.4)
			clods.fling(p + Vector3(0.0, 0.2, 0.0), Vector3(randf_range(-3.0, 3.0), randf_range(3.0, 8.0),
				randf_range(-3.0, 3.0)), PAVING, Treant._chunk(randf_range(0.14, 0.34)), 1.6, p.y)
			motes.spark(p + Vector3(0.0, 0.4, 0.0), Vector3(randf_range(-4.0, 4.0), randf_range(2.0, 6.0),
				randf_range(-4.0, 4.0)), EMBER, 0.5, 0.06, 0.08)
			if i % 2 == 0:
				GroundMarks.press(p, 1.6)
		var along := b - a
		world.leave_mark("crater", _floor(world, a.lerp(b, 0.5)), Vector2(1.6, along.length()), atan2(along.x, along.z))
		_play(world, "guardian_cracks", {"position": _floor(world, a.lerp(b, 0.5)), "radius": 3.5, "grow": 0.1,
			"hold": 1.2})
		Sfx.play_at("guardian_chain", a.lerp(b, 0.5), 2.0)
	_shake(world, data.points[0], 0.8, 60.0)


## The chains lying: heavy links from stake to stake, there for as long as they trip.
static func strung(world: World, data: Dictionary, node: Node3D) -> void:
	var lying := Strung.new()
	lying.world = world
	lying.lines = _lines(data)
	node.add_child(lying)


## [start, end] in the world of every chain of a telegraph (values.lines, in its own frame).
static func _lines(data: Dictionary) -> Array:
	var turn := Basis(Vector3.UP, float(data.yaw))
	var from: Vector3 = data.points[0]
	return (data.values.get("lines", []) as Array).map(func(line: Array) -> Array:
		return line.map(func(end: Vector2) -> Vector3: return from + turn * Vector3(end.x, 0.0, -end.y)))


## The furnace torn open: light drawn into its chest, a first tongue of fire where the wall will start, then the wall,
## once round the square, stopped near the ground by the slabs.
static func heat(world: World, data: Dictionary, node: Node3D) -> void:
	var glow := Glow.new()
	glow.world = world
	glow.data = data
	glow.parts = [FURNACE]
	node.add_child(glow)
	var wall := Wall.new()
	wall.world = world
	wall.data = data
	node.add_child(wall)
	_knell(world, data, node)


## The wave of its blows: the paving jumps up in a ring that runs out.
static func paving(world: World, _data: Dictionary) -> GroundWave:
	var out := Paving.new()
	out.world = world
	return out


## Its death (EnemyDef.death_view): the fire goes out, the bells ring as the towers go, and the square takes it back. The
## body itself is drawn as usual (false), as its death clip has it.
static func dies(world: World, death: Dictionary) -> bool:
	var at: Vector3 = death.position
	var yaw: float = death.yaw
	var size := float(death.get("scale", Dials.of("enemy_size")))
	var caster := [at, yaw, size]
	var later := _later(world)
	Sfx.play_at("guardian_death", at + Vector3(0.0, 6.0, 0.0), 2.0)
	Sfx.play("guardian_death", -6.0)
	_shake(world, at, 0.8, FELT)
	Treant._play(world, "treant_roar", {"position": at, "radius": 34.0, "color": GLOW})
	# the fire leaves it
	for i in 14:
		later.after(0.2 + 0.14 * i, func() -> void:
			var motes := FxMotes.of(world.fx_root())
			var heart := _part(caster, FURNACE + Vector3(0.0, 1.0, 1.0))
			for k in FxMotes.some(16.0, heart):
				motes.spark(heart + Vector3(randf_range(-2.0, 2.0), randf_range(-1.0, 3.0), randf_range(-1.0, 2.0)),
					Vector3(randf_range(-2.0, 2.0), randf_range(3.0, 11.0), randf_range(-2.0, 2.0)), EMBER,
					randf_range(0.8, 1.8), 0.08, 0.1, -1.0)
			motes.puff(heart, Vector3(randf_range(-1.0, 1.0), randf_range(2.0, 5.0), randf_range(-1.0, 1.0)), SMOKE, 2.6, 1.0,
				4.5, 1.2, 0.8))
	# knees, the whole weight, the towers, the last
	for part: Array in [[3.15, Vector3(0.0, 0.0, -1.0), 6.0, 0.8], [3.9, Vector3(0.0, 0.0, 0.5), 9.0, 1.3],
			[4.95, Vector3(-4.5, 0.0, 1.0), 4.0, 1.0], [5.1, Vector3(5.0, 0.0, 0.5), 3.5, 0.9]]:
		later.after(part[0], func() -> void:
			var p := _floor(world, _part(caster, part[1]))
			_play(world, "guardian_eruption", {"position": p, "radius": part[2] * size, "force": part[3]})
			_play(world, "guardian_dust", {"position": p, "radius": part[2] * 0.6 * size, "height": 9.0 * size})
			_scorch(world, p, part[2] * 1.4 * size)
			Sfx.play_at("guardian_slam", p, 2.0)
			_shake(world, p, 1.0, FELT))
	var rings: Array = [1.4, 2.6, 4.4, 5.6]
	for i in rings.size():
		later.after(rings[i], func() -> void:
			var bell := _part(caster, BELLS[i / 2])
			Sfx.play_at("guardian_bell", bell, 1.0)
			_play(world, "guardian_ring", {"position": bell, "radius": 30.0}))
	return false


# --- While it fights ----------------------------------------------------------------------------------------------------

static func _boss_changed(ctx: Dictionary) -> void:
	var world: World = ctx.world
	if world == null or world.fx_root() == null:
		return
	var fight := int(ctx.get("fight", 0))
	var aura := world.fx_root().get_node_or_null("GuardianAura%d" % fight)
	if ctx.stage != "fight" or ctx.def_id != "guardian":
		if aura:
			aura.queue_free()
		return
	if aura == null or aura.is_queued_for_deletion():
		var made := Aura.new()
		made.name = "GuardianAura%d" % fight
		made.fight = fight
		made.world = world
		world.fx_root().add_child(made)


## Its footfalls break the paving; its chimneys smoke, the thicker the more it is worn down.
class Aura extends Node3D:
	const STRIDE := 2.9
	var world: World
	var fight := 0
	var _last := Vector3.INF
	var _gone := 0.0
	var _side := 1.0
	var _smoke := 0.0

	func _process(delta: float) -> void:
		if world.paused:
			return
		var c := world.drawn_enemy(int(world.boss_state(fight).get("slot", -1)))
		if c.is_empty():
			return
		var caster: Array = [c.position, float(c.yaw), float(c.size)]
		var at: Vector3 = c.position
		if _last != Vector3.INF:
			_gone += Vector2(at.x - _last.x, at.z - _last.z).length()
		_last = at
		if _gone >= STRIDE * float(c.size):
			_gone = 0.0
			_side = -_side
			_footfall(Me._part(caster, Vector3(3.8 * _side, 0.0, -2.6) * Me.SCALE))
		var motes := FxMotes.of(world.fx_root())
		_smoke += delta * lerpf(9.0, 1.5, clampf(float(c.health), 0.0, 1.0))
		while _smoke >= 1.0:
			_smoke -= 1.0
			var from: Vector3 = Me._part(caster, Me.CHIMNEYS[randi() % 2])
			motes.puff(from, Vector3(randf_range(-0.4, 0.4), randf_range(1.6, 3.4), randf_range(-0.4, 0.4)), Me.SMOKE,
				randf_range(2.0, 3.4), 0.6 * float(c.size), randf_range(2.2, 3.6) * float(c.size), 1.0, 0.5)

	func _footfall(at: Vector3) -> void:
		var p: Vector3 = Me._floor(world, at)
		var motes := FxMotes.of(world.fx_root())
		for i in FxMotes.some(10.0, p):
			var a := TAU * i / 10.0 + randf()
			var out := Vector3(sin(a), 0.0, cos(a))
			motes.puff(p + out * 0.8 + Vector3(0.0, 0.2, 0.0), out * randf_range(1.8, 4.0) + Vector3(0.0, 0.4, 0.0), Me.DUST,
				randf_range(0.8, 1.3), 0.6, randf_range(1.6, 2.6), 3.0, 0.15)
		var clods: Variant = Treant.Clods.of(world.fx_root())
		for i in FxMotes.some(8.0, p):
			clods.fling(p + Vector3(0.0, 0.15, 0.0), Vector3(randf_range(-3.0, 3.0), randf_range(2.0, 5.5),
				randf_range(-3.0, 3.0)), Me.PAVING, Treant._chunk(randf_range(0.1, 0.24)), 1.4, p.y)
		GroundMarks.press(p, 2.2)
		Sfx.play_at("guardian_slam", p, -9.0)
		Me._shake(world, p, 0.6, 34.0)


## Before a blow: the paving shivers round it, pebbles hop, the light in it rises.
class Gather extends Node3D:
	var world: World
	var data: Dictionary
	var strength := 1.0
	var _light := OmniLight3D.new()
	var _time := 0.0
	var _owed := 0.0

	func _ready() -> void:
		_light.light_color = Me.GLOW
		_light.light_energy = 0.0
		_light.omni_range = 16.0
		add_child(_light)

	func _process(delta: float) -> void:
		if world.paused:
			return
		_time += delta
		var k := clampf(_time / maxf(float(data.windup), 0.01), 0.0, 1.0)
		var caster: Array = Me._caster(world, data)
		var at: Vector3 = caster[0]
		_light.global_position = Me._part(caster, Me.FURNACE)
		_light.omni_range = 16.0 * float(caster[2])
		var struck := _time >= float(data.windup)
		_light.light_energy = (0.0 if struck else 4.0 * k * k * strength) * Access.flash()
		if struck:
			return
		_owed += delta * (8.0 + 40.0 * k * k) * strength
		var clods: Variant = Treant.Clods.of(world.fx_root())
		var motes := FxMotes.of(world.fx_root())
		while _owed >= 1.0:
			_owed -= 1.0
			var a := randf() * TAU
			var p: Vector3 = Me._floor(world, at + Vector3(sin(a), 0.0, cos(a)) * randf_range(3.0, 9.0) * float(caster[2]))
			if randf() < 0.5:
				clods.fling(p, Vector3(0.0, randf_range(1.5, 3.5 + 3.0 * k), 0.0), Me.STONE,
					Treant._chunk(randf_range(0.07, 0.16)), 1.0, p.y)
			else:
				motes.spark(p, Vector3(0.0, randf_range(1.0, 4.0), 0.0), Me.EMBER, randf_range(0.4, 0.9), 0.05, 0.06, -1.0)
		Me._shake(world, at, 0.15 + 0.3 * k * strength, 30.0)


## The arrival's trembling ground, with dust standing up all round it.
class Coming extends Node3D:
	var world: World
	var data: Dictionary
	var _time := 0.0
	var _owed := 0.0
	var _pressed := 0.0
	var _size := 1.0
	var _light := OmniLight3D.new()

	func _ready() -> void:
		_size = Me._caster(world, data)[2]
		_light.light_color = Me.GLOW
		_light.light_energy = 0.0
		_light.omni_range = 24.0 * _size
		add_child(_light)
		_light.global_position = (data.points[0] as Vector3) + Vector3(0.0, 3.0, 0.0) * _size

	func _process(delta: float) -> void:
		if world.paused:
			return
		_time += delta
		var at: Vector3 = data.points[0]
		var k := clampf(_time / maxf(float(data.windup), 0.01), 0.0, 1.0)
		if _time >= float(data.windup):
			_light.light_energy = 0.0
			return
		_light.light_energy = 7.0 * k * (0.8 + 0.2 * sin(_time * 23.0)) * Access.flash()
		_pressed -= delta
		if _pressed <= 0.0:
			_pressed = 0.7
			GroundMarks.press(at, 13.0 * _size)
		var motes := FxMotes.of(world.fx_root())
		var clods: Variant = Treant.Clods.of(world.fx_root())
		_owed += delta * (20.0 + 70.0 * k)
		while _owed >= 1.0:
			_owed -= 1.0
			var a := randf() * TAU
			var out := Vector3(sin(a), 0.0, cos(a))
			var p: Vector3 = Me._floor(world, at + out * randf_range(1.0, 5.0 + 10.0 * k) * _size)
			if randf() < 0.55:
				clods.fling(p, out * randf_range(0.2, 2.0) + Vector3(0.0, randf_range(2.0, 4.0 + 8.0 * k), 0.0),
					Me.STONE if randf() < 0.5 else Me.PAVING, Treant._chunk(randf_range(0.08, 0.3)), 1.6, p.y)
			else:
				motes.puff(p + Vector3(0.0, 0.3, 0.0), Vector3(0.0, randf_range(0.6, 3.0 + 4.0 * k), 0.0), Me.DUST,
					randf_range(1.2, 2.4), 0.8, randf_range(2.0, 4.0), 1.6, 0.2)
		Me._shake(world, at, 0.3 + 0.5 * k, Me.FELT)


## Light drawn into the parts its fire will come from.
class Glow extends Node3D:
	var world: World
	var data: Dictionary
	var parts: Array = []
	var _lights: Array = []
	var _time := 0.0
	var _owed := 0.0

	func _ready() -> void:
		for i in parts.size():
			var light := OmniLight3D.new()
			light.light_color = Me.EMBER
			light.omni_range = 14.0
			light.light_energy = 0.0
			add_child(light)
			_lights.append(light)

	func _process(delta: float) -> void:
		if world.paused:
			return
		_time += delta
		var k := clampf(_time / maxf(float(data.windup), 0.01), 0.0, 1.0)
		var caster: Array = Me._caster(world, data)
		var motes := FxMotes.of(world.fx_root())
		_owed += delta * 46.0 * k
		var burning := _time > float(data.windup)
		for i in parts.size():
			var light: OmniLight3D = _lights[i]
			light.global_position = Me._part(caster, parts[i])
			light.omni_range = 14.0 * float(caster[2])
			light.light_energy = (4.0 if burning else 6.0 * k * k) * Access.flash()
		while _owed >= 1.0:
			_owed -= 1.0
			var at: Vector3 = Me._part(caster, parts[randi() % parts.size()])
			var from := at + Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)).normalized() \
				* randf_range(2.5, 5.0) * float(caster[2])
			motes.spark(from, (at - from) * 2.4, Me.EMBER, 0.4, 0.07, 0.08, 0.0, 0.0)


## Slabs of paving that rise out of the ground on a slant, stand and sink back.
class Heave extends MultiMeshInstance3D:
	const ROOM := 256
	var _slabs: Array = []  # [index, transform, height, born, rise, hold, sink]
	var _time := 0.0

	func _init() -> void:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = Me._slab()
		mm.instance_count = ROOM
		mm.visible_instance_count = 0
		multimesh = mm
		# the colour of each stone is its instance colour, times the shade of each face
		material_override = Palette.toon(Color.WHITE, true)

	## A slab `size` big at `at`, facing `yaw`, tipped `tilt` radians away from the middle (`out`).
	func add(at: Vector3, yaw: float, size: Vector3, out: Vector3, tilt: float, wait: float, rise: float, hold: float,
			sink: float) -> void:
		var i := _slabs.size()
		if i >= ROOM:
			return
		var axis := Vector3.UP.cross(out)
		var basis := Basis(Vector3.UP, yaw).scaled_local(size)
		if axis.length_squared() > 0.0001:
			basis = Basis(axis.normalized(), tilt) * basis
		var height := size.y + maxf(size.x, size.z) * 0.5 * sin(absf(tilt))
		_slabs.append([i, Transform3D(basis, at + Vector3(0.0, height * 0.4, 0.0)), height + 0.3, _time + wait, rise, hold,
			sink])
		multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), at))
		var shade := randf_range(0.8, 1.1)
		multimesh.set_instance_color(i, Color(0.095 * shade, 0.088 * shade, 0.082 * shade))
		multimesh.visible_instance_count = i + 1
		var box := AABB(at - Vector3.ONE * 6.0, Vector3.ONE * 12.0)
		custom_aabb = box if i == 0 else custom_aabb.merge(box)

	func _process(delta: float) -> void:
		_time += delta
		var live := false
		for s: Array in _slabs:
			var age: float = _time - s[3]
			var up := 0.0
			if age >= 0.0:
				if age < s[4]:
					up = age / s[4]
					up = 1.0 - (1.0 - up) * (1.0 - up)
				elif age < s[4] + s[5]:
					up = 1.0
				else:
					up = 1.0 - (age - s[4] - s[5]) / s[6]
			if age < s[4] + s[5] + s[6]:
				live = true
			var at: Transform3D = s[1]
			if up <= 0.0:
				multimesh.set_instance_transform(s[0], Transform3D(Basis.from_scale(Vector3.ZERO), at.origin))
			else:
				multimesh.set_instance_transform(s[0], Transform3D(at.basis, at.origin
					- Vector3(0.0, float(s[2]) * (1.0 - up), 0.0)))
		if not live and not _slabs.is_empty():
			queue_free()


## The chains as they lie: they come down the last metre, and go with the telegraph.
class Strung extends Node3D:
	const EVERY := 0.72
	var world: World
	var lines: Array = []
	var _fall := 0.0

	func _ready() -> void:
		var places: Array[Transform3D] = []
		var iron := Palette.toon(Me.IRON)
		for line: Array in lines:
			var a: Vector3 = line[0]
			var b: Vector3 = line[1]
			var along := b - a
			var turn := Basis(Vector3.UP, atan2(along.x, along.z))
			var count := maxi(int(along.length() / EVERY), 1)
			for i in count + 1:
				var p: Vector3 = Me._floor(world, a.lerp(b, float(i) / count))
				# one link lies flat, the next stands on its edge through it
				var tipped := Basis(Vector3.BACK, 0.0 if i % 2 == 0 else PI * 0.42)
				places.append(Transform3D(turn * tipped * Basis.from_scale(Vector3(0.82, 1.0, 1.35)),
					p + Vector3(0.0, 0.26 if i % 2 == 0 else 0.4, 0.0)))
			for end: Vector3 in [a, b]:
				var stake := MeshInstance3D.new()
				stake.mesh = Me._slab()
				stake.material_override = iron
				stake.basis = Basis(Vector3.UP, atan2(along.x, along.z)).scaled_local(Vector3(0.5, 1.7, 0.5))
				stake.position = Me._floor(world, end) + Vector3(0.0, 0.7, 0.0)
				add_child(stake)
		var links := MultiMeshInstance3D.new()
		links.multimesh = MultiMesh.new()
		links.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		links.multimesh.mesh = Me._link()
		links.multimesh.instance_count = places.size()
		for i in places.size():
			links.multimesh.set_instance_transform(i, places[i])
		links.material_override = iron
		add_child(links)
		position.y = 1.4

	func _process(delta: float) -> void:
		if world.paused:
			return
		_fall += delta * 30.0
		position.y = maxf(position.y - _fall * delta, 0.0)


## The wall of fire out of the furnace. It turns as the server turns it (values.start, values.spin), and near the ground
## ends where a slab stops it (the telegraph's cover).
class Wall extends Node3D:
	const PIECE := 8.0
	var world: World
	var data: Dictionary
	var _time := 0.0
	var _owed := 0.0
	var _struck := false
	var _pieces: Array[MeshInstance3D] = []
	var _lights: Array[OmniLight3D] = []
	var _used := 0

	func _ready() -> void:
		# A player who joins in the middle of it gets it with no windup and what is left.
		if float(data.windup) <= 0.0:
			_time = float(data.values.get("age", 0.0))
			_struck = true
		var quad := QuadMesh.new()
		var look := Me._material("wall")
		look.set_shader_parameter("light", Me.EMBER)
		for i in (Me.CURTAINS * 2) * ceili(float(data.length) / PIECE):
			var piece := MeshInstance3D.new()
			piece.mesh = quad
			piece.material_override = look
			piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			piece.visible = false
			add_child(piece)
			_pieces.append(piece)
		for i in 2:
			var light := OmniLight3D.new()
			light.light_color = Me.EMBER
			light.omni_range = 18.0
			light.light_energy = 0.0
			add_child(light)
			_lights.append(light)

	func _process(delta: float) -> void:
		if world.paused:
			return
		_time += delta
		var on := _time - float(data.windup)
		for i in _used:
			_pieces[i].visible = false
		_used = 0
		var origin: Vector3 = data.points[0]
		var spin: float = data.values.spin
		var turned: float = float(data.values.start) + spin * maxf(on, 0.0)
		for light in _lights:
			light.light_energy = 0.0
		if on < 0.0:
			# A first tongue of it, leaning the way it will go.
			var near := clampf(on + 1.2, 0.0, 1.2) / 1.2
			if near > 0.0:
				_curtain(origin, turned + signf(spin) * 0.16 * near, 0.3 * near)
			return
		var last: float = float(data.active) if not _struck else float(data.values.get("age", 0.0)) + float(data.active)
		if on > last:
			return
		if not _struck:
			_struck = true
			Sfx.play_at("guardian_roar", origin + Vector3(0.0, 10.0, 0.0), 1.0)
			Rumble.play("roar")
			Me._shake(world, origin, 1.0, Me.FELT)
		var gone := absf(spin) * on
		for k in Me.CURTAINS:
			if k * Me.TRAIL > gone:
				break
			_curtain(origin, turned - signf(spin) * k * Me.TRAIL, 0.85 * (1.0 - float(k) / Me.CURTAINS))
		var dir := Vector2(-sin(turned), -cos(turned))
		var way := Vector3(dir.x, 0.0, dir.y)
		var length := float(data.length)
		for i in _lights.size():
			_lights[i].global_position = origin + way * length * (0.22 + 0.34 * i) + Vector3(0.0, 2.5, 0.0)
			_lights[i].light_energy = 4.0 * Access.flash()
		var motes := FxMotes.of(world.fx_root())
		_owed += delta * 110.0
		var low := _reach(origin, dir)
		while _owed >= 1.0:
			_owed -= 1.0
			var far := randf_range(5.0, length)
			var p: Vector3 = Me._floor(world, origin + way * far)
			if far <= low or randf() < 0.3:
				motes.puff(p + Vector3(0.0, randf_range(0.3, 4.0) if far <= low else randf_range(2.6, 5.0), 0.0),
					Vector3(randf_range(-1.0, 1.0), randf_range(1.5, 5.0), randf_range(-1.0, 1.0)),
					Color(Me.EMBER, 0.6) if randf() < 0.7 else Me.SMOKE, randf_range(0.8, 1.8), 0.5, 2.6, 1.0, 0.4, 0.8)
			elif low < length and randf() < 0.5:
				motes.spark(origin + way * low + Vector3(0.0, randf_range(0.2, 2.0), 0.0), -way * randf_range(1.0, 6.0)
					+ Vector3(randf_range(-4.0, 4.0), randf_range(1.0, 7.0), randf_range(-4.0, 4.0)), Me.EMBER,
					randf_range(0.3, 0.7), 0.08, 0.1)

	## How far the fire runs along the ground before a slab stops it.
	func _reach(origin: Vector3, dir: Vector2) -> float:
		var reach := float(data.length)
		for box: Array in data.get("cover", []):
			reach = minf(reach, EnemyAttacks.beam_reach([box], origin, dir, float(data.length), (box[0] as Vector3).y))
		return reach

	## One curtain at `yaw`: its low part up to the first slab, its high part all the way, over them.
	func _curtain(origin: Vector3, yaw: float, strength: float) -> void:
		var dir := Vector2(-sin(yaw), -cos(yaw))
		var way := Vector3(dir.x, 0.0, dir.y)
		for layer: Array in [[0.0, Me.WALL_LOW, _reach(origin, dir)], [Me.WALL_LOW, Me.WALL_HIGH, float(data.length)]]:
			var from := 3.0
			while from < float(layer[2]) - 0.1 and _used < _pieces.size():
				var long := minf(PIECE, float(layer[2]) - from)
				var middle := origin + way * (from + long * 0.5)
				var tall: float = layer[1] - layer[0]
				middle.y = world.level.ground_along(origin, middle.x, middle.z) + float(layer[0]) + tall * 0.5
				var piece := _pieces[_used]
				_used += 1
				piece.global_transform = Transform3D(Basis(way * long, Vector3.UP * tall, way.cross(Vector3.UP)), middle)
				piece.set_instance_shader_parameter("strength", strength * (1.0 if layer[0] == 0.0 else 0.6))
				piece.set_instance_shader_parameter("long_way", long)
				piece.visible = true
				from += long


## A band of light in the air that widens from `from` to `to` metres and dies.
class Ring extends MeshInstance3D:
	var _look: ShaderMaterial
	var _from := 1.0
	var _to := 20.0
	var _seconds := 1.0
	var _time := 0.0

	func setup(at: Vector3, from: float, to: float, seconds: float, wait: float) -> void:
		position = at
		_from = from
		_to = to
		_seconds = seconds
		_time = -wait
		mesh = Me._ring()
		_look = Me._material("ring")
		material_override = _look
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		custom_aabb = AABB(Vector3(-1.2, -0.3, -1.2), Vector3(2.4, 0.6, 2.4))
		scale = Vector3(from, from, from)
		visible = wait <= 0.0

	func _process(delta: float) -> void:
		_time += delta
		if _time < 0.0:
			return
		var k := _time / _seconds
		if k >= 1.0:
			queue_free()
			return
		visible = true
		var r := lerpf(_from, _to, 1.0 - (1.0 - k) * (1.0 - k))
		scale = Vector3(r, r * 0.6, r)
		_look.set_shader_parameter("fade", (1.0 - k) * Access.flash())


## A flat ring one metre across, a tenth of it wide.
static func _ring() -> ArrayMesh:
	if _ring_mesh:
		return _ring_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segments := 64
	for i in segments:
		var a := TAU * i / segments
		var b := TAU * (i + 1) / segments
		var corners: Array = [[Vector3(sin(a), 0.0, cos(a)) * 0.88, Vector2(0.0, 0.0)],
			[Vector3(sin(a), 0.0, cos(a)), Vector2(0.0, 1.0)], [Vector3(sin(b), 0.0, cos(b)), Vector2(1.0, 1.0)],
			[Vector3(sin(b), 0.0, cos(b)) * 0.88, Vector2(1.0, 0.0)]]
		for k: int in [0, 1, 2, 0, 2, 3]:
			st.set_uv(corners[k][1])
			st.add_vertex(corners[k][0])
	_ring_mesh = st.commit()
	return _ring_mesh


## The wave of its blows as a running ring of paving stones jumping up, a thin line in the danger colour at its front.
class Paving extends GroundWave:
	const ROW := 1.3
	const APART := 1.5
	var world: World
	## The heap the latest rows went into and how many slabs it has: a full one takes no more.
	var _heave: Node3D
	var _taken := 0
	var _next := -1.0

	func run(seconds: float) -> void:
		var r := EnemyAttacks.wave_radius(_data, seconds)
		var half := float(_data.width) * 0.5
		var tall: float = _data.height if float(_data.height) > 0.0 else 1.0
		_mesh.clear_surfaces()
		_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _look)
		_band(r - half, r + half * 0.7, 0.06, 0.06, 0.0, 0.12)
		_band(r + half * 0.7, r + half, 0.09, 0.09, 0.9, 0.65)
		_end()
		if _next < 0.0:
			_next = maxf(float(_data.from) - half, 1.5)
			Sfx.play_at("guardian_burst", _data.points[0])
		var reach: float = maxf(_data.length, _data.from)
		var motes := FxMotes.of(world.fx_root())
		while _next <= minf(r + half * 0.4, reach):
			var ring := int(TAU * _next / APART)
			var shift := randf() * TAU
			# A heap that has sunk whole is gone by itself (Heave).
			if not is_instance_valid(_heave) or _taken + ring > Me.Heave.ROOM:
				_heave = Me.Heave.new()
				world.fx_root().add_child(_heave)
				_taken = 0
			_taken += ring
			for i in ring:
				var a := shift + TAU * i / ring + randf_range(-0.2, 0.2) / _next
				var out := Vector3(sin(a), 0.0, cos(a))
				var p := _at(out * (_next + randf_range(-0.3, 0.3)), -LIFT)
				if p == Vector3.INF:
					continue
				_heave.call("add", p, a, Vector3(randf_range(0.8, 1.5), randf_range(0.5, 0.95) * tall, randf_range(0.6, 1.1)),
					out, randf_range(0.2, 0.75), 0.0, 0.07, randf_range(0.08, 0.18), 0.22)
				if i % 4 == 0 and randf() < FxMotes.share(p):
					motes.puff(p + Vector3(0.0, 0.5, 0.0), out * 2.5 + Vector3(0.0, randf_range(0.8, 2.6), 0.0), Me.DUST,
						randf_range(0.7, 1.3), 0.5, 2.2, 2.5, 0.2)
			_next += ROW
		Me._shake(world, (_data.points[0] as Vector3), 0.3, r + 12.0)
