class_name LevelCards
extends VBoxContainer
## HUD: the choice a new level gives (Experience), one card over the other above the ability bar, so that the middle stays
## free: the fight goes on. The keys 1, 2 and 3 take one (actions "level_1" ...), or a click while the cursor is free. On a
## gamepad the d-pad's down first turns to the cards, then up, right and down take one and B turns away. Nothing
## chosen: they stay. The line under them (key 4, the d-pad's left) wants none of them: the level raises nothing.
##
## With no level to choose for, a shard of a dead star in the bag (Variations) shows here the three variations it offers,
## each of another ability, with all they give and take, under the same keys. These are wider, on a plate and in the colour
## of the shard, under its picture and its name: a rare choice that must not be taken for one more level.

const ACTIONS: Array[String] = ["level_1", "level_2", "level_3"]
const DECLINE := "level_4"
const PAD_DECLINE := JOY_BUTTON_DPAD_LEFT
const PAD_OPEN := JOY_BUTTON_DPAD_DOWN
const PAD_TAKE: Array[JoyButton] = [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_DOWN]
## Seconds a new offer takes no press: one meant for the last, or pressed twice, must not choose from it.
const GUARD := 0.3
## Seconds the gamepad stays turned to the cards.
const PAD_STAYS := 5.0
const WIDTH := 410.0
## With the variations of a shard, which have more to say. Still clear of the crosshair.
const STAR_WIDTH := 494.0
const STAR_WIDTH_CRAMPED := 404.0
## How far the plate of a shard reaches past its cards.
const PLATE := 10.0
const ICON := 40.0
const ICON_CRAMPED := 32.0
const KEY := 22.0
## Seconds the variations of a shard take no press: the shard does not come back.
const STAR_GUARD := 0.8

var world: World
var _head: Label
var _rows: Array[Control] = []
var _keys: Array[Label] = []
## The offer on screen, and for whom: another one is drawn anew.
var _shown: Array = []
var _guard := 0.0
var _pad_left := 0.0
var _revision := -1
var _cramped := false
## The variations a shard offers, as they are shown; empty while a level is chosen for.
var _open: Array[String] = []
## What the hero had when they were drawn, [items, raised]: their numbers go by it.
var _held: Array = []
## The shard's picture, name and what to do, over its cards in the place of the line of a level; and its colour.
var _star_head: Control
var _star_words: Label
var _star_color := Color.WHITE
## The line that wants none of the cards, and its key.
var _none: Control
var _none_key: Label


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 4)
	custom_minimum_size.x = WIDTH
	_head = HudStyle.caption(19, UiStyle.gold)
	_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(_head)
	visible = false


## Every frame of the HUD. `quiet`: the sheet, a menu or the end screen is over the game. `cramped`: a small canvas has
## room for the names only.
func update(p: Player, quiet: bool, cramped: bool, delta: float) -> void:
	var offer: Array = world.experience.offer
	if offer.is_empty():
		_update_star(p, quiet, cramped, delta)
		return
	_open.clear()
	visible = not quiet
	_guard = maxf(_guard - delta, 0.0)
	_pad_left = maxf(_pad_left - delta, 0.0) if visible and Gamepad.active else 0.0
	# The numbers on the cards are those of the hero as he is now.
	var now := [world.experience.number, offer, world.experience.offer_stats, p.raised, p.items, p.stats.get("damage_pct", 0.0),
		p.stats.get("cooldown_pct", 0.0), world.experience.offer_rarities, p.stats.get("mana_cost_pct", 0.0)]
	if now != _shown or cramped != _cramped:
		var fresh: bool = _shown.is_empty() or _shown[0] != now[0]
		_shown = now.duplicate(true)
		_cramped = cramped
		_build(p, offer)
		if fresh:
			_guard = GUARD
			for i in _rows.size():
				UiMotion.appear(_rows[i], Vector2.ZERO, 0.05 * i)
	if not visible:
		return
	var more := world.experience.waiting - 1
	var words := tr("LEVEL_CHOOSE") % maxi(p.hero_level - more, 1)
	if more > 0:
		words += " · " + tr("LEVEL_MORE") % more
	if Gamepad.active and _pad_left <= 0.0:
		words += " · " + PadGlyphs.button(PAD_OPEN)
	_head.text = words.to_upper()
	_dress_rows()
	if _listening():
		if Gamepad.just_pressed(DECLINE):
			refuse()
			return
		for i in _rows.size():
			if Gamepad.just_pressed(ACTIONS[i]):
				take(i)
				return


## Chooses the `at`th card. False: there is none, or the offer has only just come.
func take(at: int) -> bool:
	if _guard > 0.0 or not visible or not world.experience.pick(at):
		return false
	_pad_left = 0.0
	visible = false
	return true


## None of the cards. False: there are none, or they have only just come.
func refuse() -> bool:
	if _guard > 0.0 or not visible:
		return false
	if not _open.is_empty():
		world.variations.decline()
	elif not world.experience.pick(Experience.NONE):
		return false
	_guard = STAR_GUARD
	_pad_left = 0.0
	visible = false
	return true


## The variations a shard of a dead star offers, while the player holds one.
func _update_star(p: Player, quiet: bool, cramped: bool, delta: float) -> void:
	_shown = []
	var open: Array[String] = []
	var shard := Variations.shard_of(p) if p.alive else ""
	if shard != "":
		open = p.star_offer.filter(func(id: String) -> bool:
			return Content.items.has(id) and p.variation_of(Content.root_of(id)) != "")
	visible = not open.is_empty() and not quiet
	_guard = maxf(_guard - delta, 0.0)
	_pad_left = maxf(_pad_left - delta, 0.0) if visible and Gamepad.active else 0.0
	if open.is_empty():
		_open.clear()
		return
	var held := [p.items, p.raised]
	if open != _open or cramped != _cramped or held != _held:
		var fresh := open != _open
		_open = open
		_held = held.duplicate(true)
		_cramped = cramped
		_clear()
		_add_star_head(Content.items[shard])
		for i in open.size():
			_add_star_row(Content.items[open[i]], p, i)
		_add_none("STAR_REFUSE")
		if fresh:
			_guard = STAR_GUARD
			UiMotion.appear(_star_head)
			for i in _rows.size():
				UiMotion.appear(_rows[i], Vector2.ZERO, 0.1 * (i + 1))
	if not visible:
		return
	var words := tr("STAR_CHOOSE")
	if Gamepad.active and _pad_left <= 0.0:
		words += " · " + PadGlyphs.button(PAD_OPEN)
	_star_words.text = words
	_dress_rows()
	if _listening():
		if Gamepad.just_pressed(DECLINE):
			refuse()
			return
		for i in _rows.size():
			if Gamepad.just_pressed(ACTIONS[i]):
				give(i)
				return


## Whether the cards of a shard lie over this part of the HUD, which then steps aside.
func covers(other: Control) -> bool:
	return visible and not _open.is_empty() and get_global_rect().grow(PLATE).intersects(other.get_global_rect())


## Where the cards, or the plate under them, begin on the left.
func left() -> float:
	return position.x - (0.0 if _open.is_empty() else PLATE)


## The plate under a shard's cards.
func _draw() -> void:
	if _open.is_empty():
		return
	var plate := Rect2(Vector2.ZERO, size).grow(PLATE)
	Ink.paint_slab(get_canvas_item(), plate.grow(2.0), Color(_star_color, 0.9), Vector2(10, 10), 3.0, 23)
	Ink.paint_slab(get_canvas_item(), plate, UiStyle.ink.lerp(_star_color, 0.16), Vector2(10, 10), 3.0, 23)


## The keys of the cards, and whether a click reaches them.
func _dress_rows() -> void:
	var free := Input.mouse_mode == Input.MOUSE_MODE_VISIBLE
	for i in _rows.size():
		_keys[i].text = (PadGlyphs.DPAD[PAD_TAKE[i]] if _pad_left > 0.0 else "") if Gamepad.active else Binds.hint(ACTIONS[i])
		_rows[i].mouse_filter = Control.MOUSE_FILTER_STOP if free else Control.MOUSE_FILTER_IGNORE
	if _none:
		_none_key.text = (PadGlyphs.DPAD[PAD_DECLINE] if _pad_left > 0.0 else "") if Gamepad.active else Binds.hint(DECLINE)
		_none.mouse_filter = Control.MOUSE_FILTER_STOP if free else Control.MOUSE_FILTER_IGNORE


## Takes the `at`th variation of the shard. False: there is none, or the cards have only just come.
func give(at: int) -> bool:
	if _guard > 0.0 or not visible or at < 0 or at >= _open.size():
		return false
	world.variations.give(_open[at])
	_guard = STAR_GUARD
	_pad_left = 0.0
	visible = false
	return true


## What a card says is raised: "Урон 60 → 72". stat: the one it offers, "" for all a level raises; gained: the copies it
## gives.
static func raises(def: ItemDef, p: Player, stat: String = "", gained: int = 1) -> String:
	if not def.levels:
		return Describe.short(def, 1, p.stats)
	var copies := int(p.items.get(def.id, 0))
	# Where a line ends, a number does: each name stays with its own.
	var parts := Describe.rise(def, copies, p.stats, levels(def, p), stat, gained).split(" · ")
	for i in parts.size():
		if parts[i].length() < 30:
			parts[i] = parts[i].replace(" ", "\u00a0")
	return " · ".join(parts)


## {stat: level} of an inborn item and of its ability as the hero has them now.
static func levels(def: ItemDef, p: Player) -> Dictionary:
	var ability: AbilityDef = Content.abilities.get(def.ability)
	var out := StatLevels.of_ability(ability, p.items, p.raised) if ability else {}
	out.merge(StatLevels.of_item(def, int(p.items.get(def.id, 0)), p.raised), true)
	return out


## Whether the keys are the hero's: no menu, chat or panel has them.
func _listening() -> bool:
	return not world.loading_level and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or world.local_player.sheet_open
		or Gamepad.controls_hero())


func _clear() -> void:
	add_theme_constant_override("separation", 1 if _cramped else 4)
	for row in _rows:
		row.get_parent().remove_child(row)
		row.queue_free()
	_rows.clear()
	_keys.clear()
	_head.visible = _open.is_empty()
	custom_minimum_size.x = WIDTH if _open.is_empty() else STAR_WIDTH_CRAMPED if _cramped else STAR_WIDTH
	queue_redraw()
	if _star_head:
		remove_child(_star_head)
		_star_head.queue_free()
		_star_head = null
	if _none:
		remove_child(_none)
		_none.queue_free()
		_none = null


func _build(p: Player, offer: Array) -> void:
	_clear()
	for i in offer.size():
		var def: ItemDef = Content.items.get(offer[i])
		if def:
			_add_row(def, p, i, world.experience.offer_stats[i] if i < world.experience.offer_stats.size() else "",
				world.experience.offer_rarities[i] if i < world.experience.offer_rarities.size() else "")
	_add_none("LEVEL_REFUSE")


func _add_row(def: ItemDef, p: Player, at: int, stat: String, rarity: String) -> void:
	var title := Describe.label(def.name_key, def.id).to_upper()
	var gained := StatLevels.points(rarity)
	if def.levels:
		title += " · " + Describe.level(int(p.items.get(def.id, 0)) + gained).to_upper()
	var gains := raises(def, p, stat, gained)
	var held := int(p.items.get(def.id, 0))
	var more := Power.of_item(def, held + gained, p.character) - Power.of_item(def, held, p.character)
	# A card of one stat says which even where there is little room: it is what the choice is about.
	_card(def, at, title, gains if not _cramped or stat != "" else "", take, rarity,
		tr("POWER_GAIN") % Describe.power(more) if more > 0.0 else "")


## What stands over the cards of a shard: its picture, its name and that one of them is to be chosen.
func _add_star_head(shard: ItemDef) -> void:
	_star_color = Content.rarity_color(shard.rarity)
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 10)
	line.add_child(HudWidgets.ItemIcon.new(shard, 1, 30.0 if _cramped else 46.0))
	var words := VBoxContainer.new()
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.add_theme_constant_override("separation", -6 if _cramped else -4)
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(words)
	var title := HudStyle.caption(17 if _cramped else 26, _star_color)
	title.text = Describe.label(shard.name_key, shard.id).to_upper()
	words.add_child(title)
	_star_words = HudStyle.label(12 if _cramped else 15)
	words.add_child(_star_words)
	_star_head = MarginContainer.new()
	_star_head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_star_head.add_theme_constant_override("margin_left", 8)
	_star_head.add_child(line)
	add_child(_star_head)


## The card of a variation: which ability it changes, all it does with the levels that one has, and what the ability is
## worth now and would be then, its levels and what the items add counted in both.
func _add_star_row(def: ItemDef, p: Player, at: int) -> void:
	var has: ItemDef = Content.items[p.variation_of(Content.root_of(def.id))]
	var then := Variations.moved(p, has.id, def.id)
	var copies: int = then[0]
	var instead := tr("STAR_INSTEAD") % Describe.label(has.name_key, has.id)
	var power := tr("POWER_CHANGE") % [Describe.power(Power.of_grown(has, int(p.items[has.id]), p.items, p.character)),
		Describe.power(Power.of_grown(def, copies, p.items, p.character))]
	var text := Describe.item_text(def, copies, StatLevels.of_item(def, copies, {def.id: then[1]}))
	_card(def, at, Describe.label(def.name_key, def.id).to_upper(), Describe.plain(text), give, "", power, instead)


## The line under the cards that wants none of them.
func _add_none(words: String) -> void:
	var row := InkPanel.make(Vector4(8, -2, 14, -1) if _cramped else Vector4(8, 0, 14, 1), Vector2(8, 8), 17)
	row.color = Color(UiStyle.ink, 0.7)
	row.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			row.accept_event()
			refuse())
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 9)
	row.add_child(line)
	_none_key = HudStyle.caption(13 if _cramped else 18, UiStyle.gold)
	_none_key.custom_minimum_size.x = KEY
	_none_key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.add_child(_none_key)
	var text := HudStyle.caption(12 if _cramped else 16, Color(UiStyle.bone, 0.75))
	text.text = tr(words).to_upper()
	line.add_child(text)
	add_child(row)
	_none = row


## The small grey text of a card.
func _dim(text: String) -> Label:
	var out := HudStyle.label(12 if _cramped else 14, 400, UiStyle.text_dim)
	out.text = text
	return out


## rarity: of the card of a level (RarityDef id), "" for none: its colour and mark go on the icon, its name beside the
## title. power: what it adds, in grey at the end of the line under the title (beside the title with no such line).
## instead: beside the title of a variation, what it takes the place of.
func _card(def: ItemDef, at: int, title: String, under: String, chosen: Callable, rarity: String = "",
		power: String = "", instead: String = "") -> void:
	var row := InkPanel.make(Vector4(8, 1, 14, 2) if _cramped else Vector4(8, 3, 14, 5), Vector2(8, 8), 11 + at)
	row.color = Color(UiStyle.ink, 0.84)
	row.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			row.accept_event()
			chosen.call(at))
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 9)
	row.add_child(line)
	var key := HudStyle.caption(24, UiStyle.gold)
	key.custom_minimum_size.x = KEY
	key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	key.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.add_child(key)
	var icon := HudWidgets.ItemIcon.new(def, 1, ICON_CRAMPED if _cramped else ICON)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if rarity != "":
		icon.color = Content.rarity_color(rarity)
		icon.mark = Content.rarity_mark(rarity)
	line.add_child(icon)
	var words := VBoxContainer.new()
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.add_theme_constant_override("separation", -5 if _cramped else -3)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(words)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_theme_constant_override("separation", 8)
	words.add_child(head)
	var name_label := HudStyle.caption(16 if _cramped else 20)
	name_label.text = title
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(name_label)
	if rarity != "":
		var tier := HudStyle.caption(11 if _cramped else 14, Content.rarity_color(rarity))
		tier.text = Content.rarity_name(rarity).to_upper()
		head.add_child(tier)
	if power != "" and under == "":
		head.add_child(_dim(power))
	if instead != "":
		var before := _dim(instead)
		before.add_theme_color_override("font_color", _star_color)
		head.add_child(before)
	if under != "":
		var text := HudStyle.label(13 if _cramped else 15, 400, Color(UiStyle.bone, 0.88))
		text.text = under
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		# A wrapped label is as tall as its width makes it: without one it begins as a tower.
		text.custom_minimum_size.x = custom_minimum_size.x - KEY - ICON - 40.0
		text.add_theme_constant_override("line_spacing", -5)
		if power == "":
			text.size.x = text.custom_minimum_size.x
			words.add_child(text)
		else:
			var line_under := HBoxContainer.new()
			line_under.mouse_filter = Control.MOUSE_FILTER_IGNORE
			line_under.add_theme_constant_override("separation", 8)
			words.add_child(line_under)
			var added := _dim(power)
			if instead != "":
				added.add_theme_color_override("font_color", UiStyle.bone)
			added.size_flags_vertical = Control.SIZE_SHRINK_END
			# Measured by its font: outside the tree the label does not know its size yet.
			text.custom_minimum_size.x -= HudStyle.font(400).get_string_size(power, HORIZONTAL_ALIGNMENT_LEFT, -1,
				added.get_theme_font_size("font_size")).x + 8.0
			text.size.x = text.custom_minimum_size.x
			text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			line_under.add_child(text)
			line_under.add_child(added)
	add_child(row)
	_rows.append(row)
	_keys.append(key)


func _input(event: InputEvent) -> void:
	if not visible or not Gamepad.active or not Gamepad.controls_hero() or world.local_player.sheet_open \
			or not (event is InputEventJoypadButton and event.pressed):
		return
	var button := (event as InputEventJoypadButton).button_index
	if _pad_left <= 0.0:
		if button != PAD_OPEN:
			return
		_pad_left = PAD_STAYS
	elif button == PAD_DECLINE:
		refuse()
	elif button in PAD_TAKE:
		if _open.is_empty():
			take(PAD_TAKE.find(button))
		else:
			give(PAD_TAKE.find(button))
	elif button == JOY_BUTTON_B:
		_pad_left = 0.0
	else:
		return
	Gamepad.take(event)
	get_viewport().set_input_as_handled()
