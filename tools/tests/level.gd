extends "res://tools/tests/lib/level_test.gd"
## The block level in a real server-side World (docs/level-blocks.md): build time, the height map, collision
## and enemies crossing water. The generator is checked by level_seeds*.gd and level_pieces.gd.
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/level.gd

var _world: World
var _frames := 0
var _build_ms := 0


func _ready() -> void:
	_load_pieces()
	_world = World.new()
	add_child(_world)
	var t := Time.get_ticks_msec()
	# A seed with rivers (a run with relief may draw none).
	_world.setup_server(1)
	_build_ms = Time.get_ticks_msec() - t
	print("[test] level: server build took %d ms" % _build_ms)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	# LEVEL_BUILD_MAX_MS raises the limit on slow machines (shared CI runners).
	var limit := int(OS.get_environment("LEVEL_BUILD_MAX_MS")) if OS.has_environment("LEVEL_BUILD_MAX_MS") else 3000
	_check("the server builds the 410 m level in a couple of seconds at most", _build_ms < limit, true)
	_check("the map is 41 blocks across and the ring 10", [_world.level.layout.map_blocks, _world.level.layout.ring_blocks], [41, 10])
	_check_level_node()
	_check_collision()
	_check_enemies_and_water()
	_finish("level")


# --- The Level node and the world -------------------------------------------------------

func _check_level_node() -> void:
	var level := _world.level
	var layout := level.layout
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var worst := 0.0
	var on_box := 0
	for i in 400:
		# The middle of a height map cell: there the map holds the terrain's own height.
		var x := -level.outer_half + (rng.randi_range(2, level._hsize - 3) + 0.5) * Level.HCELL
		var z := -level.outer_half + (rng.randi_range(2, level._hsize - 3) + 0.5) * Level.HCELL
		var terrain := layout.terrain_at(x, z)
		var h := level.height_at(x, z)
		if h > terrain + 0.001:
			on_box += 1
			continue
		worst = maxf(worst, absf(h - terrain))
	_check("the height map follows the terrain (worst error, m)", worst, 0.0, 0.001)
	_check("... and holds the props on top of it", on_box > 0, true)
	_check("height_at is the wall outside the generated square", level.height_at(level.outer_half + 1.0, 0.0), level.outer_wall_height())
	_check("... on every side", level.height_at(0.0, -level.outer_half - 1.0), level.outer_wall_height())
	_check("the map is inside the world", level.map_half < level.outer_half, true)
	_check("distance_outside is 0 inside the map", level.distance_outside(Vector3(level.map_half - 1.0, 0.0, 0.0)), 0.0)
	_check("... and grows past the border", level.distance_outside(Vector3(level.map_half + 12.0, 0.0, 0.0)), 12.0, 0.001)
	_check("... diagonally too", level.distance_outside(Vector3(level.map_half + 3.0, 0.0, level.map_half + 4.0)), 5.0, 0.001)
	_check("the fog stops players a block short of the edge", level.map_half + level.fog_depth(), level.outer_half - Level.BLOCK, 0.001)
	_check("clamp_inside keeps spawns in the map", level.clamp_inside(Vector3(1000.0, 5.0, -1000.0)).x < level.map_half, true)
	_check("the target is exposed", level.target_rect.size, Vector2(30.0, 30.0))
	_check("the spawn is flat and clear", level.height_at(0.0, 0.0), 0.0)
	var chests_ok := true
	for i in 200:
		var c := level.chest_point(rng)
		if absf(c.x) > level.map_half or absf(c.z) > level.map_half or level.target_rect.has_point(Vector2(c.x, c.z)):
			chests_ok = false
	_check("chests stay inside the map and off the target", chests_ok, true)
	var dry_ok := true
	for i in 300:
		var c := level.chest_point(rng)
		dry_ok = dry_ok and not level.is_water(c.x, c.z, 0.0)
	_check("chests are never in the water", dry_ok, true)
	var level2 := Level.new()
	add_child(level2)
	level2.build(1, false)
	# The bodies of the structures are in the first one's.
	_world.objects._clear()
	_check("a second build of the same seed gives the same height map", level2.heights == level.heights, true)
	level2.queue_free()


## A ray down at random points meets the terrain where the generator says it is, and the wall holds.
func _check_collision() -> void:
	var level := _world.level
	var space := _world.get_world_3d().direct_space_state
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var worst := 0.0
	var misses := 0
	var tested := 0
	for i in 400:
		var x := rng.randf_range(-level.outer_half + 1.0, level.outer_half - 1.0)
		var z := rng.randf_range(-level.outer_half + 1.0, level.outer_half - 1.0)
		if _near_prop(level, x, z):
			# The middle of a height map cell: stone is seldom level, the map holds its height there.
			x = (floorf(x / Level.HCELL) + 0.5) * Level.HCELL
			z = (floorf(z / Level.HCELL) + 0.5) * Level.HCELL
		# Away from props from just above the ground: the arch of a megastructure may hang high over it.
		var from := 60.0 if _near_prop(level, x, z) else level.layout.terrain_at(x, z) + 3.0
		var query := PhysicsRayQueryParameters3D.create(Vector3(x, from, z), Vector3(x, -60.0, z), 1)
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			misses += 1
			continue
		# Away from props the ray meets the terrain exactly; on a prop it meets the prop's top, which the
		# height map holds.
		if _near_prop(level, x, z):
			var h := level.height_at(x, z)
			if h > level.layout.terrain_at(x, z) + 0.3:
				worst = maxf(worst, absf(hit.position.y - h) if absf(hit.position.y - h) < 0.3 else 0.0)
			continue
		tested += 1
		worst = maxf(worst, absf(hit.position.y - level.layout.terrain_at(x, z)))
	_check("enough rays tested the terrain", tested > 200, true)
	_check("every ray down meets the ground", misses, 0)
	_check("collision matches the height map (worst error, m)", worst, 0.0, 0.03)
	var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(
		Vector3(level.outer_half - 0.5, 20.0, 0.0), Vector3(level.outer_half + 5.0, 20.0, 0.0), 1))
	_check("the invisible wall is there", wall.is_empty(), false)
	_check("... at the edge of the generated square", wall.get("position", Vector3.ZERO).x, level.outer_half, 0.01)
	var projectile_out := ProjectileMotion.blocked(level, Vector3(level.outer_half + 1.0, 50.0, 0.0))
	_check("projectiles stop at the wall", projectile_out, true)
	_check("... but fly over the ring", ProjectileMotion.blocked(level, Vector3(level.map_half + 20.0, 50.0, 0.0)), false)


func _near_prop(level: Level, x: float, z: float) -> bool:
	for b: Array in level.layout.boxes:
		if absf(b[0] - x) < b[3] * 0.5 + 1.0 and absf(b[2] - z) < b[5] * 0.5 + 1.0:
			return true
	return false


# --- Enemies and water ---------------------------------------------------------------------

## Every kind of ground enemy on one bank, its target on the other: it wades through each river.
func _check_enemies_and_water() -> void:
	var level := _world.level
	var layout := level.layout
	if layout.rivers.is_empty():
		_check("the level has a river for the enemy test", false, true)
		return
	for r in layout.rivers.size():
		var river: Dictionary = layout.rivers[r]
		var k: int = river.points.size() / 2
		var pt: Vector2 = river.points[k]
		var dir: Vector2 = (river.points[k + 1] - pt).normalized()
		var nrm := Vector2(-dir.y, dir.x)
		var reach: float = river.half[k] + 6.0
		var a := pt - nrm * reach
		var b := pt + nrm * reach
		_check("river %d: the test banks are dry" % r, not level.is_water(a.x, a.y) and not level.is_water(b.x, b.y), true)
		var target := _player(3, Vector3.ZERO)
		for def: EnemyDef in _world.enemies.defs:
			# (The boss of another planet never comes to this one's rivers.)
			if def.fly_height > 0.0 or def.speed <= 0.0 or not (def.boss.get("planets", []) as Array).is_empty():
				continue
			# A ranged enemy stops short of its target, and so does one larger than its type: that stands further off.
			var c := b + nrm * (def.preferred_range + def.attack_range * maxf(def.size_scale() - 1.0, 0.0))
			target.teleport(Vector3(c.x, level.height_at(c.x, c.y) + 0.1, c.y))
			var i := _world.enemies.spawn(def.id, Vector3(a.x, level.height_at(a.x, a.y), a.y), {}, 1.0)
			var waded := false
			var crossed := false
			for f in 3000:
				# The match goes on with them: one that looks or waits first (salt_watcher, hollow_hanger) goes once it is over.
				_world.run_time += 1.0 / 60.0
				_world.enemies.step(1.0 / 60.0)
				_world.enemy_attacks.step(1.0 / 60.0)
				var p: Vector3 = _world.enemies.pos[i]
				var wet := level.is_water(p.x, p.z)
				waded = waded or wet
				if not wet and (Vector2(p.x, p.z) - pt).dot(nrm) > 0.0:
					crossed = true
					break
			_check("river %d: %s wades into the water" % [r, def.id], waded, true)
			_check("river %d: ... and comes out on the other bank" % r, crossed, true)
			_world.enemies.kill(i)
		_world.players.erase(3)
		target.queue_free()


func _player(peer: int, pos: Vector3) -> Player:
	var p := _world._create_player(peer, "T%d" % peer, false, pos)
	p.hp = p.stats.max_health
	p.mana = p.stats.max_mana
	return p
