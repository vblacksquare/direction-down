class_name HoverTip
extends InkPanel
## Everything about what the cursor is on: an item, an ability, a stat or an effect. It stands beside that thing, never
## over it, points at it and always fits on the screen. The HUD shows it while the cursor is free: with the character
## sheet open or the key of the cursor held.
##
## A tip is a dictionary, every key but `title` optional: {title, color, icon (a texture), level or badge (a text in
## the level's place), kind (a line under the title), time ([seconds left, of how many]), about (BBCode), stats (lines
## of numbers), effects (what it puts on enemies: [{title, color, icon, text}]), upgrades (lines of Describe: what the
## next level improves; empty says there are none), next_title (the heading over upgrades instead of "next level"),
## cost (mana), cooldown (seconds), lore, foot}.
## Hook "sheet.tip": mods may change it before it is shown.

const WIDTH := 320.0
## Too tall for the screen, a tip gets wider and puts its numbers in two columns; then it drops the lore; then shrinks.
const WIDE := 500.0
const MARGIN := 14.0
const ICON := 46.0
const SIGN := 22.0
## Between the tip and what it is about; its arrow is in there.
const GAP := 12.0
## Kept free along the edges of the screen: the torn edge of the slab needs some room.
const EDGE := 8.0
const SETTLE := 2
const LAST_STAGE := 2
## More effects than this are only named.
const FULL_EFFECTS := 3

var _shown: Dictionary = {}
## Frames until a new tip is laid out and may be seen.
var _settling := 0
## How far it was cut down to fit: see WIDE.
var _stage := 0
## Where it points: from the tip to its subject, and the subject's middle (global).
var _side := Vector2.ZERO
var _target := Vector2.ZERO
var _box: VBoxContainer
var _head: Control
var _icon: TextureRect
var _title: Label
var _level: Label
var _kind: Label
var _time_row: Control
var _time: Label
var _time_bar: HudWidgets.ThinBar
var _about: RichTextLabel
var _stats: GridContainer
var _effects: VBoxContainer
var _next: Label
var _lines: RichTextLabel
## The items that make the ability stronger, under their heading.
var _boosts_head: Label
var _boosts: RichTextLabel
var _price: PriceRow
var _lore: RichTextLabel
var _foot: Label

static var _numbers: RegEx


func _init() -> void:
	super()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	cut = Vector2(5, 5)
	rough = 2.0
	seed = 31
	for side: String in ["left", "right"]:
		add_theme_constant_override("margin_" + side, int(MARGIN))
	for side: String in ["top", "bottom"]:
		add_theme_constant_override("margin_" + side, 11)
	_box = _column(7)
	add_child(_box)

	_head = HBoxContainer.new()
	_head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_head.add_theme_constant_override("separation", 10)
	_box.add_child(_head)
	_icon = _picture(ICON)
	_head.add_child(_icon)
	var names := _column(-2)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_head.add_child(names)
	_title = _wrapped(HudStyle.caption(23))
	names.add_child(_title)
	_kind = _wrapped(HudStyle.label(14, 400, UiStyle.text_dim))
	names.add_child(_kind)
	_level = HudStyle.caption(19, UiStyle.spirit)
	_level.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_head.add_child(_level)
	_box.add_child(UiTheme.rule())

	_time_row = HBoxContainer.new()
	_time_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_time_row.add_theme_constant_override("separation", 10)
	_box.add_child(_time_row)
	_time_bar = HudWidgets.ThinBar.new(UiStyle.bone, 6)
	_time_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_time_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_time_row.add_child(_time_bar)
	_time = HudStyle.caption(18)
	_time_row.add_child(_time)

	_about = _rich(16, UiStyle.text)
	_box.add_child(_about)
	_stats = GridContainer.new()
	_stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stats.add_theme_constant_override("h_separation", 14)
	_stats.add_theme_constant_override("v_separation", 1)
	_box.add_child(_stats)
	_effects = _column(6)
	_box.add_child(_effects)
	_next = HudStyle.caption(16, UiStyle.spirit)
	_box.add_child(_next)
	_lines = _rich(15, UiStyle.text_dim)
	_box.add_child(_lines)
	_boosts_head = HudStyle.caption(16, UiStyle.spirit)
	_box.add_child(_boosts_head)
	_boosts = _rich(15, UiStyle.text_dim)
	_box.add_child(_boosts)
	_price = PriceRow.new()
	_box.add_child(_price)
	_lore = _rich(14, Color(UiStyle.text, 0.5))
	_box.add_child(_lore)
	_foot = _wrapped(HudStyle.label(14, 400, UiStyle.text_dim))
	_box.add_child(_foot)


## `hero`: the stats of who has it, for the damage with its bonuses; empty for the damage as it is. `character`: whose it
## is, for its power. `with_power`: false where `items` are not all that stands behind it.
static func of_ability(def: AbilityDef, items: Dictionary, hero: Dictionary = {}, raised: Dictionary = {},
		character: String = "", with_power: bool = true) -> Dictionary:
	var level := maxi(int(Abilities.owned(items).get(def.id, 1)), 1)
	var by := StatLevels.of_ability(def, items, raised)
	var desc := Describe.t(def.desc_key)
	if def.variant_of != "" and desc != def.desc_key and Content.items.has(def.id):
		desc = Describe.item_text(Content.items[def.id], level,
			StatLevels.of_item(Content.items[def.id], level, raised))  # its text is the item's, with the numbers in it
	var inflicted := def.effects.duplicate()
	if def.reach > 0.0:
		for item_id: String in items:
			var item: ItemDef = Content.items.get(item_id)
			if item:
				inflicted.merge(item.hit_effects)
	var tip := {"title": Describe.label(def.name_key, def.id), "level": level, "icon": HudStyle.icon(def.mod_id, def.id),
		"kind": Describe.t("TIP_KEY") % AbilityBinds.key_text(def.id), "about": desc if desc != def.desc_key else "",
		"stats": Describe.ability_stats(def, level, Describe.damage_mult(hero), int(hero.get("extra_rounds", 0.0)),
			Abilities.more_charges(items, def.id), by), "effects": effect_blocks(inflicted),
		"cost": Abilities.cost_of(def, hero, int(by.get("mana_cost", level))),
		"upgrades": Describe.ability_upgrades(def, items, hero, raised)}
	if def.weapon == null:
		tip["cooldown"] = Abilities.cooldown_of(def, hero, int(by.get("cooldown", level)))
	for item_id: String in items:
		var granting: ItemDef = Content.items.get(item_id)
		if granting and granting.ability == def.id:
			if granting.hidden:
				_say_one(tip, granting)
			if with_power:
				_say_grown(tip, granting, int(items[item_id]), items, character)
	return tip


## What works by itself: jump, slide, sprint. `items`: all its owner has, for what they add to its power.
static func of_skill(def: ItemDef, stacks: int, by: Dictionary = {}, character: String = "",
		items: Dictionary = {}) -> Dictionary:
	var tip := {"title": Describe.label(def.name_key, def.id), "level": stacks, "icon": HudStyle.icon(def.mod_id, def.id),
		"kind": Describe.t("TIP_PASSIVE"), "about": Describe.item_text(def, stacks, by), "stats": Describe.item_stats(def, stacks, by),
		"effects": effect_blocks(def.hit_effects), "lore": Describe.item_lore(def),
		"upgrades": Describe.skill_upgrades(def, stacks, by)}
	_say_grown(tip, def, stacks, items, character)
	_say_one(tip, def)
	return tip


## The power of an inborn item with what the items add to it, and which of them do.
static func _say_grown(tip: Dictionary, def: ItemDef, copies: int, items: Dictionary, character: String) -> void:
	var line := Describe.grown_line(def, copies, items, character)
	if line != "":
		tip.kind += "\n" + line
		tip["boosts"] = Describe.boosts_line(def, items)


## Its power, on a line of its own under what it is.
static func _say_power(tip: Dictionary, def: ItemDef, stacks: int) -> void:
	var line := Describe.power_line(def, stacks)
	if line != "":
		tip.kind += "\n" + line


## Over the list of what a level improves: one of them, where it raises one.
static func _say_one(tip: Dictionary, def: ItemDef) -> void:
	if (tip.upgrades as PackedStringArray).size() > 1 and StatLevels.splits(def):
		tip["next_title"] = Describe.t("TIP_NEXT_LEVEL_ONE")


## `foot`: what the player can do with it. `hero`: see of_ability.
static func of_item(def: ItemDef, stacks: int, foot: String = "", hero: Dictionary = {},
		by: Dictionary = {}) -> Dictionary:
	var kind := Content.rarity_name(def.rarity)
	if def.pack != "":
		kind += " · " + Content.pack_name(def)
	var tip := {"title": Describe.label(def.name_key, def.id) + (" ×%d" % stacks if stacks > 1 else ""),
		"color": Content.rarity_color(def.rarity), "icon": HudStyle.icon(def.mod_id, def.id), "kind": kind,
		"about": Describe.item_text(def, stacks, by), "stats": Describe.item_stats(def, stacks, by),
		"effects": effect_blocks(def.hit_effects), "lore": Describe.item_lore(def), "foot": foot}
	var ability: AbilityDef = Content.abilities.get(def.ability)
	if ability:
		tip.stats = Describe.ability_stats(ability, stacks, Describe.damage_mult(hero), int(hero.get("extra_rounds", 0.0)), 0, by) + tip.stats
		tip["cost"] = Abilities.cost_of(ability, hero, int(by.get("mana_cost", stacks)))
		if ability.weapon == null:
			tip["cooldown"] = Abilities.cooldown_of(ability, hero, int(by.get("cooldown", stacks)))
	_say_power(tip, def, stacks)
	return tip


static func of_stat(def: StatDef, p: Player) -> Dictionary:
	return {"title": Describe.label(def.name_key, def.id), "kind": Describe.stat_value(def, float(p.stats.get(def.id, def.default_value))),
		"about": "\n".join(Describe.stat_sources(def, p.stats, p.items, p.effects, p.raised))}


## `state`: its entry in Player.effects.
static func of_effect(def: EffectDef, state: Array) -> Dictionary:
	var stacks := int(state[1])
	var about: PackedStringArray = Describe.effect(def, stacks)
	if def.max_stacks > 1:
		about.append(Describe.t("TIP_STACKS") % [stacks, def.max_stacks])
	var left := maxf(float(state[0]), 0.0)
	var tip := {"title": Describe.label(def.name_key, def.id), "color": def.color.lightened(0.25),
		"icon": HudStyle.icon(def.mod_id, "effect_" + def.id), "kind": Describe.t("TIP_BUFF" if def.buff else "TIP_DEBUFF"),
		"time": [left, maxf(def.duration, left)], "about": "\n".join(about)}
	if stacks > 1:
		tip["badge"] = "×%d" % stacks
	return tip


## `type`: of Barriers.TYPES.
static func of_barrier(type: String, amount: float) -> Dictionary:
	return {"title": Describe.t("TIP_BARRIER"), "color": UiStyle.barrier, "kind": Describe.t("TIP_BUFF"),
		"badge": str(ceili(amount)), "about": Describe.t("TIP_BARRIER_" + type.to_upper()) % ceili(amount)}


## All the barriers of a player in one tip, {} without any. `barrier`: Player.barrier.
static func of_barriers(barrier: Array) -> Dictionary:
	var tip := {}
	var sum := 0.0
	for k in Barriers.TYPES.size():
		if barrier[k] < 1.0:
			continue
		sum += barrier[k]
		var one := of_barrier(Barriers.TYPES[k], barrier[k])
		if not tip.is_empty():
			one.about = tip.about + "\n" + one.about
		tip = one
		tip.badge = str(ceili(sum))
	return tip


## What something puts on enemies, for the key `effects`. `inflicted`: effect id -> stacks. The first few in full, the
## rest (a build may carry a dozen) by name.
static func effect_blocks(inflicted: Dictionary) -> Array:
	var blocks: Array = []
	var rest: PackedStringArray = []
	for id: String in inflicted:
		var def: EffectDef = Content.effects.get(id)
		if def == null:
			continue
		var stacks := int(inflicted[id])
		var color := def.color.lightened(0.25)
		var name := Describe.label(def.name_key, id) + (" ×%d" % stacks if stacks > 1 else "")
		if blocks.size() == FULL_EFFECTS:
			rest.append("[color=#%s]%s[/color]" % [color.to_html(false), name])
			continue
		blocks.append({"title": name, "color": color, "icon": HudStyle.icon(def.mod_id, "effect_" + id),
			"text": "\n".join(Describe.effect(def, stacks) + PackedStringArray([Describe.effect_length(def)]))})
	if not rest.is_empty():
		blocks.append({"title": Describe.t("TIP_MORE_EFFECTS"), "color": UiStyle.text_dim, "text": ", ".join(rest)})
	return blocks


## Shows `tip` next to `subject` (global), what it is about; {} hides it. `beside`: rather to its left or right than
## over it, for entries of a list.
func point(tip: Dictionary, subject: Rect2, beside: bool = false) -> void:
	visible = not tip.is_empty()
	if not visible:
		return
	# The seconds run every frame, the rest need not be built anew for them.
	var lasting := tip.duplicate()
	lasting.erase("time")
	if lasting != _shown:
		if lasting.title != _shown.get("title"):
			_settling = SETTLE
			_stage = 0
		_shown = lasting
		_build()
	_show_time(tip.get("time", []))
	# Wrapped lines know their height only once laid out, so the size follows the content every frame.
	reset_size()
	var room := get_viewport_rect().grow(-EDGE)
	var most := room.size.y
	if not beside:
		most = maxf(subject.position.y - room.position.y, room.end.y - subject.end.y) - GAP
	if _settling == 0 and size.y > most and _stage < LAST_STAGE:
		_stage += 1
		_settling = SETTLE
		_build()
	modulate.a = 0.0 if _settling > 0 else 1.0
	_settling = maxi(_settling - 1, 0)
	scale = Vector2.ONE * minf(minf(most / maxf(size.y, 1.0), room.size.x / maxf(size.x, 1.0)), 1.0)
	_place(subject, room, beside)


func _place(subject: Rect2, room: Rect2, beside: bool) -> void:
	var s := size * scale
	var middle := subject.get_center()
	var at := middle - s * 0.5
	if beside:
		var left := middle.x > room.get_center().x
		at.x = subject.position.x - GAP - s.x if left else subject.end.x + GAP
		_side = Vector2.RIGHT if left else Vector2.LEFT
	elif subject.position.y - GAP - s.y >= room.position.y - 0.5:
		at.y = subject.position.y - GAP - s.y
		_side = Vector2.DOWN
	else:
		at.y = subject.end.y + GAP
		_side = Vector2.UP
	_target = middle
	global_position = at.clamp(room.position, (room.end - s).max(room.position))
	queue_redraw()


func _draw() -> void:
	super()
	# The arrow: on the side of the subject, level with its middle.
	var to := (_target - global_position) / scale
	var root := Vector2(clampf(to.x, 14.0, maxf(size.x - 14.0, 14.0)), clampf(to.y, 14.0, maxf(size.y - 14.0, 14.0)))
	if _side.y != 0.0:
		root.y = size.y - 1.0 if _side.y > 0.0 else 1.0
	else:
		root.x = size.x - 1.0 if _side.x > 0.0 else 1.0
	var across := _side.orthogonal() * 8.0
	draw_colored_polygon(PackedVector2Array([root - across, root + across, root + _side * 9.0]), color)


func _build() -> void:
	var tip := _shown
	var width := WIDTH if _stage == 0 else WIDE
	_box.custom_minimum_size.x = width
	var tint: Color = tip.get("color", UiStyle.bone)
	_put_icon(_icon, tip.get("icon"), tint)
	_title.text = str(tip.title).to_upper()
	_title.add_theme_color_override("font_color", tint)
	_level.text = str(tip.badge) if tip.has("badge") else Describe.level(tip.get("level", 1))
	_level.visible = tip.has("level") or tip.has("badge")
	_time_bar.set_color(tint)
	_fill(_kind, str(tip.get("kind", "")))
	_fill_rich(_about, str(tip.get("about", "")), width)

	Modal.clear(_stats)
	var stats: PackedStringArray = tip.get("stats", PackedStringArray())
	_stats.visible = not stats.is_empty()
	_stats.columns = 1 if _stage == 0 else 2
	for line in stats:
		var row := _rich(15, UiStyle.text_dim)
		_fill_rich(row, line, width if _stage == 0 else (width - 14.0) * 0.5)
		_stats.add_child(row)

	Modal.clear(_effects)
	var effects: Array = tip.get("effects", [])
	_effects.visible = not effects.is_empty()
	for effect: Dictionary in effects:
		_effects.add_child(_effect_block(effect, width))

	var upgrades: PackedStringArray = tip.get("upgrades", PackedStringArray())
	_next.text = str(tip.get("next_title", tr("TIP_NEXT_LEVEL"))).to_upper()
	_next.visible = not upgrades.is_empty()
	_fill_rich(_lines, "\n".join(upgrades) if _next.visible else tr("TIP_NO_UPGRADES") if tip.has("upgrades") else "", width)
	_boosts_head.text = tr("TIP_BOOSTS").to_upper()
	_boosts_head.visible = str(tip.get("boosts", "")) != ""
	_fill_rich(_boosts, str(tip.get("boosts", "")), width)
	_price.set_price(float(tip.get("cost", 0.0)), float(tip.get("cooldown", 0.0)))
	var lore := str(tip.get("lore", "")) if _stage < LAST_STAGE else ""
	_fill_rich(_lore, "[i]%s[/i]" % lore if lore != "" else "", width)
	_fill(_foot, str(tip.get("foot", "")))


## An effect it leaves on enemies: its sign, its name in its colour, what it does.
func _effect_block(effect: Dictionary, width: float) -> Control:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	var tint: Color = effect.get("color", UiStyle.bone)
	var sign_ := _picture(SIGN)
	_put_icon(sign_, effect.get("icon"), tint)
	row.add_child(sign_)
	var texts := _column(0)
	row.add_child(texts)
	var name_label := HudStyle.caption(17, tint)
	name_label.text = str(effect.title).to_upper()
	texts.add_child(name_label)
	var text := _rich(15, UiStyle.text_dim)
	_fill_rich(text, str(effect.get("text", "")), width - (SIGN + 8.0 if sign_.visible else 0.0))
	texts.add_child(text)
	return row


func _show_time(time: Array) -> void:
	_time_row.visible = not time.is_empty()
	if _time_row.visible:
		_time.text = tr("TIP_TIME_LEFT") % ("%.1f" % float(time[0]))
		_time_bar.set_ratio(float(time[0]) / maxf(float(time[1]), 0.01))


static func _column(separation: int) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", separation)
	return box


static func _picture(side: float) -> TextureRect:
	var rect := TextureRect.new()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.custom_minimum_size = Vector2(side, side)
	rect.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	return rect


static func _put_icon(rect: TextureRect, tex: Texture2D, tint: Color) -> void:
	rect.texture = tex
	rect.visible = tex != null
	rect.self_modulate = Color.WHITE if tex and HudStyle.is_picture(tex) else tint


static func _rich(font_size: int, color: Color) -> RichTextLabel:
	var l := RichTextLabel.new()
	l.bbcode_enabled = true
	l.fit_content = true
	l.scroll_active = false
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for face: String in ["normal", "bold", "italics"]:
		l.add_theme_font_size_override(face + "_font_size", font_size)
	l.add_theme_color_override("default_color", color)
	l.add_theme_constant_override("line_separation", 1)
	return l


static func _fill_rich(l: RichTextLabel, text: String, width: float) -> void:
	l.visible = text != ""
	l.custom_minimum_size.x = width
	l.text = _bright_numbers(text)


static func _fill(label: Label, text: String) -> void:
	label.text = text
	label.visible = text != ""


static func _wrapped(label: Label) -> Label:
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


## Numbers are what one looks for: brighter than the words. Lines with tags of their own stay as they are.
static func _bright_numbers(text: String) -> String:
	if _numbers == null:
		_numbers = RegEx.create_from_string("[+×-]?\\d+(?:[.,]\\d+)?%?")
	var lines := text.split("\n")
	for i in lines.size():
		if "[" not in lines[i]:
			lines[i] = _numbers.sub(lines[i], "[color=#%s]$0[/color]" % UiStyle.bone.to_html(false), true)
	return "\n".join(lines)


## The bottom line of an ability: a drop of mana with its cost, a clock with the seconds it recharges.
class PriceRow:
	extends Control

	const FONT_SIZE := 19

	var _cost := 0.0
	var _cooldown := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(0, 20)

	func set_price(cost: float, cooldown: float) -> void:
		_cost = cost
		_cooldown = cooldown
		visible = cost > 0.0 or cooldown > 0.0
		queue_redraw()

	func _draw() -> void:
		var font := HudStyle.display()
		var x := 0.0
		if _cooldown > 0.0:
			var middle := Vector2(8.0, 10.0)
			draw_arc(middle, 7.0, 0.0, TAU, 24, UiStyle.bone, 2.0, true)
			draw_polyline(PackedVector2Array([middle + Vector2(0, -4.5), middle, middle + Vector2(3.5, 1.5)]), UiStyle.bone, 2.0, true)
			var text := Describe.amount(_cooldown, "UNIT_SECONDS")
			draw_string(font, Vector2(21.0, 16.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, UiStyle.bone)
			x = 21.0 + font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x + 20.0
		if _cost > 0.0:
			var c := Vector2(x + 7.0, 10.0)
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -8), c + Vector2(5.5, 1), c + Vector2(4, 6), c + Vector2(0, 8),
				c + Vector2(-4, 6), c + Vector2(-5.5, 1)]), UiStyle.mana)
			draw_string(font, Vector2(x + 19.0, 16.5), Describe.t("WEAPON_MANA") % Describe.number(_cost), HORIZONTAL_ALIGNMENT_LEFT, -1,
				FONT_SIZE, UiStyle.mana)
