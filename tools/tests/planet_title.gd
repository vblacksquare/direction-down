extends Node
## The name of the planet as a level begins (PlanetTitle): it comes once the loading screen goes, once a level, goes by
## itself, a mod's planet has its own, one without texts none, and a mod may change or cancel it.
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/planet_title.gd

var _failed := 0
var _world: World


func _ready() -> void:
	Mods.load_all("client")
	Mods._activate(ModInfo.from_file("res://tools/tests/mods/example_ice_planet/mod.json"))
	_world = World.new()
	_world.set_process(false)
	_world.set_physics_process(false)
	add_child(_world)
	_check_first()
	_check_mods()
	PlanetDef.current = null
	_world.free()
	print("[test] planet_title: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_first() -> void:
	PlanetDef.current = null
	_world.loading_level = true
	_world.loading_screen = LoadingScreen.new()
	_world.add_child(_world.loading_screen)
	_world._uncover()
	_check("nothing while the level loads", _titles().size(), 0)
	_world.loading_level = false
	_world._uncover()
	_world._uncover()  # as in every frame
	_check("it comes once, as the loading screen goes", _titles().size(), 1)
	var shown: PlanetTitle = _titles()[0]
	_check("the first planet has a name and a line", [shown.title.text, shown.line.text != "", "PLANET" in shown.line.text],
		["ТИХИЕ РАВНИНЫ", true, false])
	_check("it is not there at once", shown.title.modulate.a, 0.0)
	shown.advance(PlanetTitle.LINE_AT)
	_check("the name comes before the line", [shown.title.modulate.a > 0.5, shown.line.modulate.a], [true, 0.0])
	shown.advance(PlanetTitle.COME)
	_check("then both are there", [shown.title.modulate.a, shown.line.modulate.a, shown._box.modulate.a], [1.0, 1.0, 1.0])
	shown.advance(PlanetTitle.GO_AT)
	_check("and it goes by itself", [shown._box.modulate.a, shown.is_queued_for_deletion()], [0.0, true])
	shown.free()


func _check_mods() -> void:
	PlanetDef.current = Content.planets.ice
	var shown := PlanetTitle.announce(_world)
	_check("a mod's planet has its own", [shown.title.text, shown.line.text != ""], ["СТЫНЬ", true])
	shown.free()
	PlanetDef.current = PlanetDef.new({"id": "nameless"})
	_check("one without texts is not announced", PlanetTitle.announce(_world), null)
	var change := func(ctx: Dictionary) -> void:
		ctx.title = "Other " + ctx.planet
		ctx.line = ""
	Hooks.on("planet.title", change)
	shown = PlanetTitle.announce(_world)
	_check("a mod names it", [shown.title.text, shown.line.text], ["OTHER NAMELESS", ""])
	shown.free()
	Hooks.off("planet.title", change)
	PlanetDef.current = null
	var cancel := func(ctx: Dictionary) -> void: ctx.cancel = true
	Hooks.on("planet.title", cancel)
	_check("... or does it its own way", PlanetTitle.announce(_world), null)
	Hooks.off("planet.title", cancel)


func _titles() -> Array:
	return _world.get_children().filter(func(n: Node) -> bool: return n is PlanetTitle)


func _check(what: String, got: Variant, want: Variant) -> void:
	if got != want:
		_failed += 1
		print("[test] FAILED %s: got %s, want %s" % [what, got, want])
