class_name StatSheet
extends Control
## Character sheet, opened and closed with Tab. The middle of the screen stays clear, so the hero can run on. On the left
## the few stats that matter most in large digits (StatDef.headline) and under them only those that something has
## changed; on the right the items found, the rarest first, each with what it gives under it. Effects float at the top
## while there are any. Abilities and passives are not repeated: the HUD's bar stays in sight, with the same tips.
## The cursor is free; whatever it is on is told about in full by a HoverTip (the HUD shows it). Built from the
## content definitions, so the stats and items of mods show up here too. With others in the match, arrows over the
## numbers turn the sheet to theirs, to be looked at only (Hud.cycle_sheet).

const STATS_WIDTH := 236.0
## Five items to a row, and room for the scroll bar.
const RIGHT_WIDTH := 302.0
const GAP := 5
const TOP := 12.0
## Left free under the panels: the health on the left, the abilities on the right.
const BOTTOM := 146.0
const BOTTOM_RIGHT := 128.0
const EFFECTS_WIDTH := 340.0
## How far the inner side of a panel leans in, and what is left between it and the text where it is nearest.
const LEAN := 14.0
const EDGE := 22.0
const STAT_FONT := 16
const HEADLINE_FONT := 40

## The player wants to drop one copy of the item under the cursor ("drop_item").
signal drop_requested(item_id: String)
## The arrows: to the next player (step 1) or the one before (-1).
signal cycle_requested(step: int)

var _panels: Array[Control] = []
## Whose sheet this is: the character's name over the numbers.
var _hero: Label
## What the hero comes to (Power), beside the name.
var _power: Label
## Over it while there is more than one player: the arrows, the player's name and place, their state and the keys.
var _switcher: VBoxContainer
var _arrows: Array[Button] = []
var _who: Label
var _place: Label
var _state: Label
var _keys: Label
var _headlines: GridContainer
var _stats: VBoxContainer
var _unchanged: Label
## Stat id -> its value label, and for a headline the label of its change.
var _values: Dictionary = {}
var _changes: Dictionary = {}
## Stat id -> what it is without anything found.
var _usual: Dictionary = {}
var _gold: Label
var _time: Label
var _difficulty: Label
## func() -> Dictionary: the tip over the difficulty (the HUD's).
var difficulty_tip := Callable()
var _count: Label
var _items: HFlowContainer
var _items_scroll: ScrollContainer
var _no_items: Label
var _drop_hint: Label
var _effects: HFlowContainer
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

	var left := _panel(Vector4(26, 14, LEAN + EDGE, 12), Vector2(0, LEAN), Vector4(40, 0, 0, 0), STATS_WIDTH, false)
	_switcher = _make_switcher()
	left.add_child(_switcher)
	var facts := _list(left, 0)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_theme_constant_override("separation", 8)
	facts.add_child(head)
	_hero = HudStyle.caption(28, UiStyle.spirit)
	_hero.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_hero.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_hero)
	_power = HudStyle.label(14, 400, UiStyle.text_dim)
	_power.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_power)
	facts.add_child(UiTheme.rule())
	facts.add_child(_gap(6))
	_headlines = GridContainer.new()
	_headlines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_headlines.columns = 2
	_headlines.add_theme_constant_override("h_separation", 8)
	_headlines.add_theme_constant_override("v_separation", 6)
	facts.add_child(_headlines)
	facts.add_child(_gap(8))
	facts.add_child(UiTheme.rule())
	facts.add_child(_gap(6))
	_stats = _box(1)
	facts.add_child(_stats)
	facts.add_child(_gap(6))
	_unchanged = _note(facts, "SHEET_UNCHANGED")

	var right := _panel(Vector4(LEAN + EDGE, 14, 20, 12), Vector2(LEAN, 0), Vector4(0, 0, 40, 0), RIGHT_WIDTH, true)
	var run := HBoxContainer.new()
	run.mouse_filter = Control.MOUSE_FILTER_IGNORE
	run.alignment = BoxContainer.ALIGNMENT_END
	run.add_theme_constant_override("separation", 12)
	right.add_child(run)
	_gold = HudStyle.caption(19, UiStyle.gold)
	_time = HudStyle.caption(19)
	_difficulty = HudStyle.caption(19, UiStyle.text_dim)
	for part: Label in [_gold, _time, _difficulty]:
		run.add_child(part)
	right.add_child(UiTheme.rule())
	var title := HBoxContainer.new()
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(title)
	var title_text := HudStyle.caption(21)
	title_text.text = "SHEET_ITEMS"
	title_text.uppercase = true
	title_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_child(title_text)
	_count = HudStyle.caption(21, UiStyle.text_dim)
	title.add_child(_count)
	var list := _list(right, 6)
	_items_scroll = list.get_parent()
	_items = _flow(list)
	_items.add_theme_constant_override("v_separation", 10)
	_no_items = _note(list, "SHEET_NO_ITEMS")
	_drop_hint = _note(right, "")

	# No slab under the effects: like the health of the HUD they are readable over the world.
	_effects = _flow(self)
	_effects.alignment = FlowContainer.ALIGNMENT_CENTER
	_effects.add_theme_constant_override("h_separation", 18)
	_effects.add_theme_constant_override("v_separation", 3)
	_effects.custom_minimum_size = Vector2(EFFECTS_WIDTH, 0)
	_effects.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_effects.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_effects.offset_left = 0.0
	_effects.offset_right = 0.0
	_panels.append(_effects)
	set_strip_top(TOP)
	_effects.resized.connect(_fit_strip)
	resized.connect(_fit_strip)

	_mark = Control.new()
	_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mark.draw.connect(func() -> void:
		Ink.paint_stroke(_mark.get_canvas_item(), Rect2(0, _mark.size.y - 3.0, _mark.size.x, 5.0), UiStyle.spirit))
	_mark.resized.connect(_mark.queue_redraw)
	add_child(_mark)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var step := int(event.is_action_pressed("sheet_next")) - int(event.is_action_pressed("sheet_prev"))
	if step != 0:
		var focused := get_viewport().gui_get_focus_owner()
		if _switcher.visible and not (focused is LineEdit or focused is TextEdit):
			cycle_requested.emit(step)
			Gamepad.take(event)
			get_viewport().set_input_as_handled()
		return
	if not event.is_action_pressed("drop_item"):
		return
	var item_id := hovered_item()
	if item_id != "" and _player.is_local and _player.alive and Pickups.can_drop(_player.character, item_id):
		drop_requested.emit(item_id)
	get_viewport().set_input_as_handled()


func _exit_tree() -> void:
	Gamepad.click_on_sheet = false


## Whether `at` (global) is over one of the arrows.
func on_arrow(at: Vector2) -> bool:
	return _switcher.is_visible_in_tree() and _arrows.any(
		func(b: Button) -> bool: return b.get_global_rect().has_point(at))


## The line over the numbers: `p` is the `at`th (from 0) of `total` players; nothing to switch with one.
func set_switcher(p: Player, at: int, total: int) -> void:
	_switcher.visible = total > 1
	if total < 2:
		return
	var team := TeamLook.of(p.world, p.peer_id)
	_who.text = (TeamLook.sign_of(team) + " " if team else "") + p.player_name.to_upper()
	_who.add_theme_color_override("font_color", TeamLook.color_of(team) if team else UiStyle.bone)
	_place.text = "(%d/%d)" % [at + 1, total]
	_state.visible = not p.alive
	_state.text = TeammateInfo.status(p).to_upper()
	_keys.text = tr("SHEET_SWITCH_HINT") % [Binds.hint("sheet_prev"), Binds.hint("sheet_next")]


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


## More effects than there is room for under each other, as cards and mods may bring, are drawn smaller.
func _fit_strip() -> void:
	var room := size.y - _effects.offset_top - TOP
	var fits := clampf(room / maxf(_effects.size.y, 1.0), 0.3, 1.0) if room > 0.0 else 1.0
	_effects.pivot_offset = Vector2(_effects.size.x / 2.0, 0.0)
	_effects.scale = Vector2(fits, fits)


## Whether an entry is one of the effects at the top, not of the lists at the sides.
func in_strip(entry: Control) -> bool:
	return _effects.is_ancestor_of(entry)


## Whether `at` (global) is over one of the sheet's panels, which hide what the HUD has under them.
func covers(at: Vector2) -> bool:
	return _panels.any(func(c: Control) -> bool: return c.is_visible_in_tree() and c.get_global_rect().has_point(at))


## Everything that can be pointed at, for a gamepad's cursor.
func entries() -> Array:
	return _tips.keys()


## The id of the item under the cursor, "" when there is none.
func hovered_item() -> String:
	return _cells.get(_hovered, "") if is_instance_valid(_hovered) else ""


## What the HUD says at the top of the screen, where the panels are now: currency, time, the stage of threat.
func set_run(gold: String, time: String, difficulty: String, color: Color = UiStyle.text_dim) -> void:
	_gold.text = gold
	_time.text = time
	_difficulty.text = difficulty
	_difficulty.add_theme_color_override("font_color", color)


## Where the strip of effects starts: lower while the boss's health is above it.
func set_strip_top(y: float) -> void:
	_effects.offset_top = y
	_effects.offset_bottom = y
	_fit_strip()


## Builds the sheet anew. What changes by itself (effects, barriers, stats that go by the mana) is in update().
func refresh(p: Player) -> void:
	if p != _player:
		_items_scroll.scroll_vertical = 0
	_player = p
	_hovered = null
	_mark.visible = false
	_tips.clear()
	_cells.clear()
	_chips.clear()
	Modal.clear(_effects)
	var hero: CharacterDef = Content.characters.get(p.character)
	_hero.text = Describe.label(hero.name_key, hero.id).to_upper() if hero else p.player_name.to_upper()
	_power.text = tr("POWER_HERO") % Describe.power(Power.of_hero(p))
	_list_stats(p)
	_list_items(p)
	if difficulty_tip.is_valid():
		_tips[_difficulty] = difficulty_tip
	update(p)


## The numbers, buffs and debuffs: called every frame while the sheet is open.
func update(p: Player) -> void:
	_update_stats(p)
	var now: Dictionary = {}
	for buff: bool in [true, false]:
		for e: int in p.effects:
			var def := Effects.defs()[e]
			if def.buff == buff:
				var stacks := int(p.effects[e][1])
				now[e] = [HudStyle.icon(def.mod_id, "effect_" + def.id),
					Describe.label(def.name_key, def.id) + (" ×%d" % stacks if stacks > 1 else ""), def.color.lightened(0.25), float(p.effects[e][0]), def.duration]
		if buff:
			for k in Barriers.TYPES.size():
				if p.barrier[k] >= 1.0:
					now[Barriers.TYPES[k]] = [null, "%s %d" % [tr("TIP_BARRIER"), ceili(p.barrier[k])], UiStyle.barrier, 0.0, 0.0]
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
	_effects.visible = not now.is_empty()


func _effect_tip(key: Variant) -> Dictionary:
	if key is String:
		return HoverTip.of_barrier(key, _player.barrier[Barriers.TYPES.find(key)])
	return HoverTip.of_effect(Effects.defs()[key], _player.effects[key]) if _player.effects.has(key) else {}


func _list_stats(p: Player) -> void:
	Modal.clear(_headlines)
	Modal.clear(_stats)
	_values.clear()
	_changes.clear()
	var innate := _innate_stats()
	var character: CharacterDef = Content.characters.get(p.character)
	var own: Dictionary = character.stats if character else {}
	var groups: Dictionary = {}  # group -> rows
	for def: StatDef in Content.stats.values():
		# What every character gets from the game (the movement skills), and what this one is born with, is no change.
		_usual[def.id] = float(own.get(def.id, def.default_value)) + float(innate.get(def.id, 0.0))
		if not _is_listed(def, p):
			continue
		var entry := _headline(def) if def.headline else _stat_row(def)
		if def.headline:
			_headlines.add_child(entry)
		else:
			if not groups.has(def.group):
				groups[def.group] = []
			groups[def.group].append(entry)
		_tips[entry] = func() -> Dictionary: return HoverTip.of_stat(def, _player)
	for rows: Array in groups.values():
		if _stats.get_child_count() > 0:
			_stats.add_child(_gap(6))
		for row: Control in rows:
			_stats.add_child(row)
	_unchanged.visible = _values.size() < Content.stats.size()


func _is_listed(def: StatDef, p: Player) -> bool:
	return def.headline or not is_equal_approx(_value(def, p), _usual[def.id])


static func _value(def: StatDef, p: Player) -> float:
	return float(p.stats.get(def.id, def.default_value))


## Writes the numbers into their labels; lists the stats anew only when others than before have changed.
func _update_stats(p: Player) -> void:
	for def: StatDef in Content.stats.values():
		if _is_listed(def, p) != _values.has(def.id):
			for list: Control in [_headlines, _stats]:
				for entry in list.get_children():
					_tips.erase(entry)
			_hovered = null
			_list_stats(p)
			break
	for def: StatDef in Content.stats.values():
		if not _values.has(def.id):
			continue
		var v := _value(def, p)
		var value_label: Label = _values[def.id]
		if not def.headline:
			value_label.text = Describe.stat_value(def, _rounded(v))
			continue
		value_label.text = Describe.amount(_rounded(v), def.unit, is_zero_approx(def.default_value))
		# Four digits of percent push this slab into the other one in the largest interface: how many times it is.
		if def.unit == "%" and is_zero_approx(def.default_value) and v >= 1000.0:
			value_label.text = "×%d" % roundi(1.0 + v / 100.0)
		var usual: float = _usual[def.id]
		var change: Label = _changes[def.id]
		change.visible = not is_equal_approx(v, usual) and not is_zero_approx(usual)
		change.text = Describe.amount(_rounded(v - usual), def.unit, true)


## A stat in large digits, its short name under it and next to that how far it is from the usual, unless that is 0:
## then the digits say it themselves.
func _headline(def: StatDef) -> Control:
	var box := _box(-6)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var value := HudStyle.caption(HEADLINE_FONT)
	box.add_child(value)
	_values[def.id] = value
	var under := HBoxContainer.new()
	under.mouse_filter = Control.MOUSE_FILTER_IGNORE
	under.add_theme_constant_override("separation", 6)
	box.add_child(under)
	var name_label := HudStyle.label(STAT_FONT, 400, UiStyle.text_dim)
	name_label.text = Describe.stat_short(def)
	under.add_child(name_label)
	var change := HudStyle.label(STAT_FONT, 600, UiStyle.spirit)
	under.add_child(change)
	_changes[def.id] = change
	return box


## Without the fractions that only make a number harder to read; the tip has it exactly.
static func _rounded(v: float) -> float:
	return snappedf(v, 1.0 if absf(v) >= 10.0 else 0.01)


func _stat_row(def: StatDef) -> Control:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var name_label := HudStyle.label(STAT_FONT)
	name_label.text = Describe.label(def.name_key, def.id)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(name_label)
	var value_label := HudStyle.label(STAT_FONT, 600, UiStyle.spirit)
	row.add_child(value_label)
	_values[def.id] = value_label
	return row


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
	_drop_hint.visible = not _shown.is_empty() and p.is_local and p.alive
	_drop_hint.text = tr("SHEET_DROP_HINT") % Binds.hint("drop_item")
	var copies := 0
	for item_id: String in _shown:
		var def: ItemDef = Content.items[item_id]
		var stacks := int(shown[item_id])
		copies += stacks
		var cell := ItemCell.new(def, stacks)
		_items.add_child(cell)
		_cells[cell] = item_id
		_tips[cell] = func() -> Dictionary: return HoverTip.of_item(def, stacks, _drop_text(item_id), _player.stats,
			StatLevels.of_item(def, stacks, _player.raised))
	_count.text = str(copies) if copies > 0 else ""


func _drop_text(item_id: String) -> String:
	if not _player.is_local or not _player.alive:
		return ""
	return tr("SHEET_DROP") % Binds.hint("drop_item") if Pickups.can_drop(_player.character, item_id) \
		else tr("SHEET_KEPT")


## Stat id -> what the innate items (ItemDef.innate) add to it.
func _innate_stats() -> Dictionary:
	var out: Dictionary = {}
	for item_id: String in Content.innate_items(_player.character):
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
	slab.offset_bottom = -(BOTTOM_RIGHT if on_right else BOTTOM)
	_panels.append(slab)
	var box := _box(6)
	box.custom_minimum_size = Vector2(width, 0)
	slab.add_child(box)
	return box


func _make_switcher() -> VBoxContainer:
	var box := _box(0)
	box.visible = false
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)
	box.add_child(row)
	_who = HudStyle.caption(21)
	_who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_who.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_who.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_who.clip_text = true
	_who.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_place = HudStyle.caption(18, UiStyle.text_dim)
	for step: int in [-1, 1]:
		var arrow := Button.new()
		arrow.text = "◀" if step < 0 else "▶"
		# Not for the keyboard's or the gamepad's focus: they have keys of their own.
		arrow.focus_mode = Control.FOCUS_NONE
		arrow.custom_minimum_size = Vector2(28, 30)
		arrow.add_theme_font_size_override("font_size", 18)
		# No slab of a menu's button round a sign this small: the name between them needs the room.
		for state: String in ["normal", "hover", "pressed", "focus"]:
			arrow.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		arrow.add_theme_color_override("font_color", UiStyle.text_dim)
		arrow.add_theme_color_override("font_hover_color", UiStyle.spirit)
		arrow.add_theme_color_override("font_pressed_color", UiStyle.bone)
		arrow.pressed.connect(func() -> void: cycle_requested.emit(step))
		_arrows.append(arrow)
	for part: Control in [_arrows[0], _who, _place, _arrows[1]]:
		row.add_child(part)
	_state = HudStyle.caption(15, UiStyle.dim)
	_state.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_state)
	_keys = HudStyle.label(14, 400, UiStyle.text_dim)
	_keys.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_keys)
	box.add_child(UiTheme.rule())
	box.add_child(_gap(2))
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


func _gap(height: float) -> Control:
	var gap := Control.new()
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gap.custom_minimum_size = Vector2(0, height)
	return gap


func _note(parent: Control, key: String) -> Label:
	var label := HudStyle.label(15, 400, UiStyle.text_dim)
	label.text = key
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label


## An item's icon and under it the first thing all its copies give, so that the list is readable without pointing.
class ItemCell:
	extends Control

	const WIDTH := 54.0
	const FONT := 17
	const LINE := 18.0

	var gain := ""

	func _init(def: ItemDef, stacks: int) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var side := HudWidgets.ItemIcon.SIDE
		custom_minimum_size = Vector2(WIDTH, side + LINE)
		var icon := HudWidgets.ItemIcon.new(def, stacks)
		icon.position.x = (WIDTH - side) * 0.5
		add_child(icon)
		gain = Describe.gain(def, stacks)

	func _draw() -> void:
		# A long one is set smaller rather than run into its neighbour.
		var width := HudStyle.display().get_string_size(gain, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT).x
		var font_size := int(FONT * minf(1.0, WIDTH / maxf(width, 1.0)))
		HudWidgets.centered(self, Rect2(0, size.y - LINE + 2.0, WIDTH, LINE), gain, font_size, UiStyle.bone)


## A buff or a debuff: its sign, its name in its colour, the seconds left and a stroke that runs out with them.
class EffectChip:
	extends VBoxContainer

	const SIGN := 24.0

	var _icon: TextureRect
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
		_icon = TextureRect.new()
		_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_icon.custom_minimum_size = Vector2(SIGN, SIGN)
		_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		row.add_child(_icon)
		_name = HudStyle.caption(18)
		row.add_child(_name)
		_time = HudStyle.caption(18, UiStyle.text_dim)
		row.add_child(_time)
		_bar = HudWidgets.ThinBar.new(UiStyle.bone, 5)
		add_child(_bar)

	## `left` of `whole` seconds; 0 of 0 for what has no known end.
	func show_state(picture: Texture2D, text: String, color: Color, left: float, whole: float) -> void:
		_icon.texture = picture
		_icon.visible = picture != null
		# A sign that is no picture is white, to be tinted.
		_icon.self_modulate = Color.WHITE if picture == null or HudStyle.is_picture(picture) else color
		_name.text = text.to_upper()
		_name.add_theme_color_override("font_color", color)
		_time.visible = whole > 0.0
		_time.text = Describe.t("TIP_SECONDS") % ("%.1f" % maxf(left, 0.0))
		_bar.set_color(color)
		_bar.set_ratio(left / whole if whole > 0.0 else 1.0)
