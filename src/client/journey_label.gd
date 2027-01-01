class_name JourneyLabel
extends Label
## The HUD's line about the journey, under the difficulty: which stage this is and how many planets were cleared. Only
## in a mode that has a journey (GameModeDef.journey).

var _stage := -1
var _cleared := -1


## Writes the words again on the next update: the language changed.
func forget() -> void:
	_stage = -1


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_font_override("font", HudStyle.display())
	add_theme_font_size_override("font_size", 14)
	add_theme_color_override("font_color", UiStyle.dim)
	HudStyle.shadow(self)
	visible = false


## The words for a level (Stages.info); "" in a mode without a journey. From the second round on it is named, and the
## stages are counted from the first again (Journey.place_of).
static func text_of(info: Dictionary) -> String:
	if not Journey.on():
		return ""
	var stage := int(info.get("stage", 0))
	var cleared := int(info.get("cleared", 0))
	var place := Journey.place_of(stage, null, str(info.get("planet", "")))
	var words := Describe.t("HUD_STAGE") % (place.y + 1) if cleared <= 0 \
		else Describe.t("HUD_STAGE_CLEARED") % [place.y + 1, cleared]
	return words if place.x == 0 else "%s · %s" % [Describe.t("RUN_ROUND") % (place.x + 1), words]


func update(world: World) -> void:
	var info := world.level_info()
	var stage := int(info.get("stage", 0))
	var cleared := int(info.get("cleared", 0))
	if stage == _stage and cleared == _cleared:
		return
	_stage = stage
	_cleared = cleared
	var words := text_of(info)
	visible = words != ""
	text = words.to_upper()
