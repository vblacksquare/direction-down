class_name LevelBuiltinPieces
## Procedural pieces built in code, obeying the same contract as the ones in blocks.json (docs/level-blocks.md).
## The base mod registers them when it finds no blocks.json, so the game always has a level; the generator
## uses `flat()` for the spawn area and the cannon target whatever the mods registered.

## Unit vectors every 30 degrees (the order of the tower's steps).
const STAIR_DIRS: Array[Vector2] = [
	Vector2(1.0, 0.0), Vector2(0.8660254, 0.5), Vector2(0.5, 0.8660254), Vector2(0.0, 1.0),
	Vector2(-0.5, 0.8660254), Vector2(-0.8660254, 0.5), Vector2(-1.0, 0.0), Vector2(-0.8660254, -0.5),
	Vector2(-0.5, -0.8660254), Vector2(0.0, -1.0), Vector2(0.5, -0.8660254), Vector2(0.8660254, -0.5)]

## Highest point of a hill, per metre of its half size (slopes stay under about 33 degrees).
const PEAK_PER_HALF := 0.4


## Every built-in piece, in a stable order.
static func all() -> Array[LevelPieceDef]:
	var out: Array[LevelPieceDef] = [
		flat(),
		hill("mound_1x1", Vector2i(1, 1), 0.8),
		_rocks(),
		hill("hill_2x2", Vector2i(2, 2), 0.6),
		hill("hill_3x3", Vector2i(3, 3), 0.3),
		pond("pond_2x2", Vector2i(2, 2), -0.4, 1.3),
		pond("pond_3x3", Vector2i(3, 3), -0.5, 1.4),
		tower(),
		mega_spire(),
	]
	return out


## The flat 1x1 piece, ground at y = 0.
static func flat() -> LevelPieceDef:
	return LevelPieceDef.new({"id": "flat", "size": [1, 1], "weight": 1.0,
		"heights": _grid(Vector2i(1, 1), func(_x: float, _z: float) -> float: return 0.0)}, "core")


## A smooth hill that fills its footprint: zero on the border with zero slope there, so it joins anything.
static func hill(id: String, size: Vector2i, weight: float) -> LevelPieceDef:
	var half := Vector2(size) * LevelPieceDef.BLOCK * 0.5
	var peak := PEAK_PER_HALF * minf(half.x, half.y)
	var shape := func(x: float, z: float) -> float:
		var u := 1.0 - (x / half.x) * (x / half.x)
		var v := 1.0 - (z / half.y) * (z / half.y)
		return peak * u * u * v * v
	return LevelPieceDef.new({"id": id, "size": [size.x, size.y], "weight": weight,
		"heights": _grid(size, shape)}, "core")


## A pond: a bowl `depth` metres deep with a still water surface at `level` (below 0). Wading depth at most
## depth + level.
static func pond(id: String, size: Vector2i, level: float, depth: float) -> LevelPieceDef:
	var half := Vector2(size) * LevelPieceDef.BLOCK * 0.5
	var shape := func(x: float, z: float) -> float:
		var u := 1.0 - (x / half.x) * (x / half.x)
		var v := 1.0 - (z / half.y) * (z / half.y)
		return -depth * u * u * v * v
	return LevelPieceDef.new({"id": id, "size": [size.x, size.y], "weight": 1.0, "tags": [LevelPieceDef.TAG_WATER],
		"water_level": level, "heights": _grid(size, shape)}, "core")


## A tower: a solid 4 x 4 core 6 m high with a stair of twelve 0.5 m steps spiralling up round it (each step a
## box, so it can be climbed).
static func tower() -> LevelPieceDef:
	var boxes: Array = [[0.0, 3.0, 0.0, 4.0, 6.0, 4.0]]
	for k in 12:
		# Angles of cos/sin in 30 degree steps, written out: the pieces must not depend on libm.
		var dir: Vector2 = STAIR_DIRS[k]
		var top := 0.5 * (k + 1)
		boxes.append([dir.x * 2.8, top * 0.5, dir.y * 2.8, 1.5, top, 1.5])
	return LevelPieceDef.new({"id": "tower_1x1", "size": [1, 1], "weight": 1.0, "tags": [LevelPieceDef.TAG_STRUCTURE],
		"heights": _grid(Vector2i(1, 1), func(_x: float, _z: float) -> float: return 0.0), "boxes": boxes}, "core")


## A megastructure: a stepped plinth (1 m steps to climb) and a spire rising 100 m, with four buttresses. Only
## the plinth is within reach; the rest is solid. Placeholder for the model pieces (tags structure, mega).
static func mega_spire() -> LevelPieceDef:
	var boxes: Array = [
		[0.0, 0.5, 0.0, 28.0, 1.0, 28.0], [0.0, 1.5, 0.0, 26.0, 1.0, 26.0], [0.0, 2.5, 0.0, 24.0, 1.0, 24.0],
		[0.0, 31.0, 0.0, 10.0, 56.0, 10.0], [0.0, 80.0, 0.0, 6.0, 42.0, 6.0], [0.0, 108.0, 0.0, 3.0, 14.0, 3.0],
		[7.0, 7.0, 7.0, 3.0, 8.0, 3.0], [-7.0, 7.0, 7.0, 3.0, 8.0, 3.0], [7.0, 7.0, -7.0, 3.0, 8.0, 3.0],
		[-7.0, 7.0, -7.0, 3.0, 8.0, 3.0]]
	return LevelPieceDef.new({"id": "mega_spire_3x3", "size": [3, 3], "weight": 1.0,
		"tags": [LevelPieceDef.TAG_STRUCTURE, LevelPieceDef.TAG_MEGA],
		"heights": _grid(Vector2i(3, 3), func(_x: float, _z: float) -> float: return 0.0), "boxes": boxes}, "core")


## Flat ground with two boulders (box props): covers the box collision and the enemies' height map.
static func _rocks() -> LevelPieceDef:
	return LevelPieceDef.new({"id": "rocks_1x1", "size": [1, 1], "weight": 0.4,
		"heights": _grid(Vector2i(1, 1), func(_x: float, _z: float) -> float: return 0.0),
		"boxes": [[1.5, 0.75, -1.0, 2.5, 1.5, 2.0], [-2.0, 0.4, 2.5, 3.0, 0.8, 1.5]]}, "core")


## Heights of a footprint from shape(x, z), x and z in metres from the centre.
static func _grid(size: Vector2i, shape: Callable) -> Array:
	var w := size.x * LevelPieceDef.STEPS + 1
	var d := size.y * LevelPieceDef.STEPS + 1
	var out: Array = []
	out.resize(w * d)
	for j in d:
		for i in w:
			var x := float(i) - size.x * 5.0
			var z := float(j) - size.y * 5.0
			out[j * w + i] = shape.call(x, z)
	return out
