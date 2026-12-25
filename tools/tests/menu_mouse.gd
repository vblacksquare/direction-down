extends Node
## The cursor stays free in the in-game menu and its settings: neither the wheel, whose turns pass through a menu to the
## match, nor a click there gives the mouse back to the match; a click on the match itself does.
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/menu_mouse.gd

var _world: World
var _failed := 0
## What came through to the match: button -> whether it would have caught the mouse.
var _came: Dictionary = {}


func _ready() -> void:
	UiTheme.install()
	InputSetup.apply()
	Mods.load_all("client")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)
	await get_tree().physics_frame
	Net.accepted_peers[1] = "Me"
	_world.local_player = _world._create_player(1, "Me", true, Vector3(0.0, 50.0, 0.0))
	_world.hud = Hud.new()
	add_child(_world.hud)
	_world.hud.world = _world
	_world.hud.set_process(false)

	await _press_all()
	_check("on the match a click catches the mouse, the wheel does not", _came, {1: true, 4: false, 5: false})
	_world.local_player.sheet_open = true
	await _press_all()
	_check("not on the open sheet", true in _came.values(), false)
	_world.local_player.sheet_open = false

	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	var menu := GameMenu.new()
	menu.world = _world
	layer.add_child(menu)
	_world.hud.menu_open = true
	menu.open_settings()
	await get_tree().process_frame
	await _press_all()
	_check("the wheel comes through the settings, a click does not", _came.keys(), [4, 5])
	_check("... and does not catch the mouse", true in _came.values(), false)
	layer.queue_free()
	await get_tree().process_frame
	await _press_all()
	_check("nor does a click past a menu", _came.get(1), false)
	_world.hud.menu_open = false
	await _press_all()
	_check("the menu closed: a click catches it again", _came.get(1), true)
	print("[test] menu_mouse: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		_came[int(event.button_index)] = InputCapture.catches(event, _world)


## A click and a turn of the wheel each way in the middle of the screen, at the end of whatever list is there.
func _press_all() -> void:
	_came.clear()
	for button: MouseButton in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		for down: bool in [true, false]:
			var e := InputEventMouseButton.new()
			e.button_index = button
			e.pressed = down
			e.position = Vector2(get_viewport().get_visible_rect().size.x - 12.0, 300.0)
			e.global_position = e.position
			get_viewport().push_input(e, true)
	await get_tree().process_frame


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
