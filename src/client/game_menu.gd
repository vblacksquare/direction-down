class_name GameMenu
extends Control
## In-game menu (Esc): back to the game, settings, leave the run. The run goes on meanwhile: the
## server doesn't stop for one player (P pauses the match for everybody).

signal resume_requested
signal leave_requested


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Also keeps clicks from reaching the game, where a click would capture the mouse.
	var shade := ColorRect.new()
	shade.color = Color(0.0, 0.0, 0.0, 0.55)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(400, 0)
	box.add_theme_constant_override("separation", 10)
	center.add_child(box)
	box.add_child(_button("GAME_MENU_RESUME", resume_requested.emit))
	box.add_child(_button("GAME_MENU_SETTINGS", open_settings))
	box.add_child(_button("GAME_MENU_LEAVE", leave_requested.emit))
	var note := Label.new()
	note.text = tr("GAME_MENU_NOTE")
	note.modulate = Color(1.0, 1.0, 1.0, 0.6)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(note)


func open_settings() -> SettingsMenu:
	var page := SettingsMenu.new()
	add_child(page)
	return page


func _button(key: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = tr(key)
	b.custom_minimum_size = Vector2(0, 40)
	b.pressed.connect(action)
	return b
