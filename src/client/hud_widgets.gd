class_name HudWidgets
## Small drawn parts of the HUD.


## Health: segments of 10 points, barrier after the health, and a light trail of health just lost
## that catches up after a moment.
class VitalBar:
	extends Control

	const TRAIL_DELAY := 0.45
	const TRAIL_SPEED := 1.6  # of max health per second

	var max_value := 100.0
	var value := 100.0
	var barrier := 0.0
	var trail := 100.0
	var _trail_wait := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(0, 12)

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
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		draw_rect(Rect2(0, 0, w, h), HudStyle.TRACK)
		var f := clampf(value / max_value, 0.0, 1.0)
		var t := clampf(trail / max_value, 0.0, 1.0)
		if t > f:
			draw_rect(Rect2(w * f, 0, w * (t - f), h), HudStyle.HP_TRAIL)
		draw_rect(Rect2(0, 0, w * f, h), HudStyle.HP)
		if barrier > 0.0:
			# After the health while there is room, over its end when there isn't.
			var b := clampf(barrier / max_value, 0.0, 1.0)
			var start := minf(maxf(f, t), 1.0 - b)
			draw_rect(Rect2(w * start, 0, w * b, h), HudStyle.BARRIER)
		# Segment gaps: one per 10 points, or fewer when health is large.
		var step := 10.0
		while max_value / step > 30.0:
			step *= 2.5
		var x := step
		while x < max_value - 0.01:
			draw_rect(Rect2(w * x / max_value - 1.0, 0, 2.0, h), Color(0.02, 0.03, 0.09, 0.75))
			x += step


## A thin bar with an optional glow.
class ThinBar:
	extends Control

	var color := Color.WHITE
	var ratio := 0.0

	func _init(c: Color, height: int) -> void:
		color = c
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(0, height)

	func set_ratio(r: float) -> void:
		r = clampf(r, 0.0, 1.0)
		if not is_equal_approx(r, ratio):
			ratio = r
			queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), HudStyle.TRACK)
		if ratio > 0.0:
			draw_rect(Rect2(-1, -1, size.x * ratio + 2, size.y + 2), Color(color, 0.25))
			draw_rect(Rect2(0, 0, size.x * ratio, size.y), color)


## Difficulty: coloured steps of 1.0 from difficulty 1 and a white mark where it is now.
class DifficultyBar:
	extends Control

	var difficulty := 1.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(210, 13)

	func set_difficulty(d: float) -> void:
		if absf(d - difficulty) > 0.002:
			difficulty = d
			queue_redraw()

	func _draw() -> void:
		var steps := HudStyle.DIFFICULTY_STEPS
		var n := steps.size()
		var seg := (size.x - 2.0 * (n - 1)) / n
		var pos := clampf(difficulty - 1.0, 0.0, float(n))
		for i in n:
			var c := steps[i]
			if i + 1 > pos:
				c.a = 0.3
			draw_rect(Rect2(i * (seg + 2.0), 4, seg, 5), c)
		var x := pos / n * size.x
		draw_rect(Rect2(clampf(x - 1.0, 0.0, size.x - 2.0), 0, 2, 13), Color.WHITE)


## An item in the strip: icon (or two letters) in the rarity colour, copy count in the corner.
class ItemIcon:
	extends Control

	var tex: Texture2D
	var mono := ""
	var color := Color.WHITE
	var count := 1

	func _init(def: ItemDef, n: int) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(34, 34)
		count = n
		if def:
			color = Content.rarity_color(def.rarity)
			tex = HudStyle.icon(def.mod_id, def.id)
			mono = HudStyle.monogram(Describe.label(def.name_key, def.id))
		else:
			color = Color.GRAY
			mono = "?"

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(color, 0.12))
		draw_rect(r.grow(-0.5), Color(color, 0.4), false, 1.0)
		var font := HudStyle.font(700)
		if tex:
			draw_texture_rect(tex, Rect2(size / 2 - Vector2(10, 10), Vector2(20, 20)), false, color)
		else:
			var tw := font.get_string_size(mono, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
			draw_string(font, Vector2((size.x - tw) / 2, size.y / 2 + 4), mono, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, color)
		if count > 1:
			var t := "×%d" % count
			var w := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
			var p := Vector2(size.x - w - 2, size.y - 2)
			draw_string(font, p + Vector2(0, 1), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0, 0, 0, 0.8))
			draw_string(font, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)


## An ability: square of glass with its icon, the key under it. Recharging darkens it from the
## top with the seconds left; when a charge comes back the square flashes.
class AbilitySlot:
	extends VBoxContainer

	const SIZE := 58.0

	var def: AbilityDef
	var _box: Control
	var _key: Label
	var _tex: Texture2D
	var _mono := ""
	var _charges := 0
	var _max_charges := 1
	var _cd := 0.0
	var _no_mana := false
	var _flash := 0.0

	func _init(p_def: AbilityDef, key_text: String) -> void:
		def = p_def
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		alignment = BoxContainer.ALIGNMENT_CENTER
		add_theme_constant_override("separation", 4)
		var glass := GlassPanel.make(GlassPanel.Fade.NONE, 1.0, Vector4.ZERO).no_line()
		glass.custom_minimum_size = Vector2(SIZE, SIZE)
		add_child(glass)
		_box = Control.new()
		_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_box.draw.connect(_draw_box)
		glass.add_child(_box)
		_key = HudStyle.caption(14, Color.WHITE, 700)
		_key.text = key_text.to_upper()
		_key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		add_child(_key)
		_tex = HudStyle.icon(def.mod_id, def.id)
		_mono = HudStyle.monogram(Describe.label(def.name_key, def.id))

	## state: [charges, seconds to the next charge, max charges].
	func update(state: Array, mana: float, delta: float) -> void:
		var was_empty := _charges == 0
		_charges = int(state[0])
		_cd = float(state[1])
		_max_charges = int(state[2])
		_no_mana = mana < def.mana_cost
		if was_empty and _charges > 0 and is_inside_tree():
			_flash = 1.0
		_flash = maxf(_flash - delta * 2.2, 0.0)
		_box.queue_redraw()

	func _draw_box() -> void:
		var r := Rect2(Vector2.ZERO, Vector2(SIZE, SIZE))
		var usable := _charges > 0 and not _no_mana
		var c := def.color
		var icon_color := Color(c.lightened(0.35), 1.0 if usable else 0.45)
		if _no_mana and _charges > 0:
			icon_color = Color(HudStyle.MANA_TEXT, 0.7)
		if usable:
			_box.draw_rect(r, Color(c, 0.14))
			_box.draw_rect(r.grow(-0.5), c, false, 1.0)
			_box.draw_rect(r.grow(1.5), Color(c, 0.3), false, 2.0)
		else:
			_box.draw_rect(r.grow(-0.5), Color(1, 1, 1, 0.28), false, 1.0)
		var font := HudStyle.font(700)
		if _tex:
			_box.draw_texture_rect(_tex, Rect2(r.get_center() - Vector2(14, 14), Vector2(28, 28)), false, icon_color)
		else:
			var tw := font.get_string_size(_mono, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
			_box.draw_string(font, Vector2((SIZE - tw) / 2, SIZE / 2 + 6), _mono, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, icon_color)
		# A weapon's swing-to-swing time would only flicker.
		if _charges < _max_charges and _cd > 0.0 and not def.attack:
			# Dark cover from the top: the part of the next charge still to come back.
			var left := clampf(_cd / maxf(def.cooldown, 0.01), 0.0, 1.0)
			_box.draw_rect(Rect2(0, 0, SIZE, SIZE * left), Color(0.01, 0.02, 0.06, 0.7))
			if _charges == 0:
				var t := "%.1f" % _cd
				var tw := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 21).x
				var p := Vector2((SIZE - tw) / 2, SIZE / 2 + 7)
				_box.draw_string(font, p + Vector2(0, 1), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 21, Color(0, 0, 0, 0.8))
				_box.draw_string(font, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, 21, Color.WHITE)
		if _max_charges > 1:
			var t := str(_charges)
			var tw := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
			_box.draw_string(font, Vector2(SIZE - tw - 3, SIZE - 3), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, c.lightened(0.4))
		if _flash > 0.0:
			var grow := (1.0 - _flash) * 8.0
			_box.draw_rect(r.grow(grow), Color(c.lightened(0.5), _flash), false, 2.0)
			_box.draw_rect(r, Color(c, 0.35 * _flash))


## A movement skill (AbilityDef.movement: the strafe), apart from the ability bar: its icon and key, and a
## bar per charge that lights up when the charge is ready and fills while it comes back.
class MovementGauge:
	extends Control

	const PIP := Vector2(30, 6)
	const GAP := 4.0
	const ICON := 22.0
	const HEIGHT := 40.0

	var def: AbilityDef
	var _key := ""
	var _tex: Texture2D
	var _mono := ""
	var _charges := 0
	var _max_charges := 1
	var _cd := 0.0
	var _no_mana := false
	var _flash := 0.0

	func _init(p_def: AbilityDef, key_text: String) -> void:
		def = p_def
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_key = key_text.to_upper()
		_tex = HudStyle.icon(def.mod_id, def.id)
		_mono = HudStyle.monogram(Describe.label(def.name_key, def.id))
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
		var pips := _max_charges * PIP.x + (_max_charges - 1) * GAP
		custom_minimum_size = Vector2(maxf(pips, 72.0), HEIGHT)

	func _draw() -> void:
		var c := def.color
		var usable := _charges > 0 and not _no_mana
		var lit := Color(HudStyle.MANA_TEXT, 0.8) if _no_mana else c.lightened(0.25)
		var font := HudStyle.font(700)
		# Top line: the icon and the key, centred.
		var key_w := font.get_string_size(_key, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		var x := (size.x - ICON - 6.0 - key_w) / 2.0
		var icon_color := Color(lit, 1.0 if usable else 0.45)
		if _tex:
			draw_texture_rect(_tex, Rect2(x, 0, ICON, ICON), false, icon_color)
		else:
			draw_string(font, Vector2(x, ICON - 5), _mono, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, icon_color)
		draw_string(font, Vector2(x + ICON + 6.0, ICON - 5), _key, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.85))
		# Bottom line: one bar per charge.
		var pips := _max_charges * PIP.x + (_max_charges - 1) * GAP
		var px := (size.x - pips) / 2.0
		var y := HEIGHT - PIP.y - 4.0
		for i in _max_charges:
			var r := Rect2(px + i * (PIP.x + GAP), y, PIP.x, PIP.y)
			draw_rect(r, HudStyle.TRACK)
			if i < _charges:
				draw_rect(r, lit)
				if _flash > 0.0:
					draw_rect(r.grow(1.0 + (1.0 - _flash) * 3.0), Color(c.lightened(0.5), _flash), false, 1.5)
			elif i == _charges and _cd > 0.0:
				var part := 1.0 - clampf(_cd / maxf(def.cooldown, 0.01), 0.0, 1.0)
				draw_rect(Rect2(r.position, Vector2(r.size.x * part, r.size.y)), Color(c, 0.5))


## Red glow at the screen edge, on the side a hit came from. Fades out.
class HitIndicator:
	extends Control

	const FADE := 0.9

	var _angle := 0.0
	var _alpha := 0.0
	static var _blob: GradientTexture2D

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
		if _blob == null:
			var g := Gradient.new()
			g.set_color(0, Color(1.0, 0.15, 0.25, 0.55))
			g.set_color(1, Color(1.0, 0.15, 0.25, 0.0))
			_blob = GradientTexture2D.new()
			_blob.gradient = g
			_blob.fill = GradientTexture2D.FILL_RADIAL
			_blob.fill_from = Vector2(0.5, 0.5)
			_blob.fill_to = Vector2(1.0, 0.5)
			_blob.width = 128
			_blob.height = 128
		var dir := Vector2(sin(_angle), -cos(_angle))
		# Where that direction leaves the screen, a little inside.
		var half := size / 2
		var k := minf(half.x / maxf(absf(dir.x), 0.001), half.y / maxf(absf(dir.y), 0.001))
		var p := half + dir * k
		var s := Vector2(520, 520) if absf(dir.x) * half.y > absf(dir.y) * half.x else Vector2(720, 380)
		draw_texture_rect(_blob, Rect2(p - s / 2, s), false, Color(1, 1, 1, _alpha))
