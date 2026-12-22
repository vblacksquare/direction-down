extends Node
## The spearman's giant ghost hand on a real server-side World: whom it takes, that they hang in its fist, stunned and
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
	Mods.load_all("server")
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
	_world.set_character(_hero, "spearman")
	_hero.items = (Content.characters["spearman"] as CharacterDef).items.duplicate()
	_hero.recompute_stats()
	_hero.stats.crit_chance = 0.0
	_check_aim()
	_check_grasp()
	_check_spear()
	_check_boss()
	_check_text()
	_check_look()
	print("[test] ghost_grasp: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## The ability itself: it falls where he looks, a moment later.
func _check_aim() -> void:
	_check("he has it", _hero.items.has("ghost_grasp"), true)
	_world.enemies.clear()
	_hero.pitch = -0.6
	var aim := _world.ref_aim(ME)
	var hit := _world.aim_ray(aim.origin, aim.dir, 40.0, ME)
	var e := _enemy("spider", Vector3(hit.position.x, 0.0, hit.position.z) - _at)
	(Content.abilities["ghost_grasp"] as AbilityDef).use.call(_world, ME, 1)
	_check("nobody is held while it falls", _world.enemies.hold_time[e], 0.0)
	_world._run_delayed(GhostGrasp.FALL)
	_check("then he is", _world.enemies.hold_time[e] > 5.0, true)


func _check_grasp() -> void:
	var w := _world.enemies
	w.clear()
	var caught: Array[int] = []
	for k in 10:
		caught.append(_enemy(["spider", "golem", "wisp"][k % 3], Vector3(5.0, 0.0, 0.0).rotated(Vector3.UP, k * 0.6)))
	var out := _enemy("spider", Vector3(7.5, 0.0, 0.0))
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
	var on_foot: Array = [caught[0], caught[1]]
	_check("... and fall", on_foot.all(func(i: int) -> bool:
		return w.pos[i].y - _world.level.height_at(w.pos[i].x, w.pos[i].z) < 1.5), true)


func _check_spear() -> void:
	var w := _world.enemies
	w.clear()
	var caught: Array[int] = []
	for k in 8:
		caught.append(_enemy("spider", Vector3(3.0, 0.0, 0.0).rotated(Vector3.UP, k * 0.7)))
	_seize()
	_step(GhostGrasp.CLOSE + 0.1)
	var full := caught.map(func(i: int) -> float: return w.hp[i])
	var origin: Vector3 = _world.ref_aim(ME).origin
	var way := origin.direction_to(_at + Vector3.UP * GhostGrasp.HEIGHT)
	_hero.yaw = atan2(-way.x, -way.z)
	_hero.pitch = asin(way.y)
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
	for part: String in ["6 м", "5 с", "3 заряда"]:
		_check("the card says: " + part, part in text, true)


func _check_look() -> void:
	var grasp := GhostGrasp.fall(_world, _at, 6.0, 5.0)
	var hand := grasp._hand
	_check("it starts in the sky", _fist(hand).y - _at.y > 25.0, true)
	for k in 60:
		grasp._process(1.0 / 60.0)
	_check("the fist is round them", _fist(hand).distance_to(_at + Vector3.UP * GhostGrasp.HEIGHT) < 0.2, true)
	for k in 330:
		grasp._process(1.0 / 60.0)
	_check("it is still there when they are let go", grasp.is_queued_for_deletion(), false)
	for k in 60:
		grasp._process(1.0 / 60.0)
	_check("then it is gone", grasp.is_queued_for_deletion(), true)


# --- Helpers -------------------------------------------------------------------

func _fist(hand: GhostHand) -> Vector3:
	return hand.global_transform * (GhostHand._made.shaft as Transform3D).origin


func _seize() -> void:
	Content.abilities["ghost_grasp"].use.get_object()._seize(_world, ME, _at)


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
