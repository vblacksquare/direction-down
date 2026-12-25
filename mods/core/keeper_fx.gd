extends RefCounted
## Client: what the Keeper of the Drowned Harbour (keeper.gd) does to the sea, drawn: water bursting up, the chain of
## its anchor, the swirl of its maelstrom, its rising out of the sea and its going down in it. Looks only, and nothing
## here is the danger colour: the telegraphs alone are.

const FOAM := Color(0.62, 0.74, 0.82)
const IRON := Color(0.14, 0.16, 0.19)
const MIST := Color(0.5, 0.6, 0.68, 0.3)

const WATER := preload("keeper_water.gdshader")
## Seconds a burst of water lasts, more the higher it is thrown.
const SPOUT_TIME := 0.85
const SPOUT_TIME_PER_METRE := 0.05
## Pieces round and up of its outer and its inner sheet.
const SHEETS: Array[Vector2i] = [Vector2i(22, 7), Vector2i(12, 7)]
const DROPS := 16

const SHADERS := {
	"swirl": """shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 foam : source_color;
uniform float fade = 1.0;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) {
		discard;
	}
	float a = atan(p.y, p.x);
	// Four arms winding to the middle, turning and drawing inwards.
	float arm = 0.5 + 0.5 * sin(a * 4.0 + r * 17.0 + TIME * 4.0);
	ALBEDO = foam.rgb;
	ALPHA = smoothstep(0.55, 0.95, arm) * smoothstep(1.0, 0.75, r) * smoothstep(0.05, 0.3, r) * 0.55 * fade;
}
""",
}

static var _shaders: Dictionary = {}
## One of each for all the match: a look that is let go has to be built again at its next use.
static var _drop: SphereMesh
static var _burst: ArrayMesh
static var _link: TorusMesh


static func _material(name: String) -> ShaderMaterial:
	if not _shaders.has(name):
		var shader := Shader.new()
		shader.code = SHADERS[name]
		_shaders[name] = shader
	var m := ShaderMaterial.new()
	m.shader = _shaders[name]
	m.set_shader_parameter("foam", FOAM)
	return m


## The sea or the ground at `at`, whichever is higher.
static func _surface(world: World, at: Vector3) -> Vector3:
	if world.level.tide:
		at.y = maxf(at.y, world.level.tide.height)
	return at


## Water thrown up at `at`, `radius` wide and `height` high, falling back. lean: which way it is thrown besides up,
## metres for each metre of height.
static func spout(world: World, at: Vector3, radius: float, height: float, lean: Vector3 = Vector3.ZERO) -> void:
	var root := world.fx_root()
	at = _surface(world, at)
	var water := _water(radius, height)
	var look := water.material_override as ShaderMaterial
	look.set_shader_parameter("lean", lean)
	root.add_child(water)
	# Clear of the waves, for the froth that lies on them.
	water.position = at + Vector3(0.0, 0.05, 0.0)
	var tween := water.create_tween()
	tween.tween_method(func(v: float) -> void: look.set_shader_parameter("life", v), 0.0, 1.0,
		SPOUT_TIME + SPOUT_TIME_PER_METRE * height)
	tween.tween_callback(water.queue_free)
	_drops(root, at, radius, height, lean)
	_mist(root, at, radius, height)


static func _water(radius: float, height: float) -> MeshInstance3D:
	var look := ShaderMaterial.new()
	look.shader = WATER
	look.set_shader_parameter("radius", radius)
	look.set_shader_parameter("height", height)
	look.set_shader_parameter("seed", randf() * 20.0)
	var water := MeshInstance3D.new()
	water.mesh = _burst_mesh()
	water.material_override = look
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The shader gives the mesh its size.
	var wide := 1.8 * radius + 0.4 * height
	water.custom_aabb = AABB(Vector3(-wide, -0.1, -wide), Vector3(2.0 * wide, height + 0.2, 2.0 * wide))
	return water


## The two sheets and the froth under them, for every burst (keeper_water.gdshader says what is in the UVs).
static func _burst_mesh() -> ArrayMesh:
	if _burst != null:
		return _burst
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var add := func(uv: Vector2, part: int) -> void:
		st.set_uv(uv)
		st.set_uv2(Vector2(part, 0.0))
		st.add_vertex(Vector3(uv.x, 0.0, uv.y))
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		add.call(corner, 2)
	for part in SHEETS.size():
		var pieces := SHEETS[part]
		for i in pieces.x:
			for j in pieces.y:
				for step: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
					add.call(Vector2((i + step.x) / pieces.x, (j + step.y) / pieces.y), part)
	_burst = st.commit()
	return _burst


## A drop drawn out along its flight.
static func _drop_mesh() -> SphereMesh:
	if _drop == null:
		_drop = SphereMesh.new()
		_drop.radius = 0.028
		_drop.height = 0.2
		_drop.radial_segments = 5
		_drop.rings = 3
		var look := StandardMaterial3D.new()
		look.albedo_color = FOAM
		look.roughness = 0.4
		look.emission_enabled = true
		look.emission = FOAM * 0.12
		_drop.material = look
	return _drop


static func _link_mesh() -> TorusMesh:
	if _link == null:
		_link = TorusMesh.new()
		_link.inner_radius = 0.13
		_link.outer_radius = 0.27
		_link.rings = 8
		_link.ring_segments = 5
		var look := StandardMaterial3D.new()
		look.albedo_color = IRON
		look.metallic = 0.7
		look.roughness = 0.45
		_link.material = look
	return _link


## VfxDef of its own, drawn only by the warm-up of a match (args.warmup): one of everything here, so that the sea's
## first bursting up in the fight does not wait for the renderer to build it.
static func warm(parent: Node3D, args: Dictionary) -> Node:
	var root := Node3D.new()
	root.position = args.position
	parent.add_child(root)
	root.add_child(_water(1.0, 1.0))
	var link := MeshInstance3D.new()
	link.mesh = _link_mesh()
	link.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(link)
	var plane := MeshInstance3D.new()
	plane.mesh = PlaneMesh.new()
	plane.material_override = _material("swirl")
	plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(plane)
	_drops(root, Vector3.ZERO, 1.0, 1.0)
	return root


static func _drops(root: Node3D, at: Vector3, radius: float, height: float, lean: Vector3 = Vector3.ZERO) -> void:
	var p := CPUParticles3D.new()
	p.mesh = _drop_mesh()
	p.one_shot = true
	p.emitting = false
	p.explosiveness = 0.9
	p.amount = DROPS
	p.lifetime = 1.1
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = radius * 0.4
	p.direction = (Vector3.UP + lean).normalized()
	p.spread = 30.0
	p.initial_velocity_min = sqrt(height) * 2.4
	p.initial_velocity_max = sqrt(height) * 4.2
	p.gravity = Vector3(0.0, -16.0, 0.0)
	p.particle_flag_align_y = true
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.4
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(p)
	p.position = at
	p.finished.connect(p.queue_free)
	p.emitting = true


## The fine spray that hangs where a high burst was.
static func _mist(root: Node3D, at: Vector3, radius: float, height: float) -> void:
	for i in FxMotes.some(height / 3.0, at):
		var away := Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * radius * randf_range(0.1, 0.5)
		FxMotes.of(root).puff(at + away + Vector3.UP * height * randf_range(0.1, 0.45), away + Vector3.UP * randf_range(1.0, 2.5),
			MIST, randf_range(0.9, 1.5), radius * 0.6, radius * 1.7, 2.0, -0.6, 0.0, 0.08)


## The water round a place thrown up in a ring of spouts.
static func _ring(world: World, at: Vector3, away: float, count: int, height: float) -> void:
	for i in count:
		var a := TAU * (i + randf_range(-0.2, 0.2)) / count
		var out := Vector3(sin(a), 0.0, cos(a))
		spout(world, at + out * away, randf_range(1.3, 1.9), height * randf_range(0.75, 1.3), out * randf_range(0.15, 0.4))


## Strike views (EnemyAttackDef.strike_view): func(world, telegraph).
static func surfacing(world: World, telegraph: Dictionary) -> void:
	var at: Vector3 = telegraph.points[0]
	var size: float = telegraph.size
	spout(world, at, 4.5 * size, 9.0 * size)
	_ring(world, at, 6.0 * size, 9, 4.0 * size)


static func spouts(world: World, telegraph: Dictionary) -> void:
	for at: Vector3 in telegraph.points:
		spout(world, at, 2.2, 5.5)


static func surge(world: World, telegraph: Dictionary) -> void:
	var at: Vector3 = telegraph.points[0]
	var radius := float(telegraph.values.radius)
	for ring: Array in [[0.3, 8], [0.62, 14], [0.95, 22]]:
		for i in int(ring[1]):
			var a := TAU * (i + 0.5 * float(ring[0])) / int(ring[1])
			var p := at + Vector3(sin(a), 0.0, cos(a)) * radius * float(ring[0])
			if not EnemyAttacks.is_safe(telegraph, p):
				spout(world, p, 2.0, 2.6 + 2.0 * float(ring[0]))
	Fx.shockwave(world.fx_root(), _surface(world, at), radius, EffectLoad.shine([at]))


static func maelstrom_break(world: World, telegraph: Dictionary) -> void:
	var at: Vector3 = telegraph.points[0]
	var size: float = telegraph.size
	spout(world, at, 6.0 * size, 11.0 * size)
	_ring(world, at, 5.5 * size, 7, 5.0 * size)


## The anchor's chain down its lanes, drawn tight and let go.
static func dragged(world: World, telegraph: Dictionary) -> void:
	var from: Vector3 = telegraph.points[0]
	var size: float = telegraph.size
	for angle: float in telegraph.values.get("angles", []):
		var ahead := Basis(Vector3.UP, float(telegraph.yaw)) * Vector3(sin(angle), 0.0, -cos(angle))
		var end := from + ahead * float(telegraph.values.length)
		end.y = world.level.height_at(end.x, end.z)
		_chain(world, _surface(world, from) + Vector3(0.0, 2.2, 0.0) * size, _surface(world, end) + Vector3(0.0, 0.3, 0.0), size)
		for k in 5:
			var p := from.lerp(end, (k + 1.0) / 5.5)
			p.y = world.level.height_at(p.x, p.z)
			spout(world, p, 0.9 * size, 1.8 * size)


static func _chain(world: World, from: Vector3, to: Vector3, size: float) -> void:
	var chain := Node3D.new()
	world.fx_root().add_child(chain)
	var link := _link_mesh()
	var way := to - from
	var count := int(way.length() / (0.42 * size))
	var along := way.normalized()
	var basis := Basis.looking_at(along, Vector3.UP)
	for i in count:
		var mi := MeshInstance3D.new()
		mi.mesh = link
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		chain.add_child(mi)
		# Every other link is turned on its side, and the chain sags in the middle.
		var k := float(i) / maxi(count - 1, 1)
		mi.position = from + way * k + Vector3(0.0, -sin(PI * k) * 1.2 * size, 0.0)
		mi.basis = basis * Basis(Vector3.FORWARD, PI * 0.5 * (i % 2))
		mi.basis = (mi.basis * Basis(Vector3.RIGHT, PI * 0.5)).scaled_local(Vector3.ONE * size)
	# It holds for a moment, then the links go one by one.
	var tween := chain.create_tween().set_parallel()
	for mi: MeshInstance3D in chain.get_children():
		tween.tween_property(mi, "scale", Vector3.ZERO, 0.3).set_delay(0.55 + 0.25 * randf())
	tween.chain().tween_callback(chain.queue_free)


## AttackShapeDef.draw of the maelstrom: the water turning, wider than the blow, as far as it carries.
static func swirl(telegraph: Dictionary, node: Node3D) -> void:
	var current: Array = telegraph.get("current", [])
	var reach := float(current[1]) if not current.is_empty() else float(telegraph.radius) * 2.0
	var plane := PlaneMesh.new()
	plane.size = Vector2(reach, reach) * 2.0
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	mi.material_override = _material("swirl")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(mi)
	mi.position = (telegraph.points[0] as Vector3) + Vector3(0.0, 0.09, 0.0)


## EnemyDef.death_view: the sea closes over it, in bursts, as its own death clip lets it down.
static func sinking(world: World, death: Dictionary) -> bool:
	var at: Vector3 = death.position
	var size := float(death.get("scale", Dials.of("enemy_size")))
	for i in 9:
		# The world's own tween: it goes with the match, where a timer of the tree would outlive it.
		var wait := world.create_tween()
		wait.tween_interval(0.35 * i + 0.4)
		wait.tween_callback(func() -> void:
			if world.fx_root() == null:
				return
			var a := TAU * i * 0.382
			spout(world, at + Vector3(sin(a), 0.0, cos(a)) * (1.5 + 0.3 * i) * size, (2.2 + 0.25 * i) * size,
				(3.0 + 0.35 * i) * size))
	return false
