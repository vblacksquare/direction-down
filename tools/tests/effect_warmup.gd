extends Node
## What first shows in a fight is prepared as the match loads (EffectWarmup): every shader an effect uses is drawn in
## view of its camera, icons and sounds are loaded, and it goes by itself. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/effect_warmup.gd

const WAIT := 2.0
## By file name, in src/client. Enemies' own shader has no file: they are counted.
const SHADERS := ["pickup_glow", "toon", "ghost_lightning", "blade_trail", "blade_cut", "ghost_slick", "slide_ward",
	"flames", "coils", "area_particles", "enemy_burn", "outline_burn", "ghost_splash", "ghost_trail",
	"precipitation", "rain_splash", "lightning", "hellfire", "ground_mark", "underwater_dim", "underwater_haze",
	"orbital_sight", "orbital_light", "void_fog"]

var _failed := 0


func _ready() -> void:
	Mods.load_all("client")
	Sfx.enabled = true
	var world := World.new()
	world.level = Level.new()
	world.enemy_view = EnemyView.new()
	world.add_child(world.enemy_view)
	world.enemy_view.setup(true, world.level)
	world.projectile_view = ProjectileView.new()
	world.add_child(world.projectile_view)
	world.projectile_view.setup(world.level)
	var flames := Flames.new()
	flames.name = "Flames"
	world.add_child(flames)
	var coils := Coils.new()
	coils.name = "Coils"
	world.add_child(coils)
	var layers := world.enemy_view.get_child_count() + world.projectile_view.get_child_count()
	var warmup := EffectWarmup.new()
	warmup.setup(world)
	add_child(warmup)
	for def in EffectWarmup._items():
		_check("icon of %s" % def.id, HudStyle._icons.has("%s/%s" % [def.mod_id, def.id]))
	for id in EffectWarmup._sounds():
		_check("sound '%s'" % id, Sfx._streams.has(id))
	for i in 4:
		await get_tree().process_frame
	_check("shares the world of the player", warmup.find_world_3d() == get_viewport().find_world_3d())
	var camera := warmup.get_camera_3d()
	var shaders := {}
	var crowds := 0
	for node: GeometryInstance3D in warmup.find_children("*", "GeometryInstance3D", true, false):
		if node is Label3D and not node.visible:
			continue  # the name of an item, shown from near only: its letters are in another label
		var middle := node.global_transform * node.get_aabb().get_center()
		if not node.is_visible_in_tree() or not camera.is_position_in_frustum(middle):
			_check("%s %s in view" % [node.get_class(), node.name], node is GPUParticles3D or node is CPUParticles3D)
			continue
		if node is MultiMeshInstance3D:
			crowds += 1
		for m in _materials(node):
			if m is ShaderMaterial:
				shaders[m.shader.resource_path.get_file().get_basename()] = true
	for name: String in SHADERS:
		_check("shader %s is drawn" % name, shaders.has(name))
	_check("every kind of enemy and shot is drawn", crowds >= layers)
	await get_tree().create_timer(WAIT).timeout
	_check("gone", not is_instance_valid(warmup))
	world.free()
	print("[test] effect_warmup: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _materials(node: GeometryInstance3D) -> Array[Material]:
	var out: Array[Material] = [node.material_override, node.material_overlay]
	var mesh: Mesh = null
	if node is MeshInstance3D:
		mesh = node.mesh
	elif node is MultiMeshInstance3D:
		mesh = node.multimesh.mesh
	if mesh:
		for i in mesh.get_surface_count():
			out.append(mesh.surface_get_material(i))
	return out


func _check(what: String, ok: bool) -> void:
	if not ok:
		_failed += 1
		print("[test] FAILED %s" % what)
