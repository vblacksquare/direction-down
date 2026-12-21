class_name GameMenu
extends Control
## In-game menu (Esc): back to the game, settings, leave the run. The run goes on meanwhile: the
## server doesn't stop for one player (P pauses the match for everybody).

signal resume_requested
signal leave_requested


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Blurs the game behind; also keeps clicks from reaching it, where a click would capture the mouse.
	var shade := UiTheme.backdrop(0.5)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# A column on the left, the game stays visible on the right.
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(380, 0)
	box.add_theme_constant_override("separation", 8)
	box.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.offset_left = 96
	box.offset_right = 96 + 380
	add_child(box)
	box.add_child(UiTheme.heading(tr("GAME_MENU_TITLE"), 30))
	box.add_child(UiTheme.rule())
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 6)
	box.add_child(gap)
	box.add_child(_button("GAME_MENU_RESUME", resume_requested.emit))
	box.add_child(_button("GAME_MENU_SETTINGS", open_settings))
	box.add_child(_button("GAME_MENU_LEAVE", leave_requested.emit))
	var note := Label.new()
	note.text = tr("GAME_MENU_NOTE")
	note.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	note.add_theme_font_size_override("font_size", 15)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(note)


func open_settings() -> SettingsMenu:
	var page := SettingsMenu.new()
	add_child(page)
	return page


func _button(key: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = tr(key)
	b.custom_minimum_size = Vector2(0, 46)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.pressed.connect(action)
	return b
