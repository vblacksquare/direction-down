extends Node
## The hero's slide: the way in leads into the cycle without a jump, the polearm stays in the left hand, and the
## ghostly slick appears under the sneakers, follows the slide and dries up after it.

const DT := 1.0 / 60.0
const SPEED := 10.0

var _failed := 0


func _ready() -> void:
	_check_clips()
	_check_animator()
	_check_slick()
	print("[ghost_slide] %s" % ("FAILED: %d" % _failed if _failed else "ok"))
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
	_check("the hero has both clips", clips.has_animation("slide_in") and clips.has_animation("slide"))
	var into := clips.get_animation("slide_in")
	_check("the slick is cast within the way in", GhostSlick.CAST < into.length, into.length)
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
	for step in 9:
		clips.seek(clips.get_animation("slide").length * step / 8.0, true)
		var pole := sk.get_bone_global_pose(sk.find_bone("polearm"))
		var hand := sk.get_bone_global_pose(sk.find_bone("hand.L")).origin
		var axis := pole.basis.y.normalized()
		var gap := (hand - pole.origin - axis * (hand - pole.origin).dot(axis)).length()
		var butt := (pole * Vector3(0.0, PoseFade.POLE_FROM, 0.0)).y
		var tip := (pole * Vector3(0.0, PoseFade.POLE_TO, 0.0)).y
		if gap >= PoseFade.HOLDING or minf(butt, tip) < 0.0:
			_check("the polearm is in the left hand, off the ground", false, [step, gap, butt, tip])
	hero.free()


func _check_animator() -> void:
	var hero := _hero()
	var clips := Models.animation_player(hero)
	clips.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var animator := PlayerAnimator.new(clips)
	var at := Vector3.ZERO
	var seen: Array[String] = []
	for i in 90:
		var sliding := i >= 10 and i < 70
		at += Vector3.FORWARD * SPEED * DT
		animator.update(DT, at, Vector3.FORWARD, true, "slide" if sliding else "")
		clips.advance(DT)
		if seen.is_empty() or seen[-1] != clips.current_animation:
			seen.append(String(clips.current_animation))
	_check("run, the way in, the slide, run", seen.slice(-4) == ["run", "slide_in", "slide", "run"], seen)
	hero.free()


func _check_slick() -> void:
	var slick := GhostSlick.new()
	add_child(slick)
	var at := Vector3.ZERO
	slick.advance(DT, true, at, Vector3.FORWARD)
	_check("no slick before the hand is down", slick.sample_count() == 0 and not slick.visible)
	var most := 0
	for i in 90:
		at += Vector3.FORWARD * SPEED * DT
		slick.advance(DT, true, at, Vector3.FORWARD)
		most = maxi(most, slick.sample_count())
	_check("the slick is there", slick.visible)
	var front: Vector3 = slick._samples[-1][0]
	_check("... reaching under the front shoe", absf(front.z - (at.z - GhostSlick.REACH)) < 0.01, front)
	var fresh := slick._samples.filter(func(s: Array) -> bool: return s[3] <= 0.0)
	var tail: Vector3 = fresh[0][0]
	_check("... and fresh under the whole body", tail.z > at.z + 0.2, tail)
	_check("the trail stays short", most < int((SPEED * GhostSlick.LIFE + GhostSlick.LENGTH) / GhostSlick.STEP) + 5, most)
	var aabb := slick.mesh.get_aabb()
	_check("it lies flat on the ground", aabb.size.y < 0.001 and aabb.position.y > 0.0, aabb)
	for i in int(GhostSlick.LIFE / DT) + 2:
		at += Vector3.FORWARD * SPEED * DT
		slick.advance(DT, false, at, Vector3.FORWARD)
	_check("it dries up after the slide", slick.sample_count() == 0 and not slick.visible, slick.sample_count())
	# Uphill it follows the ground.
	for i in 60:
		at += (Vector3.FORWARD + Vector3.UP * 0.3) * SPEED * DT
		slick.advance(DT, true, at, Vector3.FORWARD)
	front = slick._samples[-1][0]
	_check("uphill it follows the slope", absf(front.y - at.y - 0.3 * GhostSlick.REACH) < 0.05, front.y - at.y)
	slick.free()
