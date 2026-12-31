extends Node
## Toll in the air: his sword stays behind him from the jump through the fall into the landing. It used to swing up over
## his shoulder within a moment as he began to fall, and his hands jumped from the hilt into the guard as he landed. Exits with code 1 if a check fails.
##
## Usage: tools/tests/run_all.sh toll_fall

const STEP := 1.0 / 60.0
const LEAP := 8.0
const GRAVITY := 22.0
## The most the blade may turn against his body, degrees in a frame. A run that takes over from the fall
## comes to 10; the old fall took it round at 21 to 28.
const TURNS := 12.0
## The most a hand may move against his hips in the landing, metres in a frame. It comes to some 7 cm; the one
## that snapped into the guard threw the left one twice as far.
const MOVES := 0.1
## The jumps: metres a second on the ground, and from how high he comes down.
const JUMPS := [[5.5, 0.0], [0.0, 0.0], [5.5, -6.0], [0.0, -6.0]]

var _failed := 0


func _ready() -> void:
	Mods.load_all("client")
	for jump: Array in JUMPS:
		_jump(jump[0], jump[1])
	print("[test] toll_fall: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed else 0)


func _jump(speed: float, floor_at: float) -> void:
	var model := Models.player(Palette.solid(Palette.PLAYER_BODY), Palette.glow(Palette.PLAYER_NEON, 2.5), Models.path_of("toll"))
	add_child(model)
	var sk: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var animator := PlayerAnimator.new(Models.animation_player(model), "toll")
	animator.player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var sword := sk.find_bone("sword")
	var hips := sk.find_bone("hips")
	var hands := [sk.find_bone("hand.R"), sk.find_bone("hand.L")]
	var held: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var furthest := 0.0
	var rise := 0.0
	var high := 0.0
	var worst := 0.0
	var worst_at := ""
	var highest := -INF
	var was := Vector3.ZERO
	var grounded := true
	var landed := 0.0
	for i in 400:
		var t := i * STEP
		if i == 60:
			grounded = false
			rise = LEAP
		if not grounded:
			rise -= GRAVITY * STEP
			high += rise * STEP
			if high <= floor_at and rise < 0.0:
				high = floor_at
				grounded = true
				landed = t
		if landed > 0.0 and t > landed + 0.8:
			break
		model.position += Vector3(0.0, high - model.position.y, -speed * STEP)
		animator.update(STEP, model.position, -model.basis.z, grounded)
		animator.player.advance(STEP)
		var blade := sk.get_bone_global_pose(sword).basis.y.normalized()
		if i >= 60:
			var turned := rad_to_deg(blade.angle_to(was))
			if turned > worst:
				worst = turned
				worst_at = "%.2f s after the leap, in %s" % [t - 1.0, animator.player.current_animation]
			highest = maxf(highest, blade.y)
		was = blade
		for n in 2:
			var at := sk.get_bone_global_pose(hands[n]).origin - sk.get_bone_global_pose(hips).origin
			# The leap itself takes the left hand to the hilt at once, and that stays; a run takes over in its own time.
			if animator.player.current_animation == "land":
				furthest = maxf(furthest, at.distance_to(held[n]))
			held[n] = at
	var what := "at %.1f m/s, down %.0f m" % [speed, absf(floor_at)]
	_check("%s: he lands" % what, landed > 0.0, true)
	_check("%s: the blade never leaps (%.1f degrees a frame %s)" % [what, worst, worst_at], worst < TURNS, true)
	if speed == 0.0:
		_check("%s: the landing does not throw his hands (%.2f m a frame)" % [what, furthest], furthest > 0.0 and furthest < MOVES, true)
	_check("%s: its point stays below his hand (%.2f)" % [what, highest], highest < 0.0, true)
	model.free()


func _check(what: String, got: Variant, want: Variant) -> void:
	if got == want:
		print("  ok: %s" % what)
	else:
		_failed += 1
		printerr("  FAILED: %s: got %s, want %s" % [what, got, want])
