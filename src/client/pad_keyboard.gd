class_name PadKeyboard
extends Modal
## Typing with a gamepad: A on a text field opens it, the field fills as letters are pressed, B or "Done" closes.
## Letters of the game's two languages, digits and what an address or a name needs.

const ROWS := {
	"en": ["1234567890", "qwertyuiop", "asdfghjkl", "zxcvbnm.-_:,?!"],
	"ru": ["1234567890", "йцукенгшщзхъ", "фывапролджэ", "ячсмитьбю.-_:,?!"],
}

var field: LineEdit
var layout := "en"
var _shift := false
var _shown: Label
var _keys: VBoxContainer
var _first: Button


func _init(p_field: LineEdit) -> void:
	super()
	field = p_field
	name = "PadKeyboard"


func _ready() -> void:
	build("PAD_KEYBOARD_TITLE", 620.0, false)
	_shown = add_text("", UiStyle.bone)
	_shown.add_theme_font_size_override("font_size", 26)
	_keys = VBoxContainer.new()
	_keys.add_theme_constant_override("separation", 6)
	body.add_child(_keys)
	add_button("PAD_KEYBOARD_SHIFT", func() -> void:
		_shift = not _shift
		_fill())
	add_button("PAD_KEYBOARD_LANGUAGE", func() -> void:
		layout = "ru" if layout == "en" else "en"
		_fill())
	add_button("PAD_KEYBOARD_SPACE", type.bind(" "))
	add_button("PAD_KEYBOARD_ERASE", erase)
	add_button("PAD_KEYBOARD_DONE", close).set_meta(Sfx.CLICK_META, "ui_back")
	_fill()


func _fill() -> void:
	var focused := get_viewport().gui_get_focus_owner()
	var at := -1
	if focused and _keys.is_ancestor_of(focused):
		at = PadNav.focusables(self).find(focused)
	Modal.clear(_keys)
	_first = null
	for row: String in ROWS[layout]:
		var line := HBoxContainer.new()
		line.alignment = BoxContainer.ALIGNMENT_CENTER
		line.add_theme_constant_override("separation", 6)
		_keys.add_child(line)
		for ch in row:
			var letter := ch.to_upper() if _shift else ch
			var key := Button.new()
			key.text = letter
			key.custom_minimum_size = Vector2(42, 42)
			key.pressed.connect(type.bind(letter))
			line.add_child(key)
			if _first == null:
				_first = key
	if at >= 0:
		var all := PadNav.focusables(self)
		all[mini(at, all.size() - 1)].grab_focus()
	_show()


func type(text: String) -> void:
	if not is_instance_valid(field):
		return
	if field.max_length > 0 and field.text.length() >= field.max_length:
		return
	field.text += text
	field.caret_column = field.text.length()
	field.text_changed.emit(field.text)
	_show()


func erase() -> void:
	if is_instance_valid(field) and field.text != "":
		field.text = field.text.left(-1)
		field.caret_column = field.text.length()
		field.text_changed.emit(field.text)
		_show()


func _show() -> void:
	_shown.text = field.text + "_" if is_instance_valid(field) else ""


func pad_focus() -> Control:
	return _first


func pad_back() -> void:
	close()


func close() -> void:
	var back := field
	get_parent().remove_child(self)
	queue_free()
	if is_instance_valid(back) and back.is_visible_in_tree():
		back.grab_focus()
