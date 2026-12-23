extends Node
## Measures how well enemies get to a player standing in an awkward place. Over several level seeds it puts a
## target behind a wall, on a platform, across the river and among ruins, spawns enemies where the director
## would, runs the enemy simulation and counts who got within attack range in time and who is stuck.
##
## Usage: HOME=$(mktemp -d) godot --headless --path . --script res://tools/tests/run.gd -- res://tools/measure_reach.gd
## Arguments: --seeds=1,2,3 --per-type=8 --seconds=30 --verbose (says where the stuck ones are)

const DT := 1.0 / 30.0
## A stuck enemy is one that never got into range and moved less than this in the last STUCK_WINDOW seconds.
const STUCK_MOVE := 1.5
const STUCK_WINDOW := 5.0
const TYPES: Array[String] = ["spider", "golem", "wisp"]
const SCENARIOS: Array[String] = ["wall", "platform", "river", "ruins"]

var _frames := 0


func _ready() -> void:
	Mods.load_all("server")


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 2:
		return
	var seeds: Array[int] = []
	for s in Net.arg("seeds", "1,2,3,4,5").split(",", false):
		seeds.append(int(s))
	var per_type := int(Net.arg("per-type", "8"))
	var seconds := float(Net.arg("seconds", "30"))
	var totals := {}  # "scenario/type" -> [spawned, reached, stuck]
	var started := Time.get_ticks_msec()
	for run_seed in seeds:
		var world := World.new()
		add_child(world)
		world.setup_server(run_seed)
		world.set_physics_process(false)
		world.invulnerable = true
		for scenario in SCENARIOS:
			_run(world, run_seed, scenario, per_type, seconds, totals)
		remove_child(world)
		world.queue_free()
	_report(totals)
	print("[reach] took %.1f s" % ((Time.get_ticks_msec() - started) / 1000.0))
	get_tree().quit(0)


func _run(world: World, run_seed: int, scenario: String, per_type: int, seconds: float, totals: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed * 100 + SCENARIOS.find(scenario)
	var at: Variant = target_spot(world.level, scenario, rng)
	if at == null:
		print("[reach] seed %d: no spot for '%s'" % [run_seed, scenario])
		return
	var player := world._create_player(1, "T1", false, at)
	player.position = at
	var enemies := world.enemies
	world.rng.seed = run_seed * 1000 + SCENARIOS.find(scenario)
	var list: Array[int] = []
	var kind: Array[String] = []
	for type in TYPES:
		for k in per_type:
			list.append(enemies.spawn(type, world.pick_enemy_spawn_point(), {}, 1.0))
			kind.append(type)
	var reached: Array[bool] = []
	var history: Array = []  # positions STUCK_WINDOW ago
	for i in list:
		reached.append(false)
		history.append(enemies.pos[i])
	var ticks := int(seconds / DT)
	var mark := ticks - int(STUCK_WINDOW / DT)
	for tick in ticks:
		enemies.step(DT)
		world.enemy_attacks.step(DT)
		world.projectiles.step(DT)
		player.hp = player.stats.max_health
		if tick == mark:
			for k in list.size():
				history[k] = enemies.pos[list[k]]
		for k in list.size():
			if not reached[k] and in_range(world, list[k], player.position):
				reached[k] = true
	for k in list.size():
		var key := "%s/%s" % [scenario, kind[k]]
		var row: Array = totals.get(key, [0, 0, 0])
		row[0] += 1
		if reached[k]:
			row[1] += 1
		elif enemies.pos[list[k]].distance_to(history[k]) < STUCK_MOVE:
			row[2] += 1
			if Net.has_arg("verbose"):
				var i := list[k]
				var p := enemies.pos[i]
				print("[reach] stuck %s seed %d %s at %s target %s dist %.1f follow %d way %s line %s" % [kind[k], run_seed, scenario, p,
					player.position, p.distance_to(player.position), enemies.follow[i], enemies.nav.direction(enemies.etype[i], p, 1),
					enemies._line_clear(enemies.center_of(i), player.position + Vector3(0.0, 1.1, 0.0))])
		totals[key] = row
		enemies.kill(list[k])
	world.projectiles.clear()
	player.free()
	world.players.erase(1)


## Close enough to attack: in melee reach, or for a ranged enemy in range with a clear line.
static func in_range(world: World, i: int, target: Vector3) -> bool:
	var enemies := world.enemies
	var def := enemies.defs[enemies.etype[i]]
	var p := enemies.pos[i]
	var flat := Vector2(target.x - p.x, target.z - p.z).length()
	if flat > def.attack_range:
		return false
	if def.projectile == "":
		return absf(target.y - p.y) < EnemyWorld.MELEE_REACH_Y
	return enemies._line_clear(enemies.center_of(i), target + Vector3(0.0, 1.1, 0.0))


## A place for the player that is awkward to get to, or null if the level has none.
static func target_spot(level: Level, scenario: String, rng: RandomNumberGenerator) -> Variant:
	var half := level.map_half - 45.0
	match scenario:
		"wall":
			# Right behind a tall wide prop, on the side away from nothing in particular.
			var walls: Array = level.layout.boxes.filter(func(b: Array) -> bool:
				var top: float = b[1] + b[4] * 0.5
				return absf(b[0]) < half and absf(b[2]) < half and maxf(b[3], b[5]) >= 6.0 \
					and top - level.layout.terrain_at(b[0], b[2]) >= 2.5)
			for attempt in 40:
				if walls.is_empty():
					break
				var b: Array = walls[rng.randi() % walls.size()]
				var along_x: bool = b[3] >= b[5]
				var side := 1.0 if rng.randf() < 0.5 else -1.0
				var x: float = b[0] + (0.0 if along_x else side * (b[3] * 0.5 + 1.0))
				var z: float = b[2] + (side * (b[5] * 0.5 + 1.0) if along_x else 0.0)
				var y := level.height_at(x, z)
				if y - level.layout.terrain_at(x, z) < 0.3 and not level.is_water(x, z):
					return Vector3(x, y, z)
		"platform":
			var high := level.high_points().filter(func(p: Vector3) -> bool:
				return absf(p.x) < half and absf(p.z) < half \
					and p.y - level.layout.terrain_at(p.x, p.z) >= 1.5)
			if not high.is_empty():
				return high[rng.randi() % high.size()]
		"river":
			var river := level.layout.river_points
			for attempt in 60:
				if river.size() < 3:
					break
				var k := 1 + rng.randi() % (river.size() - 2)
				var c := river[k]
				if absf(c.x) > half or absf(c.y) > half:
					continue
				var dir := (river[k + 1] - river[k - 1]).normalized()
				var p := c + Vector2(-dir.y, dir.x) * (level.layout.river_half[k] + 2.0) * (1.0 if rng.randf() < 0.5 else -1.0)
				var y := level.height_at(p.x, p.y)
				if y - level.layout.terrain_at(p.x, p.y) < 0.3 and not level.is_water(p.x, p.y):
					return Vector3(p.x, y, p.y)
		"ruins":
			var sites := level.layout.placements.filter(func(pl: Dictionary) -> bool:
				return str(pl.get("id", "")).begins_with("ruins") and absf(pl.center.x) < half and absf(pl.center.z) < half)
			for attempt in 60:
				if sites.is_empty():
					break
				var c: Vector3 = sites[rng.randi() % sites.size()].center
				var x := c.x + rng.randf_range(-4.0, 4.0)
				var z := c.z + rng.randf_range(-4.0, 4.0)
				var y := level.height_at(x, z)
				if y - level.layout.terrain_at(x, z) < 0.3:
					return Vector3(x, y, z)
	return null


func _report(totals: Dictionary) -> void:
	var by_type := {}
	var all := [0, 0, 0]
	var keys := totals.keys()
	keys.sort()
	for key: String in keys:
		var row: Array = totals[key]
		print("[reach] %-16s spawned %3d  reached %3d  stuck %3d" % [key, row[0], row[1], row[2]])
		var type := key.get_slice("/", 1)
		var sum: Array = by_type.get(type, [0, 0, 0])
		for c in 3:
			sum[c] += row[c]
			all[c] += row[c]
		by_type[type] = sum
	for type: String in by_type:
		_line(type, by_type[type])
	_line("ground", [by_type.spider[0] + by_type.golem[0], by_type.spider[1] + by_type.golem[1],
		by_type.spider[2] + by_type.golem[2]])
	_line("all", all)


func _line(name: String, row: Array) -> void:
	print("[reach] total %-8s reached %d/%d (%.0f%%), stuck %d" % [name, row[1], row[0],
		100.0 * row[1] / maxi(row[0], 1), row[2]])
