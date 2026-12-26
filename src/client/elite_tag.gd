class_name EliteTag
extends Label
## HUD: the name of the elite the player aims at, in the modifier's colour, unless
## the bar over it says so (EnemyBars).

## How far an elite can be named, metres.
const RANGE := 60.0

var _defs: Array[EliteDef] = []
var _named: EliteDef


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
		var origin := p.eye()
		found = world.enemy_view.elite_at(origin, world.fx_aim_end(p, RANGE))
	visible = not found.is_empty() and not bars.names(found.slot) and found.elite <= _defs.size() and found.type < world.enemy_view.types().size()
	if not visible:
		return
	var enemy: EnemyDef = world.enemy_view.types()[found.type]
	var elite := _defs[found.elite - 1]
	text = Describe.enemy_name(enemy, elite).to_upper()
	var color := Access.color(elite.color, elite.blind_colors)
	add_theme_color_override("font_color", color)
	if elite != _named:
		_named = elite
		queue_redraw()


func _draw() -> void:
	if _named == null or _named.mark == "" or not Access.marks():
		return
	var font_size := get_theme_font_size("font_size")
	var wide := get_theme_font("font").get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	Access.draw_mark(self, Vector2((size.x - wide) * 0.5 - 16.0, size.y * 0.5), 8.0, _named.mark,
		Access.color(_named.color, _named.blind_colors))
