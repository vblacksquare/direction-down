class_name StatSheet
extends Control
## Character sheet, shown while Tab is held: every stat with its current value, every ability with
## level, cost, cooldown and key, every item with its full description for the copies held. What the character has
## from the start (Content.inborn_items) stands apart from the items found. Built from the
## content definitions, so the stats, items and abilities of mods show up here too.
##
## Looks like the HUD: the game darkened behind a slab of ink, stats in a column on the left, abilities and items
## as icon rows on the right.

const STATS_WIDTH := 300.0
const RIGHT_WIDTH := 600.0
const HEIGHT := 560.0

## The player wants to drop one copy of the selected item (mouse wheel selects, "drop_item" drops).
signal drop_requested(item_id: String)

var _slab: Control
var _stats: VBoxContainer
var _inborn_title: Label
var _inborn: VBoxContainer
var _abilities_title: Label
var _abilities: VBoxContainer
## Entry of an ability or innate skill -> its tip (AbilityTip.of_ability, of_skill).
var _tips: Dictionary = {}
var _items_title: Label
var _items: VBoxContainer
var _scroll: ScrollContainer
var _drop_hint: Label
## The items listed, the selected one and whose sheet it is.
var _shown: Array = []
var _selected := 0
var _player: Player


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	var bg := UiTheme.backdrop(0.5)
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
	var slab := InkPanel.make(Vector4(70, 24, 70, 24), Vector2(40, 40), 24)
	slab.rough = 5.0
	center.add_child(slab)
	_slab = slab
	slab.add_child(row)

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
	_scroll = scroll
	_drop_hint = HudStyle.label(15, 400, UiTheme.TEXT_DIM)
	right.add_child(_drop_hint)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scroll.add_child(list)
	_inborn_title = UiTheme.heading(tr("SHEET_INBORN"))
	list.add_child(_inborn_title)
	_inborn = VBoxContainer.new()
	_inborn.add_theme_constant_override("separation", 6)
	_inborn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	list.add_child(_inborn)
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


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or _shown.is_empty():
		return
	var wheel := event as InputEventMouseButton
	if wheel and wheel.pressed and wheel.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		select(_selected + (-1 if wheel.button_index == MOUSE_BUTTON_WHEEL_UP else 1))
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("drop_item"):
		if Pickups.can_drop(_player.character, _shown[_selected]):
			drop_requested.emit(_shown[_selected])
		get_viewport().set_input_as_handled()


## Selects the item at `index` of the list, wrapping round.
func select(index: int) -> void:
	_selected = posmod(index, maxi(_shown.size(), 1))
	refresh(_player)


## Scrolls to an entry, unless the list was rebuilt meanwhile.
func _show_entry(entry: Variant) -> void:
	if _selected == 0:
		# The wheel only selects: this is the way back to what stands above the items.
		_scroll.scroll_vertical = 0
	elif is_instance_valid(entry) and _items.is_ancestor_of(entry):
		_scroll.ensure_control_visible(entry)


## The tip of the ability under `at` (global), or {}.
func tip_at(at: Vector2) -> Dictionary:
	if _scroll.get_global_rect().has_point(at):
		for entry: Control in _tips:
			if entry.get_global_rect().has_point(at):
				return _tips[entry]
	return {}


## Whether `at` (global) is over the sheet's slab, which hides what the HUD has under it.
func covers(at: Vector2) -> bool:
	return _slab.get_global_rect().has_point(at)


## The id of the selected item, "" with no items.
func selected_item() -> String:
	return _shown[_selected] if _selected < _shown.size() else ""


func refresh(p: Player) -> void:
	_player = p
	Modal.clear(_stats)
	var innate := _innate_stats()
	for def: StatDef in Content.stats.values():
		var v := float(p.stats.get(def.id, def.default_value))
		# What every character gets from the game (the movement skills) is not a change.
		var changed := not is_equal_approx(v, def.default_value + float(innate.get(def.id, 0.0)))
		var line := HBoxContainer.new()
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var name_label := HudStyle.label(16, 400, UiTheme.TEXT if changed else UiTheme.TEXT_DIM)
		name_label.text = Describe.label(def.name_key, def.id)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(name_label)
		# Stats that items changed are bright, in the accent colour; the rest dim.
		var value_label := HudStyle.label(16, 600 if changed else 400, Ink.SPIRIT if changed else UiTheme.TEXT_DIM)
		value_label.text = Describe.stat_value(def, v)
		line.add_child(value_label)
		_stats.add_child(line)

	var owned := Abilities.owned(p.items)
	_tips.clear()
	Modal.clear(_inborn)
	var inborn := Content.inborn_items(p.items)
	_inborn_title.visible = not inborn.is_empty()
	for item_id: String in inborn:
		var def: ItemDef = Content.items[item_id]
		_inborn.add_child(_inborn_entry(def, int(inborn[item_id]), owned))
		# Told about here, not once more among the other abilities.
		owned.erase(def.ability)

	Modal.clear(_abilities)
	for id: String in owned:
		var def: AbilityDef = Content.abilities[id]
		var text := _skill_title(def.name_key, def.id, owned[id]) + "  [color=#ffffff8c]%s[/color]" % \
			Describe.ability(def, owned[id])
		var desc := tr(def.desc_key)
		if desc != def.desc_key:
			text += "\n" + desc
		var entry := _entry(_ability_icon(def.mod_id, def.id, def.name_key, AbilityBinds.key_text(id)), text)
		_abilities.add_child(entry)
		_tips[entry] = AbilityTip.of_ability(def, p.items)
	# Innate skills of mods that work by themselves and are in no pack.
	for item_id: String in p.items:
		var def: ItemDef = Content.items.get(item_id)
		if def == null or not def.innate or def.ability != "" or inborn.has(item_id):
			continue
		var stacks := int(p.items[item_id])
		var entry := _entry(_ability_icon(def.mod_id, def.id, def.name_key, ""), _skill_title(def.name_key, def.id, stacks))
		_abilities.add_child(entry)
		_tips[entry] = AbilityTip.of_skill(def, stacks)
	_abilities_title.visible = _abilities.get_child_count() > 0

	Modal.clear(_items)
	var shown := Content.visible_items(p.items)
	_shown = shown.keys()
	_selected = clampi(_selected, 0, maxi(_shown.size() - 1, 0))
	_drop_hint.visible = not shown.is_empty() and p.alive
	_drop_hint.text = tr("SHEET_DROP_HINT") % Binds.text(_drop_event())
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
		if def.pack != "":
			title += "  [color=#ffffff80]%s[/color]" % Content.pack_name(def)
		if item_id == selected_item():
			title = "▶ " + title
			if p.alive:
				title += "  [color=#ffffff80]%s[/color]" % (tr("SHEET_DROP") % Binds.text(_drop_event())
					if Pickups.can_drop(p.character, item_id) else tr("SHEET_KEPT"))
		var body := Describe.item(def, stacks).replace("[i]", "[i][color=#ffffff80]").replace("[/i]", "[/color][/i]")
		var entry := _entry(HudWidgets.ItemIcon.new(def, 1), title + "\n" + body)
		_items.add_child(entry)
		if item_id == selected_item():
			# Once laid out, so that the list knows where the entry is.
			_show_entry.call_deferred(entry)


static func _drop_event() -> InputEvent:
	var events := InputMap.action_get_events("drop_item") if InputMap.has_action("drop_item") else []
	return events[0] if not events.is_empty() else null


## Stat id -> what the innate items (ItemDef.innate) add to it.
func _innate_stats() -> Dictionary:
	var out: Dictionary = {}
	for item_id: String in Content.innate_items():
		var def: ItemDef = Content.items[item_id]
		for stat_id: String in def.stats:
			out[stat_id] = float(out.get(stat_id, 0.0)) + float(def.stats[stat_id])
	return out


## One of the abilities a character has from the start. `owned`: ability id -> copies of the items that grant it.
func _inborn_entry(def: ItemDef, stacks: int, owned: Dictionary) -> Control:
	var ability: AbilityDef = Content.abilities.get(def.ability)
	var level := int(owned.get(def.ability, stacks))
	var title := _skill_title(def.name_key, def.id, level, Content.rarity_color(def.rarity))
	var entry: Control
	if ability == null:
		entry = _entry(HudWidgets.ItemIcon.new(def, 1, HudWidgets.ItemIcon.SMALL), title + "  " + Describe.item(def, stacks, false).replace("\n", " · "))
		_tips[entry] = AbilityTip.of_skill(def, stacks)
		return entry
	title += "  [color=#ffffff8c]%s[/color]" % Describe.ability(ability, level)
	var text := tr(ability.desc_key)
	if text == ability.desc_key:
		text = Describe.item(def, stacks, false)
	entry = _entry(_ability_icon(ability.mod_id, ability.id, ability.name_key, AbilityBinds.key_text(ability.id)), title + "\n" + text)
	_tips[entry] = AbilityTip.of_ability(ability, _player.items)
	return entry


## The name of an ability and its level.
func _skill_title(name_key: String, id: String, level: int, color := Ink.BONE) -> String:
	return "[b][color=#%s]%s[/color]  [color=#%s]%s[/color][/b]" % [color.to_html(false),
		Describe.label(name_key, id).to_upper(), Ink.SPIRIT.to_html(false), Describe.level(level)]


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


## The ability's icon on a scrap of ink with its key in the corner.
func _ability_icon(mod_id: String, id: String, name_key: String, key: String) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(36, 36)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tex := HudStyle.icon(mod_id, id)
	var mono := HudStyle.monogram(Describe.label(name_key, id))
	c.draw.connect(func() -> void:
		HudWidgets.paint_icon(c, Rect2(0, 0, 36, 36), tex, mono, Ink.BONE, 24.0)
		var font := HudStyle.display()
		var p := Vector2(36.0 - font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x, 35.0)
		c.draw_string_outline(font, p, key, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 6, Ink.INK)
		c.draw_string(font, p, key, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Ink.SPIRIT))
	return c


func _column(parent: Control, width: float) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(width, 0)
	box.add_theme_constant_override("separation", 10)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(box)
	return box
