extends Node
## mods_src/example_bellringer on a server World: the hero and what he starts with, the fall of the bell out of a
## jump and the blow it strikes, and the Great Toll that changes the match's rules for a while. Exits with code 1 if
## a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/example_bellringer.gd

const DT := 1.0 / 60.0
const SLAM := "example_bellringer_slam"

var _world: World
var _p: Player
var _mod: ModBase
var _frames := 0
var _seq := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("server")
	Mods._activate(ModInfo.from_file("res://mods_src/example_bellringer/mod.json"))
	_mod = Mods._instances.back()
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)
	_world.invulnerable = true


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames == 3:
		_run()


func _run() -> void:
	_check("the mod loaded without problems",
		(Mods.problems + ModCheck.run([])).filter(func(t: String) -> bool: return "example_bellringer" in t), [])
	_p = _world._create_player(1, "T1", false, Vector3(0.0, 0.5, 0.0))
	_world.set_character(_p, "example_bellringer")
	_step(90)
	_check("he starts with the tuning rod and the clapper",
		[_p.items.get("example_bellringer_tuning_rod", 0), _p.items.get("example_bellringer_clapper", 0)], [1, 1])
	_check("... and a body of his own", [_p.stats.get("max_health"), _p.stats.get("move_speed")], [140.0, 4.6])
	await _check_slam()
	await _check_toll()
	print("[test] example_bellringer: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_slam() -> void:
	_step(30, 0)
	_check("he stands on the floor", _p.motor.grounded, true)
	_press(NetConst.BTN_JUMP)
	_step(15, 0)
	_check("he is in the air", _p.motor.grounded, false)
	var walker := _world.enemies.spawn("golem", _p.position * Vector3(1.0, 0.0, 1.0) + Vector3(2.0, 0.1, 0.0), {}, 50.0)
	var health: float = _world.enemies.hp[walker]
	_press(ActionDef.bit(SLAM))
	_check("the key drops him like the bell", [_p.motor.bell_falling, _p.velocity.y], [true, -26.0])
	_step(40, 0)
	_check("... until he lands", [_p.motor.grounded, _p.motor.bell_falling, _p.motor.bell_slams], [true, false, 1])
	_check("the landing strikes what is near", _world.enemies.hp[walker] < health, true)
	_press(ActionDef.bit(SLAM))
	_step(30, 0)
	_check("on the ground the key does nothing", _p.motor.bell_slams, 1)


func _check_toll() -> void:
	_p.mana = 120.0
	var barrier := Barriers.amount(_world, {"kind": "player", "id": 1})
	_mod._ring(_world, {"kind": "player", "id": 1}, 1)
	_step(2)
	_check("the toll turns the match's dials", [Dials.of("enemy_time"), Dials.of("gravity"), Dials.of("revive_time")],
		[0.55, 0.55, 1.0])
	_check("... shields the party", Barriers.amount(_world, {"kind": "player", "id": 1}) - barrier, 60.0)
	# The mod's timer counts the run's clock once a physics frame.
	for i in 9 * 60:
		_step(1)
		await get_tree().physics_frame
	_check("... and ends", [Dials.of("enemy_time"), Dials.of("gravity"), Dials.of("revive_time") > 1.0],
		[1.0, 1.0, true])


## One input frame with `buttons` down, run at once.
func _press(buttons: int) -> void:
	_seq += 1
	_p.receive_input([[_seq, 0.0, 0.0, 0.0, 0.0, buttons, [], 0]])
	_step(1)


## `ticks` server ticks; `buttons` 0 sends an empty frame for each, so nothing stays held.
func _step(ticks: int, buttons: int = -1) -> void:
	for n in ticks:
		if buttons >= 0:
			_seq += 1
			_p.receive_input([[_seq, 0.0, 0.0, 0.0, 0.0, buttons, [], 0]])
		_world._server_tick(DT)


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
