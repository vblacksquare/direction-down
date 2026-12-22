class_name AbilityTip
extends InkPanel
## What the next level of an ability improves, next to the cursor. The HUD shows it over an ability while the
## character sheet is open: the cursor is free only then.

const WIDTH := 340.0
const MARGIN := 18.0
## From the cursor.
const OFFSET := Vector2(18, 14)

var _shown: Dictionary = {}
var _title: Label
var _level: Label
var _head: Label
var _lines: Label


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	cut = Vector2(12, 12)
	seed = 31
	for side: String in ["left", "right"]:
		add_theme_constant_override("margin_" + side, int(MARGIN))
	for side: String in ["top", "bottom"]:
		add_theme_constant_override("margin_" + side, 12)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.custom_minimum_size = Vector2(WIDTH, 0)
	box.add_theme_constant_override("separation", 5)
	add_child(box)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(top)
	_title = HudStyle.caption(21)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	top.add_child(_title)
	_level = HudStyle.caption(19, Ink.SPIRIT)
	top.add_child(_level)
	box.add_child(UiTheme.rule())
	_head = HudStyle.label(15, 400, UiTheme.TEXT_DIM)
	box.add_child(_head)
	_lines = HudStyle.label(16)
	_lines.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_lines)


## What a tip says: {title, level, upgrades (lines of Describe)}.
static func of_ability(def: AbilityDef, items: Dictionary) -> Dictionary:
	return {"title": Describe.label(def.name_key, def.id), "level": int(Abilities.owned(items).get(def.id, 1)),
		"upgrades": Describe.ability_upgrades(def, items)}


static func of_skill(def: ItemDef, stacks: int) -> Dictionary:
	return {"title": Describe.label(def.name_key, def.id), "level": stacks,
		"upgrades": Describe.skill_upgrades(def, stacks)}


## Shows `tip` at the cursor, inside the screen; {} hides it.
func point(tip: Dictionary, at: Vector2) -> void:
	visible = not tip.is_empty()
	if not visible:
		return
	if tip != _shown:
		_shown = tip
		_title.text = str(tip.title).to_upper()
		_level.text = Describe.level(tip.level)
		var upgrades: PackedStringArray = tip.upgrades
		_head.text = tr("TIP_NEXT_LEVEL")
		_head.visible = not upgrades.is_empty()
		_lines.text = "\n".join(upgrades) if _head.visible else tr("TIP_NO_UPGRADES")
	# Wrapped lines know their height only once laid out, so the size follows the content every frame.
	reset_size()
	var room := get_viewport_rect().size - size
	var spot := at + OFFSET
	if spot.x > room.x:
		spot.x = at.x - OFFSET.x - size.x
	global_position = Vector2(clampf(spot.x, 0.0, maxf(room.x, 0.0)), clampf(spot.y, 0.0, maxf(room.y, 0.0)))
