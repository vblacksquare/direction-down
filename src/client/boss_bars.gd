class_name BossBars
extends VBoxContainer
## The bosses' health at the top centre of the HUD (the part "boss_bar"): one bar for a lone boss; with more, up to
## three smaller ones and the rest two to a row (BossView.bars). More than fit are counted, not shown.

const GAP := 12
## The most compact bars, and on a canvas lower than SMALL.
const COMPACT_MOST := 8
const COMPACT_SMALL := 4
const SMALL := 560.0

## The first bar stays: a lone boss's, and what there is of this control before any fight.
var _first: BossBar
var _full: Array[BossBar] = []
var _compact: Array[BossBar] = []
var _rows: GridContainer
var _more: Label
var _width := BossBar.WIDTH
## The width this control was last given here: another one is a mod's, and stays.
var _given := BossBar.WIDTH


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(BossBar.WIDTH, 0)
	add_theme_constant_override("separation", 2)
	_first = BossBar.new()
	add_child(_first)
	_rows = GridContainer.new()
	_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rows.columns = 2
	_rows.add_theme_constant_override("h_separation", GAP)
	_rows.add_theme_constant_override("v_separation", 2)
	add_child(_rows)
	_more = HudStyle.caption(16, UiStyle.dim)
	_more.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_more.visible = false
	add_child(_more)
	visible = false


## The room there is, unless a mod has made this control as wide as it likes.
func set_width(width: float) -> void:
	if custom_minimum_size.x == _given:
		custom_minimum_size.x = width
		_given = width
	_width = custom_minimum_size.x


## `from`: where the player looks from; the nearest boss comes first.
func update(view: BossView, from: Vector3, enemies: EnemyView = null) -> void:
	var bars := view.bars(from)
	visible = not bars.is_empty()
	if not visible:
		return
	var full := bars.filter(func(b: Dictionary) -> bool: return b.full)
	var compact := bars.filter(func(b: Dictionary) -> bool: return not b.full)
	var most := COMPACT_SMALL if is_inside_tree() and get_viewport_rect().size.y < SMALL else COMPACT_MOST
	_more.visible = compact.size() > most
	_more.text = "+%d" % (compact.size() - most)
	compact = compact.slice(0, most)
	var alone := bars.size() == 1 and full.size() == 1
	_first.visible = alone
	if alone:
		_first.set_width(_width)
		_first.show_bar(full[0], enemies)
	_fill(_full, [] if alone else full, BossBar.Size.TIGHT, self, _width, enemies)
	_fill(_compact, compact, BossBar.Size.COMPACT, _rows, (_width - GAP) * 0.5, enemies)
	_rows.visible = not compact.is_empty()
	move_child(_rows, -2)
	move_child(_more, -1)
	# It grows again from the top centre with what is in it now; in a mod's place its container does that.
	if not get_parent() is Container:
		offset_left = 0.0
		offset_right = 0.0
		offset_bottom = offset_top


func _fill(pool: Array[BossBar], bars: Array, size_of: BossBar.Size, into: Control, width: float,
		enemies: EnemyView) -> void:
	while pool.size() < bars.size():
		var bar := BossBar.new(size_of)
		into.add_child(bar)
		pool.append(bar)
	for i in pool.size():
		if i < bars.size():
			pool[i].set_width(width)
			pool[i].show_bar(bars[i], enemies)
		else:
			pool[i].visible = false
