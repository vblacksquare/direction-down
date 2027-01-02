extends Node
## Main menu and character selection: dragging turns the hero until the choice is locked in, a lock starts the
## game once, a failure lets the player choose again, the stage is gone while the menu is hidden, and the
## panels fit the window at several sizes. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/menu.gd
## --dump-layout prints the rectangle of every visible control, to look at the layout without a window.

const SIZES: Array[Vector2i] = [Vector2i(1152, 648), Vector2i(1536, 648), Vector2i(1152, 864)]

var _failed := 0
var _plays: Array = []
var _joins: Array = []


func _ready() -> void:
	TranslationServer.set_locale("ru")
	UiTheme.install()
	Mods.load_all("client")
	_run()


func _run() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	Net.args["character"] = "hex"  # as remembered from the last game
	var menu := MainMenu.new()
	layer.add_child(menu)
	menu.play_requested.connect(func(n: String) -> void: _plays.append(n))
	menu.connect_requested.connect(func(_n: String, a: String) -> void: _joins.append(a))
	await _frames(3)
	_check_column()
	_check("the menu has its stage", menu.stage != null and menu.stage.hero != null, true)
	_check("the stage's camera is current", get_viewport().get_camera_3d() == menu.stage.camera, true)
	_check("the remembered character stands on the stage", _on_stage(menu.stage), ["hex", true])
	menu.show_select()
	_check("... and in the selection", _on_stage(menu.stage), ["hex", true])
	# Chosen elsewhere meanwhile (the lobby): the selection follows.
	menu.show_home()
	Net.args["character"] = "navij"
	menu.show_select()
	_check("the selection shows the latest choice", [_on_stage(menu.stage), menu.select._chosen.id],
		[["navij", false], "navij"])

	for size in SIZES:
		get_window().size = size
		get_window().content_scale_size = Vector2i.ZERO
		menu.show_home()
		menu._join_row.visible = true
		await _frames(3)
		_check_layout("home %s" % size, menu._home, menu.get_viewport_rect())
		menu._join_row.visible = false
		menu.show_select()
		await _frames(3)
		for id: String in menu.select._ids:
			menu.select.pick(id)
			await _frames(3)
			_check_layout("select %s %s" % [id, size], menu.select, menu.get_viewport_rect())

	var select := menu.select
	var first: String = select._ids[0]
	var second: String = select._ids[1]
	(select._cards[second] as Button).pressed.emit()
	_check("a card picks its character", Net.arg("character"), second)
	(select._cards[first] as Button).pressed.emit()
	_check("... and the other one", Net.arg("character"), first)

	for id: String in select._ids:
		_check("%s has a portrait on the card" % id, (select._cards[id] as Button).has_node("Portrait"), true)
	_check("a hero without a picture has none", HudStyle.portrait(CharacterDef.new({"id": "nobody"}, "core"), 60.0), null)

	var before := menu.stage.yaw()
	_drag(select, 120.0)
	_check("dragging right turns the hero right", menu.stage.yaw() > before + 0.5, true)
	await _frames(5)
	var at := menu.stage._target_distance
	select._on_view_input(_button(MOUSE_BUTTON_WHEEL_UP, true))
	_check("the wheel comes closer", menu.stage._target_distance < at, true)
	for what: String in ["attack", "throw", "cast"]:
		menu.stage.preview(what)
		await _frames(10)
	await _check_throw(menu.stage, first)

	select.lock_in()
	select.lock_in()
	_check("the choice is locked", select.is_locked, true)
	select.pick(second)
	_check("a locked choice can't change", Net.arg("character"), first)
	await get_tree().create_timer(0.7).timeout  # by time: headless frames are very short
	before = menu.stage.yaw()
	_drag(select, 120.0)
	_check("a locked hero can't be turned", absf(angle_difference(menu.stage.yaw(), before)) < 0.05, true)
	_check("... and faces the camera", absf(angle_difference(menu.stage.yaw(), MenuStage.REST_YAW)) < 0.1, true)
	await get_tree().create_timer(CharacterSelect.LOCK_TIME + 0.2).timeout
	_check("the lock starts the game once", _plays.size(), 1)

	menu.set_failure("no server")
	_check("a failure unlocks the choice", select.is_locked, false)
	menu.show_select("example.test:1")
	select.lock_in()
	select.unlock()
	await get_tree().create_timer(CharacterSelect.LOCK_TIME + 0.2).timeout
	_check("a cancelled lock starts nothing", _joins.size(), 0)
	select.lock_in()
	await get_tree().create_timer(CharacterSelect.LOCK_TIME + 0.2).timeout
	_check("connecting goes to the address", _joins, ["example.test:1"])

	layer.visible = false
	_check("a hidden menu has no stage", menu.stage == null and get_viewport().get_camera_3d() == null, true)
	Net.args["character"] = "hex"
	layer.visible = true
	menu.show_home()
	await _frames(2)
	_check("the stage is back with the menu", menu.stage != null and menu.select.stage == menu.stage, true)
	_check("... with the chosen character on it", _on_stage(menu.stage), ["hex", true])
	await _check_vista(menu.stage)
	print("[test] menu: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## A text that wraps and has not been laid out yet has no width: it must not claim a line for every letter.
func _check_column() -> void:
	var column := MenuColumn.new()
	var text := Label.new()
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.text = "Прошлый забег: победа · Ruda · планет: 3 · 27:59"
	column.add_child(text)
	add_child(column)
	text.size = Vector2.ZERO
	_check("a line that was never laid out is measured as one line", column.measure(388.0) < 40.0, true)
	column.free()


## The far pieces come once they are read, stand still with motion in menus off, and give way to a mod's own scene.
func _check_vista(stage: MenuStage) -> void:
	var vista := stage._vista
	for i in 600:
		if vista.settled():
			break
		await get_tree().process_frame
	_check("the far pieces stand behind the menu", [vista.settled(), vista.get_node_or_null("Window") != null], [true, true])
	Settings.values.menu_motion = false
	await _frames(2)
	var at := vista._drift
	await _frames(5)
	_check("... and nothing creeps with motion in menus off", vista._drift, at)
	Settings.values.menu_motion = true
	stage.replace_scene(Node3D.new(), true)
	_check("a mod's scene takes their place", vista.is_visible_in_tree(), false)


## The throw shown off runs on two clocks: its own and that of the hand bringing the spear back. After a long frame the
## first is ahead and takes the spear while the hand is still coming.
func _check_throw(stage: MenuStage, character: String) -> void:
	stage.show_model(Models.PLAYER)
	stage.show_character(character)
	await _frames(2)
	stage.preview("throw")
	stage._thrown.custom_step(ThrowLayer.RELEASE + MenuStage.THROW_AWAY + MenuStage.BRING_BACK + 0.01)
	var back := stage._return
	_check("the spear is taken while a hand still brings it", [is_instance_valid(back),
		is_instance_valid(back) and not back.stowed()], [true, true])
	await _frames(3)
	var errors := 0
	if is_instance_valid(back):
		var at := back.hand.global_transform
		await get_tree().create_timer(0.3).timeout
		errors = int(is_instance_valid(back) and back.hand.global_transform == at)
	_check("... and the hand goes on without it", errors, 0)
	await get_tree().create_timer(MenuStage.BRING_BACK + GhostReturn.FADE).timeout
	_check("... and is gone when done", is_instance_valid(back), false)


## [the character whose model stands there, whether it walks on a rig].
func _on_stage(stage: MenuStage) -> Array:
	for id: String in Content.characters:
		if Models.path_of(id) == stage._model_path:
			return [id, stage.rig != null]
	return [stage._model_path, stage.rig != null]


func _drag(select: CharacterSelect, pixels: float) -> void:
	select._on_view_input(_button(MOUSE_BUTTON_LEFT, true))
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(pixels, 0.0)
	select._on_view_input(motion)
	select._on_view_input(_button(MOUSE_BUTTON_LEFT, false))


func _button(index: MouseButton, down: bool) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = index
	e.pressed = down
	return e


## Every block of the page is on screen, and no two of them overlap (backgrounds aside).
func _check_layout(what: String, page: Control, screen: Rect2) -> void:
	var blocks: Array[Control] = []
	for child in page.get_children():
		if child is Control and child.visible and not child is InkPanel and child.name != "View":
			blocks.append(child)
	var bad: PackedStringArray = []
	for i in blocks.size():
		var r := blocks[i].get_global_rect()
		if not screen.grow(0.5).encloses(r):
			bad.append("%s off screen %s" % [blocks[i].name, r])
		for j in range(i + 1, blocks.size()):
			if r.grow(-0.5).intersects(blocks[j].get_global_rect()):
				bad.append("%s over %s" % [blocks[i].name, blocks[j].name])
	for scroll: ScrollContainer in page.find_children("*", "ScrollContainer", true, false):
		if scroll.get_window() != page.get_window():
			continue  # the list of a closed drop-down, such as the kit and skin pickers
		var content := scroll.get_child(0) as Control
		if content.size.y > scroll.size.y + 0.5:
			print("  note  %s: %s scrolls (%d of %d px)" % [what, scroll.get_parent().name, scroll.size.y, content.size.y])
	_check("%s fits" % what, ", ".join(bad), "")
	if "--dump-layout" in OS.get_cmdline_user_args():
		for c: Control in page.find_children("*", "Control", true, false):
			if c.is_visible_in_tree():
				var text: String = str(c.get("text")) if c.get("text") != null else ""
				print("LAYOUT ", JSON.stringify([what, c.get_class(), text, c.global_position.x, c.global_position.y,
					c.size.x, c.size.y, c.get_theme_font_size("font_size")]))


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
