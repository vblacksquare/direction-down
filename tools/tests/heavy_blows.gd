extends Node
## The polearm combo: the server counts its blows, deals the damage when the blade lands and not at the
## click, hits harder with the third and shoves what it hits; a dash lets go of the blow. On the client the
## swing's clips match the times the server goes by, the blade lands on time, bites when told to and has caught
## up by the end. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/heavy_blows.gd

const SKY := Vector3(0.0, 300.0, 0.0)
const PERIOD := 0.6333
const DT := 1.0 / 60.0

var _world: World
var _frames := 0
var _failed := 0


func _ready() -> void:
	Mods.load_all("server")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_check_combo()
	_check_series()
	_check_damage()
	_check_let_go()
	_check_knock()
	_check_swing()
	_check_path()
	print("[test] heavy_blows: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_combo() -> void:
	var motor := PlayerMotor.new_state()
	var steps: Array = []
	for i in 4:
		PlayerMotor.next_blow(motor, 3)
		steps.append(motor["combo"])
	_check("blows in a row go round", steps, [0, 1, 2, 0])
	PlayerMotor.next_blow(motor, 3)
	var copy := PlayerMotor.new_state()
	PlayerMotor.unpack_state(copy, PlayerMotor.pack_state(motor))
	_check("the combo is replicated", copy["combo"], 1)


## The series as input makes it: whatever comes between two blows, the next one is the next of the series.
func _check_series() -> void:
	var p := _player(4)
	var spear := Abilities.index_of("spear_thrust")
	var steps: Array = []
	var press := func(ticks: int) -> void:
		for i in ticks:
			for id in p._simulate([0, 0.0, 0.0, 0.0, 0.0, 0, [spear]], DT):
				steps.append(p.motor["combo"])
	var wait := func(ticks: int) -> void:
		for i in ticks:
			p._simulate([0, 0.0, 0.0, 0.0, 0.0, 0, []], DT)
	press.call(100)  # held for three blows
	_check("held down: one after another", steps, [0, 1, 2])
	wait.call(300)
	press.call(1)
	wait.call(300)
	press.call(1)
	_check("long pauses do not start it over", steps, [0, 1, 2, 0, 1])
	wait.call(60)
	p.motor["burst_time"] = 0.2
	press.call(6)
	_check("no blow is spent in a dash", steps.size(), 5)
	press.call(20)
	_check("... it comes right after, the next of the series", steps, [0, 1, 2, 0, 1, 2])


func _check_damage() -> void:
	var p := _player(1)
	var slot := _enemy(p, 2.0)
	var taken: Array = []
	for step in 3:
		p.motor["combo"] = step
		var hp := _world.enemies.hp[slot]
		_use(p)
		_world._run_delayed(SwingLayer.hit_delay(step, PERIOD, 1.0) - 0.02)
		_check("blow %d: nothing before the blade lands" % step, _world.enemies.hp[slot], hp)
		_world._run_delayed(0.03)
		taken.append(hp - _world.enemies.hp[slot])
	_check("every blow lands", taken[0] > 0.0, true)
	_check_near("the second is as hard as the first", taken[1] / taken[0], 1.0, 0.01)
	_check_near("the third is harder", taken[2] / taken[0], 1.5, 0.01)
	_world.enemies.kill(slot)


func _check_let_go() -> void:
	var p := _player(2)
	var slot := _enemy(p, 2.0)
	var hp := _world.enemies.hp[slot]
	_use(p)
	p.motor["burst_time"] = 0.2
	_world._run_delayed(0.5)
	_check("a dash lets go of the blow", _world.enemies.hp[slot], hp)
	p.motor["burst_time"] = 0.0
	_use(p)
	p.alive = false
	_world._run_delayed(0.5)
	_check("the dead strike nobody", _world.enemies.hp[slot], hp)
	_world.enemies.kill(slot)


func _check_knock() -> void:
	var p := _player(3)
	var small := _enemy(p, 2.0)
	var big := _enemy(p, 2.5, "golem")
	_use(p)
	_world._run_delayed(0.5)
	var push := _world.enemies.vel[small]
	_check("a blow shoves a spider away", push.z < -3.0, true)
	_check("... the way the blade goes", push.x > 1.0, true)
	var yaw := _world.enemies.yaw[small]
	_world.enemies.step(DT)
	_check("... and it does not turn round for it", _world.enemies.yaw[small], yaw)
	_check("a golem hardly budges", _world.enemies.vel[big].length() < push.length() * 0.4, true)
	_world.enemies.kill(small)
	_world.enemies.kill(big)


## The hero's own model, driven by hand.
func _check_swing() -> void:
	var model := Models.player(Palette.solid(Color.WHITE), Palette.solid(Color.WHITE))
	if model == null:
		return  # not built in this checkout
	add_child(model)
	var clips := Models.animation_player(model)
	for step in 3:
		_check_near("%s is as long as the server thinks" % PlayerAnimator.SWINGS[step],
			clips.get_animation(PlayerAnimator.SWINGS[step]).length, SwingLayer.LENGTHS[step], 0.002)
		for held: float in [0.0, 0.1]:
			var animator := PlayerAnimator.new(clips)
			var landed: Array = [-1.0]
			var clock := 0.0
			var ends := -1.0
			animator.struck.connect(func() -> void:
				landed[0] = 0.0
				animator.hold(held))
			animator.attack(false, 1.0, step, PERIOD)
			while clock < 1.2 and ends < 0.0:
				clock += DT
				animator.update(DT, Vector3.ZERO, Vector3.FORWARD, true)
				if landed[0] == 0.0:
					landed[0] = clock
				if animator._swing._time >= SwingLayer.LENGTHS[step]:
					ends = clock
			_check_near("blow %d lands when the server deals the damage" % step, landed[0],
				SwingLayer.hit_delay(step, PERIOD, 1.0), DT * 1.5)
			_check_near("blow %d held for %.1f s has caught up by its end" % [step, held], ends,
				SwingLayer.LENGTHS[step], DT * 2.5)
	model.queue_free()


## Between two keys of a swing the blade goes on along its arc: a bone that flips from one key to the next
## looks right on both and throws the blade across the hero in between.
func _check_path() -> void:
	var model := Models.player(Palette.solid(Color.WHITE), Palette.solid(Color.WHITE))
	if model == null:
		return
	add_child(model)
	var clips := Models.animation_player(model)
	var sk := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var bone := sk.find_bone("polearm")
	var tip := func(t: float) -> Vector3:
		clips.seek(t, true)
		var pole := sk.get_bone_global_pose(bone)
		return pole.origin + pole.basis.y.normalized() * SwingLayer.BLADE.y
	for clip: String in PlayerAnimator.SWINGS + PlayerAnimator.TOSSES:
		clips.play(clip)
		var worst := 0.0
		for i in roundi(clips.get_animation(clip).length * 30.0):
			var a: Vector3 = tip.call(i / 30.0)
			var b: Vector3 = tip.call((i + 1) / 30.0)
			var between: Vector3 = tip.call((i + 0.5) / 30.0)
			worst = maxf(worst, between.distance_to((a + b) * 0.5) - a.distance_to(b) * 0.3)
		_check("%s: the blade keeps to its arc between keys (%.2f m off)" % [clip, worst], worst < 0.3, true)
	model.queue_free()


# --- Helpers -------------------------------------------------------------------

func _player(peer: int) -> Player:
	var p := _world._create_player(peer, "T%d" % peer, false, SKY + Vector3(peer * 50.0, 0.0, 0.0))
	p.items = {"spear": 1}
	p.recompute_stats()
	p.motor["combo"] = -1 if peer == 4 else 0  # _use() skips the counting
	return p


## An enemy `dist` metres straight ahead of the player.
func _enemy(p: Player, dist: float, type: String = "spider") -> int:
	var slot := _world.enemies.spawn(type, p.position, {}, 100.0)
	_world.enemies.pos[slot] = p.position + Vector3(0.0, 0.3, -dist)
	_world.enemies.vel[slot] = Vector3.ZERO
	return slot


func _use(p: Player) -> void:
	(Content.abilities["spear_thrust"] as AbilityDef).use.call(_world, {"kind": "player", "id": p.peer_id}, 1)


func _check_near(what: String, got: float, want: float, tolerance: float) -> void:
	if absf(got - want) > tolerance:
		_failed += 1
		print("[test] FAILED %s: got %.4f, want %.4f" % [what, got, want])


func _check(what: String, got: Variant, want: Variant) -> void:
	if got != want:
		_failed += 1
		print("[test] FAILED %s: got %s, want %s" % [what, got, want])
