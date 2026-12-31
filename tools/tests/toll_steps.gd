extends Node
## Toll's steps are heard when a foot of his comes down, twice in a cycle of his walk or run at any pace, and never beside
## that, evenly one after the other at any frame rate: the game's own steps, one every so many metres, are off for him. Exits with code 1 if a check fails.
##
## Usage: tools/tests/run_all.sh toll_steps

const Fx := preload("res://mods/core/toll_fx.gd")
const STEP := 1.0 / 60.0
const RATES: Array[float] = [30.0, 60.0, 144.0]  # frames a second
const SECONDS := 6.0
## A foot that sounds is this near the ground, metres: its ankle is 0.115 over it when it stands, a little more on the heel.
const DOWN := 0.22

var _failed := 0


func _ready() -> void:
	Mods.load_all("client")
	Sfx.enabled = true
	for pace: float in [1.2, 3.5, 5.0, 7.0, 10.0]:
		for rate in RATES:
			_go(pace, false, rate)
	_go(7.0, true, 60.0)
	_check_game_steps()
	Sfx.enabled = false
	for left in Sfx.get_children():
		left.free()
	print("[test] toll_steps: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed else 0)


func _go(pace: float, flying: bool, rate: float) -> void:
	var frame := 1.0 / rate
	var world := World.new()
	world._fx_root = Node3D.new()
	add_child(world._fx_root)
	var model := Models.player(Palette.solid(Palette.PLAYER_BODY), Palette.glow(Palette.PLAYER_NEON, 2.5), Models.path_of("toll"))
	add_child(model)
	var p := Player.new()
	p.world = world
	p.visual = model
	p.character = "toll"
	p.is_local = true
	p.alive = true
	p.motor["grounded"] = not flying
	p.velocity = Vector3(0.0, 0.0, -pace)
	var animator := PlayerAnimator.new(Models.animation_player(model), "toll")
	animator.player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var drag := Fx.Drag.new()
	drag.player = p
	add_child(drag)
	drag.set_process(false)
	var sk: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var feet := [sk.find_bone("foot.R"), sk.find_bone("foot.L")]
	var steps := 0
	var together := true
	var highest := 0.0
	var cycles := 0.0
	var heard: Array[float] = []  # where in the walk each step was, cycles
	for i in roundi(SECONDS * rate):
		model.position.z -= pace * frame
		animator.update(frame, model.position, Vector3.FORWARD, not flying)
		animator.player.advance(frame)
		sk.notification(Skeleton3D.NOTIFICATION_UPDATE_SKELETON)  # now, not at the end of the frame: his feet are bone attachments
		Sfx._last.clear()
		Sfx._voices.clear()
		Sfx._count = 0
		drag._process(frame)
		if i < rate:  # until he goes evenly
			continue
		cycles += frame * animator.player.speed_scale / animator.player.current_animation_length
		together = together and Sfx._last.has("toll_step") == Sfx._last.has("step")
		if Sfx._last.has("toll_step"):
			steps += 1
			heard.append(cycles)
			highest = maxf(highest, feet.map(func(b: int) -> float: return sk.get_bone_global_pose(b).origin.y).min())
	if flying:
		_check("in the air he makes none", steps, 0)
	else:
		var apart: Array[float] = []
		for i in range(1, heard.size()):
			apart.append(heard[i] - heard[i - 1])
		_check("%.1f m/s at %d fps: two steps a cycle (%d in %.1f)" % [pace, rate, steps, cycles], absf(steps - cycles * 2.0) <= 1.0, true)
		_check("... half a cycle apart (%.2f to %.2f)" % [apart.min(), apart.max()], apart.min() > 0.4 and apart.max() < 0.6, true)
		_check("... each with a foot on the ground (%.2f)" % highest, highest < DOWN, true)
	_check("... and the player hears the boot with the weight", together, true)
	drag.free()
	model.free()
	world._fx_root.free()
	p.free()
	world.free()


## What the game plays by the metres: for the spearman, not for Toll.
func _check_game_steps() -> void:
	for who: String in ["navij", "toll"]:
		var world := World.new()
		var p := Player.new()
		p.world = world
		p.character = who
		p.alive = true
		p.stats = StatBlock.compute({}, {})
		p.hp = p.stats["max_health"]
		p.motor["grounded"] = true
		var body := PlayerSounds.new(p)
		add_child(body)
		var heard := false
		for i in 60:
			Sfx._last.clear()
			body.advance(Vector3(0.0, 0.0, -0.1 * i), STEP)
			heard = heard or Sfx._last.has("step")
		_check("steps by the metre for %s" % who, heard, who != "toll")
		body.free()
		p.free()
		world.free()


func _check(what: String, got: Variant, want: Variant) -> void:
	if got == want:
		print("  ok: %s" % what)
	else:
		_failed += 1
		printerr("  FAILED: %s: got %s, want %s" % [what, got, want])
