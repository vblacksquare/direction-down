extends RefCounted
## Client: the dust the wind has laid over the old floor under the landing of the Barren Fields and round it. None of
## it is higher than a foot's sole, so nothing here stops a walker; only the look is here.

const Drift := preload("barren_fields_drift.gdshader")
## Where the wind comes from, radians.
const WIND := 0.45
const DUST := Color(0.2, 0.158, 0.09)
const EDGE := Color(0.1, 0.078, 0.05)


static func build(holder: Node3D, level: Level) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 613
	var dust := SurfaceTool.new()
	dust.begin(Mesh.PRIMITIVE_TRIANGLES)
	_dust(dust, level, rng)
	var grains := ShaderMaterial.new()
	grains.shader = Drift
	grains.set_shader_parameter("swing", 0.0)
	grains.set_shader_parameter("ragged", true)
	var blown := MeshInstance3D.new()
	blown.mesh = dust.commit()
	blown.material_override = grains
	blown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(blown)


static func _ground(level: Level, p: Vector2, up: float) -> Vector3:
	return Vector3(p.x, level.layout.terrain_at(p.x, p.y) + up, p.y)


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	var n := (c - a).cross(b - a).normalized()
	if n.y < 0.0:
		n = -n
	for corner: Array in [[a, ca], [b, cb], [c, cc]]:
		st.set_color(corner[1])
		st.set_normal(n)
		st.add_vertex(corner[0])


## Tongues of dust the wind has drawn out, thick at the end it comes from.
static func _dust(st: SurfaceTool, level: Level, rng: RandomNumberGenerator) -> void:
	var down := Vector2.from_angle(WIND)
	var side := down.orthogonal()
	for k in 58:
		# The last of them lie over the floor itself, on the side the wind comes from.
		var p := (Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(6.5, 31.0) if k < 46
				else -down.rotated(rng.randf_range(-1.0, 1.0)) * rng.randf_range(4.5, 11.0))
		var long := rng.randf_range(1.0, 3.2)
		var wide := long * rng.randf_range(0.2, 0.34)
		var high := rng.randf_range(0.045, 0.085)
		if level.height_at(p.x, p.y) > level.layout.terrain_at(p.x, p.y) + 0.22:
			continue
		# Over the floor's stones it lies on their tops.
		var lift := 0.048 * clampf((12.5 - p.length()) / 2.0, 0.0, 1.0)
		var top := _ground(level, p - down * long * 0.35, high + lift)
		# A crown and a rim: between them the dust thins out to grains.
		var crown: Array[Vector3] = []
		var rim: Array[Vector3] = []
		for i in 14:
			var a := TAU * i / 14.0
			var ragged := 1.0 + rng.randf_range(-0.22, 0.22)
			var out := (down * cos(a) * long + side * sin(a) * wide) * ragged
			crown.append(_ground(level, p - down * long * 0.16 + out * 0.55, high * 0.66 + lift))
			rim.append(_ground(level, p + out * 1.15, 0.006 + lift))
		var mid := Color(DUST, 0.82)
		var edge := Color(DUST.lerp(EDGE, 0.25), 0.04)
		var peak := Color(DUST, 1.0)
		for i in 14:
			var j := (i + 1) % 14
			_tri(st, top, crown[i], crown[j], peak, mid, mid)
			_tri(st, crown[i], rim[i], rim[j], mid, edge, edge)
			_tri(st, crown[i], rim[j], crown[j], mid, edge, mid)
