extends RefCounted
## Client: what lies over the ground of the Barren Fields and takes no part in the game: dead weeds along the fences
## and tracks, reeds in the dry canal, stones turned up by the plough, thistles and flattened straw, and the fallen
## wires of the poles. Where each lies the planet's generator tells (Layout.notes "bf_drifts" and "bf_wires",
## barren_fields_plan.gd); only the look is here.

const Plan := preload("barren_fields_plan.gd")
const Drift := preload("barren_fields_drift.gdshader")
const MODELS := "res://mods/core/models/barren_fields/%s.glb"
## The models of every kind, and how far each swings in the wind.
const KINDS := {
	Plan.WEEDS: [["weed_a", "weed_b"], 1.0],
	Plan.REEDS: [["reed"], 1.4],
	Plan.STONES: [["stone_a", "stone_b"], 0.0],
	Plan.THISTLE: [["thistle", "weed_a"], 0.6],
	Plan.STRAW: [["straw"], 0.0],
}
## Drawn in squares this wide, out to this far.
const SQUARE := 50.0
const SEEN := 95.0
const WIRE := Color(0.05, 0.045, 0.042)


static func register(api: ModApi, planet: String) -> void:
	api.on("level.dressed", func(ctx: Dictionary) -> void:
		if PlanetDef.current == null or PlanetDef.current.id != planet:
			return
		var level: Level = ctx.level
		if level.layout == null:
			return
		var holder := Node3D.new()
		holder.name = "BarrenGround"
		level.add_child(holder)
		_drifts(holder, level)
		_wires(holder, level.layout.notes.get("bf_wires", [])))


static func _mesh(name: String) -> Mesh:
	var scene: Node = (load(MODELS % name) as PackedScene).instantiate()
	var found := scene.find_children("*", "MeshInstance3D", true, false)
	var mesh := (found[0] as MeshInstance3D).mesh
	scene.free()
	return mesh


static func _drifts(holder: Node3D, level: Level) -> void:
	var layout := level.layout
	var rng := RandomNumberGenerator.new()
	rng.seed = 911
	# [square, model name] -> transforms
	var squares := {}
	for d: Array in layout.notes.get("bf_drifts", []):
		var kind: int = d[5]
		var names: Array = KINDS[kind][0]
		var along := Vector2.from_angle(d[4])
		for i in int(d[6]):
			var u := rng.randf_range(-1.0, 1.0)
			var v := rng.randf_range(-1.0, 1.0) * sqrt(1.0 - u * u)
			var at := Vector2(d[0], d[1]) + along * (u * float(d[2])) + along.orthogonal() * (v * float(d[3]))
			var y := layout.terrain_at(at.x, at.y)
			# Nothing grows out of a roof or a rock.
			if level.height_at(at.x, at.y) > y + 0.3:
				continue
			var name: String = names[rng.randi() % names.size()]
			var size := rng.randf_range(0.65, 1.35) * (1.0 - 0.3 * absf(u))
			var turned := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(size, size, size))
			var key := [Vector2i(floori(at.x / SQUARE), floori(at.y / SQUARE)), name]
			squares.get_or_add(key, []).append(Transform3D(turned, Vector3(at.x, y, at.y)))
	var meshes := {}
	var materials := {}
	for kind: int in KINDS:
		for name: String in KINDS[kind][0]:
			if materials.has(name):
				continue
			var material := ShaderMaterial.new()
			material.shader = Drift
			material.set_shader_parameter("swing", KINDS[kind][1])
			materials[name] = material
			meshes[name] = _mesh(name)
	for key: Array in squares:
		var list: Array = squares[key]
		var middle := Vector3((key[0].x + 0.5) * SQUARE, 0.0, (key[0].y + 0.5) * SQUARE)
		middle.y = (list[0] as Transform3D).origin.y
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = meshes[key[1]]
		multi.instance_count = list.size()
		for i in list.size():
			var t: Transform3D = list[i]
			t.origin -= middle
			multi.set_instance_transform(i, t)
		var drawn := MultiMeshInstance3D.new()
		drawn.multimesh = multi
		drawn.material_override = materials[key[1]]
		drawn.position = middle
		drawn.visibility_range_end = SEEN + SQUARE * 0.7
		drawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(drawn)


## Two wires from pole to pole, sagging; a broken one runs from its pole to the ground.
static func _wires(holder: Node3D, wires: Array) -> void:
	if wires.is_empty():
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for w: Array in wires:
		var from: Vector3 = w[0]
		var to: Vector3 = w[1]
		var broken: bool = w[2]
		var side := Vector3(to.z - from.z, 0.0, from.x - to.x).normalized()
		var sag := 0.3 if broken else 0.75
		for off: float in [-0.75, 0.75]:
			var a := from + side * off
			var b := to + side * (off * (0.2 if broken else 1.0))
			var last := a
			for k in range(1, 9):
				var t := k / 8.0
				var p := a.lerp(b, t)
				p.y -= sin(t * PI) * sag
				if broken:
					# It hangs steeply from the pole and lies the last of the way.
					p.y = lerpf(a.y, b.y, minf(sqrt(t) * 1.15, 1.0))
				_stick(st, last, p, 0.022)
				last = p
	var drawn := MeshInstance3D.new()
	drawn.mesh = st.commit()
	var material := StandardMaterial3D.new()
	material.albedo_color = WIRE
	material.roughness = 0.7
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	drawn.material_override = material
	drawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	drawn.visibility_range_end = 0.0
	holder.add_child(drawn)


static func _stick(st: SurfaceTool, a: Vector3, b: Vector3, r: float) -> void:
	var dir := (b - a).normalized()
	var u := dir.cross(Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT).normalized()
	var v := dir.cross(u)
	var ring: Array[Vector3] = [u * r, (-u * 0.5 + v * 0.87) * r, (-u * 0.5 - v * 0.87) * r]
	for k in 3:
		var p := ring[k]
		var q := ring[(k + 1) % 3]
		var n := (p + q).normalized()
		for corner: Vector3 in [a + p, b + p, b + q, a + p, b + q, a + q]:
			st.set_normal(n)
			st.add_vertex(corner)
