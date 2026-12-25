extends Node
## Finding servers: addresses, the question and the answer (what is refused of them), the limits, what the computer
## remembers, the page of servers, and, between real server processes and this one, who is found. Exits with code 1
## if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/server_list.gd

var _failed := 0
var _book := OS.get_temp_dir().path_join("dd_servers_test_%d.cfg" % OS.get_process_id())


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Settings.load_file("user://server_list_test_%d.cfg" % OS.get_process_id())
	Settings.read_only = true
	UiTheme.install()
	InputSetup.apply()
	Mods.load_all("client")
	InputSetup.apply_mods()
	_run()


func _run() -> void:
	await get_tree().process_frame
	_check_addresses()
	_check_packets()
	_check_answering()
	_check_settings()
	_check_book()
	await _check_finder()
	await _check_page()
	await _check_server()
	DirAccess.remove_absolute(_book)
	print("[test] server_list: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_addresses() -> void:
	_check("an address without a port gets the usual one", ServerBook.normalize(" example.org "), "example.org:27015")
	_check("... with one keeps it", ServerBook.normalize("192.168.0.7:27200"), "192.168.0.7:27200")
	_check("a link a messenger made of it", ServerBook.normalize(" https://10.118.50.28:27709/ "), "10.118.50.28:27709")
	_check("... without a port", ServerBook.normalize("http://example.org"), "example.org:27015")
	_check("... of nothing", ServerBook.normalize("https://"), "")
	_check("what is none", ["", "a b", "host:0", "host:70000", "host:x", "http://a b", "host:1:2"].map(ServerBook.normalize),
		["", "", "", "", "", "", ""])
	_check("the local network is asked by broadcast, private ones only",
		ServerFinder.broadcast_addresses(PackedStringArray(["127.0.0.1", "192.168.1.20", "8.8.4.4", "fe80::1"])),
		PackedStringArray(["127.0.0.1", "255.255.255.255", "192.168.1.255"]))
	_check("which addresses are local", ["10.1.2.3", "172.20.0.1", "172.40.0.1", "93.184.216.34"].map(ServerFinder.is_local),
		[true, true, false, false])
	_check_refused()


## A system that lets nothing into the local network is told from a server that is off.
func _check_refused() -> void:
	var asked: Array = []
	var answer := func(ok_for: Array) -> Callable:
		return func(ip: String) -> Error:
			asked.append(ip)
			return OK if ip in ok_for else FAILED
	var mine := PackedStringArray(["127.0.0.1", "192.168.1.1", "10.118.50.60", "fe80::1"])
	_check("nothing gets out: refused", LocalNetwork.refused("", mine, answer.call([])), true)
	_check("... neighbours of every network were tried, not this computer nor a network's broadcast address", asked,
		["192.168.1.2", "10.118.50.1", "10.118.50.2", "255.255.255.255"])
	_check("a network's broadcast alone gets out, as macOS has it: refused",
		LocalNetwork.refused("", mine, answer.call(["192.168.1.255", "10.118.50.255"])), true)
	_check("one neighbour can be sent to: not refused", LocalNetwork.refused("", mine, answer.call(["10.118.50.2"])), false)
	_check("no network at all: not the system's doing", LocalNetwork.refused("", PackedStringArray(["127.0.0.1"]),
		answer.call([])), false)
	asked.clear()
	_check("one server, nothing gets out: refused", LocalNetwork.refused("10.118.50.28", mine, answer.call([])), true)
	_check("... only its network was tried", asked, ["10.118.50.1", "10.118.50.2", "10.118.50.28", "255.255.255.255"])
	_check("a server that is off in an open network: not refused",
		LocalNetwork.refused("10.118.50.28", mine, answer.call(["10.118.50.1", "255.255.255.255"])), false)
	_check("this computer is always open", LocalNetwork.refused("127.0.0.1", mine, answer.call([])), false)
	_check("the internet is not guarded", LocalNetwork.refused("93.184.216.34", mine, answer.call([])), false)
	var shut := [true]
	var note := NetworkNote.new("SERVERS_REFUSED")
	note.ask = func() -> bool: return shut[0]
	add_child(note)
	_check("the list of servers says so", note.visible, true)
	shut[0] = false
	note.look()
	_check("... until the player allows it", note.visible, false)
	note.free()
	var dialog := JoinFailedDialog.new()
	dialog.reason = "why"
	dialog.refused = true
	add_child(dialog)
	_check("the way to the settings is offered", dialog.find_child("Settings", true, false) != null, true)
	dialog.free()
	dialog = JoinFailedDialog.new()
	add_child(dialog)
	_check("... only then", dialog.find_child("Settings", true, false) == null, true)
	dialog.free()


func _info(extra: Dictionary = {}) -> Dictionary:
	var info := {"id": "abc", "port": 27200, "name": "Дом", "host": "Tester", "players": 2, "max": 8, "mode": "story",
		"stage": 2, "difficulty": 3.4, "lobby": false, "version": "", "protocol": Net.protocol_id(),
		"mods": Mods.network_signature()}
	info.merge(extra, true)
	return info


func _check_packets() -> void:
	var query := Discovery.query(1234)
	_check("a question is of one size", query.size(), Discovery.QUERY_SIZE)
	_check("... and carries its number", Discovery.read_query(query), 1234)
	_check("shorter or other packets are no question",
		[Discovery.read_query(query.slice(0, 100)), Discovery.read_query(PackedByteArray([1, 2, 3]))], [-1, -1])
	var reply := Discovery.reply(1234, _info())
	_check("an answer is never longer than a question", reply.size() <= Discovery.QUERY_SIZE, true)
	var read := Discovery.read_reply(reply, 1234)
	_check("... and reads back", [read.name, read.players, read.max, read.stage, read.difficulty, read.port, read.more],
		["Дом", 2, 8, 2, 3.4, 27200, 0])
	_check("an answer to another question is dropped", Discovery.read_reply(reply, 99), {})
	var junk := "DDR1{not json".to_utf8_buffer()
	_check("so is junk", [Discovery.read_reply(junk, 1), Discovery.read_reply("hi".to_utf8_buffer(), 1)], [{}, {}])
	var long := reply.duplicate()
	long.resize(Discovery.REPLY_MAX + 1)
	_check("... and one too long", Discovery.read_reply(long, 1234), {})
	var nasty := Discovery.read_reply(Discovery.reply(5, _info({"name": "[b]X\u202e[/b]" + "я".repeat(100), "players": 1e30,
		"stage": -4, "max": "many", "mods": [1, "ok@1", "y".repeat(500)], "difficulty": "hard"})), 5)
	_check("its fields are cut to size", [nasty.name.length() <= Discovery.MAX_NAME, nasty.name.begins_with("Xя"),
		nasty.players, nasty.stage, nasty.max, nasty.difficulty], [true, true, MatchSettings.MAX_PLAYERS, 0, 0, 0.0])
	_check("... the mods too", [nasty.mods.size(), nasty.mods[0], nasty.mods[1].length()], [2, "ok@1", Discovery.MAX_MOD])
	var many: Array = range(100).map(func(i: int) -> String: return "a_rather_long_mod_id_%d@10.20.30" % i)
	var cut := Discovery.read_reply(Discovery.reply(7, _info({"mods": many})), 7)
	_check("mods that don't fit are counted", cut.mods.size() + cut.more, 100)


func _check_answering() -> void:
	var announcer := Announcer.new(func() -> Dictionary: return _info())
	_check("a question is answered", announcer.answer(Discovery.query(1), "10.0.0.2", 1000).is_empty(), false)
	_check("junk is not", announcer.answer(PackedByteArray([0]), "10.0.0.2", 1000).is_empty(), true)
	var from_one := 0
	for i in 50:
		from_one += int(not announcer.answer(Discovery.query(i), "10.0.0.3", 2000).is_empty())
	_check("one who asks too often is not heard out", from_one, 8)
	var from_many := 0
	for i in 500:
		from_many += int(not announcer.answer(Discovery.query(i), "10.1.%d.%d" % [i / 200, i % 200], 100000).is_empty())
	_check("... nor are too many at once", from_many, 60)
	announcer.free()
	var seen: Array = []
	var hook := func(ctx: Dictionary) -> void:
		seen.append(ctx.info.port)
		ctx.info.name = "Мой сервер"
	Hooks.on("server.announce", hook)
	var lobby := Lobby.new()
	lobby.open = true
	var world := World.new()
	var said := Announcer.describe("id", 27333, MatchSettings.new(), world, lobby)
	world.free()
	_check("a mod may change what a server says", [said.name, said.lobby, said.stage, seen], ["Мой сервер", true, 0, [27333]])
	Hooks.off("server.announce", hook)
	lobby.free()


func _check_settings() -> void:
	var settings := MatchSettings.new()
	_check("a server answers unless told not to", settings.announce, true)
	settings.load_from("user://no_such_file", {"server-name": "[i]Наш[/i]", "no-announce": "true"})
	_check("... by the command line", [settings.server_name, settings.announce], ["Наш", false])
	var path := OS.get_temp_dir().path_join("dd_server_cfg_%d.json" % OS.get_process_id())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string('{"settings": {"server_name": "Из файла", "announce": false}}')
	f.close()
	settings = MatchSettings.new()
	settings.load_from(path, {})
	_check("... or by server.cfg", [settings.server_name, settings.announce], ["Из файла", false])
	DirAccess.remove_absolute(path)


func _check_book() -> void:
	ServerBook.load_file(_book)
	ServerBook.add_recent("10.0.0.1:27015", "Один")
	ServerBook.add_recent("10.0.0.2", "Два")
	ServerBook.add_recent("10.0.0.1")
	_check("joined servers come newest first, once each",
		ServerBook.recent.map(func(e: Dictionary) -> String: return e.address), ["10.0.0.1:27015", "10.0.0.2:27015"])
	for i in 20:
		ServerBook.add_recent("10.0.1.%d" % i)
	_check("... and only the last few", ServerBook.recent.size(), ServerBook.MAX_RECENT)
	_check("a favourite needs an address", ServerBook.add_favourite("not an address"), false)
	ServerBook.add_favourite("example.org", "Друзья")
	ServerBook.add_favourite("example.org:27015", "Друзья из Львова")
	_check("... and is renamed, not doubled", ServerBook.favourites,
		[{"address": "example.org:27015", "name": "Друзья из Львова"}])
	ServerBook.load_file(_book)
	_check("all is there next time", [ServerBook.favourites.size(), ServerBook.recent.size()], [1, ServerBook.MAX_RECENT])
	ServerBook.remove_favourite("example.org")
	ServerBook.forget_recent("10.0.1.19")
	_check("... until removed", [ServerBook.favourites.size(), ServerBook.recent.size()], [0, ServerBook.MAX_RECENT - 1])
	var cfg := ConfigFile.new()
	cfg.set_value("servers", "favourites", [1, {"address": 5}, {"address": "bad host"}, {"address": "ok", "name": 7}])
	cfg.save(_book)
	ServerBook.load_file(_book)
	_check("a broken file gives what is good in it", ServerBook.favourites, [{"address": "ok:27015", "name": "7"}])


func _check_finder() -> void:
	var first := Announcer.new(func() -> Dictionary: return _info({"port": 27991}))
	var second := Announcer.new(func() -> Dictionary: return _info({"port": 27992, "id": "def", "name": "Второй"}))
	add_child(first)
	add_child(second)
	_check("two servers of one computer each get a port", [first.start(), second.start(), first.port != second.port],
		[true, true, true])
	var finder := ServerFinder.new()
	add_child(finder)
	finder.refresh(["127.0.0.1:27991", "localhost:27992", "127.0.0.1:1", "no-such-host.invalid:27015"])
	await finder.finished
	var names: Array = finder.lan.filter(func(s: Dictionary) -> bool: return s.id in ["abc", "def"]).map(
		func(s: Dictionary) -> int: return s.port)
	names.sort()
	_check("both are found in the local network, once each", names, [27991, 27992])
	_check("a remembered one answers", [finder.saved["127.0.0.1:27991"].state, finder.saved["127.0.0.1:27991"].info.id],
		["answered", "abc"])
	_check("... also one given by name", finder.saved["localhost:27992"].state, "answered")
	_check("... with a ping", finder.saved["localhost:27992"].ping >= 0, true)
	_check("one that is not there stays silent", finder.saved["127.0.0.1:1"].state, "silent")
	_check("a name nobody has is told apart", finder.saved["no-such-host.invalid:27015"].state in ["unknown", "silent"], true)
	finder.refresh([], false)
	await finder.finished
	_check("asked only by name, the network is left alone", finder.lan, [])
	finder.queue_free()
	first.free()
	second.free()


func _check_page() -> void:
	_check("a state reads plainly", ServerBrowser.describe("answered", Discovery.read_reply(Discovery.reply(1, _info()), 1), 12),
		"игроков 2 из 8 · %s · уровень 2, сложность 3.4 · 12 мс" % tr(Content.modes.story.name_key))
	_check("... or that there is none", ServerBrowser.describe("silent", {}, -1), "не отвечает на запрос")
	var read := Discovery.read_reply(Discovery.reply(1, _info()), 1)
	_check("nothing is in the way of a like server", ServerBrowser.trouble_of(read), "")
	for row: Array in [[{"players": 8}, "SERVERS_FULL"], [{"protocol": 1}, "SERVERS_OTHER_VERSION"],
			[{"mods": ["other@1.0.0"]}, "SERVERS_OTHER_MODS"]]:
		_check("... but in the way of another: " + row[1],
			ServerBrowser.trouble_of(Discovery.read_reply(Discovery.reply(1, _info(row[0])), 1)), row[1])

	ServerBook.load_file(_book)
	ServerBook.favourites = []
	ServerBook.recent = []
	ServerBook.add_favourite("127.0.0.1:1", "Пустой")
	ServerBook.add_recent("127.0.0.1:2")
	var menu := MainMenu.new()
	add_child(menu)
	var page := menu.open_servers()
	var rows := func(section: String) -> int:
		return page.find_child(section, true, false).find_children("Join", "Button", true, false).size()
	_check("the page lists favourites and the joined", [rows.call("Favourites"), rows.call("Recent")], [1, 1])
	var names: Array = PadNav.focusables(page).map(func(c: Control) -> String: return str(c.name))
	_check("a gamepad reaches the servers and the line", ["Join", "Remove", "Keep", "Forget", "Address", "ServerName", "Add",
		"Refresh", "Close"].filter(func(n: String) -> bool: return not names.any(func(m: String) -> bool:
			return m.begins_with(n))), [])
	_check("... and starts on a server", page.pad_focus().name, &"Join")
	page._address.text = "bad address"
	page.add_typed()
	_check("a wrong address is said so", page._note.visible, true)
	page._address.text = "10.9.9.9"
	page._name.text = "Новый"
	page.add_typed()
	_check("a right one is kept", [ServerBook.is_favourite("10.9.9.9:27015"), rows.call("Favourites")], [true, 2])
	await page.finder.finished
	var asked: Array = []
	menu.select.visible = false
	page.join_requested.connect(func(address: String) -> void: asked.append(address))
	(page.find_child("Favourites", true, false).find_children("Join", "Button", true, false)[0] as Button).pressed.emit()
	_check("joining goes on to the character", [asked, menu.select.visible, menu._join_address],
		[["127.0.0.1:1"], true, "127.0.0.1:1"])
	await get_tree().process_frame

	var failed := menu.open_join_failed("Сервер не отвечает")
	var again: Array = []
	failed.retry_requested.connect(func() -> void: again.append(true))
	_check("a failed join offers to try again, first to focus", PadNav.focusables(failed)[0].name, &"Retry")
	(PadNav.focusables(failed)[0] as Button).pressed.emit()
	_check("... and does", again, [true])
	menu.queue_free()
	await get_tree().process_frame


func _check_server() -> void:
	Net.args["server-name"] = "Тестовый"
	var port := int(OS.get_environment("PORT")) if OS.get_environment("PORT") != "" else Net.find_free_port()
	_check("a server starts", Net.launch_local_server(port), true)
	var finder := ServerFinder.new()
	add_child(finder)
	var mine := {}
	for attempt in 20:
		finder.refresh(["127.0.0.1:%d" % port], false)
		await finder.finished
		if finder.saved["127.0.0.1:%d" % port].state == "answered":
			mine = finder.saved["127.0.0.1:%d" % port].info
			break
	_check("... and says who it is", [mine.get("name"), mine.get("players"), mine.get("lobby"), mine.get("port")],
		["Тестовый", 0, true, port])
	_check("... so that this game could join it", ServerBrowser.trouble_of(mine) if not mine.is_empty() else "?", "")
	Net.stop_local_server()
	await get_tree().create_timer(0.5).timeout

	Net.args["no-announce"] = "true"
	_check("a server told to keep quiet starts", Net.launch_local_server(port), true)
	# As long as the first one took to answer, and more.
	await get_tree().create_timer(6.0).timeout
	finder.refresh(["127.0.0.1:%d" % port], false)
	await finder.finished
	_check("... and does not answer", finder.saved["127.0.0.1:%d" % port].state, "silent")
	Net.stop_local_server()
	finder.queue_free()


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = typeof(got) == typeof(want) and got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
