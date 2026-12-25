extends Node
## The packs of cards left out of a run: those the server leaves out for everybody (RunOptions.packs_off) and those each
## player leaves out for themself (Player.packs_off). The settings, a saved run, the lobby and its picker, the profile,
## and that no card of a pack left out comes out of a chest, a trader or an enemy, while what the group shares has every
## pack anybody has on. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/pack_choice.gd

const RARITIES := {"white": 50.0, "green": 40.0, "red": 10.0}
const ROLLS := 1500

var _world: World
var _failed := 0
var _profile := "user://pack_choice_%d.json" % OS.get_process_id()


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
	_check_own_packs()
	_check_lobby()
	_check_profile()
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


## Two players with different packs, standing in the world: each gets their own from what they open, and what they share
## has every pack that either of them has on.
func _check_own_packs() -> void:
	_world.difficulty = 30.0
	var anna := _enter(1, "Anna", ["brink", "vows"])
	var boris := _enter(2, "Boris", ["harvest", "vows"])
	var all: Array = _optional()
	all.append_array(["base", "innate"])  # of the inborn ones: further copies of what they have
	all.sort()
	for p: Player in [anna, boris]:
		var found: Array = _drawn(p).keys()
		found.sort()
		_check("%s opens cards of their own packs only, of each of them" % p.player_name, found,
			all.filter(func(id: String) -> bool: return id not in p.packs_off))
		_check("... and the hook is told their weights", _told(p),
			p.packs_off.map(func(_id: String) -> float: return 0.0))
	_check("what both leave out is off for the group", _world.shared_packs_off(), ["vows"])
	var shared: Array = all.filter(func(id: String) -> bool: return id != "vows")
	var found: Array = _drawn().keys()
	found.sort()
	_check("a draw for nobody in particular has the packs of both", found, shared)

	var altar: MapObjectDef = Content.map_objects.values().filter(
		func(d: MapObjectDef) -> bool: return d.per_player and not d.rarities.is_empty())[0]
	var got := {1: {}, 2: {}}
	for i in ROLLS:
		_world.pickups.clear()
		_world.objects._reward_item(altar, RARITIES, {"id": 1, "pos": Vector3.ZERO}, anna)
		var ids: Array = _world.pickups.list.keys()
		ids.sort()
		if ids.size() != 2:
			break
		for k in 2:
			got[k + 1][(Content.items[_world.pickups.list[ids[k]].item] as ItemDef).pack] = true
	_world.pickups.clear()
	_check("an object that gives everybody one gives each from their own packs", [got[1].has("harvest"),
		got[1].has("brink"), got[1].has("vows"), got[2].has("harvest"), got[2].has("brink"), got[2].has("vows")],
		[true, false, false, false, true, false])

	var worn := {}
	for i in ROLLS:
		for id: String in _world.director._roll_items():
			worn[(Content.items[id] as ItemDef).pack] = true
	# The vows are never worn by enemies: those of harvest and brink say what is shared.
	_check("enemies wear cards of every pack anybody has on", [worn.has("harvest"), worn.has("brink")], [true, true])

	var terminal: MapObjectDef = Content.map_objects.terminal
	var sold := {}
	for i in ROLLS / 3:
		var object := {"id": 1, "kind": "terminal", "state": {}}
		terminal.on_use.call(_world, anna, object)
		for offer: Array in object.state.offers:
			sold[(Content.items[offer[0]] as ItemDef).pack] = true
	_check("a shared trader sells them too, whoever comes first",
		[sold.has("harvest"), sold.has("brink"), sold.has("vows")], [true, true, false])

	var exchanger: MapObjectDef = Content.map_objects.exchanger
	var given := {}
	var card: String = ItemBrowser.items_of("base").filter(
		func(d: ItemDef) -> bool: return d.chest_allowed and d.rarity == "green" and d.max_copies == 0)[0].id
	anna.items[card] = ROLLS
	anna.gold = 1.0e9
	for i in ROLLS:
		var object := {"id": 2, "kind": "exchanger", "state": {}, "used": false, "tries": 0, "wins": 0}
		var result: Dictionary = exchanger.choose.call(_world, anna, object, card)
		if result.has("item"):
			given[(Content.items[result.item] as ItemDef).pack] = true
	_check("an exchange gives a card of the trader's own packs", [given.has("harvest"), given.has("brink"),
		given.has("vows")], [true, false, false])

	boris.waiting = true
	_check("one who only watches does not bring packs in", _world.shared_packs_off(), ["brink", "vows"])
	worn.clear()
	for i in ROLLS:
		for id: String in _world.director._roll_items():
			worn[(Content.items[id] as ItemDef).pack] = true
	_check("... and enemies follow", [worn.has("harvest"), worn.has("brink")], [true, false])
	boris.waiting = false
	RunOptions.select({"packs_off": ["harvest"]})
	var left: Array = _drawn(boris).keys()
	_check("what the server leaves out is off for everybody, on top of their own", [left.has("harvest"),
		left.has("vows"), left.has("brink"), _drawn(anna).has("harvest"), _drawn().has("harvest"),
		_drawn().has("brink")],
		[false, false, true, false, false, true])
	RunOptions.select({})
	_world.remove_players()


func _check_lobby() -> void:
	var lobby := Lobby.new()
	add_child(lobby)
	var start := MatchSettings.new()
	start.merge({"packs_off": ["arsenal"]})
	lobby.setup_server(_world, start, true, "secret")
	for peer: int in [9, 10, 11]:
		Net.accepted_peers[peer] = "P%d" % peer
	lobby.join(9, "", "secret", ["vows"])
	lobby.join(10, "", "", ["harvest", "base", "nothing", 7, ["brink"], {"a": 1}, "harvest"])
	_check("each joins with their own packs, only those that are there and may go",
		[lobby.packs_of(9), lobby.packs_of(10)], [["vows"], ["harvest"]])
	_check("nobody changes what the server leaves out, the host neither", [
		lobby.change_settings(9, {"packs_off": []}), lobby.change_settings(10, {"packs_off": []}),
		lobby.change_settings(9, {"max_players": 3, "packs_off": ["vows"]}), RunOptions.packs_off,
		lobby.settings.max_players], [false, false, false, ["arsenal"], 8])
	_check("a guest chooses for themself", [lobby.set_packs(10, ["brink", "brink"]), lobby.packs_of(10),
		lobby.packs_of(9), lobby.current_state().packs], [true, ["brink"], ["vows"], {9: ["vows"], 10: ["brink"]}])
	for junk: Variant in [null, 5, "vows", {"vows": true}, [null, 1.5, {}, [], "gone", "base", "innate"]]:
		lobby.set_packs(10, junk)
		_check("junk from a client (%s) leaves everything in" % [junk], lobby.packs_of(10), [])
	_check("... and a stranger has no say", [lobby.set_packs(77, ["vows"]), lobby.members.has(77)], [false, false])
	lobby.set_packs(10, ["brink"])
	lobby.start()
	_check("the choice is fixed as the run starts", [lobby.set_packs(10, []), lobby.packs_of(10)], [false, ["brink"]])

	# One who joins the run under way (and a server without a lobby): what they join with is what they play with.
	var first := _world._join_player(9, "P9", "")
	lobby.join(11, "", "", ["requiem"])
	var late := _world._join_player(11, "P11", "")
	_check("in the world each has their own packs", [first.packs_off, late.packs_off], [["vows"], ["requiem"]])
	_world._on_peer_left(11, "P11")
	lobby.leave(11)
	_world.paused = false
	lobby.join(11, "", "", ["bastion"])
	_check("one who comes back gets the packs they had",
		[lobby.packs_of(11), _world._join_player(11, "P11", "").packs_off], [["requiem"], ["requiem"]])
	_world._reset_run()
	_check("a new run is played with what each chose", [first.packs_off, _world.players[11].packs_off],
		[["vows"], ["bastion"]])

	# A saved run's list for everybody ends with it: the server's own is back in the lobby.
	lobby.settings.packs_off.assign(["relics"])
	lobby.apply_settings()
	lobby.reopen()
	_check("back in the lobby the server leaves out what it was started with",
		[RunOptions.packs_off, lobby.packs_of(9)], [["arsenal"], ["vows"]])
	remove_child(lobby)
	lobby.free()
	_world.lobby = null
	for peer: int in [9, 10, 11]:
		Net.accepted_peers.erase(peer)
	_world.awaiting_players = false
	Net.player_limit = 0
	GameModeDef.select("story")
	RunOptions.select({})


func _check_profile() -> void:
	DirAccess.remove_absolute(_profile)
	Profile.load_file(_profile)
	_check("a new player has every pack", Profile.data.packs_off, [])
	Profile.data.packs_off = ["a_mods_pack"]
	Profile.save()
	Profile.set_packs_off(["vows", "harvest"])
	Profile.load_file(_profile)
	_check("the choice is kept for the next start, that of a mod that is off too", Profile.data.packs_off,
		["a_mods_pack", "harvest", "vows"])
	Profile.set_packs_off([])
	Profile.load_file(_profile)
	_check("... and packs come back in", Profile.data.packs_off, ["a_mods_pack"])
	_check("nonsense in the file is dropped",
		Profile.migrate({"version": 2, "packs_off": ["vows", 3, "vows", null]}).packs_off, ["vows"])
	DirAccess.remove_absolute(_profile)
	DirAccess.remove_absolute(_profile + ".bak")
	Profile.load_file()


func _check_screen() -> void:
	var lobby := LobbyScreen.new()
	add_child(lobby)
	var sent: Array = []
	var settings_sent: Array = []
	lobby.packs_changed.connect(func(off: Array) -> void: sent.append(off))
	lobby.settings_changed.connect(func(values: Dictionary) -> void: settings_sent.append(values))
	var settings := MatchSettings.new()
	settings.merge({"packs_off": ["arsenal"]})
	var state := {"open": true, "countdown": 0.0, "settings": settings.to_dict(), "host_known": true,
		"members": [[1, "Host", "", false, true], [2, "Guest", "", false, false]], "packs": {2: ["vows"], 1: ["brink"]}}
	lobby.show_state(state, 2)
	var total := PackPicker.shown().size()
	_check("the button is there in the story, with how many are in for this player", [
		lobby.packs_button.is_visible_in_tree(), lobby.packs_button.text.ends_with("%d/%d" % [total - 2, total])],
		[true, true])
	_check("... and names those left out", lobby._pack_names.text,
		tr("LOBBY_PACKS_OFF") % ", ".join([tr("PACK_ARSENAL"), tr("PACK_VOWS")]))
	lobby.packs_button.pressed.emit()
	var picker := lobby.pack_picker
	_check("every pack chests give, not the inborn", [picker.checks.size(), picker.checks.has("innate")], [total, false])
	_check("a guest sees and switches their own", [picker.checks.vows.button_pressed, picker.checks.vows.disabled,
		picker.checks.brink.button_pressed, picker.checks.brink.disabled], [false, false, true, false])
	_check("... but neither the base pack", [picker.checks.base.button_pressed, picker.checks.base.disabled],
		[true, true])
	_check("... nor one the server leaves out, which says so", [picker.checks.arsenal.button_pressed,
		picker.checks.arsenal.disabled, picker._server_notes.arsenal.visible, picker._server_notes.vows.visible],
		[false, true, true, false])
	(picker.checks.harvest as CheckButton).button_pressed = false
	(picker.checks.vows as CheckButton).button_pressed = true
	_check("... and tells the server", [sent, settings_sent], [[["vows", "harvest"], ["harvest"]], []])
	lobby.show_state(state, 1)
	_check("the host has their own too", [picker.checks.brink.button_pressed, picker.checks.brink.disabled,
		picker.checks.vows.button_pressed], [false, false, true])
	_check_row(picker)
	state.held_packs = [1]
	lobby.show_state(state, 1)
	_check("in a saved run the packs one had are kept", [picker.checks.brink.disabled, picker.checks.vows.disabled,
		picker._held.visible], [true, true, true])
	var untranslated: Array = []
	for key: String in ["LOBBY_PACKS", "LOBBY_PACKS_ABOUT", "LOBBY_PACKS_BUTTON", "LOBBY_PACKS_ON", "LOBBY_PACKS_ALL",
			"LOBBY_PACKS_OFF", "LOBBY_PACK_ALWAYS", "LOBBY_PACKS_HELD", "LOBBY_PACK_SERVER_OFF"]:
		if tr(key) == key:
			untranslated.append(key)
	_check("every text is translated", untranslated, [])
	picker.close()
	_check("closed", lobby.pack_picker, null)
	lobby.queue_free()

	var page := ItemBrowser.new()
	page.left_out = ["vows"]
	add_child(page)
	var odds: Array = [ItemBrowser.chance("vows", ["vows"]),
		ItemBrowser.chance("base", ["vows"]) > ItemBrowser.chance("base")]
	var vow: ItemDef = ItemBrowser.items_of("vows")[0]
	_check("the item browser counts the chances with the player's own packs",
		[odds, ItemBrowser.sources(vow, ["vows"]).has(tr("ITEMS_FROM_CHESTS"))], [[0.0, true], false])
	page.queue_free()


## What a pack says of itself before it is chosen: how it plays, its cards by rarity, its legendary ones; and all of them.
func _check_row(picker: PackPicker) -> void:
	var mute: Array = []
	var poor: Array = []
	for pack: PackDef in PackPicker.shown():
		if tr(pack.desc_key) == pack.desc_key or not _reads(picker._looks[pack.id], tr(pack.desc_key)):
			mute.append(pack.id)
		var cards := PackPicker.by_rarity(pack.id)
		for rarity: String in cards:
			if not _reads(picker._looks[pack.id], "%s · %d" % [Content.rarity_name(rarity), cards[rarity].size()]):
				poor.append([pack.id, rarity])
		for def: ItemDef in cards.get("red", []):
			if not _reads(picker._looks[pack.id], tr(def.name_key)):
				poor.append(def.id)
	_check("each pack tells how it plays", mute, [])
	_check("... how many cards of each rarity it has, and names the legendary ones", poor, [])
	var passed: Array = []
	for side: Side in [SIDE_BOTTOM, SIDE_TOP]:
		for start: String in PackPicker.shown().slice(0, 2).map(func(p: PackDef) -> String: return p.id):
			var at: Control = picker.checks[start] if side == SIDE_BOTTOM else picker._close
			while at and (at != picker._close or side == SIDE_TOP) and passed.size() < 100:
				if at in picker.checks.values():
					passed.append(picker.checks.find_key(at))
				at = at.find_valid_focus_neighbor(side) if not at.get_focus_neighbor(side).is_empty() else null
	_check("... a gamepad passes none of them by", PackPicker.shown().filter(func(p: PackDef) -> bool:
		return p.id not in passed), [])
	(picker.browse.vows as Button).pressed.emit()
	var page := picker.get_child(-1) as ItemBrowser
	_check("... and shows all its cards", page != null and page.is_visible_in_tree()
		and _reads(page, tr((PackPicker.by_rarity("vows").red[0] as ItemDef).name_key)), true)
	if page:
		page.free()


## Whether a label somewhere under it says so.
func _reads(root: Node, text: String) -> bool:
	return root.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text == text)


func _optional() -> Array:
	return PackPicker.shown().filter(func(p: PackDef) -> bool: return p.optional()).map(
		func(p: PackDef) -> String: return p.id)


## A player of the run with packs of their own.
func _enter(peer: int, pname: String, packs_off: Array) -> Player:
	var p := _world._join_player(peer, pname, "")
	p.packs_off = packs_off
	return p


## The weights "chest.roll" is told for the packs `p` leaves out.
func _told(p: Player) -> Array:
	var seen: Array = []
	var listen := func(ctx: Dictionary) -> void: seen.append(p.packs_off.map(
		func(id: String) -> float: return float(ctx.packs[id])) if ctx.player.id == p.peer_id else [])
	Hooks.on("chest.roll", listen)
	_world.objects.roll_item("small", RARITIES, [], p)
	Hooks.off("chest.roll", listen)
	return seen[0]


## Pack -> true of what many chests gave, opened by `p` or by nobody in particular.
func _drawn(p: Player = null) -> Dictionary:
	var out := {}
	for i in ROLLS:
		out[(Content.items[_world.objects.roll_item("small", RARITIES, [], p)] as ItemDef).pack] = true
	return out


func _check(what: String, got: Variant, want: Variant) -> void:
	if got != want:
		_failed += 1
		printerr("  FAILED %s: got %s, want %s" % [what, got, want])
