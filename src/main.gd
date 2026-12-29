extends Node
## Entry point. The same project runs as:
## - dedicated server: --headless -- --server [--port=27015]
## - client with menu: no arguments
## - client that connects at once: -- --connect=host:port [--name=X]
## - test bot (no window needed): --headless -- --connect=host:port --bot
##
## A joining client goes to the lobby (Lobby, LobbyScreen) and enters the World when a run starts.

const CONNECT_RETRIES := 20
## Seconds a server left by a crashed game has to answer before a new one is started instead.
const REJOIN_TIMEOUT := 5.0
## Seconds after which a server that has not let us in does not answer; one on this computer may be long in starting.
const CONNECT_DEADLINE := 12.0
const LOCAL_CONNECT_DEADLINE := 60.0

var world: World
var console := Console.new()
## The chat of the server this is, or is on; null without one. And, on a client with a picture, its screen.
var chat: Chat
var chat_view: ChatView
var menu: MainMenu
## The logo over the first menu, null once it is gone.
var _logo: LogoIntro
var _address := ""
var _attempts := 0
## While joining: the time (msec) to give up at; 0 otherwise.
var _deadline := 0
## The in-game menu (Esc), while it is open.
var _game_menu: GameMenu
## Client: the connection's Lobby node, its screen while it is open, and what the server said on joining.
var _lobby: Lobby
var _lobby_screen: LobbyScreen
## The lobby's layer a match was started from, out of the tree. Its stage's materials may still have pipelines being
## built, and freeing them waits for that: half a second of a still picture with an empty shader cache. So it goes
## with the match.
var _closed_lobby: Node
var _in_lobby := false
var _info: Dictionary = {}
## Port of the server left by a crashed game that "Play" is trying to join; 0 when not trying.
var _rejoin_port := 0
## The local server being started is to go on with the saved run.
var _go_on := false
## The host left others playing on its local server.
var _left_others := false


func _ready() -> void:
	TranslationServer.set_locale("ru")
	add_child(console)
	if ModToolRun.wanted(Net.args):
		add_child(ModToolRun.new())
		return
	Perf.enabled = Net.has_arg("perf")
	Abilities.no_cooldowns = Net.has_arg("no-cooldowns")
	Abilities.infinite_mana = Net.has_arg("infinite-mana")
	if Perf.enabled and not Net.has_arg("server"):
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if Net.has_arg("quit-after-sec"):
		get_tree().create_timer(float(Net.arg("quit-after-sec")), true, false, true).timeout.connect(_quit_with_report)
	if Net.has_arg("server"):
		_run_server()
		return
	Settings.load_file()
	Profile.load_file()
	Settings.apply()
	InputSetup.apply()
	Mods.load_all("client")
	Profile.earn_past()
	# After the mods: theirs is the look it puts in.
	UiTheme.install()
	Mods.apply_language()
	InputSetup.apply_mods()
	AbilityBinds.load_saved()
	TextScale.ensure_added(self)
	Gamepad.ensure_added(self).lost.connect(_on_pad_lost)
	_open_console()
	add_child(StatsOverlay.new(func() -> World: return world))
	add_child(DynamicResolution.new(_in_match))
	Net.welcomed.connect(_on_welcomed)
	Net.rejected.connect(_on_rejected)
	Net.connection_failed.connect(_on_connection_failed)
	Net.server_lost.connect(_on_server_lost)
	ServerBook.load_file()
	Net.player_name = Net.arg("name", Profile.data.name if Profile.data.name != "" else "Player%d" % (randi() % 1000))
	if not Net.has_arg("character") and Profile.data.character != "":
		Net.args["character"] = Profile.data.character
	elif Net.has_arg("character"):
		Net.args["character"] = FormerIds.hero(Net.arg("character"))
	if Net.has_arg("connect"):
		_connect(Net.arg("connect"))
	else:
		# Not over a page of the menu that was asked for.
		if LogoIntro.wanted() and not Net.has_arg("menu"):
			_logo = LogoIntro.new()
			_logo.still = not Settings.values.menu_motion
		_show_menu()
		# Last, so that it is the first to hear a key.
		if _logo:
			add_child(_logo)


## A match is on screen, not behind the loading screen: DynamicResolution may hold its frame rate.
func _in_match() -> bool:
	return world != null and world.local_player != null and world.loading_screen == null and not world.loading_level


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		Net.stop_local_server()
	elif what == NOTIFICATION_PREDELETE:
		_free_closed_lobby()


func _process(_delta: float) -> void:
	var died := _deadline > 0 and Net.local_server_pid > 0 and not OS.is_process_running(Net.local_server_pid) \
		and not ModStart.of_local_server(Net.local_server_pid).is_empty()
	if _deadline > 0 and (died or Time.get_ticks_msec() > _deadline) and _rejoin_port == 0:
		Net.disconnect_from_server()
		_not_answered()
	if Perf.enabled and world and not world.is_server and world.enemy_view:
		Perf.value("fps", Performance.get_monitor(Performance.TIME_FPS))
		Perf.maybe_report("client", "enemies=%d process=%.2fms draw_calls=%d | " % [
			world.enemy_view.cur.size(),
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])


# --- Server ------------------------------------------------------------------

func _run_server() -> void:
	Engine.max_fps = 120
	Mods.load_all("server")
	var modpack := _load_modpack()
	if modpack.error != "":
		printerr("[server] %s" % modpack.error)
		get_tree().quit(1)
		return
	var port := int(Net.arg("port", str(Net.DEFAULT_PORT)))
	var run_seed := int(Net.arg("seed", str(randi())))
	var settings := MatchSettings.new()
	settings.load_from(Modpack.config_path(), Net.args)
	var own_packs_off := settings.packs_off.duplicate()
	var going_on := _saved_run(settings)
	if going_on.is_empty():
		return  # quitting: the saved run cannot be read
	if not going_on.save.is_empty():
		run_seed = int(going_on.save.seed)
	# More room than any limit, so that one too many is told why.
	var err := Net.start_server(port, MatchSettings.MAX_PLAYERS + 4)
	if err != OK:
		printerr("[server] cannot listen on port %d: %s" % [port, error_string(err)])
		get_tree().quit(1)
		return
	var with_lobby := not Net.has_arg("no-lobby")
	Net.server_info = {"seed": run_seed, "modpack": modpack.mods, "lobby": with_lobby,
		"mods": _mod_list(modpack.mods)}
	if going_on.refuse != "":
		Net.server_info["refuse"] = going_on.refuse
	world = World.new()
	world.name = "World"
	add_child(world)
	GameModeDef.select(settings.mode)
	RunOptions.select(settings.run_options())
	world.new_seeds = not Net.has_arg("seed")
	world.setup_server(run_seed, going_on.save)
	# A server that could not go on with the save it was asked for must leave it as it is.
	world.keeper.path = "" if going_on.refuse != "" else RunSave.server_path(Net.args)
	world.entered.connect(console.player_entered)
	world.load_control.set_budget(settings.tick_budget_ms)
	world.cores.set_wish(settings.cores)
	# Only the game's own local server has a host: the game handed it the secret.
	var secret := OS.get_environment(Net.HOST_SECRET_ENV) if Net.has_arg("local") else ""
	OS.unset_environment(Net.HOST_SECRET_ENV)
	# Lets a restarted host tell its own server from another one, without saying the secret.
	if secret != "":
		Net.server_info["host_id"] = secret.sha256_text()
	Net.server_info["name"] = settings.server_name
	var lobby := Lobby.new()
	add_child(lobby)
	lobby.countdown_length = float(Net.arg("lobby-countdown", str(Lobby.COUNTDOWN)))
	lobby.setup_server(world, settings, with_lobby, secret)
	lobby.server_packs_off = own_packs_off
	chat = Chat.new()
	add_child(chat)
	chat.setup_server(world)
	world.chat = chat
	if settings.announce:
		var id := "%08x" % (randi() & 0x7fffffff)
		var announcer := Announcer.new(func() -> Dictionary: return Announcer.describe(id, port, settings, world, lobby))
		add_child(announcer)
		if not announcer.start():
			print("[server] no free port to answer those who look for servers")
	print("[server] listening on %d, seed %d" % [port, run_seed])


## The saved run to go on with (--continue, or "continue" among the settings of server.cfg): {"save": RunSave's, {} for a
## new run, "refuse": what a local server tells its player who asked for a save that cannot be read}. {}: the server
## stops, so that nothing takes that save's place.
func _saved_run(settings: MatchSettings) -> Dictionary:
	if not settings.continue_run:
		return {"save": {}, "refuse": ""}
	var path := RunSave.path_of(Net.args)
	var found := RunSave.load_file(path)
	if found.error == "":
		found.error = RunKeeper.unfit(found.save)
	if found.error == "":
		# What is the run's own wins; how many may join is the server's, except where its host chose it.
		var saved: Dictionary = found.save
		settings.merge({"mode": saved.level.mode, "difficulty": saved.level.options.difficulty,
			"modifiers": saved.level.options.modifiers, "packs_off": saved.level.options.packs_off,
			"friendly_fire": saved.settings.friendly_fire})
		if Net.has_arg("local"):
			settings.merge({"max_players": saved.settings.max_players, "max_enemies": saved.settings.max_enemies})
		return {"save": saved, "refuse": ""}
	if Net.has_arg("local"):
		printerr("[server] cannot go on with the saved run %s: %s" % [path, found.error])
		return {"save": {}, "refuse": RunSave.error_key(found.error)}
	if found.error == "none":
		print("[server] no saved run at %s yet: a new one" % path)
		return {"save": {}, "refuse": ""}
	printerr("[server] cannot go on with the saved run %s: %s. Move the file away to start a new run." % [path, found.error])
	get_tree().quit(1)
	return {}


## The modpack must describe what this server actually runs, or clients cannot match it.
func _load_modpack() -> Dictionary:
	var result := Modpack.load_config(Modpack.config_path())
	if result.error != "":
		return result
	for entry: Dictionary in result.mods:
		if entry.side == "client":
			continue
		var info := Mods.find(entry.id)
		if info != null and not info.refused.is_empty():
			result.error = "modpack mod '%s' was not started: %s" % [entry.id, ModRequirements.describe(info.refused)]
		elif info == null or not Mods.is_loaded(entry.id):
			result.error = "modpack mod '%s' is not installed or is disabled; put %s.pck into %s" % [
				entry.id, entry.id, Mods.external_dir()]
		elif info.side != entry.side:
			result.error = "modpack mod '%s': side is '%s' in server.cfg but '%s' in mod.json" % [
				entry.id, entry.side, info.side]
	result.mods = Modpack.with_sources(result.mods, Mods.loaded)
	var listed: Array = result.mods.map(func(e: Dictionary) -> String: return e.id)
	for info in Mods.loaded:
		if info.side == "both" and not info.builtin and info.id not in listed:
			print("[server] warning: '%s' is not in the modpack, clients cannot download it" % info.id)
	return result


## What the lobby lists: the mods this server runs, and the modpack's client mods, which it does not load.
func _mod_list(modpack: Array) -> Array:
	var out: Array = []
	for info in Mods.loaded:
		out.append({"id": info.id, "name": info.name, "version": info.version, "side": info.side})
	for entry: Dictionary in modpack:
		if entry.side == "client":
			out.append({"id": entry.id, "name": entry.id, "version": entry.repo.get_slice("@", 1),
				"side": "client"})
	return out


# --- Client ------------------------------------------------------------------

func _open_console() -> void:
	console.leave_requested.connect(_on_console_leave)
	console.connect_requested.connect(func(address: String) -> void:
		_on_console_leave()
		_connect(address))
	console.quit_requested.connect(func() -> void:
		Net.stop_local_server()
		get_tree().quit())
	if not Net.has_arg("bot"):
		add_child(ConsoleWindow.new(console))
		chat_view = ChatView.new(console)
		add_child(chat_view)


## Only what is there can be left.
func _on_console_leave() -> void:
	if world or _lobby:
		_leave_game()


func _show_menu() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if menu == null:
		menu = MainMenu.new()
		var layer := CanvasLayer.new()
		layer.name = "Menu"
		add_child(layer)
		layer.add_child(menu)
		menu.play_requested.connect(_on_play)
		menu.continue_requested.connect(_on_continue)
		menu.connect_requested.connect(func(pname: String, address: String) -> void:
			Profile.set_choice(pname, Net.arg("character"))
			Net.player_name = pname
			_address = ""  # a new try, with all its attempts
			_connect(address))
		if not ModStart.stopped.is_empty():
			# Before all else: the player has to know why there are no mods.
			var stopped := ModStartDialog.new()
			stopped.note = ModStart.stopped
			menu.add_child(stopped)
		elif Net.arg("menu") == "mods":
			menu.open_mods()
		elif Net.arg("menu") == "settings":
			menu.open_settings()
		elif Net.arg("menu") == "stats":
			menu.open_stats()
		elif Net.arg("menu") == "characters":
			menu.show_select()
		elif AccessOffer.due():
			# Before the intro: what it offers (subtitles, fewer flashes) is for the intro too.
			var offer := AccessOffer.new()
			offer.closed.connect(func() -> void:
				if IntroScreen.due():
					_play_opening())
			menu.add_child(offer)
		elif IntroScreen.due():
			_play_opening()
	menu.get_parent().visible = true


## The opening before the first run, once the logo no longer hides it.
func _play_opening() -> void:
	if is_instance_valid(_logo):
		_logo.leaving.connect(menu.play_intro)
	else:
		menu.play_intro()


## Go on with the saved run. A local server of this game that still runs it (the host left and others play on) is
## gone back to instead.
func _on_continue(pname: String) -> void:
	_on_play(pname, true)


func _on_play(pname: String, go_on: bool = false) -> void:
	Profile.set_choice(pname, Net.arg("character"))
	Net.player_name = pname
	_go_on = go_on
	if go_on and _left_others and Net.local_server_running():
		_connect(Net.local_address())
		return
	# A game that crashed leaves its server running: its host goes back to it.
	var port := LocalServerRecord.find_orphan()
	if port < 0:
		_start_local_server()
		return
	_rejoin_port = port
	_connect("127.0.0.1:%d" % port)
	await get_tree().create_timer(REJOIN_TIMEOUT).timeout
	if _rejoin_port == port:
		_give_up_rejoin()


## The server left behind is not ours to host, or does not answer: a new one, as if there had been none.
func _give_up_rejoin() -> void:
	var port := _rejoin_port
	_rejoin_port = 0
	print("[client] cannot rejoin the server on %d, starting a new one" % port)
	LocalServerRecord.remove(port)
	_address = ""
	Net.disconnect_from_server()
	_start_local_server()


func _start_local_server() -> void:
	_left_others = false
	menu.set_status(tr("MENU_STARTING_SERVER"))
	# A port of our own: on the default one an older game's server may be listening, and we would join it.
	var port := Net.find_free_port()
	if port < 0 or not Net.launch_local_server(port, ["--continue"] if _go_on else []):
		menu.set_failure(tr("MENU_CONNECT_FAILED") % "localhost")
		return
	await get_tree().create_timer(1.0).timeout
	_connect("127.0.0.1:%d" % port)


func _connect(typed: String) -> void:
	var address := ServerBook.normalize(typed)
	if address == "":
		_address = typed
		_join_failed(tr("SERVERS_BAD_ADDRESS"), false)
		return
	if address != _address:
		_attempts = 0
		var local := address.begins_with("127.0.0.1") or address.begins_with("localhost")
		_deadline = Time.get_ticks_msec() + int((LOCAL_CONNECT_DEADLINE if local else CONNECT_DEADLINE) * 1000.0)
	_address = address
	if menu:
		menu.set_status(tr("MENU_CONNECTING") % address)
	var err := Net.connect_to(address.get_slice(":", 0), int(address.get_slice(":", 1)))
	if err != OK:
		_on_connection_failed()


func _on_connection_failed() -> void:
	if _rejoin_port > 0:
		_give_up_rejoin()
		return
	_attempts += 1
	if _attempts < CONNECT_RETRIES:
		var address := _address
		await get_tree().create_timer(0.5).timeout
		if address == _address:
			_connect(address)
		return
	_not_answered()


func _not_answered() -> void:
	var ip := _address.get_slice(":", 0)
	var refused := ip.is_valid_ip_address() and LocalNetwork.refused(ip)
	_join_failed(tr("JOIN_FAILED_REFUSED" if refused else "JOIN_FAILED_NO_ANSWER") % _address, true, refused)


## Says why joining did not work and, unless it is no use, offers to try the same server again.
## refused: the system does not let the game into the local network, its settings do.
func _join_failed(text: String, retry: bool = true, refused: bool = false) -> void:
	var address := _address
	_deadline = 0
	_address = ""
	print("[client] cannot connect to %s%s" % [address, ": the system does not let the game into the network" if refused else ""])
	if Net.has_arg("bot"):
		get_tree().quit(1)
		return
	_show_menu()
	if _server_stopped_in_mods(address):
		return
	menu.set_failure(text)
	if retry:
		menu.open_join_failed(text, refused).retry_requested.connect(_connect.bind(address))


## Whether the server this game started never got through starting its mods; if so, says so and offers the way out.
func _server_stopped_in_mods(address: String) -> bool:
	var pid := Net.local_server_pid
	if pid <= 0 or not address.begins_with("127.0.0.1:"):
		return false
	var note := ModStart.of_local_server(pid)
	if note.is_empty():
		return false
	Net.stop_local_server()
	ModStart.forget_local_server(pid)
	menu.set_failure(tr("MODS_STOPPED_TITLE"))
	var stopped := ModStartDialog.new()
	stopped.note = note
	stopped.without_mods = false
	menu.add_child(stopped)
	return true


func _on_welcomed(info: Dictionary) -> void:
	_attempts = 0
	_deadline = 0
	var secret := Net.host_secret_for(_address, info)
	if _rejoin_port > 0:
		if secret == "":
			_give_up_rejoin.call_deferred()
			return
		_rejoin_port = 0
	# Another's server is worth remembering; our own is one click of "Play" away.
	if secret == "":
		ServerBook.add_recent(_address, str(info.get("name", "")))
	_info = info
	_remove_lobby()
	_lobby = Lobby.new()
	add_child(_lobby)
	_lobby.state_changed.connect(_on_lobby_state)
	_lobby.start_requested.connect(_enter_world)
	chat = Chat.new()
	add_child(chat)
	chat.setup_client()
	if chat_view:
		chat_view.set_chat(chat)
	print("[client] joined as %s" % Net.player_name)
	# The server answers with the lobby's state, or tells to enter the match.
	# Before joining: what is open goes into the run from its first moment.
	Unlocks.forget()
	Achievements.send_claim()
	Journal.listen()
	_lobby.send_join(Net.arg("character"), secret, Profile.data.packs_off)


func _on_lobby_state(state: Dictionary) -> void:
	_leave_world()
	if not _in_lobby:
		_in_lobby = true
		_open_lobby_screen()
	if _lobby_screen:
		_lobby_screen.show_state(state, multiplayer.get_unique_id())
	# Test bots (and --autoplay recordings) are ready at once.
	if (Net.has_arg("bot") or Net.has_arg("autoplay")):
		var row := _lobby.own_row()
		if not row.is_empty() and not row[3]:
			_lobby.send_ready(true)


func _open_lobby_screen() -> void:
	if menu:
		menu.get_parent().visible = false
	print("[client] in the lobby")
	if Net.has_arg("bot"):
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var layer := CanvasLayer.new()
	layer.name = "LobbyUI"
	add_child(layer)
	_lobby_screen = LobbyScreen.new()
	_lobby_screen.server_mods = _info.get("mods", [])
	_lobby_screen.addresses = LobbyScreen.friend_addresses(_address, IP.get_local_addresses())
	layer.add_child(_lobby_screen)
	_lobby_screen.ready_toggled.connect(_lobby.send_ready)
	_lobby_screen.character_chosen.connect(_lobby.send_character)
	_lobby_screen.character_chosen.connect(func(id: String) -> void: Profile.set_choice("", id))
	_lobby_screen.settings_changed.connect(_lobby.send_settings)
	_lobby_screen.packs_changed.connect(func(off: Array) -> void:
		Profile.set_packs_off(off)
		_lobby.send_packs(Profile.data.packs_off))
	_lobby_screen.team_chosen.connect(_lobby.send_team)
	_lobby_screen.leave_requested.connect(_leave_game, CONNECT_DEFERRED)
	if chat_view:
		chat_view.set_lobby(true)
		_lobby_screen.chat_requested.connect(chat_view.open)


## `later`: it goes with the match (_closed_lobby).
func _close_lobby_screen(later: bool = false) -> void:
	_in_lobby = false
	if _lobby_screen:
		var layer := _lobby_screen.get_parent()
		remove_child(layer)  # at once: its stage must not share the viewport with the match
		if later:
			_free_closed_lobby()
			_closed_lobby = layer
		else:
			layer.queue_free()
		_lobby_screen = null


func _free_closed_lobby() -> void:
	if is_instance_valid(_closed_lobby):
		_closed_lobby.free()
	_closed_lobby = null


func _remove_lobby() -> void:
	_close_lobby_screen()
	if _lobby:
		remove_child(_lobby)  # at once: the next one takes the same name
		_lobby.queue_free()
		_lobby = null
	if chat:
		if chat_view:
			chat_view.set_chat(null)
		remove_child(chat)
		chat.queue_free()
		chat = null


func _leave_world() -> void:
	_free_closed_lobby()
	if world == null:
		return
	_close_game_menu(false)
	remove_child(world)
	world.queue_free()
	world = null
	console.left_match()


## The run starts (or is already going on): the match itself.
func _enter_world() -> void:
	if world:
		return
	_close_lobby_screen(true)
	if menu:
		menu.get_parent().visible = false
	if chat_view:
		chat_view.set_lobby(false)
	world = World.new()
	world.name = "World"
	world.chat = chat
	add_child(world)
	_info["level"] = _lobby.level_info
	world.leave_requested.connect(_leave_game, CONNECT_DEFERRED)
	# Not while recording frames for a test: the window must not take the user's mouse.
	if not Net.has_arg("bot") and not OS.has_feature("movie"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	# Takes seconds with a picture. The in-game menu works meanwhile; leaving through it frees the world, and nothing
	# below happens then.
	await world.setup_client(_info, Net.has_arg("bot"))
	if _game_menu and world.hud:
		world.hud.menu_open = true
	# Test switch (--hold=action,action): keeps these actions pressed, e.g. to record held-key UI.
	for action in Net.arg("hold", "").split(",", false):
		if InputMap.has_action(action):
			Input.action_press(action)
	# Test switch (--menu=game, --menu=game-settings): opens the in-game menu at once, e.g. to record it.
	if Net.arg("menu").begins_with("game"):
		var game_menu := _open_game_menu()
		if Net.arg("menu") == "game-settings":
			game_menu.open_settings()


func _on_rejected(reason: String, details: Dictionary) -> void:
	# Leave now: the server kicks us shortly, which would look like a lost connection.
	Net.disconnect_from_server.call_deferred()
	var parts := reason.split("|")
	# A server left by a game of another version is of no use; one with other mods is still ours.
	if _rejoin_port > 0 and parts[0] == "REJECT_PROTOCOL":
		_give_up_rejoin.call_deferred()
		return
	# The server this game started cannot read the save: it is of no use.
	if parts[0].begins_with("REJECT_SAVE"):
		Net.stop_local_server.call_deferred()
	_rejoin_port = 0
	_deadline = 0
	var text := tr(parts[0])
	if parts.size() == 3:
		text = text % [parts[1], parts[2]]
	print("[client] rejected: %s" % text)
	if parts[0] == "REJECT_MODS" and _offer_mods(details):
		return
	if Net.has_arg("bot"):
		get_tree().quit(2)
		return
	# A server of ours that cannot read the save has been stopped: there is nothing to try again.
	_join_failed(tr("MENU_REJECTED") % text, not parts[0].begins_with("REJECT_SAVE"))


## Handles a mod mismatch. Returns false if there is nothing to offer.
func _offer_mods(details: Dictionary) -> bool:
	var plan := Modpack.plan(details.get("required", []), details.get("modpack", []))
	var same_set := Net.has_arg("mod-set") and Net.arg("mod-set") == ",".join(plan.mod_set)
	if plan.missing.is_empty() and plan.download.is_empty() and same_set:
		return false  # Already restarted with this set: restarting again would loop.
	if not Net.has_arg("bot"):
		_show_menu()
		menu.set_failure("")
		var dialog := menu.open_join_dialog(plan)
		dialog.confirmed.connect(_apply_mods.bind(plan, dialog))
		var address := _address
		dialog.retry_requested.connect(func() -> void:
			_address = ""
			_connect(address))
		return true
	for entry: Dictionary in plan.download:
		print("[client] server needs %s@%s from %s" % [entry.id, entry.version, entry.repo])
	if not plan.missing.is_empty():
		print("[client] cannot get: %s" % ", ".join(plan.missing))
		return false
	if not Net.has_arg("accept-mods"):
		print("[client] pass --accept-mods to download")
		return false
	_apply_mods(plan, null)
	return true


## Downloads what is missing, then restarts the client into the server's mod set.
func _apply_mods(plan: Dictionary, dialog: JoinModsDialog) -> void:
	if not plan.download.is_empty():
		var downloader := ModDownloader.new()
		add_child(downloader)
		if dialog:
			downloader.progress.connect(dialog.show_progress)
		var errors := await downloader.download(plan.download)
		downloader.queue_free()
		if not errors.is_empty():
			for line in errors:
				print("[client] download failed: %s" % line)
			if dialog:
				dialog.show_failure(errors)
			else:
				get_tree().quit(2)
			return
	print("[client] restarting with mods: %s" % ",".join(plan.mod_set))
	if not Net.restart_client({"connect": _address, "name": Net.player_name, "mod-set": ",".join(plan.mod_set)}):
		if dialog:
			dialog.show_failure(PackedStringArray([tr("JOIN_MODS_RESTART_FAILED")]))
		else:
			get_tree().quit(2)
		return
	get_tree().quit()


func _on_server_lost() -> void:
	# Also before the welcome: nothing is waited for any more.
	_deadline = 0
	_address = ""
	_leave_world()
	_remove_lobby()
	print("[client] server lost")
	if Net.has_arg("bot"):
		get_tree().quit(3)
		return
	_show_menu()
	menu.show_home()
	menu.set_failure(tr("MENU_SERVER_LOST"))


# --- In-game menu (Esc) -------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if world == null or world.is_server or world.is_bot or not event.is_action_pressed("toggle_mouse"):
		return
	get_viewport().set_input_as_handled()
	if _game_menu:
		_close_game_menu()
	else:
		_open_game_menu()


## The player whose gamepad is gone gets the menu; the match goes on for the others.
func _on_pad_lost() -> void:
	if world and not world.is_server and not world.is_bot and _game_menu == null:
		_open_game_menu()


func _open_game_menu() -> GameMenu:
	var layer := CanvasLayer.new()
	layer.name = "GameMenu"
	layer.layer = 10
	add_child(layer)
	_game_menu = GameMenu.new()
	_game_menu.world = world
	layer.add_child(_game_menu)
	_game_menu.resume_requested.connect(_close_game_menu)
	_game_menu.leave_requested.connect(_leave_game)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if world.hud:
		world.hud.menu_open = true
	return _game_menu


func _close_game_menu(back_to_game: bool = true) -> void:
	if _game_menu:
		_game_menu.get_parent().queue_free()
		_game_menu = null
	if not back_to_game or world == null:
		return
	# Ability keys may have been rebound.
	if world.hud:
		world.hud.menu_open = false
		world.hud.refresh_items()
	if not OS.has_feature("movie") and not world.run_over:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Leaves the run for the main menu. A server this client started goes on while others play on it.
func _leave_game() -> void:
	_close_game_menu(false)
	if world and Net.local_server_pid > 0 and not world.run_over:
		_left_others = world.players.size() > 1
		# Alone, the run stops here: going on with it starts from the save, as the pause menu said.
		if not _left_others:
			Net.stop_local_server()
	Net.server_lost.disconnect(_on_server_lost)
	Net.disconnect_from_server()
	Net.server_lost.connect(_on_server_lost)
	_leave_world()
	_remove_lobby()
	_address = ""
	_deadline = 0
	print("[client] left the game")
	_show_menu()
	menu.show_home()


## Used by tests: prints a one-line summary and exits.
func _quit_with_report() -> void:
	if world and world.is_server:
		print("[report] server time=%.1f difficulty=%.2f players=%d enemies=%d kills=%d chests=%d shots=%d dmg_taken=%.0f enemy_mod_item_procs=%d" % [
			world.run_time, world.difficulty, world.players.size(), world.enemies.alive_count,
			world.counters.kills, world.counters.chests, world.counters.shots, world.counters.player_damage_taken, world.counters.enemy_items_procs])
		print("[report] server effects=%s abilities=%s projectiles=%d projectile_hits=%d" % [world.counters.effects,
			world.counters.abilities, world.counters.projectiles, world.counters.projectile_hits])
		print("[report] server crouch_time=%.1f crouch_attack_presses=%d (refused)" % [world.counters.crouch_time,
			world.counters.crouch_attack_presses])
	elif world and world.local_player:
		var p := world.local_player
		print("[report] client %s hp=%.0f gold=%.0f items=%s enemies_seen=%d players_seen=%d" % [
			p.player_name, p.hp, p.gold, p.items, world.enemy_view.cur.size(), world.players.size()])
		print("[report] client %s mana=%.0f abilities=%s corrections=%d max_correction=%.2f" % [
			p.player_name, p.mana, p.ability_state, p.corrections, p.max_correction])
	else:
		print("[report] no world")
	for row: Dictionary in ModProfiler.report():
		print("[report] mod cost %s: %.3f ms a frame, %.3f ms a tick, most in %s (%.3f ms), %d calls" % [row.mod,
			row.frame_ms, row.tick_ms, row.top, row.top_ms, row.calls])
	Net.stop_local_server()
	get_tree().quit()
