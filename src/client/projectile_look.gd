class_name ProjectileLook
## What a projectile looks like in flight (ProjectileDef.shape and glow): its mesh, material, outline and shadow,
## for everything that draws one (ProjectileView, LobView).

## Radians a second a rock turns.
const TUMBLE := 7.0
## A rock: how far its corners stray from the ball, and how many flat faces are sliced off it, how deep.
const ROUGH := 0.18
const CUTS := 6
const CUT_DEPTH := Vector2(0.68, 0.82)
## The shades of its facets, darkest and lightest, times the projectile's colour.
const SHADE := Vector2(0.74, 1.0)
const GLOW: Shader = preload("res://src/client/shot_glow.gdshader")
## ProjectileDef.glow at which a shot is as bright as it is drawn.
const USUAL_GLOW := 8.0

## radius -> ArrayMesh
static var _rocks: Dictionary = {}


static func mesh(def: ProjectileDef, radius: float) -> Mesh:
	if def.shape == "rock":
		return rock(radius)
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	# A glowing one needs corners for its tail to tear at.
	sphere.radial_segments = 12 if def.glow > 0.0 else 8
	sphere.rings = 8 if def.glow > 0.0 else 4
	return sphere


## The material, outline and shadow of a def's mesh. Again after the graphics settings change.
static func dress(node: GeometryInstance3D, def: ProjectileDef, radius: float = -1.0) -> void:
	if def.glow > 0.0:
		node.material_override = glowing(def, def.radius if radius < 0.0 else radius)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return
	# Only the rock has colours of its own, the shades of its facets.
	node.material_override = Palette.toon(def.color, def.shape == "rock")
	node.material_overlay = Palette.outline(def.shape == "rock") if Settings.values.outlines else null
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


## The material of a glowing shot whose mesh has this radius (see shot_glow.gdshader).
static func glowing(def: ProjectileDef, radius: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = GLOW
	m.set_shader_parameter("color", def.color)
	m.set_shader_parameter("bright", clampf(def.glow / USUAL_GLOW, 0.35, 1.6))
	m.set_shader_parameter("radius", maxf(radius, 0.001))
	return m


## How a rock is turned `age` seconds after it was thrown, about `axis`, from `turned` radians.
static func tumble(axis: Vector3, turned: float, age: float) -> Basis:
	return Basis(axis, turned + age * TUMBLE)


## An irregular faceted stone about `radius` big: a ball of 80 triangles, its corners pushed in and out, flat faces
## sliced off it, every triangle flat-shaded in a shade of its own. The same stone every time; carries the smooth
## normals its outline needs.
static func rock(radius: float) -> ArrayMesh:
	if _rocks.has(radius):
		return _rocks[radius]
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var points: Array[Vector3] = []
	var faces := _ball(points)
	for i in points.size():
		points[i] *= Vector3(1.14, 0.84, 1.0) * rng.randf_range(1.0 - ROUGH, 1.0 + ROUGH)
	for c in CUTS:
		var n := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
		var depth := rng.randf_range(CUT_DEPTH.x, CUT_DEPTH.y)
		for i in points.size():
			var past := points[i].dot(n) - depth
			if past > 0.0:
				points[i] -= n * past
	# As big as the ball of that radius, on average.
	var mean := 0.0
	for p in points:
		mean += p.length() / points.size()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for f: Vector3i in faces:
		var a := points[f.x] * radius / mean
		var b := points[f.y] * radius / mean
		var c := points[f.z] * radius / mean
		var normal := (b - a).cross(c - a).normalized()
		var shade := rng.randf_range(SHADE.x, SHADE.y)
		st.set_color(Color(shade, shade, shade))
		st.set_normal(normal)
		# Godot's front faces wind clockwise.
		for v: Vector3 in [a, c, b]:
			st.add_vertex(v)
	_rocks[radius] = Models.with_outline_normals(st.commit())
	return _rocks[radius]


## An icosahedron cut once into 80 triangles, on the unit ball. Fills `points`; returns the corners of each
## triangle, anticlockwise from outside.
static func _ball(points: Array[Vector3]) -> Array[Vector3i]:
	var t := (1.0 + sqrt(5.0)) / 2.0
	for p: Vector3 in [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0), Vector3(0, -1, t),
			Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t), Vector3(t, 0, -1), Vector3(t, 0, 1),
			Vector3(-t, 0, -1), Vector3(-t, 0, 1)]:
		points.append(p.normalized())
	var middles: Dictionary = {}
	var middle := func(a: int, b: int) -> int:
		var key := Vector2i(mini(a, b), maxi(a, b))
		if not middles.has(key):
			middles[key] = points.size()
			points.append((points[a] + points[b]).normalized())
		return middles[key]
	var faces: Array[Vector3i] = []
	for f: Vector3i in [Vector3i(0, 11, 5), Vector3i(0, 5, 1), Vector3i(0, 1, 7), Vector3i(0, 7, 10),
			Vector3i(0, 10, 11), Vector3i(1, 5, 9), Vector3i(5, 11, 4), Vector3i(11, 10, 2), Vector3i(10, 7, 6),
			Vector3i(7, 1, 8), Vector3i(3, 9, 4), Vector3i(3, 4, 2), Vector3i(3, 2, 6), Vector3i(3, 6, 8),
			Vector3i(3, 8, 9), Vector3i(4, 9, 5), Vector3i(2, 4, 11), Vector3i(6, 2, 10), Vector3i(8, 6, 7),
			Vector3i(9, 8, 1)]:
		var ab: int = middle.call(f.x, f.y)
		var bc: int = middle.call(f.y, f.z)
		var ca: int = middle.call(f.z, f.x)
		faces.append_array([Vector3i(f.x, ab, ca), Vector3i(f.y, bc, ab), Vector3i(f.z, ca, bc), Vector3i(ab, bc, ca)])
	return faces
