extends Node
## Where the client's screens meet: the character sheet under the in-game menu and the end screen, settings
## closed by the screen beneath them going away, a character only looked at in the lobby, damage numbers
## left behind by a match, key hints after rebinding, a packed mod's icon. Exits with code 1 if a check
## fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/screens.gd

var _world: World
var _frames := 0
var _failed := 0
## Tests run in parallel: temporary files are named after the process.
var _path := "user://screens_test_%d.cfg" % OS.get_process_id()


func _ready() -> void:
	TranslationServer.set_locale("ru")
	UiTheme.install()
	InputSetup.apply()
	Mods.load_all("client")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	# Ticked by hand.
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames == 3:
		set_physics_process(false)
		_run()


func _run() -> void:
	await _check_sheet()
	await _check_levels()
	await _check_settings_saved()
	await _check_looked_at_character()
	await _check_damage_numbers()
	_check_key_hints()
	_check_packed_icon()
	await _check_full_bars()
	await _check_mod_warning()
	_check_packed_model()
	_remove(_path)
	print("[test] screens: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## The sheet is for the match: it neither shows nor takes input under the in-game menu or the end screen.
func _check_sheet() -> void:
	Net.accepted_peers[1] = "Me"
	var me := _world._create_player(1, "Me", true, _world.level.player_spawn_point(_world.rng))
	_world.set_character(me, "")
	_world.give_item(me, "armor_plate")
	me.hp = me.stats["max_health"]
	_world.local_player = me
	var hud := Hud.new()
	add_child(hud)
	hud.world = _world
	var dropped: Array = []
	hud._sheet.drop_requested.connect(func(id: String) -> void: dropped.append(id))
	var drop := InputEventAction.new()
	drop.action = "drop_item"
	drop.pressed = true
	Input.action_press("stat_sheet")
	await get_tree().process_frame
	hud._process(0.016)
	_check("held Tab shows the sheet", hud._sheet.visible, true)
	_check("... with the drop hint", hud._sheet._drop_hint.visible, true)
	hud._sheet.select(hud._sheet._shown.find("armor_plate"))
	hud._sheet._input(drop)
	_check("... and G asks to drop", dropped, ["armor_plate"])
	dropped.clear()
	me.alive = false
	hud._sheet.visible = false
	hud._process(0.016)
	_check("a spectator has nothing to drop", [hud._sheet.visible, hud._sheet._drop_hint.visible], [true, false])
	me.alive = true
	hud.menu_open = true
	hud._process(0.016)
	hud._sheet._input(drop)
	_check("not under the in-game menu", [hud._sheet.visible, dropped], [false, []])
	hud.menu_open = false
	_world.run_over = true
	hud._process(0.016)
	hud._sheet._input(drop)
	_check("not under the end screen", [hud._sheet.visible, dropped], [false, []])
	_world.run_over = false
	Input.action_release("stat_sheet")
	remove_child(hud)
	hud.queue_free()


## Abilities show their level; with the sheet open the cursor finds what the next one improves.
func _check_levels() -> void:
	var me: Player = _world.players[1]
	var spear: AbilityDef = Content.abilities["spear_throw"]
	_world.set_character(me, "")
	_world.give_item(me, "spear")
	_world.local_player = me
	var hud := Hud.new()
	add_child(hud)
	hud.world = _world
	hud.refresh_items()
	Input.action_press("stat_sheet")
	hud._process(0.016)
	for i in 3:
		await get_tree().process_frame
	_check("two copies are level 2 on the HUD", [hud._slots["spear_throw"]._level, hud._slots["dash"]._level], ["Ур. 2", "Ур. 1"])
	_check("the hero knows the sheet has the mouse", me.sheet_open, true)
	var titles: Array = hud._sheet._tips.values().map(func(t: Dictionary) -> String: return "%s %d" % [t.title, t.level])
	titles.sort()
	_check("the sheet lists every innate skill with its level", titles, ["Бег 1", "Бросок копья 2", "Призрачная молния 1",
		"Призрачность 1", "Призрачный прилив 1",
		"Прыжок 1", "Скольжение 1", "Стрейф 1"])
	var over := func(id: String) -> Dictionary: return hud.tip_at(me, hud._slots[id].get_global_rect().get_center())
	_check("over the strafe: one more charge", Array(over.call("dash").get("upgrades", [])), ["Зарядов: 1 → 2 (+1 за уровень)"])
	var entry: Control = hud._sheet._tips.keys()[0]
	_check("over an entry of the sheet: its tip", hud.tip_at(me, entry.get_global_rect().get_center()), hud._sheet._tips[entry])
	_check("over nothing: none", hud.tip_at(me, Vector2(2, 2)), {})
	hud._tip.point(AbilityTip.of_ability(Content.abilities["hand_bolt"], me.items), Vector2(5000, 5000))
	_check("no upgrades yet: the tip says so", hud._tip._lines.text, "Улучшения пока не заданы.")
	await get_tree().process_frame
	_check("the tip stays on the screen", hud.get_viewport().get_visible_rect().grow(1.0).encloses(hud._tip.get_global_rect()), true)
	spear.upgrades = ItemDef.read_values({"damage": [50, 5], "stun": [1.0, 0.1, "UNIT_SECONDS"]})
	_check("upgrades show the numbers at this level and the next", Array(Describe.ability_upgrades(spear, me.items)),
		["Урон: 55 → 60 (+5 за уровень)", "stun: 1.1 с → 1.2 с (+0.1 с за уровень)", "Зарядов: 2 → 3 (+1 за уровень)"])
	_check("... the ones the ability reads", spear.upgrade("damage", 1000), 5045.0)
	spear.upgrades = {}
	Input.action_release("stat_sheet")
	hud._process(0.016)
	_check("closed: no tip, the mouse is the hero's", [hud._tip.visible, me.sheet_open], [false, false])
	remove_child(hud)
	hud.queue_free()


## A run that starts, or a server that goes away, takes the settings page with it: what was changed stays.
func _check_settings_saved() -> void:
	_remove(_path)
	Settings.load_file(_path)
	var screen := Control.new()
	add_child(screen)
	var page := SettingsMenu.new()
	screen.add_child(page)
	page._change("fov", 95.0)
	remove_child(screen)
	screen.queue_free()
	await get_tree().process_frame
	var cfg := ConfigFile.new()
	cfg.load(_path)
	_check("closed with the screen beneath: saved", cfg.get_value("screen", "fov", 0.0), 95.0)
	Settings.values = Settings.defaults()


## The lobby's run can start while its character selection is open: only a locked-in choice counts.
func _check_looked_at_character() -> void:
	var ids: Array = Content.characters.keys()
	for locked: bool in [false, true]:
		Net.args["character"] = ids[0]
		var screen := LobbyScreen.new()
		add_child(screen)
		screen.open_select()
		screen.select.pick(ids[1])
		if locked:
			screen.select.lock_in()
		remove_child(screen)
		screen.queue_free()
		await get_tree().process_frame
		_check("the run starts with the character %s" % ("locked in" if locked else "chosen before, not one looked at"),
			Net.args["character"], ids[1] if locked else ids[0])
	Net.args.erase("character")


## Numbers in the air when a match is left must not count against the next one.
func _check_damage_numbers() -> void:
	var before: int = Fx._numbers
	for i in 3:
		var match_root := Node3D.new()
		add_child(match_root)
		for k in Fx.MAX_NUMBERS:
			Fx.damage_number(match_root, Vector3.ZERO, 10.0, 0, false, "physical")
		remove_child(match_root)
		match_root.queue_free()
		await get_tree().process_frame
	_check("damage numbers left with a match are forgotten", Fx._numbers, before)


## The hints name the key the action is bound to.
func _check_key_hints() -> void:
	var me := _world.local_player
	_check("the default key", _hints(me), ["E", "E", "P", "P"])
	Binds.set_event("interact", _key(KEY_T))
	Binds.set_event("pause", _key(KEY_O))
	_check("a rebound key", _hints(me), ["T", "T", "O", "O"])
	InputSetup.reset()


## The keys named by: the hint at a map object, at the boss point, on the pause screen, in the in-game menu.
func _hints(me: Player) -> Array:
	var object: Dictionary = _world.objects.list.values()[0]
	me.position = object.pos
	var out: Array = [_keys_in(InteractHint.text(_world, me))]
	var view := BossView.new()
	view.world = _world
	me.position = view.point()
	out.append(_keys_in(view.prompt(me)))
	view.free()
	var hud := Hud.new()
	add_child(hud)
	hud.world = _world
	_world.paused = true
	hud._process(0.016)
	out.append(_keys_in(hud._center.text))
	_world.paused = false
	remove_child(hud)
	hud.queue_free()
	var menu := GameMenu.new()
	add_child(menu)
	var note: Array = menu.find_children("*", "Label", true, false).filter(
		func(l: Label) -> bool: return l.text.contains("Пауза для всех"))
	out.append((note[0] as Label).text.get_slice("—", 1).strip_edges().trim_suffix(".") if not note.is_empty() else "")
	remove_child(menu)
	menu.queue_free()
	return out


## "[E] ПОДОБРАТЬ" -> "E".
func _keys_in(text: String) -> String:
	return text.get_slice("[", 1).get_slice("]", 0) if "[" in text else ""


## A .pck mod's png icon is not imported: it is read from the file itself.
func _check_packed_icon() -> void:
	var image := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	var png := "user://screens_test_%d.png" % OS.get_process_id()
	var pack := "user://screens_test_%d.pck" % OS.get_process_id()
	image.save_png(png)
	var packer := PCKPacker.new()
	packer.pck_start(pack)
	packer.add_file("res://mods/screens_test/icons/shard.png", ProjectSettings.globalize_path(png))
	packer.flush()
	ProjectSettings.load_resource_pack(pack)
	var tex := HudStyle.icon("screens_test", "shard")
	_check("a packed mod's png icon shows", tex != null and tex.get_width() == 8, true)
	_remove(png)
	_remove(pack)


func _remove(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _key(code: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	return e


## With everything picked up and many abilities (a mod may add any number) the rows wrap, clear of the rest.
func _check_full_bars() -> void:
	var me: Player = _world.players[1]
	for id: String in Content.items:
		if not Content.items[id].hidden:
			_world.give_item(me, id)
	for i in 12:
		var def := AbilityDef.new()
		def.id = "screens_%d" % i
		def.mod_id = "core"
		Content.abilities[def.id] = def
		me.ability_state[def.id] = [1, 0.0, 1]
	_world.local_player = me
	var hud := Hud.new()
	add_child(hud)
	hud.world = _world
	hud.refresh_items()
	hud._boss_bar.visible = true
	for i in 4:
		await get_tree().process_frame
	var view := hud.get_viewport().get_visible_rect()
	var items := hud._items_box.get_global_rect()
	var abilities := hud._abilities.get_global_rect()
	_check("a full item bar stays clear of the boss's health", items.intersects(hud._boss_bar.get_global_rect()), false)
	_check("many abilities stay on screen", view.encloses(abilities), true)
	_check("... clear of the movement skills and the health", [abilities.intersects(hud._movement.get_global_rect()),
		abilities.intersects(hud._own[0].get_global_rect())], [false, false])
	remove_child(hud)
	hud.queue_free()


## Mods run their own code: the player is told to install only trusted ones, where they manage them and
## before anything is downloaded.
func _check_mod_warning() -> void:
	var menu := ModsMenu.new()
	add_child(menu)
	_check("the mods menu warns", _says(menu, "доверенных источников"), true)
	var plan := {"missing": [], "enable": [], "disable": [],
		"download": [{"id": "shock", "version": "1.0.0", "repo": "someone/shock@v1.0.0"}]}
	var join := JoinModsDialog.new()
	join.plan = plan
	add_child(join)
	_check("so does a download from a server's list", _says(join, "доверенных источников"), true)
	plan.download = []
	plan.enable = ["shock"]
	var enable := JoinModsDialog.new()
	enable.plan = plan
	add_child(enable)
	_check("... not needed for mods already installed", _says(enable, "доверенных источников"), false)
	for dialog: Node in [menu, join, enable]:
		dialog.queue_free()
	await get_tree().process_frame


func _says(node: Node, text: String) -> bool:
	return node.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return text in l.text)


## Nor is its .glb model: read from the file, it keeps the surfaces the game gives its materials to.
func _check_packed_model() -> void:
	var pack := "user://screens_test_model_%d.pck" % OS.get_process_id()
	var packer := PCKPacker.new()
	packer.pck_start(pack)
	packer.add_file("res://mods/screens_test/models/box.glb", ProjectSettings.globalize_path("res://mods/core/models/crate.glb"))
	packer.flush()
	ProjectSettings.load_resource_pack(pack)
	var imported := Models.mesh("res://mods/core/models/crate.glb")
	var packed := Models.mesh("res://mods/screens_test/models/box.glb")
	_check("packed mod's glb model loads", packed != null, true)
	if packed:
		_check("... with the surfaces of the imported one", _surfaces(packed), _surfaces(imported))
		_check("... of the same size", packed.get_aabb().is_equal_approx(imported.get_aabb()), true)
		var body := StandardMaterial3D.new()
		var mi := Models.instance("res://mods/screens_test/models/box.glb", body, body)
		_check("... taking the game's materials", mi.get_surface_override_material(0), body)
		mi.free()
	_remove(pack)


func _surfaces(m: Mesh) -> Array:
	var out: Array = []
	for i in m.get_surface_count():
		var mat := m.surface_get_material(i)
		out.append(mat.resource_name if mat else "")
	out.sort()
	return out


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
