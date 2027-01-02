extends "res://tools/tests/lib/enemy_ground.gd"
## The mod mods_src/claude_director on a real server-side World: that Claude's messages are answered over HTTP and a web
## page's are not, that nothing changes until it takes over and all is back once it lets go, that it earns and pays what the
## director would, and that every order does what it says. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/claude_director.gd

const DIR := "res://mods_src/claude_director"
## The mod it requires.
const SKY := "res://mods_src/claude_director_sky"
const Orders := preload("res://mods_src/claude_director/orders.gd")
const FLAT := 48.0

var _mod: ModBase
var _own := {}
var _port := int(OS.get_environment("PORT")) if OS.has_environment("PORT") else 28747




func _register() -> void:
	var known := Mods.problems.size()
	Mods._activate(ModInfo.from_file(SKY.path_join("mod.json")))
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
	_check_map()
	_check_truce()
	_check_squads()
	_check_places()
	_check_pause()
	_check_tasks()
	_check_deals()
	_check_champions()
	_check_reactions()
	_check_bosses()
	_check_sky()
	_check_memory()
	await _check_access()
	_check_level()
	_finish("claude_director")


func _fresh() -> Player:
	_clear()
	_world.projectiles.clear()  # shots of the dead of earlier checks
	RunOptions.select({"difficulty": "hard"})  # no dial turned
	_world.run_over = false
	Hooks.emit("run.started", {"world": _world, "seed": 1, "resumed": false})
	# What the game itself has put there as the run began (mods/core/warband).
	for def: EnemyDef in Content.enemies.values():
		_own[def.id] = [def.behavior, def.behavior_apart]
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
				if _is_whole(got):
					break
		OS.delay_msec(1)
	c.disconnect_from_host()
	return got.get_string_from_utf8()


## Whether all of an answer has come; a long one comes in parts.
func _is_whole(got: PackedByteArray) -> bool:
	var text := got.get_string_from_utf8()
	var end := text.find("\r\n\r\n")
	var length := text.get_slice("Content-Length: ", 1).to_int()
	return end >= 0 and got.size() >= text.left(end + 4).to_utf8_buffer().size() + length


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
	_check("all the tools are there", tools, ["look", "wait", "bestiary", "spawn", "order", "map", "enemies", "squad", "truce", "pause",
		"players", "task", "deal", "gift", "champion", "react", "sky", "boss",
		"command", "commands", "place", "lobby", "remember", "recall", "take_over", "say"])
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
		var said := _ask("order", {"order": order, "seconds": 60, "at": [20, 20] if order in ["hold", "move"] else null,
			"points": [[20, 20], [-20, 20]] if order == "patrol" else null})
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
			"move":
				_check("move: at the place", _mean_distance(pack, Vector3(20.0, 0.0, 20.0)) < 8.0, true)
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
			{"order": "attack", "player": 5}, {"order": "move"}, {"order": "patrol", "points": [[1, 2]]}, {"order": "hold", "object": 99999}]:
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
	_check("... and not once the order is gone", _world.enemies.kinds.behaviors[_world.enemies.etype[pack[0]]], _own.spider[0])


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
	var chat := Chat.new()
	_world.chat = chat
	var sent: Array[String] = []
	_mod.talk._send = func(_to: Chat, text: String) -> void: sent.append(text)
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
	_check("Claude's line goes to everybody, without tags or line breaks", [_ask("say", {"text": "Boo, [b]100%[/b]\nof you"}).said, sent],
		["Boo, 100% of you", ["Boo, 100% of you"]])
	_check("nothing is no line", _ask("say", {"text": " "}).has("error"), true)
	_check("a speech is none either", _ask("say", {"text": "a".repeat(201)}).has("error"), true)
	for n in 5:
		_ask("say", {"text": "again"})
	_check("nor a flood", sent.size(), 3)
	_world.chat = null
	_check("without a chat it says so", _ask("say", {"text": "hello"}).has("error"), true)
	chat.free()


func _check_map() -> void:
	_fresh()
	var id := _world.objects.add("chest_small", Vector3(12.0, 0.0, 9.0))
	var barrel := _world.objects.add("barrel", Vector3(-12.0, 0.0, 9.0))
	var seen := _on_map(id)
	_check("a chest is on the map, closed, with its price", [seen.kind, seen.at, seen.state, seen.price > 0],
		["chest_small", [12, 9], "closed", true])
	_check("... a barrel by its place alone", [-12, 9] in _ask("map").unbroken.barrel, true)
	var o: Dictionary = _world.objects.list[id]
	o.used = true
	Hooks.emit("object.used", {"world": _world, "player": {"kind": "player", "id": 1}, "id": id, "def_id": "chest_small", "position": o.pos})
	_check("opened, it is spent", _on_map(id).state, "spent")
	_check("... and Claude hears of it", _ask("look").since_last_look.events.any(func(e: String) -> bool: return "used chest_small" in e), true)
	_check("the ruins are there", _ask("map").ruins.size() > 0, true)
	_check("the camps too", _ask("map").camps.size(), _world.camps.list.size())
	_world.objects.remove(id)
	_world.objects.remove(barrel)


func _on_map(id: int) -> Dictionary:
	return _ask("map").objects.filter(func(o: Dictionary) -> bool: return o.object == id)[0]


## Whether anything hurt the player of _fresh() meanwhile: _go heals after every step.
func _hurt_in(seconds: float) -> bool:
	var p: Player = _world.players[1]
	var most: float = p.stats.max_health
	p.hp = most
	for n in int(seconds / DT):
		_world.run_time += DT
		Hooks.emit("run.tick", {"world": _world, "delta": DT, "time": _world.run_time})
		_world.enemies.step(DT)
		_world.enemy_attacks.step(DT)
		_world.projectiles.step(DT)
		if p.hp < most:
			p.hp = most
			return true
	return false


func _check_truce() -> void:
	for id: String in ["spider", "wisp", "golem"]:
		_fresh()
		_group(id, 4, Vector3(0.0, 0.0, 5.0))
		_check("truce, %s: all are bound" % id, _ask("truce", {"seconds": 60}).get("enemies_bound"), 4)
		_check("... nobody is hurt", _hurt_in(10.0), false)
		_check("... look says so", _ask("look").truces.size(), 1)
		_ask("truce", {"on": false})
		_check("... and then they strike again", _hurt_in(15.0), true)
		_check("... with nothing left listening", _mod._listening_to_blows, false)
	_fresh()
	_group("spider", 2, Vector3(0.0, 0.0, 5.0))
	_ask("truce", {"who": "golem"})
	_check("a truce of others binds nobody else", _hurt_in(10.0), true)
	_ask("order", {"order": "attack"})
	_ask("truce", {"who": "spider", "seconds": 60})
	_check("under an order to attack they do not strike either", _hurt_in(8.0), false)
	_ask("truce", {"on": false})
	_ask("truce", {"who": "spider", "seconds": 5})
	_go(6.0)
	_check("it runs out", [_mod.truce.until.size(), _mod._listening_to_blows], [0, false])
	var boss := _world.enemies.spawn("rotten_treant", Vector3(0.0, 0.0, 30.0))
	_ask("truce")
	_check("a boss keeps to none", _mod.truce.binds(boss), false)
	_ask("truce", {"on": false})


func _check_squads() -> void:
	_fresh()
	var pack := _group("spider", 6, Vector3(0.0, 0.0, 24.0))
	var listed: Array = _ask("enemies", {"who": "spider"}).enemies
	_check("they are listed one by one", [listed.size(), listed[0].kind], [6, "spider"])
	var ids := [listed[0].id, listed[1].id]
	_check("two make a squad", _ask("squad", {"squad": "pair", "enemies": ids}).get("joined"), 2)
	_ask("order", {"who": "pair", "order": "fall_back", "seconds": 60})
	_check("... which alone hears its order", pack.filter(func(i: int) -> bool: return _mod.orders.order_of(i) != null).size(), 2)
	_check("one of them goes to another", _ask("squad", {"squad": "one", "enemies": [ids[0]]}).strong, 1)
	_check("... and leaves the first", _mod.orders.squads.pair.members.size(), 1)
	_check("by kind and number", _ask("squad", {"squad": "three", "who": "spider", "count": 3}).joined, 3)
	_world.enemies.kill(ids[1] >> 8)
	_check("the dead do not come", _ask("squad", {"squad": "dead", "enemies": [ids[1]]}).has("error"), true)
	_check("a bad name is refused", _ask("squad", {"squad": "all"}).has("error"), true)


func _check_places() -> void:
	_fresh()
	var id := _world.objects.add("chest_small", Vector3(-20.0, 0.0, 20.0))
	var pack := _group("spider", 4, Vector3(0.0, 0.0, 24.0))
	_ask("order", {"order": "hold", "object": id, "seconds": 60})
	_go(10.0)
	_check("a chest is guarded", _mean_distance(pack, Vector3(-20.0, 0.0, 20.0)) < 8.0, true)
	_ask("order", {"order": "patrol", "points": [[20, 20], [-20, 20]], "seconds": 100})
	var seen := {}
	_go(30.0, func() -> void:
		var x: float = _world.enemies.pos[pack[0]].x
		# Each turns back beside the point, some metres short of it.
		if absf(x) > 10.0:
			seen[signf(x)] = true)
	_check("a patrol goes to and fro", seen.size(), 2)
	_ask("order", {"order": "surround", "distance": 18, "seconds": 60})
	_go(12.0)
	var far := _mean_distance(pack)
	_check("a ring as wide as told (%.1f m)" % far, far > 14.0 and far < 22.0, true)
	_world.objects.remove(id)


func _check_pause() -> void:
	_fresh()
	_mod.pause._next_at = 0
	_check("it pauses", [_ask("pause", {"seconds": 5, "reason": "Tea"}).get("paused_for_seconds"), _world.paused], [5, true])
	_check("... and says why", _world.pause_holds.holds, {"Claude": "Claude: Tea"})
	_check("orders are heard meanwhile", _ask("order", {"order": "attack"}).has("done"), true)
	_check("told to end, it counts down", _ask("pause", {"on": false}).get("goes_on_in_seconds"), 3)
	_mod._poll()
	_check("... on the screens", [_world.paused, _world.pause_holds.holds], [true, {"Claude": "3"}])
	_mod.pause._until = 1
	_mod._poll()
	_check("... and the match goes on", _world.paused, false)
	_check("the next has to wait", _ask("pause").has("error"), true)
	_mod.pause._next_at = 0
	_ask("pause")
	_world.pause_holds.lift(0)
	_mod._poll()
	_check("the host lifts it", [_world.paused, _ask("pause").has("error")], [false, true])
	_mod.pause._next_at = 0
	_ask("pause")
	_world._pause("Ann", false)
	_mod.pause._until = 1
	_mod._poll()
	_check("a player's own pause stays", [_world.paused, _world.pause_holds.holding()], [true, false])
	_world.paused = false
	_world.pause_holds.forget()
	_mod.pause._next_at = 0
	_ask("pause")
	Hooks.emit("run.ended", {"world": _world, "won": true, "time": 1.0, "winners": null, "team": ""})
	_check("the end of the run ends it", [_world.paused, _world.pause_holds.holding()], [false, false])


## A chat without anybody, which the mod's lines and the players' go through; returns what the mod says.
func _quiet_chat() -> Array:
	var sent := []
	_world.chat = Chat.new()
	_mod.talk._send = func(_to: Chat, text: String) -> void: sent.append(text)
	return sent


func _no_chat() -> void:
	_world.chat.free()
	_world.chat = null


func _events() -> String:
	return "\n".join(_ask("look").since_last_look.events)


func _check_tasks() -> void:
	var p := _fresh()
	var said := _quiet_chat()
	p.gold = 0.0
	_check("a task needs a text", _ask("task", {"kind": "survive"}).has("error"), true)
	_check("... and no fortune for it", _ask("task", {"kind": "survive", "text": "a", "reward": {"gold": 100000}}).has("error"), true)
	_ask("task", {"kind": "hold", "text": "Hold", "at": [0, 0], "seconds": 10, "reward": {"gold": 20}})
	_check("it is said and shown", [said, _world.objectives.list.size()], [["Hold"], 1])
	_go(5.0)
	_check("half held", absf(_world.objectives.list.values()[0].progress - 0.5) < 0.1, true)
	_go(6.0)
	_check("held: paid once", [int(p.gold), _ask("look").has("tasks")], [20, false])
	_check("another only after a while", _ask("task", {"kind": "survive", "text": "a"}).has("error"), true)
	_go(21.0)
	_check("... and nothing is left on the screens", _world.objectives.list.size(), 0)
	var pack := _group("spider", 3, Vector3(0.0, 0.0, 24.0))
	_ask("squad", {"squad": "prey", "who": "spider", "count": 2})
	_ask("task", {"kind": "kill", "text": "Kill", "who": "prey", "reward": {"gold": 5}})
	var prey: Array = _mod.orders.squads.prey.members.keys()
	for i: int in prey:
		Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": i}, 100000.0, "physical")
	_check("the squad killed", _ask("look").has("tasks"), false)
	_go(21.0)
	_ask("task", {"kind": "kill", "text": "Kill", "who": "spider", "count": 1})
	_world.enemies.kill(pack.filter(func(i: int) -> bool: return i not in prey)[0])
	_check("taken away is not killed", _ask("look").tasks[0].killed, 0)
	_ask("task", {"call_off": _mod.tasks.list[0].number})
	_go(21.0)
	_ask("task", {"kind": "survive", "text": "Live", "seconds": 30})
	Hooks.emit("player.died", {"world": _world, "player": {"kind": "player", "id": 1}, "attacker": {"kind": "none", "id": 0}})
	_check("a fall ends it", _events().contains("failed: somebody has fallen"), true)
	_go(21.0)
	var chest := _world.objects.add("chest_small", Vector3(12.0, 0.0, 9.0))
	p.hp = 10.0
	_ask("task", {"kind": "open", "text": "Open", "object": chest, "reward": {"heal_percent": 50}})
	Hooks.emit("object.used", {"world": _world, "player": {"kind": "player", "id": 1}, "id": chest, "def_id": "chest_small", "position": Vector3.ZERO})
	_check("opened: healed", p.hp > 50.0, true)
	_world.objects.remove(chest)
	_go(21.0)
	_ask("task", {"kind": "reach", "text": "Go", "at": [40, 40], "limit": 20})
	_go(21.0)
	_check("too late", _events().contains("failed: the time is up"), true)
	_no_chat()


func _check_deals() -> void:
	var p := _fresh()
	_quiet_chat()
	p.gold = 100.0
	var q := _player(Vector3(3.0, 0.0, 0.0), 2)
	q.gold = 150.0
	var offer := {"text": "200 gold for a minute of peace", "price": 200, "gives": {"truce_seconds": 60}}
	_check("nobody is asked for more than there is", _ask("deal", offer.merged({"price": 300}, true)).has("error"), true)
	_check("nor for nothing", _ask("deal", {"text": "a", "price": 5, "gives": {}}).has("error"), true)
	_check("offered", _ask("deal", offer).get("offered"), true)
	_yes(1, "yes, but how")
	_check("only a plain yes is one", _mod.deals.open.agreed, {})
	_yes(1, "Да!")
	_check("one alone cannot pay it: nothing is taken", [p.gold, q.gold, _mod.truce.until.size()], [100.0, 150.0, 0])
	_yes(2, "+")
	_check("both can, in equal parts", [p.gold, q.gold], [0.0, 50.0])
	_check("... and there is peace", [_ask("look").your_pot, _mod.truce.until.has("all")], [200, true])
	_check("which Claude cannot break", _ask("truce", {"on": false}).has("error"), true)
	_ask("take_over")
	_mod._release()
	_check("... nor by letting go", _mod.truce.until.has("all"), true)
	_check("a gift out of the pot", [_ask("gift", {"player": 1, "gold": 150}).get("pot_left"), p.gold], [50, 150.0])
	_check("... and no more than is in it", _ask("gift", {"player": 1, "gold": 51}).has("error"), true)
	_go(61.0)
	_check("the peace runs out", _mod.truce.until.size(), 0)
	_ask("deal", {"text": "a", "price": 10, "gives": {"heal_percent": 50}, "player": 1, "seconds": 10})
	_yes(2, "+")
	_check("who was not asked cannot take it", [_mod.deals.open.is_empty(), q.gold], [false, 50.0])
	_go(11.0)
	_check("nobody took it", [_mod.deals.open.is_empty(), _world.objectives.list.size()], [true, 0])
	_no_chat()


func _yes(peer: int, text: String) -> void:
	Hooks.emit("chat.message", {"world": _world, "peer": peer, "name": "T", "text": text, "phrase": "", "team": "", "cancel": false})


func _check_champions() -> void:
	var p := _fresh()
	_ask("take_over")
	_check("a champion costs", _ask("champion", {"name": "Gnaw", "kind": "spider"}).has("error"), true)
	_mod.purse.money = 1000.0
	var cost: float = Content.enemies.spider.cost * 6.0
	_check("it comes", _ask("champion", {"name": "Gnaw", "kind": "spider"}).get("champion"), "Gnaw")
	_check("... for its price", absf(1000.0 - _mod.purse.money - cost) < 0.01, true)
	var one: Object = _mod.champions.list[0]
	var full: float = _world.enemies.max_hp[one.slot]
	_check("... tough and big", [full >= Content.enemies.spider.health * 3.9, _world.enemies.scale_of(one.slot) > 1.4], [true, true])
	_check("... its name on the screens", _world.objectives.list.values()[0].values, ["Gnaw"])
	_check("... once", _ask("champion", {"name": "gnaw", "kind": "spider"}).has("error"), true)
	Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": one.slot}, full * 0.8, "physical")
	_go(1.0)
	_check("beaten it runs", [one.runs_until > 0.0, _mod.orders.order_of(one.slot).kind], [true, "fall_back"])
	_go(11.0)
	_check("... and gets away", [one.slot, one.lives, one.grudge, _world.objectives.list.size()], [-1, 0, p.peer_id, 0])
	for n in 2:
		_ask("look")
		_go(45.5)
	_check("... and is back, stronger, after who hurt it", [_mod.champions.there(one), _world.enemies.max_hp[one.slot] > full,
		_mod.orders.given["squad:champion%d" % one.number].player], [true, true, 1])
	var slot: int = one.slot
	p.gold = 0.0
	Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": slot}, 1000000.0, "physical")
	_check("dead for good, and paid for", [_mod.champions.list.size(), p.gold > 0.0], [0, true])
	var there: int = _group("spider", 1, Vector3(0.0, 0.0, 20.0))[0]
	_ask("champion", {"name": "Sly", "enemy": _mod.report.one(there).id})
	_check("one who is there gets a name", _mod.champions.list[0].slot, there)
	_mod.champions.level_changed()
	_check("another planet: it follows", _mod.champions.list[0].back_at > _world.run_time, true)


func _check_reactions() -> void:
	var p := _fresh()
	var said := _quiet_chat()
	var chest := _world.objects.add("chest_small", Vector3(30.0, 0.0, 9.0))
	_group("spider", 3, Vector3(0.0, 0.0, 24.0))
	_check("an event there is", _ask("react", {"name": "a", "when": {"event": "rain"}, "do": [{"tool": "say"}]}).has("error"), true)
	_check("a tool it may use", _ask("react", {"name": "a", "when": {"event": "boss_came"}, "do": [{"tool": "take_over"}]}).has("error"), true)
	_ask("react", {"name": "ambush", "when": {"event": "object_used", "object": chest},
		"do": [{"tool": "order", "with": {"order": "attack", "player": "$player"}}, {"tool": "say", "with": {"text": "Got you"}}]})
	Hooks.emit("object.used", {"world": _world, "player": {"kind": "player", "id": 1}, "id": chest + 1, "def_id": "chest_small", "position": Vector3.ZERO})
	_go(0.1)
	_check("another chest is not it", said, [])
	Hooks.emit("object.used", {"world": _world, "player": {"kind": "player", "id": 1}, "id": chest, "def_id": "chest_small", "position": Vector3.ZERO})
	_go(0.1)
	_check("the ambush, at once", [said, _mod.orders.given.all.player, _mod.reactions.list.size()], [["Got you"], 1, 0])
	_ask("react", {"name": "near", "when": {"event": "player_near", "object": chest, "metres": 5}, "do": [{"tool": "order", "with": {"order": "free"}}]})
	_go(1.0)
	_check("nobody near yet", _mod.reactions.list.size(), 1)
	p.position = Vector3(28.0, 0.0, 9.0)
	_go(0.5)
	_check("... now", [_mod.reactions.list.size(), _mod.orders.given.size()], [0, 0])
	_ask("react", {"name": "late", "when": {"event": "seconds_later", "seconds": 3}, "do": [{"tool": "order", "with": {"order": "hold"}}]})
	_go(2.0)
	_check("not before its time", _mod.orders.given.size(), 0)
	_go(1.5)
	_check("... then", _mod.orders.given.size(), 1)
	_ask("react", {"name": "low", "when": {"event": "player_low", "percent": 30}, "do": [{"tool": "gift", "with": {"player": "$player", "heal_percent": 20}}]})
	p.hp = 10.0
	_mod.reactions.step(0.2)
	_mod.reactions.step(0.2)
	_check("mercy", p.hp > 25.0, true)
	_world.objects.remove(chest)
	_no_chat()


func _check_bosses() -> void:
	_fresh()
	_player(Vector3(40.0, 0.0, 0.0), 2)
	var offered: Array = _ask("boss").to_choose_from.map(func(b: Dictionary) -> String: return b.id)
	_check("there are bosses to choose from", offered.size() > 1, true)
	_check("no other", _ask("boss", {"boss": "spider"}).has("error"), true)
	var own: Array = BossFight.bosses("")
	var other: String = offered.filter(func(id: String) -> bool: return id not in own)[0]
	_ask("boss", {"boss": other})
	var ctx := {"world": _world, "player": {"kind": "player", "id": 1}, "def_id": own[0], "position": Vector3.ZERO, "cancel": false, "fight": 0, "group": ""}
	Hooks.emit("boss.activate", ctx)
	_check("the players call, the chosen one comes", ctx.def_id, other)
	var tree := _world.enemies.spawn("rotten_treant", Vector3(0.0, 0.0, 60.0))
	_check("a boss that grew into the ground takes no order", _ask("order", {"who": "boss", "order": "attack", "player": 2}).enemies_under_it, 0)
	_world.enemies.kill(tree)
	var boss := _world.enemies.spawn("guardian", Vector3(0.0, 0.0, 30.0))
	_ask("order", {"order": "attack"})
	_check("an order to all is not for a boss", _mod.orders.order_of(boss), null)
	_check("one to it is", _ask("order", {"who": "boss", "order": "attack", "player": 2}).enemies_under_it, 1)
	_go(6.0)
	_check("it goes for whom it is told", _world.enemies.pos[boss].x > 4.0, true)
	var from := _world.enemies.pos[boss]
	_ask("order", {"who": "boss", "order": "move", "at": [-30, 30]})
	_go(6.0)
	_check("... and where", _world.enemies.pos[boss].x < from.x - 3.0, true)
	_check("but not away for ever", _ask("order", {"who": "boss", "order": "fall_back"}).has("error"), true)
	_go(10.0)
	_check("... and then as ever", [_mod.orders.order_of(boss), Content.enemies.guardian.behavior], [null, _own.guardian[0]])


func _check_sky() -> void:
	_fresh()
	_check("fog comes", _ask("sky", {"weather": "fog", "seconds": 30}).has("done"), true)
	_check("... over the level", _world.level.weather.called.weather, "claude_fog")
	_check("not at every whim", _ask("sky", {"weather": "storm"}).has("error"), true)
	_go(31.0)
	_check("... and goes", _world.level.weather.called.weather, "")
	_check("no other weather", _ask("sky", {"weather": "frogs"}).has("error"), true)
	var by_itself := WeatherClock.chances(PlanetDef.current)
	_check("they never come by themselves", [by_itself.claude_fog, by_itself.claude_darkness], [0.0, 0.0])


func _check_memory() -> void:
	var kept := [{}]
	_mod.memory.read = func() -> Dictionary: return kept[0]
	_mod.memory.write = func(d: Dictionary) -> bool:
		kept[0] = d.duplicate(true)
		return true
	_mod.memory._loaded = false
	_fresh()
	_mod.purse.take()
	_mod.purse.money = 1000.0
	_ask("champion", {"name": "Gnaw", "kind": "spider"})
	var by: int = _group("golem", 1, Vector3(0.0, 0.0, 9.0))[0]
	Hooks.emit("player.died", {"world": _world, "player": {"kind": "player", "id": 1}, "attacker": {"kind": "enemy", "id": by}})
	_check("a note", _ask("remember", {"about": "T1", "text": "Runs left"}).get("remembered"), true)
	_ask("remember", {"about": "Somebody", "text": "Elsewhere"})
	Hooks.emit("run.ended", {"world": _world, "won": false, "time": 1.0, "winners": null, "team": ""})
	_check("kept in plain values", RunSave.plain_copy(kept[0]).ok, true)
	_mod.memory._loaded = false
	_fresh()
	var known := _ask("recall")
	_check("the next match knows them", [known.players.T1.matches, known.players.T1.deaths, known.players.T1.last_deaths[0].by], [1.0 if known.players.T1.matches is float else 1, 1, "golem"])
	_check("... and what was noted of who is here", known.notes.map(func(n: Dictionary) -> String: return n.text), ["Runs left"])
	_check("... and who was never beaten", known.champions_never_beaten[0].name, "Gnaw")
	_check("what they are made of", _ask("players").players[0].has("cards"), true)
	_check("all is forgotten if asked", [_ask("remember", {"forget_all": true}).has("done"), kept[0].players], [true, {}])


## The whole game: the console's commands, things placed, the lobby, and what stays shut.
func _check_access() -> void:
	var p := _fresh()
	var other := _player(Vector3(10.0, 0.0, 0.0), 2)
	other.player_name = "Big Bob"
	_check("no console, no command", _ask("command", {"line": "heal"}).has("error"), true)
	var main := Node.new()
	main.name = "Main"
	get_tree().root.add_child(main)
	var console := Console.new()
	main.add_child(console)
	var members := {1: {"character": p.character, "ready": false, "host": true}, 2: {"character": p.character, "ready": false, "host": false}}
	var lobby := Lobby.new()
	main.add_child(lobby)
	lobby.world = _world
	lobby.settings = MatchSettings.new()
	lobby.members = members
	_world.lobby = lobby
	var out := _ask("command", {"line": "gold 120; gold 30 \"Big Bob\"; nonsense"})
	_check("several commands, me is the host", [p.gold, other.gold], [120.0, 30.0])
	_check("... each with its answer", [out.results.size(), out.results[0].has("answer"), out.results[2].has("error")], [3, true, true])
	_ask("command", {"line": "gold 7", "player": 2})
	_check("... or whoever is named", [p.gold, other.gold], [120.0, 7.0])
	_check("nobody of that id", _ask("command", {"line": "gold 7", "player": 99}).has("error"), true)
	_ask("command", {"line": "dial enemy_speed 1.5"})
	_check("a dial turns", Dials.of("enemy_speed"), 1.5, 0.01)
	_ask("command", {"line": "reset"})
	_check("... and back", Dials.of("enemy_speed"), 1.0, 0.01)
	for line: String in ["", "  ", "quit", "set volume 1", "kick T1", "kick all", ";".join(range(30))]:
		_check("refused: %s" % line, _ask("command", {"line": line}).has("error"), true)
	for line: String in ["eval 1+1", "EVAL 1+1", "\"eval\" 1+1", " eval 1+1"]:
		_check("no code: %s" % line, "any_code" in str(_ask("command", {"line": line}).get("error", "")), true)
	var known: Array = _ask("commands").commands
	_check("the commands are told, with their arguments", known.any(func(t: String) -> bool: return t.begins_with("give <item> [count=1]")), true)
	_check("... not those out of reach", known.any(func(t: String) -> bool: return t.begins_with("eval") or t.begins_with("quit")), false)
	_check("... all of them without a filter", _ask("commands", {"filter": null}).commands.size(), known.size())
	_check("ids are told", _ask("commands", {"ids_of": "enemy", "filter": "spider"}).ids.size() > 0, true)
	_check("... of what there is", _ask("commands", {"ids_of": "secrets"}).has("error"), true)
	_mod.api.set_setting("any_code", true)
	_check("code, once the host allows it", _ask("command", {"line": "eval 1+1"}).results[0].answer, "2")
	_mod.api.set_setting("any_code", false)
	_check_place()
	await _check_command_reactions(p)
	_check_no_stand_in(p, other)
	_check_lobby(lobby)
	_mod.api.set_setting("full_access", false)
	for call: Array in [["command", {"line": "heal"}], ["commands", {}], ["place", {"what": "enemy", "id": "spider", "at": [5, 5]}],
			["place", {"remove": 1}], ["lobby", {}]]:
		_check("switched off: %s" % call[0], "full_access" in str(_ask(call[0], call[1]).get("error", "")), true)
	_check("... and still the director", _ask("spawn", {"units": [{"enemy": "spider"}]}).has("units"), true)
	_mod.api.set_setting("full_access", true)
	_world.lobby = null
	get_tree().root.remove_child(main)
	main.free()


func _check_place() -> void:
	_world.enemies.clear()
	var out := _ask("place", {"what": "enemy", "id": "spider", "count": 6, "at": [20, -20], "squad": "gift", "health": 2})
	_check("enemies where they are wanted", [out.get("placed"), _world.enemies.hostile_count(), _mod.orders.squads.gift.members.size()], [6, 6, 6])
	_check("... round the place", _mean_distance(_mod.orders.squads.gift.members.keys(), Vector3(20.0, 0.0, -20.0)) < 6.0, true)
	_check("... for nothing", _mod.purse.on, false)
	var chest: int = _ask("place", {"what": "object", "id": "chest_small", "at": [5, 5]}).objects[0]
	_check("a chest", _world.objects.list[chest].kind, "chest_small")
	_ask("place", {"remove": chest})
	_check("... and gone", _world.objects.list.has(chest), false)
	var card: String = Content.items.values().filter(func(d: ItemDef) -> bool: return d.pack != "" and not d.hidden)[0].id
	var before := _world.pickups.list.size()
	_ask("place", {"what": "card", "id": card, "count": 2, "player": 2})
	_check("cards at a player's feet", _world.pickups.list.size(), before + 2)
	_player(Vector3(-20.0, 12.0, -20.0), 3)
	var under: int = _ask("place", {"what": "object", "id": "chest_small", "player": 3, "elite": null}).objects[0]
	_check("on the ground under one who flies", _world.objects.list[under].pos.y, _world.level.height_at(-20.0, -20.0), 0.1)
	_world.objects.remove(under)
	_world.players[3].queue_free()
	_world.players.erase(3)
	for bad: Dictionary in [{}, {"what": "enemy", "id": "dragon", "at": [1, 1]}, {"what": "enemy", "id": "spider", "at": [1]},
			{"what": "enemy", "id": "spider", "object": 99999}, {"what": "enemy", "id": "spider", "player": 99},
			{"what": "object", "id": "chest_small", "at": [1, 1], "elite": "fast"}, {"remove": 99999},
			{"what": "object", "id": "chest_small", "at": [1, 1], "squad": "x"}]:
		_check("an error: %s" % bad, _ask("place", bad).has("error"), true)
	_world.enemies.clear()


func _check_command_reactions(p: Player) -> void:
	_check("a reaction may command", _ask("react", {"name": "pay", "when": {"event": "seconds_later", "seconds": 1},
		"do": [{"tool": "command", "with": {"line": "gold 55"}}, {"tool": "place", "with": {"what": "enemy", "id": "spider", "at": [9, 9]}}]}).has("ready"), true)
	_mod.reactions.step(0.2)
	_world.run_time += 2.0
	_mod.reactions.step(0.2)
	_mod.reactions.step(0.2)
	_check("... not in the middle of a tick", [p.gold != 55.0, _world.enemies.hostile_count()], [true, 0])
	await get_tree().process_frame
	_check("... but right after it, with what follows", [p.gold, _world.enemies.hostile_count()], [55.0, 1])
	_ask("look")
	_mod.reactions._do("order", [{"tool": "command", "with": {"line": "killall; nonsense"}},
		{"tool": "place", "with": {"what": "enemy", "id": "spider", "count": 5, "at": [9, 9]}}], 0)
	_check("one step after the other", _world.enemies.hostile_count(), 5)
	_check("... and what failed in it is told", "nonsense: no such command" in str(_ask("look").since_last_look.events), true)
	_world.enemies.clear()
	for one: Array in [["first", "command", {"line": "killall"}], ["second", "place", {"what": "enemy", "id": "spider", "count": 5, "at": [9, 9]}]]:
		_mod.reactions._due.append([one[0], [{"tool": one[1], "with": one[2]}], 0])
	_mod.reactions.step(0.2)
	await get_tree().process_frame
	_check("one reaction after the other", _world.enemies.hostile_count(), 5)
	_world.enemies.clear()


## A command meant for the host is not carried out on somebody else.
func _check_no_stand_in(p: Player, other: Player) -> void:
	p.alive = false
	other.gold = 1.0
	_ask("command", {"line": "gold 77"})
	_check("me is the host, a fallen one too", [p.gold, other.gold], [77.0, 1.0])
	_ask("command", {"line": "revive"})
	_check("... who can be brought back", p.alive, true)
	_world.players.erase(1)
	_check("... and nobody else while the host still loads", [_ask("command", {"line": "gold 77"}).has("error"), other.gold], [true, 1.0])
	_world.players = {1: p, 2: other}
	_world.lobby.members[1].host = false
	_check("no host among several: me is nobody", _ask("command", {"line": "gold 88"}).has("error"), true)
	_check("... all is all", _ask("command", {"line": "gold 88 all"}).has("results"), true)
	_world.lobby.members[1].host = true


func _check_lobby(lobby: Lobby) -> void:
	_check("a run is on: the lobby only tells", [_ask("lobby").in_the_lobby, _ask("lobby", {"start": true}).has("error"),
		_ask("lobby", {"settings": {"max_players": 3}}).has("error")], [false, true, true])
	_ask("take_over")
	_mod.purse.money = 40.0
	_world.director.credits = 0.0
	lobby.open = true
	_check("the lobby is open: no run for us", [_ask("look").has("players"), _mod.world, _world.director.credits], [false, null, 0.0])
	_check("... nothing to place", _ask("place", {"what": "enemy", "id": "spider", "at": [5, 5]}).has("error"), true)
	_check("the lobby is open: no commands", _ask("command", {"line": "heal"}).has("error"), true)
	var said := _ask("lobby", {"settings": {"max_players": 3, "mode": "nowhere"}})
	_check("settings change", [lobby.settings.max_players, said.settings.max_players], [3, 3])
	_check("... and what does not is told", said.get("not_taken"), ["mode"])
	_check("no setting of ours through its options", [_ask("lobby", {"options": {"claude_director.any_code": true}}).get("not_taken"),
		_mod.api.setting_value("any_code")], [["claude_director.any_code"], false])
	lobby.open = false
	Hooks.emit("run.started", {"world": _world, "seed": 1, "resumed": false})
	_check("the next run is there again", _ask("look").match, "on")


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
