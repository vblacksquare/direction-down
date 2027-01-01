class_name LevelRelief
extends RefCounted
## The raised land a run draws for itself (docs/level-blocks.md): one edge of the map, the centre, a mesa or two,
## joined to the low land by long uneven hillsides. Some runs draw none and stay as flat as ever (KIND_FLAT). Pure
## data and deterministic like the rest of the level: LevelNoise, + - * / and sqrt, and random numbers of its own,
## so what else the run draws does not change.
##
## A shape says, for every point, how far into the high land it lies (a "field", metres, any origin): the height
## of the raised part is then taken from the field so that exactly `highland_share` of the map is high. The border
## wanders with noise, and the hillside runs over a longer or shorter stretch from place to place: steep and rocky
## in some, gentle in others, with a ramp at least every `highland_ramp_spacing` metres of border.

## The kind of a run without raised land.
const KIND_FLAT := "flat"
## Metres between the samples of the grid the border and the slopes are worked out on (the block grid lies on it).
const CELL := 5.0
## Every how many cells the field is read to set the share and to compare shapes.
const PROBE := 3
## Shapes drawn before the one is taken that keeps the slope off the spawn and the boss's site best.
const CANDIDATES := 6
## Spread of a shape's draw: the tilt of a straight border, the offset of a centre (share of the map's half side).
const TILT := 0.35
const OFFSET := 0.15
## Wavelengths, metres: of the wander of the border, and of the change between steep and gentle stretches.
const WANDER_WAVE := 170.0
const RUN_WAVE := 105.0
## Pieces' own relief loses up to this share of itself as the hillside under it steepens from DAMP_FROM to DAMP_TO.
const DAMP := 0.8
const DAMP_FROM := 0.2
const DAMP_TO := 0.6
## A field of one of the built-in forms, or of a mod's own (see field()).
const FORMS: Array[String] = ["side", "sides", "diagonal", "centre", "rim", "spots"]

var kind := KIND_FLAT
## Height of the raised land over the low, metres.
var height := 0.0
## What the relief is at the spawn; Layout.macro_offset takes it away, so that the spawn lies at y = 0.
var base := 0.0
var _side := 0
var _half := 0.0
var _edge := PackedFloat32Array()
var _run := PackedFloat32Array()


## What this run draws under `rules`: "" when the rules have no relief (the level is as before), KIND_FLAT for a
## flat run, else the id of a shape in `highland_shapes`. `relief_force` overrides the draw: a kind, or "raised"
## for any shape.
static func draw(run_seed: int, rules: Dictionary) -> String:
	if not bool(rules.relief):
		return ""
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed ^ 0x52454C46
	var flat := rng.randf() < float(rules.relief_flat_chance)
	var shapes: Dictionary = rules.highland_shapes
	var ids: Array = shapes.keys()
	ids.sort()
	var force := str(rules.relief_force)
	if force == KIND_FLAT or (force != "" and shapes.has(force)):
		return force
	if force != "":
		flat = false
	var sum := 0.0
	for id: String in ids:
		sum += maxf(float(shapes[id].get("weight", 1.0)), 0.0)
	if flat or sum <= 0.0:
		return KIND_FLAT
	var roll := rng.randf() * sum
	for id: String in ids:
		roll -= maxf(float(shapes[id].get("weight", 1.0)), 0.0)
		if roll < 0.0:
			return id
	return ids[ids.size() - 1]


## The raised land of a run whose kind is a shape.
static func make(layout: LevelGenerator.Layout, rules: Dictionary, run_seed: int, p_kind: String,
		parallel: bool) -> LevelRelief:
	var out := LevelRelief.new()
	out.kind = p_kind
	out._build(layout, rules, run_seed, parallel)
	return out


## Height of the raised land at (x, z), metres: 0 on the low land, `height` on the high, a smooth run between.
func at(x: float, z: float) -> float:
	var gx := clampf((x + _half) / CELL, 0.0, _side - 1.001)
	var gz := clampf((z + _half) / CELL, 0.0, _side - 1.001)
	var i := int(gx)
	var j := int(gz)
	var fx := gx - i
	var fz := gz - j
	var k := j * _side + i
	var e0 := _edge[k] + (_edge[k + 1] - _edge[k]) * fx
	var e1 := _edge[k + _side] + (_edge[k + _side + 1] - _edge[k + _side]) * fx
	var r0 := _run[k] + (_run[k + 1] - _run[k]) * fx
	var r1 := _run[k + _side] + (_run[k + _side + 1] - _run[k + _side]) * fx
	var e := e0 + (e1 - e0) * fz
	var r := r0 + (r1 - r0) * fz
	var t := clampf(e / r + 0.5, 0.0, 1.0)
	return height * t * t * (3.0 - 2.0 * t)


## Adds the raised land (less `base`) to a row of the level's samples at `z`: x = i - outer half. As `at`, without
## a call for every sample. `own` is the same row of the pieces' own mounds and hollows: they are lowered where the
## hillside is steep, or the two slopes would add up to a wall.
func add_row(row: PackedFloat32Array, z: float, own: PackedFloat32Array) -> void:
	var gz := clampf((z + _half) / CELL, 0.0, _side - 1.001)
	var j := int(gz)
	var fz := gz - j
	var edge := PackedFloat32Array()
	var run := PackedFloat32Array()
	edge.resize(_side)
	run.resize(_side)
	for i in _side:
		var k := j * _side + i
		edge[i] = _edge[k] + (_edge[k + _side] - _edge[k]) * fz
		run[i] = _run[k] + (_run[k + _side] - _run[k]) * fz
	var last := _side - 1.001
	for n in row.size():
		var gx := minf(n / CELL, last)
		var i := int(gx)
		var fx := gx - i
		var r := run[i] + (run[i + 1] - run[i]) * fx
		var t := clampf((edge[i] + (edge[i + 1] - edge[i]) * fx) / r + 0.5, 0.0, 1.0)
		row[n] += height * t * t * (3.0 - 2.0 * t) - base
		if own[n] != 0.0:
			own[n] *= 1.0 - DAMP * LevelNoise.smooth(DAMP_FROM, DAMP_TO, height * 6.0 * t * (1.0 - t) / r)


func _build(layout: LevelGenerator.Layout, rules: Dictionary, run_seed: int, parallel: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed ^ 0x48494748
	var shape: Dictionary = rules.highland_shapes[kind]
	var share := clampf(float(shape.get("share", rules.highland_share)), 0.02, 0.98)
	var spread := float(rules.highland_height_spread)
	height = float(rules.highland_height) * float(shape.get("height", 1.0)) * rng.randf_range(1.0 - spread, 1.0 + spread)
	_half = layout.outer_half()
	_side = int(2.0 * _half / CELL) + 1
	var map_half := layout.map_half()

	# Where each point of the grid is read from: moved by noise, so that no border is a straight line or a circle.
	var wander := float(rules.highland_wander)
	var seed_x := rng.randi() & 0xFFFF
	var seed_z := rng.randi() & 0xFFFF
	var rows: Array = []
	rows.resize(_side)
	LevelTerrain.each(_side, func(j: int) -> void:
		var row := PackedVector2Array()
		row.resize(_side)
		var z := -_half + j * CELL
		for i in _side:
			var x := -_half + i * CELL
			row[i] = Vector2(x + (LevelNoise.fbm(x, z, WANDER_WAVE, 2, seed_x) - 0.5) * 2.0 * wander,
				z + (LevelNoise.fbm(x, z, WANDER_WAVE, 2, seed_z) - 0.5) * 2.0 * wander)
		rows[j] = row, parallel)

	# The points of the playable map that set the share.
	var probes := PackedVector2Array()
	for j in range(0, _side, PROBE):
		for i in range(0, _side, PROBE):
			if absf(-_half + i * CELL) <= map_half and absf(-_half + j * CELL) <= map_half:
				probes.append((rows[j] as PackedVector2Array)[i])

	# Where the slope must not run: round the spawn and the boss's site.
	var sites: Array[PackedVector2Array] = []
	for rect: Rect2 in [layout.spawn_rect, layout.target_rect]:
		var grown := rect.grow(12.0)
		var spots := PackedVector2Array()
		for v in 3:
			for u in 3:
				var at_site := grown.position + grown.size * Vector2(u * 0.5, v * 0.5)
				var i := clampi(roundi((at_site.x + _half) / CELL), 0, _side - 1)
				var j := clampi(roundi((at_site.y + _half) / CELL), 0, _side - 1)
				spots.append((rows[j] as PackedVector2Array)[i])
		sites.append(spots)

	var run_min := float(rules.highland_run_min)
	var run_max := maxf(float(rules.highland_run_max), run_min)
	var best := {}
	var best_level := 0.0
	var best_score := INF
	for c in CANDIDATES:
		var drawn := _draw_params(shape, rng, map_half)
		var values := PackedFloat32Array()
		values.resize(probes.size())
		for k in probes.size():
			values[k] = field(drawn, probes[k], map_half)
		values.sort()
		var level := values[clampi(int((1.0 - share) * values.size()), 0, values.size() - 1)]
		var score := 0.0
		for spots: PackedVector2Array in sites:
			var low := 1.0
			var high := 0.0
			for q in spots:
				var t := LevelNoise.smooth(-0.5, 0.5, (field(drawn, q, map_half) - level) / run_max)
				low = minf(low, t)
				high = maxf(high, t)
			score += high - low
		if score < best_score:
			best_score = score
			best = drawn
			best_level = level
		if score <= 0.1:
			break

	# How far into the high land, and how long the hillside is, per point.
	var seed_run := rng.randi() & 0xFFFF
	var edge_rows: Array = []
	var run_rows: Array = []
	edge_rows.resize(_side)
	run_rows.resize(_side)
	LevelTerrain.each(_side, func(j: int) -> void:
		var source: PackedVector2Array = rows[j]
		var e := PackedFloat32Array()
		var r := PackedFloat32Array()
		e.resize(_side)
		r.resize(_side)
		var z := -_half + j * CELL
		for i in _side:
			e[i] = field(best, source[i], map_half) - best_level
			var x := -_half + i * CELL
			r[i] = run_min + (run_max - run_min) * LevelNoise.smooth(0.38, 0.62, LevelNoise.fbm(x, z, RUN_WAVE, 2, seed_run))
		edge_rows[j] = e
		run_rows[j] = r, parallel)
	_edge.clear()
	_run.clear()
	for j in _side:
		_edge.append_array(edge_rows[j])
		_run.append_array(run_rows[j])
	_even_out()
	_ramps(rules, rng, map_half)


## Where the wander of the border squeezes the field (or a mod's field counts faster than metres), the hillside would
## be steeper than its run says: the run grows with the field's slope there, so the steepest is the steepest asked for.
func _even_out() -> void:
	for j in range(1, _side - 1):
		for i in range(1, _side - 1):
			var k := j * _side + i
			var dx := (_edge[k + 1] - _edge[k - 1]) / (2.0 * CELL)
			var dz := (_edge[k + _side] - _edge[k - _side]) / (2.0 * CELL)
			_run[k] *= clampf(sqrt(dx * dx + dz * dz), 1.0, 3.0)


## Gentle ways up: a long hillside at least every `highland_ramp_spacing` metres of the border.
func _ramps(rules: Dictionary, rng: RandomNumberGenerator, map_half: float) -> void:
	var spacing := maxf(float(rules.highland_ramp_spacing), CELL * 4.0)
	var reach := float(rules.highland_ramp_width) * 0.5
	var gentle := float(rules.highland_ramp_run)
	var border := PackedInt32Array()
	for j in _side:
		for i in _side:
			var k := j * _side + i
			if absf(_edge[k]) < CELL and absf(-_half + i * CELL) <= map_half + 30.0 and absf(-_half + j * CELL) <= map_half + 30.0:
				border.append(k)
	# In a random order, each one far enough from those taken before it.
	var taken: Array[Vector2] = []
	var left := border.size()
	while left > 0:
		var pick := rng.randi() % left
		var k := border[pick]
		left -= 1
		border[pick] = border[left]
		var p := Vector2(k % _side, k / _side) * CELL
		if taken.any(func(q: Vector2) -> bool: return q.distance_to(p) < spacing):
			continue
		taken.append(p)
	var cells := ceili(reach / CELL)
	for p in taken:
		var ci := roundi(p.x / CELL)
		var cj := roundi(p.y / CELL)
		for j in range(maxi(cj - cells, 0), mini(cj + cells + 1, _side)):
			for i in range(maxi(ci - cells, 0), mini(ci + cells + 1, _side)):
				var w := 1.0 - LevelNoise.smooth(reach * 0.5, reach, p.distance_to(Vector2(i, j) * CELL))
				var k := j * _side + i
				_run[k] = maxf(_run[k], _run[k] + (gentle - _run[k]) * w)


## One draw of a shape's chance parts: {"form", "way" (Vector2), "centres" (PackedVector2Array), "field"}.
static func _draw_params(shape: Dictionary, rng: RandomNumberGenerator, map_half: float) -> Dictionary:
	var form := str(shape.get("form", "side"))
	var quarter: Vector2 = [Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1)][rng.randi() % 4]
	if form == "diagonal":
		quarter = Vector2(1.0 if rng.randi() % 2 == 0 else -1.0, 1.0 if rng.randi() % 2 == 0 else -1.0)
	var tilt := rng.randf_range(-TILT, TILT) * (0.5 if form == "diagonal" else 1.0)
	var way := Vector2(quarter.x - quarter.y * tilt, quarter.y + quarter.x * tilt).normalized()
	var centres := PackedVector2Array()
	if form == "spots":
		var count := 1 + rng.randi() % maxi(int(shape.get("count", 2)), 1)
		var first := Vector2(quarter.x - quarter.y * tilt * 2.0, quarter.y + quarter.x * tilt * 2.0).normalized()
		for n in count:
			centres.append(first * (1.0 if n % 2 == 0 else -1.0) * rng.randf_range(0.4, 0.65) * map_half)
			first = Vector2(-first.y, first.x) if n % 2 == 1 else first
	else:
		centres.append(Vector2(rng.randf_range(-OFFSET, OFFSET), rng.randf_range(-OFFSET, OFFSET)) * map_half)
	return {"form": form, "way": way, "centres": centres, "field": shape.get("field", Callable()),
		"seed": rng.randi() & 0xFFFF}


## How far into the high land `p` (x, z in metres) lies under a drawn shape. A shape of a mod's own has a "field":
## func(p: Vector2, map_half: float, seed: int) -> float, pure and deterministic like the rest of the level.
static func field(drawn: Dictionary, p: Vector2, map_half: float) -> float:
	var own: Callable = drawn.field
	if own.is_valid():
		return own.call(p, map_half, drawn.seed)
	var way: Vector2 = drawn.way
	var centres: PackedVector2Array = drawn.centres
	var form: String = drawn.form
	if form == "side" or form == "diagonal":
		return p.dot(way)
	if form == "sides":
		return absf(p.dot(way))
	if form == "rim":
		return p.distance_to(centres[0])
	# "centre" and "spots": the nearer to a centre, the higher.
	var near := INF
	for c in centres:
		near = minf(near, p.distance_to(c))
	return -near
