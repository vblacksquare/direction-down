extends "res://tools/tests/lib/enemy_ground.gd"
## The mod mods_src/claude_director on a real server-side World: that Claude's messages are answered over HTTP and a web
## page's are not, that nothing changes until it takes over and all is back once it lets go, that it earns and pays what the
## director would, and that every order does what it says. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/claude_director.gd

const DIR := "res://mods_src/claude_director"
const Orders := preload("res://mods_src/claude_director/orders.gd")
const FLAT := 48.0

var _mod: ModBase
var _own := {}
var _port := int(OS.get_environment("PORT")) if OS.has_environment("PORT") else 28747


## The chat with nobody on the line: keeps what it would send.
class DeafChat:
	extends Chat
	var sent: Array[String] = []

	func system(key: String, values: Array = [], _but: int = 0) -> void:
		sent.append(Chat.format(key, values))


func _register() -> void:
	for def: EnemyDef in Content.enemies.values():
		_own[def.id] = [def.behavior, def.behavior_apart]
	var known := Mods.problems.size()
	Mods._activate(ModInfo.from_file(DIR.path_join("mod.json")))
	_mod = Mods._instances.back()
	_check("the mod registers without a problem", Mods.problems.slice(known), [])


func _run() -> void:
	for x in range(-int(FLAT), int(FLAT) + 1):
		for z in range(-int(FLAT), int(FLAT) + 1):
			var level := _world.level
			var c := level._cell_of(x, z)
			if c >= 0:
				level.heights[c] = 0.0
				level._in_boxes.erase(c)
	_mod.api.set_setting("port", float(_port))
	_check_line()
	_check_hands_off()
	_check_purse()
	_check_spawn()
	_check_orders()
	_check_focus()
	_check_narrowest()
	_check_other_mods()
	_check_silence()
	_check_chat()
	_check_level()
	_finish("claude_director")


func _fresh() -> Player:
	_clear()
	RunOptions.select({})
	_world.run_over = false
	Hooks.emit("run.started", {"world": _world, "seed": 1, "resumed": false})
	var p := _player(Vector3.ZERO)
	p.yaw = 0.0
	return p


## `seconds` of enemies, director and mod, without the players' own movement.
func _go(seconds: float, each: Callable = Callable()) -> void:
	for n in int(seconds / DT):
		_world.run_time += DT
		Hooks.emit("run.tick", {"world": _world, "delta": DT, "time": _world.run_time})
		_world.enemies.step(DT)
		_world.director.step(DT)
		for p: Player in _world.players.values():
			p.hp = p.stats.max_health
		if each.is_valid():
			each.call()


func _ask(tool: String, given: Dictionary = {}) -> Dictionary:
	var got := []
	_mod._call(tool, given, func(result: Dictionary) -> void: got.append(result))
	return got[0] if not got.is_empty() else {}


func _mean_distance(slots: Array, to: Vector3 = Vector3.ZERO) -> float:
	var sum := 0.0
	for i: int in slots:
		sum += Vector2(_world.enemies.pos[i].x - to.x, _world.enemies.pos[i].z - to.z).length()
	return sum / maxi(slots.size(), 1)


func _group(id: String, count: int, at: Vector3) -> Array:
	var out := []
	for n in count:
		out.append(_world.enemies.spawn(id, at + Vector3(n % 4, 0.0, n / 4), {}, 1.0))
	return out


func _taught() -> Array:
	return _world.enemies.defs.filter(func(d: EnemyDef) -> bool:
		return d.behavior != _own[d.id][0] or d.behavior_apart != _own[d.id][1]).map(func(d: EnemyDef) -> String: return d.id)


# --- The line -------------------------------------------------------------------

func _http(text: String) -> String:
	var c := StreamPeerTCP.new()
	c.connect_to_host("127.0.0.1", _port)
	var got := PackedByteArray()
	var sent := false
	for n in 400:
		c.poll()
		_mod._poll()
		if c.get_status() == StreamPeerTCP.STATUS_CONNECTED:
			if not sent:
				c.put_data(text.to_utf8_buffer())
				sent = true
			elif c.get_available_bytes() > 0:
				got.append_array(c.get_data(c.get_available_bytes())[1])
				break
		OS.delay_msec(1)
	c.disconnect_from_host()
	return got.get_string_from_utf8()


func _post(body: String, extra: String = "", type: String = "application/json", host: String = "127.0.0.1") -> String:
	return _http("POST /mcp HTTP/1.1\r\nHost: %s:%d\r\nContent-Type: %s\r\n%sContent-Length: %d\r\n\r\n%s" % [host, _port, type,
		extra, body.to_utf8_buffer().size(), body])


func _rpc(method: String, params: Dictionary = {}) -> Dictionary:
	var said := _post(JSON.stringify({"jsonrpc": "2.0", "id": 7, "method": method, "params": params}))
	var data: Variant = JSON.parse_string(said.get_slice("\r\n\r\n", 1))
	return data if data is Dictionary else {}


func _check_line() -> void:
	_fresh()
	_check("the mod listens", _mod.http.listening(), true)
	var hello := _rpc("initialize", {"protocolVersion": "2025-06-18", "capabilities": {}})
	_check("it speaks the version it is asked for", hello.result.protocolVersion, "2025-06-18")
	_check("... and its own to one it does not know", _rpc("initialize", {"protocolVersion": "1999"}).result.protocolVersion, "2025-11-25")
	_check("an id comes back as it was, a whole number", '"id":7,' in _post('{"jsonrpc":"2.0","id":7,"method":"ping"}')
		or '"id":7}' in _post('{"jsonrpc":"2.0","id":7,"method":"ping"}'), true)
	var tools: Array = _rpc("tools/list").result.tools.map(func(t: Dictionary) -> String: return t.name)
	_check("all the tools are there", tools, ["look", "wait", "bestiary", "spawn", "order", "take_over", "say"])
	_check("the prompt is there", _rpc("prompts/list").result.prompts[0].name, "direct_the_match")
	var seen := _rpc("tools/call", {"name": "look", "arguments": {}})
	_check("look answers with the match", JSON.parse_string(seen.result.content[0].text).match, "on")
	_check("a tool there is not is an error", _rpc("tools/call", {"name": "nuke"}).has("error"), true)
	_check("a notification is taken without an answer",
		_post('{"jsonrpc":"2.0","method":"notifications/initialized"}').begins_with("HTTP/1.1 202"), true)
	_check("what is not JSON is refused", _post("{oops").begins_with("HTTP/1.1 400"), true)
	_check("a web page is refused", _post("{}", "Origin: https://evil.example\r\n").begins_with("HTTP/1.1 403"), true)
	_check("... by another name of this computer too", _post("{}", "", "application/json", "evil.example").begins_with("HTTP/1.1 403"), true)
	_check("... and a plain form", _post("{}", "", "text/plain").begins_with("HTTP/1.1 415"), true)
	_check("there is no stream to open", _http("GET /mcp HTTP/1.1\r\nHost: localhost\r\n\r\n").begins_with("HTTP/1.1 405"), true)


# --- Taking over ------------------------------------------------------------------

func _check_hands_off() -> void:
	_fresh()
	_world.director.credits = 5.0
	_ask("look")
	_ask("bestiary")
	_go(1.0)
	_check("looking changes nothing", [_mod.purse.on, _taught(), Hooks.has_handlers("enemy.target")], [false, [], false])
	var before := _world.director.credits
	_check("the game's director earns", before > 0.0 or _world.enemies.hostile_count() > 0, true)


func _check_purse() -> void:
	_fresh()
	_world.director.level_cleared()
	_world.enemies.clear()
	_world.director.credits = 20.0
	_ask("take_over")
	_go(10.0)
	_check("the game's director buys nothing now", [_world.enemies.hostile_count(), _world.director.credits], [0, 0.0])
	_check("what it had saved is Claude's, with the calm's income", _mod.purse.money,
		20.0 + 10.0 * _mod.purse.income, 1.0)
	_world.director.waves.time = 1000.0
	for n in 5:
		_mod._silent = 0.0
		_go(80.0)
	_check("a purse holds only so much", _mod.purse.money <= _mod.purse.holds() + 1.0, true)
	var had: float = _mod.purse.money
	_ask("take_over", {"on": false})
	_check("handed back with what is left", [_mod.purse.on, _world.director.credits], [false, had])


func _check_spawn() -> void:
	var p := _fresh()
	_world.director.credits = 100.0
	var spider: EnemyDef = Content.enemies["spider"]
	var out := _ask("spawn", {"units": [{"enemy": "spider", "count": 5}], "side": "behind", "squad": "pack", "order": "surround"})
	_check("five are bought at the game's price", [out.units[0].bought, out.budget_left], [5, snappedf(100.0 - 5.0 * spider.cost, 0.1)])
	_go(0.5)
	_check("... and are there, as a squad", [_world.enemies.hostile_count(), _mod.orders.squads.pack.members.size()], [5, 5])
	var least := INF
	for slot: int in _mod.orders.squads.pack.members:
		least = minf(least, _world.enemies.pos[slot].distance_to(p.position))
	_check("... not in the player's face", least > Dials.of("enemy_spawn_near") * 0.6, true)
	_check("... under their first order", _mod.orders.given.has("squad:pack"), true)
	_check("look names them", _ask("look").squads.has("pack"), true)
	out = _ask("spawn", {"units": [{"enemy": "spider", "count": 80}]})
	_check("no more than the budget has", [out.units[0].bought < 80, _mod.purse.money >= 0.0, out.units[0].has("why")], [true, true, true])
	for bad: Array in [[{"units": [{"enemy": "dragon"}]}, "no such enemy; see bestiary"],
			[{"units": [{"enemy": "rotten_treant"}]}, "does not live on this planet"]]:
		_check("refused: %s" % bad[0].units[0].enemy, _ask("spawn", bad[0]).units[0].get("why", ""), bad[1])
	for bad: Dictionary in [{}, {"units": "x"}, {"units": [{"enemy": "spider"}], "squad": "all"}, {"units": [{"enemy": "spider"}], "side": "up"},
			{"units": [{"enemy": "spider"}], "player": 99}, {"units": [{"enemy": "spider"}], "order": "attack"}]:
		_check("an error: %s" % bad, _ask("spawn", bad).has("error"), true)
	var elite: EliteDef = Content.elites["fast"]
	_world.difficulty = maxf(elite.min_difficulty, spider.min_difficulty) + 0.1
	_world.enemies.clear()
	_mod.purse._coming.clear()
	_mod.purse.money = 500.0
	out = _ask("spawn", {"units": [{"enemy": "spider", "elite": "fast"}]})
	_check("an elite costs its multiple", 500.0 - _mod.purse.money, spider.cost * elite.cost_mult, 0.1)
	_mod.purse.step(DT)
	var slots := range(_world.enemies.size).filter(func(i: int) -> bool: return _world.enemies.alive[i] == 1)
	_check("... and comes as one", [slots.size(), _world.enemies.elite_of(slots[0]).id], [1, "fast"])
	_mod.purse.money = 5000.0
	out = _ask("spawn", {"units": [{"enemy": "spider", "elite": "fast", "count": 20}]})
	_check("elites stay few", [out.units[0].bought, out.units[0].has("why")], [1, true])
	_ask("spawn", {"units": [{"enemy": "spider", "count": 60}]})
	_check("... more of them among many", _ask("bestiary").elites_you_may_add_now,
		int(62 * Dials.of("elite_chance_max")) - 2)
	_mod.purse._coming.clear()
	_world.difficulty = 1.0


# --- Orders -------------------------------------------------------------------------

func _check_orders() -> void:
	for order: String in Orders.KINDS:
		_fresh()
		var pack := _group("spider", 8, Vector3(0.0, 0.0, 24.0))
		var said := _ask("order", {"order": order, "seconds": 60, "at": [20, 20] if order == "hold" else null})
		_check("%s: heard by all" % order, said.get("enemies_under_it", said), 8)
		_go(12.0)
		var far := _mean_distance(pack)
		match order:
			"attack":
				_check("attack: they are at the player", far < 4.0, true)
			"surround":
				_check("surround: a ring of %.1f m" % far, far > 7.0 and far < 11.0, true)
				var middle := Vector3.ZERO
				for i: int in pack:
					middle += _world.enemies.pos[i] / pack.size()
				_check("... all round (middle %.1f m off)" % middle.length(), middle.length() < 4.5, true)
			"harass":
				_check("harass: about, at %.1f m" % far, far > 4.0 and far < 20.0, true)
			"flank":
				_check("flank: at the player (%.1f m)" % far, far < 6.0, true)
			"hold":
				_check("hold: at the place", _mean_distance(pack, Vector3(20.0, 0.0, 20.0)) < 8.0, true)
			"fall_back":
				_check("fall_back: away, %.1f m" % far, far > 29.0, true)
		_ask("order", {"order": "free"})
		_check("... and on their own again", [_taught(), pack.all(func(i: int) -> bool: return _world.enemies.tactics.on[i] == 1)], [[], true])
	# The way round: seen from the front on the way, not through the player.
	var p := _fresh()
	p.yaw = PI  # looks towards +z, where they come from
	var one := _group("spider", 1, Vector3(0.0, 0.0, 20.0))
	_ask("order", {"order": "flank", "seconds": 60})
	var behind := [false]
	_go(12.0, func() -> void:
		if not behind[0] and _world.enemies.pos[one[0]].distance_to(p.position) < 3.0:
			behind[0] = [_world.enemies.pos[one[0]].z])
	_check("flank: it comes in from behind (%s)" % [behind[0]], behind[0] is Array and behind[0][0] < 0.0, true)
	# They run out by themselves.
	_fresh()
	_group("wisp", 3, Vector3(0.0, 4.0, 20.0))
	_ask("order", {"order": "hold", "seconds": 5})
	_check("an order holds", _taught(), ["wisp"])
	_go(6.0)
	_check("... and runs out", [_taught(), _mod.orders.given.size()], [[], 0])
	_check("a boss takes none", _boss_heeds(), false)
	_check_shares()
	_check_asleep()
	_check_own_way()
	for bad: Dictionary in [{}, {"order": "dance"}, {"order": "attack", "who": "nobody"}, {"order": "hold", "at": [1]},
			{"order": "attack", "player": 5}]:
		_check("an error: %s" % bad, _ask("order", bad).has("error"), true)


## An order taken back between two shares of a step: the behaviour is gone, and nobody may ask for it any more.
func _check_shares() -> void:
	_fresh()
	var pack := _group("spider", 6, Vector3(0.0, 0.0, 12.0))
	_ask("order", {"order": "attack"})
	_world.enemies.step(DT, 0)
	_check("asked by the game's table", _world.enemies.kinds.behaves[_world.enemies.etype[pack[0]]], 1)
	_ask("order", {"order": "free"})
	_world.enemies.step(DT, 1)
	_check("... and not once the order is gone", _world.enemies.kinds.behaves[_world.enemies.etype[pack[0]]], 0)


func _check_asleep() -> void:
	_fresh()
	var pair := _group("spider", 2, Vector3(0.0, 0.0, 30.0))
	_world.enemies.posts[pair[0]] = _world.enemies.pos[pair[0]]
	_check("a camp asleep hears nothing", _ask("order", {"order": "attack"}).enemies_under_it, 1)
	var seen: Dictionary = _ask("look").enemies
	_check("... and is told apart", [seen.of_them_asleep_in_camps, seen.kinds.spider.count], [1, 1])
	_world.enemies.posts.clear()


## One with a behaviour of its own is asked under an order too, and goes where the order says.
func _check_own_way() -> void:
	_fresh()
	var def: EnemyDef = Content.enemies["spider"]
	var asked := [0]
	def.behavior = func(turn: EnemyTurn) -> bool:
		asked[0] += 1
		turn.direction = turn.to_target()
		return true
	var pack := _group("spider", 4, Vector3(0.0, 0.0, 20.0))
	_ask("order", {"order": "surround", "seconds": 60})
	_go(8.0)
	_check("a head of its own is asked, the place is the order's", [asked[0] > 0, _mean_distance(pack) > 6.0], [true, true])
	_ask("order", {"order": "free"})
	def.behavior = _own.spider[0]
	def.behavior_apart = _own.spider[1]


func _boss_heeds() -> bool:
	_fresh()
	_world.enemies.spawn("rotten_treant", Vector3(0.0, 0.0, 30.0))
	_ask("order", {"order": "fall_back"})
	_go(0.5)
	return "rotten_treant" in _taught()


func _check_focus() -> void:
	_fresh()
	var other := _player(Vector3(30.0, 0.0, 0.0), 2)
	other.position = Vector3(30.0, 0.0, 0.0)
	var pack := _group("spider", 6, Vector3(-14.0, 0.0, 0.0))
	_ask("order", {"order": "attack", "player": 2, "seconds": 60})
	_go(14.0)
	_check("all at the player that was named, past the nearer one", _mean_distance(pack, other.position) < 5.0, true)
	_ask("order", {"order": "free"})
	_go(0.1)
	_check("nobody listens to the targets afterwards", Hooks.has_handlers("enemy.target"), false)


func _check_narrowest() -> void:
	_fresh()
	var some := _group("spider", 2, Vector3(0.0, 0.0, 20.0))
	_mod.orders.enlist("two", some[0])
	_ask("order", {"order": "attack"})
	_ask("order", {"order": "hold", "who": "spider"})
	_ask("order", {"order": "fall_back", "who": "two"})
	_check("a squad's order before a kind's", some.map(func(i: int) -> String: return _mod.orders.order_of(i).kind), ["fall_back", "hold"])
	_ask("order", {"order": "attack"})
	_check("a new one to all replaces them", some.map(func(i: int) -> String: return _mod.orders.order_of(i).kind), ["attack", "attack"])
	_mod.orders.squads.two.complete = true
	_world.enemies.kill(some[0])
	_go(0.6)
	_check("a squad that fell is told of, once", [_mod.report.urgent, _mod.orders.squads.size(),
		_ask("look").since_last_look.events.any(func(e: String) -> bool: return "wiped out" in e), _ask("look").since_last_look.events.size()],
		[true, 0, true, 0])


## Behaviours of other mods are asked for whoever is under no order, and put back.
func _check_other_mods() -> void:
	_fresh()
	var def: EnemyDef = Content.enemies["spider"]
	var asked := {}
	var theirs := func(turn: EnemyTurn) -> bool:
		asked[turn.enemy] = true
		return true
	def.behavior = theirs
	var pair := _group("spider", 2, Vector3(0.0, 0.0, 20.0))
	_mod.orders.enlist("one", pair[0])
	_ask("order", {"order": "attack", "who": "one"})
	_go(0.5)
	_check("another mod's behaviour goes on for who is under no order", asked.has(pair[1]), true)
	_ask("order", {"order": "free"})
	_check("... and is put back", def.behavior == theirs, true)
	def.behavior = _own.spider[0]
	def.behavior_apart = _own.spider[1]


func _check_silence() -> void:
	_fresh()
	_group("spider", 2, Vector3(0.0, 0.0, 20.0))
	_ask("take_over")
	_ask("order", {"order": "fall_back", "seconds": 180})
	_go(80.0)
	_check("80 s of silence are borne", _mod.purse.on, true)
	_go(12.0)
	_check("after 90 the game's director is back", [_mod.purse.on, _mod.orders.given.size(), _taught()], [false, 0, []])


func _say(text: String, more: Dictionary = {}) -> void:
	var ctx := {"world": _world, "peer": 5, "name": "Ann", "text": text, "phrase": "", "team": "", "cancel": false}
	ctx.merge(more, true)
	Hooks.emit("chat.message", ctx)


func _check_chat() -> void:
	_fresh()
	var chat := DeafChat.new()
	_world.chat = chat
	_check("nothing said, nothing told", _ask("look").has("chat"), false)
	_say("send more spiders")
	_say("behind you", {"team": "red"})
	_say("a rude word", {"cancel": true})
	_say("", {"phrase": "help"})
	var said: Array = _ask("look").get("chat", [])
	_check("Claude hears what is said to everybody", said.map(func(l: Dictionary) -> String: return l.said),
		["send more spiders", Chat.text_of({"kind": "phrase", "key": "help"})])
	_check("... and by whom", [said[0].player, said[0].name], [5, "Ann"])
	_check("... once", _ask("look").has("chat"), false)
	for n in 30:
		_say("line %d" % n)
	said = _ask("look").chat
	_check("of a flood the last lines are kept", [said.size(), said[-1].said], [20, "line 29"])
	var got := []
	_mod._call("wait", {"seconds": 30}, func(result: Dictionary) -> void: got.append(result))
	_say("hey")
	_mod._poll()
	_check("a line does not end a wait at once", got.size(), 0)
	_mod._waiting[0][1] -= 5000
	_mod.talk._heard[0][0] -= 5000
	_mod._poll()
	_check("... but soon", got.map(func(r: Dictionary) -> String: return r.chat[0].said), ["hey"])
	_check("Claude's line goes to everybody, without tags or line breaks", [_ask("say", {"text": "Boo, [b]100%[/b]\nof you"}).said, chat.sent],
		["Boo, 100% of you", ["Claude: Boo, 100% of you"]])
	_check("nothing is no line", _ask("say", {"text": " "}).has("error"), true)
	_check("a speech is none either", _ask("say", {"text": "a".repeat(201)}).has("error"), true)
	for n in 5:
		_ask("say", {"text": "again"})
	_check("nor a flood", chat.sent.size(), 3)
	_world.chat = null
	_check("without a chat it says so", _ask("say", {"text": "hello"}).has("error"), true)
	chat.free()


func _check_level() -> void:
	_fresh()
	_group("spider", 2, Vector3(0.0, 0.0, 20.0))
	_ask("take_over")
	_ask("order", {"order": "attack"})
	Hooks.emit("level.changed", {"world": _world, "stage": 1, "seed": 1, "planet": "", "data": {}})
	_check("another planet: still in the seat, orders and savings gone", [_mod.purse.on, _mod.orders.given.size(), _mod.purse.money, _taught()],
		[true, 0, 0.0, []])
	Hooks.emit("run.ended", {"world": _world, "won": true, "time": 1.0, "winners": null, "team": ""})
	_check("the run over: nothing is left behind", [_mod.world, _taught(), _ask("spawn", {"units": [{"enemy": "spider"}]}).has("error")],
		[null, [], true])
