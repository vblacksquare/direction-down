class_name BossBar
extends VBoxContainer
## The boss's health at the top centre of the HUD, with its name and phase (BossView.state).

const WIDTH := 640.0

var _name: Label
var _phase: Label
var _bar: HudWidgets.ThinBar


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(WIDTH, 0)
	add_theme_constant_override("separation", 2)
	_name = HudStyle.caption(28)
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_name)
	_bar = HudWidgets.ThinBar.new(Ink.BLOOD, 14)
	_bar.custom_minimum_size = Vector2(WIDTH, 14)
	add_child(_bar)
	_phase = HudStyle.caption(18, HudStyle.DIM)
	_phase.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_phase)
	visible = false


func update(state: Dictionary) -> void:
	visible = state.stage == "fight"
	if not visible:
		return
	var def: EnemyDef = Content.enemies.get(state.def_id)
	if def == null:
		return
	_name.text = tr(def.name_key).to_upper()
	_bar.set_ratio(float(state.hp) / maxf(state.max_hp, 1.0))
	var text := tr("HUD_BOSS_PHASE") % [state.phase, state.phases]
	var phases: Array = def.boss.get("phases", [])
	if state.phase > 0 and state.phase <= phases.size() and (phases[state.phase - 1] as Dictionary).has("name_key"):
		text += " · " + tr(phases[state.phase - 1].name_key)
	_phase.text = text.to_upper()
