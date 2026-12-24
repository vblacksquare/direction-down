extends Node
## The chat: what is stripped from a line, the limits, the server's notices, commands for everyone, the window
## and the wheel of phrases, muting, and, between a real server process and this client, the round trip. Exits
## with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/chat.gd


## A server's chat that writes down what it would send.
class Probe extends Chat:
	var told: Array = []

	func _listeners() -> Array:
		return [1, 2]

	func tell(peer: int, key: String, values: Array = []) -> void:
		told.append([peer, key, values])


var _world: World
var _mutes := OS.get_temp_dir().path_join("dd_chat_test_%d.cfg" % OS.get_process_id())
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Settings.load_file("user://chat_test_%d.cfg" % OS.get_process_id())
	Settings.read_only = true
	UiTheme.install()
	InputSetup.apply()
	Mods.load_all("client")
	InputSetup.apply_mods()
	_check_keys()
	_check_clean()
	_check_console()
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames == 4:
		set_physics_process(false)
		_run()


func _run() -> void:
	_check_notices()
	await _check_network()
	DirAccess.remove_absolute(_mutes)
	print("[test] chat: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_keys() -> void:
	_check("Enter opens the chat", Binds.text(Binds.event_of("chat")), "Enter")
	_check("T holds the wheel of phrases", Binds.text(Binds.event_of("phrase_wheel")), "T")
	_check("... and the d-pad's left", Binds.encode(Binds.pad_of("phrase_wheel")), "joy:%d" % JOY_BUTTON_DPAD_LEFT)
	_check("every phrase has its words", PhraseWheel.phrases().filter(func(p: PhraseDef) -> bool:
		return tr(p.text_key) == p.text_key).map(func(p: PhraseDef) -> String: return p.id), [])


func _check_clean() -> void:
	_check("plain words stay", Chat.clean("  Привет, ребята!  "), "Привет, ребята!")
	_check("control and invisible characters go", Chat.clean("a\u0007b\u200bc\u202ed\nline\ttab"), "abcd line tab")
	_check("tags of rich text go", Chat.clean("[b]bold[/b] [color=#ff0000]red[/color] [url=http://x]x[/url]"), "bold red x")
	_check("... also one built around another", Chat.clean("[[b]b]x[[/b]/b]"), "x")
	_check("brackets that are no tag stay", Chat.clean("вышка [3] готова [ok]"), "вышка [3] готова [ok]")
	_check("a long line is cut", Chat.clean("я".repeat(1000)).length(), Chat.MAX_TEXT)
	_check("nothing but spaces is nothing", Chat.clean(" \u200b \n "), "")
	_check("a notice takes its values", Chat.format("CHAT_REVIVED_BY", ["A", "B"]), "A поднимает игрока B")
	_check("... translates those that ask", Chat.format("CHAT_TOOK", ["A", {"tr": "RARITY_RED"}, {"tr": "PHRASE_YES"}]),
		"A берёт карту (%s): Да" % tr("RARITY_RED"))
	_check("... and does not break on the wrong number", Chat.format("CHAT_DIED", ["A", "B"]), "%s погибает A B")


func _check_console() -> void:
	var console := Console.new()
	add_child(console)
	var plain := CommandDef.new({"id": "test_plain"})
	var open := CommandDef.new({"id": "test_open", "everyone": true})
	_check("a command is the host's unless it is for everyone", [console.allowed(5, plain), console.allowed(5, open)],
		[false, true])
	console.queue_free()


func _check_notices() -> void:
	var chat := Probe.new()
	add_child(chat)
	chat.setup_server(_world)
	Net.accepted_peers = {1: "Me", 2: "Mate"}
	var start := _world.level.player_spawn_point(_world.rng)
	var me := _world._create_player(1, "Me", false, start)
	var mate := _world._create_player(2, "Mate", false, start + Vector3(1.5, 0.0, 0.0))
	for p: Player in [me, mate]:
		_world.set_character(p, "spearman")
		p.hp = p.stats["max_health"]
	var ref := {"kind": "player", "id": 2}
	_world.on_killed({"kind": "none"}, ref, {})
	_check("a death is told to everyone", chat.told, [[1, "CHAT_DIED", ["Mate"]], [2, "CHAT_DIED", ["Mate"]]])
	chat.told.clear()
	_world.revive_player(ref, {"kind": "player", "id": 1})
	_check("... a revival with who did it", chat.told.map(func(t: Array) -> Array: return [t[1], t[2]]),
		[["CHAT_REVIVED_BY", ["Me", "Mate"]], ["CHAT_REVIVED_BY", ["Me", "Mate"]]])
	chat.told.clear()
	var red: ItemDef = null
	var white: ItemDef = null
	for item: ItemDef in Content.items.values():
		if not item.hidden and item.rarity == "red" and red == null:
			red = item
		if not item.hidden and item.rarity == "white" and white == null:
			white = item
	_world.give_item(me, white.id)
	_check("an everyday card is not news", chat.told, [])
	_world.give_item(me, red.id)
	_check("a red one is", [chat.told.size(), chat.told[0][1], chat.told[0][2][2]], [2, "CHAT_TOOK", {"tr": red.name_key}])
	chat.told.clear()
	chat._on_left(2, "Ma[b]te\u202e")
	_check("who leaves is told, by a clean name", chat.told[0][2], ["Mate"])
	chat.told.clear()

	var seen: Array = []
	var hook := func(ctx: Dictionary) -> void:
		seen.append([ctx.name, ctx.text, ctx.phrase])
		ctx.cancel = ctx.text == "секрет"
	Hooks.on("chat.message", hook)
	chat._limit = RateLimit.new(1000.0, 1000.0)
	_check("a line goes out through the hook", [chat.say(1, "[b]всем[/b] привет"), seen.back()],
		[true, ["Me", "всем привет", ""]])
	_check("... which can stop it", chat.say(1, "секрет"), false)
	_check("an empty line goes nowhere", chat.say(1, "  \u200b "), false)
	_check("an unknown phrase neither", chat.say_phrase(1, "nonsense"), false)
	_check("... a known one does", chat.say_phrase(1, "help"), true)
	_check("nobody speaks who was not let in", chat.say(9, "я тут"), false)
	chat._limit = RateLimit.new(5.0, 0.8, 0.0)
	var passed := 0
	for i in 20:
		passed += int(chat.say(2, "спам %d" % i))
	_check("a flood is cut", passed <= 6, true)
	_check("... and the flooder told", chat.told.any(func(t: Array) -> bool: return t[0] == 2 and t[1] == "CHAT_SLOW"), true)
	Hooks.off("chat.message", hook)
	chat.free()
	_world.queue_free()


func _check_network() -> void:
	await get_tree().process_frame
	# The RPCs need the same paths as in the game: /root/Main/...
	var main := Node.new()
	main.name = "Main"
	get_tree().root.add_child(main)
	var lobby := Lobby.new()
	main.add_child(lobby)
	var welcomed: Array = []
	Net.welcomed.connect(func(info: Dictionary) -> void: welcomed.append(info))
	Net.player_name = "Tester"
	var port := int(OS.get_environment("PORT")) if OS.get_environment("PORT") != "" else Net.find_free_port()
	_check("the server starts", Net.launch_local_server(port), true)
	for attempt in 40:
		if welcomed.is_empty() and Net.connect_to("127.0.0.1", port) == OK:
			for i in 20:
				await get_tree().create_timer(0.1).timeout
				if not welcomed.is_empty():
					break
			if welcomed.is_empty():
				Net.disconnect_from_server()
	_check("the client joins", welcomed.is_empty(), false)
	if welcomed.is_empty():
		Net.stop_local_server()
		return
	var chat := Chat.new()
	main.add_child(chat)
	chat.setup_client(_mutes)
	var view := ChatView.new()
	add_child(view)
	view.set_chat(chat)
	view.set_lobby(true)
	await _until(func() -> bool: return not chat.people.is_empty())
	_check("the chat is told who is here", Array(chat.people), ["Tester"])

	_check("a line is sent", chat.send("привет [i]всем[/i]"), true)
	await _until(func() -> bool: return not chat.lines.is_empty())
	_check("... and comes back clean, with my name", [chat.lines.back().name, chat.lines.back().text],
		["Tester", "привет всем"])
	await get_tree().process_frame
	_check("... on screen while the window is closed", view.feed_lines(), PackedStringArray(["Tester: привет всем"]))
	await get_tree().create_timer(0.5).timeout
	view.say_phrase("help")
	await _until(func() -> bool: return chat.lines.size() >= 2)
	_check("a phrase reads in my language", ChatView.written(chat.lines.back()), "Tester: Помогите!")

	_check_window(view, chat)
	await _check_wheel(view, chat)

	chat.mute("Tester", true)
	await get_tree().create_timer(2.0).timeout
	var had := chat.lines.size()
	chat.send("меня не слышно")
	await get_tree().create_timer(0.6).timeout
	_check("a muted player is not heard", chat.lines.size(), had)
	await get_tree().create_timer(2.0).timeout
	had = chat.lines.size()
	for i in 12:
		chat.send("спам %d" % i)
	await get_tree().create_timer(1.0).timeout
	var got: Array = chat.lines.slice(had)
	_check("the server cuts a flood", got.filter(func(l: Dictionary) -> bool: return l.kind == "say").size() <= 7, true)
	_check("... and says so", got.any(func(l: Dictionary) -> bool: return l.kind == "system" and l.key == "CHAT_SLOW"), true)

	Settings.values.chat = false
	view.open()
	await get_tree().create_timer(0.1).timeout
	_check("the setting hides the chat", [view.is_open(), view.get_node("Feed").visible], [false, false])
	Settings.values.chat = true

	view.queue_free()
	Net.disconnect_from_server()
	Net.stop_local_server()
	chat.mute("Tester", true)
	# Offline, so it asks no server who is there.
	var again := Chat.new()
	add_child(again)
	again.setup_client(_mutes)
	_check("muting is remembered for next time", again.is_muted("Tester"), true)
	again.queue_free()
	main.queue_free()


func _check_window(view: ChatView, chat: Chat) -> void:
	TestPad.plug()
	view.open()
	_check("the window opens", view.is_open(), true)
	var names: Array = PadNav.focusables(view.get_node("Page")).map(func(c: Control) -> String: return str(c.name))
	_check("a gamepad reaches the line, send and close", ["Line", "Send", "Close"].all(func(n: String) -> bool:
		return n in names), true)
	_check("... and every phrase", view.get_node("Page").find_child("Phrases", true, false).get_child_count(),
		Content.phrases.size())
	chat.mute("Grumbler", true)
	_check("a muted one can be heard again from here",
		view.get_node("Page").find_child("People", true, false).get_child(0).text, "Снова слышать: Grumbler")
	chat.mute("Grumbler", false)
	TestPad.key(KEY_ESCAPE)
	_check("Esc closes it", view.is_open(), false)
	TestPad.key(KEY_ENTER)
	_check("Enter opens it", view.is_open(), true)
	view.submit("")
	_check("... and an empty line closes it", view.is_open(), false)
	var over := Modal.new()
	add_child(over)
	over.build("SETTINGS_TITLE")
	TestPad.key(KEY_ENTER)
	_check("... but not under a page that is open", view.is_open(), false)
	over.free()


func _check_wheel(view: ChatView, chat: Chat) -> void:
	var wheel := view.wheel
	# The server's limit; the wheel is then used within one frame, as no key is really held.
	await get_tree().create_timer(1.5).timeout
	wheel.open()
	_check("the wheel holds the phrases and a place to write",
		[wheel.entries.size(), wheel.entries[PhraseWheel.PAGE - 1]], [Content.phrases.size() + 1, null])
	_check("... and keeps the camera", Gamepad.camera_held, true)
	wheel.point(Vector2.UP)
	var had := chat.lines.size()
	wheel.choose()
	await _until(func() -> bool: return chat.lines.size() > had)
	_check("letting go says what is pointed at", [wheel.is_open(), Gamepad.camera_held, chat.lines.back().key],
		[false, false, "come"])
	wheel.open()
	wheel.turn(1)
	wheel.point(Vector2.UP)
	_check("the next page goes on", (wheel.entries[wheel.pointed] as PhraseDef).id, "yes")
	wheel.close()


func _until(done: Callable) -> void:
	for i in 600:
		if done.call():
			return
		await get_tree().create_timer(0.1).timeout


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = typeof(got) == typeof(want) and got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
