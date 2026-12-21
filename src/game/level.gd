class_name Level
extends Node3D
## Prototype level built from the run seed, identically on server and clients.
## Placeholder for the modular generator (hand-made pieces assembled by rules).

const HALF := 80.0
const WALL_HEIGHT := 8.0

## [center: Vector3, size: Vector3] of every top surface chests can stand on.
var platforms: Array = []
var _visuals := true


func build(run_seed: int, with_visuals: bool) -> void:
	_visuals = with_visuals
	var r := RandomNumberGenerator.new()
	r.seed = run_seed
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


func clamp_inside(p: Vector3, margin: float = 3.0) -> Vector3:
	return Vector3(clampf(p.x, -HALF + margin, HALF - margin), p.y, clampf(p.z, -HALF + margin, HALF - margin))


func _box(center: Vector3, size: Vector3, color: Color) -> void:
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
		mesh.material_override = Palette.solid(color)
		body.add_child(mesh)
	add_child(body)


func _glow_pillar(center: Vector3, size: Vector3, color: Color) -> void:
	var mesh := MeshInstance3D.new()
	var prism := PrismMesh.new()
	prism.size = size
	mesh.mesh = prism
	mesh.position = center
	mesh.material_override = Palette.glow(color, 2.5)
	add_child(mesh)


func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Palette.SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Palette.AMBIENT
	env.ambient_light_energy = 1.4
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
	moon.light_color = Color(0.45, 0.5, 0.9)
	moon.light_energy = 0.8
	moon.rotation = Vector3(deg_to_rad(-55.0), deg_to_rad(35.0), 0.0)
	add_child(moon)
