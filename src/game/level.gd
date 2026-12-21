class_name Level
extends Node3D
## Prototype level built from the run seed, identically on server and clients.
## Placeholder for the modular generator (hand-made pieces assembled by rules).

const HALF := 80.0
const WALL_HEIGHT := 8.0
## Height map resolution, metres per cell.
const HCELL := 0.5
const HSIZE := int(HALF * 2.0 / HCELL)

## [center: Vector3, size: Vector3] of every top surface chests can stand on.
var platforms: Array = []
## Top surface height per HCELL x HCELL cell (no overhangs: the level is boxes standing on the ground).
## Ground enemies use it instead of physics rays; outside the level it reads as wall.
var heights := PackedFloat32Array()
var _visuals := true


func build(run_seed: int, with_visuals: bool) -> void:
	_visuals = with_visuals
	var r := RandomNumberGenerator.new()
	r.seed = run_seed
	heights.resize(HSIZE * HSIZE)
	heights.fill(0.0)
	_box(Vector3(0.0, -0.5, 0.0), Vector3(HALF * 2.0, 1.0, HALF * 2.0), Palette.GROUND)
	for side in [-1.0, 1.0]:
		_box(Vector3(side * (HALF + 0.5), WALL_HEIGHT * 0.5, 0.0), Vector3(1.0, WALL_HEIGHT, HALF * 2.0), Palette.ROCK)
		_box(Vector3(0.0, WALL_HEIGHT * 0.5, side * (HALF + 0.5)), Vector3(HALF * 2.0, WALL_HEIGHT, 1.0), Palette.ROCK)
	for i in 45:
		var size := Vector3(r.randf_range(2.0, 9.0), r.randf_range(0.6, 4.5), r.randf_range(2.0, 9.0))
		var c := Vector3(r.randf_range(-HALF + 6.0, HALF - 6.0), size.y * 0.5, r.randf_range(-HALF + 6.0, HALF - 6.0))
		if Vector2(c.x, c.z).length() < 10.0:
			continue
		_box(c, size, Palette.ROCK if r.randf() < 0.7 else Palette.ROCK_DARK)
		platforms.append([c + Vector3(0.0, size.y * 0.5, 0.0), size])
	if _visuals:
		# Bioluminescent crystals: light comes from emissive materials, not from real lights.
		for i in 30:
			var h := r.randf_range(1.0, 4.0)
			var p := Vector3(r.randf_range(-HALF + 2.0, HALF - 2.0), h * 0.5, r.randf_range(-HALF + 2.0, HALF - 2.0))
			_glow_pillar(p, Vector3(0.25, h, 0.25), Palette.FAUNA if r.randf() < 0.6 else Palette.FAUNA_ALT)
		_environment()


func player_spawn_point(r: RandomNumberGenerator) -> Vector3:
	return Vector3(r.randf_range(-4.0, 4.0), 0.1, r.randf_range(-4.0, 4.0))


## Ground or platform top; a third of chests go up on platforms ("secrets on height").
func chest_point(r: RandomNumberGenerator) -> Vector3:
	if not platforms.is_empty() and r.randf() < 0.35:
		var pl: Array = platforms[r.randi() % platforms.size()]
		return pl[0]
	return Vector3(r.randf_range(-HALF + 5.0, HALF - 5.0), 0.0, r.randf_range(-HALF + 5.0, HALF - 5.0))


## Surface height under (x, z); WALL_HEIGHT outside the level.
func height_at(x: float, z: float) -> float:
	var cx := floori((x + HALF) / HCELL)
	var cz := floori((z + HALF) / HCELL)
	if cx < 0 or cz < 0 or cx >= HSIZE or cz >= HSIZE:
		return WALL_HEIGHT
	return heights[cz * HSIZE + cx]


func clamp_inside(p: Vector3, margin: float = 3.0) -> Vector3:
	return Vector3(clampf(p.x, -HALF + margin, HALF - margin), p.y, clampf(p.z, -HALF + margin, HALF - margin))


func _box(center: Vector3, size: Vector3, color: Color) -> void:
	_rasterize(center, size)
	var body := StaticBody3D.new()
	body.position = center
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	if _visuals:
		var mesh := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		mesh.mesh = bm
		mesh.material_override = Palette.level(color)
		body.add_child(mesh)
	add_child(body)


## Writes the box top into every height cell whose centre lies inside the box footprint.
func _rasterize(center: Vector3, size: Vector3) -> void:
	var top := center.y + size.y * 0.5
	var x0 := maxi(ceili((center.x - size.x * 0.5 + HALF) / HCELL - 0.5), 0)
	var x1 := mini(floori((center.x + size.x * 0.5 + HALF) / HCELL - 0.5), HSIZE - 1)
	var z0 := maxi(ceili((center.z - size.z * 0.5 + HALF) / HCELL - 0.5), 0)
	var z1 := mini(floori((center.z + size.z * 0.5 + HALF) / HCELL - 0.5), HSIZE - 1)
	for z in range(z0, z1 + 1):
		for x in range(x0, x1 + 1):
			var k := z * HSIZE + x
			heights[k] = maxf(heights[k], top)


func _glow_pillar(center: Vector3, size: Vector3, color: Color) -> void:
	var mesh := MeshInstance3D.new()
	var prism := PrismMesh.new()
	prism.size = size
	mesh.mesh = prism
	mesh.position = center
	mesh.material_override = Palette.glow(color, 2.5)
	add_child(mesh)
	Sfx.loop("amb_pillar", mesh)


func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Palette.SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Palette.AMBIENT
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.9
	env.glow_bloom = 0.15
	env.fog_enabled = true
	env.fog_light_color = Palette.FOG
	env.fog_density = 0.012
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.3, 0.45, 1.0)
	moon.light_energy = 2.0
	moon.rotation = Vector3(deg_to_rad(-55.0), deg_to_rad(35.0), 0.0)
	add_child(moon)
	# A warm magenta light from the other side: with the cel shading, every form gets a cold lit side
	# and a warm one, with a hard edge between them.
	var back := DirectionalLight3D.new()
	back.light_color = Color(1.0, 0.35, 0.45)
	back.light_energy = 1.3
	back.rotation = Vector3(deg_to_rad(-40.0), deg_to_rad(215.0), 0.0)
	add_child(back)
