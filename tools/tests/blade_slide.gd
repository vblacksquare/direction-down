extends Node
## The hero's slide: the way in leads into the cycle without a jump, the blade's point runs just under the ground
## whichever way he turns, and the cut it leaves follows it and is gone in time.

const DT := 1.0 / 60.0
const SPEED := 10.0

var _failed := 0


func _ready() -> void:
	_check_clips()
	_check_cut()
	_check_slick()
	await _check_slope(0.35)
	await _check_slope(-0.35)
	await _check_animator()
	print("[blade_slide] %s" % ("FAILED: %d" % _failed if _failed else "ok"))
	get_tree().quit(1 if _failed else 0)


func _check(what: String, ok: bool, detail: Variant = "") -> void:
	if not ok:
		_failed += 1
	print("  %s %s %s" % ["ok    " if ok else "FAILED", what, "" if ok else str(detail)])


func _hero() -> Node3D:
	var hero := Models.player(Palette.unshaded(Color.BLACK), Palette.unshaded(Color.WHITE))
	add_child(hero)
	return hero


func _check_clips() -> void:
	var hero := _hero()
	var clips := Models.animation_player(hero)
	var sk := hero.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var into := clips.get_animation("slide_in")
	clips.play("slide_in")
	clips.seek(into.length, true)
	var last: Array[Transform3D] = []
	for b in sk.get_bone_count():
		last.append(sk.get_bone_global_pose(b))
	clips.play("slide")
	clips.seek(0.0, true)
	var off := 0.0
	for b in sk.get_bone_count():
		off = maxf(off, last[b].origin.distance_to(sk.get_bone_global_pose(b).origin))
	_check("the way in ends where the cycle begins", off < 0.01, off)
	var length := clips.get_animation("slide").length
	for clip: String in ["slide", "slide_left", "slide_right"]:
		_check("%s is as long as the slide" % clip, is_equal_approx(clips.get_animation(clip).length, length))
		clips.play(clip)
		var low := INF
		var high := -INF
		var gap := 0.0
		for step in 13:
			clips.seek(length * step / 12.0, true)
			var pole := sk.get_bone_global_pose(sk.find_bone("polearm"))
			var tip := pole * PlayerAnimator.BLADE_TIP
			low = minf(low, tip.y)
			high = maxf(high, tip.y)
			var axis := pole.basis.y.normalized()
			for side in ["L", "R"]:
				var hand := sk.get_bone_global_pose(sk.find_bone("hand." + side)).origin - pole.origin
				gap = maxf(gap, (hand - axis * hand.dot(axis)).length())
		_check("%s: the blade's point runs in the ground" % clip, low > -0.09 and high < 0.0, [low, high])
		_check("%s: both hands hold the shaft" % clip, gap < PoseFade.HOLDING, gap)
	hero.free()


func _check_cut() -> void:
	var cut := BladeCut.new()
	add_child(cut)
	var at := Vector3.ZERO
	var behind := Vector3(0.8, -0.04, 1.5)
	cut.advance(DT, true, at, Vector3.FORWARD, at + Vector3.UP)
	_check("no cut while the blade is in the air", cut.sample_count() == 0 and not cut.visible)
	var most := 0
	for i in 150:
		at += Vector3.FORWARD * SPEED * DT
		cut.advance(DT, true, at, Vector3.FORWARD, at + behind)
		most = maxi(most, cut.sample_count())
	var head: Vector3 = cut._samples[-1][0]
	_check("the cut ends at the blade", cut.visible and Vector2(head.x - at.x - 0.8, head.z - at.z - 1.5).length() < 0.01, head)
	_check("it lies on the ground", absf(cut.mesh.get_aabb().position.y - BladeCut.LIFT) < 0.001, cut.mesh.get_aabb())
	_check("it does not grow without end", most < int(SPEED * BladeCut.LIFE / BladeCut.STEP) + 5, most)
	_check("it is gone before the next slide can start", BladeCut.LIFE < PlayerMotor.SLIDE_REST)
	for i in int(BladeCut.LIFE / DT) + 2:
		cut.advance(DT, false, at, Vector3.FORWARD, at + behind)
	_check("it is gone after the slide", cut.sample_count() == 0 and not cut.visible, cut.sample_count())
	cut.free()


## The liquid under the sneakers: there from the first frame, under both shoes, gone after the slide.
func _check_slick() -> void:
	var hero := _hero()
	var clips := Models.animation_player(hero)
	var sk := hero.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var off := 0.0
	for clip: String in ["slide", "slide_left", "slide_right"]:
		clips.play(clip)
		clips.seek(0.3, true)
		for shoe: Array in [["foot.L", GhostSlick.FRONT_SHOE], ["foot.R", GhostSlick.REAR_SHOE]]:
			var foot := sk.global_transform * sk.get_bone_global_pose(sk.find_bone(shoe[0])).origin
			var pool: Vector2 = shoe[1]
			off = maxf(off, Vector2(foot.x - pool.y, foot.z + GhostSlick.REACH - pool.x).length())
	_check("the liquid pools where the shoes stand", off < 0.05, off)
	hero.free()
	var slick := GhostSlick.new()
	add_child(slick)
	var at := Vector3.ZERO
	slick.advance(DT, true, at, Vector3.FORWARD)
	_check("the liquid is there as the slide begins", slick.visible)
	var most := 0
	for i in 150:
		at += Vector3.FORWARD * SPEED * DT
		slick.advance(DT, true, at, Vector3.FORWARD)
		most = maxi(most, slick.sample_count())
	var head: Vector3 = slick._samples[-1][0]
	_check("it keeps up with the hero", absf(head.z - at.z + GhostSlick.REACH) < 0.01, head.z - at.z)
	var fresh := (GhostSlick.LENGTH + SPEED * GhostSlick.LIFE) / GhostSlick.STEP
	_check("its trail does not grow without end", most < int(fresh) + 5, most)
	for i in int(GhostSlick.LIFE / DT) + 2:
		slick.advance(DT, false, at, Vector3.FORWARD)
	_check("it is gone after the slide", slick.sample_count() == 0 and not slick.visible, slick.sample_count())
	slick.free()


## On a real slope, up, down and across it: the cut starts and lies on the ground with both its edges, and the grass
## is down along it.
func _check_slope(slant: float) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	(shape.shape as WorldBoundaryShape3D).plane = Plane(Vector3(-0.2, 1.0, slant).normalized(), 0.0)
	body.add_child(shape)
	add_child(body)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var ground := func(p: Vector3) -> float: return 0.2 * p.x - slant * p.z
	var cut := BladeCut.new()
	add_child(cut)
	var at := Vector3(100.0, 0.0, 100.0)
	for i in 40:
		at += Vector3.FORWARD * SPEED * DT
		at.y = ground.call(at)
		cut.advance(DT, true, at, Vector3.FORWARD, at + Vector3(0.8, -0.04, 1.5))
	_check("slope %s: the blade cuts" % slant, cut.sample_count() > 10, cut.sample_count())
	var off := 0.0
	for s in cut._samples:
		for p: Vector3 in [s[0], s[1], s[4]]:
			off = maxf(off, absf(p.y - ground.call(p) - BladeCut.LIFT))
	_check("slope %s: the cut lies on the ground" % slant, off < 0.01, off)
	var last: Vector3 = cut._samples[-1][0]
	_check("slope %s: the grass is down round it" % slant, GroundMarks.age_at(last + Vector3(0.3, 0.0, 0.3)) < 1.0)
	_check("slope %s: the grass stands further off" % slant, GroundMarks.age_at(last + Vector3(2.0, 0.0, 0.0)) > 100.0)
	cut.free()
	body.free()


## The whole hero, frame by frame, with the skeleton's layers at work: run, slide straight, turning right, run.
func _check_animator() -> void:
	var hero := _hero()
	var clips := Models.animation_player(hero)
	var animator := PlayerAnimator.new(clips)
	# By the test's own clock: a frame of a busy machine is longer than what is looked for (the blow, 60 ms).
	var sk := hero.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	sk.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	clips.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var seen: Array[String] = []
	var time := 0.0
	var yaw := 0.0
	var lean := 0.0
	var cut_in_way_in := false
	var worst := 0.0
	while time < 2.4:
		time += DT
		var sliding := time > 0.4 and time < 2.0
		if time > 1.2 and time < 2.0:
			yaw -= PlayerMotor.SLIDE_TURN * DT
		var way := Basis(Vector3.UP, yaw) * Vector3.FORWARD
		hero.global_transform = Transform3D(Basis(Vector3.UP, yaw), hero.global_position + way * SPEED * DT)
		animator.update(DT, hero.global_position, way, true, "slide" if sliding else "")
		clips.advance(DT)
		sk.advance(DT)
		sk.notification(Skeleton3D.NOTIFICATION_UPDATE_SKELETON)
		var now := String(clips.current_animation)
		if seen.is_empty() or seen[-1] != now:
			seen.append(now)
		if sliding:
			lean = maxf(lean, animator._lean.lean)
			cut_in_way_in = cut_in_way_in or (now == "slide_in" and animator._cut.sample_count() > 0)
			if now == "slide" and animator._fade.ready():
				worst = maxf(worst, absf((animator._fade.pole_pose() * PlayerAnimator.BLADE_TIP).y + 0.04))
	_check("run, the way in, the slide, run", seen.slice(-4) == ["run", "slide_in", "slide", "run"], seen)
	_check("the blow of the way in starts the cut", cut_in_way_in)
	_check("he leans into the turn", lean > 0.8, lean)
	_check("the blade stays in the ground through it", worst < 0.05, worst)
	hero.free()
