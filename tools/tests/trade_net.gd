extends Node
## The trade over the network, against a real local server process: an interact opens the panel on the client, a
## choice made there is bought by the server and comes back to the panel, and the exchanger swaps a card. Exits with
## code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/trade_net.gd

## Every wait is long enough for a machine busy with other work (run.gd reads this).
const TIME_LIMIT := 240.0

var _failed := 0
var _welcomed: Array = []
var _said: Array = []
var _main: Node
var _lobby: Lobby
var _console: Console
var _world: World
var _port := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	# A file of its own for the key bindings saved on the way.
	Settings.load_file("user://trade_net_test_%d.cfg" % OS.get_process_id())
	Mods.load_all("client")
	# The RPCs need the same paths as in the game.
	_main = Node.new()
	_main.name = "Main"
	get_tree().root.add_child.call_deferred(_main)
	_console = Console.new()
	_main.add_child(_console)
	_lobby = Lobby.new()
	_main.add_child(_lobby)
	_run()


func _run() -> void:
	await get_tree().process_frame
	Net.welcomed.connect(func(info: Dictionary) -> void: _welcomed.append(info))
	_console.answered.connect(func(text: String, failed: bool) -> void: _said.append([text, failed]))
	_lobby.start_requested.connect(_enter)
	_port = Net.find_free_port()
	Net.args["no-lobby"] = "true"
	_check("the local server starts", Net.launch_local_server(_port), true)
	_check("the host connects", await _connect(), true)
	_lobby.send_join("", Net.host_secret_for("127.0.0.1:%d" % _port))
	await _until(func() -> bool: return _world != null and _world.local_player != null and _world.hud != null)
	await _say("director off")
	await _say("eval world.players.values()[0].set(\"gold\", 500.0)")

	var terminal := await _open("terminal")
	await _until(func() -> bool: return _panel() != null)
	_check("an interact opens the panel on the client", _panel() != null, true)
	if _panel() != null:
		var panel := _panel()
		await _until(func() -> bool: return _safe_for() > 0.0)
		_check("... and nothing hurts the player for longer than after it", _safe_for() > 3.0, true)
		_check("... with three cards", panel.rows.size(), 3)
		var item: String = panel.rows[0].item
		var gold := _world.local_player.gold
		panel.choose(0)
		await _until(func() -> bool: return int(_world.local_player.items.get(item, 0)) == 1 and panel.rows[0].note != "")
		_check("the chosen card is bought", int(_world.local_player.items.get(item, 0)), 1)
		_check("... shown as sold", str(panel.rows[0].note).begins_with("Продано"), true)
		_check("... and paid for", _world.local_player.gold < gold, true)
		panel.close()
		await _until(func() -> bool: return _safe_for() <= 3.0)
		_check("closing it leaves the player safe for a moment", _safe_for() > 0.0, true)
		await _until(func() -> bool: return _safe_for() <= 0.0)
	_check("the terminal stays for the rest", terminal.get("used", true), false)

	await _say("eval world.give_item(world.players.values()[0], \"armor_plate\", 1)")
	await _open("exchanger")
	await _until(func() -> bool: return _panel() != null)
	if _panel() != null:
		var before := _world.local_player.items.duplicate()
		var index := -1
		for i in _panel().rows.size():
			if _panel().rows[i].key == "armor_plate":
				index = i
		_check("the exchanger offers the player's card", index >= 0, true)
		_panel().choose(index)
		await _until(func() -> bool: return int(_world.local_player.items.get("armor_plate", 0)) < int(before.armor_plate))
		_check("... and swaps it", int(_world.local_player.items.get("armor_plate", 0)), int(before.armor_plate) - 1)
		_check("... for another", _total(_world.local_player.items), _total(before))
	else:
		_check("the exchanger opens its panel", false, true)

	Net.disconnect_from_server()
	_main.remove_child(_world)
	_world.queue_free()
	_console.left_match()
	Net.stop_local_server()
	print("[test] trade_net: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	DirAccess.remove_absolute(Settings.path)
	get_tree().quit(1 if _failed > 0 else 0)


## Places an object by the player and uses it the way the interact key does. Returns the client's copy.
func _open(kind: String) -> Dictionary:
	var before := _world.objects.list.size()
	await _say("object %s" % kind)
	await _until(func() -> bool: return _world.objects.list.size() > before)
	var mine: Array = _world.objects.list.values().filter(func(o: Dictionary) -> bool: return o.kind == kind)
	var object: Dictionary = mine.back()
	await _say("eval world.players.values()[0].set(\"position\", world.objects.list[%d].pos + Vector3(1.5, 0.2, 0))" % object.id)
	await _until(func() -> bool: return _world.local_player.position.distance_to(object.pos) < 2.4)
	await _say("eval world.objects.use(world.players.values()[0], world.objects.list[%d])" % object.id)
	return _world.objects.list[object.id]


## Seconds of invulnerability left to the player, as the server told the client.
func _safe_for() -> float:
	return float(_world.local_player.motor["invuln_time"])


func _panel() -> TradePanel:
	return _world.hud.get_node_or_null("TradePanel") as TradePanel


func _total(items: Dictionary) -> int:
	var total := 0
	for n: int in items.values():
		total += n
	return total


func _enter() -> void:
	_world = World.new()
	_world.name = "World"
	_main.add_child(_world)
	var info: Dictionary = _welcomed.back()
	info["level"] = _lobby.level_info
	_world.setup_client(info, false)


## Sends a command and returns the answer.
func _say(line: String) -> Array:
	var before := _said.size()
	_console.submit(line)
	await _until(func() -> bool: return _said.size() > before)
	var answer: Array = _said.back() if _said.size() > before else ["", true]
	if answer[1]:
		_check("command '%s'" % line, answer[0], "")
	return answer


func _connect() -> bool:
	var before := _welcomed.size()
	for attempt in 40:
		if Net.connect_to("127.0.0.1", _port) != OK:
			continue
		for i in 20:
			await get_tree().create_timer(0.1).timeout
			if _welcomed.size() > before:
				return true
		Net.disconnect_from_server()
	return false


func _until(done: Callable) -> void:
	for i in 600:
		if done.call():
			return
		await get_tree().create_timer(0.1, true, false, true).timeout


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
