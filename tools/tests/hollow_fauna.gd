extends Node
## The creatures of the Hollow: the hanger waits (folded where there is no vault), drops or rouses into a ring shown
## beforehand and walks; the listener goes for who ran or struck, not for who stands or creeps, and cries to the others.
## Neither stays put for ever: a wait that somebody calls off lets go, and a long silence sends the listener out.
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/hollow_fauna.gd

const HOLLOW := ["hollow_hanger", "hollow_listener"]
const SEED := 2
const DT := 1.0 / 30.0

var _world: World
var _p: Player
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("client")
	Hooks.on("level.choose", func(ctx: Dictionary) -> void: ctx.seed = SEED)
	_world = World.new()
	_world.name = "World"
	add_child(_world)
	_world.setup_server(SEED)
	_world.set_physics_process(false)
	_world.set_process(false)
	_world.set_rule("enemy_mood_time", 0.0, "test")


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	set_physics_process(false)
	_check("the mods have no problems", Mods.check(), [] as Array[String])
	_p = _world._create_player(1, "T1", false, Vector3(0.0, 0.1, 0.0))
	_p.set_process(false)
	_p.set_physics_process(false)
	_check_registry()
	_check_hanger()
	_check_called_off()
	_check_listener()
	_check_long_silence()
	print("[test] hollow_fauna: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_registry() -> void:
	for id: String in HOLLOW:
		var def: EnemyDef = Content.enemies.get(id)
		_check(id + " is a creature with a model, a name and a line", [def != null and def.faction == "fauna",
			def != null and ResourceLoader.exists(def.model), tr("ENEMY_" + id.to_upper()) != "ENEMY_" + id.to_upper(),
			tr("ENEMY_%s_LORE" % id.to_upper()) != "ENEMY_%s_LORE" % id.to_upper()], [true, true, true, true])
	_check("they live on the Hollow", HOLLOW.filter(func(id: String) -> bool:
		return Fauna.of("hollow").get(id, 0.0) > 0.0), HOLLOW)
	_check("their clips are in the models", [_clips("hollow_hanger", ["idle", "move", "attack", "appear", "lurk",
		"lurk_loop", "rouse", "hang", "hang_loop", "drop"]), _clips("hollow_listener", ["idle", "move", "attack",
		"appear", "maul", "cry"])], [[], []])
	_check("the effect and the captions have texts", ["EFFECT_HOLLOW_ROUSED_NAME", "CAPTION_HOLLOW_CREAK",
		"CAPTION_HOLLOW_FALL", "CAPTION_HOLLOW_CRY", "CAPTION_HOLLOW_HEAVE"].filter(
		func(k: String) -> bool: return tr(k) == k), [])


## Which of `wanted` the model of `id` has no clip for.
func _clips(id: String, wanted: Array) -> Array:
	var path: String = Content.enemies[id].model.get_basename() + ".anim.json"
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	return wanted.filter(func(c: String) -> bool: return not (data.clips as Dictionary).has(c))


func _spawn(id: String, at: Vector3) -> int:
	var i := _world.enemies.spawn(id, at)
	_world.enemies.appearing[i] = 0.0
	return i


func _clear() -> void:
	_world.enemy_attacks.casts.clear()
	_world.enemies.clear()


func _step(seconds: float) -> void:
	for n in ceili(seconds / DT):
		_world.run_time += DT
		_world._run_delayed(DT)
		_world.enemies.step(DT)
		_world.enemy_attacks.step(DT)


func _ground(x: float, z: float) -> Vector3:
	return Vector3(x, _world.level.height_at(x, z), z)


func _put_player(at: Vector3) -> void:
	_p.position = at
	_p.velocity = Vector3.ZERO
	_p.motor["crouching"] = false
	_p.hp = _p.stats["max_health"]


func _casting(attack: String) -> bool:
	return _world.enemy_attacks.casts.any(func(c: Dictionary) -> bool: return c.def.id == attack)


func _check_hanger() -> void:
	var e := _world.enemies
	_put_player(_ground(0.0, 0.0))
	var i := _spawn("hollow_hanger", _ground(18.0, 0.0))
	var home := e.pos[i]
	_step(2.0)
	_check("far from everybody it folds on the floor and waits", [_casting("hollow_lurk"),
		e.pos[i].distance_to(home) < 0.5], [true, true])
	_put_player(e.pos[i] + Vector3(2.5, 0.0, 0.0))
	_p.position.y = _world.level.height_at(_p.position.x, _p.position.z)
	_step(0.2)
	_check("somebody beside it rouses it, with a ring first", [_casting("hollow_rouse"),
		_p.hp == _p.stats["max_health"]], [true, true])
	var hp := _p.hp
	_step(1.0)
	_check("who stays in the ring is struck", _p.hp < hp, true)
	_step(1.0)
	_put_player(e.pos[i] + Vector3(10.0, 0.0, 0.0))
	var from := e.pos[i]
	_step(1.5)
	_check("then it walks after them", e.pos[i].distance_to(from) > 1.0, true)
	_clear()
	# The fall from a vault, as the planet with caves makes it: hung by hand, since this level has no vault.
	_put_player(_ground(0.0, 0.0))
	i = _spawn("hollow_hanger", _ground(18.0, 0.0))
	var fauna: Object = Content.enemies["hollow_hanger"].behavior.get_object()
	_world.enemy_attacks.cast(Content.enemy_attacks["hollow_hang"], i, e.pos[i])
	e.memories[i].since = _world.run_time
	var roof: float = e.pos[i].y + 9.0
	fauna.call("_go_up", _world, i, roof)
	_step(1.5)
	_check("it hangs under the vault", [e.pos[i].y > roof - 2.5, _casting("hollow_hang")], [true, true])
	var under := _ground(e.pos[i].x + 1.0, e.pos[i].z)
	_put_player(under)
	_step(0.2)
	_check("somebody under it: the ring is shown on the ground", [_casting("hollow_drop"),
		absf((_world.enemy_attacks.casts[-1].telegraph.points[0] as Vector3).y - under.y) < 1.0], [true, true])
	hp = _p.hp
	_step(1.4)
	_check("it falls into the ring and strikes who stayed", [absf(e.pos[i].y - _world.level.height_at(e.pos[i].x,
		e.pos[i].z)) < 0.6, _p.hp < hp], [true, true])
	_clear()


## The fight that ends calls every attack off, the waits too (BossFight._quiet_down): the hanger must not stay in them.
func _check_called_off() -> void:
	var e := _world.enemies
	var fauna: Object = Content.enemies["hollow_hanger"].behavior.get_object()
	for hung: float in [1.5, 0.1]:
		_put_player(_ground(0.0, 0.0))
		var i := _spawn("hollow_hanger", _ground(18.0, 0.0))
		_world.enemy_attacks.cast(Content.enemy_attacks["hollow_hang"], i, e.pos[i])
		e.memories[i].since = _world.run_time
		fauna.call("_go_up", _world, i, e.pos[i].y + 9.0)
		_step(hung)
		_world.enemy_attacks.end_casts()
		_step(2.0)
		var name := "called off %.1f s into its way up" % hung
		_check(name + ": it is on the ground", [e.pos[i].y - _world.level.height_at(e.pos[i].x, e.pos[i].z) < 0.6,
			e.hold_time[i] > 0.0], [true, false])
		var from := e.pos[i]
		_step(1.5)
		_check(name + ": and walks", e.pos[i].distance_to(from) > 1.0, true)
		_clear()
	_put_player(_ground(0.0, 0.0))
	var lurker := _spawn("hollow_hanger", _ground(18.0, 0.0))
	_step(1.5)
	_check("it lurks", _casting("hollow_lurk"), true)
	_world.enemy_attacks.end_casts()
	var from := e.pos[lurker]
	_step(3.0)
	_check("a lurk that is called off lets it walk", e.pos[lurker].distance_to(from) > 1.0, true)
	_clear()


## Who stands still is let be for a while, not for good: a wave has to end.
func _check_long_silence() -> void:
	var e := _world.enemies
	_put_player(_ground(0.0, 0.0))
	var i := _spawn("hollow_listener", _ground(14.0, 0.0))
	var home := e.pos[i]
	_step(10.0)
	_check("ten seconds of silence: it still stands", e.pos[i].distance_to(home) < 0.5, true)
	var hp := _p.hp
	_step(12.0)
	_check("a long silence: it finds who stands still and strikes", [e.pos[i].distance_to(_p.position) < 4.0,
		_p.hp < hp], [true, true])
	_clear()


func _check_listener() -> void:
	var e := _world.enemies
	_put_player(_ground(0.0, 0.0))
	var i := _spawn("hollow_listener", _ground(14.0, 0.0))
	var home := e.pos[i]
	_step(2.0)
	_check("it does not notice who stands still", e.pos[i].distance_to(home) < 0.5, true)
	_p.velocity = Vector3(0.0, 0.0, 6.0)
	_p.motor["crouching"] = true
	_step(1.0)
	_check("nor who creeps", e.pos[i].distance_to(home) < 0.5, true)
	_p.motor["crouching"] = false
	var other := _spawn("hollow_listener", _ground(14.0, 12.0))
	var hanger := _spawn("hollow_hanger", _ground(20.0, -6.0))
	e.memories[other].quiet = 60.0  # long in silence, and still it keeps what it is told
	_step(0.2)
	_check("a runner is heard: it cries", _casting("hollow_cry"), true)
	_p.velocity = Vector3.ZERO
	_step(1.2)
	_check("the others are roused and know where", [e.memories[other].has("at"),
		e.effect_stacks(other, Effects.index_of("hollow_roused")) > 0,
		e.effect_stacks(hanger, Effects.index_of("hollow_roused")) > 0], [true, true, true])
	_step(1.5)
	_check("it goes where it heard them", e.pos[i].distance_to(_p.position) < home.distance_to(_p.position) - 3.0,
		true)
	_clear()
	_put_player(_ground(0.0, 0.0))
	i = _spawn("hollow_listener", _ground(2.6, 0.0))
	_step(1.0)
	var hp := _p.hp
	_check("near and still, it is let be", [_casting("hollow_maul"), _p.hp], [false, hp])
	Hooks.emit("ability.used", {"world": _world, "caster": {"kind": "player", "id": 1}, "ability": "", "stacks": 1})
	_step(0.2)
	_check("a blow struck near it brings both arms down", _casting("hollow_maul"), true)
	_step(1.0)
	_check("and they hit", _p.hp < hp, true)
	_clear()


func _check(what: String, got: Variant, want: Variant) -> void:
	if got == want:
		print("[test]   ok: %s" % what)
	else:
		_failed += 1
		print("[test] FAIL: %s: got %s, want %s" % [what, got, want])
