class_name MainMenu
extends Control
## Main menu over a 3D stage with the hero: Play (local server), Connect (IP:port), Servers, Items, Statistics, Mods,
## Settings, Quit.
## Play and Connect lead to the character selection; the game starts once a character is locked in.
## After joining comes the lobby (LobbyScreen).

signal play_requested(player_name: String)
signal connect_requested(player_name: String, address: String)
## Go on with the saved run on a local server.
signal continue_requested(player_name: String)

const COLUMN := 340.0
const LEFT := 72.0
## Where the title ends and the column of buttons starts, pixels from the top.
const TITLE_BOTTOM := 252.0
## Where the hero stands, metres right of the screen's centre: beside the buttons, or between the panels.
const SHIFT_HOME := 0.95
const SHIFT_SELECT := -0.1

var stage: MenuStage
var select: CharacterSelect
## The opening while it plays.
var intro: IntroScreen
var _home: Control
var _name: LineEdit
var _address: LineEdit
var _join_row: Control
var _play: Button
var _connect: Button
## Shown while there is a saved run: the button and what the save holds.
var _continue: Button
var _save_text: Label
var _status: Label
## Connect to this address after the lock; "" starts a local server.
var _join_address := ""


func _init() -> void:
	add_to_group(PadNav.GROUP)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_home = Control.new()
	_home.name = "Home"
	_home.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_home)
	_home.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := _build_home()

	select = CharacterSelect.new()
	select.name = "Select"
	select.visible = false
	add_child(select)
	select.back_requested.connect(show_home)
	select.locked.connect(_on_locked)

	_status = HudStyle.label(16, 600)
	_status.name = "Status"
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	add_child(_status)
	_status.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_status.offset_left = 200.0
	_status.offset_right = -200.0
	_status.offset_top = -30.0
	_status.offset_bottom = -8.0
	_status.grow_vertical = Control.GROW_DIRECTION_BEGIN

	visibility_changed.connect(_sync_stage)
	# A match that starts meanwhile (the console) ends the opening.
	visibility_changed.connect(func() -> void:
		if intro and not is_visible_in_tree():
			intro.finish())
	_sync_stage()
	show_home()
	Relang.watch(self, _retext)
	Hooks.emit("menu.ready", {"menu": self, "box": box})
	# A mod may have moved or removed what had the focus.
	var focus := pad_focus()
	if focus:
		focus.grab_focus()


## The language changed: the title and the column are written anew, what was typed stays, and mods add their
## buttons again ("menu.ready").
func _retext() -> void:
	var typed := _player_name()
	var address := _address.text if _there(_address) else ""
	var joining := _there(_join_row) and _join_row.visible
	var waiting := _there(_continue) and _continue.disabled
	Modal.clear(_home)
	var box := _build_home()
	_name.text = typed
	if address != "":
		_address.text = address
	_join_row.visible = joining
	_continue.disabled = waiting
	_status.text = ""
	_show_save()
	Hooks.emit("menu.ready", {"menu": self, "box": box})


func show_home() -> void:
	select.unlock()
	select.visible = false
	_home.visible = true
	_status.text = ""
	if _there(_continue):
		_continue.disabled = false
	if stage:
		stage.reset_view()
		stage.set_shift(SHIFT_HOME)
	_show_save()
	var focus := pad_focus()
	if focus:
		focus.grab_focus()


## The saved run: where it stands, or why it cannot be gone on with.
func _show_save() -> void:
	var path := RunSave.path_of(Net.args)
	var there := RunSave.exists(path)
	if _there(_continue):
		_continue.visible = there
	if not _there(_save_text):
		return
	_save_text.visible = there
	if not there:
		return
	var found := RunSave.load_file(path)
	_save_text.text = RunSave.summary(found.save) if found.error == "" and RunSave.mods_match(found.save.mods, RunSave.mods_here(), false) \
		else tr(RunSave.error_key(found.error if found.error != "" else "mods"))


func _on_continue() -> void:
	var found := RunSave.load_file(RunSave.path_of(Net.args))
	var error: String = found.error
	if error == "" and not RunSave.mods_match(found.save.mods, RunSave.mods_here(), false):
		error = "mods"
	if error != "":
		set_failure(tr(RunSave.error_key(error)))
		return
	var pname := _player_name()
	var crew: Dictionary = found.save.players
	# A run played alone is gone on with as whoever played it, however the name is spelled now.
	if crew.size() == 1 and not crew.has(pname.strip_edges()):
		pname = crew.keys()[0]
	if _there(_continue):
		_continue.disabled = true
	continue_requested.emit(pname)


## Play: a new run takes the place of the saved one, so that is asked first.
func _on_new_run() -> void:
	var path := RunSave.path_of(Net.args)
	if not RunSave.exists(path):
		show_select()
		return
	var page := Modal.new()
	add_child(page)
	page.build("MENU_NEW_RUN_TITLE", 520.0)
	page.add_text(tr("MENU_NEW_RUN_TEXT"))
	if _there(_save_text):
		page.add_text(_save_text.text, UiStyle.text_dim)
	var close := func() -> void:
		page.queue_free()
		if _there(_play):
			_play.grab_focus()
	page.add_button("MENU_NEW_RUN_CANCEL", close).grab_focus()
	page.add_button("MENU_NEW_RUN_OK", func() -> void:
		page.queue_free()
		show_select())


## The opening over the stage, instead of the buttons until it ends or is skipped.
func play_intro() -> void:
	if intro or Content.intro == null or not is_visible_in_tree():
		return
	show_home()
	_home.visible = false
	intro = IntroScreen.new(Content.intro, stage)
	intro.finished.connect(func() -> void:
		intro = null
		show_home())
	add_child(intro)


## The character selection. `address`: the server to connect to after the lock, "" for a local game.
func show_select(address: String = "") -> void:
	_join_address = address
	_home.visible = false
	select.visible = true
	select.unlock()
	# The choice may have been made elsewhere meanwhile (the lobby).
	var chosen := Content.character(Net.arg("character"))
	if chosen:
		select.pick(chosen.id)
	_status.text = ""
	if stage:
		stage.set_shift(SHIFT_SELECT)
	select.focus_first()


func open_mods() -> void:
	add_child(ModsMenu.new())


func open_settings() -> SettingsMenu:
	var page := SettingsMenu.new()
	add_child(page)
	return page


func open_stats() -> ProfileScreen:
	var page := ProfileScreen.new()
	add_child(page)
	return page


func open_achievements() -> AchievementsScreen:
	var page := AchievementsScreen.new()
	add_child(page)
	return page


func open_journal() -> JournalScreen:
	var page := JournalScreen.new()
	add_child(page)
	return page


func open_items() -> ItemBrowser:
	var page := ItemBrowser.new()
	add_child(page)
	return page


func open_servers() -> ServerBrowser:
	var page := ServerBrowser.new()
	page.join_requested.connect(show_select)
	add_child(page)
	return page


func open_join_failed(reason: String) -> JoinFailedDialog:
	var dialog := JoinFailedDialog.new()
	dialog.reason = reason
	add_child(dialog)
	return dialog


func open_join_dialog(plan: Dictionary) -> JoinModsDialog:
	var dialog := JoinModsDialog.new()
	dialog.plan = plan
	add_child(dialog)
	return dialog


func set_status(text: String) -> void:
	_status.text = text


## The game did not start: says why and lets the player choose again.
func set_failure(text: String) -> void:
	select.unlock()
	if _there(_continue):
		_continue.disabled = false
	_status.text = text


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not select.visible or select.is_locked or not event.is_action_pressed("ui_cancel"):
		return
	for child in get_children():
		if child is Modal:
			return
	get_viewport().set_input_as_handled()
	show_home()


## Whether a part of the column is still in it: a mod may have removed it ("menu.ready").
func _there(node: Variant) -> bool:
	return is_instance_valid(node) and not (node as Node).is_queued_for_deletion() and (node as Node).is_inside_tree()


func _player_name() -> String:
	return _name.text if _there(_name) else Net.player_name


func pad_focus() -> Control:
	if _there(_continue) and _continue.visible and not _continue.disabled:
		return _continue
	if _there(_play) and _play.visible:
		return _play
	for control in PadNav.focusables(self):
		return control
	return null


## Gamepad B: puts the address line away.
func pad_back() -> void:
	if _there(_join_row) and _join_row.visible:
		_join_row.visible = false
		if _there(_connect):
			_connect.grab_focus()


## The stage shares the viewport with the match, so it exists only while the menu is on screen.
func _sync_stage() -> void:
	if is_visible_in_tree() and stage == null:
		stage = MenuStage.new()
		add_child(stage)
		_dress_stage()
		stage.set_shift(SHIFT_SELECT if select.visible else SHIFT_HOME, true)
	elif not is_visible_in_tree() and stage:
		remove_child(stage)  # at once: the match brings its own sky and camera
		stage.queue_free()
		stage = null
	select.stage = stage


## Lets a mod put its own scene behind the menu ("menu.stage").
func _dress_stage() -> void:
	if not Hooks.has_handlers("menu.stage"):
		return
	var ctx := Hooks.emit("menu.stage", {"menu": self, "stage": stage, "scene": null, "hero": true, "camera": null})
	if ctx.scene is Node3D and is_instance_valid(ctx.scene) and (ctx.scene as Node).get_parent() == null:
		stage.replace_scene(ctx.scene, bool(ctx.hero), ctx.camera)


func _on_locked() -> void:
	if _join_address == "":
		play_requested.emit(_player_name())
	else:
		connect_requested.emit(_player_name(), _join_address)


func _on_join() -> void:
	var address := _address.text.strip_edges()
	if address != "":
		show_select(address)


## Title, name and the column of buttons on the left. Returns the column, which mods add buttons to.
func _build_home() -> VBoxContainer:
	# A slab of ink under the text leaves the stage clear on the right; the title's end sticks out of it.
	var slab := InkPanel.make(Vector4.ZERO, Vector2(0, 160), 20, Vector4(40, 30, 0, 30))
	slab.name = "Slab"
	slab.rough = 6.0
	_home.add_child(slab)
	slab.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	slab.offset_right = 540.0

	var title := VBoxContainer.new()
	title.name = "Title"
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.add_theme_constant_override("separation", -54)
	_home.add_child(title)
	title.position = Vector2(LEFT - 6.0, 6.0)
	# One word a line, large: the words of the title are short.
	for word in tr("MENU_TITLE").split(" ", false):
		var line := HudStyle.caption(124)
		line.text = word
		title.add_child(line)

	var scroll := ScrollContainer.new()  # mods may add more buttons than fit
	scroll.name = "Column"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_home.add_child(scroll)
	scroll.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	scroll.offset_left = LEFT
	scroll.offset_right = LEFT + COLUMN
	scroll.offset_top = TITLE_BOTTOM
	scroll.offset_bottom = -30.0
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 2)
	scroll.add_child(box)

	box.name = "Buttons"
	var name_row := HBoxContainer.new()
	name_row.name = "NameRow"
	name_row.add_theme_constant_override("separation", 12)
	var name_label := HudStyle.label(16, 400, UiStyle.text_dim)
	name_label.text = tr("MENU_NAME")
	name_row.add_child(name_label)
	_name = LineEdit.new()
	_name.placeholder_text = tr("MENU_NAME")
	_name.text = Net.player_name
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.add_child(_name)
	box.add_child(name_row)
	var gap := _gap(6)
	gap.name = "Gap"
	box.add_child(gap)

	_continue = _button("MENU_CONTINUE", _on_continue)
	_continue.custom_minimum_size.y = 56
	UiTheme.primary(_continue)
	_continue.add_theme_font_size_override("font_size", 32)
	box.add_child(_continue)
	_save_text = HudStyle.label(14, 400, UiStyle.text_dim)
	_save_text.name = "SaveText"
	_save_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_save_text)
	_play = _button("MENU_PLAY", _on_new_run)
	_play.custom_minimum_size.y = 56
	UiTheme.primary(_play)
	_play.add_theme_font_size_override("font_size", 40)
	box.add_child(_play)
	_connect = _button("MENU_CONNECT", func() -> void:
		_join_row.visible = not _join_row.visible
		if _join_row.visible:
			_address.grab_focus())
	box.add_child(_connect)
	_join_row = HBoxContainer.new()
	_join_row.name = "JoinRow"
	_join_row.visible = false
	_address = LineEdit.new()
	_address.placeholder_text = tr("MENU_ADDRESS")
	_address.text = "127.0.0.1:%d" % Net.DEFAULT_PORT
	_address.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_address.text_submitted.connect(func(_text: String) -> void: _on_join())
	_join_row.add_child(_address)
	var next := Button.new()
	next.text = tr("MENU_JOIN_NEXT").to_upper()
	next.pressed.connect(_on_join)
	_join_row.add_child(next)
	box.add_child(_join_row)
	box.add_child(_button("MENU_SERVERS", open_servers))
	box.add_child(_button("MENU_ITEMS", open_items))
	box.add_child(_button("MENU_STATS", open_stats))
	box.add_child(_button("MENU_ACHIEVEMENTS", open_achievements))
	box.add_child(_button("MENU_JOURNAL", open_journal))
	box.add_child(_button("MENU_MODS", open_mods))
	box.add_child(_button("MENU_SETTINGS", open_settings))
	if Content.intro:
		box.add_child(_button("MENU_INTRO", play_intro))
	box.add_child(_button("MENU_QUIT", func() -> void: get_tree().quit()))
	return box


func _gap(height: float) -> Control:
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, height)
	return gap


func _button(key: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = tr(key).to_upper()
	UiTheme.entry(b)
	b.custom_minimum_size = Vector2(0, 42)
	b.pressed.connect(action)
	b.name = key.trim_prefix("MENU_").to_pascal_case()
	return b
