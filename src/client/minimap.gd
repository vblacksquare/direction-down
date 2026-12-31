class_name Minimap
extends Control
## The round map under the run time, after the minimap mods of Risk of Rain 2: a torn blot of ink without
## terrain, only marks on it. The local player is a white dot in the middle and the way he looks
## is up. Other players, closed chests and other map objects, dropped items, the boss point, the boss and enemies are marked. A few enemies are dots; where
## they crowd together the dots melt into one glowing zone (EnemyField). Players and the target are kept at
## the edge when they are further away than the map reaches.

## Diameter on screen (HUD pixels) and the distance from the middle to an edge
## (metres).
const SIDE := 190.0
const RANGE := 70.0
const SCALE := SIDE * 0.5 / RANGE
## The enemy layer is rebuilt this often; it still moves and turns with the player every frame.
const ENEMY_INTERVAL := 1.0 / 15.0
## In a horde, enemies to a square of EnemyCells from which it is counted as one point: too crowded for dots.
const DENSE := 12
const DOT_SIZE := 5.0

const MARK_EDGE := Color(0, 0, 0, 0.75)
## A chest's silhouette round its middle: the lid, then the body with a notch for the lock.
const CHEST_PARTS: Array[Rect2] = [
	Rect2(-6, -5, 12, 3.5), Rect2(-6, -0.5, 4.5, 5), Rect2(1.5, -0.5, 4.5, 5), Rect2(-1.5, 1.5, 3, 3),
]

var world: World
var _field := EnemyField.new()
## Enemies in reach, (x, z), as of the last rebuild.
var _points := PackedVector2Array()
## Where the allies are on the map, drawn apart from the enemies' dots.
var _allies := PackedVector2Array()
var _zones: ImageTexture
var _enemy_wait := 0.0
var _center := Vector2.ZERO
var _yaw := 0.0
var _dots: Control
var _icons: Control
## A "minimap.marks" handler can leave the enemies off the map.
var _show_enemies := true

static var _dot: ImageTexture
static var _blot_shape := PackedVector2Array()


## How crowded the enemies round a point are, on a grid that stays put in the world. Every enemy is shared
## out between the four nearest cells and the grid is blurred, so the crowding changes smoothly as enemies
## and the player move and nothing on the map flickers.
class EnemyField:
	## Cell side, metres, and cells on a side: covers the map's corners with room for the blur.
	const CELL := 5.0
	const SIDE := 46
	## The zone picture has this many pixels per cell, so that zones are round, not boxy.
	const SMOOTH := 3
	## Crowding is about the number of enemies within a 13 x 13 m square. Below ZONE_FROM an enemy is a dot,
	## above ZONE_FULL only the zone is left, in between they cross-fade.
	const ZONE_FROM := 4.0
	const ZONE_FULL := 10.0
	## The zone's opacity at ZONE_FULL and in a horde of ZONE_HORDE.
	const ZONE_ALPHA := 0.45
	const HORDE_ALPHA := 0.8
	const ZONE_HORDE := 30.0
	## Scale of one blur pass: two passes along an axis give a lone cell 1.5 times its value back.
	const PASS := 0.8164966

	## World position (x, z) of the centre of cell (0, 0).
	var origin := Vector2.ZERO
	var cells := PackedFloat32Array()
	var _blank: Image

	## weights: how many enemies each point stands for, one each without it.
	func build(points: PackedVector2Array, center: Vector2, weights := PackedFloat32Array()) -> void:
		origin = ((center / CELL).round() - Vector2.ONE * (SIDE / 2)) * CELL
		var raw := PackedFloat32Array()
		raw.resize(SIDE * SIDE)
		var weighted := not weights.is_empty()
		for n in points.size():
			var p := points[n]
			var w := weights[n] if weighted else 1.0
			var g := (p - origin) / CELL
			var i := floori(g.x)
			var j := floori(g.y)
			if i < 0 or j < 0 or i >= SIDE - 1 or j >= SIDE - 1:
				continue
			var fx := g.x - i
			var fy := g.y - j
			var k := j * SIDE + i
			raw[k] += (1.0 - fx) * (1.0 - fy) * w
			raw[k + 1] += fx * (1.0 - fy) * w
			raw[k + SIDE] += (1.0 - fx) * fy * w
			raw[k + SIDE + 1] += fx * fy * w
		# Twice along each axis: close to a round, bell-shaped spread.
		cells = _blur(_blur(_blur(_blur(raw, 1), 1), SIDE), SIDE)

	## Mixes in both neighbours along one axis; after the four passes an enemy alone in a cell still counts as
	## one there. The outermost cells stay empty, so zones end inside.
	static func _blur(a: PackedFloat32Array, step: int) -> PackedFloat32Array:
		var out := PackedFloat32Array()
		out.resize(a.size())
		for j in range(1, SIDE - 1):
			for i in range(1, SIDE - 1):
				var k := j * SIDE + i
				out[k] = (a[k] + 0.5 * (a[k - step] + a[k + step])) * PASS
		return out

	func crowding(p: Vector2) -> float:
		var g := (p - origin) / CELL
		var i := floori(g.x)
		var j := floori(g.y)
		if cells.is_empty() or i < 0 or j < 0 or i >= SIDE - 1 or j >= SIDE - 1:
			return 0.0
		var k := j * SIDE + i
		var fx := g.x - i
		return lerpf(lerpf(cells[k], cells[k + 1], fx), lerpf(cells[k + SIDE], cells[k + SIDE + 1], fx), g.y - j)

	static func dot_alpha(crowd: float) -> float:
		return 1.0 - smoothstep(ZONE_FROM, ZONE_FULL, crowd)

	static func zone_alpha(crowd: float) -> float:
		return smoothstep(ZONE_FROM, ZONE_FULL, crowd) * remap(clampf(crowd, ZONE_FULL, ZONE_HORDE),
			ZONE_FULL, ZONE_HORDE, ZONE_ALPHA, HORDE_ALPHA)

	## The zones as a picture, SMOOTH x SMOOTH pixels per cell.
	func image() -> Image:
		if _blank == null:
			# Red everywhere, see-through: only the opacity is written below.
			_blank = Image.create(SIDE, SIDE, false, Image.FORMAT_RGBA8)
			_blank.fill(Color(UiStyle.blood, 0.0))
		var data := _blank.get_data()
		for k in SIDE * SIDE:
			if cells[k] > ZONE_FROM:
				data[k * 4 + 3] = int(zone_alpha(cells[k]) * 255.0)
		var img := Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_RGBA8, data)
		img.resize(SIDE * SMOOTH, SIDE * SMOOTH, Image.INTERPOLATE_CUBIC)
		return img


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(SIDE, SIDE)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	# Drawn in world metres; its transform follows the player, so the dots need no redraw to move.
	_dots = Control.new()
	_dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dots.draw.connect(_draw_dots)
	add_child(_dots)
	_icons = Control.new()
	_icons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icons.draw.connect(_draw_icons)
	add_child(_icons)


func _process(delta: float) -> void:
	var p := world.local_player if world else null
	visible = p != null
	if not visible:
		return
	var view := world.view_player()
	_center = Vector2(view.position.x, view.position.z)
	_yaw = world.spectator.yaw if world.spectator and world.spectator.active() else p.yaw
	_enemy_wait -= delta
	if _enemy_wait <= 0.0:
		_enemy_wait = ENEMY_INTERVAL
		_update_enemies()
	var middle := size * 0.5
	var turn := Transform2D(_yaw, Vector2.ZERO)
	_dots.rotation = _yaw
	_dots.scale = Vector2.ONE * SCALE
	_dots.position = middle - turn * _center * SCALE
	_icons.position = middle
	queue_redraw()
	_icons.queue_redraw()


## Offset from the middle of the map, HUD pixels, of a world position seen from `center` looking along `yaw`.
static func to_map(at: Vector2, center: Vector2, yaw: float) -> Vector2:
	return (at - center).rotated(yaw) * SCALE


## `offset` brought back towards the middle until it is `margin` pixels inside the edge, if it lies further out.
static func at_edge(offset: Vector2, margin: float) -> Vector2:
	return offset.limit_length(SIDE * 0.5 - margin)


func _update_enemies() -> void:
	var points := PackedVector2Array()
	var weights := PackedFloat32Array()
	_allies.clear()
	var view := world.enemy_view
	if view:
		var reach := RANGE * sqrt(2.0) + EnemyField.CELL * 2.0
		var slots: Variant = view.cur
		if view.crowded():
			# A horde: a square packed beyond where dots are drawn counts as one point with its number.
			slots = []
			var squares: Dictionary = view.squares()
			for key: Vector2i in squares:
				var at := (Vector2(key) + Vector2(0.5, 0.5)) * EnemyCells.CELL
				if at.distance_squared_to(_center) >= reach * reach:
					continue
				var in_it: Dictionary = squares[key]
				if in_it.size() >= DENSE:
					points.append(at)
					weights.append(in_it.size())
				else:
					slots.append_array(in_it.keys())
		for slot: int in slots:
			var e: Array = view.cur[slot]
			var at := Vector2(e[2].x, e[2].z)
			if at.distance_squared_to(_center) < reach * reach:
				# Allies are not part of the crowd: they have marks of their own.
				if not view.sides.is_empty() and view.is_ally(slot):
					_allies.append(at)
				else:
					points.append(at)
					if not weights.is_empty():
						weights.append(1.0)
	# Once a square is counted as one, each point needs its number.
	if not weights.is_empty() and weights.size() < points.size():
		weights.resize(points.size())
	_field.build(points, _center, weights)
	var img := _field.image()
	if _zones == null:
		_zones = ImageTexture.create_from_image(img)
	else:
		_zones.update(img)
	_points = points
	_dots.queue_redraw()


func _draw() -> void:
	var middle := size * 0.5
	Ink.paint(get_canvas_item(), _blot(), middle, Color(UiStyle.ink, 0.86))
	if world:
		_draw_fog(middle)
	# Which way he looks.
	Ink.paint_slab(get_canvas_item(), Rect2(middle.x - 3.0, 0.0, 7.0, 9.0), UiStyle.bone, Vector2(2, 2), 1.0)
	if _zones == null or not _show_enemies:
		return
	# A little inside the blot, so that zones never reach over its torn edge.
	var ring := PackedVector2Array()
	var uv := PackedVector2Array()
	for i in 48:
		var offset := Vector2.from_angle(TAU * i / 48.0) * (SIDE * 0.5 - 4.0)
		ring.append(middle + offset)
		var at := _center + offset.rotated(-_yaw) / SCALE
		uv.append(((at - _field.origin) / EnemyField.CELL + Vector2(0.5, 0.5)) / EnemyField.SIDE)
	draw_colored_polygon(ring, Color.WHITE, uv, _zones)


## The torn circle of ink round (0, 0).
static func _blot() -> PackedVector2Array:
	if _blot_shape.is_empty():
		for i in 96:
			_blot_shape.append(Vector2.from_angle(TAU * i / 96.0) * (SIDE * 0.5 + 2.5 * Ink.noise(50, i)))
	return _blot_shape


func _draw_dots() -> void:
	var tex := _dot_texture()
	var s := Vector2.ONE * DOT_SIZE / SCALE
	var reach := (SIDE * 0.5 - DOT_SIZE) / SCALE
	for at in _points:
		if at.distance_squared_to(_center) > reach * reach:
			continue
		var alpha := EnemyField.dot_alpha(_field.crowding(at))
		if alpha > 0.02:
			_dots.draw_texture_rect(tex, Rect2(at - s * 0.5, s), false, Color(UiStyle.blood, alpha))
	# A hollow square each: not only the colour tells them from the enemies' dots.
	for at in _allies:
		if at.distance_squared_to(_center) <= reach * reach:
			_dots.draw_rect(Rect2(at - s * 0.4, s * 0.8), Color(Palette.PLAYER_NEON, 0.9), false, s.x * 0.18)


func _draw_icons() -> void:
	if world == null or world.local_player == null:
		return
	var pinged := false
	for m: Dictionary in _shown_marks():
		# The pings lie over everything but the players.
		if not pinged and m.get("kind", "") == "player":
			PingView.draw_on_minimap(_icons, world, _center, _yaw)
			pinged = true
		_draw_entry(m)
	if not pinged:
		PingView.draw_on_minimap(_icons, world, _center, _yaw)


## The marks to draw now, after "minimap.marks" had its say, which also says whether the enemies are on the map.
func _shown_marks() -> Array:
	var marks := _marks()
	_show_enemies = true
	if Hooks.has_handlers("minimap.marks"):
		var ctx := Hooks.emit("minimap.marks", {"world": world, "marks": marks, "enemies": true})
		marks = ctx.marks
		_show_enemies = bool(ctx.enemies)
	_dots.visible = _show_enemies
	return marks


## What the map shows besides the enemies and the pings, the undermost first: {"kind", "position" (world), "color",
## "inset" (pixels from the rim), "edge" (kept on the rim when further off, else left out), and what its kind draws}.
## "minimap.marks" handlers change this list; "icon" (a Texture2D) and "size" draw a picture instead.
func _marks() -> Array:
	var out: Array = []
	for o: Dictionary in world.objects.list.values():
		if o.used:
			continue
		var def := MapObjects.def_of(o)
		if def.mark == "":
			continue
		var chest := def.mark == "chest"
		out.append({"kind": "chest" if chest else "object", "position": o.pos,
			"color": UiStyle.bone if chest else def.glow, "size": 5.0 if def.mark == "altar" else 2.5, "inset": 10.0})
	for e: Dictionary in world.entities.list.values():
		var def := Entities.def_of(e)
		if def.mark != "":
			out.append({"kind": "entity", "position": e.position, "color": def.color, "entity": e.id, "size": 4.0,
				"inset": 10.0})
	if world.camp_view:
		for camp: Dictionary in world.camp_view.marks():
			out.append({"kind": "camp", "position": camp.pos, "color": camp.color, "mark": camp.mark,
				"cleared": camp.cleared, "inset": 9.0})
	for entry: Dictionary in world.pickups.list.values():
		var item: ItemDef = Content.items.get(entry.item)
		if item:
			out.append({"kind": "pickup", "position": entry.pos, "color": Content.rarity_color(item.rarity),
				"item": item.id, "rarity": item.rarity, "size": 3.5, "inset": 8.0})
	if world.level.target_rect.has_area() and BossFight.has_point():
		var target := world.level.target_rect.get_center()
		# Once the ship waits somewhere, that is what the mark is for.
		if world.evacuation_view and world.evacuation_view.state.stage in ["charge", "open", "leaving"]:
			var zone: Vector3 = world.evacuation_view.state.center
			target = Vector2(zone.x, zone.z)
		out.append({"kind": "target", "position": Vector3(target.x, 0.0, target.y), "color": _target_color(),
			"inset": 9.0, "edge": true})
	if world.boss_view:
		for boss: Vector3 in world.boss_view.boss_positions():
			out.append({"kind": "boss", "position": boss, "color": Palette.DANGER, "inset": 9.0, "edge": true})
	var view := world.view_player()
	for p: Player in world.players.values():
		# A player who joined late is nowhere on the map.
		if p != view and not p.waiting:
			out.append(TeamLook.on_map(world, p, {"kind": "player", "position": p.position, "alive": p.alive,
				"player": p.peer_id, "color": UiStyle.bone if p == world.local_player else UiStyle.spirit,
				"inset": 7.0, "edge": true}))
	# The local player, or the one it watches, is always in the middle, looking up.
	out.append({"kind": "player", "position": view.position, "alive": view.alive, "player": view.peer_id,
		"color": UiStyle.bone if view == world.local_player else UiStyle.spirit, "me": true})
	return out


func _draw_entry(m: Dictionary) -> void:
	var place: Vector3 = m.get("position", Vector3.ZERO)
	var at := Vector2.ZERO if m.get("me", false) else to_map(Vector2(place.x, place.z), _center, _yaw)
	var inset := float(m.get("inset", 8.0))
	if m.get("edge", false):
		at = at_edge(at, inset)
	elif at.length() >= SIDE * 0.5 - inset:
		return
	var icon := m.get("icon") as Texture2D
	if icon:
		var side := float(m.get("size", 12.0))
		_icons.draw_texture_rect(icon, Rect2(at - Vector2.ONE * side * 0.5, Vector2.ONE * side), false,
			m.get("color", Color.WHITE))
		return
	var color: Color = m.get("color", UiStyle.bone)
	match str(m.get("kind", "")):
		"chest":
			_draw_chest(at)
		"camp":
			_draw_camp(at, color, str(m.get("mark", "")), bool(m.get("cleared", false)))
		"pickup":
			if Access.marks():
				Access.draw_mark(_icons, at, 3.8, Content.rarity_mark(str(m.get("rarity", ""))), color)
			else:
				_draw_mark(at, color, float(m.get("size", 3.5)))
		"target":
			_draw_target(at, color)
		"boss":
			_draw_boss(at)
		"player":
			# Of a team: its mark, which says it without the colour; the player in the middle keeps the arrow.
			if m.has("team_mark") and not m.get("me", false):
				Access.draw_mark(_icons, at, 4.6, str(m.team_mark),
					color if bool(m.get("alive", true)) else Color(color, 0.4))
			else:
				_draw_player(at, color, bool(m.get("alive", true)))
		_:
			_draw_mark(at, color, float(m.get("size", 3.5)))


## A camp: a ring round a nest's three dots or an outpost's square; dim once cleared.
func _draw_camp(at: Vector2, color: Color, mark: String, cleared: bool) -> void:
	var c := Color(UiStyle.bone, 0.4) if cleared else color
	_icons.draw_circle(at, 8.5, Color(MARK_EDGE, MARK_EDGE.a * 0.6), true, -1.0, true)
	_icons.draw_arc(at, 8.0, 0.0, TAU, 24, c, 1.5, true)
	if mark == "outpost":
		_icons.draw_rect(Rect2(at - Vector2(3.0, 3.0), Vector2(6.0, 6.0)), c)
	else:
		for k in 3:
			_icons.draw_circle(at + Vector2.from_angle(TAU * k / 3.0 - PI * 0.5) * 3.2, 1.8, c, true, -1.0, true)


func _target_color() -> Color:
	if world.evacuation_view and world.evacuation_view.state.stage in ["open", "leaving"]:
		return Palette.PLAYER_NEON
	return Level.TARGET_COLOR if world.boss_view == null or world.boss_view.state.stage == "idle" else Palette.DANGER


## The void fog: all of the map outside the clear circle round the landing zone.
func _draw_fog(middle: Vector2) -> void:
	var front := world.evacuation_view.fog_radius() if world.evacuation_view else INF
	if front == INF:
		return
	var zone: Vector3 = world.evacuation_view.state.center
	for part in fog_shapes(to_map(Vector2(zone.x, zone.z), _center, _yaw), front * SCALE, SIDE * 0.5 - 4.0):
		draw_colored_polygon(Transform2D(0.0, middle) * part, Color(EvacuationView.FOG_COLOR, 0.42))


## A disc of radius `side` round (0, 0) without the circle of radius `clear` round `at`. It is cut in two through the
## circle's middle first, so that no piece has a hole.
static func fog_shapes(at: Vector2, clear: float, side: float) -> Array[PackedVector2Array]:
	var disc := PackedVector2Array()
	var circle := PackedVector2Array()
	for i in 48:
		disc.append(Vector2.from_angle(TAU * i / 48.0) * side)
		circle.append(at + Vector2.from_angle(TAU * i / 48.0) * clear)
	var out: Array[PackedVector2Array] = []
	var cut := clampf(at.x, -side, side)
	for half: Rect2 in [Rect2(-side * 2.0, -side * 2.0, side * 2.0 + cut, side * 4.0), Rect2(cut, -side * 2.0, side * 2.0, side * 4.0)]:
		var corners := PackedVector2Array([half.position, Vector2(half.end.x, half.position.y), half.end, Vector2(half.position.x, half.end.y)])
		for piece in Geometry2D.intersect_polygons(disc, corners):
			for rest in Geometry2D.clip_polygons(piece, circle):
				if not Geometry2D.is_polygon_clockwise(rest) and not Geometry2D.triangulate_polygon(rest).is_empty():
					out.append(rest)
	return out


## A dot; a cross where he lies dead.
func _draw_player(at: Vector2, color: Color, alive: bool) -> void:
	if not alive:
		for d: Vector2 in [Vector2(4, 4), Vector2(4, -4)]:
			_icons.draw_line(at - d, at + d, Color(0, 0, 0, 0.6), 4.0)
			_icons.draw_line(at - d, at + d, Color(color, 0.7), 2.0)
		return
	_icons.draw_circle(at, 5.5, MARK_EDGE, true, -1.0, true)
	_icons.draw_circle(at, 4.5, color, true, -1.0, true)


func _draw_chest(at: Vector2) -> void:
	for part in CHEST_PARTS:
		_icons.draw_rect(Rect2(at + part.position, part.size).grow(1.0), MARK_EDGE)
	for part in CHEST_PARTS:
		_icons.draw_rect(Rect2(at + part.position, part.size), UiStyle.bone)


## A small diamond.
func _draw_mark(at: Vector2, color: Color, half: float) -> void:
	for layer: Array in [[half + 1.5, MARK_EDGE], [half, color]]:
		var r: float = layer[0]
		_icons.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -r), at + Vector2(r, 0), at + Vector2(0, r),
			at + Vector2(-r, 0)]), layer[1])


func _draw_boss(at: Vector2) -> void:
	if Access.marks():
		# Not another dot: players are dots.
		Access.draw_mark(_icons, at, 7.0, "star", Palette.DANGER)
		return
	_icons.draw_circle(at, 7.5, MARK_EDGE, true, -1.0, true)
	_icons.draw_circle(at, 6.0, Palette.DANGER, true, -1.0, true)


func _draw_target(at: Vector2, color: Color) -> void:
	_icons.draw_arc(at, 5.0, 0.0, TAU, 20, Color(0, 0, 0, 0.6), 4.0, true)
	_icons.draw_arc(at, 5.0, 0.0, TAU, 20, color, 2.0, true)
	_icons.draw_circle(at, 1.5, color)


## A soft white dot, tinted when drawn: all dots go out in one batch.
static func _dot_texture() -> ImageTexture:
	if _dot == null:
		var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
		for y in 16:
			for x in 16:
				var d := Vector2(x - 7.5, y - 7.5).length()
				img.set_pixel(x, y, Color(1, 1, 1, clampf(7.5 - d, 0.0, 1.0)))
		_dot = ImageTexture.create_from_image(img)
	return _dot
