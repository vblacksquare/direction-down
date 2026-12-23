class_name EliteTag
extends Label
## HUD: the name and modifier of the elite the player aims at, in the modifier's colour, unless
## the bar over it says so (EnemyBars).

## How far an elite can be named, metres.
const RANGE := 60.0

var _defs: Array[EliteDef] = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_theme_font_override("font", HudStyle.display())
	add_theme_font_size_override("font_size", 22)
	add_theme_color_override("font_outline_color", UiStyle.ink)
	add_theme_constant_override("outline_size", 8)
	set_anchors_preset(Control.PRESET_CENTER)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_top = -34.0
	offset_bottom = -34.0
	_defs = EliteDef.table()
	visible = false


func update(world: World, bars: EnemyBars) -> void:
	var p := world.view_player()
	var found := {}
	if p and not world.run_over and not world.paused and world.enemy_view:
		var origin := PlayerMotor.aim_origin(p.position, p.yaw, p.size_scale())
		found = world.enemy_view.elite_at(origin, world.fx_aim_end(p, RANGE))
	visible = not found.is_empty() and not bars.names(found.slot) and found.elite <= _defs.size() and found.type < world.enemy_view.types().size()
	if not visible:
		return
	var enemy: EnemyDef = world.enemy_view.types()[found.type]
	var elite := _defs[found.elite - 1]
	text = "%s · %s" % [Describe.label(enemy.name_key, enemy.id).to_upper(),
		Describe.label(elite.name_key, elite.id).to_upper()]
	add_theme_color_override("font_color", elite.color)
