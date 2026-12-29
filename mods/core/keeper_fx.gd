extends RefCounted
## Client: what the Keeper of the Drowned Harbour (keeper.gd) does, drawn: water bursting up, the chain of its anchor,
## its whirlpools, the beam of its lamp and the pilings that stop it, its rising out of the sea and its going down in it.
## Only what is part of a telegraph is the danger colour: the rest is looks.

const FOAM := Color(0.62, 0.74, 0.82)
## The warm light of its lamp, the old timber of the pilings.
const GLOW := Color(1.0, 0.66, 0.26)
const TIMBER := Color(0.34, 0.26, 0.19)
## Pieces along the arc of the lamp's lit ground, and how far above the ground it lies.
const ARC := 6
const LIT := 0.2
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
	for look: StandardMaterial3D in [KeeperLight.ground(), KeeperLight.shaft()]:
		var lit := MeshInstance3D.new()
		lit.mesh = BoxMesh.new()
		lit.material_override = look
		lit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(lit)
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


## The anchor lands: the sea thrown up where it bites, and along the way the chain ran.
static func anchored(world: World, telegraph: Dictionary) -> void:
	var size: float = telegraph.size
	var from: Vector3 = telegraph.points[0]
	var end := _lane_end(world, telegraph)
	spout(world, end, 2.6 * size, 4.0 * size)
	for k in 4:
		var p := from.lerp(end, (k + 1.5) / 6.0)
		p.y = world.level.height_at(p.x, p.z)
		spout(world, p, 0.8 * size, 1.4 * size)


## It comes home: the chain is snatched back, throwing up the water as it runs.
static func hauled(world: World, telegraph: Dictionary) -> void:
	var size: float = telegraph.size
	var from: Vector3 = telegraph.points[0]
	var end := _lane_end(world, telegraph)
	_chain(world, _surface(world, from) + Vector3(0.0, 2.2, 0.0) * size, _surface(world, end) + Vector3(0.0, 0.3, 0.0), size)
	spout(world, end, 3.0 * size, 5.0 * size)
	for k in 5:
		var p := from.lerp(end, (k + 1.0) / 5.5)
		p.y = world.level.height_at(p.x, p.z)
		spout(world, p, 1.1 * size, 2.4 * size, (from - end).normalized() * 0.5)


## The end of the anchor's lane, on the ground.
static func _lane_end(world: World, telegraph: Dictionary) -> Vector3:
	var from: Vector3 = telegraph.points[0]
	var end := from + Basis(Vector3.UP, float(telegraph.yaw)) * Vector3(0.0, 0.0, -float(telegraph.values.throw))
	end.y = world.level.height_at(end.x, end.z)
	return end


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


## AttackShapeDef.draw of the haul: the chain pulled taut from the Keeper to the anchor, shaking harder as it heaves.
static func taut(telegraph: Dictionary, node: Node3D) -> void:
	var view := node.get_parent() as BossView
	if view == null or view.world == null:
		return
	var size: float = telegraph.size
	var from: Vector3 = telegraph.points[0]
	var a := _surface(view.world, from) + Vector3(0.0, 2.4, 0.0) * size
	var b := _surface(view.world, _lane_end(view.world, telegraph)) + Vector3(0.0, 0.6, 0.0) * size
	var chain := Node3D.new()
	node.add_child(chain)
	var way := b - a
	var count := int(way.length() / (0.42 * size))
	var basis := Basis.looking_at(way.normalized(), Vector3.UP)
	for i in count:
		var mi := MeshInstance3D.new()
		mi.mesh = _link_mesh()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		chain.add_child(mi)
		var k := (i + 0.5) / count
		mi.position = a + way * k
		mi.basis = (basis * Basis(Vector3.FORWARD, PI * 0.5 * (i % 2)) * Basis(Vector3.RIGHT, PI * 0.5)) \
			.scaled_local(Vector3.ONE * size)
	var tween := chain.create_tween().set_loops()
	for shake: float in [0.14, -0.14]:
		tween.tween_property(chain, "position:y", shake, 0.05)


## AttackShapeDef.draw of a whirlpool: the water turning as far as the pool bites.
static func swirl(telegraph: Dictionary, node: Node3D) -> void:
	var reach := float(telegraph.values.radius) * 1.5
	var plane := PlaneMesh.new()
	plane.size = Vector2(reach, reach) * 2.0
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	mi.material_override = _material("swirl")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(mi)
	mi.position = (telegraph.points[0] as Vector3) + Vector3(0.0, 0.12, 0.0)


## The beam of the lamp: the ground it lights in the danger colour, with a warm shaft down to it from the lamp. It lies
## where the blow will begin until the windup is over, with marks of which way it will turn, then turns.
class Searchlight extends Node3D:
	var view: BossView
	var data: Dictionary
	var time := 0.0
	var _ground: MeshInstance3D
	var _shaft: MeshInstance3D
	var _marks: Node3D

	func setup(p_view: BossView, telegraph: Dictionary) -> void:
		view = p_view
		data = telegraph
		# A joiner hears what is left of it (EnemyAttacks.telegraphs).
		if float(data.windup) <= 0.0:
			time = maxf(float(data.values.time) - float(data.get("active", data.values.time)), 0.0)
		_ground = MeshInstance3D.new()
		_ground.material_override = KeeperLight.ground()
		_shaft = MeshInstance3D.new()
		_shaft.material_override = KeeperLight.shaft()
		for mi: MeshInstance3D in [_ground, _shaft]:
			mi.mesh = ImmediateMesh.new()
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
		_marks = Node3D.new()
		add_child(_marks)
		var from: Vector3 = data.points[0]
		for k in 3:
			var yaw := float(data.yaw) + float(data.values.half) * (2.2 + 1.6 * k)
			var mark := MeshInstance3D.new()
			var tip := PrismMesh.new()
			tip.size = Vector3(1.6, 1.8, 0.1)
			mark.mesh = tip
			mark.material_override = KeeperLight.mark()
			mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var away := (float(data.values.dark) + float(data.values.light)) * 0.4
			mark.position = from + Vector3(-sin(yaw), 0.0, -cos(yaw)) * away + Vector3(0.0, LIT, 0.0)
			# Flat on the ground, pointing the way the beam will turn.
			mark.basis = Basis(Vector3.UP, yaw + PI * 0.5) * Basis(Vector3.RIGHT, -PI * 0.5)
			_marks.add_child(mark)
		draw_at(time)

	func _process(delta: float) -> void:
		if view and view.world and not view.world.paused:
			time += delta
			draw_at(time)

	## Where the beam is this many seconds after the telegraph appeared.
	func draw_at(seconds: float) -> void:
		var burning := seconds - float(data.windup)
		var from: Vector3 = data.points[0]
		var yaw := float(data.yaw) + float(data.values.spin) * maxf(burning, 0.0)
		var half := float(data.values.half) * (1.0 if burning >= 0.0 else clampf(seconds / float(data.windup), 0.15, 1.0))
		var near := float(data.values.dark)
		var far := float(data.values.light)
		var lamp := from + Vector3(0.0, float(data.values.lamp), 0.0)
		# Where a piling stands in it, it ends there.
		for box: Array in data.get("cover", []):
			far = minf(far, EnemyAttacks.beam_reach([box], from, Vector2(-sin(yaw), -cos(yaw)), far, (box[0] as Vector3).y))
		far = maxf(far, near)
		var ground := _ground.mesh as ImmediateMesh
		var shaft := _shaft.mesh as ImmediateMesh
		ground.clear_surfaces()
		shaft.clear_surfaces()
		ground.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		var at := func(k: int, away: float) -> Vector3:
			var a := yaw - half + 2.0 * half * k / ARC
			return from + Vector3(-sin(a), 0.0, -cos(a)) * away + Vector3(0.0, LIT, 0.0)
		for k in ARC:
			for v: Vector3 in [at.call(k, near), at.call(k, far), at.call(k + 1, far),
					at.call(k, near), at.call(k + 1, far), at.call(k + 1, near)]:
				ground.surface_add_vertex(v)
		ground.surface_end()
		_marks.visible = burning < 0.0
		_shaft.visible = burning >= 0.0
		if burning < 0.0:
			return
		shaft.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		var left: Vector3 = at.call(0, far)
		var right: Vector3 = at.call(ARC, far)
		var low_left: Vector3 = at.call(0, near)
		var low_right: Vector3 = at.call(ARC, near)
		for v: Vector3 in [lamp, left, right, lamp, low_left, left, lamp, right, low_right, lamp, low_right, low_left]:
			shaft.surface_add_vertex(v)
		shaft.surface_end()


## What the beam is made of (a class within a class has no hand on the statics of this file).
class KeeperLight:
	static var _made: Dictionary = {}

	static func ground() -> StandardMaterial3D:
		return _one("ground", Palette.DANGER, 0.32, false)

	static func mark() -> StandardMaterial3D:
		return _one("mark", Palette.DANGER, 0.7, false)

	static func shaft() -> StandardMaterial3D:
		return _one("shaft", GLOW, 0.14, true)

	static func _one(id: String, color: Color, alpha: float, add: bool) -> StandardMaterial3D:
		if not _made.has(id):
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if add else BaseMaterial3D.BLEND_MODE_MIX
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.albedo_color = Color(color, alpha)
			_made[id] = m
		return _made[id]


## AttackShapeDef.draw of the lamp's beam.
static func searchlight(telegraph: Dictionary, node: Node3D) -> void:
	var view := node.get_parent() as BossView
	if view == null:
		return
	var light := Searchlight.new()
	light.name = "Searchlight"
	node.add_child(light)
	light.setup(view, telegraph)


## Hook "solid.draw": a piling torn out of the harbour's bed, three old timbers lashed with iron, coming up.
static func draw_piling(ctx: Dictionary) -> void:
	var solid: Dictionary = ctx.solid
	if (solid.data as Dictionary).get("keeper", "") != "piling":
		return
	ctx.cancel = true
	var size: Vector3 = solid.size
	var bundle := Node3D.new()
	(ctx.node as Node3D).add_child(bundle)
	var wood := Palette.solid(TIMBER)
	var iron := Palette.solid(IRON)
	var barnacle := Palette.solid(Color(0.55, 0.56, 0.52))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(solid.id)
	for spot: Vector2 in [Vector2(-0.24, -0.2), Vector2(0.25, -0.15), Vector2(0.0, 0.25)]:
		var log := CylinderMesh.new()
		var tall := size.y * rng.randf_range(0.86, 1.08)
		log.height = tall
		log.bottom_radius = size.x * 0.27
		log.top_radius = size.x * 0.2
		log.radial_segments = 6
		var mi := MeshInstance3D.new()
		mi.mesh = log
		mi.material_override = wood
		mi.position = Vector3(spot.x * size.x, -size.y * 0.5 + tall * 0.5, spot.y * size.z)
		mi.rotation = Vector3(rng.randf_range(-0.05, 0.05), rng.randf() * TAU, rng.randf_range(-0.05, 0.05))
		bundle.add_child(mi)
	for height: float in [-0.12, 0.26]:
		var band := CylinderMesh.new()
		band.height = 0.22
		band.top_radius = size.x * 0.5
		band.bottom_radius = size.x * 0.52
		band.radial_segments = 6
		var mi := MeshInstance3D.new()
		mi.mesh = band
		mi.material_override = iron
		mi.position.y = size.y * height
		bundle.add_child(mi)
	for i in 9:
		var knob := SphereMesh.new()
		knob.radius = rng.randf_range(0.12, 0.24)
		knob.height = knob.radius * 1.4
		knob.radial_segments = 5
		knob.rings = 3
		var mi := MeshInstance3D.new()
		mi.mesh = knob
		mi.material_override = barnacle
		var a := rng.randf() * TAU
		mi.position = Vector3(cos(a) * size.x * 0.46, rng.randf_range(-0.45, 0.1) * size.y, sin(a) * size.z * 0.46)
		bundle.add_child(mi)
	bundle.position.y = -size.y
	bundle.create_tween().tween_property(bundle, "position:y", 0.0, 0.7).set_ease(Tween.EASE_OUT)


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
