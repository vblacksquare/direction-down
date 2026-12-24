extends RefCounted
## The windows of the last city (planet_native_city.gd) go dark one after another for as long as the party is on the
## planet, and nearly all of them when its keeper falls. Client only, and worked out from the run's clock and the
## level's beginning, so everybody sees the same windows.
##
## A window is any surface of a model with the material "nc_window" (the pieces and the far scenery of
## tools/blender/city_blocks.py, or a mod's), and what it lights round itself any surface with "nc_glow" (soft
## cards, vertex colour: red the same as its window's, green the brightness); both go out together, and so do the
## smoke of a roof ("nc_smoke") and the light in a puddle ("nc_puddle"). "nc_goods" is what people left in the
## streets: the washing swings in the wind.

const MATERIAL := "nc_window"
const GLOW := "nc_glow"
const SMOKE := "nc_smoke"
const PUDDLE := "nc_puddle"
const GOODS := "nc_goods"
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
	const GlowShader := preload("city_glow.gdshader")
	const SmokeShader := preload("city_smoke.gdshader")
	const PuddleShader := preload("city_puddle.gdshader")
	const GoodsShader := preload("city_goods.gdshader")
	var planet := ""
	## Name of a model's material -> what is drawn with it.
	var _own: Dictionary = {}
	var _level: Level
	var _shown := -1.0
	var _mourned := 0.0

	func take(ctx: Dictionary) -> void:
		var level: Level = ctx.level
		if PlanetDef.current == null or PlanetDef.current.id != planet:
			return
		if _own.is_empty():
			var shaders := {Lights.MATERIAL: WindowShader, Lights.GLOW: GlowShader, Lights.SMOKE: SmokeShader,
				Lights.PUDDLE: PuddleShader, Lights.GOODS: GoodsShader}
			for name: String in shaders:
				var made := ShaderMaterial.new()
				made.shader = shaders[name]
				_own[name] = made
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
				var name := material.resource_name if material else ""
				if _own.has(name):
					mesh.surface_set_material(i, _own[name])
					# Nothing small casts a shadow: each cascade of the sun would draw it all over again.
					(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	func tick(ctx: Dictionary) -> void:
		if _own.is_empty() or not is_instance_valid(_level):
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
			for name: String in _own:
				(_own[name] as ShaderMaterial).set_shader_parameter("gone", share)
