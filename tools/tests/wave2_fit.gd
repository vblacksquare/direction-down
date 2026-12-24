extends Node
## Where the second round's features meet the rest of the game, on a real server-side World on the Ashen Coast: the
## chat lines of the journey and the camps, the mark on the landing zone, the journal and the achievement facts of
## camps, trade and planets, and the sea after a level change. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/wave2_fit.gd

const PLANET := "ashen_coast"


## The server's chat, noting what it would tell everybody.
class Spy extends Chat:
	var told: Array = []

	func system(key: String, values: Array = [], _but: int = 0) -> void:
		told.append([key, values])


var _world: World
var _chat: Spy
var _p: Player
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("server")
	# The checks act on what they spawn at once: nothing here waits for it to come into the world (enemy_appear.gd).
	Hooks.on("enemy.spawned", func(ctx: Dictionary) -> void: ctx.world.enemies.settle(ctx.enemy))
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	Hooks.on("level.choose", func(ctx: Dictionary) -> void: ctx.planet = PLANET)
	_world = World.new()
	add_child(_world)
	_world.setup_server(7)
	_world.set_physics_process(false)
	_chat = Spy.new()
	add_child(_chat)
	_chat.setup_server(_world)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_p = Player.new()
	_p.setup(_world, 1, "p1", false, false)
	_world.get_node("Players").add_child(_p)
	_world.players[1] = _p
	_check_camp_and_boss()
	_check_trade()
	_check_zone()
	_check_planet()
	_check_built()
	_check_sea()
	_check_floods()
	_check_dropped_peer()
	print("[test] wave2_fit: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_camp_and_boss() -> void:
	Hooks.emit("camp.cleared", {"world": _world, "id": 0, "camp": "nest", "position": Vector3.ZERO})
	Hooks.emit("boss.killed", {"world": _world, "enemy": 0, "def_id": "drowned_keeper"})
	_check("the chat tells of the camp and the boss", _said(), ["CHAT_CAMP_CLEARED", "CHAT_BOSS_DOWN"])
	_check("... by their names", [Chat.format(_chat.told[0][0], _chat.told[0][1]),
		Chat.format(_chat.told[1][0], _chat.told[1][1])], ["Зачищено: Гнездо", "Повержен: Бакенщик"])
	var facts: Dictionary = _facts()
	_check("a camp counts for achievements", [facts.get("camps"), facts.get("camp:nest")], [1, 1])
	_check("... and for the journal", "camp:nest" in _world.stats.journal._pending.get(1, []), true)


func _check_trade() -> void:
	for id: String in ["terminal", "exchanger"]:
		Hooks.emit("object.used", {"world": _world, "def_id": id, "won": true, "player": {"kind": "player", "id": 1}})
		_check("the journal learns of the %s" % id, "object:" + id in _world.stats.journal._pending[1], true)
		_check("... which is one of its places", Content.places.has(id), true)


func _check_zone() -> void:
	var zone := _world.evacuation
	_p.teleport(_world.level.clamp_inside(Vector3(30.0, 0.0, 30.0)))
	var from := _p.position + Vector3(0.0, 1.0, 6.0)
	var find: Callable = Content.ping_kinds.evacuation.find
	_check("no zone, no mark for it", find.call(_world, _p, from, Vector3.FORWARD, 80.0), {})
	zone.center = _p.position
	zone.stage = "leaving"
	zone.leaves_at = _world.run_time - Evacuation.SAME_WISH
	var found: Dictionary = find.call(_world, _p, from, Vector3.FORWARD, 80.0)
	_check("the landing zone can be marked", found.get("ref"), "zone")
	var label: Callable = Content.ping_kinds.evacuation.label
	_check("... by its name", label.call(_world, found), "Зона эвакуации")
	_chat.told.clear()
	_check("a vote to fly home is given", zone.try_leave(_p), true)
	_check("... told in the chat", _said(), ["CHAT_VOTE_HOME"])
	_check("... and on the mark", label.call(_world, found), "Зона эвакуации · за возвращение домой: 1")
	for i in 20:
		zone.try_leave(_p)
	_check("... a player toggling it is not told without end", _chat.told.size() <= 4, true)
	zone.reset()


func _check_planet() -> void:
	_chat.told.clear()
	_world.journey.clear_planet()
	_check("a planet left is told", _said(), ["CHAT_PLANET_CLEARED"])
	_check("... a dry one counts", _facts().get("dry_planets"), 1)


## What was built where it stands (a camp's nest or beacon) is not carried off by a blow or a grasp.
func _check_built() -> void:
	var enemies := _world.enemies
	for id: String in ["nest_heart", "army_beacon"]:
		var at := _world.level.clamp_inside(Vector3(-20.0, 0.0, 20.0))
		var i := enemies.spawn(id, at, {}, 1.0)
		var from := enemies.pos[i]
		enemies.knock(i, Vector3(20.0, 0.0, 0.0))
		_check("%s: no shove moves it" % id, enemies.vel[i].x, 0.0)
		_check("... it cannot be tossed, held or thrown", [enemies.toss(i, Vector3(10.0, 8.0, 0.0)),
			enemies.hold(i, from + Vector3(0.0, 3.0, 0.0), 1.0), enemies.throw_at(i, from + Vector3(5.0, 0.0, 0.0), 1.0)],
			[false, false, false])
		enemies.kill(i)
	var golem := enemies.spawn("golem", _world.level.clamp_inside(Vector3(-25.0, 0.0, 20.0)), {}, 1.0)
	_check("a body still can be", enemies.hold(golem, enemies.pos[golem] + Vector3(0.0, 3.0, 0.0), 1.0), true)


func _check_sea() -> void:
	_check("the coast has a sea", _world.level.tide != null, true)
	_world.call_tide(3.0, 2.0)
	_check("... a boss can call it", _world.level.tide.called.is_empty(), false)
	_world.change_level({"stage": 3, "planet": PLANET})
	_world.stages.take_request()
	_check("... the next coast has its own again", _world.level.tide != null and _world.level.tide.called.is_empty(),
		true)
	_check("... and its boss", BossFight.bosses(PLANET), ["drowned_keeper"] as Array[String])
	_check("... a stone of the ancients", _world.objects.list.values().filter(
		func(o: Dictionary) -> bool: return o.kind == "record_stone").size(), 1)


## What a client may hammer at: chat lines, marks, claims of what it has earned.
func _check_floods() -> void:
	var nested := "[".repeat(600) + "b]".repeat(600)
	var started := Time.get_ticks_msec()
	var left := Chat.clean("a " + nested + " z")
	_check("a line of tags within tags comes out without them, and soon", [left.contains("["),
		Time.get_ticks_msec() - started < 200], [false, true])
	_check("an honest bracket stays", Chat.clean("[b]go[/b] [2]"), "go [2]")
	Net.accepted_peers[1] = "p1"
	var through := 0
	for i in 40:
		through += int(_chat.say(1, "line %d" % i))
	_check("a flood of lines stops at the burst", through >= 1 and through <= 6, true)
	Net.accepted_peers.erase(1)
	var from := _p.position + Vector3(0.0, 1.6, 0.0)
	_check("a ray of no sensible length marks nothing", _world.pings.press(1, from, Vector3(1e30, 0.0, 0.0)), 0)
	var claim := func(data: Variant) -> void:
		_world.unlocks._on_claim({"world": _world, "player": {"kind": "player", "id": 1}, "data": data})
	for i in 40:
		claim.call({"open": {}, "loadout": {}})
	claim.call({"open": {"modifier": ["giants"]}, "loadout": {}})
	_check("claims past the limit are not looked at", _world.unlocks.allows("modifier", "giants"), false)


## A peer the network has already dropped, though nothing has said so yet, is sent nothing.
func _check_dropped_peer() -> void:
	var server := ENetMultiplayerPeer.new()
	var port := 0
	for i in 200:
		port = 41000 + (OS.get_process_id() + i) % 2000
		if server.create_server(port) == OK:
			break
	multiplayer.multiplayer_peer = server
	var client := ENetMultiplayerPeer.new()
	client.create_client("127.0.0.1", port)
	var until := Time.get_ticks_msec() + 3000
	while multiplayer.get_peers().is_empty() and Time.get_ticks_msec() < until:
		client.poll()
		multiplayer.poll()
		OS.delay_msec(5)
	var peers := multiplayer.get_peers()
	_check("somebody connects", peers.size(), 1)
	if peers.size() == 1:
		server.get_peer(peers[0]).reset()
		_check("... and once dropped is not sent to", Net.send_to_mod(peers[0], "game:test", "x", 1), false)
	client.close()
	server.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()


func _facts() -> Dictionary:
	return _world.stats.facts.record(_p, {}, false)


func _said() -> Array:
	return _chat.told.map(func(line: Array) -> String: return line[0])


func _check(what: String, got: Variant, want: Variant) -> void:
	if got == want:
		print("  ok   %s" % what)
	else:
		_failed += 1
		print("  FAILED %s (got %s, want %s)" % [what, got, want])
