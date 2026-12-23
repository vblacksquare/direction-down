extends Node
## The newcomer's hints (FirstHints): each appears when first needed, names the key or the pad's button, goes once
## the thing was done, stays gone through the profile, can be switched off, and mods add their own. Exits with
## code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/first_hints.gd

var _world: World
var _me: Player
var _hud: Hud
var _frames := 0
var _failed := 0
var _path := "user://first_hints_test_%d.cfg" % OS.get_process_id()
var _profile := "user://first_hints_test_%d.json" % OS.get_process_id()


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Settings.load_file(_path)
	Profile.load_file(_profile)
	UiTheme.install()
	InputSetup.apply()
	Mods.load_all("client")
	InputSetup.apply_mods()
	TestPad.plug()
	Gamepad.ensure_added(self)
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames == 3:
		set_physics_process(false)
		_run()


func _run() -> void:
	Net.accepted_peers[1] = "Me"
	_me = _world._create_player(1, "Me", true, _world.level.player_spawn_point(_world.rng))
	_world.set_character(_me, "spearman")
	_world.local_player = _me
	_me.hp = _me.stats["max_health"]
	# A server's world has no boss view of its own.
	_world.boss_view = BossView.new()
	_world.boss_view.world = _world
	_hud = Hud.new()
	add_child(_hud)
	_hud.world = _world
	_world.hud = _hud
	var hints: FirstHints = _hud.part("first_hints").control

	# Walking.
	TestPad.key(KEY_Z)
	await _drawn()
	_check("the first hint is about walking", hints.current, "move")
	_check("... naming the keys", hints._label.text.contains("W A S D") and hints.visible, true)
	TestPad.tap(JOY_BUTTON_Y)
	await _drawn()
	_check("... the pad's stick and button once a pad is used",
			[hints._label.text.contains(tr("PAD_STICK_LEFT")), hints._label.text.contains("W A S D")], [true, false])
	var stats := _me.stats.duplicate()
	_me.stats.jump_height = 0.0
	_me.stats.extra_jumps = 0.0
	await _drawn()
	_check("... and no jump in a run without one", hints._label.text, tr("HINT_MOVE_GROUNDED") % tr("PAD_STICK_LEFT"))
	_me.stats = stats
	_me.position += Vector3(8.0, 0.0, 0.0)
	await _drawn()
	_check("walking does away with it", [Profile.hint_done("move"), hints.current != "move"], [true, true])

	# Abilities: with an enemy about. No frame passes while the made up enemy is there: it is only a position.
	_world.enemy_view = EnemyView.new()
	_world.add_child(_world.enemy_view)
	_world.enemy_view.setup(false, _world.level)
	_world.enemy_view.cur[0] = [0, 0, _me.position + Vector3(6.0, 0.0, 0.0), 0.0]
	hints.update(_world, _me, false, 0.1)
	_check("an enemy near: about the abilities", hints.current, "abilities")
	_check("... each with its button", hints._label.text.contains(AbilityBinds.key_text("spear_throw")), true)
	TestPad.button(JOY_BUTTON_Y, true)
	hints.update(_world, _me, false, 0.1)
	_check("using one does away with it", Profile.hint_done("abilities"), true)
	TestPad.button(JOY_BUTTON_Y, false)
	_world.enemy_view.cur.clear()

	# A chest.
	var chest := _chest()
	_me.position = chest.pos + Vector3(1.0, 0.0, 0.0)
	await _drawn()
	_check("at a chest, about opening it", hints.current, "chest")
	_check("... with the pad's button", hints._label.text.contains(Binds.hint("interact")), true)
	TestPad.button(JOY_BUTTON_X, true)
	await _drawn()
	TestPad.button(JOY_BUTTON_X, false)
	_check("interacting there does away with it", Profile.hint_done("chest"), true)
	_me.position += Vector3(40.0, 0.0, 0.0)

	# The sheet.
	_world.give_item(_me, "armor_plate")
	await _drawn()
	_check("with a first item, about the sheet", hints.current, "sheet")
	TestPad.button(JOY_BUTTON_BACK, true)
	await _drawn()
	TestPad.button(JOY_BUTTON_BACK, false)
	await _drawn()
	_check("opening it does away with it", [Profile.hint_done("sheet"), hints.visible], [true, false])
	TestPad.tap(JOY_BUTTON_B)
	await _drawn()
	_me.sheet_open = false

	# Switched off.
	_world.run_time = 120.0
	Settings.values.hints = false
	await _drawn()
	_check("switched off, nothing is told", [hints.current, hints.visible], ["", false])
	Settings.values.hints = true

	# The boss point, left alone for a while and told of again.
	await _drawn()
	_check("after a while, about the boss point", hints.current, "boss")
	hints.update(_world, _me, false, FirstHints.STAYS + 1.0)
	_check("not acted on, it leaves", hints.current, "")
	hints.update(_world, _me, false, 1.0)
	_check("... for a while", hints.current, "")
	hints.update(_world, _me, false, FirstHints.AWAY)
	_check("... and comes back", hints.current, "boss")
	_world.boss_view.state.stage = "fight"
	await _drawn()
	_check("waking the boss does away with it", Profile.hint_done("boss"), true)

	# A mod's own, and the hook.
	var api := ModApi.new(ModInfo.new())
	api.hint({"id": "test_hint", "order": 1, "text_key": "HINT_SHEET", "actions": ["stat_sheet"],
		"when": func(_w: World, _p: Player, _s: Dictionary) -> bool: return true})
	var calm := func(ctx: Dictionary) -> void:
		if ctx.id == "test_hint":
			ctx.cancel = true
	Hooks.on("hint.show", calm)
	await _drawn()
	_check("a hook can stop a hint", hints.current != "test_hint", true)
	Hooks.off("hint.show", calm)
	hints.update(_world, _me, false, FirstHints.AWAY)
	hints.update(_world, _me, false, 0.1)
	_check("a mod's hint shows", hints.current, "test_hint")

	# Remembered.
	Profile.load_file(_profile)
	_check("what was done is remembered in the profile",
			["move", "abilities", "chest", "sheet", "boss"].all(Profile.hint_done), true)
	_check("... and what was not is not", Profile.hint_done("test_hint"), false)

	_hud.queue_free()
	var view := _world.boss_view
	_world.boss_view = null
	view.free()
	for path: String in [_path, _profile, _profile + ".bak"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	if _failed == 0:
		print("[test] first_hints: ok")
	else:
		print("[test] first_hints: %d failed" % _failed)
	get_tree().quit(1 if _failed > 0 else 0)


func _chest() -> Dictionary:
	for o: Dictionary in _world.objects.list.values():
		if MapObjects.def_of(o).cost > 0.0:
			return o
	return {}


func _drawn() -> void:
	await get_tree().process_frame
	await get_tree().process_frame


func _check(what: String, got: Variant, want: Variant) -> void:
	if typeof(got) != typeof(want) or got != want:
		_failed += 1
		print("[test] first_hints: %s: got %s, want %s" % [what, got, want])
