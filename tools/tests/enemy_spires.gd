extends "res://tools/tests/lib/enemy_ground.gd"
## Climbers on spires, towers and monoliths: from anywhere round or on one a lone climber gets to a player anywhere round
## or on it, over several seeds; none is left going up and down the same wall. One that gets nowhere tries another way.
##
## Usage: tools/tests/run_all.sh enemy_spires

## Where the pieces are put down, on the cleared ground.
const CENTRE := Vector3(0.0, 0.0, 23.0)
const PIECES := ["mega_spire_3x3_a", "mega_spire_5x5_b", "tower_alien_2x2_a", "tower_alien_3x3_a", "monolith_3x3_c",
	"tower_base_2x2_a"]
const SEEDS := 4
const TRIALS := 20
const SECONDS := 60.0  # a climb up a spire and back down is over two hundred metres of wall

var _pieces := {}
var _terrain := PackedFloat32Array()


func _run() -> void:
	# Whether they can get there, not how many of a pack choose to.
	_world.set_rule("enemy_climb_share", 1.0, "test")
	for piece in PlanetDef.pieces_of(null):
		_pieces[piece.id] = piece
	_over_a_corner()
	_no_headway()
	_round_a_spire()
	_up_the_last_of_a_face()
	for id: String in PIECES:
		_on(id)
	_finish("enemy_spires")


## A place with a spire's wall close by on every side.
func _walled_in(at: Vector3) -> bool:
	var level := _world.level
	for k in 8:
		var dir := Vector2.from_angle(k * TAU / 8.0)
		var open := true
		for n in range(1, 13):
			var p := Vector2(at.x, at.z) + dir * n * 0.5
			if level.height_at(p.x, p.y) > at.y + Dials.of("enemy_spire_over") and level.stacked_at(p.x, p.y):
				open = false
				break
		if open:
			return false
	return true


## The piece alone on the cleared ground, `turned` quarters.
func _place(id: String, turned: int) -> void:
	var level := _world.level
	_flatten()
	var piece: LevelPieceDef = _pieces[id]
	var solid := PieceSolid.of(piece, level._scene_of(piece))
	if solid:
		level._static_model(solid, Transform3D(Basis(Vector3.UP, turned * LevelPieceDef.QUARTER), CENTRE))
	else:
		for b: Array in piece.rotated_boxes(turned):
			level._rasterize(CENTRE + Vector3(b[0], b[1], b[2]), Vector3(b[3], b[4], b[5]))
	_world.enemies.level_changed()


## Whether a lone enemy of `def_id` from `start` gets to a player at `goal` within `seconds`.
func _gets(def_id: String, start: Vector3, goal: Vector3, seconds: float) -> bool:
	_clear()
	var e := _world.enemies
	var p := _player(goal)
	var i := e.spawn(def_id, start, {}, 1.0)
	e.attack_cd[i] = 1000.0
	for n in int(seconds / DT):
		p.hp = p.stats.max_health
		e.step(DT)
		var q := e.pos[i]
		if Vector2(q.x - goal.x, q.z - goal.z).length() < 1.6 and absf(q.y - goal.y) < 2.0:
			return true
	return false


## Down off the corner of a block, the way a player diagonally below it is: on the wall all the way, not off it.
func _over_a_corner() -> void:
	_flatten(func(x: float, z: float) -> float:
		return 4.0 if absf(x) < 3.0 and absf(z - 22.0) < 3.0 else 0.0)
	_world.enemies.level_changed()
	_clear()
	var e := _world.enemies
	var p := _player(Vector3(9.0, 0.0, 13.0))
	var i := e.spawn("spider", Vector3(2.25, 4.0, 19.75), {}, 1.0)
	e.attack_cd[i] = 1000.0
	var fastest := 0.0
	for n in int(4.0 / DT):
		p.hp = p.stats.max_health
		e.step(DT)
		# (A step off the top or onto the ground is one quick drop; a fall goes on getting faster.)
		if e.pos[i].y > 1.0 and e.pos[i].y < 3.0:
			fastest = maxf(fastest, -e.vel[i].y)
	_check("a spider climbs down a corner rather than falling off it (fastest down, m/s)", fastest < 5.0, true)


## The other way is tried by one that gets no closer: a spider kept off a player it is after by nothing it can see (its
## speed taken away) counts its tries, and takes them back once it moves.
func _no_headway() -> void:
	_flatten()
	_world.enemies.level_changed()
	_clear()
	var e := _world.enemies
	var p := _player(Vector3(0.0, 0.0, 30.0))
	var i := e.spawn("spider", Vector3(0.0, 0.0, 8.0), {}, 1.0)
	var speed := e.speed[i]
	e.speed[i] = 0.0
	# Its way of coming at them (circling and the like, which starts the count anew) is not what is looked at here, and
	# which one it picks goes by all that was drawn from the world's generator before it.
	e.tactics.on[i] = 0
	var seen := {}
	for n in int(8.0 / DT):
		p.hp = p.stats.max_health
		e.step(DT)
		seen[e._tries[i] if "_tries" in e else 0] = true
	_check("one that gets no closer tries the other way and sidelong", [seen.has(1), seen.has(2)], [true, true])
	e.speed[i] = speed
	for n in int(3.0 / DT):
		e.step(DT)
	_check("... and goes its own way again once it gets closer", e._tries[i] if "_tries" in e else -1, 0)


## What a piece stacks above its boxes (a spire) is climbed to a player on top of it, but walked round on the way to one
## on the ground beyond.
func _round_a_spire() -> void:
	for up: bool in [false, true]:
		_flatten()
		var level := _world.level
		# A block of boxes 8 m high with a spire to 40 m on it, between the spider and the player.
		var z := 16.25
		while z < 28.0:
			var x := -5.75
			while x < 6.0:
				var k := floori((z + level.outer_half) / Level.HCELL) * level._hsize + floori((x + level.outer_half) / Level.HCELL)
				level.heights[k] = 40.0
				level._in_boxes[k] = 8.0
				x += Level.HCELL
			z += Level.HCELL
		_world.enemies.level_changed()
		_clear()
		var e := _world.enemies
		var goal := Vector3(0.0, 40.0, 22.0) if up else Vector3(0.0, 0.0, 30.0)
		var p := _player(goal)
		var i := e.spawn("spider", Vector3(0.0, 0.0, 14.0), {}, 1.0)
		e.attack_cd[i] = 1000.0
		var highest := 0.0
		var got := false
		for n in int(20.0 / DT):
			p.hp = p.stats.max_health
			p.position = goal
			e.step(DT)
			highest = maxf(highest, e.pos[i].y)
			got = got or (Vector2(e.pos[i].x - goal.x, e.pos[i].z - goal.z).length() < 1.6 and absf(e.pos[i].y - goal.y) < 2.0)
		if up:
			_check("a spider goes up a spire after a player on top of it", got, true)
		else:
			# (It may start up the face before the path field is there.)
			_check("... and round one that only stands in the way (highest %.1f m)" % highest, [got, highest < 5.0], [true, true])
		level._in_boxes.clear()


## A step at a slant that only now and then reaches into the face does not leave it going up and down in one place.
func _up_the_last_of_a_face() -> void:
	_flatten(func(x: float, z: float) -> float: return 6.0 if absf(x) < 3.0 and z > 22.0 and z < 26.0 else 0.0)
	_world.enemies.level_changed()
	_clear()
	var e := _world.enemies
	var goal := Vector3(0.0, 6.0, 22.2)
	var p := _player(goal)
	var i := e.spawn("spider", Vector3(0.0, 0.0, 8.0), {}, 1.0)
	e.attack_cd[i] = 1000.0
	var reached := 0
	for start: float in [21.55, 21.65, 21.75, 21.85]:
		e.pos[i] = Vector3(0.0, 3.0, start)
		e.vel[i] = Vector3.ZERO
		for n in int(5.0 / DT):
			p.hp = p.stats.max_health
			p.position = goal
			e.step(DT)
			if absf(e.pos[i].y - goal.y) < e._reach_y(i) - 0.5:
				reached += 1
				break
	_check("a climber short of the top of a face gets on up it", reached, 4)


## Lone climbers from random places round and on the piece to players at random places round and on it.
func _on(id: String) -> void:
	var missed := []
	for seed_value in SEEDS:
		_place(id, seed_value)
		var rng := RandomNumberGenerator.new()
		rng.seed = 7919 * (seed_value + 1) + id.length()
		var level := _world.level
		var spots: Array[Vector3] = []
		var high: Array[Vector3] = []
		var z := AREA_Z0 + 1.25
		while z < AREA_Z1 - 1.0:
			var x := -AREA_X + 1.25
			while x < AREA_X - 1.0:
				var spot := Vector3(x, level.height_at(x, z), z)
				if _walled_in(spot):
					x += 0.5
					continue  # inside a spire: nobody gets there
				spots.append(spot)
				if spot.y > 1.0:
					high.append(spot)
				x += 0.5
			z += 0.5
		for t in TRIALS:
			var start := spots[rng.randi() % spots.size()]
			var goal := spots[rng.randi() % spots.size()]
			if t % 2 == 0 and not high.is_empty():
				goal = high[rng.randi() % high.size()]
			if not _gets("spider", start, goal, SECONDS):
				missed.append("turned %d: %s -> %s" % [seed_value, start, goal])
	_check("%s: spiders get from anywhere to anywhere (missed: %s)" % [id, missed.slice(0, 3)], missed.size(), 0)
