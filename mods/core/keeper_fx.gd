extends RefCounted
## Client: what the Keeper of the Drowned Harbour (keeper.gd) does to the sea, drawn: water bursting up, the chain of
## its anchor, the swirl of its maelstrom, its rising out of the sea and its going down in it. Looks only, and nothing
## here is the danger colour: the telegraphs alone are.

const FOAM := Color(0.62, 0.74, 0.82)
const DEEP := Color(0.2, 0.33, 0.42)
const IRON := Color(0.14, 0.16, 0.19)

const SHADERS := {
	"column": """shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 foam : source_color;
uniform vec4 deep : source_color;
uniform float fade = 1.0;
void fragment() {
	// Streaks running up, thinner towards the top and the edges.
	float streak = 0.5 + 0.5 * sin(UV.x * 31.0 + sin(UV.y * 9.0 - TIME * 17.0) * 1.7);
	float up = 1.0 - UV.y;
	ALBEDO = mix(deep.rgb, foam.rgb, clamp(streak * 0.7 + up * 0.5, 0.0, 1.0));
	ALPHA = clamp((0.35 + 0.55 * streak) * smoothstep(0.0, 0.3, 1.0 - up * 0.9), 0.0, 1.0) * fade;
}
""",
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
static var _link: TorusMesh


static func _material(name: String) -> ShaderMaterial:
	if not _shaders.has(name):
		var shader := Shader.new()
		shader.code = SHADERS[name]
		_shaders[name] = shader
	var m := ShaderMaterial.new()
	m.shader = _shaders[name]
	m.set_shader_parameter("foam", FOAM)
	m.set_shader_parameter("deep", DEEP)
	return m


## The sea or the ground at `at`, whichever is higher.
static func _surface(world: World, at: Vector3) -> Vector3:
	if world.level.tide:
		at.y = maxf(at.y, world.level.tide.height)
	return at


## Water thrown up at `at`, `radius` wide and `height` high, falling back.
static func spout(world: World, at: Vector3, radius: float, height: float) -> void:
	var root := world.fx_root()
	at = _surface(world, at)
	var column := _column(radius)
	var material := column.material_override as ShaderMaterial
	root.add_child(column)
	column.position = at
	column.scale = Vector3(0.6, 0.1, 0.6)
	var tween := column.create_tween().set_parallel()
	tween.tween_property(column, "scale", Vector3(1.0, height, 1.0), 0.16).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUART)
	tween.tween_property(column, "position:y", at.y + height * 0.5, 0.16).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUART)
	tween.chain().tween_property(column, "scale", Vector3(1.5, height * 0.15, 1.5), 0.65).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(column, "position:y", at.y + height * 0.08, 0.65).set_ease(Tween.EASE_IN)
	tween.parallel().tween_method(func(v: float) -> void: material.set_shader_parameter("fade", v), 1.0, 0.0, 0.65)
	tween.chain().tween_callback(column.queue_free)
	_drops(root, at, radius, height)
	Fx.shockwave(root, at, radius * 1.4, EffectLoad.shine([at]))


static func _column(radius: float) -> MeshInstance3D:
	var column := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius * 0.22
	mesh.bottom_radius = radius * 0.62
	mesh.height = 1.0
	mesh.radial_segments = 12
	mesh.cap_top = false
	mesh.cap_bottom = false
	column.mesh = mesh
	column.material_override = _material("column")
	column.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return column


static func _drop_mesh() -> SphereMesh:
	if _drop == null:
		_drop = SphereMesh.new()
		_drop.radius = 0.09
		_drop.height = 0.18
		_drop.radial_segments = 4
		_drop.rings = 2
		var look := StandardMaterial3D.new()
		look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		look.albedo_color = FOAM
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
	root.add_child(_column(1.0))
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


static func _drops(root: Node3D, at: Vector3, radius: float, height: float) -> void:
	var p := CPUParticles3D.new()
	p.mesh = _drop_mesh()
	p.one_shot = true
	p.emitting = false
	p.explosiveness = 0.9
	p.amount = 26
	p.lifetime = 1.1
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = radius * 0.4
	p.direction = Vector3.UP
	p.spread = 34.0
	p.initial_velocity_min = sqrt(height) * 2.4
	p.initial_velocity_max = sqrt(height) * 4.2
	p.gravity = Vector3(0.0, -16.0, 0.0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.4
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(p)
	p.position = at
	p.finished.connect(p.queue_free)
	p.emitting = true


## The water round a place thrown up in a ring of spouts.
static func _ring(world: World, at: Vector3, away: float, count: int, height: float) -> void:
	for i in count:
		var a := TAU * i / count
		spout(world, at + Vector3(sin(a), 0.0, cos(a)) * away, 1.6, height)


## Strike views (EnemyAttackDef.strike_view): func(world, telegraph).
static func surfacing(world: World, telegraph: Dictionary) -> void:
	var at: Vector3 = telegraph.points[0]
	spout(world, at, 4.5, 9.0)
	_ring(world, at, 6.0, 9, 4.0)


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
	spout(world, at, 6.0, 11.0)
	_ring(world, at, 5.5, 7, 5.0)


## The anchor's chain down its lanes, drawn tight and let go.
static func dragged(world: World, telegraph: Dictionary) -> void:
	var from: Vector3 = telegraph.points[0]
	for angle: float in telegraph.values.get("angles", []):
		var ahead := Basis(Vector3.UP, float(telegraph.yaw)) * Vector3(sin(angle), 0.0, -cos(angle))
		var end := from + ahead * float(telegraph.values.length)
		end.y = world.level.height_at(end.x, end.z)
		_chain(world, _surface(world, from) + Vector3(0.0, 2.2, 0.0), _surface(world, end) + Vector3(0.0, 0.3, 0.0))
		for k in 5:
			var p := from.lerp(end, (k + 1.0) / 5.5)
			p.y = world.level.height_at(p.x, p.z)
			spout(world, p, 0.9, 1.8)


static func _chain(world: World, from: Vector3, to: Vector3) -> void:
	var chain := Node3D.new()
	world.fx_root().add_child(chain)
	var link := _link_mesh()
	var way := to - from
	var count := int(way.length() / 0.42)
	var along := way.normalized()
	var basis := Basis.looking_at(along, Vector3.UP)
	for i in count:
		var mi := MeshInstance3D.new()
		mi.mesh = link
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		chain.add_child(mi)
		# Every other link is turned on its side, and the chain sags in the middle.
		var k := float(i) / maxi(count - 1, 1)
		mi.position = from + way * k + Vector3(0.0, -sin(PI * k) * 1.2, 0.0)
		mi.basis = basis * Basis(Vector3.FORWARD, PI * 0.5 * (i % 2))
		mi.basis = mi.basis * Basis(Vector3.RIGHT, PI * 0.5)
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
	for i in 9:
		# The world's own tween: it goes with the match, where a timer of the tree would outlive it.
		var wait := world.create_tween()
		wait.tween_interval(0.35 * i + 0.4)
		wait.tween_callback(func() -> void:
			if world.fx_root() == null:
				return
			var a := TAU * i * 0.382
			spout(world, at + Vector3(sin(a), 0.0, cos(a)) * (1.5 + 0.3 * i), 2.2 + 0.25 * i, 3.0 + 0.35 * i))
	return false
