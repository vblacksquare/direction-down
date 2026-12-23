class_name AmbiencePlaces
extends RefCounted
## What surrounds a listener on a level, each as 0..1: "open", "growth", "water", "ruins", "height", "underwater",
## "border", "sea" (AmbienceDef.PLACES). Read from the level's layout; a few samples a call, meant for a few calls a second.

## Water is looked for on rings this far out, metres; as loud as it gets within the first.
const WATER_RINGS: Array[float] = [4.0, 10.0, 18.0]
const WATER_REACH := 24.0
## A tower or ruin is fully there this close to its footprint and gone this far from it, metres.
const RUINS_NEAR := 4.0
const RUINS_FAR := 30.0
## The open sea (LevelGenerator.Layout.sea) is faintly heard everywhere and fully this close to its edge of the map,
## metres, fading to the faint from this far.
const SEA_FAINT := 0.3
const SEA_NEAR := 20.0
const SEA_FAR := 140.0
## Height over the ground round about (mean of a ring this wide) from which the wind picks up, and is at its full.
const HEIGHT_RING := 24.0
const HEIGHT_FROM := 3.0
const HEIGHT_FULL := 14.0
## The fog at the border is heard from this far inside it, metres.
const BORDER_REACH := 30.0
## Grass as thick as this is tall growth.
const GROWTH_RING := 7.0
const GROWTH_FROM := 0.35
const GROWTH_FULL := 0.75

var _level: Level
## Footprints of the structures, in metres.
var _ruins: Array[Rect2] = []


func _init(level: Level) -> void:
	_level = level
	var by_id := {}
	for piece: LevelPieceDef in Content.level_piece_list():
		by_id[piece.id] = piece
	for placed: Dictionary in level.layout.placements:
		var piece: LevelPieceDef = by_id.get(placed.id)
		if piece and piece.is_structure():
			var size: Vector2 = Vector2(placed.size) * LevelPieceDef.BLOCK
			var centre: Vector3 = placed.center
			_ruins.append(Rect2(Vector2(centre.x, centre.z) - size * 0.5, size))


## p: the listener; eye: where the camera is (for under water).
func around(p: Vector3, eye: Vector3) -> Dictionary:
	var layout := _level.layout
	var under := 0.0
	var surface := layout.water_at(eye.x, eye.z) if layout.is_water(eye.x, eye.z) else LevelGenerator.WATER_NONE
	# The tide's sea, where it has come over the ground.
	var tide := _level.tide
	if tide and tide.height > layout.terrain_at(eye.x, eye.z):
		surface = maxf(surface, tide.height)
	if surface > LevelGenerator.WATER_NONE:
		under = clampf((surface - eye.y) / 0.4, 0.0, 1.0)
	var water := _water(p)
	var ruins := _ruins_near(p)
	var growth := _growth(p)
	var height := smoothstep(HEIGHT_FROM, HEIGHT_FULL, p.y - _ground_round(p))
	var edge := _level.map_half - maxf(absf(p.x), absf(p.z))
	var border := smoothstep(BORDER_REACH, 4.0, edge)
	var open := clampf(1.0 - maxf(maxf(growth, ruins), water * 0.8), 0.0, 1.0)
	return {"open": open, "growth": growth, "water": water, "ruins": ruins, "height": height,
		"underwater": under, "border": border, "sea": _sea(p)}


func _water(p: Vector3) -> float:
	var layout := _level.layout
	if layout.is_water(p.x, p.z):
		return 1.0
	for ring in WATER_RINGS:
		for i in 8:
			var a := TAU * i / 8.0 + ring
			if layout.is_water(p.x + cos(a) * ring, p.z + sin(a) * ring):
				return clampf(1.0 - (ring - WATER_RINGS[0]) / (WATER_REACH - WATER_RINGS[0]), 0.0, 1.0)
	return 0.0


## The sea of a coast: the open one past the edge of the map, and the tide while it lies about the listener.
func _sea(p: Vector3) -> float:
	var layout := _level.layout
	var out := 0.0
	if layout.sea != Vector2.ZERO:
		var edge := _level.map_half - Vector2(p.x, p.z).dot(layout.sea)
		out = lerpf(SEA_FAINT, 1.0, smoothstep(SEA_FAR, SEA_NEAR, edge))
	var tide := _level.tide
	if tide == null:
		return out
	if tide.height > layout.terrain_at(p.x, p.z):
		return 1.0
	for ring in WATER_RINGS:
		for i in 8:
			var a := TAU * i / 8.0 + ring
			if tide.height > layout.terrain_at(p.x + cos(a) * ring, p.z + sin(a) * ring):
				return maxf(out, clampf(1.0 - (ring - WATER_RINGS[0]) / (WATER_REACH - WATER_RINGS[0]), 0.0, 1.0))
	return out


func _ruins_near(p: Vector3) -> float:
	var nearest := INF
	var at := Vector2(p.x, p.z)
	for rect in _ruins:
		var off := at - at.clamp(rect.position, rect.end)
		nearest = minf(nearest, off.length())
	return 1.0 - smoothstep(RUINS_NEAR, RUINS_FAR, nearest)


func _growth(p: Vector3) -> float:
	var sum := _level.grass_at(p.x, p.z)
	for i in 6:
		var a := TAU * i / 6.0
		sum += _level.grass_at(p.x + cos(a) * GROWTH_RING, p.z + sin(a) * GROWTH_RING)
	return smoothstep(GROWTH_FROM, GROWTH_FULL, sum / 7.0)


func _ground_round(p: Vector3) -> float:
	var layout := _level.layout
	var sum := 0.0
	for i in 8:
		var a := TAU * i / 8.0
		sum += layout.terrain_at(p.x + cos(a) * HEIGHT_RING, p.z + sin(a) * HEIGHT_RING)
	return sum / 8.0
