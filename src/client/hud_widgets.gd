class_name HudWidgets
## Small drawn parts of the HUD, in brush strokes and slabs of ink (see Ink).


## Health: a stroke cut into quarters, the barrier after the health, and a trail of health just lost that catches up
## after a moment.
class VitalBar:
	extends Control

	const TRAIL_DELAY := 0.45
	const TRAIL_SPEED := 1.6  # of max health per second
	const HEIGHT := 16.0
	const PARTS := 4

	var max_value := 100.0
	var value := 100.0
	var barrier := 0.0
	var trail := 100.0
	var _trail_wait := 0.0
	var _drawn := []

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(0, HEIGHT)
		resized.connect(queue_redraw)

	func set_values(v: float, max_v: float, b: float, delta: float) -> void:
		if v < value:
			_trail_wait = TRAIL_DELAY
			trail = maxf(trail, value)
		if _trail_wait > 0.0:
			_trail_wait -= delta
		else:
			trail = move_toward(trail, v, TRAIL_SPEED * max_v * delta)
		trail = maxf(trail, v)
		value = v
		max_value = maxf(max_v, 1.0)
		barrier = b
		var now := [value, max_value, barrier, trail]
		if now != _drawn:
			_drawn = now
			queue_redraw()

	## Somebody else's health from now on: what is gone from it is no news.
	func forget() -> void:
		value = 0.0
		trail = 0.0
		_trail_wait = 0.0

	func is_low() -> bool:
		return value < max_value * HudStyle.LOW_HP

	func _draw() -> void:
		var item := get_canvas_item()
		var r := Rect2(Vector2.ZERO, size)
		var f := clampf(value / max_value, 0.0, 1.0)
		var t := clampf(trail / max_value, 0.0, 1.0)
		HudWidgets.paint_backing(item, r)
		Ink.paint_stroke(item, r, UiStyle.track)
		Ink.paint_stroke(item, r, UiStyle.hp_trail, f, t)
		Ink.paint_stroke(item, r, UiStyle.blood if is_low() else UiStyle.hp, 0.0, f)
		if barrier > 0.0:
			# After the health while there is room, over its end when there isn't.
			var b := clampf(barrier / max_value, 0.0, 1.0)
			var start := minf(maxf(f, t), 1.0 - b)
			Ink.paint_stroke(item, r, UiStyle.barrier, start, start + b)
		for i in range(1, PARTS):
			HudWidgets.paint_notch(self, r, float(i) / PARTS)


## Mana: a thin stroke with a notch every 10 points, or every 20, 40... when there are too many of them.
class ManaBar:
	extends Control

	const HEIGHT := 8.0
	const STEP := 10.0
	const MAX_PARTS := 10.0
	const TRAIL_DELAY := 0.3
	const TRAIL_SPEED := 1.2  # of max mana per second

	var _value := 0.0
	var _max := 1.0
	## Mana just spent, still shown faintly for a moment.
	var _trail := 0.0
	var _trail_wait := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(0, HEIGHT)
		resized.connect(queue_redraw)

	func set_values(v: float, max_v: float, delta: float = 0.0) -> void:
		max_v = maxf(max_v, 1.0)
		var was := _trail
		# A regeneration's trickle leaves no trail, a cost does.
		if v < _value - 0.5:
			_trail = maxf(_trail, _value)
			_trail_wait = TRAIL_DELAY
		if _trail_wait > 0.0:
			_trail_wait -= delta
		else:
			_trail = move_toward(_trail, v, TRAIL_SPEED * max_v * delta)
		_trail = maxf(_trail, v)
		if not is_equal_approx(v, _value) or not is_equal_approx(max_v, _max) or not is_equal_approx(was, _trail):
			_value = v
			_max = max_v
			queue_redraw()

	func _draw() -> void:
		var item := get_canvas_item()
		var r := Rect2(Vector2.ZERO, size)
		HudWidgets.paint_backing(item, r)
		Ink.paint_stroke(item, r, UiStyle.track, 0.0, 1.0, false, 1)
		var full := clampf(_value / _max, 0.0, 1.0)
		Ink.paint_stroke(item, r, Color(UiStyle.bone, 0.55), full, clampf(_trail / _max, 0.0, 1.0), false, 1)
		Ink.paint_stroke(item, r, UiStyle.mana, 0.0, full, false, 1)
		var step := STEP
		while _max / step > MAX_PARTS:
			step *= 2.0
		var at := step
		while at < _max - 0.5:
			HudWidgets.paint_notch(self, r, at / _max)
			at += step


## The status effects on the player: a scrap of ink each with the effect's sign and stacks, the seconds left beside it
## and a stroke that runs out with them.
class EffectRow:
	extends Control

	const CHIP := Vector2(48, 24)
	## From one effect to the next: the seconds stand between them.
	const STEP := Vector2(82, 28)
	const COLUMNS := 4
	const SIGN := 17.0

	## Player.effects: effect number -> [seconds left, stacks, ...].
	var _effects: Dictionary = {}

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

	func update(effects: Dictionary) -> void:
		if effects.is_empty() and _effects.is_empty():
			return
		_effects = effects.duplicate()
		custom_minimum_size = Vector2(0.0, ceilf(float(effects.size()) / COLUMNS) * STEP.y)
		queue_redraw()

	## The effect at this point (global) and the place it takes up: [effect number, Rect2], or [].
	func effect_at(at: Vector2) -> Array:
		var i := 0
		for e: int in _effects:
			var r := Rect2(global_position + _spot(i), STEP - Vector2(4.0, 2.0))
			if r.has_point(at):
				return [e, r]
			i += 1
		return []

	func _spot(i: int) -> Vector2:
		@warning_ignore("integer_division")
		return Vector2(i % COLUMNS, i / COLUMNS) * STEP

	func _draw() -> void:
		var defs := Effects.defs()
		var font := HudStyle.display()
		var i := 0
		for e: int in _effects:
			var def := defs[e]
			var left := float(_effects[e][0])
			var stacks := int(_effects[e][1])
			var color := def.color.lightened(0.25)
			var at := _spot(i)
			i += 1
			Ink.paint_slab(get_canvas_item(), Rect2(at, CHIP), UiStyle.ink, Vector2(3, 3), 1.5, e)
			var box := Rect2(at + Vector2(4.0, 2.0), Vector2.ONE * SIGN)
			var tex := HudStyle.icon(def.mod_id, "effect_" + def.id)
			if tex:
				draw_texture_rect(tex, box, false, Color.WHITE if HudStyle.is_picture(tex) else color)
			else:
				HudWidgets.centered(self, box, HudStyle.monogram(Describe.label(def.name_key, def.id)), 14, color)
			if stacks > 1:
				draw_string(font, at + Vector2(23.0, 16.0), "×%d" % stacks, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, color)
			Ink.paint_stroke(get_canvas_item(), Rect2(at + Vector2(2.0, CHIP.y - 4.0), Vector2(CHIP.x - 6.0, 4.0)), color,
				0.0, clampf(left / maxf(def.duration, 0.01), 0.0, 1.0), false, e)
			# One that lasts is not counted down: something else ends it.
			if def.duration < EffectDef.LASTING:
				HudWidgets.outlined(self, at + Vector2(CHIP.x + 3.0, 17.0), HudWidgets.seconds(left), 17, UiStyle.bone)


## A thin stroke that runs dry to the right.
class ThinBar:
	extends Control

	var color := Color.WHITE
	var ratio := 0.0

	func _init(c: Color, height: int) -> void:
		color = c
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(0, height)
		resized.connect(queue_redraw)

	func set_ratio(r: float) -> void:
		r = clampf(r, 0.0, 1.0)
		if not is_equal_approx(r, ratio):
			ratio = r
			queue_redraw()

	func set_color(c: Color) -> void:
		if c != color:
			color = c
			queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		Ink.paint_stroke(get_canvas_item(), r, UiStyle.track, 0.0, 1.0, true, 1)
		Ink.paint_stroke(get_canvas_item(), r, color, 0.0, ratio, true, 1)


## The difficulty under the name of its stage of threat: a stroke that fills towards the next stage, and at its end a
## dab of the colour that comes then.
class ThreatBar:
	extends Control

	const WIDTH := 132.0
	const HEIGHT := 8.0
	const NEXT := 9.0
	const GAP := 4.0

	var ratio := 0.0
	var color := Color.WHITE
	## Transparent past the last stage.
	var next_color := Color.TRANSPARENT

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(WIDTH, HEIGHT)
		size_flags_horizontal = Control.SIZE_SHRINK_BEGIN

	func set_difficulty(difficulty: float) -> void:
		var list := Threat.stages()
		var i := Threat.stage_at(difficulty)
		var now: Color = (list[i] as ThreatDef).color if i >= 0 else UiStyle.bone
		var after: Color = (list[i + 1] as ThreatDef).color if i >= 0 and i + 1 < list.size() else Color.TRANSPARENT
		var r := Threat.progress(difficulty) if i >= 0 else 0.0
		if absf(r - ratio) > 0.004 or now != color or after != next_color:
			ratio = r
			color = now
			next_color = after
			queue_redraw()

	func _draw() -> void:
		var item := get_canvas_item()
		var r := Rect2(0.0, 0.0, size.x - NEXT - GAP, size.y)
		Ink.paint_stroke(item, r, UiStyle.track, 0.0, 1.0, true, 1)
		Ink.paint_stroke(item, r, color, 0.0, ratio, true, 1)
		var dab := Rect2(size.x - NEXT, 0.0, NEXT, size.y)
		Ink.paint_stroke(item, dab, next_color if next_color.a > 0.0 else color, 0.0, 1.0, true, 1)


## An item: its picture over a glow and a line in the rarity colour, or its sign (or two letters) in that
## colour, on a scrap of ink; copy count in the corner.
class ItemIcon:
	extends Control

	const SIDE := 44.0
	## For crowded places: the end screen.
	const SMALL := 36.0
	## A sign's share of the side.
	const SIGN := 0.66
	## Height of the rarity line under a picture.
	const LINE := 3.0

	var tex: Texture2D
	var mono := ""
	var color := Color.WHITE
	var count := 1
	var side := SIDE
	var mark := ""
	var _seed := 0

	func _init(def: ItemDef, n: int, p_side: float = SIDE) -> void:
		side = p_side
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(side, side)
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		count = n
		if def:
			color = Content.rarity_color(def.rarity)
			mark = Content.rarity_mark(def.rarity)
			tex = HudStyle.icon(def.mod_id, def.id)
			mono = HudStyle.monogram(Describe.label(def.name_key, def.id))
			_seed = def.id.length()
		else:
			color = Color.GRAY
			mono = "?"

	## Smaller or larger, as the strip has room.
	func set_side(p_side: float) -> void:
		if p_side == side:
			return
		side = p_side
		custom_minimum_size = Vector2(side, side)
		size = custom_minimum_size
		queue_redraw()

	func _draw() -> void:
		if tex and HudStyle.is_picture(tex):
			_draw_picture()
		else:
			HudWidgets.paint_icon(self, Rect2(0, 0, side, side), tex, mono, color, side * SIGN, _seed)
		# The rarity's shape in a corner: the colour is not the only thing that tells it.
		if mark != "" and Access.marks():
			Access.draw_mark(self, Vector2(6.0, 6.0), side * 0.11, mark, color)
		if count > 1:
			var font := HudStyle.display()
			var t := str(count)
			var text_size := clampi(roundi(side * 0.44), 13, 20)
			var w := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, text_size).x
			var p := Vector2(side - w - 1.0, side - 1.0)
			draw_string_outline(font, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, text_size, 6, UiStyle.ink)
			draw_string(font, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, text_size, UiStyle.bone)

	func _draw_picture() -> void:
		var r := Rect2(0, 0, side, side)
		Ink.paint_slab(get_canvas_item(), r, UiStyle.ink, Vector2(4, 4), 2.5, _seed)
		# The glow rises from the line and fades out towards the top.
		var low := Color(color, 0.5)
		var high := Color(color, 0.06)
		draw_polygon(PackedVector2Array([Vector2(5, 3), Vector2(side - 2, 3), Vector2(side - 5, side - 2), Vector2(2, side - 2)]),
			PackedColorArray([high, high, low, low]))
		draw_rect(Rect2(2, side - LINE - 1, side - 7, LINE), color)
		draw_texture_rect(tex, Rect2(1, 0, side - 2, side - 2), false)


## A picture's share of the scrap of ink it is drawn on; a sign is smaller (paint_icon's icon_size).
const PICTURE := 0.88


## A scrap of ink with an icon in its middle, or the letters `mono` when there is none. A picture is drawn larger
## and in its own colours, only as see-through as `color`; let `on` filter with mipmaps, it is scaled down a lot.
static func paint_icon(on: Control, r: Rect2, tex: Texture2D, mono: String, color: Color, icon_size: float,
		seed: int = 0) -> void:
	Ink.paint_slab(on.get_canvas_item(), r, UiStyle.ink, Vector2(4, 4), 2.5, seed)
	if tex:
		if HudStyle.is_picture(tex):
			icon_size = minf(r.size.x, r.size.y) * PICTURE
			color = Color(1.0, 1.0, 1.0, color.a)
		on.draw_texture_rect(tex, Rect2(r.get_center() - Vector2.ONE * icon_size * 0.5, Vector2.ONE * icon_size), false, color)
	else:
		centered(on, r, mono, int(icon_size * 0.75), color)


## Draws a line of text in the middle of `r`.
static func centered(on: Control, r: Rect2, text: String, font_size: int, color: Color) -> void:
	var font := HudStyle.display()
	# As large as the player likes it (TextScale), but no wider than its box.
	var asked := font_size
	font_size = TextScale.px(asked)
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	while font_size > asked and w > r.size.x:
		font_size -= 1
		w = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	on.draw_string(font, Vector2(r.get_center().x - w * 0.5, r.get_center().y + font_size * 0.35), text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


## A line of text with an edge of ink, readable over anything. `at`: the start of its base line, or its end when
## `from_right`.
static func outlined(on: Control, at: Vector2, text: String, font_size: int, color: Color, from_right := false) -> void:
	var font := HudStyle.display()
	font_size = TextScale.px(font_size)
	if from_right:
		at.x -= font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	on.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 5, Color(UiStyle.ink, color.a))
	on.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


## Ink under a bar, so it is readable over bright ground.
static func paint_backing(item: RID, r: Rect2) -> void:
	Ink.paint_stroke(item, r.grow(3.0), Color(UiStyle.ink, 0.8), 0.0, 1.0, false, 3)


## A cut through a bar at this share of its length, leaning like the stroke.
static func paint_notch(on: Control, r: Rect2, share: float) -> void:
	var x := r.position.x + r.size.x * share
	on.draw_line(Vector2(x + r.size.y * 0.3, r.position.y), Vector2(x, r.end.y), UiStyle.ink, 2.0)


## Darkens the part of a square that is still to come, clockwise from the top; `done`: 0 to 1.
static func paint_sweep(on: Control, r: Rect2, done: float, color: Color) -> void:
	var from := clampf(done, 0.0, 1.0) * TAU
	var center := r.get_center()
	# Every eighth of a turn is a corner or the middle of a side: between them the edge is straight.
	for i in range(floori(from / (TAU / 8.0)), 8):
		var a := maxf(from, i * TAU / 8.0)
		var b := (i + 1) * TAU / 8.0
		if b - a > 0.01:
			on.draw_colored_polygon(PackedVector2Array([center, _on_square(r, a), _on_square(r, b)]), color)


static func _on_square(r: Rect2, angle: float) -> Vector2:
	var way := Vector2(sin(angle), -cos(angle))
	return r.get_center() + way / maxf(absf(way.x), absf(way.y)) * r.size * 0.5


## Seconds left: tenths only when they matter.
static func seconds(t: float) -> String:
	return "%.1f" % t if t < 10.0 else str(ceili(t))


## The level of a skill in the corner of its icon: bright once it has been raised.
static func paint_level(on: Control, level: int, text: String) -> void:
	if level > 1:
		outlined(on, Vector2(2.0, 12.0), text, 14, UiStyle.bone)


## An ability: its icon on a slab of ink with the level and the mana cost in the corners, the key on a tag under it.
## A ghostly stroke along the bottom means ready, one piece of it for each charge. With no charge left the icon is dark,
## clears clockwise and shows the seconds left; without the mana for it, it says so.
class AbilitySlot:
	extends Control

	const SIZE := 58.0
	const TAG := 18.0
	const TAG_GAP := 3.0
	## How much the slot swells at the moment a charge comes back.
	const POP := 0.16
	## Seconds the snap of a ready ability lasts.
	const SNAP := 0.42
	## Seconds a line of the tally stands out after it has grown.
	const GROWN := 0.9
	## With more charges than this the stroke is in one piece and a number counts them.
	const MAX_PIECES := 6
	## Seconds. A shorter cooldown would only flicker.
	const BRIEF := 1.0

	var def: AbilityDef
	## Whose ability it is, for its own gauge (AbilityDef.gauge).
	var owner_player: Player
	var _box: Control
	## Empty on the screen of a player who is only watched: there is nothing to press.
	var _key := ""
	var _tex: Texture2D
	var _mono := ""
	var _level := ""
	var _level_number := 1
	## -1 until the first update: a slot just made has nothing that comes back.
	var _charges := -1
	var _max_charges := 1
	var _cd := 0.0
	var _no_mana := false
	var _cost := 0.0
	var _whole := 0.0
	var _blocked := false
	var _flash := 0.0
	## 1 the moment a charge comes back, down to 0: the pop and the ring round the slot.
	var _snap := 0.0
	## What it is worth with the items that make it stronger (Power.of_ability), 0 for nothing to show.
	var power := 0.0
	## The level its weapon reloads at, where levels raised one number alone; 0 for the level shown.
	var reload_level := 0
	var _gauge := 0.0  # of a weapon: how far a bow is drawn, how hot a beam is
	var _own_gauge: Dictionary = {}  # AbilityDef.gauge
	var _tally: Array = []  # AbilityDef.tally, without what only the tip has
	## 1 the moment the tally has grown, down to 0.
	var _grown := 0.0

	func _init(p_def: AbilityDef, key_text: String, level: int = 1) -> void:
		def = p_def
		_level = Describe.level(level)
		_level_number = level
		_key = key_text.to_upper()
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(SIZE, SIZE + TAG_GAP + TAG)
		_box = Control.new()
		_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_box.size = custom_minimum_size
		_box.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_box.draw.connect(_draw_box)
		add_child(_box)
		_tex = HudStyle.icon(def.mod_id, def.id)
		_mono = HudStyle.monogram(Describe.label(def.name_key, def.id))

	## state: [charges, seconds to the next charge, max charges], of a weapon more (WeaponDef).
	## blocked: needs the weapon that is not in the hand (AbilityDef.armed), or a mod holds it back. cost: the mana a use
	## takes now, below 0 for the ability's own.
	func update(state: Array, mana: float, delta: float, blocked: bool = false, cost: float = -1.0) -> void:
		var had := _charges
		_blocked = blocked
		_charges = int(state[0])
		_cd = float(state[1])
		_max_charges = int(state[2])
		_gauge = float(state[WeaponDef.GAUGE]) if def.weapon else 0.0
		_own_gauge = {}
		if def.gauge.is_valid() and is_instance_valid(owner_player):
			var shown: Variant = def.gauge.call(owner_player)
			if shown is Dictionary:
				_own_gauge = shown
		var tally := def.tallied(owner_player).filter(func(l: Dictionary) -> bool: return not l.get("tip", false))
		if tally.size() > 0 and str(tally) != str(_tally) and had >= 0:
			_grown = 1.0
		_tally = tally
		_grown = maxf(_grown - delta / GROWN, 0.0)
		_cost = def.mana_cost if cost < 0.0 else cost
		_whole = Abilities.recharge_length(state, def)
		_no_mana = mana < _cost
		# Not for weapons, whose charge is back with every swing.
		if _charges > had and had >= 0 and is_inside_tree() and not (def.weapon or def.attack or def.cooldown < BRIEF):
			_snap = 1.0
			if Settings.values.flashes:
				_flash = 1.0
		_flash = maxf(_flash - delta * 2.2, 0.0)
		if _snap > 0.0 or _box.scale != Vector2.ONE:
			_snap = maxf(_snap - delta / SNAP, 0.0)
			_box.pivot_offset = Vector2(SIZE, SIZE) * 0.5
			# Out fast, back slowly.
			var swell := POP * _snap * _snap if Settings.values.menu_motion else 0.0
			_box.scale = Vector2.ONE * (1.0 + swell)
		_box.queue_redraw()

	func _draw_box() -> void:
		var r := Rect2(0, 0, SIZE, SIZE)
		# A weapon's swing-to-swing time would only flicker, and so would a very short cooldown.
		var w := def.weapon
		var brief := w == null and (def.attack or def.cooldown < BRIEF)
		var recharging := _charges < _max_charges and _cd > 0.0 and not brief
		var usable := (_charges > 0 or brief) and not _no_mana and not _blocked
		var waiting := recharging and _charges == 0
		var whole := _whole
		if w:
			whole = w.cool_time if w.heat_time > 0.0 else def.reload_at(reload_level if reload_level > 0 else _level_number)
		var done := 1.0 - clampf(_cd / maxf(whole, 0.01), 0.0, 1.0)
		var icon_color := Color(UiStyle.bone, 1.0 if usable else (0.5 if waiting else 0.3))
		if _flash > 0.0 and usable and not brief:
			icon_color = UiStyle.bone.lerp(UiStyle.spirit, _flash)
		# A ghostly ring leaves a slot that has just become ready.
		if _flash > 0.0 and usable and not brief:
			var out := 2.0 + (1.0 - _flash) * 7.0
			Ink.paint_slab(_box.get_canvas_item(), r.grow(out), Color(UiStyle.spirit, _flash * 0.85), Vector2(5, 5), 3.0,
				def.id.length())
		HudWidgets.paint_icon(_box, r, _tex, _mono, icon_color, 32.0, def.id.length())
		if waiting:
			HudWidgets.paint_sweep(_box, r.grow(-3.0), done, Color(UiStyle.ink, 0.8))
		_draw_stroke(Rect2(3.0, SIZE - 6.0, SIZE - 8.0, 6.0), usable, brief, done if recharging else 0.0)
		if waiting:
			_middle(HudWidgets.seconds(_cd), 29, UiStyle.bone)
		elif _no_mana:
			_middle(tr("HUD_NO_MANA").to_upper(), 16, UiStyle.mana)
		HudWidgets.paint_level(_box, _level_number, _level)
		if power > 0.0:
			HudWidgets.outlined(_box, Vector2(3.0, SIZE - 8.0), str(roundi(power)), 14, UiStyle.gold)
		if _cost > 0.0:
			HudWidgets.outlined(_box, Vector2(SIZE - 3.0, 14.0), str(roundi(_cost)), 16, UiStyle.mana, true)
		_draw_key(usable)
		_draw_tally()

	## What it has brought so far. A line with a "short" stands on the icon itself, in its lower left corner, the last one
	## lowest; the others are written over the slot, the last one lowest.
	func _draw_tally() -> void:
		var font_size := 15 + roundi(5.0 * _grown * _grown)
		_draw_shorts(_tally.filter(func(l: Dictionary) -> bool: return l.has("short")))
		var y := -7.0
		for i in range(_tally.size() - 1, -1, -1):
			if _tally[i].has("short"):
				continue
			var text := str(_tally[i].get("text", ""))
			var w := HudStyle.display().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			var color: Color = _tally[i].get("color", UiStyle.bone)
			HudWidgets.outlined(_box, Vector2(SIZE - w, y), text, font_size, color.lerp(Color.WHITE, _grown * 0.6))
			y -= font_size + 2.0

	func _draw_shorts(lines: Array) -> void:
		var y := SIZE - 9.0
		for i in range(lines.size() - 1, -1, -1):
			var text := str(lines[i].short)
			var font_size := 15 + roundi(4.0 * _grown * _grown)
			while font_size > 10 and HudStyle.display().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, TextScale.px(font_size)).x > SIZE - 6.0:
				font_size -= 1
			var color: Color = lines[i].get("color", UiStyle.bone)
			HudWidgets.outlined(_box, Vector2(4.0, y), text, font_size, color.lerp(Color.WHITE, _grown * 0.6))
			y -= font_size - 1.0

	func _draw_stroke(line: Rect2, usable: bool, brief: bool, done: float) -> void:
		var item := _box.get_canvas_item()
		if not _own_gauge.is_empty():
			Ink.paint_stroke(item, line, UiStyle.dim, 0.0, 1.0, false, 2)
			Ink.paint_stroke(item, line, _own_gauge.get("color", UiStyle.spirit), 0.0,
				clampf(float(_own_gauge.get("value", 0.0)), 0.0, 1.0), false, 2)
			var text := str(_own_gauge.get("text", ""))
			if text != "":
				_middle(text, 18, _own_gauge.get("color", UiStyle.bone))
			return
		if _gauge > 0.0 and done <= 0.0:
			# A bow being drawn, or the heat of a beam.
			var hot := def.weapon.heat_time > 0.0 and _gauge > 0.75
			Ink.paint_stroke(item, line, UiStyle.dim, 0.0, 1.0, false, 2)
			Ink.paint_stroke(item, line, UiStyle.blood if hot else UiStyle.spirit, 0.0, _gauge, false, 2)
			# Close to overheating: not the colour alone.
			if hot and Access.marks():
				HudWidgets.outlined(_box, Vector2(line.end.x, line.position.y - 2.0), "!", 18, UiStyle.blood, true)
			return
		var pieces := _max_charges if _max_charges <= MAX_PIECES else 1
		var full := _charges if pieces > 1 else int(_charges > 0 or brief)
		var gap := 4.0 if pieces < 4 else 2.0
		var width := (line.size.x - (pieces - 1) * gap) / pieces
		for i in pieces:
			var piece := Rect2(line.position + Vector2(i * (width + gap), 0.0), Vector2(width, line.size.y))
			Ink.paint_stroke(item, piece, UiStyle.track, 0.0, 1.0, false, i + 2)
			if i < full:
				# The charge that has just come back swells.
				var grow := _flash * 2.5 if i == full - 1 and usable and not brief else 0.0
				Ink.paint_stroke(item, piece.grow_individual(0.0, grow, 0.0, grow),
					UiStyle.spirit if usable else UiStyle.dim, 0.0, 1.0, false, i + 2)
			elif i == full:
				Ink.paint_stroke(item, piece, UiStyle.dim, 0.0, done, false, i + 2)
		if _max_charges > MAX_PIECES:
			HudWidgets.outlined(_box, Vector2(SIZE - 4.0, SIZE - 8.0), str(_charges), 16, UiStyle.spirit, true)

	func _middle(text: String, font_size: int, color: Color) -> void:
		var w := HudStyle.display().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		HudWidgets.outlined(_box, Vector2((SIZE - w) * 0.5, SIZE * 0.5 + font_size * 0.35), text, font_size, color)

	func _draw_key(usable: bool) -> void:
		if _key == "":
			return
		var font := HudStyle.display()
		var font_size := 16
		# A long name of a key gets smaller letters: the tag must not reach the next slot.
		while font_size > 9 and font.get_string_size(_key, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > SIZE - 6.0:
			font_size -= 1
		var w := maxf(font.get_string_size(_key, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 10.0, TAG)
		var tag := Rect2((SIZE - w) * 0.5, SIZE + TAG_GAP, w, TAG)
		Ink.paint_slab(_box.get_canvas_item(), tag, UiStyle.bone if usable else UiStyle.bone.lerp(UiStyle.ink, 0.42),
			Vector2(2, 2), 1.2, _key.length())
		if not PadGlyphs.draw_tag(_box, tag, _key, UiStyle.ink):
			HudWidgets.centered(_box, tag, _key, font_size, UiStyle.ink)


## An inborn skill that works by itself: a smaller icon with its level and without a key, for there is nothing to press.
## One that follows the mana (ItemDef.mana_stats) shows what it gives right now, a penalty in blood.
class PassiveIcon:
	extends Control

	## Two of them, one over the other, are as tall as an AbilitySlot with its key.
	const SIDE := 35.0
	const GAP := 3
	const MAX_COLUMNS := 5

	var _def: ItemDef
	var _tex: Texture2D
	var _mono := ""
	var _level := ""
	var _level_number := 1
	## What the first of its mana_stats gives now, "" for a passive that has none.
	var _bonus := ""
	var _share := 0.0
	## Copies of ItemDef.counts the player has.
	var _count := 0

	## What it is worth with the items that make it stronger (Power.of_grown), 0 for nothing to show.
	var power := 0.0
	## The level the number under it stands at, where levels raised one number alone; 0 for the level shown.
	var bonus_level := 0
	## The same of the share of mana at which there is no bonus (ItemDef.mana_share).
	var neutral_level := 1

	func _init(def: ItemDef, level: int, count: int = 0) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(SIDE, SIDE)
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_def = def
		_tex = HudStyle.icon(def.mod_id, def.id)
		_mono = HudStyle.monogram(Describe.label(def.name_key, def.id))
		_level = Describe.level(level)
		_level_number = level
		_count = count

	## `full`: the share of his mana the player has.
	func update(full: float) -> void:
		if _def.mana_stats.is_empty():
			return
		var stat_id: String = _def.mana_stats.keys()[0]
		var stat: StatDef = Content.stats.get(stat_id)
		var share := _def.mana_share(full, neutral_level)
		if stat == null or (is_equal_approx(share, _share) and _bonus != ""):
			return
		_share = share
		_bonus = Describe.amount(roundf(_def.mana_gain(stat_id, bonus_level if bonus_level > 0 else _level_number) * share), stat.unit, true)
		queue_redraw()

	func _draw() -> void:
		# Nothing to press: it stands back from the abilities.
		HudWidgets.paint_icon(self, Rect2(0, 0, SIDE, SIDE), _tex, _mono, Color(UiStyle.bone, 0.7), 21.0, _def.id.length())
		if _bonus != "":
			var color := UiStyle.spirit if _share >= 0.0 else UiStyle.blood
			var line := Rect2(2.0, SIDE - 5.0, SIDE - 6.0, 5.0)
			Ink.paint_stroke(get_canvas_item(), line, UiStyle.track, 0.0, 1.0, false, 2)
			Ink.paint_stroke(get_canvas_item(), line, color, 0.0, minf(absf(_share), 1.0), false, 2)
			var w := HudStyle.display().get_string_size(_bonus, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
			HudWidgets.outlined(self, Vector2((SIDE - w) * 0.5, SIDE - 7.0), _bonus, 14, color)
		if _count > 0:
			HudWidgets.outlined(self, Vector2(SIDE - 2.0, SIDE - 3.0), "+%d" % _count, 14, UiStyle.spirit, true)
		# In the corner the abilities have it in; what the mana gives now takes the whole of that line.
		if power > 0.0 and _bonus == "":
			HudWidgets.outlined(self, Vector2(2.0, SIDE - 3.0), str(roundi(power)), 13, UiStyle.gold)
		HudWidgets.paint_level(self, _level_number, _level)


## The charge of a throw round the crosshair: an arc on either side that grows from below; full, both flare up and
## stay bright.
class ChargeArc:
	extends Control

	const RADIUS := 23.0
	const HALF_ARC := 0.95
	const FLARE := 14.0
	const FLARE_TIME := 0.25

	var _charge := 0.0
	var _flare := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	## charge: 0 to 1; 0 shows nothing.
	func show_charge(charge: float, delta: float) -> void:
		if charge <= 0.0 and _charge <= 0.0:
			return
		_flare = 1.0 if charge >= 1.0 and _charge < 1.0 else maxf(_flare - delta / FLARE_TIME, 0.0)
		_charge = charge
		queue_redraw()

	func _draw() -> void:
		if _charge <= 0.0:
			return
		var full := _charge >= 1.0
		var radius := RADIUS + FLARE * _flare
		for side: float in [0.0, PI]:
			var from := side + (HALF_ARC if side == 0.0 else -HALF_ARC)
			var way := -1.0 if side == 0.0 else 1.0
			draw_arc(Vector2.ZERO, radius, from, from + way * HALF_ARC * 2.0, 24, Color(UiStyle.ink, 0.55), 6.0, true)
			draw_arc(Vector2.ZERO, radius, from, from + way * HALF_ARC * 2.0 * _charge, 24,
				UiStyle.spirit if full else Color(UiStyle.bone, 0.85), 5.0 if full else 3.0, true)


## A torn slash of blood round the middle of the screen, on the side a hit came from. Fades out.
class HitIndicator:
	extends Control

	const FADE := 0.9
	## Of half the screen's height.
	const RADIUS := 0.62
	const HALF_ARC := 0.42
	const THICKNESS := 20.0
	const POINTS := 28

	var _angle := 0.0
	var _alpha := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	## `angle`: 0 is straight ahead (top of the screen), clockwise in radians.
	func hit(angle: float) -> void:
		_angle = angle
		_alpha = 1.0
		queue_redraw()

	func _process(delta: float) -> void:
		if _alpha > 0.0:
			_alpha = maxf(_alpha - delta / FADE, 0.0)
			queue_redraw()

	func _draw() -> void:
		if _alpha <= 0.0:
			return
		var radius := size.y * 0.5 * RADIUS
		var outer := PackedVector2Array()
		var inner := PackedVector2Array()
		for i in POINTS + 1:
			var t := float(i) / POINTS * 2.0 - 1.0
			var dir := Vector2.from_angle(_angle - PI * 0.5 + t * HALF_ARC)
			# Thickest in the middle, torn on both sides, never quite closed.
			var half := THICKNESS * 0.5 * (1.0 - t * t) + 0.5
			outer.append(size * 0.5 + dir * (radius + half * (1.0 + 0.35 * Ink.noise(40, i))))
			inner.append(size * 0.5 + dir * (radius - half * (1.0 + 0.35 * Ink.noise(41, i))))
		inner.reverse()
		outer.append_array(inner)
		draw_colored_polygon(outer, Color(UiStyle.blood, _alpha * 0.9))


## The edges of the screen, in blood while the health is low: a glance anywhere tells it. Hidden, and drawn by
## nothing, while the health is fine. The effects slider weakens it, the flashes setting takes away its beat.
class DangerVignette:
	extends ColorRect

	## How strong the edge of a single hit is, of the whole.
	const STRIKE := 0.4
	## Frames it is drawn in with nothing to show, under the loading screen: the first draw of a shader takes a while.
	const FIRST_FRAMES := 4
	var _level := 0.0
	var _struck := 0.0
	var _time := 0.0
	var _drawn := 0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var m := ShaderMaterial.new()
		m.shader = preload("res://src/client/danger_edge.gdshader")
		m.set_shader_parameter("blood", UiStyle.blood)
		material = m
		resized.connect(func() -> void: m.set_shader_parameter("aspect", size.x / maxf(size.y, 1.0)))

	## A hit that took a real piece of the health.
	func strike() -> void:
		if Settings.values.flashes:
			_struck = 1.0

	## `share`: of the whole health left. `on`: the player is alive and the run goes on.
	func show_health(share: float, on: bool, delta: float) -> void:
		var want := 0.0
		if on and share < HudStyle.LOW_HP:
			want = 0.5 + 0.4 * (1.0 - share / HudStyle.LOW_HP)
		_level = move_toward(_level, want, delta * 2.5) if on else 0.0
		_struck = maxf(_struck - delta * 2.5, 0.0) if on else 0.0
		var alpha := _level
		if _level > 0.0 and Settings.values.flashes and Settings.values.menu_motion:
			_time += delta
			alpha *= 0.84 + 0.16 * sin(_time * 4.4)
		var much := float(Settings.values.effects_intensity)
		alpha = maxf(alpha * lerpf(0.65, 1.0, much), _struck * STRIKE * much)
		_drawn = mini(_drawn + 1, FIRST_FRAMES)
		visible = alpha > 0.005 or _drawn < FIRST_FRAMES
		if visible:
			(material as ShaderMaterial).set_shader_parameter("amount", alpha)


## Behind the slab of a picked up card: its rarity as a torn lip of colour, wider the rarer the card.
class PickupLook:
	extends Control

	const ICON := 46.0
	var color := Color.WHITE
	## 0 common .. 3 the rarest.
	var tier := 0
	var _tween: Tween

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		show_behind_parent = true
		resized.connect(queue_redraw)

	## How rare a card of this rarity is, by how often it falls; what never falls and makes no sound is a gift.
	static func tier_of(rarity: String) -> int:
		var def: RarityDef = Content.rarities.get(rarity)
		if def == null or (def.weight <= 0.0 and def.pickup_sound == ""):
			return 0
		return 0 if def.weight >= 50.0 else (1 if def.weight >= 8.0 else (2 if def.weight >= 2.0 else 3))

	## A card has come: the panel holding this arrives with the weight of its rarity.
	func arrive(p_tier: int, p_color: Color, panel: Control) -> void:
		tier = p_tier
		color = p_color
		queue_redraw()
		if _tween:
			_tween.kill()
		panel.scale = Vector2.ONE
		modulate.a = 1.0
		if not panel.is_inside_tree():
			return
		_tween = create_tween().set_ignore_time_scale()
		if Settings.values.menu_motion:
			panel.pivot_offset = panel.size * 0.5
			panel.scale = Vector2.ONE * (1.1 + 0.07 * tier)
			_tween.tween_property(panel, "scale", Vector2.ONE, 0.2 + 0.05 * tier).set_trans(Tween.TRANS_BACK) \
				.set_ease(Tween.EASE_OUT)
		else:
			_tween.tween_interval(0.01)
		# The rare ones beat twice.
		if tier >= 2 and Settings.values.flashes:
			for i in 2:
				_tween.tween_property(self, "modulate:a", 0.35, 0.16)
				_tween.tween_property(self, "modulate:a", 1.0, 0.16)

	func _draw() -> void:
		var panel := get_parent() as Control
		var r := Rect2(-position, panel.size)
		var out := 3.0 + tier * 2.0
		Ink.paint_slab(get_canvas_item(), Rect2(r.position + Vector2(-out, out), r.size), Color(color, 0.55 + 0.15 * tier),
			Vector2(14, 14), 3.0 + tier, 23)
