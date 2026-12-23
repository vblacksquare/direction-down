class_name GameMenu
extends Control
## In-game menu (Esc): back to the game, the item browser, settings, leave the run. The run goes on meanwhile: the
## server doesn't stop for one player (P pauses the match for everybody).

signal resume_requested
signal leave_requested


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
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
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(340, 0)
	box.add_theme_constant_override("separation", 4)
	box.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.offset_left = 72
	box.offset_right = 72 + 340
	add_child(box)
	box.add_child(UiTheme.heading(tr("GAME_MENU_TITLE"), 64))
	box.add_child(UiTheme.rule())
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 6)
	box.add_child(gap)
	box.add_child(_button("GAME_MENU_RESUME", resume_requested.emit))
	box.add_child(_button("GAME_MENU_ITEMS", open_items))
	box.add_child(_button("GAME_MENU_SETTINGS", open_settings))
	box.add_child(_button("GAME_MENU_LEAVE", leave_requested.emit))
	var note := Label.new()
	note.text = tr("GAME_MENU_NOTE") % Binds.text(Binds.event_of("pause"))
	note.add_theme_color_override("font_color", UiStyle.text_dim)
	note.add_theme_font_size_override("font_size", 15)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(note)
	Hooks.emit("pause.ready", {"menu": self, "box": box})


func open_settings() -> SettingsMenu:
	var page := SettingsMenu.new()
	add_child(page)
	return page


func open_items() -> ItemBrowser:
	var page := ItemBrowser.new()
	add_child(page)
	return page


func _button(key: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = tr(key).to_upper()
	b.custom_minimum_size = Vector2(0, 46)
	UiTheme.entry(b)
	b.pressed.connect(action)
	b.name = key.trim_prefix("GAME_MENU_").to_pascal_case()
	return b
