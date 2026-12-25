extends RefCounted
## What the mage's spells are drawn with: the fire that breaks out of the ground, sigils, thrown blood, glows, and the meshes
## and textures they share. Clients only. What lies on the ground follows it by itself: its shaders read the terrain's height (GroundBlend).

## The cards of a fire: tongues of flame, smoke, sparks. Seconds until the last of them is out after the front has got to
## the rim, and until the burnt ground is as it was.
const BLAZE: Array[int] = [300, 44, 130]
const BLAZE_TIME := 2.3
## Seconds the light it breaks out with stands over it.
const FLASH_TIME := 0.12
## A stream of blood bends in so many places.
const SPRAY_ROWS := 9
const SCORCH_TIME := 6.0
## The disc and the strip of what covers a wide circle of ground: rings and corners.
const SEA_RINGS := 36
const SEA_CORNERS := 120

## Built by tools/textures/ruda_textures.py.
const NOISE := preload("ruda_noise.png")
const SCORCH := preload("ruda_scorch.png")
const SCORCH_GLOW := preload("ruda_scorch_glow.png")
const BLAZE_SHADER := preload("ruda_blaze.gdshader")
const GLOW_SHADER := preload("ruda_glow.gdshader")
const SIGIL := preload("ruda_sigil.png")
const SIGIL_SHADER := preload("ruda_sigil.gdshader")
const SPRAY_SHADER := preload("ruda_spray.gdshader")

static var _blaze_mesh: ArrayMesh
static var _glow_mesh: QuadMesh
static var _card_mesh: ArrayMesh
static var _spray_meshes: Dictionary = {}  # Vector3i: streams, drops, mist -> ArrayMesh
static var _strips_meshes: Dictionary = {}  # Vector2i: how many, rows -> ArrayMesh
static var _strewn_meshes: Dictionary = {}  # how many of each kind -> ArrayMesh
static var _disc_mesh: ArrayMesh
static var _strip_mesh: ArrayMesh


static func part(parent: Node3D, mesh: Mesh, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## Something that lies on the ground: its corners are moved by the shader, so it is never culled by where they were.
static func on_ground(parent: Node3D, mesh: Mesh, shader: Shader, at: Vector3, radius: float) -> MeshInstance3D:
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("radius", radius)
	GroundBlend.register(material)
	var mi := part(parent, mesh, material)
	mi.position = at
	mi.custom_aabb = AABB(Vector3(-radius, -30.0, -radius) * 1.1, Vector3(radius * 2.0, 60.0, radius * 2.0) * 1.1)
	return mi


## Cards strewn over a circle of radius 1: tongues of flame, smoke and sparks (ruda_blaze.gdshader says what is in their
## corners). Those farthest from an eye that looks along -Z come first, so that they cover each other as they should.
static func blaze_mesh() -> ArrayMesh:
	if _blaze_mesh:
		return _blaze_mesh
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var cards: Array[Dictionary] = []
	for kind in BLAZE.size():
		for i: int in BLAZE[kind]:
			# The first ones alone (a weak machine draws fewer) are spread over the whole circle too.
			var out := sqrt(fposmod(i * 0.618034 + 0.07 + kind * 0.31, 1.0))
			var turn := fposmod(i * 0.754878 + kind * 0.17, 1.0)
			cards.append({"at": Vector2(out, turn), "is": Vector2(kind, float(i) / BLAZE[kind]), "z": sin(turn * TAU) * out,
				"own": Color(rng.randf(), rng.randf(), rng.randf(), rng.randf())})
	cards.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.z < b.z)
	_blaze_mesh = _cards(cards)
	return _blaze_mesh


## A mesh of cards: at (UV), is (UV2) and own (COLOR) of each. Its corners are -1 to 1 across and 0 to 1 up; one with
## "rows" is a strip of so many, that can bend.
static func _cards(cards: Array[Dictionary]) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for card in cards:
		var rows: int = card.get("rows", 1)
		for row in rows:
			for corner: Vector3 in [Vector3(-1, 0, 0), Vector3(1, 0, 0), Vector3(1, 1, 0), Vector3(-1, 0, 0), Vector3(1, 1, 0), Vector3(-1, 1, 0)]:
				st.set_uv(card.at)
				st.set_uv2(card.is)
				st.set_color(card.own)
				st.add_vertex(Vector3(corner.x, (row + corner.y) / rows, 0.0))
	st.index()
	return st.commit()


## One such card.
static func card_mesh() -> ArrayMesh:
	if _card_mesh == null:
		_card_mesh = _cards([{"at": Vector2.ZERO, "is": Vector2.ZERO, "own": Color.WHITE}])
	return _card_mesh


## A soft round shine that faces the eye: its material's "strength" says how bright.
static func glow(parent: Node3D, color: Color, size: float, rays: int = 0) -> MeshInstance3D:
	if _glow_mesh == null:
		var quad := QuadMesh.new()
		quad.size = Vector2(2.0, 2.0)
		_glow_mesh = quad
	var material := ShaderMaterial.new()
	material.shader = GLOW_SHADER
	material.set_shader_parameter("color", Vector3(color.r, color.g, color.b))
	material.set_shader_parameter("size", size)
	material.set_shader_parameter("rays", float(rays))
	material.set_shader_parameter("turn", randf() * TAU)
	var mi := part(parent, _glow_mesh, material)
	mi.custom_aabb = AABB(-Vector3.ONE * size, Vector3.ONE * size * 2.0)
	return mi


static func lamp(parent: Node3D, color: Color, reach: float) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.light_color = color
	light.omni_range = reach
	light.light_energy = 0.0
	parent.add_child(light)
	return light


## Fire breaks out at args.position (or at args.from, inside the circle) and runs over the ground to args.radius metres:
## a wall of flame, smoke and sparks behind it, and burnt ground that glows for a while. args.lift: how high over the ground
## it burns, for what floods it; nothing is burnt there. args.spread: seconds the front takes to the rim.
static func wave(parent: Node3D, args: Dictionary) -> Node:
	var radius := float(args.get("radius", 10.0))
	var spread := float(args.get("spread", front_time(radius)))
	var lift := float(args.get("lift", 0.0))
	var at: Vector3 = args.position
	var root := Node3D.new()
	parent.add_child(root)
	root.position = at
	# The cards are sorted for an eye that looks along the root's -Z.
	var eye := parent.get_viewport().get_camera_3d()
	if eye:
		root.rotation.y = eye.global_rotation.y
	var out := root.basis.inverse() * ((args.get("from", at) as Vector3) - at)
	var origin := Vector2(out.x, out.z)
	var fire := on_ground(root, blaze_mesh(), BLAZE_SHADER, Vector3.ZERO, radius).material_override as ShaderMaterial
	fire.set_shader_parameter("noise", NOISE)
	fire.set_shader_parameter("spread", spread)
	fire.set_shader_parameter("origin", origin)
	fire.set_shader_parameter("reach", radius + origin.length())
	fire.set_shader_parameter("lift", lift)
	fire.set_shader_parameter("size", sqrt(radius / 10.0))
	fire.set_shader_parameter("share", clampf(Graphics.particles(100) / 100.0, 0.35, 1.0))
	var lamp := lamp(root, Color(1.0, 0.42, 0.12), radius * 1.9)
	lamp.position = out + Vector3.UP * 2.2
	var flash := glow(root, Color(1.0, 0.16, 0.01), radius * 0.30, 9)
	flash.position = out + Vector3.UP * 0.8
	var shine := flash.material_override as ShaderMaterial
	var fades := flash.create_tween()
	fades.tween_method(func(t: float) -> void: shine.set_shader_parameter("strength", (1.0 - smoothstep(0.0, 1.0, t)) * 1.2 * Access.flash()),
			0.0, 1.0, FLASH_TIME)
	fades.tween_callback(flash.queue_free)
	var burnt: Decal = null
	if lift <= 0.0:
		burnt = _burn(root, radius)
		if not args.has("warmup"):
			GroundMarks.burn(at, radius * 0.96, spread)
	if args.has("sound"):
		Sfx.play_at(args.sound, at)
	var tw := root.create_tween()
	var last := SCORCH_TIME if burnt else spread + BLAZE_TIME
	tw.tween_method(func(t: float) -> void:
		fire.set_shader_parameter("time", t)
		var gone := clampf(t / spread, 0.0, 1.0)
		lamp.light_energy = 7.0 * smoothstep(0.0, 0.05, t) * (1.0 - smoothstep(0.1, spread + 0.9, t)) * (0.86 + 0.14 * sin(t * 47.0)) * Access.flash()
		if burnt:
			_smoulder(burnt, radius, gone, t), 0.0, last, last)
	tw.tween_callback(root.queue_free)
	return root


## Seconds the front takes to the rim of a circle, and to a point so many metres from where it broke out: it starts fast
## and dies down. The same as in ruda_blaze.gdshader; the server lights the bodies by it.
static func front_time(radius: float) -> float:
	return 0.55 * sqrt(radius / 10.0)


static func front_at(far: float, radius: float) -> float:
	return front_time(radius) * (1.0 - sqrt(maxf(1.0 - far / radius, 0.0)))


## Burnt ground with cracks and a ring of runes that glow.
static func _burn(root: Node3D, radius: float) -> Decal:
	var mark := Decal.new()
	mark.texture_albedo = SCORCH
	mark.texture_emission = SCORCH_GLOW
	mark.cull_mask = TerrainView.DECAL_LAYER
	mark.upper_fade = 0.02
	mark.lower_fade = 0.02
	mark.size = Vector3(1.0, 12.0, 1.0)
	mark.rotation.y = randf() * TAU
	root.add_child(mark)
	return mark


## How the burnt ground looks t seconds after the fire broke out: it comes out behind the front, glows, flickers and cools.
static func _smoulder(mark: Decal, radius: float, gone: float, t: float) -> void:
	var wide := radius * 2.0 * (1.0 - pow(1.0 - gone, 2.0))
	mark.size = Vector3(maxf(wide, 0.1), 12.0, maxf(wide, 0.1))
	mark.emission_energy = 3.4 * exp(-1.15 * maxf(t - 0.35, 0.0)) * (0.88 + 0.12 * sin(t * 9.0) * sin(t * 5.3))
	mark.albedo_mix = 0.92 * (1.0 - smoothstep(SCORCH_TIME * 0.55, SCORCH_TIME, t))


## The sigil on a square that faces +Z and -Z, of so many metres' radius (ruda_sigil.gdshader).
static func sigil(parent: Node3D, radius: float, color: Color, hot: Color) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * radius * 2.0
	var material := ShaderMaterial.new()
	material.shader = SIGIL_SHADER
	material.set_shader_parameter("noise", NOISE)
	material.set_shader_parameter("sigil", SIGIL)
	material.set_shader_parameter("color", Vector3(color.r, color.g, color.b))
	material.set_shader_parameter("hot", Vector3(hot.r, hot.g, hot.b))
	return part(parent, quad, material)


## Blood thrown from where the node stands: so many streams, drops and clouds of mist. look: parameters of ruda_spray.gdshader.
static func spray(parent: Node3D, parts: Vector3i, look: Dictionary) -> MeshInstance3D:
	if not _spray_meshes.has(parts):
		var rng := RandomNumberGenerator.new()
		rng.seed = 3
		var cards: Array[Dictionary] = []
		for kind: int in [2, 0, 1]:  # the mist behind, the drops in front
			for i in parts[kind]:
				cards.append({"at": Vector2(fposmod(i * 0.754878, 1.0), rng.randf()), "is": Vector2(kind, float(i) / parts[kind]),
					"own": Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()), "rows": SPRAY_ROWS if kind == 0 else 1})
		_spray_meshes[parts] = _cards(cards)
	var material := ShaderMaterial.new()
	material.shader = SPRAY_SHADER
	material.set_shader_parameter("noise", NOISE)
	for key: String in look:
		material.set_shader_parameter(key, look[key])
	var mi := part(parent, _spray_meshes[parts], material)
	var far := 1.0 + float(look.get("speed", 6.0)) * 0.5 * minf(float(look.get("slow", 1.0)), 2.4) + float(look.get("size", 1.0))
	mi.custom_aabb = AABB(-Vector3.ONE * far, Vector3.ONE * far * 2.0)
	return mi


## So many strips that bend in `rows` places, for a shader that finds each its way: UV: two random numbers.
static func strips_mesh(count: int, rows: int) -> ArrayMesh:
	var key := Vector2i(count, rows)
	if not _strips_meshes.has(key):
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		var cards: Array[Dictionary] = []
		for i in count:
			cards.append({"at": Vector2(fposmod(i * 0.618034, 1.0), rng.randf()), "is": Vector2(0.0, float(i) / count), "rows": rows,
				"own": Color(rng.randf(), rng.randf(), rng.randf(), rng.randf())})
		_strips_meshes[key] = _cards(cards)
	return _strips_meshes[key]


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


## A standing strip round a circle: UV: how far round, how far up; the shader gives its corners their place.
static func strip_mesh() -> ArrayMesh:
	if _strip_mesh:
		return _strip_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in SEA_CORNERS:
		for at: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
			st.set_uv(Vector2(float(k + at.x) / SEA_CORNERS, at.y))
			st.add_vertex(Vector3(0.0, at.y, 0.0))
	_strip_mesh = st.commit()
	return _strip_mesh


## So many cards of each kind for a shader that strews them itself: UV: two random numbers for their place.
static func strewn_mesh(counts: Array[int]) -> ArrayMesh:
	if not _strewn_meshes.has(counts):
		var rng := RandomNumberGenerator.new()
		rng.seed = 11
		var cards: Array[Dictionary] = []
		for kind in counts.size():
			for i: int in counts[kind]:
				cards.append({"at": Vector2(fposmod(i * 0.618034, 1.0), rng.randf()), "is": Vector2(kind, float(i) / counts[kind]),
					"own": Color(rng.randf(), rng.randf(), rng.randf(), rng.randf())})
		_strewn_meshes[counts] = _cards(cards)
	return _strewn_meshes[counts]
