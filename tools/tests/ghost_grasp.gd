extends Node
## The spearman's giant ghost hand on a real server-side World: how its place is chosen, whom it takes, that they hang in its fist, stunned and
## as ghostly as can be, for its time and then fall, that a boss stays where it is, and that the spear goes through all
## of them; and the picture of the hand from the sky to its end. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/ghost_grasp.gd

const ME := {"kind": "player", "id": 1}
const DT := NetConst.PHYS_DT

var _world: World
var _hero: Player
var _at := Vector3.ZERO
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	# A file of its own for the key bindings saved on the way.
	Settings.load_file("user://ghost_grasp_test_%d.cfg" % OS.get_process_id())
	Mods.load_all("server")
	# The checks act on what they spawn at once: nothing here waits for it to come into the world (enemy_appear.gd).
	Hooks.on("enemy.spawned", func(ctx: Dictionary) -> void: ctx.world.enemies.settle(ctx.enemy))
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_at = _world.level.ground_point(_world.rng)
	_hero = _world._create_player(1, "T1", false, _at + Vector3(0.0, 0.0, 12.0))
	_world.set_character(_hero, "navij")
	_hero.items = (Content.characters["navij"] as CharacterDef).items.duplicate()
	_hero.recompute_stats()
	_hero.stats.crit_chance = 0.0
	_check_aim()
	_check_grasp()
	_check_spear()
	_check_boss()
	_check_text()
	_check_look()
	await _check_choice()
	print("[test] ghost_grasp: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	DirAccess.remove_absolute(Settings.path)
	get_tree().quit(1 if _failed > 0 else 0)


## The ability itself: everyone round the place he looks at, a moment later.
func _check_aim() -> void:
	_check("he has it", _hero.items.has("ghost_grasp"), true)
	_world.enemies.clear()
	_look_at(_at)
	var at := _world.zone_point(ME, 40.0)
	_check("the place is where he looks (%.2f m off)" % at.distance_to(_at), at.distance_to(_at) < 1.0, true)
	var round_it: Array[int] = []
	for k in 4:
		round_it.append(_enemy("spider", Vector3(0.0, 0.0, 11.0).rotated(Vector3.UP, k * PI * 0.5)))
	var far := _enemy("spider", Vector3(0.0, 0.0, -17.0))
	_check("an enemy in the way does not matter", _world.zone_point(ME, 40.0), at)
	_world.ready_peers[1] = true  # nobody listening, but events are kept
	_world.events.clear()
	(Content.abilities["ghost_grasp"] as AbilityDef).use.call(_world, ME, 1)
	_check("the hand falls there", _world.events[0], ["grasp", at, 14.0, 5.0, at])
	_check("nobody is held while it falls", round_it.any(func(i: int) -> bool: return _world.enemies.hold_time[i] > 0.0), false)
	_world._run_delayed(GhostGrasp.FALL)
	_check("then all round it are", round_it.all(func(i: int) -> bool: return _world.enemies.hold_time[i] > 5.0), true)
	_check("... but not the one farther off", _world.enemies.hold_time[far], 0.0)
	var told := _world.events.filter(func(x: Array) -> bool: return x[0] == "seized")
	_check("everybody sees them dragged in", [told.size(), told[0][2].size()], [1, 4])
	_world.ready_peers.clear()
	_hero.pitch = 0.2  # over the horizon
	at = _world.zone_point(ME, 40.0)
	var off := Vector2(at.x - _hero.position.x, at.z - _hero.position.z).length()
	_check("looking up it is on the ground, no farther than it reaches (%.1f m)" % off, off < 41.5
		and absf(at.y - _world.level.height_at(at.x, at.z)) < 1.0, true)


## The key shows the circle, the left button uses it there, the right one or the key again puts it away; those clicks
## do not throw the spear.
func _check_choice() -> void:
	InputSetup.apply()
	_world.enemies.clear()
	var p := _world._create_player(7, "Me", true, _at + Vector3(0.0, 0.0, 12.0))
	_world.set_character(p, "navij")
	p.sheet_open = true  # headless the mouse is never captured
	var grasp := Abilities.index_of("ghost_grasp")
	var spear := Abilities.index_of("spear_throw")
	var bolt := Abilities.index_of("hand_bolt")
	var aim := p.zone_aim
	for id: String in ["ghost_grasp", "spear_throw", "hand_bolt"]:
		Binds.set_event(AbilityBinds.action(id), Binds.named((Content.abilities[id] as AbilityDef).bind))
	_check("nothing yet", [await _frame(p), aim.active()], [[], false])
	_check("the key only shows the circle", [await _press(p, "F"), aim.active()], [[], true])
	aim.follow(_world, 7)
	_check("... where it would fall", [aim.visible, aim._mark.material_override.get_shader_parameter("radius") * 2.0, aim.global_position.is_equal_approx(
		_world.zone_point({"kind": "player", "id": 7}, 40.0))], [true, 28.0, true])
	var through := aim._mark.material_override.next_pass as ShaderMaterial
	_check("... and shines through what hides it", ["depth_test_disabled" in through.shader.code,
		through.shader.get_shader_uniform_list().size() > 5], [true, true])
	var place := aim.global_position
	aim.global_position = Vector3.ZERO
	# What only the server has.
	var enemies := _world.enemies
	var lag_comp := _world.lag_comp
	_world.enemies = null
	_world.lag_comp = null
	aim.follow(_world, 7)
	_world.enemies = enemies
	_world.lag_comp = lag_comp
	_check("... on a client too", aim.global_position.is_equal_approx(place), true)
	_check("it stays", [await _frame(p), aim.active()], [[], true])
	_check("the left button uses it, and throws no spear", [await _press(p, "mouse_left", false), aim.active()], [[grasp], false])
	_check("... nor while it is still held", await _frame(p), [])
	await _let_go(p, "mouse_left")
	_check("the next click is the spear's", await _press(p, "mouse_left"), [spear])
	await _press(p, "F")
	_check("the right button puts it away, without a bolt", [await _press(p, "mouse_right"), aim.active()], [[], false])
	_check("the next one is the bolt's", bolt in await _press(p, "mouse_right"), true)
	await _press(p, "F")
	_check("the key again puts it away", [await _press(p, "F"), aim.active()], [[], false])
	p.mana = 0.0
	_check("no mana: no circle", [await _press(p, "F"), aim.active()], [[], false])
	p.mana = 100.0
	await _press(p, "F")
	p.alive = false
	_check("the dead choose nothing", [await _frame(p), aim.active()], [[], false])


## The abilities the next input frame asks for.
func _frame(p: Player) -> Array:
	await get_tree().physics_frame
	return p._sample_input(DT)[NetConst.F_ABILITIES]


func _press(p: Player, button: String, let_go := true) -> Array:
	_send(button, true)  # from inside a physics frame it counts as just pressed in the next one
	await get_tree().physics_frame
	var asked: Array = p._sample_input(DT)[NetConst.F_ABILITIES]
	if let_go:
		await _let_go(p, button)
	return asked


func _let_go(p: Player, button: String) -> void:
	_send(button, false)
	await get_tree().physics_frame
	p._sample_input(DT)
	p._clicked.clear()


func _send(button: String, pressed: bool) -> void:
	var e := Binds.named(button)
	e.set("pressed", pressed)
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _check_grasp() -> void:
	var w := _world.enemies
	w.clear()
	var caught: Array[int] = []
	for k in 10:
		caught.append(_enemy(["spider", "golem", "wisp"][k % 3], Vector3(5.0, 0.0, 0.0).rotated(Vector3.UP, k * 0.6)))
	var out := _enemy("spider", Vector3(14.8, 0.0, 0.0))
	var hp := w.hp[caught[0]]
	_seize()
	_check("all are as ghostly as can be", caught.map(func(i: int) -> int: return _stacks(i, "ghostly")), _all(10, 3))
	_check("it does no damage", w.hp[caught[0]], hp)
	_check("the one outside is left alone", [w.hold_time[out], _stacks(out, "ghostly")], [0.0, 0])
	_step(GhostGrasp.CLOSE + 0.1)
	var middle := _at + Vector3.UP * GhostGrasp.HEIGHT
	_check("all are in the fist", caught.all(func(i: int) -> bool: return w.center_of(i).distance_to(middle) < 1.0), true)
	_check("... stunned", caught.all(func(i: int) -> bool: return w.fx_stun[i] == 1), true)
	var place := w.pos[caught[1]]
	_step(4.7)
	_check("they hang there for five seconds", w.pos[caught[1]].distance_to(place) < 0.01, true)
	_step(0.4)
	_check("then they are let go", caught.all(func(i: int) -> bool: return w.fx_stun[i] == 0 and w.hold_time[i] <= 0.0), true)
	_step(1.5)
	# To the ground or onto the back of another who has.
	var on_foot: Array = [caught[0], caught[1]]
	_check("... and fall", on_foot.all(func(i: int) -> bool:
		return w.pos[i].y - _world.level.height_at(w.pos[i].x, w.pos[i].z) < 3.0), true)


func _check_spear() -> void:
	var w := _world.enemies
	w.clear()
	var caught: Array[int] = []
	for k in 8:
		caught.append(_enemy("spider", Vector3(3.0, 0.0, 0.0).rotated(Vector3.UP, k * 0.7)))
	_seize()
	_step(GhostGrasp.CLOSE + 0.1)
	var full := caught.map(func(i: int) -> float: return w.hp[i])
	_look_at(_at + Vector3.UP * GhostGrasp.HEIGHT)
	var ability: AbilityDef = Content.abilities["spear_throw"]
	Weapons.use(_world, ME, ability)
	for k in 90:
		_world._run_delayed(DT)
		_world.thrown.step(DT)
	var hurt := range(8).filter(func(k: int) -> bool: return w.hp[caught[k]] < full[k])
	_check("one spear through the fist meets all of them", hurt.size(), 8)


func _check_boss() -> void:
	var w := _world.enemies
	w.clear()
	var id := ""
	for def: EnemyDef in Content.enemies.values():
		if not def.boss.is_empty():
			id = def.id
	var boss := _enemy(id, Vector3.ZERO)
	_seize()
	_check("a boss stays free", [w.hold_time[boss], w.fx_stun[boss]], [0.0, 0])
	_check("... but turns ghostly", _stacks(boss, "ghostly"), 3)


func _check_text() -> void:
	var text := Describe.item(Content.items["ghost_grasp"], 1)
	for part: String in ["14 м", "5 с", "все заряды призрачности"]:
		_check("the card says: " + part, part in text, true)


func _check_look() -> void:
	var grasp := GhostGrasp.fall(_world, _at, 14.0, 5.0, null, _at + Vector3(0.0, 0.0, 9.0))
	var hand := grasp._hand
	# The renderer adds the glow of a decal without its alpha: past the rim it has to be black.
	var glow := (grasp._mark.texture_emission as GradientTexture2D).gradient
	_check("the ring glows round, not square", [glow.sample(1.0).v, glow.sample(0.93).v > 0.5], [0.0, true])
	_check("no blaze over the space inside it", hand._look.get_shader_parameter("surge"), null)
	# From wherever one looks, the galaxy lies as in the hero seen from behind: the way to the eye is +Z of the sky.
	var level := true
	for k in 8:
		var to_eye := Vector3(0.0, 0.0, 20.0).rotated(Vector3.UP, k * TAU / 8.0)
		hand.turn_sky(hand.global_position + to_eye)
		var turned: Basis = hand._look.get_shader_parameter("sky_turn")
		var seen := turned * (hand.global_basis.orthonormalized().inverse() * to_eye.normalized())
		level = level and seen.is_equal_approx(Vector3.BACK)
	_check("the space inside it is turned to the viewer", level, true)
	_check("it starts in the sky", _fist(hand).y - _at.y > 25.0, true)
	for k in 30:
		grasp._process(1.0 / 60.0)
	_check("the ring is all the way out", [grasp._mark.size.x, grasp._mark.position], [28.0, Vector3(0.0, 0.0, 9.0)])
	for k in 30:
		grasp._process(1.0 / 60.0)
	_check("... and drawn in under the fist", grasp._mark.visible, false)
	_check("the fist is round them", _fist(hand).distance_to(_at + Vector3.UP * GhostGrasp.HEIGHT) < 0.2, true)
	var before := _world.find_children("*", "GhostLightning", true, false).size()
	for k in 330:
		grasp._process(1.0 / 60.0)
	_check("lightning runs from it", _world.find_children("*", "GhostLightning", true, false).size() > before + 5, true)
	_check("it is still there when they are let go", grasp.is_queued_for_deletion(), false)
	for k in 60:
		grasp._process(1.0 / 60.0)
	_check("then it is gone", grasp.is_queued_for_deletion(), true)


# --- Helpers -------------------------------------------------------------------

func _fist(hand: GhostHand) -> Vector3:
	return hand.global_transform * (GhostHand._made.shaft as Transform3D).origin


func _seize() -> void:
	Content.abilities["ghost_grasp"].use.get_object()._seize(_world, ME, _at, 14.0, 5.0)


## The aim starts beside him and turns with him: a few rounds settle it.
func _look_at(to: Vector3) -> void:
	for k in 4:
		var way: Vector3 = (_world.ref_aim(ME).origin as Vector3).direction_to(to)
		_hero.yaw = atan2(-way.x, -way.z)
		_hero.pitch = asin(way.y)


func _step(seconds: float) -> void:
	for k in roundi(seconds / DT):
		_world.enemies.step(DT)


func _stacks(slot: int, effect: String) -> int:
	return Effects.stacks(_world, {"kind": "enemy", "id": slot}, effect)


func _all(n: int, value: int) -> Array:
	var out := []
	out.resize(n)
	out.fill(value)
	return out


func _enemy(id: String, off: Vector3) -> int:
	return _world.enemies.spawn(id, _at + off, {}, 250.0)


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
