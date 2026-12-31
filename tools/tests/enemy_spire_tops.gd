extends "res://tools/tests/lib/enemy_ground.gd"
## Nowhere to sit out a swarm: on levels as the generator lays them, a player on top of every spire, tower, monolith,
## stack and gate pillar is got at by a spider, alone and out of a crowd.
##
## Usage: tools/tests/run_all.sh enemy_spire_tops [-- --seeds=15,4 --kinds=monolith --all]
## --all lists every spot and how long it took. enemy_spire_kinds does the same for every kind of piece by itself.

## Planet "" is the first one. A third entry names the only pieces looked at on that level: on the Great Roots the top of
## most footprints is an arch of a great root of the planet's own, which enemies pass under, as they do under a span.
const LEVELS := [["", 15], ["", 4], ["", 27], ["ashen_coast", 15], ["ashen_coast", 9],
	["great_roots", 15, ["gr_scene_gate"]]]
## Pieces with parts that hang over open air: the top of an arch, a bridge between pylons, a rib, a beam, the splinter
## and horns over an alien tower's lookout, the slabs that stick out of a mega spire, the tip of a
## frozen one that leans out. An enemy walks under those and
## does not get onto them, on purpose: the grid it moves on has one height to a cell. Of these pieces, what is asked for
## is the highest spot on one of their boxes (the lookout of a tower, the ledges of a spire).
const SPANS := ["mega_", "bones_", "ac_mega", "fr_mega", "fr_spire", "ac_crane", "ac_gate", "nc_gate", "pipe_",
	"tower_alien", "wm_vista_gate", "wm_vista_tower", "wm_giant_tower", "gr_scene_gate", "th_gate"]
const CROWD := 100
## A spot this high over the ground beside it counts, metres.
const HIGH := 4.0

## Every piece with somewhere to stand high up counts, up to this many of a kind on a level.
var _of_a_kind := 1
## Of the level looked at now; empty: every piece.
var _only: Array = []
var _spots := 0
var _missed := {false: [], true: []}


func _run() -> void:
	var levels: Array = LEVELS
	if Net.has_arg("seeds"):
		levels = []
		for s in Net.arg("seeds").split(","):
			levels.append(["", int(s)])
	for entry: Array in levels:
		await _level(entry[0], entry[1])
		_only = entry[2] if entry.size() > 2 else []
		var before := _spots
		_try(entry[0], entry[1])
		if not _only.is_empty():
			_check("%s seed %d has somewhere high up to try on %s" % [entry[0], entry[1], _only], _spots > before, true)
	_check("levels have spires, towers and gates to sit on (spots)", _spots >= 20, true)
	_verdict("enemy_spire_tops")


## Every spot of the level as it stands, alone and in a crowd.
func _try(planet: String, seed_value: int) -> void:
	for spot: Dictionary in _find():
		_spots += 1
		for crowd: bool in [false, true]:
			var took := _reach(spot, CROWD if crowd else 1)
			if Net.has_arg("all") or took < 0.0:
				print("  %s seed %d %-22s %5.1f m up at %s (grid %.1f): %s %s" % [planet, seed_value, spot.id, spot.up,
					spot.at.snapped(Vector3.ONE * 0.1), _world.level.height_at(spot.at.x, spot.at.z), "crowd" if crowd else "alone",
					"never" if took < 0.0 else "%.0f s" % took])
			if took < 0.0:
				_missed[crowd].append("%s:%d:%s" % [planet, seed_value, spot.id])


func _verdict(name: String) -> void:
	_check("a lone spider gets to a player on any of them (not: %s)" % [_missed[false].slice(0, 6)], _missed[false].size(), 0)
	_check("... and so does one of a crowd of %d (not: %s)" % [CROWD, _missed[true].slice(0, 6)], _missed[true].size(), 0)
	_finish(name)


func _level(planet: String, seed_value: int) -> void:
	if _world.level.layout != null:
		_clear()
		_world.queue_free()
		await get_tree().process_frame
		_world = World.new()
		add_child(_world)
		_world.setup_server(seed_value)
		_world.set_physics_process(false)
	if planet != "":
		_world.stages.info = _world.stages.choose("next", {"planet": planet, "stage": 1})
		_world.stages.info.seed = seed_value
		_world.enter_level(_world.stages.info)
		_world.set_physics_process(false)
	# Whether they can get there, not how many of a pack choose to.
	_world.set_rule("enemy_climb_share", 1.0, "test")
	for n in 3:
		await get_tree().physics_frame


## The highest place a player can stand on each tall piece of the map: [{id, at, up}, ...].
func _find() -> Array:
	var level := _world.level
	var space := _world.get_world_3d().direct_space_state
	var out := []
	var kinds: Array = [] if not Net.has_arg("kinds") else Array(Net.arg("kinds").split(","))
	var of_a_kind := {}
	for placed: Dictionary in level.layout.placements:
		var id: String = placed.id
		if not Content.level_pieces.has(id) or int(of_a_kind.get(id, 0)) >= _of_a_kind \
				or (not kinds.is_empty() and not kinds.any(func(k: String) -> bool: return id.contains(k))) \
				or (not _only.is_empty() and not _only.has(id)):
			continue
		var middle: Vector3 = placed.center
		var half := Vector2(placed.size) * 5.0
		if absf(middle.x) > level.map_half - half.x or absf(middle.z) > level.map_half - half.y:
			continue
		var best := {}
		var spans := SPANS.any(func(k: String) -> bool: return id.begins_with(k))
		var boxes: Array = (Content.level_pieces[id] as LevelPieceDef).boxes
		var lift := float(placed.get("lift", 0.0))
		var from := 250.0  # looked down from the sky, or for those from just over their boxes
		if spans:
			from = 0.0
			for b: Array in boxes:
				from = maxf(from, b[1] + b[4] * 0.5)
			from += lift + 1.0
		var turn := Basis(Vector3.UP, -placed.rot * LevelPieceDef.QUARTER)
		var z := middle.z - half.y + 0.25
		while z < middle.z + half.y:
			var x := middle.x - half.x + 0.25
			while x < middle.x + half.x:
				var y := _floor(space, x, z, from)
				if y > best.get("y", -INF) and y - level.layout.terrain_at(x, z) > HIGH and _stands(space, x, y, z, from) \
						and (not spans or _on_a_box(boxes, turn * (Vector3(x, y - lift, z) - Vector3(middle.x, 0.0, middle.z)))
							and level.height_at(x, z) < y + 1.5):  # not one buried in what goes on up
					best = {"id": id, "y": y, "at": Vector3(x, y, z), "up": y - level.layout.terrain_at(x, z)}
				x += 0.5
			z += 0.5
		if not best.is_empty():
			of_a_kind[id] = int(of_a_kind.get(id, 0)) + 1
			out.append(best)
	return out


## Whether a place (from the piece's origin, unturned) is on the top of one of its boxes.
func _on_a_box(boxes: Array, at: Vector3) -> bool:
	return boxes.any(func(b: Array) -> bool:
		return absf(at.x - b[0]) <= b[3] * 0.5 and absf(at.z - b[2]) <= b[5] * 0.5 and absf(at.y - b[1] - b[4] * 0.5) < 1.0)


func _floor(space: PhysicsDirectSpaceState3D, x: float, z: float, from: float) -> float:
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, from, z), Vector3(x, -30.0, z), 1))
	return hit.position.y if not hit.is_empty() and hit.normal.y > 0.7 else -INF


## Room to stand: the ground holds up all round, a body's width out, and nothing is in the way of the head.
func _stands(space: PhysicsDirectSpaceState3D, x: float, y: float, z: float, from: float) -> bool:
	for off: Vector2 in [Vector2(0.35, 0), Vector2(-0.35, 0), Vector2(0, 0.35), Vector2(0, -0.35)]:
		if absf(_floor(space, x + off.x, z + off.y, from) - y) > 0.9:
			return false
	var low := Vector3(x, y + 0.05, z)
	var head := Vector3(x, y + 1.8, z)
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(low, head, 1)).is_empty() \
			and space.intersect_ray(PhysicsRayQueryParameters3D.create(head, low, 1)).is_empty()


## Seconds until one of `count` spiders from the ground round the spot can bite the player on it, -1 if none does.
func _reach(spot: Dictionary, count: int) -> float:
	_clear()
	var level := _world.level
	var e := _world.enemies
	var at: Vector3 = spot.at
	var p := _player(at)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(spot.at)
	var made := 0
	var near := 12.0 if count == 1 else 9.0
	var far := 22.0 if count == 1 else 34.0
	for attempt in count * 40:
		if made >= count:
			break
		var a := rng.randf() * TAU
		var d := rng.randf_range(near, far)
		var x := at.x + cos(a) * d
		var z := at.z + sin(a) * d
		var ground := level.layout.terrain_at(x, z)
		# On the ground itself, out of the water and off the props.
		if level.layout.is_water(x, z, 0.5) or level.height_at(x, z) > ground + 0.6:
			continue
		var i := e.spawn("spider", Vector3(x, level.height_at(x, z), z), {}, 1.0)
		e.attack_cd[i] = 1000.0
		made += 1
	if made == 0:
		return -1.0
	var limit := 60.0 + float(spot.up) / 2.0  # a niche high up a spire is a climb over its shaft and back
	var n := 0
	while n * DT < limit:
		p.hp = p.stats.max_health
		p.position = at
		e.step(DT)
		n += 1
		if n % 3 != 0:
			continue
		for i in e.size:
			if e.alive[i] == 1 and Vector2(e.pos[i].x - at.x, e.pos[i].z - at.z).length() <= e.attack_range_of(i) \
					and absf(e.pos[i].y - at.y) < e._reach_y(i):
				return n * DT
	return -1.0
