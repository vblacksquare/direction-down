extends "res://tools/tests/lib/enemy_ground.gd"
## Climbers after a player up high: on a wall (as the Walker hangs), in the air under a ceiling, under an overhang and on
## a perch, they get to it and bite, some of them; the rest wait below. One above a player drops onto it.
##
## Usage: tools/tests/run_all.sh enemy_hunting


func _run() -> void:
	_on_a_wall()
	_on_a_spire()
	_in_the_air()
	_under_an_overhang()
	_from_above()
	_just_below_a_ledge()
	_on_a_perch()
	_share_of_the_pack()
	_finish("enemy_hunting")


## A block x -3..3, z 22..26, of `height`.
func _block(height: float) -> void:
	_flatten(func(x: float, z: float) -> float:
		return height if absf(x) < 3.0 and z > 22.0 and z < 26.0 else 0.0)
	_world.enemies.level_changed()


## A pack of `n` spiders from z = 8, after a player hanging at `at` for `seconds`: [bites, the highest any got,
## how many are still on the ground at the end, how long until the first bite, pack].
func _chase(at: Vector3, n: int = 10, seconds: float = 12.0) -> Array:
	_clear()
	var e := _world.enemies
	var p := _player(at)
	var pack: Array[int] = []
	for k in n:
		pack.append(e.spawn("spider", Vector3(-6.75 + 1.5 * k, 0.0, 8.0), {}, 1.0))
	var bites := 0
	var first := -1.0
	var high := 0.0
	for step in int(seconds / DT):
		p.hp = p.stats.max_health
		e.step(DT)
		if p.hp < p.stats.max_health:
			bites += 1
			if first < 0.0:
				first = step * DT
		for i in pack:
			high = maxf(high, e.pos[i].y)
	var below := 0
	for i in pack:
		if e.pos[i].y < 1.0:
			below += 1
	return [bites, high, below, first, pack]


func _on_a_spire() -> void:
	_block(60.0)
	var got := _chase(Vector3(0.0, 40.0, 21.5), 10, 24.0)
	_check("a player hanging high up a spire gets bitten too (bites in 24 s: %d, highest %.1f m)" % [got[0], got[1]], got[0] >= 3, true)


func _on_a_wall() -> void:
	_block(8.0)
	# Half a metre off the face, as the Walker clings.
	var at := Vector3(0.0, 4.0, 21.5)
	var got := _chase(at)
	_check("a player hanging on a wall gets bitten (bites in 12 s: %d, first after %.1f s)" % [got[0], got[3]], got[0] >= 3, true)
	_check("... by spiders that climbed the wall to it (highest %.1f m)" % got[1], got[1] > 2.5 and got[1] < 6.0, true)
	_check("... while some of the pack wait below (%d of 10)" % got[2], got[2] >= 2, true)
	var e := _world.enemies
	var clinging := []
	for i: int in got[4]:
		if e.pos[i].y > 1.5:
			clinging.append(i)
	_check("... and there they stay, facing the wall (%d of them)" % clinging.size(), clinging.size() >= 1 and clinging.all(
		func(i: int) -> bool: return absf(wrapf(e.yaw[i] - atan2(0.0, -1.0), -PI, PI)) < 0.9), true)
	# The client's own pitch for them (EnemyView._tilt), a long frame so that it is there at once.
	var view := EnemyView.new()
	view._level = _world.level
	view._defs.assign(e.defs)
	var pitches := clinging.map(func(i: int) -> float: return snappedf(view._tilt(i, e.etype[i], e.pos[i], e.yaw[i], 10.0, 1.0), 0.01))
	view.free()
	_check("... drawn head up against it (pitch %s)" % [pitches], pitches.all(func(t: float) -> bool: return t > 1.5), true)


func _in_the_air() -> void:
	_block(0.0)
	var got := _chase(Vector3(0.0, 3.2, 24.0))
	_check("a player hanging under a ceiling is leapt at and bitten (bites in 12 s: %d)" % got[0], got[0] >= 2, true)


func _under_an_overhang() -> void:
	# The height map knows only the top of the arch over it.
	_flatten(func(_x: float, z: float) -> float: return 6.0 if z > 24.0 and z < 27.0 else 0.0)
	_world.enemies.level_changed()
	var got := _chase(Vector3(0.0, 3.0, 24.75))
	_check("... under an overhang too (bites in 12 s: %d)" % got[0], got[0] >= 3, true)
	_check("... from below it, not from its roof (highest %.1f m)" % got[1], got[1] < 4.0, true)
	got = _chase(Vector3(0.0, 0.0, 25.5))
	_check("one standing under an overhang is gone in after (bites in 12 s: %d)" % got[0], got[0] >= 3, true)


func _from_above() -> void:
	_block(4.0)
	_clear()
	var e := _world.enemies
	var p := _player(Vector3(0.0, 0.0, 19.5))
	var i := e.spawn("spider", Vector3(0.0, 4.0, 22.75), {}, 1.0)
	e.attack_cd[i] = 0.0  # past the pause a fresh one starts with
	var first := -1.0
	var highest := 0.0
	for step in int(2.0 / DT):
		p.hp = p.stats.max_health
		e.step(DT)
		highest = maxf(highest, e.pos[i].y)
		if first < 0.0 and p.hp < p.stats.max_health:
			first = step * DT
	_check("a spider above a player drops onto it (bites after %.1f s)" % first, first >= 0.0 and first < 1.2, true)
	_check("... leaping off the top (up to %.2f m from 4)" % highest, highest > 4.1, true)
	_check("... and lands", e.pos[i].y < 0.3, true)


## One hanging just under a player on a ledge, as far below as its own back is high, does not take him for a rider and
## hold still.
func _just_below_a_ledge() -> void:
	_clear()
	_world.set_rule("enemy_climb_share", 1.0, "test")
	var e := _world.enemies
	var i := e.spawn("spider", Vector3(0.0, 0.0, 8.0), {}, 1.0)
	var up := 4.0 + e.height_of(i) + 0.3
	_block(up)
	var p := _player(Vector3(0.0, up, 22.15))
	e.pos[i] = Vector3(0.0, 4.0, 21.75)
	var bites := 0
	for step in int(8.0 / DT):
		p.hp = p.stats.max_health
		e.step(DT)
		if p.hp < p.stats.max_health:
			bites += 1
	_check("one just below a player on a ledge goes up to him and stays (bites: %d, at %.1f m of %.1f)" % [bites, e.pos[i].y, up],
		bites >= 4 and e.pos[i].y > up - e._reach_y(i), true)
	_world.reset_rule("enemy_climb_share", "test")


func _on_a_perch() -> void:
	_block(5.0)
	var got := _chase(Vector3(0.0, 5.0, 24.0))
	_check("a player perched high is climbed up to and bitten (bites in 12 s: %d)" % got[0], got[0] >= 3, true)
	_check("... while some of the pack wait below (%d of 10)" % got[2], got[2] >= 2, true)


func _share_of_the_pack() -> void:
	_block(8.0)
	var at := Vector3(0.0, 4.0, 21.5)
	_world.set_rule("enemy_climb_share", 0.0, "test")
	var none := _chase(at)
	_check("with enemy_climb_share 0 none goes up (highest %.1f m)" % none[1], none[1] < 1.0, true)
	_world.set_rule("enemy_climb_share", 1.0, "test")
	var all := _chase(at)
	_check("with 1 they all do (on the ground at the end: %d)" % all[2], all[2] <= 2, true)
	_world.reset_rule("enemy_climb_share", "test")
