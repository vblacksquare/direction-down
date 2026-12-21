class_name StatSheet
extends Control
## Character sheet, shown while Tab is held: every stat with its current value, every item with its
## full description for the copies held, every ability with cost, cooldown and key. Built from the
## content definitions, so the stats, items and abilities of mods show up here too.

const WIDTH := 980.0
const HEIGHT := 560.0

var _stats: GridContainer
var _items: RichTextLabel


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.02, 0.03, 0.06, 0.88)
	style.border_color = Palette.PLAYER_NEON.darkened(0.3)
	style.set_border_width_all(1)
	style.set_content_margin_all(16)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 28)
	panel.add_child(row)

	var left := _column(row, "SHEET_STATS", 340.0)
	_stats = GridContainer.new()
	_stats.columns = 2
	_stats.add_theme_constant_override("h_separation", 16)
	left.add_child(_stats)

	# Abilities and items share the right column, under their own headings.
	var right := _column(row, "", WIDTH - 340.0 - 28.0)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, HEIGHT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(scroll)
	_items = RichTextLabel.new()
	_items.bbcode_enabled = true
	_items.fit_content = true
	_items.scroll_active = false
	_items.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_items.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scroll.add_child(_items)


func refresh(p: Player) -> void:
	Modal.clear(_stats)
	for def: StatDef in Content.stats.values():
		var v := float(p.stats.get(def.id, def.default_value))
		var changed := not is_equal_approx(v, def.default_value)
		_stats.add_child(_cell(Describe.label(def.name_key, def.id), changed, false))
		_stats.add_child(_cell(Describe.stat_value(def, v), changed, true))

	var text := ""
	var owned := Abilities.owned(p.items)
	if not owned.is_empty():
		text += "[font_size=20]%s[/font_size]\n" % tr("SHEET_ABILITIES")
		for id: String in owned:
			var def: AbilityDef = Content.abilities[id]
			text += "[color=#%s][b]%s[/b][/color] [lb]%s[rb]  %s\n" % [def.color.to_html(false),
				Describe.label(def.name_key, def.id), AbilityBinds.key_text(id), Describe.ability(def, owned[id])]
			var desc := tr(def.desc_key)
			if desc != def.desc_key:
				text += desc + "\n"
		text += "\n"
	text += "[font_size=20]%s[/font_size]\n" % tr("SHEET_ITEMS")
	if p.items.is_empty():
		text += "[color=#8a8f99]%s[/color]" % tr("SHEET_NO_ITEMS")
	for item_id: String in p.items:
		var def: ItemDef = Content.items.get(item_id)
		if def == null:
			continue
		var stacks := int(p.items[item_id])
		text += "[color=#%s][b]%s[/b] ×%d[/color]\n%s\n\n" % [Content.rarity_color(def.rarity).to_html(false),
			Describe.label(def.name_key, def.id), stacks, Describe.item(def, stacks)]
	_items.text = text.strip_edges()


func _column(parent: Control, title_key: String, width: float) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(width, 0)
	box.add_theme_constant_override("separation", 10)
	parent.add_child(box)
	if title_key != "":
		var title := Label.new()
		title.text = tr(title_key)
		title.add_theme_font_size_override("font_size", 22)
		title.modulate = Palette.PLAYER_NEON
		box.add_child(title)
	return box


## Stats that items changed are bright, the rest dim.
func _cell(text: String, changed: bool, value: bool) -> Label:
	var label := Label.new()
	label.text = text
	label.modulate = Color.WHITE if changed else Color(0.6, 0.63, 0.7)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL if not value else Control.SIZE_SHRINK_END
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if value else HORIZONTAL_ALIGNMENT_LEFT
	return label
