class_name StatSheet
extends Control
## Character sheet, shown while Tab is held. The middle of the screen stays clear, so the hero can run on: stats in a
## panel on the left, abilities and items as icons in a panel on the right, buffs and debuffs in a strip at the
## top. The cursor is free; whatever it is on is told about in full by a HoverTip (the HUD shows it).
## What the character has from the start (Content.inborn_items) stands apart from the items found. Built from the
## content definitions, so the stats, items and abilities of mods show up here too.

const STATS_WIDTH := 270.0
## Six items to a row.
const RIGHT_WIDTH := 330.0
const ITEM_SIDE := 50.0
const ABILITY_SIDE := 44.0
const GAP := 6
const TOP := 12.0
## Left free under the panels: the health on the left, the abilities on the right.
const BOTTOM := 128.0
const EFFECTS_WIDTH := 340.0
const STAT_FONT := 15

## The player wants to drop one copy of the item under the cursor ("drop_item").
signal drop_requested(item_id: String)

var _panels: Array[Control] = []
var _stats: VBoxContainer
var _run: Label
var _inborn_title: Label
var _inborn: HFlowContainer
var _abilities_title: Label
var _abilities: HFlowContainer
var _items_title: Label
var _items: HFlowContainer
var _items_scroll: ScrollContainer
var _no_items: Label
var _drop_hint: Label
var _strip: Control
var _effects: HFlowContainer
var _no_effects: Label
## Chips of the strip, by effect index or barrier type.
var _chips: Dictionary = {}
## Whatever can be pointed at -> func() -> Dictionary, its tip (HoverTip).
var _tips: Dictionary = {}
## Item cell -> item id.
var _cells: Dictionary = {}
## The items listed, the rarest first.
var _shown: Array = []
var _mark: Control
var _hovered: Control
var _player: Player


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	var bg := UiTheme.backdrop(0.2)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var left := _panel(Vector4(24, 12, 20, 12), Vector2(0, 26), Vector4(40, 0, 0, 0), STATS_WIDTH, false)
	_stats = _list(left, 0)

	var right := _panel(Vector4(22, 12, 20, 12), Vector2(26, 0), Vector4(0, 0, 40, 0), RIGHT_WIDTH, true)
	_run = HudStyle.caption(19, UiStyle.text_dim)
	_run.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(_run)
	var list := _list(right, 6)
	_items_scroll = list.get_parent()
	_inborn_title = _heading(list, "SHEET_INBORN")
	_inborn = _flow(list)
	_abilities_title = _heading(list, "SHEET_ABILITIES")
	_abilities = _flow(list)
	_items_title = _heading(list, "SHEET_ITEMS")
	_items = _flow(list)
	_no_items = _note(list, "SHEET_NO_ITEMS")
	_drop_hint = _note(right, "")

	var strip := InkPanel.make(Vector4(26, 6, 26, 8), Vector2(14, 14), 9)
	add_child(strip)
	strip.set_anchors_preset(Control.PRESET_CENTER_TOP)
	strip.grow_horizontal = Control.GROW_DIRECTION_BOTH
	strip.offset_left = 0.0
	strip.offset_right = 0.0
	_panels.append(strip)
	_strip = strip
	set_strip_top(TOP)
	var box := _box(3)
	box.custom_minimum_size = Vector2(EFFECTS_WIDTH, 0)
	strip.add_child(box)
	_heading(box, "SHEET_EFFECTS", 18)
	_effects = _flow(box)
	_effects.add_theme_constant_override("h_separation", 14)
	_no_effects = _note(box, "SHEET_NO_EFFECTS")

	_mark = Control.new()
	_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mark.draw.connect(func() -> void:
		Ink.paint_stroke(_mark.get_canvas_item(), Rect2(0, _mark.size.y - 3.0, _mark.size.x, 5.0), UiStyle.spirit))
	_mark.resized.connect(_mark.queue_redraw)
	add_child(_mark)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event.is_action_pressed("drop_item"):
		return
	var item_id := hovered_item()
	if item_id != "" and _player.alive and Pickups.can_drop(_player.character, item_id):
		drop_requested.emit(item_id)
	get_viewport().set_input_as_handled()


## What `at` (global) is over, or null.
func entry_at(at: Vector2) -> Control:
	for entry: Control in _tips:
		if entry.is_visible_in_tree() and entry.get_global_rect().has_point(at):
			# What is scrolled out of its list is not there.
			var node := entry.get_parent()
			while node != self and not node is ScrollContainer:
				node = node.get_parent()
			if node == self or (node as Control).get_global_rect().has_point(at):
				return entry
	return null


## Marks what is under the cursor.
func hover(at: Vector2) -> void:
	_hovered = entry_at(at)
	_mark.visible = _hovered != null
	if _hovered:
		var r := _hovered.get_global_rect()
		_mark.global_position = r.position
		_mark.size = r.size


## The tip of what is under `at` (global), or {}.
func tip_at(at: Vector2) -> Dictionary:
	var entry := entry_at(at)
	return (_tips[entry] as Callable).call() if entry else {}


## Whether an entry is one of the effects at the top, not of the lists at the sides.
func in_strip(entry: Control) -> bool:
	return _strip.is_ancestor_of(entry)


## Whether `at` (global) is over one of the sheet's panels, which hide what the HUD has under them.
func covers(at: Vector2) -> bool:
	return _panels.any(func(c: Control) -> bool: return c.get_global_rect().has_point(at))


## The id of the item under the cursor, "" when there is none.
func hovered_item() -> String:
	return _cells.get(_hovered, "") if is_instance_valid(_hovered) else ""


## What the HUD says at the top of the screen, where the panels are now: currency, time, difficulty.
func set_run(text: String) -> void:
	_run.text = text


## Where the strip of effects starts: lower while the boss's health is above it.
func set_strip_top(y: float) -> void:
	_strip.offset_top = y
	_strip.offset_bottom = y


## Builds the sheet anew. What changes by itself (effects, barriers) is in update().
func refresh(p: Player) -> void:
	_player = p
	_hovered = null
	_mark.visible = false
	_tips.clear()
	_cells.clear()
	_chips.clear()
	Modal.clear(_effects)
	_list_stats(p)
	_list_abilities(p)
	_list_items(p)
	update(p)


## The strip of buffs and debuffs: called every frame while the sheet is open.
func update(p: Player) -> void:
	var now: Dictionary = {}
	for buff: bool in [true, false]:
		for e: int in p.effects:
			var def := Effects.defs()[e]
			if def.buff == buff:
				var sign_text := "+ " if buff else "− "
				var stacks := int(p.effects[e][1])
				now[e] = [sign_text + Describe.label(def.name_key, def.id) + (" ×%d" % stacks if stacks > 1 else ""),
					def.color.lightened(0.25), float(p.effects[e][0]), def.duration]
		if buff:
			for k in Barriers.TYPES.size():
				if p.barrier[k] >= 1.0:
					now[Barriers.TYPES[k]] = ["+ %s %d" % [tr("TIP_BARRIER"), ceili(p.barrier[k])], UiStyle.barrier, 0.0, 0.0]
	for key: Variant in _chips.keys():
		if not now.has(key):
			var gone: Control = _chips[key]
			_chips.erase(key)
			_tips.erase(gone)
			_effects.remove_child(gone)
			gone.queue_free()
	for key: Variant in now:
		if not _chips.has(key):
			var chip := EffectChip.new()
			_effects.add_child(chip)
			_chips[key] = chip
			_tips[chip] = _effect_tip.bind(key)
		(_chips[key] as EffectChip).callv("show_state", now[key])
	_no_effects.visible = now.is_empty()
	_effects.visible = not now.is_empty()


func _effect_tip(key: Variant) -> Dictionary:
	if key is String:
		return HoverTip.of_barrier(key, _player.barrier[Barriers.TYPES.find(key)])
	return HoverTip.of_effect(Effects.defs()[key], _player.effects[key]) if _player.effects.has(key) else {}


func _list_stats(p: Player) -> void:
	Modal.clear(_stats)
	var innate := _innate_stats()
	var groups: Dictionary = {}  # group -> rows
	for def: StatDef in Content.stats.values():
		var v := float(p.stats.get(def.id, def.default_value))
		# What every character gets from the game (the movement skills) is not a change.
		var changed := not is_equal_approx(v, def.default_value + float(innate.get(def.id, 0.0)))
		# A flag as everybody has it says nothing: the skill behind it is among the abilities.
		if def.flag and not changed:
			continue
		if not groups.has(def.group):
			groups[def.group] = []
		groups[def.group].append(_stat_row(def, v, changed))
	for group: String in groups:
		var title := HudStyle.caption(19)
		title.text = Describe.label("STAT_GROUP_" + group.to_upper(), group).to_upper()
		_stats.add_child(title)
		for row: Control in groups[group]:
			_stats.add_child(row)


func _stat_row(def: StatDef, v: float, changed: bool) -> Control:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var name_label := HudStyle.label(STAT_FONT, 400, UiStyle.text if changed else UiStyle.text_dim)
	name_label.text = Describe.label(def.name_key, def.id)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(name_label)
	# Stats that items changed are bright, in the accent colour; the rest dim.
	var value_label := HudStyle.label(STAT_FONT, 600 if changed else 400, UiStyle.spirit if changed else UiStyle.text_dim)
	value_label.text = Describe.stat_value(def, v)
	row.add_child(value_label)
	_tips[row] = func() -> Dictionary: return HoverTip.of_stat(def, _player)
	return row


func _list_abilities(p: Player) -> void:
	var owned := Abilities.owned(p.items)
	Modal.clear(_inborn)
	var inborn := Content.inborn_items(p.items)
	for item_id: String in inborn:
		var def: ItemDef = Content.items[item_id]
		var ability: AbilityDef = Content.abilities.get(def.ability)
		if ability:
			_add_ability(_inborn, ability, int(owned.get(def.ability, 1)))
			# Told about here, not once more among the other abilities.
			owned.erase(def.ability)
		else:
			_add_skill(_inborn, def, int(inborn[item_id]))
	_inborn_title.visible = not inborn.is_empty()
	_inborn.visible = _inborn_title.visible
	Modal.clear(_abilities)
	for id: String in owned:
		_add_ability(_abilities, Content.abilities[id], owned[id])
	# Innate skills of mods that work by themselves and are in no pack.
	for item_id: String in p.items:
		var def: ItemDef = Content.items.get(item_id)
		if def and def.innate and def.ability == "" and not inborn.has(item_id):
			_add_skill(_abilities, def, int(p.items[item_id]))
	_abilities_title.visible = _abilities.get_child_count() > 0
	_abilities.visible = _abilities_title.visible


func _add_ability(to: Control, def: AbilityDef, level: int) -> void:
	var icon := AbilityIcon.new(def.mod_id, def.id, def.name_key, level, AbilityBinds.key_text(def.id))
	to.add_child(icon)
	_tips[icon] = func() -> Dictionary: return HoverTip.of_ability(def, _player.items)


func _add_skill(to: Control, def: ItemDef, level: int) -> void:
	var icon := AbilityIcon.new(def.mod_id, def.id, def.name_key, level, "")
	to.add_child(icon)
	_tips[icon] = func() -> Dictionary: return HoverTip.of_skill(def, level)


func _list_items(p: Player) -> void:
	Modal.clear(_items)
	var shown := Content.visible_items(p.items)
	_shown.clear()
	var rarities := Content.rarities.keys()
	rarities.reverse()
	for rarity: String in rarities:
		_shown.append_array(shown.keys().filter(func(id: String) -> bool: return Content.items[id].rarity == rarity))
	# A rarity nobody registered: last.
	_shown.append_array(shown.keys().filter(func(id: String) -> bool: return id not in _shown))
	_no_items.visible = _shown.is_empty()
	_items.visible = not _shown.is_empty()
	_drop_hint.visible = not _shown.is_empty() and p.alive
	_drop_hint.text = tr("SHEET_DROP_HINT") % Binds.text(Binds.event_of("drop_item"))
	for item_id: String in _shown:
		var def: ItemDef = Content.items[item_id]
		var stacks := int(shown[item_id])
		var cell := HudWidgets.ItemIcon.new(def, stacks, ITEM_SIDE)
		_items.add_child(cell)
		_cells[cell] = item_id
		_tips[cell] = func() -> Dictionary: return HoverTip.of_item(def, stacks, _drop_text(item_id))


func _drop_text(item_id: String) -> String:
	if not _player.alive:
		return ""
	return tr("SHEET_DROP") % Binds.text(Binds.event_of("drop_item")) if Pickups.can_drop(_player.character, item_id) \
		else tr("SHEET_KEPT")


## Stat id -> what the innate items (ItemDef.innate) add to it.
func _innate_stats() -> Dictionary:
	var out: Dictionary = {}
	for item_id: String in Content.innate_items():
		var def: ItemDef = Content.items[item_id]
		for stat_id: String in def.stats:
			out[stat_id] = float(out.get(stat_id, 0.0)) + float(def.stats[stat_id])
	return out


## A slab along one side of the screen, over its edge; returns the column inside.
func _panel(margins: Vector4, p_cut: Vector2, bleed: Vector4, width: float, on_right: bool) -> VBoxContainer:
	var slab := InkPanel.make(margins, p_cut, 24 + _panels.size(), bleed)
	# Takes the mouse, so that the wheel scrolls the list under it.
	slab.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(slab)
	slab.set_anchors_preset(Control.PRESET_RIGHT_WIDE if on_right else Control.PRESET_LEFT_WIDE)
	slab.grow_horizontal = Control.GROW_DIRECTION_BEGIN if on_right else Control.GROW_DIRECTION_END
	slab.offset_left = 0.0
	slab.offset_right = 0.0
	slab.offset_top = TOP
	slab.offset_bottom = -BOTTOM
	_panels.append(slab)
	var box := _box(6)
	box.custom_minimum_size = Vector2(width, 0)
	slab.add_child(box)
	return box


## A scrolling list that takes the height the rest of its panel leaves.
func _list(parent: Control, separation: int) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(scroll)
	var box := _box(separation)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)
	return box


func _box(separation: int) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", separation)
	return box


func _flow(parent: Control) -> HFlowContainer:
	var flow := HFlowContainer.new()
	flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flow.add_theme_constant_override("h_separation", GAP)
	flow.add_theme_constant_override("v_separation", GAP)
	parent.add_child(flow)
	return flow


func _heading(parent: Control, key: String, size_px: int = 21) -> Label:
	var label := UiTheme.heading(tr(key), size_px)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label


func _note(parent: Control, key: String) -> Label:
	var label := HudStyle.label(15, 400, UiStyle.text_dim)
	label.text = tr(key) if key != "" else ""
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label


## An ability's icon on a scrap of ink, its level in one corner and its key in the other.
class AbilityIcon:
	extends Control

	var _tex: Texture2D
	var _mono := ""
	var _level := ""
	var _key := ""

	func _init(mod_id: String, id: String, name_key: String, level: int, key: String) -> void:
		custom_minimum_size = Vector2(ABILITY_SIDE, ABILITY_SIDE)
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_tex = HudStyle.icon(mod_id, id)
		_mono = HudStyle.monogram(Describe.label(name_key, id))
		_level = str(level) if level > 1 else ""
		_key = key

	func _draw() -> void:
		HudWidgets.paint_icon(self, Rect2(Vector2.ZERO, size), _tex, _mono, UiStyle.bone, ABILITY_SIDE * 0.64)
		_corner(_level, Vector2(2.0, 14.0), UiStyle.bone)
		var w := HudStyle.display().get_string_size(_key, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		_corner(_key, Vector2(size.x - w, size.y - 1.0), UiStyle.spirit)

	func _corner(text: String, at: Vector2, color: Color) -> void:
		var font := HudStyle.display()
		draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 6, UiStyle.ink)
		draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, color)


## A buff or a debuff: its name in its colour, the seconds left and a stroke that runs out with them.
class EffectChip:
	extends VBoxContainer

	var _name: Label
	var _time: Label
	var _bar: HudWidgets.ThinBar

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_theme_constant_override("separation", 0)
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 7)
		add_child(row)
		_name = HudStyle.caption(18)
		row.add_child(_name)
		_time = HudStyle.caption(18, UiStyle.text_dim)
		row.add_child(_time)
		_bar = HudWidgets.ThinBar.new(UiStyle.bone, 5)
		add_child(_bar)

	## `left` of `whole` seconds; 0 of 0 for what has no known end.
	func show_state(text: String, color: Color, left: float, whole: float) -> void:
		_name.text = text.to_upper()
		_name.add_theme_color_override("font_color", color)
		_time.visible = whole > 0.0
		_time.text = Describe.t("TIP_SECONDS") % ("%.1f" % maxf(left, 0.0))
		_bar.set_color(color)
		_bar.set_ratio(left / whole if whole > 0.0 else 1.0)
