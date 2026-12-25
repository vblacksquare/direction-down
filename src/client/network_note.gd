class_name NetworkNote
extends VBoxContainer
## Says that the system keeps the game out of the local network (LocalNetwork) and leads to the settings that let it in.
## Hidden unless it does; once shown it looks again, and goes when the player has allowed it.

const AGAIN_AFTER := 2.0

## A translation key: what does not work because of it.
var key := ""
## For tests: () -> bool instead of LocalNetwork.refused.
var ask: Callable = LocalNetwork.refused
var _timer := Timer.new()


func _init(text_key: String) -> void:
	key = text_key
	name = "NetworkNote"
	visible = false


func _ready() -> void:
	var text := Label.new()
	text.text = tr(key)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_theme_font_size_override("font_size", 14)
	text.add_theme_color_override("font_color", UiStyle.blood)
	add_child(text)
	var button := Button.new()
	button.name = "OpenSettings"
	button.text = tr("JOIN_FAILED_SETTINGS")
	button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	button.add_theme_font_size_override("font_size", 15)
	button.pressed.connect(OS.shell_open.bind(LocalNetwork.SETTINGS))
	add_child(button)
	_timer.wait_time = AGAIN_AFTER
	_timer.timeout.connect(look)
	add_child(_timer)
	look()


func look() -> void:
	visible = ask.call()
	if visible and _timer.is_stopped():
		_timer.start()
	elif not visible:
		_timer.stop()
