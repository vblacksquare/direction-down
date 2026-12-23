class_name HoverTip
extends InkPanel
## Everything about what the cursor is on, next to it: an item, an ability, a stat or an effect. The HUD shows it
## while the cursor is free: with the character sheet open or the key of the cursor held.
##
## A tip is a dictionary, every key but `title` optional: {title, color, level, kind (a line under the title), about
## (BBCode), upgrades (lines of Describe: what the next level improves; empty says there are none), foot}.
## Hook "sheet.tip": mods may change it before it is shown.

const WIDTH := 340.0
const MARGIN := 18.0
## From the cursor.
const OFFSET := Vector2(18, 14)
const SETTLE := 2

var _shown: Dictionary = {}
## Frames until a new tip is laid out and may be seen.
var _settling := 0
var _title: Label
var _level: Label
var _kind: Label
var _about: RichTextLabel
var _head: Label
var _lines: Label
var _foot: Label


func _init() -> void:
	super()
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
	_title = _wrapped(HudStyle.caption(21))
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_title)
	_level = HudStyle.caption(19, UiStyle.spirit)
	top.add_child(_level)
	_kind = _wrapped(HudStyle.label(15, 400, UiStyle.text_dim))
	box.add_child(_kind)
	box.add_child(UiTheme.rule())
	_about = RichTextLabel.new()
	_about.bbcode_enabled = true
	_about.fit_content = true
	_about.scroll_active = false
	_about.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_about.custom_minimum_size = Vector2(WIDTH, 0)
	for face: String in ["normal", "bold", "italics"]:
		_about.add_theme_font_size_override(face + "_font_size", 16)
	_about.add_theme_constant_override("line_separation", 2)
	box.add_child(_about)
	_head = HudStyle.label(15, 400, UiStyle.text_dim)
	box.add_child(_head)
	_lines = _wrapped(HudStyle.label(16))
	box.add_child(_lines)
	_foot = _wrapped(HudStyle.label(15, 400, UiStyle.text_dim))
	box.add_child(_foot)


static func of_ability(def: AbilityDef, items: Dictionary) -> Dictionary:
	var level := maxi(int(Abilities.owned(items).get(def.id, 1)), 1)
	var about: PackedStringArray = []
	var desc := Describe.t(def.desc_key)
	if desc != def.desc_key:
		about.append(desc)
	about.append(Describe.ability(def, level))
	var effects := def.effects.duplicate()
	if def.reach > 0.0:
		for item_id: String in items:
			var item: ItemDef = Content.items.get(item_id)
			if item:
				effects.merge(item.hit_effects)
	if not effects.is_empty():
		about.append(Describe.inflicts(effects))
	return {"title": Describe.label(def.name_key, def.id), "level": level, "about": "\n".join(about),
		"kind": Describe.t("TIP_KEY") % AbilityBinds.key_text(def.id), "upgrades": Describe.ability_upgrades(def, items)}


## What works by itself: jump, slide, sprint.
static func of_skill(def: ItemDef, stacks: int) -> Dictionary:
	var about := _dim_lore(Describe.item(def, stacks))
	if not def.hit_effects.is_empty():
		about += "\n" + Describe.inflicts(def.hit_effects)
	return {"title": Describe.label(def.name_key, def.id), "level": stacks, "about": about.strip_edges(),
		"kind": Describe.t("TIP_PASSIVE"), "upgrades": Describe.skill_upgrades(def, stacks)}


## `foot`: what the player can do with it.
static func of_item(def: ItemDef, stacks: int, foot: String = "") -> Dictionary:
	var kind := Content.rarity_name(def.rarity)
	if def.pack != "":
		kind += " · " + Content.pack_name(def)
	var about := _dim_lore(Describe.item(def, stacks))
	var ability: AbilityDef = Content.abilities.get(def.ability)
	if ability:
		about = Describe.ability(ability, stacks) + "\n" + about
	if not def.hit_effects.is_empty():
		about += "\n" + Describe.inflicts(def.hit_effects)
	return {"title": Describe.label(def.name_key, def.id) + (" ×%d" % stacks if stacks > 1 else ""),
		"color": Content.rarity_color(def.rarity), "kind": kind, "about": about.strip_edges(), "foot": foot}


static func of_stat(def: StatDef, p: Player) -> Dictionary:
	return {"title": Describe.label(def.name_key, def.id), "kind": Describe.stat_value(def, float(p.stats.get(def.id, def.default_value))),
		"about": "\n".join(Describe.stat_sources(def, p.stats, p.items, p.effects))}


## `state`: its entry in Player.effects.
static func of_effect(def: EffectDef, state: Array) -> Dictionary:
	var stacks := int(state[1])
	var about: PackedStringArray = Describe.effect(def, stacks)
	about.append(Describe.t("TIP_TIME_LEFT") % ("%.1f" % maxf(float(state[0]), 0.0)))
	if def.max_stacks > 1:
		about.append(Describe.t("TIP_STACKS") % [stacks, def.max_stacks])
	return {"title": Describe.label(def.name_key, def.id), "color": def.color.lightened(0.25),
		"kind": Describe.t("TIP_BUFF" if def.buff else "TIP_DEBUFF"), "about": "\n".join(about)}


## `type`: of Barriers.TYPES.
static func of_barrier(type: String, amount: float) -> Dictionary:
	return {"title": Describe.t("TIP_BARRIER"), "color": UiStyle.barrier, "kind": Describe.t("TIP_BUFF"),
		"about": Describe.t("TIP_BARRIER_" + type.to_upper()) % ceili(amount)}


## Shows `tip` at the cursor, inside the screen; {} hides it.
func point(tip: Dictionary, at: Vector2) -> void:
	visible = not tip.is_empty()
	if not visible:
		return
	if tip != _shown:
		if tip.title != _shown.get("title"):
			_settling = SETTLE
		_shown = tip
		_title.text = str(tip.title).to_upper()
		_title.add_theme_color_override("font_color", tip.get("color", UiStyle.bone))
		_level.visible = tip.has("level")
		_level.text = Describe.level(tip.get("level", 1))
		_fill(_kind, str(tip.get("kind", "")))
		_about.text = str(tip.get("about", ""))
		_about.visible = _about.text != ""
		var upgrades: PackedStringArray = tip.get("upgrades", PackedStringArray())
		_head.text = tr("TIP_NEXT_LEVEL")
		_head.visible = not upgrades.is_empty()
		_fill(_lines, "\n".join(upgrades) if _head.visible else tr("TIP_NO_UPGRADES") if tip.has("upgrades") else "")
		_fill(_foot, str(tip.get("foot", "")))
	modulate.a = 0.0 if _settling > 0 else 1.0
	_settling = maxi(_settling - 1, 0)
	# Wrapped lines know their height only once laid out, so the size follows the content every frame.
	reset_size()
	var room := get_viewport_rect().size - size
	var spot := at + OFFSET
	if spot.x > room.x:
		spot.x = at.x - OFFSET.x - size.x
	global_position = Vector2(clampf(spot.x, 0.0, maxf(room.x, 0.0)), clampf(spot.y, 0.0, maxf(room.y, 0.0)))


static func _fill(label: Label, text: String) -> void:
	label.text = text
	label.visible = text != ""


static func _wrapped(label: Label) -> Label:
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


static func _dim_lore(bbcode: String) -> String:
	return bbcode.replace("[i]", "[i][color=#ffffff80]").replace("[/i]", "[/color][/i]")
