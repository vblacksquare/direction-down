class_name LoadingScreen
extends CanvasLayer
## Covers the picture while a level is built: a plan of that very level puts itself together, piece by piece, from the
## spawn outwards. Level says how far the work is (planned, step_begun); the plan never runs ahead of it.
## It runs on real time: the match, and with it Engine.time_scale, stands still meanwhile.

## Above the HUD, under the in-game menu.
const LAYER := 9
const FADE := 0.4
## Seconds the plan takes to complete itself once the level is ready.
const CLOSING := 0.35
## The most one frame moves anything on: after a long frame the picture goes on from where it was, without a jump.
const MAX_STEP := 0.05

var caption: Label
var plan: MapPlan
var _back: Control
var _closing := -1.0
var _at := 0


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

	## [Rect2 in blocks, Mark, inside the map?, seconds since it came (-1: not yet), its turn], in the order they come.
	var pieces: Array[Array] = []
	var total := 61
	var ring := 10
	## How much of the plan is there, and how much of it the work now going on may bring (0..1).
	var shown := 0.0
	var goal := 0.0
	## Seconds the plan has been up, and the block the rings go out from (the middle until the spawn is known).
	var time := 0.0
	var heart := Vector2(-1.0, -1.0)

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_pieces(placements: Array[Dictionary], p_total: int, p_ring: int) -> void:
		total = p_total
		ring = p_ring
		pieces.clear()
		var spawn := Rect2()
		for pl in placements:
			var cells := Rect2(pl.cell, pl.size)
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
		queue_redraw()

	func advance(delta: float) -> void:
		shown = lerpf(shown, goal, 1.0 - exp(-delta / PACE))
		settle(delta)

	func settle(delta: float) -> void:
		time += delta
		var there := ceili(shown * pieces.size())
		for i in there:
			pieces[i][3] = maxf(pieces[i][3], 0.0) + delta
		queue_redraw()

	static func _mark_of(pl: Dictionary) -> Mark:
		if pl.kind == "target":
			return Mark.TARGET
		var def: LevelPieceDef = Content.level_pieces.get(pl.id)
		if def and def.has_water():
			return Mark.WATER
		if def and (def.is_structure() or def.is_mega()):
			return Mark.SLAB
		return Mark.DOT if pl.size == Vector2i.ONE else Mark.OUTLINE

	func _draw() -> void:
		var side := minf(size.x, size.y) * SHARE
		var origin := (size - Vector2.ONE * side) * 0.5 - Vector2(0.0, size.y * 0.04)
		_draw_frame(Rect2(origin, Vector2.ONE * side), side / total)
		_draw_ping(origin, side / total)
		for piece in pieces:
			if piece[3] < 0.0:
				break
			_draw_piece(piece, origin, side / total)

	## The corners of the playable map: there from the first frame on, before any piece is known.
	func _draw_frame(whole: Rect2, block: float) -> void:
		var map := whole.grow(-ring * block)
		var arm := map.size.x * 0.06
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
			var at := map.position + map.size * corner
			var inward := (Vector2(0.5, 0.5) - corner) * 2.0 * arm
			draw_line(at, at + Vector2(inward.x, 0.0), Color(UiStyle.bone, 0.7), 2.0)
			draw_line(at, at + Vector2(0.0, inward.y), Color(UiStyle.bone, 0.7), 2.0)

	## A faint ring that widens and fades, again and again: the one thing that moves however long a step takes.
	func _draw_ping(origin: Vector2, block: float) -> void:
		var age := fposmod(time / PING, 1.0)
		var at := heart if heart.x >= 0.0 else Vector2.ONE * total * 0.5
		var radius := (total - 2 * ring) * block * 0.55 * age
		draw_arc(origin + at * block, radius, 0.0, TAU, 72, Color(UiStyle.spirit, 0.35 * (1.0 - age) * minf(age * 6.0, 1.0)), 2.0)

	func _draw_piece(piece: Array, origin: Vector2, block: float) -> void:
		var age := clampf(piece[3] / SETTLE, 0.0, 1.0)
		var eased := 1.0 - pow(1.0 - age, 3.0)
		var cells: Rect2 = piece[0]
		var full := Rect2(origin + cells.position * block, cells.size * block).grow(-block * 0.14)
		var rect := Rect2(full.get_center() - full.size * eased * 0.5, full.size * eased)
		# It comes bright and calms down; the world beyond the border stays faint.
		var light := (1.0 + 1.5 * (1.0 - age)) * (1.0 if piece[2] else 0.35)
		match piece[1]:
			Mark.DOT:
				draw_rect(Rect2(rect.get_center() - Vector2.ONE, Vector2.ONE * 2.0), _bone(0.28 * light))
			Mark.OUTLINE:
				draw_rect(rect, _bone(0.06 * light))
				draw_rect(rect, _bone(0.4 * light), false, 1.0)
			Mark.SLAB:
				draw_rect(rect, _bone(0.85 * light))
			Mark.WATER:
				draw_rect(rect, _bone(0.4 * light), false, 1.0)
				var y := rect.position.y + block * 0.4
				while y < rect.end.y:
					draw_line(Vector2(rect.position.x, y), Vector2(rect.end.x, y), _bone(0.3 * light), 1.0)
					y += block * 0.4
			Mark.SPAWN:
				draw_rect(rect, Color(UiStyle.spirit, 0.9), false, 2.0)
				draw_circle(rect.get_center(), block * 0.45 * eased, UiStyle.spirit)
			Mark.TARGET:
				draw_rect(rect, Color(UiStyle.blood, 0.9), false, 2.0)
				draw_line(rect.position, rect.end, Color(UiStyle.blood, 0.9), 2.0)
				draw_line(Vector2(rect.end.x, rect.position.y), Vector2(rect.position.x, rect.end.y),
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
	caption = HudStyle.caption(38)
	caption.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	caption.offset_top = -110.0
	caption.offset_bottom = -50.0
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_back.add_child(caption)
	_at = Time.get_ticks_usec()


func _ready() -> void:
	caption.text = tr("LOADING_MAP").to_upper()


## Shows how this level is built. Call before Level.build.
func follow(level: Level) -> void:
	level.planned.connect(plan.set_pieces)
	level.step_begun.connect(func(share: float) -> void: plan.goal = share)


## The level is there: the plan completes itself, the picture fades in, and this goes.
func finish() -> void:
	if _closing < 0.0:
		_closing = 0.0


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
