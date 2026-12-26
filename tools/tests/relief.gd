extends "res://tools/tests/lib/level_test.gd"
## The relief a run draws (LevelRelief, docs/level-blocks.md): about a fifth of the runs are flat and are the same
## levels as with the relief off; the others have raised land of one shape, the same bits with any number of threads,
## with the spawn at y = 0, the spawn and the boss's site level and the map walkable. A planet of its own has none,
## and a mod's own shape works. Exits with code 1 if a check fails.

const SHAPES: Array[String] = ["edge", "two_edges", "plateau", "hollow", "terrace", "mesas"]


func _ready() -> void:
	_load_pieces()
	_check_draw()
	_check_flat()
	_check_shapes()
	_check_own_shape()
	_check_rough()
	_check("a planet of its own keeps its own relief", bool(LevelGenerator.planet_rules(Content.planets.ashen_coast).relief), false)
	_check("... and the first planet has it", bool(LevelGenerator.planet_rules(null).relief), true)
	_finish("relief")


func _check_draw() -> void:
	var rules := LevelGenerator.complete_rules({})
	var flat := 0
	var seen := {}
	for s in 4000:
		var kind := LevelRelief.draw(s + 1, rules)
		seen[kind] = true
		flat += 1 if kind == LevelRelief.KIND_FLAT else 0
	_check("about a fifth of the runs are flat", absf(flat / 4000.0 - float(rules.relief_flat_chance)) < 0.03, true)
	_check("every shape is drawn", SHAPES.all(func(id: String) -> bool: return seen.has(id)), true)
	_check("no relief rules, no relief", LevelRelief.draw(1, LevelGenerator.complete_rules({"relief": false})), "")


func _check_flat() -> void:
	var a := LevelGenerator.generate(4, _pieces, {"relief_force": "flat"})
	var b := LevelGenerator.generate(4, _pieces, {"relief": false})
	_check("a flat run is the level without relief", a.terrain == b.terrain and a.water == b.water, true)


func _check_shapes() -> void:
	for n in SHAPES.size():
		var id := SHAPES[n]
		var s := n + 1
		var rules := {"relief_force": id}
		var l := LevelGenerator.generate(s, _pieces, rules)
		var tag := id + ": "
		_check(tag + "the same with one thread", l.terrain == LevelGenerator.generate(s, _pieces, rules, Callable(), false).terrain, true)
		_check(tag + "the kind is said", l.relief_kind, id)
		var full := LevelGenerator.complete_rules(rules)
		var share := float((full.highland_shapes[id] as Dictionary).get("share", full.highland_share))
		var high := 0
		var all := 0
		var half := l.map_half()
		for x in range(-int(half), int(half), 5):
			for z in range(-int(half), int(half), 5):
				all += 1
				high += 1 if l.relief.at(x, z) > l.relief.height * 0.5 else 0
		_check(tag + "about its share of the map is high (%.2f of %.2f)" % [float(high) / all, share],
			absf(float(high) / all - share) < 0.12, true)
		_check(tag + "the land has real height", l.highest - l.lowest > 14.0, true)
		_check(tag + "the spawn is level at 0", _range(l, l.spawn_rect), [0.0, 0.0])
		var site := _range(l, l.target_rect)
		_check(tag + "the boss's site is level", site[1] - site[0] < 0.01, true)
		var walked := _walk(l)
		var mid := l.target_rect.get_center()
		_check(tag + "the boss's site is reached on foot", walked.seen[_index(l, mid.x, mid.y)], 1)
		_check(tag + "... and nearly all of the map (%.3f)" % walked.share, walked.share > 0.98, true)


func _check_own_shape() -> void:
	var rules := {"relief_force": "ridge", "highland_shapes": {"ridge": {"weight": 1.0,
		"field": func(p: Vector2, _half: float, _seed: int) -> float: return -absf(p.x)}}}
	var l := LevelGenerator.generate(3, _pieces, rules)
	_check("a shape of a mod's own", [l.relief_kind, l.relief.at(0.0, 120.0) > l.relief.at(190.0, 120.0)], ["ridge", true])


## The modifier "rough_land": higher and more often, never flat, and still walked all over.
func _check_rough() -> void:
	var rough := LevelGenerator.roughen(LevelGenerator.planet_rules(null), ["rough_land"])
	_check("rough land: no run is flat", range(500).all(func(s: int) -> bool:
		return LevelRelief.draw(s + 1, rough) != LevelRelief.KIND_FLAT), true)
	_check("... and the rules of others stay", LevelGenerator.planet_rules(null).highland_height, 12.0)
	var coast := LevelGenerator.planet_rules(Content.planets.ashen_coast)
	_check("... and so does a planet of its own", LevelGenerator.roughen(coast.duplicate(true), ["rough_land"]) == coast, true)
	for n in SHAPES.size():
		rough.relief_force = SHAPES[n]
		var l := LevelGenerator.generate(n + 1, _pieces, rough)
		var usual := LevelGenerator.generate(n + 1, _pieces, {"relief_force": SHAPES[n]})
		var tag := "rough %s: " % SHAPES[n]
		var more := (l.highest - l.lowest) / (usual.highest - usual.lowest)
		_check(tag + "about 2.5 times the height (%.2f, %.0f m)" % [more, l.highest - l.lowest], more > 1.9 and more < 3.3, true)
		_check(tag + "the spawn is level at 0", _range(l, l.spawn_rect), [0.0, 0.0])
		var walked := _walk(l)
		var mid := l.target_rect.get_center()
		_check(tag + "the boss's site is reached on foot", walked.seen[_index(l, mid.x, mid.y)], 1)
		_check(tag + "... and nearly all of the map (%.3f)" % walked.share, walked.share > 0.95, true)


func _range(l: LevelGenerator.Layout, rect: Rect2) -> Array:
	var low := INF
	var high := -INF
	for x in range(int(rect.position.x) + 1, int(rect.end.x)):
		for z in range(int(rect.position.y) + 1, int(rect.end.y)):
			var y := l.terrain_at(x, z)
			low = minf(low, y)
			high = maxf(high, y)
	return [snappedf(low, 0.001), snappedf(high, 0.001)]


func _index(l: LevelGenerator.Layout, x: float, z: float) -> int:
	var half := int(l.map_half())
	return (int(z) + half) * half * 2 + int(x) + half


## Walks the terrain of the map from the spawn in 1 m steps of at most EnemyWorld.STEP_UP, up or down.
func _walk(l: LevelGenerator.Layout) -> Dictionary:
	var half := int(l.map_half())
	var side := half * 2
	var h := PackedFloat32Array()
	h.resize(side * side)
	for z in side:
		for x in side:
			h[z * side + x] = l.terrain_at(x - half + 0.5, z - half + 0.5)
	var seen := PackedByteArray()
	seen.resize(side * side)
	var queue := PackedInt32Array([_index(l, 0.0, 0.0)])
	seen[queue[0]] = 1
	var head := 0
	while head < queue.size():
		var k := queue[head]
		head += 1
		var x := k % side
		for n: int in [k - 1 if x > 0 else -1, k + 1 if x < side - 1 else -1, k - side, k + side]:
			if n >= 0 and n < seen.size() and seen[n] == 0 and absf(h[n] - h[k]) <= EnemyWorld.STEP_UP:
				seen[n] = 1
				queue.append(n)
	return {"seen": seen, "share": float(queue.size()) / seen.size()}
