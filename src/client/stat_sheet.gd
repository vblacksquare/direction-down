class_name StatSheet
extends Control
## Character sheet, shown while Tab is held: every stat with its current value, every ability with
## cost, cooldown and key, every item with its full description for the copies held. Built from the
## content definitions, so the stats, items and abilities of mods show up here too.
##
## Looks like the HUD: the game blurred behind, stats in a column on the left, abilities and items
## as icon rows on the right.

const STATS_WIDTH := 330.0
const RIGHT_WIDTH := 640.0
const HEIGHT := 540.0

var _stats: VBoxContainer
var _abilities_title: Label
var _abilities: VBoxContainer
var _items_title: Label
var _items: VBoxContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	var bg := UiTheme.backdrop(0.55)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 48)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(row)

	var left := _column(row, STATS_WIDTH)
	left.add_child(UiTheme.heading(tr("SHEET_STATS")))
	left.add_child(UiTheme.rule())
	_stats = VBoxContainer.new()
	_stats.add_theme_constant_override("separation", 3)
	_stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(_stats)

	var right := _column(row, RIGHT_WIDTH)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(RIGHT_WIDTH, HEIGHT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scroll.add_child(list)
	_abilities_title = UiTheme.heading(tr("SHEET_ABILITIES"))
	list.add_child(_abilities_title)
	_abilities = VBoxContainer.new()
	_abilities.add_theme_constant_override("separation", 10)
	_abilities.mouse_filter = Control.MOUSE_FILTER_IGNORE
	list.add_child(_abilities)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 8)
	list.add_child(gap)
	_items_title = UiTheme.heading(tr("SHEET_ITEMS"))
	list.add_child(_items_title)
	list.add_child(UiTheme.rule())
	_items = VBoxContainer.new()
	_items.add_theme_constant_override("separation", 12)
	_items.mouse_filter = Control.MOUSE_FILTER_IGNORE
	list.add_child(_items)


func refresh(p: Player) -> void:
	Modal.clear(_stats)
	var innate := _innate_stats()
	for def: StatDef in Content.stats.values():
		var v := float(p.stats.get(def.id, def.default_value))
		# What every character gets from the game (the movement skills) is not a change.
		var changed := not is_equal_approx(v, def.default_value + float(innate.get(def.id, 0.0)))
		var line := HBoxContainer.new()
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var name_label := HudStyle.label(16, 400, Color.WHITE if changed else UiTheme.TEXT_DIM)
		name_label.text = Describe.label(def.name_key, def.id)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(name_label)
		# Stats that items changed are bright, in the accent colour; the rest dim.
		var value_label := HudStyle.label(16, 600 if changed else 400, UiTheme.ACCENT if changed else UiTheme.TEXT_DIM)
		value_label.text = Describe.stat_value(def, v)
		line.add_child(value_label)
		_stats.add_child(line)

	Modal.clear(_abilities)
	var owned := Abilities.owned(p.items)
	_abilities_title.visible = not owned.is_empty()
	for id: String in owned:
		var def: AbilityDef = Content.abilities[id]
		var text := "[b][color=#%s]%s[/color][/b]  [color=#ffffff8c]%s[/color]" % [
			def.color.lightened(0.3).to_html(false), Describe.label(def.name_key, def.id).to_upper(),
			Describe.ability(def, owned[id])]
		var desc := tr(def.desc_key)
		if desc != def.desc_key:
			text += "\n" + desc
		_abilities.add_child(_entry(_ability_icon(def, AbilityBinds.key_text(id)), text))

	Modal.clear(_items)
	var shown := Content.visible_items(p.items)
	if shown.is_empty():
		var none := HudStyle.label(16, 400, UiTheme.TEXT_DIM)
		none.text = tr("SHEET_NO_ITEMS")
		_items.add_child(none)
	for item_id: String in shown:
		var def: ItemDef = Content.items[item_id]
		var stacks := int(shown[item_id])
		var color := Content.rarity_color(def.rarity)
		var title := "[b][color=#%s]%s[/color][/b]" % [color.to_html(false), Describe.label(def.name_key, def.id).to_upper()]
		if stacks > 1:
			title += "  [color=#ffffffb3]×%d[/color]" % stacks
		var body := Describe.item(def, stacks).replace("[i]", "[i][color=#ffffff80]").replace("[/i]", "[/color][/i]")
		_items.add_child(_entry(HudWidgets.ItemIcon.new(def, 1), title + "\n" + body))


## Stat id -> what the innate items (ItemDef.innate) add to it.
func _innate_stats() -> Dictionary:
	var out: Dictionary = {}
	for item_id: String in Content.innate_items():
		var def: ItemDef = Content.items[item_id]
		for stat_id: String in def.stats:
			out[stat_id] = float(out.get(stat_id, 0.0)) + float(def.stats[stat_id])
	return out


## An icon on the left, text on the right.
func _entry(icon: Control, bbcode: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(icon)
	var text := RichTextLabel.new()
	text.bbcode_enabled = true
	text.fit_content = true
	text.scroll_active = false
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.add_theme_font_size_override("normal_font_size", 16)
	text.add_theme_font_size_override("bold_font_size", 16)
	text.add_theme_font_size_override("italics_font_size", 15)
	text.add_theme_constant_override("line_separation", 2)
	text.text = bbcode
	row.add_child(text)
	return row


## The ability's icon in a square with its key in the corner.
func _ability_icon(def: AbilityDef, key: String) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(34, 34)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tex := HudStyle.icon(def.mod_id, def.id)
	var mono := HudStyle.monogram(Describe.label(def.name_key, def.id))
	c.draw.connect(func() -> void:
		var r := Rect2(Vector2.ZERO, c.size)
		c.draw_rect(r, Color(def.color, 0.14))
		c.draw_rect(r.grow(-0.5), Color(def.color, 0.7), false, 1.0)
		var font := HudStyle.font(700)
		if tex:
			c.draw_texture_rect(tex, Rect2(c.size / 2 - Vector2(10, 10), Vector2(20, 20)), false, def.color.lightened(0.35))
		else:
			c.draw_string(font, Vector2(6, 22), mono, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, def.color.lightened(0.35))
		var kw := font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		c.draw_rect(Rect2(c.size.x - kw - 5, c.size.y - 13, kw + 5, 13), Color(0.01, 0.02, 0.06, 0.9))
		c.draw_string(font, Vector2(c.size.x - kw - 2.5, c.size.y - 2.5), key, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.WHITE))
	return c


func _column(parent: Control, width: float) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(width, 0)
	box.add_theme_constant_override("separation", 10)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(box)
	return box
