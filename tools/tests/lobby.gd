extends Node
## The lobby on a real server-side World with the base game: ready flags and the countdown, what only the host
## may do, settings taking effect, going back to the lobby from the end of a run, friendly fire on and off, and
## the lobby screen's layout at several sizes. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/lobby.gd
## The same over the network: lobby_net.gd.

## What of a hero must show (_hidden): the head's box as a share of the body's height, how much of it and of the body,
## and how much each side of a nearer hero's box counts as empty.
const HEAD := 0.17
const HEAD_SEEN := 0.85
const BODY_SEEN := 0.6
const SLACK := 0.15
## A hero no more than this much farther stands beside, and covers as a nearer one does, metres.
const BESIDE := 0.4
const SIZES: Array[Vector2i] = [Vector2i(1152, 648), Vector2i(1280, 720), Vector2i(1280, 960),
	Vector2i(1920, 1080), Vector2i(2560, 1080)]

var _world: World
var _lobby: Lobby
var _frames_passed := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	UiTheme.install()
	Mods.load_all("client")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	# Ticked by hand.
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames_passed += 1
	if _frames_passed == 3:
		set_physics_process(false)
		_run()


func _run() -> void:
	_check_settings()
	_check_ready()
	_check_host()
	_check_back_to_lobby()
	_check_saved_character()
	_check_friendly_fire()
	_check_start_deserted()
	await _check_screen()
	print("[test] lobby: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_settings() -> void:
	var settings := MatchSettings.new()
	_check("friendly fire is off by default", settings.friendly_fire, false)
	settings.merge({"max_players": 1000, "max_enemies": "many", "friendly_fire": "yes", "other": 1})
	_check("values are kept in bounds, wrong types ignored", settings.to_dict(),
		{"max_players": MatchSettings.MAX_PLAYERS, "friendly_fire": false, "max_enemies": 300, "mode": "story",
			"difficulty": "normal", "modifiers": [], "packs_off": []})
	var path := "user://lobby_test_%d.cfg" % OS.get_process_id()
	FileAccess.open(path, FileAccess.WRITE).store_string(
		JSON.stringify({"version": 1, "modpack": [], "settings": {"max_players": 3, "friendly_fire": true,
		"max_enemies": 40, "mode": "story",
			"difficulty": "normal", "modifiers": [], "packs_off": []}}))
	settings = MatchSettings.new()
	settings.load_from(path, {})
	_check("a config file sets them", settings.to_dict(),
		{"max_players": 3, "friendly_fire": true, "max_enemies": 40, "mode": "story",
			"difficulty": "normal", "modifiers": [], "packs_off": []})
	settings.load_from(path, {"max-players": "5", "friendly-fire": "false", "max-enemies": "70"})
	_check("... and arguments win over it", settings.to_dict(),
		{"max_players": 5, "friendly_fire": false, "max_enemies": 70, "mode": "story",
			"difficulty": "normal", "modifiers": [], "packs_off": []})
	DirAccess.remove_absolute(path)


func _check_ready() -> void:
	_lobby = Lobby.new()
	add_child(_lobby)
	_lobby.set_physics_process(false)
	_lobby.setup_server(_world, MatchSettings.new(), true, "secret")
	_check("an open lobby holds the match", _lobby.holds_run(), true)
	_world._server_tick(1.0)
	_check("... so its time stands", _world.run_time, 0.0)
	for peer: int in [1, 2]:
		Net.accepted_peers[peer] = "T%d" % peer
	_lobby.join(1, "no_such_character", "secret")
	_lobby.join(2, "", "guess")
	_check("the game's secret makes the host", [_lobby.members[1].host, _lobby.members[2].host], [true, false])
	_check("an unknown character is the default one", _lobby.members[1].character, Content.character("").id)
	_lobby.set_ready(1, true)
	_check("one ready of two waits", _lobby.countdown, 0.0)
	_lobby.set_ready(2, true)
	_check("everyone ready counts down", _lobby.countdown, Lobby.COUNTDOWN)
	_lobby.set_ready(2, false)
	_check("taking the ready back cancels", _lobby.countdown, 0.0)
	_lobby.set_ready(2, true)
	Net.accepted_peers[3] = "T3"
	_lobby.join(3, "")
	_check("a newcomer cancels it", _lobby.countdown, 0.0)
	_lobby.leave(3)
	Net.accepted_peers.erase(3)
	_check("... and leaving starts it again", _lobby.countdown, Lobby.COUNTDOWN)
	_check_skins()
	_lobby.set_character(2, "nobody")
	var row: Array = _lobby.current_state().members[1]
	_check("the state lists name, character, ready, host", row, [2, "T2", Content.character("").id, true, false])
	_lobby._physics_process(Lobby.COUNTDOWN - 0.5)
	_check("not yet", _lobby.open, true)
	_lobby._physics_process(1.0)
	_check("the countdown starts the run", _lobby.open, false)
	_check("the match waits for the first to enter", _lobby.holds_run(), true)
	_player(1, "T1", {"spear": 1})
	_check("... and then runs", _lobby.holds_run(), false)
	_world._server_tick(0.5)
	_check("its time goes", _world.run_time, 0.5)
	_lobby.set_ready(1, true)
	_check("ready means nothing during a run", [_lobby.countdown, _lobby.members[1].ready], [0.0, false])


func _check_host() -> void:
	_check("no settings during a run", _lobby.change_settings(1, {"friendly_fire": true}), false)
	_world.run_over = true
	_lobby.reopen()
	_check("someone else may not change settings", _lobby.change_settings(2, {"friendly_fire": true}), false)
	_check("... and nothing changed", [_world.friendly_fire, _lobby.settings.friendly_fire], [false, false])
	_check("a stranger may not", _lobby.change_settings(99, {"friendly_fire": true}), false)
	_check("the host may", _lobby.change_settings(1,
		{"friendly_fire": true, "max_enemies": 12, "max_players": 2}), true)
	_check("friendly fire takes effect", _world.friendly_fire, true)
	_check("the enemy limit too", _world.director.max_enemies, 12)
	_check("and the player limit", Net.player_limit, 2)
	var halve := func(ctx: Dictionary) -> void: ctx.max_players = 1
	Hooks.on("server.settings", halve)
	_lobby.change_settings(1, {"friendly_fire": false})
	_check("a mod has the last word", [_lobby.settings.max_players, Net.player_limit], [1, 1])
	Hooks.off("server.settings", halve)
	Net.player_limit = 0


func _check_back_to_lobby() -> void:
	_lobby.set_ready(1, true)
	_lobby.set_ready(2, true)
	_lobby._physics_process(Lobby.COUNTDOWN + 0.1)
	var a := _player(1, "T1", {"spear": 1})
	var b := _player(2, "T2", {"pistol": 1})
	_world.ready_peers = {1: true, 2: true}
	_world.finish_run(false)
	_world.restart_requested(1)
	_world.restart_requested(2)
	_world._server_tick(0.1)
	_check("'again' still starts the next run", [_world.run_over, _lobby.open, _world.players.size()],
		[false, false, 2])
	_world.finish_run(false)
	_world.restart_requested(1, true)
	_world._server_tick(0.1)
	_check("the lobby waits for the others' say", [_world.run_over, _lobby.open], [true, false])
	_world.restart_requested(2)
	_world._server_tick(0.1)
	_check("one asking for the lobby leads back there", [_world.run_over, _lobby.open], [false, true])
	_check("... with nobody in the match", [_world.players.size(), _world.ready_peers.size()], [0, 0])
	_check("... and everyone in the lobby, not ready",
		[_lobby.members.size(), _lobby.members[1].ready, _lobby.members[2].ready, _lobby.members[1].host],
		[2, false, false, true])
	_check("... with the characters they played", _lobby.members[2].character, b.character)
	_lobby.enabled = false
	_lobby.open = false
	_world.ready_peers = {1: true}
	_player(3, "T3", {})
	_world.finish_run(false)
	_world.restart_requested(1, true)
	_world.ready_peers = {1: true}
	_world._server_tick(0.1)
	_check("without a lobby the next run just starts", [_world.run_over, _lobby.open], [false, false])
	_world.remove_players()
	for peer: int in [1, 2]:
		_lobby.leave(peer)
		Net.accepted_peers.erase(peer)
	a = null


func _check_friendly_fire() -> void:
	_world.director.max_enemies = 0
	_world.enemies.clear()
	var a := _player(11, "A", {"spear": 1, "pistol": 1})
	var b := _player(12, "B", {"spear": 1})
	var ahead := PlayerMotor.aim_dir(a.yaw, 0.0)
	# Where the crosshair is: the aim looks over the right shoulder.
	var spot := a.position + ahead * 2.0 + Basis(Vector3.UP, a.yaw) * Vector3(0.6, 0.0, 0.0)
	b.teleport(spot)
	_world.friendly_fire = false
	_check("off: a blow reaches no player", _world.melee_bodies(a, 3.0, 60.0), [] as Array[Dictionary])
	_attack(a, "spear")
	_attack(a, "pistol")
	_fireball(a)
	_check("off: nothing hurts an ally", b.hp, b.stats.max_health)

	_world.friendly_fire = true
	_check("on: a blow reaches the ally", _world.melee_bodies(a, 3.0, 60.0),
		[{"kind": "player", "id": 12}] as Array[Dictionary])
	_attack(a, "spear")
	_check("on: the spear hurts", b.hp < b.stats.max_health, true)
	b.hp = b.stats.max_health
	_attack(a, "pistol")
	_check("on: a shot hurts", b.hp < b.stats.max_health, true)
	b.hp = b.stats.max_health
	_fireball(a)
	_check("on: a projectile hurts", b.hp < b.stats.max_health, true)
	_check("on: never the attacker", a.hp, a.stats.max_health)
	b.teleport(a.position - ahead * 2.0)
	_check("on: not behind the back", _world.melee_bodies(a, 3.0, 60.0), [] as Array[Dictionary])
	_check("on: splash finds those around, without the shooter",
		FriendlyFire.around(_world, {"kind": "player", "id": 11}, a.position + Vector3.UP, 3.0),
		[{"kind": "player", "id": 12}] as Array[Dictionary])
	_check("on: an enemy's attack is not 'friendly'",
		FriendlyFire.around(_world, {"kind": "none", "id": 0}, a.position, 10.0), [] as Array[Dictionary])
	b.hp = 1.0
	Combat.deal(_world, {"kind": "player", "id": 11}, {"kind": "player", "id": 12}, 50.0, "pure", 0.0)
	_check("on: it can kill, and no enemy is blamed", [b.alive, _world.stats.record_of("B").killer], [false, {}])
	_world.friendly_fire = false
	_world.remove_players()


## The attack of a weapon, at once (blows land a moment later).
func _attack(p: Player, item: String) -> void:
	var def: AbilityDef = Content.abilities[Content.items[item].ability]
	def.use.call(_world, {"kind": "player", "id": p.peer_id}, 1)
	_world._run_delayed(5.0)
	for i in 10:
		_world.thrown.step(1.0 / 30.0)


func _fireball(p: Player) -> void:
	var from := PlayerMotor.aim_origin(p.position, p.yaw) - Vector3(0.0, 0.6, 0.0)
	_world.projectiles.spawn("fireball", {"kind": "player", "id": p.peer_id}, from,
		PlayerMotor.aim_dir(p.yaw, 0.0) * 20.0, 10.0)
	for i in 20:
		_world.projectiles.step(1.0 / 30.0)


## Everybody disconnects between the countdown and the first one entering the match.
func _check_start_deserted() -> void:
	_lobby.enabled = true
	for peer: int in _lobby.members.keys():
		_lobby.leave(peer)
	_world.remove_players()
	_lobby.open = true
	Net.accepted_peers[1] = "T1"
	Net.accepted_peers[2] = "T2"
	_lobby.join(1, "")
	_lobby.set_ready(1, true)
	_lobby._physics_process(Lobby.COUNTDOWN + 0.1)
	_check("the run starts", [_lobby.open, _lobby.holds_run()], [false, true])
	_lobby.leave(1)
	_check("... and with nobody left to enter it, the lobby is back", [_lobby.open, _world.awaiting_players],
		[true, false])
	_lobby.join(2, "")
	_lobby.set_ready(2, true)
	_lobby._physics_process(Lobby.COUNTDOWN + 0.1)
	_check("... for the next to start from", [_lobby.open, _lobby.holds_run()], [false, true])


## A saved run gives its players their own characters back, whatever they pick: the list says so.
func _check_saved_character() -> void:
	Net.accepted_peers[2] = "T2"
	_lobby.join(2, "")
	_world.saved_players["T2"] = {"character": "hex"}
	_lobby.set_character(2, "navij")
	_check("a player of the saved run is listed as who they were", _lobby.members[2].character, "hex")
	_world.saved_players.erase("T2")
	_lobby.set_character(2, "navij")
	_check("... and anybody else as who they picked", _lobby.members[2].character, "navij")
	_lobby.set_character(2, "mage")
	_check("... by the id of before API 1.26 too", _lobby.members[2].character, "ruda")
	_lobby.leave(2)
	Net.accepted_peers.erase(2)


func _check_screen() -> void:
	var here := Mods.loaded[0]
	var screen := LobbyScreen.new()
	screen.server_mods = [
		{"id": here.id, "name": here.name, "version": here.version, "side": here.side},
		{"id": "absent", "name": "Mod with a rather long name that must not push anything", "version": "1.0.0",
			"side": "client"},
		{"id": "watcher", "name": "Server only", "version": "2.0.0", "side": "server"}]
	screen.addresses = LobbyScreen.friend_addresses("127.0.0.1:27100",
		PackedStringArray(["127.0.0.1", "fe80::1", "169.254.2.2", "8.8.4.4", "192.168.1.20", "10.0.0.3"]))
	_check("friends get the local network's addresses", screen.addresses,
		PackedStringArray(["192.168.1.20:27100", "10.0.0.3:27100"]))
	_check("... or the address that was typed", LobbyScreen.friend_addresses("example.test:5000",
		PackedStringArray(["192.168.1.20"])), PackedStringArray(["example.test:5000"]))
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(screen)
	var members: Array = []
	for i in 8:
		members.append([i + 1, "Player%d_with_a_long_name" % i, "", i % 2 == 0, i == 0])
	Net.args["character"] = "hex"
	await _check_hero(layer)
	var state := {"open": true, "countdown": 0.0, "host_known": true, "members": members,
		"settings": {"max_players": 8, "friendly_fire": false, "max_enemies": 300, "mode": "story",
			"difficulty": "normal", "modifiers": [], "packs_off": []}}
	screen.show_state(state, 1)
	_check("the host may use the settings", [screen.friendly_fire.disabled,
		(screen.steppers.max_players[2] as Button).disabled], [false, false])
	var sent: Array = []
	screen.settings_changed.connect(func(v: Dictionary) -> void: sent.append(v))
	screen.ready_toggled.connect(func(v: bool) -> void: sent.append(v))
	(screen.steppers.max_enemies[0] as Button).pressed.emit()
	(screen.steppers.max_players[2] as Button).pressed.emit()
	screen.friendly_fire.button_pressed = true
	screen.ready_button.pressed.emit()
	_check("the controls say what was asked", sent,
		[{"max_enemies": 275}, {"max_players": 9}, {"friendly_fire": true}, false])
	screen.show_state(state, 2)
	_check("others may only look", [screen.friendly_fire.disabled,
		(screen.steppers.max_players[2] as Button).disabled], [true, true])
	_check("their button readies", screen.ready_button.text, "ГОТОВ")
	_check("the list shows everyone", screen._players.get_child_count(), 8)
	var marks: Array = screen._mods.get_children().map(func(r: Node) -> String: return r.get_node("Mark").text)
	_check("missing mods are marked", marks, [tr("LOBBY_MOD_HAVE"), tr("LOBBY_MOD_MISSING"), tr("LOBBY_MOD_SERVER")])
	state.countdown = 3.0
	screen.show_state(state, 2)
	_check("the countdown shows", screen._status.text, "СТАРТ ЧЕРЕЗ 3")

	await _check_party(screen, state)
	await _check_modes(screen, state)

	for size in SIZES:
		get_window().size = size
		get_window().content_scale_size = Vector2i.ZERO
		screen.show_state(state, 1)
		await _frames(3)
		_check_layout("lobby %s" % size, screen._page, screen.get_viewport_rect())
		_check_cards("lobby %s" % size, screen)
		screen.open_modes()
		await _frames(4)
		_check_picker("choice of modes %s" % size, screen.mode_picker)
		screen.mode_picker.close()
		await _frames(2)
		screen.open_select()
		await _frames(3)
		_check_layout("lobby select %s" % size, screen.select, screen.get_viewport_rect())
		screen._close_select(false)
		await _frames(2)
	# Every height round the one where the page begins to scroll: the picture and the bar must not chase each other.
	screen.open_modes()
	for high in range(690, 760, 3):
		get_window().size = Vector2i(1280, high)
		await _frames(2)
		var wide: float = screen.mode_picker.mode_cards.story.size.x
		await _frames(1)
		_check("choice of modes at a height of %d stands still" % high, screen.mode_picker.mode_cards.story.size.x, wide)
	screen.mode_picker.close()
	await _frames(1)
	var summary := RunSummaryScreen.new()
	layer.add_child(summary)
	summary.lobby_button.visible = true
	summary.show_summary({"won": true, "time": 100.0, "difficulty": 1.0, "players": [], "lines": []})
	get_window().size = SIZES[0]
	await _frames(3)
	var footer: Control = summary.lobby_button.get_parent()
	_check("the end screen's buttons fit", summary.get_viewport_rect().encloses(footer.get_global_rect()), true)
	var asked: Array = []
	summary.lobby_pressed.connect(func() -> void: asked.append(true))
	summary.lobby_button.pressed.emit()
	_check("asking for the lobby is one vote", [asked, summary.again_button.disabled], [[true], true])


## The card of what is played, and the page it opens: two tabs, a card with a picture for every mode.
func _check_modes(screen: LobbyScreen, state: Dictionary) -> void:
	screen.show_state(state, 1)
	var place := PlanetDef.title_of(null)
	var small := screen.mode_button
	_check("the lobby shows the place of the chosen chapter and offers another", [small._title.text, small._kicker.text,
		small._picture.visible, small._corner.text],
		[place.to_upper(), tr("MODE_STORY").to_upper(), true, tr("LOBBY_MODE_CHANGE").to_upper()])
	small.pressed.emit()
	await _frames(2)
	var picker := screen.mode_picker
	var shown := func() -> Array:
		return picker.mode_cards.keys().filter(func(id: String) -> bool: return picker.mode_cards[id].visible)
	_check("a press opens the page on the story's tab", [picker.tab, picker.tab_cards.keys(), shown.call()],
		["story", ["story", "trial"], ["story"]])
	var card: ModeCard = picker.mode_cards.story
	_check("its card has a picture, the place and its line", [card._picture.texture != null, card._title.text,
		card._line.text, card.chosen], [true, place.to_upper(), PlanetDef.line_of(null), true])
	var sent: Array = []
	var listen := func(v: Dictionary) -> void: sent.append(v)
	screen.settings_changed.connect(listen)
	(picker.tab_cards.trial as Button).pressed.emit()
	_check("the other tab only shows its modes", [shown.call(), sent], [["trial"], []])
	(picker.mode_cards.trial as Button).pressed.emit()
	_check("a card chooses its mode and closes the page", [sent, screen.mode_picker], [[{"mode": "trial"}], null])
	screen.open_modes()
	screen.mode_picker.mode_cards.story.pressed.emit()
	_check("the chosen one again only closes it", [sent.size(), screen.mode_picker], [1, null])
	screen.settings_changed.disconnect(listen)
	screen.show_state(state, 2)
	screen.open_modes()
	_check("a guest may look, not choose", [small._corner.text, screen.mode_picker.mode_cards.story.disabled,
		screen.mode_picker.tab_cards.trial.disabled], [tr("LOBBY_MODE_LOOK").to_upper(), true, false])
	screen.show_state(state, 1)
	_check("... until the host is them", screen.mode_picker.mode_cards.story.disabled, false)
	screen.mode_picker.close()
	var bare := GameModeDef.new({"id": "bare"}, "t")
	_check("a mode without a picture on the first planet has the story's", bare.picture_path(),
		(Content.modes.story as GameModeDef).picture)
	Content.planets["bare"] = PlanetDef.new({"id": "bare"}, "t")
	bare.planet = "bare"
	_check("... and on a planet without one has none", bare.picture_path(), "")
	Content.planets.erase("bare")
	await _frames(2)


## Everything of the shown card lies within it, and it is no wider than the page.
func _check_picker(at: String, picker: ModePicker) -> void:
	var page := picker.get_viewport_rect().grow(1.0)
	for card: ModeCard in picker.mode_cards.values():
		if not card.visible:
			continue
		var own := card.get_global_rect()
		_check("%s: the card holds its picture and words" % at, own.grow(1.0).encloses(card._box.get_global_rect()), true)
		_check("%s: the card is on the page" % at, [own.position.x >= page.position.x, own.end.x <= page.end.x,
			own.size.y > 200.0], [true, true, true])


## The buttons by the address keep clear of the players' card's edge, as far from it on the right as on the left;
## the ready button stands between the two sides.
func _check_cards(at: String, screen: LobbyScreen) -> void:
	var slab: Control = screen._page.get_node("Slab")
	var column: Control = screen._page.get_node("Players")
	var card := slab.get_global_rect()
	var list := column.get_global_rect()
	_check("%s: the players' card pads both sides alike" % at,
		is_equal_approx(list.position.x - card.position.x, card.end.x - list.end.x), true)
	for button: Button in column.find_children("*", "Button", true, false):
		var r := button.get_global_rect()
		if r.size.x > 0.0 and (r.position.x < list.position.x - 0.5 or r.end.x > list.end.x + 0.5):
			_check("%s: %s stays in the players' column" % [at, button.name], r, list)
	var ready := screen.ready_button.get_global_rect()
	_check("%s: the ready button is between the players and the settings" % at,
		[ready.position.x >= card.end.x, ready.end.x <= screen._side.get_global_rect().position.x], [true, true])


## The hero in the middle of the lobby is the one this player will play: the choice it came with, then what the server's
## list says, and the selection's choice.
## Who wears a skin of their own is named in the state; nobody else is.
func _check_skins() -> void:
	_lobby.set_character(2, "ruda")
	_check("nobody's skin is named at first", _lobby.current_state().has("skins"), false)
	_world.unlocks.set_claim(2, {"open": {"skin": ["ruda_coldfire"]}, "loadout": {"ruda": {"skin": "ruda_coldfire"}}})
	_check("... a skin of one's own is", _lobby.current_state().get("skins", {}), {2: "ruda_coldfire"})
	_world.unlocks.set_claim(2, {})


## The party on the stage: a figure for every teammate, ready and waiting, coming and going, no more than fit.
func _check_party(screen: LobbyScreen, state: Dictionary) -> void:
	get_window().size = SIZES[0]
	get_window().content_scale_size = Vector2i.ZERO
	var menu_motion: bool = Settings.values.menu_motion
	Settings.values.menu_motion = false
	var party := screen.party
	var three := state.duplicate(true)
	three.countdown = 0.0
	three.members = [[1, "A", "navij", false, true], [2, "B", "ruda", false, false], [3, "C", "hex", true, false]]
	three.skins = {2: "ruda_coldfire"}
	screen.show_state(three, 1)
	await _gathered(party)
	_check("the own hero is the stage's, the others have figures", [party.figure(1) == null,
		party.figure(2) != null, party.figure(3) != null], [true, true, true])
	_check("a teammate wears their skin", party.figure(2).skin_id, "ruda_coldfire")
	_check("readiness shows on the figure", [party.figure(2).ready_now, party.figure(3).ready_now,
		screen.stage.stands_ready()], [false, true, false])
	three.members[0][3] = true
	screen.show_state(three, 1)
	await _frames(2)
	_check("... and on the own hero", screen.stage.stands_ready(), true)
	var was := party.figure(2)
	three.members[1][2] = "hex"
	screen.show_state(three, 1)
	await _gathered(party)
	_check("another hero, another figure", [party.figure(2) != was, party.figure(2).character], [true, "hex"])
	three.members.remove_at(2)
	screen.show_state(three, 1)
	await _frames(2)
	_check("who leaves is gone", party.figure(3), null)
	var ten := three.duplicate(true)
	ten.members = []
	for i in 10:
		ten.members.append([i + 1, "P%d" % i, "ruda", false, i == 0])
	screen.show_state(ten, 1)
	await _gathered(party)
	var standing := range(2, 11).filter(func(peer: int) -> bool: return party.figure(peer) != null)
	_check("no more than eight stand, the list has all", [standing.size() <= LobbyParty.SHOWN - 1,
		standing.size() >= 2, screen._players.get_child_count()], [true, true, 10])
	screen.open_select()
	await _frames(2)
	_check("choosing a hero, only the own one stands", [party.visible, screen.stage.stands_ready()], [false, false])
	screen._close_select(false)
	await _frames(2)
	_check("... and the party is back after", party.visible, true)
	await _check_everyone_seen(screen, state)
	screen.show_state(state, 1)
	Settings.values.menu_motion = menu_motion


## Two, three and four on the stage, whoever joined when: every hero's head and most of the body show, clear of the
## others and of the panels. The canvas is the same at 1080p and 720p.
func _check_everyone_seen(screen: LobbyScreen, state: Dictionary) -> void:
	var party := screen.party
	var heroes := ["navij", "ruda", "hex", "toll"]
	var bad: PackedStringArray = []
	for count in [2, 3, 4]:
		for choice in int(pow(heroes.size(), count)):
			var order: Array = []
			for i in count:
				order.append(heroes[(choice / int(pow(heroes.size(), i))) % heroes.size()])
			# Four with him among them are 175 more orders, too long for every run.
			if count == 4 and order.has("toll"):
				continue
			var joined := state.duplicate(true)
			joined.countdown = 0.0
			joined.members = []
			screen.show_state(joined, 1)
			await _frames(1)
			for i in count:
				joined.members.append([i + 1, "P%d" % i, order[i], false, i == 0])
				screen.show_state(joined, 1)
				await _frames(1)
			await _gathered(party)
			await _frames(3)
			var hidden := _hidden(screen, count)
			if hidden != "":
				bad.append("%s: %s" % [",".join(PackedStringArray(order)), hidden])
	for line in bad:
		print("  hidden  " + line)
	_check("every hero of two, three and four is seen, in every order of joining", bad.size(), 0)


## Who of the party cannot be seen, "" when everybody can: the head, and HALF of the body, inside the part of the screen
## the panels leave and not behind another who stands as near or nearer.
func _hidden(screen: LobbyScreen, count: int) -> String:
	var party := screen.party
	var camera := screen.stage.camera
	var view := screen.get_viewport_rect().size
	var seen := []  # [peer, distance, body, head]
	for peer in range(1, count + 1):
		var there: Node3D = screen.stage.hero if peer == 1 else party.figure(peer)
		if there == null:
			return "P%d has no figure" % (peer - 1)
		var points := _points(there)
		var body := Rect2(camera.unproject_position(points[0]), Vector2.ZERO)
		var top: Vector3 = points[0]
		for point: Vector3 in points:
			body = body.expand(camera.unproject_position(point))
			top = point if point.y > top.y else top
		var high := body.size.y * HEAD
		var head := Rect2(camera.unproject_position(top).x - high * 0.5, body.position.y, high, high)
		seen.append([peer, camera.global_position.distance_to(there.global_position), body, head])
	var free := Rect2(party.free.position * view, party.free.size * view)
	var out: PackedStringArray = []
	for hero: Array in seen:
		var nearer: Array = seen.filter(func(other: Array) -> bool: return other[0] != hero[0] and other[1] < hero[1] + BESIDE)
		var head := _share(hero[3], free, nearer)
		var body := _share(hero[2], free, nearer)
		if head < HEAD_SEEN or body < BODY_SEEN:
			out.append("P%d head %d%% body %d%%" % [int(hero[0]) - 1, roundi(head * 100.0), roundi(body * 100.0)])
	return ", ".join(out)


## The share of `box` inside the free width that no nearer hero stands over. Their boxes are narrowed: a body does not
## fill the box round it.
func _share(box: Rect2, free: Rect2, nearer: Array) -> float:
	var clear := 0
	for x in 12:
		for y in 12:
			var at := box.position + box.size * Vector2((x + 0.5) / 12.0, (y + 0.5) / 12.0)
			if at.x >= free.position.x and at.x <= free.end.x and not nearer.any(func(other: Array) -> bool:
					var body: Rect2 = other[2]
					return body.grow_individual(-body.size.x * SLACK, 0.0, -body.size.x * SLACK, 0.0).has_point(at)):
				clear += 1
	return clear / 144.0


## Where a hero's body reaches: its bones, and the boxes of what is not skinned.
func _points(there: Node3D) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for skeleton: Skeleton3D in there.find_children("*", "Skeleton3D", true, false):
		for i in skeleton.get_bone_count():
			out.append(skeleton.global_transform * skeleton.get_bone_global_pose(i).origin)
	if out.is_empty():
		for mesh: MeshInstance3D in there.find_children("*", "MeshInstance3D", true, false):
			if mesh.is_visible_in_tree():
				for i in 8:
					out.append(mesh.global_transform * mesh.get_aabb().get_endpoint(i))
	return out


func _gathered(party: LobbyParty) -> void:
	for i in 900:
		await get_tree().process_frame
		if i > 2 and party.is_complete():
			return


func _check_hero(layer: CanvasLayer) -> void:
	var screen := LobbyScreen.new()
	layer.add_child(screen)
	_check("the lobby shows the chosen character", _hero(screen), [Models.path_of("hex"), true])
	var state := {"open": true, "countdown": 0.0, "host_known": true, "members": [[1, "Me", "hex", false, true]],
		"settings": {"max_players": 8, "friendly_fire": false, "max_enemies": 300, "mode": "story",
			"difficulty": "normal", "modifiers": [], "packs_off": []}}
	screen.show_state(state, 1)
	_check("... and still does with the server's list", _hero(screen), [Models.path_of("hex"), true])
	state.members[0][2] = "navij"
	screen.show_state(state, 1)
	_check("... whose word counts", _hero(screen), [Models.path_of("navij"), false])
	screen.open_select()
	await _frames(2)
	screen.select.pick("hex")
	screen.show_state(state, 1)
	_check("an open selection keeps its pick on the stage", _hero(screen), [Models.path_of("hex"), true])
	screen._close_select(false)
	_check("... and left without a lock, the list's one is back", _hero(screen), [Models.path_of("navij"), false])
	layer.remove_child(screen)
	screen.queue_free()
	await _frames(1)
	Net.args["character"] = ""


func _hero(screen: LobbyScreen) -> Array:
	return [screen.stage._model_path, screen.stage.rig != null]


## Every block of the page is on screen, and no two of them overlap (backgrounds aside).
func _check_layout(what: String, page: Control, screen: Rect2) -> void:
	var blocks: Array[Control] = []
	for child in page.get_children():
		var c := child as Control
		if c and c.visible and not (c is InkPanel) and c.name != "View":
			blocks.append(c)
	var bad: PackedStringArray = []
	for i in blocks.size():
		var rect := blocks[i].get_global_rect()
		if not screen.grow(1.0).encloses(rect):
			bad.append("%s %s is off %s" % [blocks[i].name, rect, screen])
		for k in range(i + 1, blocks.size()):
			if rect.grow(-1.0).intersects(blocks[k].get_global_rect()):
				bad.append("%s overlaps %s" % [blocks[i].name, blocks[k].name])
	_check("layout %s" % what, bad, PackedStringArray())


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _player(id: int, pname: String, items: Dictionary) -> Player:
	Net.accepted_peers[id] = pname
	var p := _world._create_player(id, pname, false, _world.level.player_spawn_point(_world.rng))
	p.items = items
	p.recompute_stats()
	p.hp = p.stats["max_health"]
	p.mana = p.stats["max_mana"]
	return p


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
