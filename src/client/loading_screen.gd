class_name LoadingScreen
extends CanvasLayer
## Covers the picture while a level is built: a plan of that very level puts itself together, piece by piece, from the
## spawn outwards, with a line under it that says what is being done and a short tip. Level says how far the work is
## (planned, step_begun); the plan never runs ahead of it.
## It runs on real time: the match, and with it Engine.time_scale, stands still meanwhile. It moves only when a frame
## is drawn, so a frame of it has to cost little: see the plan's bands.

## Above the HUD, under the in-game menu.
const LAYER := 9
const FADE := 0.4
## Seconds the plan takes to complete itself once the level is ready.
const CLOSING := 0.35
## The most one frame moves anything on: after a long frame the picture goes on from where it was, without a jump.
const MAX_STEP := 0.05
## The tips, one a loading in turn: translation keys LOADING_TIP_1 to this many.
const TIPS := 7
## Where it is kept which starts have been seen through: a line for every version of the game, engine, renderer and
## card that a loading has ended with. Not a setting: nobody chooses it.
const STARTS := "user://first_loadings.txt"

var caption: Label
var tip: Label
var plan: MapPlan
var _back: Control
var _closing := -1.0
var _at := 0
## What this screen itself wrote in the caption: one that a mod changed stays as the mod left it.
var _said := ""
## Which tip comes next, from a random one on.
static var _next_tip := -1
## Test switches: the file instead of STARTS, and the display server this is taken to run on.
static var starts_path := STARTS
static var display := ""
## Whether this loading is a first one, whose shaders are still to be made: said instead of the tip.
var _first := false


## The level seen from above, drawn with a few marks: an outline for a large piece, a dot for a small one, a slab for
## what the ancients built, waves for water.
class MapPlan:
	extends Control

	enum Mark { DOT, OUTLINE, SLAB, WATER, SPAWN, TARGET }

	## Seconds a piece takes to settle, and seconds in which the plan gets most of the way to `goal`.
	const SETTLE := 0.4
	const PACE := 0.9
	## The share of the screen's shorter side it takes.
	const SHARE := 0.62
	## How far out of turn a piece may come, as a share of the way from the spawn to the corner.
	const JITTER := 0.16
	## Without pieces (a mod's own generator) the plan is made of squares this many blocks on a side.
	const PLAIN := 3
	## Seconds between two rings that go out from the spawn: they move while the plan waits for the work.
	const PING := 1.6
	## Pieces drawn together. A group is drawn again only while one of its pieces is arriving: a level has a couple of
	## thousand, and drawing them all every frame took several milliseconds of it.
	const BAND := 48
	## Lights the pieces the ring passes over, on the graphics card: the plan lives while the work goes on.
	const RIPPLE := """
shader_type canvas_item;
uniform vec2 heart;
uniform float radius = 0.0;
uniform float width = 40.0;
uniform float strength = 0.0;
uniform vec3 glow : source_color;
varying vec2 at;
void vertex() {
	at = VERTEX;
}
void fragment() {
	float near = smoothstep(width, 0.0, abs(distance(at, heart) - radius)) * strength;
	COLOR.rgb = mix(COLOR.rgb, glow, near);
	COLOR.a = min(COLOR.a * (1.0 + 1.6 * near), 1.0);
}
"""

	## [Rect2 in blocks, Mark, inside the map?, seconds since it came (-1: not yet; counted until it has settled), its
	## turn], in the order they come.
	var pieces: Array[Array] = []
	var total := 61
	var ring := 10
	## How much of the plan is there, and how much of it the work now going on may bring (0..1).
	var shown := 0.0
	var goal := 0.0
	## Seconds the plan has been up, and the block the rings go out from (the middle until the spawn is known).
	var time := 0.0
	var heart := Vector2(-1.0, -1.0)
	## The ring, under the pieces, and the groups of pieces.
	var _ring: Control
	var _bands: Array[Control] = []
	## Every piece before this one has settled.
	var _settled := 0
	static var _shader: Shader
	var _material: ShaderMaterial

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		if _shader == null:
			_shader = Shader.new()
			_shader.code = RIPPLE
		_material = ShaderMaterial.new()
		_material.shader = _shader
		_material.set_shader_parameter("glow", UiStyle.spirit)
		_ring = _layer(_draw_ping)
		resized.connect(_redraw_all)

	## A canvas item over the whole plan, drawn by `draw` when asked to.
	func _layer(draw: Callable) -> Control:
		var item := Control.new()
		item.mouse_filter = Control.MOUSE_FILTER_IGNORE
		item.set_anchors_preset(Control.PRESET_FULL_RECT)
		item.draw.connect(draw.bind(item))
		add_child(item)
		return item

	func set_pieces(placements: Array[Dictionary], p_total: int, p_ring: int) -> void:
		total = p_total
		ring = p_ring
		pieces.clear()
		var spawn := Rect2()
		for pl in placements:
			var cells := Rect2(pl.cell, pl.size)
			if pl.get("overlay", false):  # paving and the like, laid over what is already there
				continue
			if pl.kind == "spawn":  # several blocks, one place
				spawn = spawn.merge(cells) if spawn.has_area() else cells
			else:
				pieces.append([cells, _mark_of(pl), false, -1.0, 0.0])
		if spawn.has_area():
			pieces.append([spawn, Mark.SPAWN, false, -1.0, 0.0])
			heart = spawn.get_center()
		if pieces.is_empty():
			for z in range(0, total, PLAIN):
				for x in range(0, total, PLAIN):
					var side := Vector2(mini(PLAIN, total - x), mini(PLAIN, total - z))
					pieces.append([Rect2(Vector2(x, z), side), Mark.OUTLINE, false, -1.0, 0.0])
		var middle := Vector2.ONE * total * 0.5
		var map := Rect2(Vector2.ONE * ring, Vector2.ONE * (total - 2 * ring))
		for i in pieces.size():
			var at: Vector2 = (pieces[i][0] as Rect2).get_center()
			pieces[i][2] = map.has_point(at)
			pieces[i][4] = at.distance_to(middle) / middle.length() + JITTER * Ink.noise(total, i)
		pieces.sort_custom(func(a: Array, b: Array) -> bool: return a[4] < b[4])
		_settled = 0
		for band in _bands:
			band.free()
		_bands.clear()
		for from in range(0, pieces.size(), BAND):
			var band := _layer(_draw_band.bind(from))
			band.material = _material
			_bands.append(band)
		queue_redraw()

	func advance(delta: float) -> void:
		shown = lerpf(shown, goal, 1.0 - exp(-delta / PACE))
		settle(delta)

	func settle(delta: float) -> void:
		time += delta
		var there := mini(ceili(shown * pieces.size()), pieces.size())
		if there > _settled:
			for band in range(_settled / BAND, (there - 1) / BAND + 1):
				_bands[band].queue_redraw()
		for i in range(_settled, there):
			pieces[i][3] = maxf(pieces[i][3], 0.0) + delta
		while _settled < there and pieces[_settled][3] >= SETTLE:
			_settled += 1
		var age := fposmod(time / PING, 1.0)
		_material.set_shader_parameter("heart", _ring_at())
		_material.set_shader_parameter("radius", _ring_radius(age))
		_material.set_shader_parameter("width", _block() * 7.0)
		_material.set_shader_parameter("strength", 0.9 * (1.0 - age) * minf(age * 6.0, 1.0))
		_ring.queue_redraw()

	static func _mark_of(pl: Dictionary) -> Mark:
		if pl.kind == "target":
			return Mark.TARGET
		var def: LevelPieceDef = Content.level_pieces.get(pl.id)
		if def and def.has_water():
			return Mark.WATER
		if def and (def.is_structure() or def.is_mega()):
			return Mark.SLAB
		return Mark.DOT if pl.size == Vector2i.ONE else Mark.OUTLINE

	## Pixels of one block of the plan.
	func _block() -> float:
		return minf(size.x, size.y) * SHARE / total

	func _origin() -> Vector2:
		var side := minf(size.x, size.y) * SHARE
		return (size - Vector2.ONE * side) * 0.5 - Vector2(0.0, size.y * 0.04)

	func _ring_at() -> Vector2:
		return _origin() + (heart if heart.x >= 0.0 else Vector2.ONE * total * 0.5) * _block()

	func _ring_radius(age: float) -> float:
		return (total - 2 * ring) * _block() * 0.55 * age

	## The corners of the playable map: there from the first frame on, before any piece is known.
	func _draw() -> void:
		var block := _block()
		var map := Rect2(_origin(), Vector2.ONE * total * block).grow(-ring * block)
		var arm := map.size.x * 0.06
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
			var at := map.position + map.size * corner
			var inward := (Vector2(0.5, 0.5) - corner) * 2.0 * arm
			draw_line(at, at + Vector2(inward.x, 0.0), Color(UiStyle.bone, 0.7), 2.0)
			draw_line(at, at + Vector2(0.0, inward.y), Color(UiStyle.bone, 0.7), 2.0)

	## A faint ring that widens and fades, again and again: it moves however long a step takes.
	func _draw_ping(item: Control) -> void:
		var age := fposmod(time / PING, 1.0)
		item.draw_arc(_ring_at(), _ring_radius(age), 0.0, TAU, 72,
			Color(UiStyle.spirit, 0.35 * (1.0 - age) * minf(age * 6.0, 1.0)), 2.0)

	func _redraw_all() -> void:
		queue_redraw()
		for band in _bands:
			band.queue_redraw()

	func _draw_band(item: Control, from: int) -> void:
		var origin := _origin()
		var block := _block()
		for i in range(from, mini(from + BAND, pieces.size())):
			if pieces[i][3] >= 0.0:
				_draw_piece(item, pieces[i], origin, block)

	func _draw_piece(item: Control, piece: Array, origin: Vector2, block: float) -> void:
		var age := clampf(piece[3] / SETTLE, 0.0, 1.0)
		var eased := 1.0 - pow(1.0 - age, 3.0)
		var cells: Rect2 = piece[0]
		var full := Rect2(origin + cells.position * block, cells.size * block).grow(-block * 0.14)
		var rect := Rect2(full.get_center() - full.size * eased * 0.5, full.size * eased)
		# It comes bright and calms down; the world beyond the border stays faint.
		var light := (1.0 + 1.5 * (1.0 - age)) * (1.0 if piece[2] else 0.35)
		match piece[1]:
			Mark.DOT:
				item.draw_rect(Rect2(rect.get_center() - Vector2.ONE, Vector2.ONE * 2.0), _bone(0.28 * light))
			Mark.OUTLINE:
				item.draw_rect(rect, _bone(0.06 * light))
				item.draw_rect(rect, _bone(0.4 * light), false, 1.0)
			Mark.SLAB:
				item.draw_rect(rect, _bone(0.85 * light))
			Mark.WATER:
				item.draw_rect(rect, _bone(0.4 * light), false, 1.0)
				var y := rect.position.y + block * 0.4
				while y < rect.end.y:
					item.draw_line(Vector2(rect.position.x, y), Vector2(rect.end.x, y), _bone(0.3 * light), 1.0)
					y += block * 0.4
			Mark.SPAWN:
				item.draw_rect(rect, Color(UiStyle.spirit, 0.9), false, 2.0)
				item.draw_circle(rect.get_center(), block * 0.45 * eased, UiStyle.spirit)
			Mark.TARGET:
				item.draw_rect(rect, Color(UiStyle.blood, 0.9), false, 2.0)
				item.draw_line(rect.position, rect.end, Color(UiStyle.blood, 0.9), 2.0)
				item.draw_line(Vector2(rect.end.x, rect.position.y), Vector2(rect.position.x, rect.end.y),
					Color(UiStyle.blood, 0.9), 2.0)

	static func _bone(alpha: float) -> Color:
		return Color(UiStyle.bone, minf(alpha, 1.0))


func _init() -> void:
	name = "Loading"
	layer = LAYER
	_back = ColorRect.new()
	_back.color = UiStyle.ink
	_back.set_anchors_preset(Control.PRESET_FULL_RECT)
	_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_back)
	plan = MapPlan.new()
	plan.set_anchors_preset(Control.PRESET_FULL_RECT)
	_back.add_child(plan)
	caption = HudStyle.caption(26)
	_line(caption, -124.0, -90.0)
	var rule := InkRule.new()
	rule.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	rule.offset_left = -110.0
	rule.offset_right = 110.0
	rule.offset_top = -84.0
	rule.offset_bottom = -79.0
	_back.add_child(rule)
	tip = HudStyle.label(17, 400, Color(UiStyle.bone, 0.6))
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_line(tip, -68.0, -20.0)
	_at = Time.get_ticks_usec()


## A line across the screen, between these heights from its bottom.
func _line(label: Label, top: float, bottom: float) -> void:
	label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	label.offset_left = 40.0
	label.offset_right = -40.0
	label.offset_top = top
	label.offset_bottom = bottom
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_back.add_child(label)


func _ready() -> void:
	say("LOADING_MAP")
	_first = first_start()
	if _first:
		tip.text = tr("LOADING_FIRST")
		return
	if _next_tip < 0:
		_next_tip = randi() % TIPS
	tip.text = tr("LOADING_TIP_%d" % (_next_tip + 1))
	_next_tip = (_next_tip + 1) % TIPS


## True while no loading has been seen through by this version of the game with this renderer and card: the shader
## cache is empty then, and the loading long and uneven. Never without a screen (a server, a test run).
static func first_start() -> bool:
	var on := display if display != "" else DisplayServer.get_name()
	return on != "headless" and not FileAccess.get_file_as_string(starts_path).split("\n").has(_start_line())


static func _start_line() -> String:
	return "|".join(PackedStringArray([str(ProjectSettings.get_setting("application/config/version", "")),
		str(Engine.get_version_info().hash), RenderingServer.get_current_rendering_method(),
		RenderingServer.get_current_rendering_driver_name(), RenderingServer.get_video_adapter_name()]))


## Writes down that this start has been seen through; what is there of other versions and cards stays.
static func _remember_start() -> void:
	var lines := FileAccess.get_file_as_string(starts_path).split("\n", false)
	lines.append(_start_line())
	var file := FileAccess.open(starts_path, FileAccess.WRITE)
	if file == null:
		push_warning("[loading] cannot write %s: the next start will be called the first one again" % starts_path)
		return
	file.store_string("\n".join(lines) + "\n")


## The line under the plan: what is being done now (a translation key).
func say(key: String) -> void:
	if caption.text != _said:
		return
	_said = tr(key).to_upper()
	caption.text = _said


## What Level does while its plan may fill up to `share` (Level.build).
static func _doing(share: float) -> String:
	if share <= 0.5:
		return "LOADING_PLAN"
	if share <= 0.65:
		return "LOADING_STONE"
	if share <= 0.9:
		return "LOADING_LAND"
	return "LOADING_DRESS" if share < 1.0 else "LOADING_SKY"


## Shows how this level is built. Call before Level.build.
func follow(level: Level) -> void:
	level.planned.connect(plan.set_pieces)
	level.step_begun.connect(func(share: float) -> void:
		plan.goal = share
		say(_doing(share)))


## The level is there: the plan completes itself, the picture fades in, and this goes.
func finish() -> void:
	if _closing >= 0.0:
		return
	_closing = 0.0
	if _first:
		_remember_start()


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	advance(minf((now - _at) / 1e6, MAX_STEP))
	_at = now


## Moves everything on by `delta` real seconds.
func advance(delta: float) -> void:
	if _closing < 0.0:
		plan.advance(delta)
		return
	_closing += delta
	plan.shown = maxf(plan.shown, minf(_closing / CLOSING, 1.0))
	plan.settle(delta)
	_back.modulate.a = 1.0 - clampf((_closing - CLOSING) / FADE, 0.0, 1.0)
	if _closing >= CLOSING + FADE:
		queue_free()
