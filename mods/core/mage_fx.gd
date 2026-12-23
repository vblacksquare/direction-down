extends RefCounted
## The light of the mage's spells: rings of runes, the wave of fire, the beam of arterial blood and the sea of venous
## blood. Clients only. What lies on the ground follows it by itself: its shaders read the terrain's height (GroundBlend).

## The glyphs of the runes: strokes in a unit box.
const GLYPHS := [
	[[0.0, 0.0, 0.0, 1.0], [0.0, 1.0, 1.0, 0.6], [1.0, 0.6, 0.0, 0.3]],
	[[0.5, 0.0, 0.5, 1.0], [0.5, 1.0, 1.0, 0.7], [0.5, 0.6, 0.0, 0.3]],
	[[0.0, 0.0, 0.5, 1.0], [0.5, 1.0, 1.0, 0.0], [0.25, 0.5, 0.75, 0.5]],
	[[0.0, 0.0, 0.0, 1.0], [1.0, 0.0, 1.0, 1.0], [0.0, 0.7, 1.0, 0.3]],
	[[0.0, 1.0, 1.0, 1.0], [1.0, 1.0, 0.0, 0.5], [0.0, 0.5, 1.0, 0.0]],
	[[0.5, 0.0, 0.5, 1.0], [0.0, 0.75, 0.5, 0.45], [1.0, 0.75, 0.5, 0.45]],
	[[0.0, 0.5, 0.5, 1.0], [0.5, 1.0, 1.0, 0.5], [1.0, 0.5, 0.5, 0.0], [0.5, 0.0, 0.0, 0.5]],
	[[0.0, 0.0, 0.0, 1.0], [0.0, 1.0, 0.8, 0.75], [0.0, 0.55, 0.8, 0.3]],
]
const RING_GLYPHS := 16
const HAND_RING := 0.34
## Tongues of a wave of fire.
const FLAMES := 520
const FLAMES_FEW := 200
const WAVE_TIME := 0.75
## The jet: rows along it and corners round it, drops that fly with it and that splash where it ends.
const JET_ROWS := 72
const JET_SIDES := 9
const DROPS := 46
const SPLASH := 26
## The sea: rings and corners of its disc, and seconds it takes to flood the ground and to drain away.
const SEA_RINGS := 30
const SEA_CORNERS := 112
const SEA_RISES := 0.9
const SEA_DRAINS := 2.2

const FIRE_SHADER := preload("mage_fire.gdshader")
const EMBERS_SHADER := preload("mage_embers.gdshader")
const RUNES_SHADER := preload("mage_runes.gdshader")
const BEAM_SHADER := preload("mage_beam.gdshader")
const SEA_SHADER := preload("mage_sea.gdshader")

static var _ring_mesh: ArrayMesh
static var _flames_mesh: ArrayMesh
static var _jet_mesh: ArrayMesh
static var _disc_mesh: ArrayMesh


## A flat ring of runes between two lines, of radius 1, facing +Z.
static func ring_mesh() -> ArrayMesh:
	if _ring_mesh:
		return _ring_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r: float in [0.98, 0.72]:
		for k in 48:
			_line(st, Vector2.from_angle(TAU * k / 48.0) * r, Vector2.from_angle(TAU * (k + 1) / 48.0) * r, 0.022)
	for g in RING_GLYPHS:
		var out := Vector2.from_angle(TAU * g / RING_GLYPHS)
		var side := Vector2(out.y, -out.x)
		for s: Array in GLYPHS[(g * 5) % GLYPHS.size()]:
			var from := out * (0.77 + 0.16 * float(s[1])) + side * (float(s[0]) - 0.5) * 0.13
			var to := out * (0.77 + 0.16 * float(s[3])) + side * (float(s[2]) - 0.5) * 0.13
			_line(st, from, to, 0.024)
	_ring_mesh = st.commit()
	return _ring_mesh


static func _line(st: SurfaceTool, a: Vector2, b: Vector2, width: float) -> void:
	var along := (b - a).normalized()
	var n := Vector2(-along.y, along.x) * width * 0.5
	a -= along * width * 0.3
	b += along * width * 0.3
	for v: Vector2 in [a - n, b - n, b + n, a - n, b + n, a + n]:
		st.add_vertex(Vector3(v.x, v.y, 0.0))


static func light(color: Color, shine: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(color.r * 1.6, color.g * 1.6, color.b * 1.6, clampf(shine, 0.0, 1.0))
	return m


static func _part(parent: Node3D, mesh: Mesh, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## Two rings of runes turn round the casting hand of args.player for args.duration seconds.
static func hand_ring(parent: Node3D, args: Dictionary) -> Node:
	var root := Node3D.new()
	parent.add_child(root)
	root.position = args.position
	var shine := float(args.get("shine", 1.0))
	var material := light(args.get("color", Color.ORANGE_RED), shine)
	var rings: Array[MeshInstance3D] = [_part(root, ring_mesh(), material), _part(root, ring_mesh(), material)]
	var turn := root.create_tween()
	turn.tween_method(func(t: float) -> void:
		if is_instance_valid(args.get("player")):
			var p: Player = args.player
			root.global_position = p.hand_position(p.middle())
			root.global_basis = Basis.looking_at(PlayerMotor.aim_dir(p.yaw, p.pitch), Vector3.UP)
		var size := HAND_RING * float(args.get("size", 1.0)) * maxf(ease(clampf(t * 5.0, 0.0, 1.0), 0.4), 0.01)
		rings[0].basis = Basis(Vector3.BACK, t * 5.0).scaled(Vector3.ONE * size)
		rings[1].basis = Basis(Vector3.RIGHT, 1.2) * Basis(Vector3.BACK, -t * 7.0).scaled(Vector3.ONE * size * 1.25)
		material.albedo_color.a = shine * clampf((1.0 - t) * 3.0, 0.0, 1.0), 0.0, 1.0, float(args.get("duration", 0.42)))
	turn.tween_callback(root.queue_free)
	return root


## Something that lies on the ground: its corners are moved by the shader, so it is never culled by where they were.
static func _on_ground(parent: Node3D, mesh: Mesh, shader: Shader, at: Vector3, radius: float) -> MeshInstance3D:
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("radius", radius)
	GroundBlend.register(material)
	var mi := _part(parent, mesh, material)
	mi.position = at
	mi.custom_aabb = AABB(Vector3(-radius, -30.0, -radius) * 1.1, Vector3(radius * 2.0, 60.0, radius * 2.0) * 1.1)
	return mi


## Tongues of fire strewn over a circle of radius 1. UV: how far out, the turn (0 to 1); UV2: its seed, height in it.
static func flames_mesh() -> ArrayMesh:
	if _flames_mesh:
		return _flames_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in FLAMES:
		# The first ones alone (a weak machine draws FLAMES_FEW) are spread over the whole circle too.
		var out := sqrt(fposmod(i * 0.618034 + 0.07, 1.0))
		var turn := fposmod(i * 0.754878, 1.0)
		var seed := rng.randf()
		var twist := rng.randf() * TAU
		for k in 3:
			var a := Vector3(cos(TAU * k / 3.0 + twist), 0.0, sin(TAU * k / 3.0 + twist)) * 0.5
			var b := Vector3(cos(TAU * (k + 1) / 3.0 + twist), 0.0, sin(TAU * (k + 1) / 3.0 + twist)) * 0.5
			var belt := Vector3(0.0, 0.2, 0.0)
			for v: Vector3 in [a * 0.6, a + belt, b + belt, a + belt, Vector3.UP, b + belt]:
				st.set_uv(Vector2(out, turn))
				st.set_uv2(Vector2(seed, v.y))
				st.add_vertex(v)
	_flames_mesh = st.commit()
	return _flames_mesh


## A wave of fire runs out over the ground from args.position to args.radius metres, a ring of runes ahead of it. args.lift: how high
## over the ground its sheet of flame lies, for what floods it.
static func wave(parent: Node3D, args: Dictionary) -> Node:
	var radius := float(args.get("radius", 10.0))
	var root := Node3D.new()
	parent.add_child(root)
	root.position = args.position
	var fire := _on_ground(root, flames_mesh(), FIRE_SHADER, Vector3.ZERO, radius).material_override as ShaderMaterial
	var embers := _on_ground(root, disc_mesh(), EMBERS_SHADER, Vector3.ZERO, radius).material_override as ShaderMaterial
	var runes := _on_ground(root, ring_mesh(), RUNES_SHADER, Vector3.ZERO, radius).material_override as ShaderMaterial
	embers.set_shader_parameter("lift", args.get("lift", 0.06))
	fire.set_shader_parameter("share", 1.0 if Graphics.particles(100) >= 100 else float(FLAMES_FEW) / FLAMES)
	runes.set_shader_parameter("color", args.get("tint", Color(1.0, 0.42, 0.1)))
	if args.has("sound"):
		Sfx.play_at(args.sound, args.position)
	var tw := root.create_tween()
	tw.tween_method(func(t: float) -> void:
		fire.set_shader_parameter("time", t)
		embers.set_shader_parameter("time", t)
		runes.set_shader_parameter("grown", ease(minf(t * 1.7, 1.0), 0.45))
		runes.set_shader_parameter("turn", t * 0.7)
		runes.set_shader_parameter("strength", clampf((1.0 - t) * 2.2, 0.0, 1.0)), 0.0, 1.0,
		WAVE_TIME * sqrt(radius / 10.0) * float(args.get("duration", 1.0)))
	tw.tween_callback(root.queue_free)
	return root


## A metre of jet along Y round the origin (the shader keeps its thickness however far it is stretched), and drops of it.
## UV2.x says what a corner belongs to: 0 the jet, 1 a drop that flies along, 2 one that splashes at the end. Of the jet UV
## is the turn round it and how far along; of a drop UV and UV2.y are three random numbers.
static func jet_mesh() -> ArrayMesh:
	if _jet_mesh:
		return _jet_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var corner := func(row: int, side: int) -> void:
		var turn := float(side) / JET_SIDES
		var out := Vector3(cos(turn * TAU), 0.0, sin(turn * TAU))
		st.set_normal(out)
		st.set_uv(Vector2(turn, float(row) / JET_ROWS))
		st.set_uv2(Vector2.ZERO)
		st.add_vertex(out + Vector3.UP * (float(row) / JET_ROWS - 0.5))
	for row in JET_ROWS:
		for side in JET_SIDES:
			for at: Vector2i in [Vector2i(row, side), Vector2i(row, side + 1), Vector2i(row + 1, side + 1),
					Vector2i(row, side), Vector2i(row + 1, side + 1), Vector2i(row + 1, side)]:
				corner.call(at.x, at.y)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in DROPS + SPLASH:
		var own := Vector2(rng.randf(), rng.randf())
		var kind := Vector2(1.0 if i < DROPS else 2.0, rng.randf())
		for half: float in [1.0, -1.0]:
			for k in 4:
				var a := Vector3(cos(TAU * k / 4.0), 0.0, sin(TAU * k / 4.0))
				var b := Vector3(cos(TAU * (k + 1) / 4.0), 0.0, sin(TAU * (k + 1) / 4.0))
				for v: Vector3 in [a, b, Vector3.UP * half]:
					st.set_normal(v)
					st.set_uv(own)
					st.set_uv2(kind)
					st.add_vertex(v)
	_jet_mesh = st.commit()
	return _jet_mesh


## The beam of arterial blood (AbilityDef.vfx "beam"): bright scarlet, it spurts with the beats of a heart.
static func beam(parent: Node3D, _args: Dictionary) -> Node:
	var material := ShaderMaterial.new()
	material.shader = BEAM_SHADER
	var jet := _part(parent, jet_mesh(), material)
	# Its drops fly wider than the metre it is made of.
	jet.custom_aabb = AABB(Vector3(-2.0, -0.6, -2.0), Vector3(4.0, 1.2, 4.0))
	return jet


## A flat disc of radius 1. UV.x: how far out.
static func disc_mesh() -> ArrayMesh:
	if _disc_mesh:
		return _disc_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var corner := func(ring: int, k: int) -> void:
		var out := float(ring) / SEA_RINGS
		st.set_uv(Vector2(out, float(k) / SEA_CORNERS))
		st.add_vertex(Vector3(cos(TAU * k / SEA_CORNERS), 0.0, sin(TAU * k / SEA_CORNERS)) * out)
	for ring in SEA_RINGS:
		for k in SEA_CORNERS:
			for at: Vector2i in [Vector2i(ring, k), Vector2i(ring + 1, k), Vector2i(ring + 1, k + 1),
					Vector2i(ring, k), Vector2i(ring + 1, k + 1), Vector2i(ring, k + 1)]:
				corner.call(at.x, at.y)
	_disc_mesh = st.commit()
	return _disc_mesh


## The ground in args.radius metres sinks in venous blood for args.duration seconds: dark, thick, slow, with runes that
## smoulder along its edge as it comes.
static func sea(parent: Node3D, args: Dictionary) -> Node:
	var radius := float(args.get("radius", 18.0))
	var seconds := maxf(float(args.get("duration", 15.0)), SEA_RISES + SEA_DRAINS + 0.1)
	var root := Node3D.new()
	parent.add_child(root)
	root.position = args.position
	var blood := _on_ground(root, disc_mesh(), SEA_SHADER, Vector3.ZERO, radius).material_override as ShaderMaterial
	var runes := _on_ground(root, ring_mesh(), RUNES_SHADER, Vector3.ZERO, radius).material_override as ShaderMaterial
	runes.set_shader_parameter("color", Color(0.9, 0.05, 0.08))
	runes.set_shader_parameter("lift", 0.3)
	blood.set_shader_parameter("flood", 0.0)
	var tw := root.create_tween()
	tw.tween_method(func(t: float) -> void:
		blood.set_shader_parameter("flood", ease(t, 0.35))
		runes.set_shader_parameter("grown", ease(t, 0.35))
		runes.set_shader_parameter("turn", t * 0.25), 0.0, 1.0, SEA_RISES)
	tw.tween_method(func(t: float) -> void:
		runes.set_shader_parameter("turn", 0.25 + t * 0.6)
		runes.set_shader_parameter("strength", clampf(1.3 - t * 4.0, 0.22, 1.0)), 0.0, 1.0, seconds - SEA_RISES - SEA_DRAINS)
	tw.tween_method(func(t: float) -> void:
		blood.set_shader_parameter("drained", t)
		runes.set_shader_parameter("strength", 0.22 * (1.0 - t)), 0.0, 1.0, SEA_DRAINS)
	tw.tween_callback(root.queue_free)
	return root
