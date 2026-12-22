class_name Minimap
extends Control
## The round map under the difficulty strip: the ground round the local player, turned so that the way he
## looks is up. Players, closed chests, the cannon target and enemies are on it. A few enemies are dots;
## where they crowd together the dots melt into one glowing zone (EnemyField). Players and the target are
## kept on the rim when they are further away than the map reaches.

## Diameter on screen (HUD pixels) and the distance from the centre to the rim (metres).
const DIAMETER := 200.0
const RANGE := 70.0
const SCALE := DIAMETER * 0.5 / RANGE
## The enemy layer is rebuilt this often; it still moves and turns with the player every frame.
const ENEMY_INTERVAL := 1.0 / 15.0
## Metres per pixel of the ground picture.
const GROUND_STEP := 2
## Points of the circle the ground and the zones are drawn on.
const CIRCLE_POINTS := 64
const DOT_SIZE := 5.0

const ENEMY := Color(1.0, 0.27, 0.2)
const BACK := Color(0.02, 0.03, 0.08, 0.72)
const RIM := Color(1, 1, 1, 0.35)
const LAND_LOW := Color(0.13, 0.17, 0.2)
const LAND_HIGH := Color(0.36, 0.42, 0.45)
const WATER := Color(0.12, 0.36, 0.6)
const BUILDING := Color(0.58, 0.61, 0.66)
const OUTSIDE := Color(0.05, 0.04, 0.07)
const GROUND_ALPHA := 0.85

var world: World
var _layout: LevelGenerator.Layout
var _ground: ImageTexture
var _ground_side := 0
var _field := EnemyField.new()
## Enemies in reach, (x, z), as of the last rebuild.
var _points := PackedVector2Array()
var _zones: ImageTexture
var _enemy_wait := 0.0
var _center := Vector2.ZERO
var _yaw := 0.0
var _dots: Control
var _icons: Control
var _circle := PackedVector2Array()

static var _dot: ImageTexture


## How crowded the enemies round a point are, on a grid that stays put in the world. Every enemy is shared
## out between the four nearest cells and the grid is blurred, so the crowding changes smoothly as enemies
## and the player move and nothing on the map flickers.
class EnemyField:
	## Cell side, metres, and cells on a side: covers the map's range with room for the blur.
	const CELL := 4.0
	const SIDE := 44
	## The zone picture has this many pixels per cell, so that zones are round, not boxy.
	const SMOOTH := 3
	## Crowding is about the number of enemies within a 10 x 10 m square. Below ZONE_FROM an enemy is a dot,
	## above ZONE_FULL only the zone is left, in between they cross-fade.
	const ZONE_FROM := 3.0
	const ZONE_FULL := 8.0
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

	func build(points: PackedVector2Array, center: Vector2) -> void:
		origin = ((center / CELL).round() - Vector2.ONE * (SIDE / 2)) * CELL
		var raw := PackedFloat32Array()
		raw.resize(SIDE * SIDE)
		for p in points:
			var g := (p - origin) / CELL
			var i := floori(g.x)
			var j := floori(g.y)
			if i < 0 or j < 0 or i >= SIDE - 1 or j >= SIDE - 1:
				continue
			var fx := g.x - i
			var fy := g.y - j
			var k := j * SIDE + i
			raw[k] += (1.0 - fx) * (1.0 - fy)
			raw[k + 1] += fx * (1.0 - fy)
			raw[k + SIDE] += (1.0 - fx) * fy
			raw[k + SIDE + 1] += fx * fy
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
			_blank.fill(Color(ENEMY, 0.0))
		var data := _blank.get_data()
		for k in SIDE * SIDE:
			if cells[k] > ZONE_FROM:
				data[k * 4 + 3] = int(zone_alpha(cells[k]) * 255.0)
		var img := Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_RGBA8, data)
		img.resize(SIDE * SMOOTH, SIDE * SMOOTH, Image.INTERPOLATE_CUBIC)
		return img


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(DIAMETER, DIAMETER)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	for i in CIRCLE_POINTS:
		_circle.append(Vector2.from_angle(TAU * i / CIRCLE_POINTS) * DIAMETER * 0.5)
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
	visible = p != null and world.level.layout != null
	if not visible:
		return
	if _layout != world.level.layout:
		_layout = world.level.layout
		var img := ground_image(world.level)
		_ground_side = img.get_width()
		_ground = ImageTexture.create_from_image(img)
	_center = Vector2(p.position.x, p.position.z)
	_yaw = p.yaw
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


## `offset` moved onto the rim (`margin` pixels inside it) if it lies further out.
static func on_rim(offset: Vector2, margin: float) -> Vector2:
	return offset.limit_length(DIAMETER * 0.5 - margin)


## The whole generated world from above, north (-z) up, a pixel per GROUND_STEP metres: the ground lighter the
## higher it is and shaded by its slope, water, buildings and rocks; dark past the border of the map.
static func ground_image(level: Level) -> Image:
	var layout := level.layout
	var n := layout.samples()
	var half := layout.outer_half()
	var side := (n - 1) / GROUND_STEP + 1
	var img := Image.create(side, side, false, Image.FORMAT_RGBA8)
	var t := layout.terrain
	for j in side:
		var gz := j * GROUND_STEP
		for i in side:
			var gx := i * GROUND_STEP
			var k := gz * n + gx
			var x := gx - half
			var z := gz - half
			var h := t[k]
			var c: Color
			if layout.water[k] > LevelGenerator.WATER_NONE and h < layout.water[k] - 0.03:
				c = WATER
			elif gx < n - 1 and gz < n - 1 and level.height_at(x, z) > h + 1.2:
				c = BUILDING
			else:
				c = LAND_LOW.lerp(LAND_HIGH, clampf(h / 16.0 + 0.5, 0.0, 1.0))
				# Lit from the top left.
				var slope := t[mini(gz + 1, n - 1) * n + gx] + t[gz * n + mini(gx + 1, n - 1)] - 2.0 * h
				c = c.lightened(clampf(slope * 0.25, 0.0, 0.3)) if slope > 0.0 else c.darkened(clampf(-slope * 0.25, 0.0, 0.4))
			if maxf(absf(x), absf(z)) > level.map_half:
				c = c.lerp(OUTSIDE, 0.8)
			img.set_pixel(i, j, Color(c, GROUND_ALPHA))
	return img


func _update_enemies() -> void:
	var points := PackedVector2Array()
	if world.enemy_view:
		var reach := RANGE + EnemyField.CELL * 2.0
		for e: Array in world.enemy_view.cur.values():
			var at := Vector2(e[2].x, e[2].z)
			if at.distance_squared_to(_center) < reach * reach:
				points.append(at)
	_field.build(points, _center)
	var img := _field.image()
	if _zones == null:
		_zones = ImageTexture.create_from_image(img)
	else:
		_zones.update(img)
	_points = points
	_dots.queue_redraw()


func _draw() -> void:
	var middle := size * 0.5
	var outline := PackedVector2Array()
	var ground_uv := PackedVector2Array()
	var zone_uv := PackedVector2Array()
	var half := _layout.outer_half() if _layout else 0.0
	for c in _circle:
		outline.append(middle + c)
		var at := _center + c.rotated(-_yaw) / SCALE
		ground_uv.append(((at + Vector2(half, half)) / GROUND_STEP + Vector2(0.5, 0.5)) / maxf(_ground_side, 1.0))
		zone_uv.append(((at - _field.origin) / EnemyField.CELL + Vector2(0.5, 0.5)) / EnemyField.SIDE)
	draw_colored_polygon(outline, BACK)
	if _ground:
		draw_colored_polygon(outline, Color.WHITE, ground_uv, _ground)
	if _zones:
		draw_colored_polygon(outline, Color.WHITE, zone_uv, _zones)


func _draw_dots() -> void:
	var tex := _dot_texture()
	var s := Vector2.ONE * DOT_SIZE / SCALE
	var reach := RANGE - DOT_SIZE * 0.5 / SCALE
	for at in _points:
		if at.distance_squared_to(_center) > reach * reach:
			continue
		var alpha := EnemyField.dot_alpha(_field.crowding(at))
		if alpha > 0.02:
			_dots.draw_texture_rect(tex, Rect2(at - s * 0.5, s), false, Color(ENEMY, alpha))


func _draw_icons() -> void:
	if world == null or world.local_player == null:
		return
	var r := DIAMETER * 0.5
	_icons.draw_arc(Vector2.ZERO, r, 0.0, TAU, CIRCLE_POINTS, RIM, 1.5, true)
	for c: Dictionary in world.chests.values():
		if c.opened:
			continue
		var at := to_map(Vector2(c.pos.x, c.pos.z), _center, _yaw)
		if at.length() < r - 5.0:
			_draw_chest(at)
	if world.level.target_rect.has_area():
		_draw_target(on_rim(to_map(world.level.target_rect.get_center(), _center, _yaw), 9.0))
	for p: Player in world.players.values():
		if p != world.local_player:
			var at := on_rim(to_map(Vector2(p.position.x, p.position.z), _center, _yaw), 7.0)
			_draw_player(at, _yaw - p.yaw, Palette.PLAYER_NEON, p.alive)
	# The local player is always in the middle, looking up.
	_draw_player(Vector2.ZERO, 0.0, Color.WHITE, world.local_player.alive)


## An arrow the way the player looks; a cross where he lies dead.
func _draw_player(at: Vector2, angle: float, color: Color, alive: bool) -> void:
	if not alive:
		for d: Vector2 in [Vector2(4, 4), Vector2(4, -4)]:
			_icons.draw_line(at - d, at + d, Color(0, 0, 0, 0.6), 4.0)
			_icons.draw_line(at - d, at + d, Color(color, 0.7), 2.0)
		return
	var shape := PackedVector2Array([Vector2(0, -7), Vector2(5, 5), Vector2(0, 2.5), Vector2(-5, 5)])
	var points := Transform2D(angle, at) * shape
	_icons.draw_colored_polygon(points, color)
	points.append(points[0])
	_icons.draw_polyline(points, Color(0, 0, 0, 0.7), 1.0, true)


func _draw_chest(at: Vector2) -> void:
	_icons.draw_rect(Rect2(at - Vector2(4, 3), Vector2(8, 6)), Color(0, 0, 0, 0.7))
	_icons.draw_rect(Rect2(at - Vector2(3, 2), Vector2(6, 4)), HudStyle.GOLD)


func _draw_target(at: Vector2) -> void:
	_icons.draw_arc(at, 5.0, 0.0, TAU, 20, Color(0, 0, 0, 0.6), 4.0, true)
	_icons.draw_arc(at, 5.0, 0.0, TAU, 20, Level.TARGET_COLOR, 2.0, true)
	_icons.draw_circle(at, 1.5, Level.TARGET_COLOR)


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
