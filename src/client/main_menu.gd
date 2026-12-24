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

const COLUMN := 400.0
const LEFT := 52.0
## Margin above the title and under the last button.
const EDGE := 12.0
## How tightly the home column is set, roomiest first: the first one that fits the canvas without scrolling is taken.
## title: its size; lines: whether a word takes a line each (else one line over the stage, out of the column);
## play, big: [height, font size] of the button that leads and of the other ways into a game; tile:
## [picture, name, fact, margin] of the rest; gap: between groups.
const DENSITIES := [
	{"title": 134, "lines": true, "play": [96, 66], "big": [66, 48], "tile": [46, 17, 14, 16], "gap": 24},
	{"title": 116, "lines": true, "play": [84, 58], "big": [58, 42], "tile": [40, 16, 13, 11], "gap": 20},
	{"title": 116, "lines": true, "play": [68, 50], "big": [48, 36], "tile": [32, 17, 14, 8], "gap": 14},
	{"title": 116, "lines": true, "play": [58, 42], "big": [40, 30], "tile": [26, 16, 13, 4], "gap": 6},
	{"title": 100, "lines": true, "play": [52, 38], "big": [36, 28], "tile": [24, 15, 12, 3], "gap": 4},
	{"title": 84, "lines": true, "play": [46, 34], "big": [33, 25], "tile": [22, 15, 12, 2], "gap": 3},
	{"title": 68, "lines": true, "play": [40, 29], "big": [29, 22], "tile": [20, 14, 11, 1], "gap": 2},
	{"title": 60, "lines": true, "play": [36, 26], "big": [27, 20], "tile": [16, 13, 10, 0], "gap": 0},
	{"title": 52, "lines": false, "play": [36, 26], "big": [27, 20], "tile": [16, 13, 10, 0], "gap": 0},
	{"title": 46, "lines": false, "corner": true, "play": [38, 27], "big": [28, 21], "tile": [18, 14, 11, 1], "gap": 2},
	{"title": 40, "lines": false, "corner": true, "play": [34, 24], "big": [25, 19], "tile": [16, 13, 10, 0], "gap": 0},
]
## Where the hero stands, metres right of the screen's centre: beside the buttons, or between the panels.
const SHIFT_HOME := 0.95
const SHIFT_SELECT := -0.1

var stage: MenuStage
var select: CharacterSelect
## The opening while it plays.
var intro: IntroScreen
var _home: Control
var _slab: InkPanel
var _title: BoxContainer
var _stroke: InkRule
var _column: ScrollContainer
var _box: MenuColumn
var _gaps: Array[Control] = []
## The other ways into a game, beside the button that leads.
var _big: Array[Button] = []
## The faces of the quiet buttons.
var _tiles: Array[MenuTile] = []
var _last_run: Label
var _play_leads := true
## Pages open over the menu.
var _covers := 0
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
	UiMotion.ensure_added(self)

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
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_status.add_theme_stylebox_override("normal", InkBox.make(UiStyle.ink, Vector2(18, 8), Vector2(6, 6), 12))
	_status.visible = false
	add_child(_status)

	visibility_changed.connect(_sync_stage)
	resized.connect(_fit_home)
	# A match that starts meanwhile (the console) ends the opening.
	visibility_changed.connect(func() -> void:
		if intro and not is_visible_in_tree():
			intro.finish())
	_sync_stage()
	show_home()
	Relang.watch(self, _retext)
	Hooks.emit("menu.ready", {"menu": self, "box": box})
	_fit_home()
	_enter_home.call_deferred()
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
	_fit_home()


func show_home() -> void:
	var back := select.visible
	select.unlock()
	select.visible = false
	_home.visible = true
	_say("")
	_tell_facts()
	if _there(_continue):
		_continue.disabled = false
	if stage:
		stage.reset_view()
		stage.set_shift(SHIFT_HOME)
	_show_save()
	_fit_home()
	var focus := pad_focus()
	if focus:
		focus.grab_focus()
	if back:
		_enter_home()


## The menu steps back while a page is over it (Modal), and comes in again after.
func cover(on: bool) -> void:
	_covers = maxi(_covers + (1 if on else -1), 0)
	# The parts of the home page may still be coming in, each by itself.
	for part: Control in [_home, _slab, _title, select] + _box.get_children():
		if part is Control:
			UiMotion.stop(part)
	for part: Control in [_home, select]:
		part.modulate.a = 0.0 if _covers > 0 else 1.0
	if _covers == 0:
		# What a page changed (a mod switched off, say) is told anew.
		_tell_facts()
		UiMotion.appear(_home, Vector2.ZERO)
		UiMotion.appear(select, Vector2.ZERO)


## The slab slides in from the left, then the title and the buttons one after another.
func _enter_home() -> void:
	if not is_visible_in_tree() or not _home.visible or intro or _covers > 0:
		return
	UiMotion.appear(_slab, Vector2(-60, 0), 0.0, 0.2)
	UiMotion.appear(_title, Vector2(-30, 0), 0.04, 0.2)
	UiMotion.cascade(_box, 0.05)


func _say(text: String) -> void:
	_status.text = text
	_status.visible = text != ""
	_place_status()


## Under the hero on the home page; at the top over the character selection, whose foot is full.
func _place_status() -> void:
	var top := select.visible
	_status.set_anchors_preset(Control.PRESET_CENTER_TOP if top else Control.PRESET_BOTTOM_RIGHT)
	# On the home page it keeps off the column.
	var wide := clampf(size.x * 0.44 if top else size.x - LEFT - COLUMN - 50.0, 240.0, 520.0)
	_status.grow_vertical = Control.GROW_DIRECTION_END if top else Control.GROW_DIRECTION_BEGIN
	_status.offset_left = -wide * 0.5 if top else -wide - 20.0
	_status.offset_right = wide * 0.5 if top else -20.0
	_status.offset_top = 14.0 if top else -16.0
	_status.offset_bottom = _status.offset_top


## Sets the title and the column as large as the canvas lets them be without a scroll bar.
func _fit_home() -> void:
	if not is_inside_tree() or size.y <= 0.0:
		return
	for density: Dictionary in DENSITIES:
		_set_density(density)
		var used := _box.measure(COLUMN) + EDGE * 2.0
		if not density.has("corner"):
			used += _title.get_combined_minimum_size().y + 8.0
		if used <= size.y:
			break
	_place_status()


func _set_density(density: Dictionary) -> void:
	_title.vertical = density.lines
	_title.add_theme_constant_override("separation", -int(density.title * 0.43) if density.lines else 14)
	for line: Label in _title.get_children():
		TextScale.set_size(line, density.title)
	_title.size = Vector2.ZERO
	var corner: bool = density.has("corner")
	# A line of large text has room of its own over the letters: the title starts that much higher.
	var top := EDGE if corner else maxf(EDGE - density.title * 0.14, 0.0)
	if not density.lines:
		_shrink_title(size.x - LEFT - COLUMN - 40.0 if corner else COLUMN)
	var tall := 0.0 if corner else _title.get_combined_minimum_size().y + top - EDGE
	# No room over the column: the title stands over the stage, in the corner, and grows leftwards from there.
	var side := 1.0 if corner else 0.0
	_title.anchor_left = side
	_title.anchor_right = side
	_title.grow_horizontal = Control.GROW_DIRECTION_BEGIN if corner else Control.GROW_DIRECTION_END
	_title.offset_left = -24.0 if corner else LEFT - 6.0
	_title.offset_right = _title.offset_left
	_title.offset_top = top
	_title.offset_bottom = top
	# The stroke is part of the last word; with the words in one line it starts back under the first one.
	var back := 0.0
	if not density.lines:
		for i in _title.get_child_count() - 1:
			back += (_title.get_child(i) as Label).get_combined_minimum_size().x + 14.0
	var drawn := (_title.get_child(0) as Label).get_theme_font_size("font_size") / TextScale.factor()
	_stroke.visible = not corner
	_stroke.position = Vector2(6.0 - back, drawn * (1.06 if density.lines else 1.2))
	_stroke.size = Vector2(COLUMN * 0.8, 6.0)
	_column.offset_top = EDGE + tall + (0.0 if corner else 8.0)
	for gap in _gaps:
		gap.custom_minimum_size.y = density.gap
	for button: Variant in [_play, _continue]:
		if _there(button):
			var size_of: Array = density.play if button == _continue or _play_leads else density.big
			(button as Button).custom_minimum_size.y = size_of[0]
			TextScale.set_size(button, size_of[1])
	for button: Variant in _big:
		if _there(button):
			(button as Button).custom_minimum_size.y = density.big[0]
			TextScale.set_size(button, density.big[1])
	_box.tile_sizes = density.tile


## The title in one line no wider than `room`, however large the text is set.
func _shrink_title(room: float) -> void:
	var font_size := (_title.get_child(0) as Label).get_theme_font_size("font_size")
	var wide := (_title.get_child_count() - 1) * float(_title.get_theme_constant("separation"))
	for line: Label in _title.get_children():
		wide += line.get_theme_font("font").get_string_size(line.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	if wide > room and room > 0.0:
		for line: Label in _title.get_children():
			TextScale.set_size(line, maxf(font_size * room / wide / TextScale.factor(), 14.0))


## One button leads: "Continue" while there is a saved run, else "Play".
func _lead_with_play(leads: bool) -> void:
	if leads == _play_leads or not _there(_play):
		return
	_play_leads = leads
	UiTheme.unentry(_play)
	if leads:
		UiTheme.primary(_play)
	else:
		UiTheme.entry(_play)


## The saved run: where it stands, or why it cannot be gone on with.
func _show_save() -> void:
	var path := RunSave.path_of(Net.args)
	var there := RunSave.exists(path)
	if _there(_continue):
		_continue.visible = there
	_lead_with_play(not there)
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
	page.build("MENU_NEW_RUN_TITLE", 520.0, true, true)
	page.add_text(tr("MENU_NEW_RUN_TEXT"))
	if _there(_save_text):
		page.add_text(_save_text.text, UiStyle.text_dim)
	var close := func() -> void:
		page.queue_free()
		if _there(_play):
			_play.grab_focus()
	page.add_button("MENU_NEW_RUN_CANCEL", close).grab_focus()
	UiTheme.primary(page.add_button("MENU_NEW_RUN_OK", func() -> void:
		page.queue_free()
		show_select()))


## The opening over the stage, instead of the buttons until it ends or is skipped.
func play_intro() -> void:
	if intro or Content.intro == null or not is_visible_in_tree():
		return
	show_home()
	_home.visible = false
	_say("")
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
	select.enter()
	# The choice may have been made elsewhere meanwhile (the lobby).
	var chosen := Content.character(Net.arg("character"))
	if chosen:
		select.pick(chosen.id)
	_say("")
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


func open_join_failed(reason: String, refused: bool = false) -> JoinFailedDialog:
	var dialog := JoinFailedDialog.new()
	dialog.reason = reason
	dialog.refused = refused
	add_child(dialog)
	return dialog


func open_join_dialog(plan: Dictionary) -> JoinModsDialog:
	var dialog := JoinModsDialog.new()
	dialog.plan = plan
	add_child(dialog)
	return dialog


func set_status(text: String) -> void:
	_say(text)


## The game did not start: says why and lets the player choose again.
func set_failure(text: String) -> void:
	select.unlock()
	if _there(_continue):
		_continue.disabled = false
	_say(text)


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
	if _address.text.strip_edges() == "":
		return
	var address := ServerBook.normalize(_address.text)
	if address == "":
		set_failure(tr("SERVERS_BAD_ADDRESS"))
		Sfx.play("ui_error")
		return
	_address.text = address
	show_select(address)


## Title, name and the column of buttons on the left. Returns the column, which mods add buttons to.
func _build_home() -> VBoxContainer:
	# The column may be built anew: what was measured and dressed before is gone.
	_gaps.clear()
	_big.clear()
	_tiles.clear()
	_play_leads = true
	# A slab of ink under the text leaves the stage clear on the right; the title's end sticks out of it.
	var slab := InkPanel.make(Vector4.ZERO, Vector2(0, 160), 20, Vector4(40, 30, 0, 30))
	slab.name = "Slab"
	slab.rough = 6.0
	_slab = slab
	_home.add_child(slab)
	slab.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	slab.offset_right = 520.0

	var title := BoxContainer.new()
	title.name = "Title"
	title.vertical = true
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title = title
	_home.add_child(title)
	# One word a line, large: the words of the title are short.
	for word in tr("MENU_TITLE").split(" ", false):
		var line := HudStyle.caption(116)
		line.text = word
		title.add_child(line)
	# Under the last word, part of it: not a block of the page of its own.
	_stroke = UiTheme.rule()
	_stroke.name = "Stroke"
	_stroke.color = UiStyle.spirit
	title.get_child(title.get_child_count() - 1).add_child(_stroke)

	var scroll := ScrollContainer.new()  # mods may add more buttons than fit
	scroll.name = "Column"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	_column = scroll
	_home.add_child(scroll)
	scroll.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	scroll.offset_left = LEFT - 10.0
	scroll.offset_right = LEFT + COLUMN + 14.0
	scroll.offset_bottom = -EDGE
	# Room round the buttons for them to grow into.
	var room := MarginContainer.new()
	room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	room.size_flags_vertical = Control.SIZE_EXPAND_FILL
	room.add_theme_constant_override("margin_left", 10)
	room.add_theme_constant_override("margin_right", 14)
	scroll.add_child(room)
	var box := MenuColumn.new()
	box.add_theme_constant_override("separation", 3)
	room.add_child(box)
	_box = box

	box.name = "Buttons"
	var name_row := HBoxContainer.new()
	name_row.name = "NameRow"
	name_row.add_theme_constant_override("separation", 12)
	var name_label := HudStyle.label(15, 400, UiStyle.text_dim)
	name_label.text = tr("MENU_NAME")
	name_row.add_child(name_label)
	_name = LineEdit.new()
	_name.placeholder_text = tr("MENU_NAME")
	_name.text = Net.player_name
	_name.add_theme_font_size_override("font_size", 15)
	var field := InkBox.make(UiStyle.raised, Vector2(12, 2), Vector2.ZERO, 2)
	_name.add_theme_stylebox_override("normal", field)
	_name.add_theme_stylebox_override("focus", InkBox.line(UiStyle.spirit, Vector2(12, 2)))
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.add_child(_name)
	box.add_child(name_row)
	var gap := _gap()
	gap.name = "Gap"
	box.add_child(gap)

	_continue = _button("MENU_CONTINUE", _on_continue)
	UiTheme.unentry(_continue)
	UiTheme.primary(_continue)
	_continue.set_meta(Sfx.CLICK_META, "ui_start")
	box.add_child(_continue)
	_save_text = HudStyle.label(14, 400, UiStyle.text_dim)
	_save_text.name = "SaveText"
	_save_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Clear of the slab of "Continue" above it.
	var indent := StyleBoxEmpty.new()
	indent.content_margin_left = 20.0
	indent.content_margin_top = 3.0
	indent.content_margin_bottom = 5.0
	_save_text.add_theme_stylebox_override("normal", indent)
	box.add_child(_save_text)
	_play = _button("MENU_PLAY", _on_new_run)
	UiTheme.unentry(_play)
	UiTheme.primary(_play)
	box.add_child(_play)
	_connect = _button("MENU_CONNECT", func() -> void:
		_join_row.visible = not _join_row.visible
		if _join_row.visible:
			_address.grab_focus()
			UiMotion.appear(_join_row)
		_fit_home())
	box.add_child(_way_in(_connect))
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
	box.add_child(_way_in(_button("MENU_SERVERS", open_servers)))
	# What was done last, at the foot of the slab with the tiles under it.
	_last_run = HudStyle.label(14, 400, UiStyle.text_dim)
	_last_run.name = "LastRun"
	_last_run.set_meta("foot", true)
	_last_run.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_last_run)
	# What the player has gathered, then the game's own affairs.
	_tile(box, "MENU_ITEMS", open_items)
	_tile(box, "MENU_STATS", open_stats)
	_tile(box, "MENU_ACHIEVEMENTS", open_achievements)
	_tile(box, "MENU_JOURNAL", open_journal)
	_tile(box, "MENU_MODS", open_mods)
	_tile(box, "MENU_SETTINGS", open_settings)
	if Content.intro:
		_tile(box, "MENU_INTRO", play_intro)
	_tile(box, "MENU_QUIT", func() -> void: get_tree().quit()).set_meta(Sfx.CLICK_META, "ui_back")
	_tell_facts()
	return box


## One of the ways into a game: large.
func _way_in(button: Button) -> Button:
	_big.append(button)
	return button


## Room between two groups of the column.
func _gap() -> Control:
	var gap := Control.new()
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gaps.append(gap)
	return gap


## A quiet button: a tile with a picture and what the game knows about it.
func _tile(box: Control, key: String, action: Callable) -> Button:
	var b := _button(key, action)
	box.add_child(b)
	_tiles.append(MenuTile.dress(b))
	return b


## What the tiles and the line over them say: how far the player has got.
func _tell_facts() -> void:
	var d: Dictionary = Profile.data
	var items: Array = Content.items.values().filter(func(i: ItemDef) -> bool: return not i.hidden and not i.archived)
	var earned := Achievements.all()
	var mods := Mods.discovered.filter(func(m: ModInfo) -> bool: return m.enabled and m.id != Mods.CORE_ID).size()
	var facts := {
		"Items": _share(items.filter(func(i: ItemDef) -> bool: return i.id in d.items_found).size(), items.size()),
		"Achievements": _share(earned.filter(func(a: AchievementDef) -> bool: return d.unlocks.has(a.id)).size(), earned.size()),
		"Journal": _share(Journal.found().x, Journal.found().y),
		"Stats": [tr("HOME_RUNS") % d.totals.runs if d.totals.runs > 0 else ""],
		"Mods": [tr("HOME_MODS_ON") % mods if mods > 0 else ""],
	}
	for face: Variant in _tiles:
		if not _there(face):
			continue
		var fact: Array = facts.get(String((face as MenuTile).button.name), [""])
		(face as MenuTile).tell(fact[0], fact[1] if fact.size() > 1 else -1.0)
	if not _there(_last_run):
		return
	var last: Dictionary = d.recent_runs.back() if not d.recent_runs.is_empty() else {}
	_last_run.visible = not last.is_empty()
	if last.is_empty():
		return
	var who: CharacterDef = Content.characters.get(str(last.get("character", "")))
	var line := tr("HOME_LAST_WIN" if bool(last.get("won", false)) else "HOME_LAST_RUN")
	_last_run.text = line % [Describe.label(who.name_key, who.id) if who else str(last.get("character", "")),
		int(last.get("planets", 0)), ProfileScreen.time_text(float(last.get("play_time", 0.0)))]


static func _share(done: int, of: int) -> Array:
	return ["%d / %d" % [done, of], float(done) / maxi(of, 1)]


func _button(key: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = tr(key).to_upper()
	UiTheme.entry(b)
	b.pressed.connect(action)
	b.name = key.trim_prefix("MENU_").to_pascal_case()
	return b
