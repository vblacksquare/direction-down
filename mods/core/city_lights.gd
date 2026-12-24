extends RefCounted
## The windows of the last city (planet_native_city.gd) go dark one after another for as long as the party is on the
## planet, and nearly all of them when its keeper falls. Client only, and worked out from the run's clock and the
## level's beginning, so everybody sees the same windows.
##
## A window is any surface of a model with the material "nc_window" (the pieces and the far scenery of
## tools/blender/city_blocks.py, or a mod's).

const MATERIAL := "nc_window"
## The share dark when the ship lands, the share the city is left with, and the seconds from one to the other.
const AT_LANDING := 0.16
const AT_LAST := 0.88
const SECONDS := 600.0
## The share dark once the keeper has fallen, and the seconds that takes.
const MOURNING := 0.975
const MOURNING_SECONDS := 8.0


static func register(api: ModApi, planet: String) -> void:
	var lights := _Lights.new()
	lights.planet = planet
	# Lambdas, not the methods themselves: a method's callable would not keep the object alive.
	api.on("level.dressed", func(ctx: Dictionary) -> void: lights.take(ctx))
	api.on("client.tick", func(ctx: Dictionary) -> void: lights.tick(ctx))


## The share of the windows dark `seconds` after the landing.
static func gone(seconds: float) -> float:
	return lerpf(AT_LANDING, AT_LAST, clampf(seconds / SECONDS, 0.0, 1.0))


class _Lights:
	extends RefCounted
	const Lights := preload("city_lights.gd")
	const WindowShader := preload("city_window.gdshader")
	var planet := ""
	var _glass: ShaderMaterial
	var _level: Level
	var _shown := -1.0
	var _mourned := 0.0

	func take(ctx: Dictionary) -> void:
		var level: Level = ctx.level
		if PlanetDef.current == null or PlanetDef.current.id != planet:
			return
		if _glass == null:
			_glass = ShaderMaterial.new()
			_glass.shader = WindowShader
		_level = level
		_shown = -1.0
		_mourned = 0.0
		var done := {}
		for node: Node in level.find_children("*", "GeometryInstance3D", true, false):
			var mesh: Mesh = null
			if node is MeshInstance3D:
				mesh = (node as MeshInstance3D).mesh
			elif node is MultiMeshInstance3D and (node as MultiMeshInstance3D).multimesh:
				mesh = (node as MultiMeshInstance3D).multimesh.mesh
			if mesh == null or done.has(mesh):
				continue
			done[mesh] = true
			for i in mesh.get_surface_count():
				var material := mesh.surface_get_material(i)
				if material and material.resource_name == Lights.MATERIAL:
					mesh.surface_set_material(i, _glass)

	func tick(ctx: Dictionary) -> void:
		if _glass == null or not is_instance_valid(_level):
			return
		var world: World = ctx.world
		var since := world.run_time - float(world.level_info().get("time", 0.0))
		var share := Lights.gone(since)
		# Its keeper has fallen: nobody is left to light a lamp.
		if world.boss_state().get("stage", "") == "dead":
			_mourned = minf(_mourned + float(ctx.delta) / Lights.MOURNING_SECONDS, 1.0)
		share = lerpf(share, Lights.MOURNING, _mourned)
		if absf(share - _shown) > 0.001:
			_shown = share
			_glass.set_shader_parameter("gone", share)
