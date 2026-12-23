class_name HudWidgets
## Small drawn parts of the HUD, in brush strokes and slabs of ink (see Ink).


## Health: a thick stroke, the barrier after the health, and a trail of health just lost that catches up
## after a moment.
class VitalBar:
	extends Control

	const TRAIL_DELAY := 0.45
	const TRAIL_SPEED := 1.6  # of max health per second

	var max_value := 100.0
	var value := 100.0
	var barrier := 0.0
	var trail := 100.0
	var _trail_wait := 0.0
	var _drawn := []

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(0, 18)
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

	func is_low() -> bool:
		return value < max_value * HudStyle.LOW_HP

	func _draw() -> void:
		var item := get_canvas_item()
		var r := Rect2(Vector2.ZERO, size)
		var f := clampf(value / max_value, 0.0, 1.0)
		var t := clampf(trail / max_value, 0.0, 1.0)
		Ink.paint_stroke(item, r, UiStyle.track)
		Ink.paint_stroke(item, r, UiStyle.hp_trail, f, t)
		Ink.paint_stroke(item, r, UiStyle.blood if is_low() else UiStyle.hp, 0.0, f)
		if barrier > 0.0:
			# After the health while there is room, over its end when there isn't.
			var b := clampf(barrier / max_value, 0.0, 1.0)
			var start := minf(maxf(f, t), 1.0 - b)
			Ink.paint_stroke(item, r, UiStyle.barrier, start, start + b)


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


## Difficulty as tally marks: one per step of 1.0 from difficulty 1, the current one filling from below.
## Past the last mark all of them are blood.
class DifficultyBar:
	extends Control

	const MARKS := 5
	const MARK := Vector2(7, 18)
	const GAP := 6.0
	const LEAN := 5.0

	var difficulty := 1.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(MARKS * MARK.x + (MARKS - 1) * GAP + LEAN, MARK.y)

	func set_difficulty(d: float) -> void:
		if absf(d - difficulty) > 0.002:
			difficulty = d
			queue_redraw()

	func _draw() -> void:
		var pos := maxf(difficulty - 1.0, 0.0)
		for i in MARKS:
			var at := Vector2(i * (MARK.x + GAP), 0.0)
			_mark(at, 1.0, UiStyle.track)
			_mark(at, clampf(pos - i, 0.0, 1.0), UiStyle.blood if pos >= MARKS else UiStyle.bone)

	func _mark(at: Vector2, part: float, color: Color) -> void:
		if part <= 0.05:
			return
		var y := MARK.y * (1.0 - part)
		draw_colored_polygon(PackedVector2Array([
			at + Vector2(LEAN * part, y), at + Vector2(LEAN * part + MARK.x, y),
			at + Vector2(MARK.x, MARK.y), at + Vector2(0.0, MARK.y)]), color)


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
	var _seed := 0

	func _init(def: ItemDef, n: int, p_side: float = SIDE) -> void:
		side = p_side
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(side, side)
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		count = n
		if def:
			color = Content.rarity_color(def.rarity)
			tex = HudStyle.icon(def.mod_id, def.id)
			mono = HudStyle.monogram(Describe.label(def.name_key, def.id))
			_seed = def.id.length()
		else:
			color = Color.GRAY
			mono = "?"

	func _draw() -> void:
		if tex and HudStyle.is_picture(tex):
			_draw_picture()
		else:
			HudWidgets.paint_icon(self, Rect2(0, 0, side, side), tex, mono, color, side * SIGN, _seed)
		if count > 1:
			var font := HudStyle.display()
			var t := str(count)
			var w := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
			var p := Vector2(side - w - 1.0, side - 1.0)
			draw_string_outline(font, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 6, UiStyle.ink)
			draw_string(font, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, UiStyle.bone)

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
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	on.draw_string(font, Vector2(r.get_center().x - w * 0.5, r.get_center().y + font_size * 0.35), text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


## An ability: its icon on a slab of ink, the key under it. A ghostly stroke along the bottom means ready;
## while it recharges the stroke grows back and the seconds left stand over the dimmed icon.
class AbilitySlot:
	extends VBoxContainer

	const SIZE := 68.0

	var def: AbilityDef
	var _box: Control
	var _key: Label
	var _tex: Texture2D
	var _mono := ""
	var _level := ""
	var _charges := 0
	var _max_charges := 1
	var _cd := 0.0
	var _no_mana := false
	var _blocked := false
	var _flash := 0.0
	var _gauge := 0.0  # of a weapon: how far a bow is drawn, how hot a beam is

	func _init(p_def: AbilityDef, key_text: String, level: int = 1) -> void:
		def = p_def
		_level = Describe.level(level)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		alignment = BoxContainer.ALIGNMENT_CENTER
		add_theme_constant_override("separation", 4)
		_box = Control.new()
		_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_box.custom_minimum_size = Vector2(SIZE, SIZE)
		_box.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_box.draw.connect(_draw_box)
		add_child(_box)
		_key = HudStyle.caption(19)
		_key.text = key_text.to_upper()
		_key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		add_child(_key)
		_tex = HudStyle.icon(def.mod_id, def.id)
		_mono = HudStyle.monogram(Describe.label(def.name_key, def.id))

	## state: [charges, seconds to the next charge, max charges], of a weapon more (WeaponDef).
	## blocked: needs the weapon that is not in the hand (AbilityDef.armed).
	func update(state: Array, mana: float, delta: float, blocked: bool = false) -> void:
		var was_empty := _charges == 0
		_blocked = blocked
		_charges = int(state[0])
		_cd = float(state[1])
		_max_charges = int(state[2])
		_gauge = float(state[WeaponDef.GAUGE]) if def.weapon else 0.0
		_no_mana = mana < def.mana_cost
		if was_empty and _charges > 0 and is_inside_tree():
			_flash = 1.0
		_flash = maxf(_flash - delta * 2.2, 0.0)
		_box.queue_redraw()

	func _draw_box() -> void:
		var r := Rect2(0, 0, SIZE, SIZE)
		var item := _box.get_canvas_item()
		# A weapon's swing-to-swing time would only flicker.
		var w := def.weapon
		var recharging := _charges < _max_charges and _cd > 0.0 and (w != null or not def.attack)
		var brief := def.attack and w == null
		var usable := (_charges > 0 or brief) and not _no_mana and not _blocked
		var icon_color := Color(UiStyle.bone, 1.0 if usable else 0.25)
		if _flash > 0.0 and usable and not brief:
			icon_color = UiStyle.bone.lerp(UiStyle.spirit, _flash)
		HudWidgets.paint_icon(_box, r, _tex, _mono, icon_color, 36.0, def.id.length())
		var line := Rect2(3.0, SIZE - 6.0, SIZE - 8.0, 7.0)
		if recharging:
			var whole := def.cooldown
			if w:
				whole = w.cool_time if w.heat_time > 0.0 else w.reload_time
			Ink.paint_stroke(item, line, UiStyle.dim, 0.0,
				1.0 - clampf(_cd / maxf(whole, 0.01), 0.0, 1.0), false, 2)
			if _charges == 0:
				HudWidgets.centered(_box, r, "%.1f" % _cd, 36, UiStyle.bone)
		elif _gauge > 0.0:
			# A bow being drawn, or the heat of a beam.
			var hot := w.heat_time > 0.0 and _gauge > 0.75
			Ink.paint_stroke(item, line, UiStyle.dim, 0.0, 1.0, false, 2)
			Ink.paint_stroke(item, line, UiStyle.blood if hot else UiStyle.spirit, 0.0, _gauge, false, 2)
		elif usable:
			var grow := _flash * 5.0 if not brief else 0.0
			Ink.paint_stroke(item, line.grow_individual(0.0, grow * 0.5, 0.0, grow * 0.5), UiStyle.spirit, 0.0, 1.0, false, 2)
		var font := HudStyle.display()
		_box.draw_string_outline(font, Vector2(4.0, 15.0), _level, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 5, UiStyle.ink)
		_box.draw_string(font, Vector2(4.0, 15.0), _level, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UiStyle.dim)
		if _max_charges > 1:
			HudWidgets.centered(_box, Rect2(SIZE - 22.0, 2.0, 18.0, 20.0), str(_charges), 18, UiStyle.spirit)


## An inborn skill that works by itself: a smaller icon without a key or a stroke, for there is nothing to press.
class PassiveIcon:
	extends Control

	## Two of them, one over the other, are as tall as an AbilitySlot with its key.
	const SIDE := 44.0
	const GAP := 6
	const MAX_COLUMNS := 5

	var _tex: Texture2D
	var _mono := ""
	var _level := ""
	var _seed := 0

	func _init(def: ItemDef, level: int) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(SIDE, SIDE)
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_tex = HudStyle.icon(def.mod_id, def.id)
		_mono = HudStyle.monogram(Describe.label(def.name_key, def.id))
		_level = str(level) if level > 1 else ""
		_seed = def.id.length()

	func _draw() -> void:
		HudWidgets.paint_icon(self, Rect2(0, 0, SIDE, SIDE), _tex, _mono, Color(UiStyle.bone, 0.8), 26.0, _seed)
		var font := HudStyle.display()
		draw_string_outline(font, Vector2(3.0, 13.0), _level, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 5, UiStyle.ink)
		draw_string(font, Vector2(3.0, 13.0), _level, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UiStyle.dim)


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


## A movement skill (AbilityDef.movement: the strafe), apart from the ability bar: a stroke per charge that is
## ghostly when the charge is ready and grows while it comes back, with the key and the level under them.
class MovementGauge:
	extends Control

	const PIP := Vector2(42, 8)
	const GAP := 6.0
	const HEIGHT := 34.0
	const KEY_FONT := 19
	const LEVEL_FONT := 14
	const LEVEL_GAP := 8.0

	var def: AbilityDef
	var _key := ""
	var _level := ""
	var _charges := 0
	var _max_charges := 1
	var _cd := 0.0
	var _no_mana := false
	var _flash := 0.0

	func _init(p_def: AbilityDef, key_text: String, level: int = 1) -> void:
		def = p_def
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_key = key_text.to_upper()
		_level = Describe.level(level)
		_resize()

	## state: [charges, seconds to the next charge, max charges] (the same as AbilitySlot.update).
	func update(state: Array, mana: float, delta: float) -> void:
		var had := _charges
		_charges = int(state[0])
		_cd = float(state[1])
		if int(state[2]) != _max_charges:
			_max_charges = int(state[2])
			_resize()
		_no_mana = mana < def.mana_cost
		if _charges > had and is_inside_tree():
			_flash = 1.0
		_flash = maxf(_flash - delta * 2.5, 0.0)
		queue_redraw()

	func _resize() -> void:
		custom_minimum_size = Vector2(maxf(_pips_width(), _width(_key, KEY_FONT) + LEVEL_GAP + _width(_level, LEVEL_FONT)), HEIGHT)

	func _width(text: String, font_size: int) -> float:
		return HudStyle.display().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x

	func _pips_width() -> float:
		return _max_charges * PIP.x + (_max_charges - 1) * GAP

	func _draw() -> void:
		var item := get_canvas_item()
		var x := (size.x - _pips_width()) / 2.0
		for i in _max_charges:
			var r := Rect2(x + i * (PIP.x + GAP), 0.0, PIP.x, PIP.y)
			# Ink under the stroke keeps it readable over bright ground.
			Ink.paint_stroke(item, r.grow(2.5), Color(UiStyle.ink, 0.7), 0.0, 1.0, false, i)
			if i < _charges:
				var grow := _flash * 4.0 if i == _charges - 1 else 0.0
				Ink.paint_stroke(item, r.grow_individual(0.0, grow * 0.5, 0.0, grow * 0.5),
					UiStyle.dim if _no_mana else UiStyle.spirit, 0.0, 1.0, false, i)
			elif i == _charges and _cd > 0.0:
				Ink.paint_stroke(item, r, UiStyle.dim, 0.0,
					1.0 - clampf(_cd / maxf(def.cooldown, 0.01), 0.0, 1.0), false, i)
		var font := HudStyle.display()
		var w := _width(_key, KEY_FONT) + LEVEL_GAP
		var p := Vector2((size.x - w - _width(_level, LEVEL_FONT)) / 2.0, HEIGHT - 5.0)
		draw_string_outline(font, p, _key, HORIZONTAL_ALIGNMENT_LEFT, -1, KEY_FONT, 5, Color(UiStyle.ink, 0.7))
		draw_string(font, p, _key, HORIZONTAL_ALIGNMENT_LEFT, -1, KEY_FONT, UiStyle.bone)
		p.x += w
		draw_string_outline(font, p, _level, HORIZONTAL_ALIGNMENT_LEFT, -1, LEVEL_FONT, 5, Color(UiStyle.ink, 0.7))
		draw_string(font, p, _level, HORIZONTAL_ALIGNMENT_LEFT, -1, LEVEL_FONT, UiStyle.dim)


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
