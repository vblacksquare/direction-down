extends Node
## Client hooks: menu.ready lets a mod add a button to the main menu; client.event passes every server
## event, a mod's own kinds too, and can cancel the game's own effect. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/client_hooks.gd

var _frames := 0
var _failed := 0
var _events: Array = []


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("client")


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_check_menu()
	_check_events()
	print("[test] client_hooks: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_menu() -> void:
	var add_button := func(ctx: Dictionary) -> void:
		var b := Button.new()
		b.text = "TEST_MOD_BUTTON"
		(ctx.box as VBoxContainer).add_child(b)
	Hooks.on("menu.ready", add_button)
	var menu := MainMenu.new()
	add_child(menu)
	var texts := menu.find_children("*", "Button", true, false).map(func(b: Button) -> String: return b.text)
	_check("a mod adds a button to the main menu", "TEST_MOD_BUTTON" in texts, true)
	Hooks.off("menu.ready", add_button)
	menu.free()


func _check_events() -> void:
	var world := World.new()
	add_child(world)
	world.hud = Hud.new()
	world.add_child(world.hud)
	var toasts: Control = world.hud._toasts

	world._client_event(["died", "Bob"])
	_check("without handlers the game shows its event", toasts.get_child_count(), 1)

	Hooks.on("client.event", func(ctx: Dictionary) -> void: _events.append([ctx.kind, ctx.args]))
	world._client_event(["kill", Vector3(1, 2, 3)])
	_check("a mod gets the event's kind and values", _events.back(), ["kill", [Vector3(1, 2, 3)]])
	world._client_event(["test_mod_boom", 7])
	_check("... a mod's own kinds too", _events.back(), ["test_mod_boom", [7]])

	Hooks.on("client.event", func(ctx: Dictionary) -> void:
		if ctx.kind == "died":
			ctx.cancel = true, 1)
	world._client_event(["died", "Bob"])
	_check("a mod sees the event it cancels", _events.back(), ["died", ["Bob"]])
	_check("... and the game doesn't show it", toasts.get_child_count(), 1)
	world._client_event(["msg", multiplayer.get_unique_id(), "HUD_NOT_ENOUGH_GOLD"])
	_check("other events still show", toasts.get_child_count(), 2)

	var runs: Array = []
	var frames: Array = []
	Hooks.on("client.run_started", func(ctx: Dictionary) -> void: runs.append(ctx.joined))
	Hooks.on("client.tick", func(ctx: Dictionary) -> void: frames.append(ctx.delta))
	world._s_new_run()
	_check("the next run is announced", runs, [false])
	world._process(0.25)
	_check("a mod gets every frame", frames, [0.25])
	Hooks.clear()


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
