extends Node
## The card of an item just picked up is as tall as what it says, from its first frame on: with a long text first, with
## a long one after a short one, on a large and on a small canvas. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/pickup_card.gd

const DT := 1.0 / 60.0
## Pixels no card may be taller than.
const TALLEST := 150.0

var _failed := 0
var _world: World


func _ready() -> void:
	TranslationServer.set_locale("ru")
	InputSetup.apply()
	Mods.load_all("client")
	UiTheme.install()
	_run.call_deferred()


func _run() -> void:
	var long := _item(func(text: String) -> bool: return text.length() > 75)
	var short := _item(func(text: String) -> bool: return text.length() > 3 and text.length() < 25)
	for canvas: Vector2i in [Vector2i(1355, 762), Vector2i(1152, 648), Vector2i(960, 540)]:
		get_window().size = canvas
		get_window().content_scale_size = canvas
		for order: Array in [[long], [short, long], [long, short], [long, long]]:
			_setup_world()
			await get_tree().process_frame
			for def: ItemDef in order:
				await _take(def, "%dx%d, %s" % [canvas.x, canvas.y, " then ".join(order.map(func(d: ItemDef) -> String:
					return d.id))])
			_world.free()
	print("[test] pickup_card: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## Picks one up and looks at the card in every one of its first frames.
func _take(def: ItemDef, about: String) -> void:
	var card: Control = _world.hud._pickup
	_world.hud.pickup(def)
	for frame in 4:
		var most := card.get_combined_minimum_size().y
		if card.size.y > TALLEST or card.size.y > most + 1.0:
			_failed += 1
			print("  FAIL %s: %s's card is %d px tall in frame %d, its content %d" % [about, def.id, card.size.y, frame, most])
			return
		_world.hud._process(DT)
		await get_tree().process_frame


func _item(fits: Callable) -> ItemDef:
	for def: ItemDef in Content.items.values():
		if fits.call(Describe.short(def, 1)):
			return def
	return null


func _setup_world() -> void:
	_world = World.new()
	add_child(_world)
	_world.set_physics_process(false)
	_world.set_process(false)
	var me := Player.new()
	me.setup(_world, 1, "A", true, false)
	_world.add_child(me)
	me.set_process(false)
	_world.players[1] = me
	_world.local_player = me
	_world.hud = Hud.new()
	_world.add_child(_world.hud)
	_world.hud.world = _world
	_world.hud.set_process(false)
	_world.hud._process(DT)
