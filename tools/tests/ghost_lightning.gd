extends Node
## The ghost lightning of the right hand: its shape runs from the hand to the target, it stops at the first enemy
## drawn on its way, stays on a moving hand, and is gone soon after.

const DT := 1.0 / 60.0

var _failed := 0


func _ready() -> void:
	Mods.load_all("client")
	_check_path()
	_check_life()
	_check_enemy()
	print("[ghost_lightning] %s" % ("FAILED: %d" % _failed if _failed else "ok"))
	get_tree().quit(1 if _failed else 0)


func _check(what: String, ok: bool, detail: Variant = "") -> void:
	if not ok:
		_failed += 1
	print("  %s %s %s" % ["ok    " if ok else "FAILED", what, "" if ok else str(detail)])


func _check_path() -> void:
	for to: Vector3 in [Vector3(0.0, 0.0, -0.3), Vector3(3.0, 1.0, -12.0), Vector3(0.0, 80.0, 0.0), Vector3(0.0, -2.0, 0.0)]:
		var points := GhostLightning.path(to)
		_check("%s: from the hand to the target" % to, points[0] == Vector3.ZERO and points[-1] == to)
		var off := 0.0
		for p in points:
			off = maxf(off, (p - to.normalized() * p.dot(to.normalized())).length())
		_check("... with kinks, close to the straight line", off > 0.0 and off < 1.2, off)
		_check("... of a bounded number of points", points.size() <= 2 * GhostLightning.MAX_KINKS, points.size())


func _check_life() -> void:
	var root := Node3D.new()
	add_child(root)
	_check("no bolt to where the hand is", GhostLightning.strike(root, Vector3.ONE, Vector3.ONE) == null)
	var hand := Node3D.new()
	add_child(hand)
	hand.position = Vector3(1.0, 1.5, 0.0)
	var bolt := GhostLightning.strike(root, hand.position, Vector3(0.0, 1.0, -20.0), hand.get_global_position, 0.6)
	var look := bolt.material_override as ShaderMaterial
	_check("the shader compiles", look.shader.get_shader_uniform_list().size() >= 5, look.shader.get_shader_uniform_list().size())
	_check("nothing is out before it strikes", float(look.get_shader_parameter("front")) <= 0.0)
	hand.position.x += 0.5
	bolt._process(GhostLightning.REACH_TIME)
	var splashes := root.get_children().filter(func(n: Node) -> bool: return n is GhostSplash)
	_check("it splashes at the hand and at the target", splashes.size() == 2, splashes.size())
	if splashes.size() == 2:
		_check("... on the skin of the body it hits",
			absf(splashes[1].global_position.distance_to(Vector3(0.0, 1.0, -20.0)) - 0.6) < 0.01, splashes[1].global_position)
	_check("it is at the target in REACH_TIME", float(look.get_shader_parameter("front")) >= 20.0)
	_check("... charged", is_equal_approx(look.get_shader_parameter("charge"), 1.0))
	_check("the near end stays on the hand", (look.get_shader_parameter("pull") as Vector3).is_equal_approx(Vector3(0.5, 0.0, 0.0)))
	hand.free()
	bolt._process(DT)  # the hand may go before the bolt does
	bolt._process(GhostLightning.HOLD + GhostLightning.DRY)
	_check("it dries up", is_equal_approx(look.get_shader_parameter("dry"), 1.0))
	bolt._process(GhostLightning.DROPS_TIME)
	_check("... and is gone", bolt.is_queued_for_deletion())
	root.free()


func _check_enemy() -> void:
	var view := EnemyView.new()
	add_child(view)
	view.setup(false, null)
	var def := EnemyWorld.type_table()[0]
	var middle := Vector3(0.0, def.height * 0.5, 0.0)
	var from := middle + Vector3(0.0, 0.0, 10.0)
	var to := middle + Vector3(0.0, 0.0, -10.0)
	_check("with nobody in the way it goes on to the wall", view.ray_end(from, to).is_equal_approx(to))
	# Standing still, see EnemyView.cur.
	view.cur[3] = [0, 0, Vector3.ZERO, 0.0, 1.0, Vector3.ZERO, 0.0, 0.0, 1.0, 0, 0, 0.0, 0]
	_check("it stops at an enemy", view.ray_end(from, to).is_equal_approx(middle), view.ray_end(from, to))
	_check("... and knows which", view.ray_hit(from, to)[1] == 3 and view.ray_hit(to, to + Vector3.FORWARD)[1] == -1)
	var aside := Vector3(def.radius * 1.2 + 0.1, 0.0, 0.0)
	_check("... but not at one it misses", view.ray_end(from + aside, to + aside).is_equal_approx(to + aside))
	var wide: Array = view.ray_hit(from + aside, to + aside, 0.4)
	_check("... unless the shot is wide: then at its body", wide[1] == 3 and wide[0].distance_to(middle) <= def.radius + 0.001, wide)
	view.free()
