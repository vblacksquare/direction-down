class_name MainMenu
extends Control
## Main menu: Play (local server + lobby), Connect (IP:port), Mods, Settings, Quit.
## Lobby with "ready" and server settings comes later; for now Play starts the run directly.

signal play_requested(player_name: String)
signal connect_requested(player_name: String, address: String)

var _name: LineEdit
var _address: LineEdit
var _status: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Palette.SKY
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(360, 0)
	box.add_theme_constant_override("separation", 10)
	center.add_child(box)

	var title := Label.new()
	title.text = tr("MENU_TITLE")
	title.add_theme_font_size_override("font_size", 44)
	title.modulate = Palette.PLAYER_NEON
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	_name = LineEdit.new()
	_name.placeholder_text = tr("MENU_NAME")
	_name.text = Net.player_name
	box.add_child(_name)

	box.add_child(_button("MENU_PLAY", func() -> void: play_requested.emit(_name.text)))

	var row := HBoxContainer.new()
	_address = LineEdit.new()
	_address.placeholder_text = tr("MENU_ADDRESS")
	_address.text = "127.0.0.1:%d" % Net.DEFAULT_PORT
	_address.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_address)
	row.add_child(_button("MENU_CONNECT", func() -> void: connect_requested.emit(_name.text, _address.text)))
	box.add_child(row)

	box.add_child(_button("MENU_MODS", open_mods))
	box.add_child(_button("MENU_SETTINGS", open_settings))
	box.add_child(_button("MENU_QUIT", func() -> void: get_tree().quit()))

	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_status)
	Hooks.emit("menu.ready", {"menu": self, "box": box})


func open_mods() -> void:
	add_child(ModsMenu.new())


func open_settings() -> SettingsMenu:
	var page := SettingsMenu.new()
	add_child(page)
	return page


func open_join_dialog(plan: Dictionary) -> JoinModsDialog:
	var dialog := JoinModsDialog.new()
	dialog.plan = plan
	add_child(dialog)
	return dialog


func set_status(text: String) -> void:
	_status.text = text


func _button(key: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = tr(key)
	b.custom_minimum_size = Vector2(0, 40)
	b.pressed.connect(action)
	return b
