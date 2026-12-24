extends Node
## The packs of cards the host leaves out of a run (RunOptions.packs_off): the settings, a saved run, the lobby and its
## picker, and that no card of a pack left out comes out of a chest, a trader or an enemy. Exits with code 1 if a check
## fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/pack_choice.gd

const RARITIES := {"white": 50.0, "green": 40.0, "red": 10.0}
const ROLLS := 1500

var _world: World
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	InputSetup.apply()
	Mods.load_all("server")
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)
	_check_settings()
	_check_loot()
	_check_lobby()
	_check_screen()
	RunOptions.select({})
	print("[test] pack_choice: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_settings() -> void:
	var s := MatchSettings.new()
	_check("every pack is in to begin with", s.packs_off, [])
	s.merge({"packs_off": ["vows", "base", "vows", "innate", "nothing", 7]})
	_check("only known ones that may go, once each: never the base pack", s.packs_off, ["vows"])
	s.merge({"max_players": 3})
	_check("... and they stay with another change", s.to_dict().packs_off, ["vows"])
	_check("the story leaves them out too", [s.mode, s.run_options().packs_off], ["story", ["vows"]])
	s.merge({"packs_off": []})
	_check("... and back in", s.packs_off, [])
	var from_args := MatchSettings.new()
	from_args.load_from("res://nothing.cfg", {"packs-off": "vows,harvest"})
	_check("from the command line", from_args.packs_off, ["harvest", "vows"])
	var options := {"difficulty": "normal", "modifiers": [], "packs_off": ["gone", "base", "vows"]}
	var save := {"level": {"planet": "", "mode": "story", "options": options}, "alarms": []}
	SaveContent.clean_level(save, false)
	_check("a save that leaves out a pack that is gone goes on without it", options.packs_off, ["vows"])


func _check_loot() -> void:
	var optional: Array = PackPicker.shown().filter(func(p: PackDef) -> bool: return p.optional()).map(
		func(p: PackDef) -> String: return p.id)
	RunOptions.select({})
	var found := _drawn()
	_check("with every pack in, a chest gives cards of each", optional.all(func(id: String) -> bool: return found.has(id))
		and found.has("base"), true)
	for id: String in optional:
		RunOptions.select({"packs_off": [id]})
		found = _drawn()
		_check("without %s: none of its cards, all the others" % id, [found.has(id), found.size()], [false, optional.size()])
		_check("... and the item browser says so", ItemBrowser.chance(id), 0.0)
	RunOptions.select({"packs_off": optional})
	_check("with all of them out the base pack is left", _drawn().keys(), ["base"])
	_world.difficulty = 30.0
	var worn := {}
	for i in 300:
		for id: String in _world.director._roll_items():
			worn[(Content.items[id] as ItemDef).pack] = true
	_check("... and on enemies", worn.keys(), ["base"])
	RunOptions.forget()
	_check("the menu knows every pack again", RunOptions.state().packs_off, [])


func _check_lobby() -> void:
	var lobby := Lobby.new()
	add_child(lobby)
	lobby.setup_server(_world, MatchSettings.new(), true, "secret")
	lobby.members[9] = {"character": "", "ready": false, "host": true}
	lobby.members[10] = {"character": "", "ready": false, "host": false}
	_check("a guest does not choose", [lobby.change_settings(10, {"packs_off": ["vows"]}), RunOptions.packs_off], [false, []])
	_check("the host does", [lobby.change_settings(9, {"packs_off": ["vows", "base"]}), RunOptions.packs_off,
		lobby.current_state().settings.packs_off], [true, ["vows"], ["vows"]])
	lobby.change_settings(9, {"mode": "trial", "modifiers": ["hunted"]})
	_check("another mode keeps them", RunOptions.packs_off, ["vows"])
	remove_child(lobby)
	lobby.free()
	Net.player_limit = 0
	GameModeDef.select("story")
	RunOptions.select({})


func _check_screen() -> void:
	var lobby := LobbyScreen.new()
	add_child(lobby)
	var sent: Array = []
	lobby.settings_changed.connect(func(values: Dictionary) -> void: sent.append(values))
	var settings := MatchSettings.new()
	settings.merge({"packs_off": ["vows"]})
	var state := {"open": true, "countdown": 0.0, "settings": settings.to_dict(), "host_known": true,
		"members": [[1, "Host", "", false, true], [2, "Guest", "", false, false]]}
	lobby.show_state(state, 2)
	var total := PackPicker.shown().size()
	_check("the button is there in the story, with how many are in", [lobby.packs_button.is_visible_in_tree(),
		lobby.packs_button.text.ends_with("%d/%d" % [total - 1, total])], [true, true])
	_check("... and names those left out", lobby._pack_names.text, tr("LOBBY_PACKS_OFF") % tr("PACK_VOWS"))
	lobby.packs_button.pressed.emit()
	var picker := lobby.pack_picker
	_check("every pack chests give, not the inborn", [picker.checks.size(), picker.checks.has("innate")], [total, false])
	_check("a guest sees and cannot switch", [picker.checks.vows.button_pressed, picker.checks.harvest.button_pressed,
		picker.checks.harvest.disabled], [false, true, true])
	lobby.show_state(state, 1)
	_check("the host can, but for the base pack", [picker.checks.harvest.disabled, picker.checks.base.disabled,
		picker.checks.base.button_pressed], [false, true, true])
	(picker.checks.harvest as CheckButton).button_pressed = false
	(picker.checks.vows as CheckButton).button_pressed = true
	_check("... and tells the server", sent, [{"packs_off": ["vows", "harvest"]}, {"packs_off": ["harvest"]}])
	var untranslated: Array = []
	for key: String in ["LOBBY_PACKS", "LOBBY_PACKS_ABOUT", "LOBBY_PACKS_BUTTON", "LOBBY_PACKS_ON", "LOBBY_PACKS_ALL",
			"LOBBY_PACKS_OFF", "LOBBY_PACK_ALWAYS"]:
		if tr(key) == key:
			untranslated.append(key)
	_check("every text is translated", untranslated, [])
	picker.close()
	_check("closed", lobby.pack_picker, null)
	lobby.queue_free()


## Pack -> true of what many chests gave.
func _drawn() -> Dictionary:
	var out := {}
	for i in ROLLS:
		out[(Content.items[_world.objects.roll_item("small", RARITIES)] as ItemDef).pack] = true
	return out


func _check(what: String, got: Variant, want: Variant) -> void:
	if got != want:
		_failed += 1
		printerr("  FAILED %s: got %s, want %s" % [what, got, want])
