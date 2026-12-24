class_name BossBar
extends VBoxContainer
## One bar of BossBars: a boss's health with its name, its phase and the harmful effects on it.
## FULL is a lone boss's; TIGHT stands beside others, its phase on the line of the name; COMPACT is a name and a
## thin bar.

enum Size { FULL, TIGHT, COMPACT }

const WIDTH := 640.0
const SIGN := 24.0
## Name's font and bar's height, per size.
const LOOKS := {Size.FULL: [34, 18], Size.TIGHT: [22, 11], Size.COMPACT: [17, 7]}

var size_of: Size
var _name: Label
var _phase: Label
var _bar: HudWidgets.ThinBar
var _signs: Control
var _effects: Array = []


func _init(p_size: Size = Size.FULL) -> void:
	size_of = p_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 2 if size_of == Size.FULL else 0)
	var look: Array = LOOKS[size_of]
	_name = HudStyle.caption(look[0])
	_name.add_theme_color_override("font_outline_color", UiStyle.ink)
	_name.add_theme_constant_override("outline_size", 8 if size_of == Size.FULL else 5)
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# A long name is cut, not let to push the bar off the screen.
	_name.clip_text = true
	_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(_name)
	_bar = Stroke.new(UiStyle.blood, look[1])
	add_child(_bar)
	_phase = HudStyle.caption(18, UiStyle.dim)
	_phase.add_theme_color_override("font_outline_color", UiStyle.ink)
	_phase.add_theme_constant_override("outline_size", 5)
	_phase.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_phase)
	_signs = Control.new()
	_signs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_signs.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_signs.draw.connect(func() -> void: EnemyBars.paint_effects(_signs, _signs.size * 0.5, _effects, SIGN, 1.0))
	_signs.visible = false
	add_child(_signs)
	set_width(WIDTH)


func set_width(width: float) -> void:
	if custom_minimum_size.x == width:
		return
	custom_minimum_size = Vector2(width, 0)
	_bar.custom_minimum_size = Vector2(width, LOOKS[size_of][1])
	_signs.custom_minimum_size = Vector2(width, SIGN + 4.0)


## `bar`: one of BossView.bars().
func show_bar(bar: Dictionary, view: EnemyView = null) -> void:
	visible = true
	var def: EnemyDef = Content.enemies.get(bar.def_id)
	if def == null:
		return
	var title := tr(str(bar.name_key) if str(bar.name_key) != "" else def.name_key)
	if int(bar.count) > 1:
		title = "%s ×%d" % [title, bar.count]
	_bar.set_ratio(float(bar.hp) / maxf(bar.max_hp, 1.0))
	# A boss of one phase has none to count; nor do those that share a bar.
	var text: PackedStringArray = []
	if int(bar.count) == 1 and size_of != Size.COMPACT:
		var phases: Array = def.boss.get("phases", [])
		if bar.phases > 1:
			text.append(tr("HUD_BOSS_PHASE") % [bar.phase, bar.phases])
		if bar.phase > 0 and bar.phase <= phases.size() and (phases[bar.phase - 1] as Dictionary).has("name_key"):
			text.append(tr(phases[bar.phase - 1].name_key))
	if size_of == Size.TIGHT and not text.is_empty():
		title += " · " + " · ".join(text)
		text.clear()
	_name.text = title.to_upper()
	_phase.text = " · ".join(text).to_upper()
	_phase.visible = not text.is_empty()
	var effects := EnemyBars.effects_of(view, bar.slot) if view and size_of != Size.COMPACT else []
	if effects != _effects:
		_effects = effects
		_signs.visible = not effects.is_empty()
		_signs.queue_redraw()


## A boss's health: what a blow takes lingers pale before it goes, and a bar that has just come draws itself out
## from the middle.
class Stroke:
	extends HudWidgets.ThinBar

	const TRAIL_DELAY := 0.4
	const TRAIL_SPEED := 0.45  # of the whole per second
	const APPEAR := 0.7
	var _trail := 0.0
	var _wait := 0.0
	## 0..1 of the way out from the middle.
	var _drawn := 1.0

	func _init(c: Color, height: int) -> void:
		super(c, height)
		set_process(false)

	func set_ratio(r: float) -> void:
		r = clampf(r, 0.0, 1.0)
		if r < ratio - 0.0005:
			_wait = TRAIL_DELAY
			_trail = maxf(_trail, ratio)
		_trail = maxf(_trail, r)
		if not is_equal_approx(r, ratio):
			ratio = r
			set_process(true)
			queue_redraw()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_VISIBILITY_CHANGED and is_visible_in_tree():
			_trail = ratio
			_drawn = 0.0 if Settings.values.menu_motion else 1.0
			set_process(true)
			queue_redraw()

	func _process(delta: float) -> void:
		_drawn = minf(_drawn + delta / APPEAR, 1.0)
		if _wait > 0.0:
			_wait -= delta
		else:
			_trail = move_toward(_trail, ratio, TRAIL_SPEED * delta)
		queue_redraw()
		if _drawn >= 1.0 and _trail <= ratio:
			set_process(false)

	func _draw() -> void:
		var wide := size.x * ease(_drawn, 0.35)
		if wide < 2.0:
			return
		var r := Rect2((size.x - wide) * 0.5, 0.0, wide, size.y)
		var item := get_canvas_item()
		Ink.paint_stroke(item, r.grow_individual(7.0, 3.0, 7.0, 3.0), Color(UiStyle.ink, 0.92), 0.0, 1.0, false, 3)
		Ink.paint_stroke(item, r, UiStyle.track, 0.0, 1.0, false, 1)
		Ink.paint_stroke(item, r, Color(UiStyle.bone, 0.75), ratio, _trail, false, 1)
		Ink.paint_stroke(item, r, color, 0.0, ratio, false, 1)

