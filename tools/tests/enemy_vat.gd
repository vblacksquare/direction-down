extends Node
## A client loads the animation of its planet's bosses only (EnemyView._unloaded), and that of another the moment one
## shows up or the planet is flown to. Exits with code 1 if a check fails.
##
## Usage: tools/tests/run_all.sh enemy_vat

var _failed := 0


func _ready() -> void:
	Mods.load_all("server")
	var world := World.new()
	add_child(world)
	world.setup_server(1)
	world.set_physics_process(false)
	var view := EnemyView.new()
	add_child(view)
	view.set_process(false)
	view.setup(true, world.level)
	var defs := view.types()
	var away: Array = view._unloaded.keys()
	_check("some boss waits elsewhere", away.is_empty(), false)
	_check("only bosses are left out", away.all(func(t: int) -> bool: return not defs[t].boss.is_empty()), true)
	_check("... and none of this planet's", away.any(func(t: int) -> bool: return EnemyView.comes_to(defs[t], PlanetDef.current)), false)

	var here: PlanetDef = PlanetDef.current
	# One that some planet names: a boss whose planet is not here yet has nowhere to be flown to.
	var boss: int = away.filter(func(t: int) -> bool: return Content.planets.values().any(
		func(p: PlanetDef) -> bool: return defs[t].id in p.bosses))[0]
	var placeholders := func() -> int:
		var n := 0
		for layer: MultiMeshInstance3D in [view._layers[boss], view._burn_layers[boss]]:
			for surface in layer.multimesh.mesh.get_surface_count():
				var mat := layer.multimesh.mesh.surface_get_material(surface) as ShaderMaterial
				if mat and mat.get_shader_parameter("vat_texture") == view._no_frames:
					n += 1
		return n
	_check("its materials wait for the animation", placeholders.call() > 0, true)
	for id: String in Content.planets:
		if defs[boss].id in (Content.planets[id] as PlanetDef).bosses:
			PlanetDef.current = Content.planets[id]
	view.level_changed(world.level)
	_check("flying there loads it", view._unloaded.has(boss), false)
	_check("... into every material", placeholders.call(), 0)
	PlanetDef.current = here
	print("[test] enemy_vat: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check(what: String, got: Variant, want: Variant) -> void:
	if got != want:
		_failed += 1
		printerr("[test] enemy_vat FAILED: %s: got %s, want %s" % [what, str(got).left(300), str(want).left(300)])
