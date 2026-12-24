class_name GroundMarks
extends RefCounted
## Client: what slides over the ground presses the grass down there, so the trail it leaves shows on a meadow too.
## A map of the moments when each spot was last pressed, wrapped round every SPAN metres; the grass shader lies down
## where that was less than LIFE seconds ago and rises again by itself, so nothing has to be cleared.
## Also finds the ground under a point, for the things laid on it.

## Metres per pixel of the map, and pixels per side.
const CELL := 0.25
const SIZE := 256
const SPAN := CELL * SIZE
## Seconds the grass stays down.
const LIFE := 1.3
const NEVER := -1000.0
## The ground is looked for this far above and below the height expected, metres.
const SEARCH := 1.5

static var _image: Image
static var _texture: ImageTexture
static var _dirty := false

## The same for the grass that fire took: coarser and wider, and for much longer.
const BURN_CELL := 0.5
const BURN_SIZE := 384
const BURN_SPAN := BURN_CELL * BURN_SIZE
const BURN_LIFE := 50.0

static var _burnt: Image
static var _burnt_texture: ImageTexture
static var _burnt_dirty := false


## The clock of the map, seconds: grass pressed down stays down through a pause.
static func now() -> float:
	return MatchClock.now()


static func texture() -> ImageTexture:
	if _texture == null:
		_image = Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RF)
		_image.fill(Color(NEVER, 0.0, 0.0))
		_texture = ImageTexture.create_from_image(_image)
	return _texture


static func press(at: Vector3, radius: float) -> void:
	texture()
	var stamp := Color(now(), 0.0, 0.0)
	for z in range(floori((at.z - radius) / CELL), floori((at.z + radius) / CELL) + 1):
		for x in range(floori((at.x - radius) / CELL), floori((at.x + radius) / CELL) + 1):
			if Vector2((x + 0.5) * CELL - at.x, (z + 0.5) * CELL - at.z).length() <= radius:
				_image.set_pixel(posmod(x, SIZE), posmod(z, SIZE), stamp)
	_dirty = true


static func burnt_texture() -> ImageTexture:
	if _burnt_texture == null:
		_burnt = Image.create_empty(BURN_SIZE, BURN_SIZE, false, Image.FORMAT_RF)
		_burnt.fill(Color(NEVER, 0.0, 0.0))
		_burnt_texture = ImageTexture.create_from_image(_burnt)
	return _burnt_texture


## The grass within `radius` of `at` burns down to stubble. spread: seconds until the last of it does: the fire goes outward
## from the middle, fast at first.
static func burn(at: Vector3, radius: float, spread: float = 0.0) -> void:
	burnt_texture()
	var began := now()
	for z in range(floori((at.z - radius) / BURN_CELL), floori((at.z + radius) / BURN_CELL) + 1):
		for x in range(floori((at.x - radius) / BURN_CELL), floori((at.x + radius) / BURN_CELL) + 1):
			var far := Vector2((x + 0.5) * BURN_CELL - at.x, (z + 0.5) * BURN_CELL - at.z).length()
			if far <= maxf(radius, BURN_CELL * 0.71):
				var wait := spread * (1.0 - sqrt(maxf(1.0 - far / radius, 0.0))) if spread > 0.0 else 0.0
				_burnt.set_pixel(posmod(x, BURN_SIZE), posmod(z, BURN_SIZE), Color(began + wait, 0.0, 0.0))
	_burnt_dirty = true


## Another level: nothing has burnt there.
static func unburn() -> void:
	if _burnt:
		_burnt.fill(Color(NEVER, 0.0, 0.0))
		_burnt_dirty = true


## Seconds since the grass there burnt (for tests).
static func burnt_age_at(at: Vector3) -> float:
	burnt_texture()
	return now() - _burnt.get_pixel(posmod(floori(at.x / BURN_CELL), BURN_SIZE), posmod(floori(at.z / BURN_CELL), BURN_SIZE)).r


## Seconds since the spot was pressed (for tests).
static func age_at(at: Vector3) -> float:
	texture()
	return now() - _image.get_pixel(posmod(floori(at.x / CELL), SIZE), posmod(floori(at.z / CELL), SIZE)).r


## Every frame: hands what was pressed to the graphics card.
static func flush() -> void:
	if _dirty:
		_texture.update(_image)
		_dirty = false
	if _burnt_dirty:
		_burnt_texture.update(_burnt)
		_burnt_dirty = false


## `at` moved up or down onto the level under it; as it is where there is none near.
static func on_ground(node: Node3D, at: Vector3) -> Vector3:
	if not node.is_inside_tree():
		return at
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * SEARCH, at + Vector3.DOWN * SEARCH, 1)
	var hit := node.get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.position if hit else at
