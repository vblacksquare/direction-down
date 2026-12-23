class_name BossBar
extends VBoxContainer
## The boss's health at the top centre of the HUD, with its name, phase (BossView.state) and the
## harmful effects on it.

const WIDTH := 640.0
const SIGN := 24.0

var _name: Label
var _phase: Label
var _bar: HudWidgets.ThinBar
var _signs: Control
var _effects: Array = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(WIDTH, 0)
	add_theme_constant_override("separation", 2)
	_name = HudStyle.caption(28)
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_name)
	_bar = HudWidgets.ThinBar.new(UiStyle.blood, 14)
	_bar.custom_minimum_size = Vector2(WIDTH, 14)
	add_child(_bar)
	_phase = HudStyle.caption(18, UiStyle.dim)
	_phase.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_phase)
	_signs = Control.new()
	_signs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_signs.custom_minimum_size = Vector2(WIDTH, SIGN + 4.0)
	_signs.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_signs.draw.connect(func() -> void: EnemyBars.paint_effects(_signs, _signs.size * 0.5, _effects, SIGN, 1.0))
	_signs.visible = false
	add_child(_signs)
	visible = false


func update(state: Dictionary, view: EnemyView = null) -> void:
	visible = state.stage == "fight"
	if not visible:
		return
	var def: EnemyDef = Content.enemies.get(state.def_id)
	if def == null:
		return
	_name.text = tr(def.name_key).to_upper()
	_bar.set_ratio(float(state.hp) / maxf(state.max_hp, 1.0))
	# A boss of one phase has none to count.
	var text: PackedStringArray = [tr("HUD_BOSS_PHASE") % [state.phase, state.phases]] if state.phases > 1 else []
	var phases: Array = def.boss.get("phases", [])
	if state.phase > 0 and state.phase <= phases.size() and (phases[state.phase - 1] as Dictionary).has("name_key"):
		text.append(tr(phases[state.phase - 1].name_key))
	_phase.text = " · ".join(text).to_upper()
	_phase.visible = not text.is_empty()
	var effects := EnemyBars.effects_of(view, state.slot) if view else []
	if effects != _effects:
		_effects = effects
		_signs.visible = not effects.is_empty()
		_signs.queue_redraw()
