extends Node
## What happens to the hero apart from moving and striking: a hit jolts his torso and nothing else, nearly dead he
## goes about worn out, stunned he lets go, a jump in the air and flying have clips of their own, he dies, lies where
## he fell and gets up. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/hero_states.gd

const DT := 1.0 / 60.0
const NEW := ["air_jump", "takeoff", "fly_up", "fly_down", "hover", "hurt", "hurt_2", "hurt_3", "weak_idle", "weak_walk",
	"weak_run", "stunned", "death", "revive", "appear"]

var _failed := 0
var _frames := 0
var _hero: Node3D
var _sk: Skeleton3D
var _animator: PlayerAnimator
var _at := Vector3.ZERO


func _ready() -> void:
	Mods.load_all("client")


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_build()
	_check_clips()
	_check_weak()
	_check_air()
	_check_stun()
	_check_hurt()
	_check_death()
	_check_appear()
	_hero.free()
	_check_player()
	print("[test] hero_states: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _build() -> void:
	_hero = Models.player(Palette.solid(Palette.PLAYER_BODY), Palette.glow(Palette.PLAYER_NEON, 2.5))
	add_child(_hero)
	_sk = _hero.find_children("*", "Skeleton3D", true, false)[0]
	var clips := Models.animation_player(_hero)
	clips.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_animator = PlayerAnimator.new(clips)


func _check_clips() -> void:
	for clip: String in NEW:
		_check("the hero has %s" % clip, _animator.player.has_animation(clip), true)
	for clip: String in ["weak_idle", "weak_walk", "weak_run", "stunned", "hover", "fly_up", "fly_down"]:
		_check("%s loops" % clip, _animator.player.get_animation(clip).loop_mode, Animation.LOOP_LINEAR)
	_check("he has one death", AnimStates.variants("death", _animator.player.get_animation_list()), PackedStringArray(["death"]))


func _check_weak() -> void:
	_check("healthy he stands", _run(0.5), "idle")
	_animator.weak = true
	_check("nearly dead he leans on the polearm", _run(0.5), "weak_idle")
	_check("... walks worn out", _run(0.5, 1.0), "weak_walk")
	_check("... and runs so", _run(0.5, 5.0), "weak_run")
	_check("... at the pace of his speed", _animator.player.speed_scale, 1.0, 0.1)
	_animator.weak = false
	_check("healed he runs again", _run(0.5, 5.0), "run")
	_check("... and stands", _run(0.5), "idle")


func _check_air() -> void:
	_check("he jumps", _run(0.2, 0.0, 6.0, false), "jump")
	_check("... falls", _run(0.4, 0.0, -6.0, false), "fall")
	_animator.air_jump()
	_check("... jumps off the air", _run(0.1, 0.0, 6.0, false), "air_jump")
	_check("... stays in it while he rises", _run(0.5, 0.0, 6.0, false, ""), "air_jump")
	_check("... and falls again", _run(0.5, 0.0, -6.0, false), "fall")
	_run(1.0)
	_check("flying he takes off", _run(0.15, 0.0, 6.0, false, "fly"), "takeoff")
	_check("... climbs", _run(0.8, 0.0, 6.0, false, "fly"), "fly_up")
	_check("... holds still", _run(0.8, 0.0, 0.0, false, "fly"), "hover")
	_check("... sinks", _run(0.8, 0.0, -6.0, false, "fly"), "fly_down")
	_run(1.0)


func _check_stun() -> void:
	_animator.attack(false, 1.0, 0, 0.5)
	_run(0.1)
	_check("stunned he sways", _run(0.4, 0.0, 0.0, true, "stunned"), "stunned")
	_check("... his swing let go", _animator._swing.swinging(), false)
	_animator.attack(true)
	_check("... and cannot strike", [String(_animator.player.current_animation), _animator.cast(), _animator.throw_weapon()],
		["stunned", false, false])
	_check("then he is himself again", _run(0.4), "idle")


## The jolt is the torso's: measured with the same frame of the clip under it, with and without the hit.
func _check_hurt() -> void:
	_run(0.5)
	var chest := _sk.find_bone("chest")
	var foot := _sk.find_bone("foot.L")
	for which in 3:
		_run(0.6)
		_animator._flinch.start(1.0, which)
		_run(0.08)
		var hit := [_pose_of(chest), _pose_of(foot)]
		_animator._flinch.stop()
		_check("hit %d jolts the chest" % which, _pose_of(chest).angle_to(hit[0]) > 0.1, true)
		_check("... and not the feet", _pose_of(foot).angle_to(hit[1]) < 0.001, true)
	_run(0.5, 5.0)
	_animator.attack(false, 1.0, 0, 0.5)
	_animator.hurt()
	_check("he runs on through it", _run(0.1, 5.0), "run")
	_check("... and strikes on", _animator._swing.swinging(), true)
	_run(1.5)
	_check("it passes", _animator._flinch.playing(), false)


func _check_death() -> void:
	_check("he has a death to show", _animator.shows_death(), true)
	_check("alive his ghostly parts go by the mana", _animator.ghost_presence(0.3), 0.3, 0.001)
	for clip: String in PlayerAnimator.LAST_BREATH:
		_check_last_breath(clip)
	_check_choking()
	_animator.die()
	_check("he dies", String(_animator.player.assigned_animation), "death")
	_run(4.0)
	_check("... and stays so", String(_animator.player.assigned_animation), "death")
	_animator.hurt()
	_check("the dead do not flinch", _animator._flinch.playing(), false)
	_animator.revive()
	_check("he gets up", _run(0.4), "revive")
	_check("... to the guard", _run(1.5), "idle")
	_animator.die()
	_run(1.0)
	_animator.revive()
	_run(0.3)
	_check("walking off cuts it short", _run(0.4, 5.0), "run")
	_run(0.5)


## His ghost arm takes him by the throat, lifts him and takes him apart in the air; the polearm stays in the
## ground, and the ghost hand on it.
func _check_choking() -> void:
	var body: MeshInstance3D = _hero.find_children("*", "MeshInstance3D", true, false).filter(
		func(mi: MeshInstance3D) -> bool: return mi.mesh.has_meta("hero"))[0]
	var before := range(body.mesh.get_surface_count()).map(func(i: int) -> Material: return body.get_surface_override_material(i))
	var dissolves: Vector2 = PlayerAnimator.DISSOLVES["death"]
	var stood := _hips()
	_animator.die()
	_run(0.4)
	_check("the arm blazes whatever mana is left", _animator.ghost_presence(0.0) > 0.95, true)
	_run(1.4)
	_check("the ghost hand is at his throat", _place("middle.01.R").distance_to(_place("neck")) < 0.16, true)
	_check("... and holds him over the ground", [_hips() > stood + 0.3, _place("toe.L").y > 0.1, _place("toe.R").y > 0.1],
		[true, true, true])
	var pole := _sk.get_bone_global_pose(_sk.find_bone("polearm"))
	_check("the polearm stands with its blade in the ground", [(pole * PlayerAnimator.BLADE_TIP).y < 0.0, pole.origin.y > 0.8],
		[true, true])
	_check("he is whole till then", [_animator._undone, body.get_instance_shader_parameter("undone")], [0.0, 0.0])
	_run(dissolves.x - 1.8 + (dissolves.y - dissolves.x) * 0.5)
	_check("he comes apart", _animator._undone > 0.3 and _animator._undone < 0.7, true)
	_check("... the arm still there", _animator.ghost_presence(0.3) > 0.9, true)
	var lowest := INF
	for i in 120:
		_run(DT)
		if is_instance_valid(_animator._left_hand):
			lowest = minf(lowest, (_animator._left_hand.global_transform * (GhostHand._made.shaft as Transform3D).origin).y)
	_check("... the hand goes straight to the polearm", lowest > _sk.global_position.y + 1.2, true)
	_check("... and is gone", [_animator._undone, body.get_instance_shader_parameter("undone")], [1.0, 1.0])
	var left := _animator._left_pole
	_check("... the polearm is not", is_instance_valid(left) and left.is_inside_tree() and left.position.distance_to(pole.origin) < 0.02, true)
	var hand := _animator._left_hand
	_check("... nor is the ghost hand", hand.find_children("*", "MeshInstance3D", true, false).map(
		func(mi: MeshInstance3D) -> bool: return mi.is_visible_in_tree()), [true])
	var palm: Vector3 = _sk.global_transform.affine_inverse() * hand.global_transform * (GhostHand._made.shaft as Transform3D).origin
	_check("... which holds it", palm.distance_to(pole * Vector3(0.0, PlayerAnimator.HAND_HOLDS, 0.0)) < 0.01, true)
	_animator.revive()
	_check("brought back he forms anew", [_animator._undone, _animator._formed, left.is_queued_for_deletion(),
		hand.is_queued_for_deletion()], [0.0, 0.0, true, true])
	_run(3.0)
	_check("... whole, with every material back", range(body.mesh.get_surface_count()).map(
		func(i: int) -> Material: return body.get_surface_override_material(i)) == before, true)
	for gas in _sk.find_children("*", "GhostGas", true, false):
		gas.free()


## What is ghostly in him flares up, leaves as gas once, and is back when he is.
func _check_last_breath(clip: String) -> void:
	_animator.die()
	_animator.player.play(clip, 0.0)
	_animator.player.seek(0.0, true)
	var breath: Vector2 = PlayerAnimator.LAST_BREATH[clip]
	_run(breath.x - 0.02)
	_check("%s: he flares up" % clip, _animator.ghost_presence(0.3) > 0.9, true)
	_run(0.1)
	_check("... the gas leaves him", _sk.find_children("*", "GhostGas", true, false).size(), 1)
	_run(3.0)
	_check("... once, and he goes out", [_sk.find_children("*", "GhostGas", true, false).size(),
		_animator.ghost_presence(1.0), _animator._steam.strength], [1, 0.0, 0.0])
	for gas in _sk.find_children("*", "GhostGas", true, false):
		gas.free()
	_animator.revive()
	_check("... until he forms anew", _animator._formed, 0.0)
	_run(2.0)
	_check("... and is back", [_animator._formed, _animator.ghost_presence(0.3), _animator._steam.strength], [1.0, 0.3, 1.0])
	for gas in _sk.find_children("*", "GhostGas", true, false):
		gas.free()


## He forms out of the cloud, is whole when it bursts and gets every material back; moving off hurries it.
func _check_appear() -> void:
	_run(1.0)
	var body: MeshInstance3D = _hero.find_children("*", "MeshInstance3D", true, false).filter(
		func(mi: MeshInstance3D) -> bool: return mi.mesh.has_meta("hero"))[0]
	var materials := func() -> Array:
		return range(body.mesh.get_surface_count()).map(func(i: int) -> Array:
			var mat := body.get_active_material(i) as ShaderMaterial
			return [body.get_surface_override_material(i), mat.shader if mat else null])
	var before: Array = materials.call()
	_animator.appear()
	_check("he comes into being", _run(0.2), "appear")
	_check("... first there is only the cloud", [_animator._formed, _animator._steam.strength,
		body.get_instance_shader_parameter("formed"), is_instance_valid(_animator._gas)], [0.0, 0.0, 0.0, true])
	_run(0.6)
	_check("... then some of him", _animator._formed > 0.2 and _animator._formed < 0.9, true)
	_run(0.6)
	_check("... then all", [_animator._formed, body.get_instance_shader_parameter("formed")], [1.0, 1.0])
	_check("... as he was", materials.call() == before, true)
	_check("... and he stands", _run(2.0), "idle")
	_check("... his ghostly parts as the mana is", _animator.ghost_presence(0.3), 0.3, 0.001)
	_animator.appear()
	_run(0.35)
	_check("running off at once he is whole", [_run(0.6, 5.0), _animator._formed], ["run", 1.0])
	_check("... with every material back", materials.call() == before, true)


## In the match: the health decides, everyone sees a hit, a body that died in the air comes down.
func _check_player() -> void:
	var world := World.new()
	world.set_process(false)
	world.set_physics_process(false)
	add_child(world)
	world._s_spawn_player(7, "Hero", {}, Vector3.ZERO, 0.0, 0.0, "navij")
	var p: Player = world.players[7]
	p.set_process(false)
	_check("those who were here before are just here", p._arriving, false)
	p.arrive()
	p._process(DT)
	_check("a newcomer is not seen until it is known where he is", [p.visual.visible, p._arriving], [false, true])
	p.snaps = [[0.0, Vector3.ZERO, 0.0, 0.0]]
	p._process(DT)
	_check("... then he comes into being", [p.visual.visible, p.animator._forming, String(p.animator.player.assigned_animation)],
		[true, "appear", "appear"])
	p.animator._stop_getting_up()
	p.snaps = []
	var most := float(p.stats["max_health"])
	var weak := func(share: float) -> bool:
		p.hp = most * share
		p._pose()
		return p.animator.weak
	_check("weak from a quarter of the health", [weak.call(0.5), weak.call(0.27), weak.call(0.2), weak.call(0.27),
		weak.call(0.4)], [false, false, true, true, false])
	p.motor["stun_time"] = 1.0
	p._pose()
	_check("a stun shows", p.animator._stunned, true)
	p.motor["stun_time"] = 0.0
	p._pose()
	p.play_hurt(most * 0.1)
	_check("a hit shows", p.animator._flinch.playing(), true)
	p.snaps = [[0.0, Vector3(0.0, 6.0, 0.0), 0.5, 0.0]]
	p._process(DT)
	p.alive = false
	p._process(DT)
	p.snaps = [[0.0, Vector3(0.0, 1.0, 0.0), 2.0, 0.0]]
	p._process(DT)
	_check("a dead body is seen", p.visual.visible, true)
	_check("... where the server lets it fall", p.visual.global_position.y, 1.0, 0.01)
	_check("... turned the way he fell", p.visual.global_rotation.y, 0.5, 0.01)
	p.alive = true
	p._process(DT)
	_check("alive he turns again", p.visual.global_rotation.y, 2.0, 0.01)
	world.free()


# --- Helpers -------------------------------------------------------------------

## Moves the hero for this long and says which clip plays then.
func _run(seconds: float, speed: float = 0.0, rise: float = 0.0, grounded: bool = true, stance: String = "") -> String:
	for i in roundi(seconds / DT):
		_at += Vector3(0.0, rise, -speed) * DT
		_animator.update(DT, _at, Vector3.FORWARD, grounded, "", false, stance)
		_animator.player.advance(DT)
	return String(_animator.player.assigned_animation)


## A bone's turn with every layer over the clip.
func _pose_of(bone: int) -> Quaternion:
	_animator.player.advance(0.0)
	_animator._flinch._process_modification()
	return _sk.get_bone_pose_rotation(bone)


func _place(bone: String) -> Vector3:
	return _sk.get_bone_global_pose(_sk.find_bone(bone)).origin


func _hips() -> float:
	return _sk.get_bone_global_pose(_sk.find_bone("hips")).origin.y


func _check(what: String, got: Variant, want: Variant, tolerance: float = -1.0) -> void:
	var ok: bool = absf(got - want) <= tolerance if tolerance >= 0.0 else got == want
	if not ok:
		_failed += 1
		print("[test] FAILED %s: %s, expected %s" % [what, got, want])
