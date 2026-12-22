extends Node
## Flames on burning bodies: the effect records tell a burning enemy whatever tints it, one MultiMesh
## instance per burning enemy or player carries its tongues, and the particle amount, the effects slider and
## a busy fight thin them out. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/flames.gd

var _world: World
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("server")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	# Ticked by hand.
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_run()
	print("[test] flames: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _run() -> void:
	Settings.values = Settings.defaults()
	EffectLoad.reset()
	var e := _world.enemies
	var at := Vector3(3.0, 0.0, 0.0)
	var slot := e.spawn("spider", at, {}, 1.0)
	var cold := e.spawn("spider", at + Vector3(2.0, 0.0, 0.0), {}, 1.0)
	var burning := {"kind": "enemy", "id": slot}
	Effects.apply(_world, {"kind": "none"}, burning, "burn")
	Effects.apply(_world, {"kind": "none"}, burning, "freeze")
	Effects.apply(_world, {"kind": "none"}, {"kind": "enemy", "id": cold}, "slow")
	var records := e.encode_effects()
	_check("the record tells it burns under a stronger tint", [records[3] & 0x7F, records[3] & 0x80],
		[Effects.index_of("freeze"), 0x80])
	# Its two effects make the first record longer.
	_check("... and not that others do", records[EnemyWorld.EFFECT_HEADER + 4 + 3], Effects.index_of("slow"))

	# The client side of the same two enemies.
	var view := EnemyView.new()
	_world.enemy_view = view
	_world.add_child(view)
	view.setup(true, _world.level)
	for s: int in [slot, cold]:
		var p := e.center_of(s)
		view.cur[s] = [e.gen[s], e.etype[s], p, 0.0, 1.0, p, 0.0, 0.0, 1.0, 1, 0, 0.0, 0]
	view.set_effects(records, 0, EnemyWorld.MAX_SLOT)
	view._process(0.016)
	_check("the view lists the burning enemy only", view.burning.map(func(b: Array) -> int: return b[3]), [slot])
	_check("... its flames in the burn's colour, not the tint's", view.burning[0][4],
		(Content.effects["burn"] as EffectDef).color)

	var flames := Flames.new()
	flames.world = _world
	_world.add_child(flames)
	var instances := func() -> int:
		flames._process(0.016)
		return flames.multimesh.visible_instance_count
	_check("one instance for the burning enemy", instances.call(), 1)
	var full := flames.shown
	_check("... with a body's tongues or more", full >= Flames.PER_BODY, true)

	Settings.values.particle_amount = 0.35
	instances.call()
	_check("a lower particle amount: fewer tongues", flames.shown > 0 and flames.shown < full, true)
	Settings.values.particle_amount = 1.0
	Settings.values.effects_intensity = 0.0
	_check("no flames with the effects slider at zero", instances.call(), 0)
	Settings.values.effects_intensity = 1.0
	EffectLoad.level = EffectLoad.FLOOR
	instances.call()
	_check("a busy fight thins them", flames.shown > 0 and flames.shown < full, true)
	EffectLoad.focus = view.burning[0][0].origin
	instances.call()
	_check("... but not next to the watched player", flames.shown, full)
	EffectLoad.reset()

	var me := _world._create_player(7, "Me", false, Vector3(8.0, 0.0, 0.0))
	_world.set_character(me, "")
	Effects.apply(_world, {"kind": "none"}, {"kind": "player", "id": 7}, "burn")
	_check("a burning player has flames too", instances.call(), 2)
	me.alive = false
	_check("... not a dead one", instances.call(), 1)
	view.set_effects(PackedByteArray(), 0, EnemyWorld.MAX_SLOT)
	view._process(0.016)
	_check("they go out with the fire", instances.call(), 0)


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
