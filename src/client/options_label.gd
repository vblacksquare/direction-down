class_name OptionsLabel
extends Label
## The HUD's line under the difficulty: what the run was made harder (or easier) with. Nothing in an ordinary run.

var _words := ""


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_font_override("font", HudStyle.display())
	add_theme_font_size_override("font_size", 14)
	add_theme_color_override("font_color", UiStyle.dim)
	HudStyle.shadow(self)
	# The names of many modifiers go on over more lines rather than across the screen.
	custom_minimum_size.x = 260.0
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	visible = false


func update(world: World) -> void:
	var words := RunOptions.text_of(world.level_info().get("options", {}))
	if words == _words:
		return
	_words = words
	visible = words != ""
	text = words.to_upper()
