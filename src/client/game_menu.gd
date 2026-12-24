class_name GameMenu
extends Control
## In-game menu (Esc): back to the game, pause, the item browser, settings, leave the run. The run goes on meanwhile:
## the server doesn't stop for one player; "Pause" (or P) stops the match for everybody, and says here who did.

signal resume_requested
signal leave_requested

## The match the menu is over; without one there is nothing to pause.
var world: World
var _pause: Button
var _note: Label
## Said to the host of a saved run before they leave.
var _save_note: Label


func _init() -> void:
	add_to_group(PadNav.GROUP)


func pad_back() -> void:
	resume_requested.emit()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()
	Relang.watch(self, _retext)


## The language changed: the menu is built anew, under the pages that are open over it ("pause.ready").
func _retext() -> void:
	var pages: Array[Node] = []
	for child in get_children():
		if child is Modal:
			pages.append(child)
		else:
			remove_child(child)
			child.queue_free()
	_build()
	for page in pages:
		move_child(page, -1)


func _build() -> void:
	# Darkens the game behind; also keeps clicks from reaching it, where a click would capture the mouse.
	var shade := UiTheme.backdrop(0.45)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# A slab on the left, the game stays visible on the right.
	var slab := InkPanel.make(Vector4.ZERO, Vector2(0, 130), 22, Vector4(40, 30, 0, 30))
	slab.rough = 5.0
	add_child(slab)
	slab.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	slab.offset_right = 560
	# The entries stand in the middle of the slab; on a canvas too low for them they scroll, following the focus.
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	add_child(scroll)
	scroll.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	scroll.offset_left = 72
	scroll.offset_right = 72 + 356
	scroll.offset_top = 8
	scroll.offset_bottom = -8
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(340, 0)
	box.size_flags_vertical = Control.SIZE_EXPAND | Control.SIZE_SHRINK_CENTER
	box.add_theme_constant_override("separation", 4)
	scroll.add_child(box)
	# A low canvas (a large interface) has no room for the big title.
	box.add_child(UiTheme.heading(tr("GAME_MENU_TITLE"), 64 if get_viewport_rect().size.y >= 560.0 else 40))
	box.add_child(UiTheme.rule())
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 6)
	box.add_child(gap)
	box.add_child(_button("GAME_MENU_RESUME", resume_requested.emit))
	_pause = _button("GAME_MENU_PAUSE", func() -> void: world.request_pause_toggle())
	box.add_child(_pause)
	box.add_child(_button("GAME_MENU_ITEMS", open_items))
	box.add_child(_button("GAME_MENU_ACHIEVEMENTS", open_achievements))
	box.add_child(_button("GAME_MENU_JOURNAL", open_journal))
	box.add_child(_button("GAME_MENU_SETTINGS", open_settings))
	box.add_child(_button("GAME_MENU_LEAVE", leave_requested.emit))
	_save_note = Label.new()
	_save_note.name = "SaveNote"
	_save_note.text = tr("GAME_MENU_SAVE_NOTE")
	_save_note.add_theme_color_override("font_color", UiStyle.text_dim)
	_save_note.add_theme_font_size_override("font_size", 15)
	_save_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_save_note)
	_note = Label.new()
	_note.add_theme_color_override("font_color", UiStyle.text_dim)
	_note.add_theme_font_size_override("font_size", 15)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_note)
	_show_pause()
	Hooks.emit("pause.ready", {"menu": self, "box": box})


func _process(_delta: float) -> void:
	_show_pause()


## Another player may pause or go on while the menu is open.
func _show_pause() -> void:
	_pause.visible = world != null and world.local_player != null and not world.run_over and not world.loading_level
	# Only the host's leaving can end the server, and only its own local server is known to save the run.
	# With others still playing the run goes on without them.
	_save_note.visible = world != null and not world.run_over and Net.local_server_pid > 0 and world.players.size() <= 1
	var paused := _pause.visible and world.paused
	var stands := paused and world.resume_in <= 0.0
	_pause.text = tr("GAME_MENU_UNPAUSE" if stands else "GAME_MENU_PAUSE").to_upper()
	# Held by a mod alone: its reason, and only the host (anyone without one) may lift it.
	var held := ""
	_pause.disabled = false
	if stands and world.pause_by == "":
		var host := world.host_peer()
		var may := host == 0 or host == multiplayer.get_unique_id()
		held = world.pause_holds.note(may)
		_pause.disabled = held != "" and not may
	if held != "":
		_note.text = held
	elif stands:
		_note.text = tr("HUD_PAUSED_DISCONNECT" if world.pause_disconnect else "HUD_PAUSED_BY") % world.pause_by
	elif paused:
		_note.text = tr("HUD_RESUMING") % [ceili(world.resume_in), world.pause_by]
	else:
		_note.text = tr("GAME_MENU_NOTE") % Binds.hint("pause")


func open_settings() -> SettingsMenu:
	var page := SettingsMenu.new()
	add_child(page)
	return page


func open_achievements() -> AchievementsScreen:
	var page := AchievementsScreen.new()
	add_child(page)
	return page


func open_journal() -> JournalScreen:
	var page := JournalScreen.new()
	page.left_out = _own_packs_off()
	add_child(page)
	return page


func open_items() -> ItemBrowser:
	var page := ItemBrowser.new()
	page.left_out = _own_packs_off()
	add_child(page)
	return page


## The packs this player plays the run with (ItemBrowser.left_out), null before they are in it.
func _own_packs_off() -> Variant:
	return world.local_player.packs_off if world and world.local_player else null


func _button(key: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = tr(key).to_upper()
	b.custom_minimum_size = Vector2(0, 46)
	UiTheme.entry(b)
	b.pressed.connect(action)
	b.name = key.trim_prefix("GAME_MENU_").to_pascal_case()
	return b
