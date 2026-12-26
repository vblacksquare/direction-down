extends ModBase
## Claude as the director of the match. The server of the match speaks MCP to this computer (http.gd, mcp.gd): Claude looks
## at the fight (report.gd), buys enemies with what the game's director would have earned (purse.gd) and gives them orders
## (orders.gd).
##
## Nothing changes until Claude takes over, and the game's own director is back as soon as Claude lets go, falls silent or
## the run ends. The mod is the server's alone: players who join need nothing.

const Http := preload("http.gd")
const Map := preload("map.gd")
const Mcp := preload("mcp.gd")
const Orders := preload("orders.gd")
const Pause := preload("pause.gd")
const Purse := preload("purse.gd")
const Report := preload("report.gd")
const Talk := preload("talk.gd")
const Truce := preload("truce.gd")

const PORT := 8747
## Real seconds between two tries to get the port, which the server of the last match may still have.
const RETRY := 3.0
## Seconds of the run after which a director who says nothing is taken for gone.
const PATIENCE := 90.0
const WAIT_MOST := 30.0
## `wait` never answers sooner, or a lively fight would be all answers, seconds.
const WAIT_LEAST := 1.0
const ORDER_SECONDS := [5.0, 180.0, 45.0]
## How far from their target enemies can be told to keep, metres.
const RING := [4.0, 40.0]
const MOST_POINTS := 8
const MOST_LISTED := 60
## After every other handler of a hook, and before.
const LAST := 900

var http: Http
var world: World
var orders: Orders
var purse: Purse
var report: Report
var talk := Talk.new()
var map: Map
var truce: Truce
var pause := Pause.new()

var _mcp: Mcp
var _retry_at := 0
var _complained := false
## Run seconds since Claude last said something.
var _silent := 0.0
## Those who wait: [reply, from, until] in real milliseconds.
var _waiting: Array[Array] = []
var _listening_to_targets := false
var _listening_to_blows := false


func _mod_init() -> void:
	api.setting({"id": "port", "type": "number", "default": float(PORT), "min": 1024.0, "max": 65535.0, "step": 1.0,
		"server": true, "changed": func(_value: Variant) -> void:
			if http != null:
				_open()})
	# The server is up, or the run has begun, or the mod was read again: whichever is first.
	api.on("server.settings", func(_ctx: Dictionary) -> void: _start())
	api.on("mods.reloaded", func(ctx: Dictionary) -> void:
		if ctx.id == api.mod.id and ctx.world != null and ctx.world.is_server:
			_start()
			_begin(ctx))
	# Before the game (mods/core/warband) and other mods, which put their behaviours in place here.
	api.on("run.started", _begin, -LAST - 100)
	api.on("run.ended", func(_ctx: Dictionary) -> void:
		if world != null:
			report.tell("the run is over", true)
			_let_go())
	api.on("level.changed", func(ctx: Dictionary) -> void:
		if _is_ours(ctx):
			orders.forget()
			truce.end(Orders.ALL)
			purse.forget()
			report.tell("the players have come to another planet: %s. Your squads and orders are gone" % ctx.planet, true))
	api.on("run.tick", _tick)
	api.on("director.rate", func(ctx: Dictionary) -> void:
		if purse != null:
			purse.rate(ctx), LAST)
	api.on("director.spawn", func(ctx: Dictionary) -> void:
		if purse != null:
			purse.dress(ctx), -LAST)
	api.on("enemy.killed", func(ctx: Dictionary) -> void:
		if _is_ours(ctx):
			report.killed(ctx.def_id))
	api.on("damage.after", func(ctx: Dictionary) -> void:
		if _is_ours(ctx):
			report.hurt(ctx))
	# As it goes out to the others: after those who change or stop it.
	api.on("chat.message", talk.hear, LAST)
	_hear("player.died", func(ctx: Dictionary) -> String: return "%s has fallen" % report.name_of(ctx.player.id))
	_hear("player.revived", func(ctx: Dictionary) -> String: return "%s is back up" % report.name_of(ctx.player.id))
	api.on("object.used", func(ctx: Dictionary) -> void:
		var what := map.used(ctx) if _is_ours(ctx) else ""
		if what != "":
			report.tell("%s %s" % [report.name_of(ctx.player.id), what]))
	_hear("boss.spawned", func(ctx: Dictionary) -> String: return "the boss %s has come" % ctx.def_id)
	_hear("boss.killed", func(ctx: Dictionary) -> String: return "the boss %s has fallen" % ctx.def_id)
	_hear("alarm.raised", func(ctx: Dictionary) -> String: return "the alarm %s is up: new kinds of enemies, see bestiary" % ctx.alarm)


func _hear(hook: String, words: Callable) -> void:
	api.on(hook, func(ctx: Dictionary) -> void:
		if _is_ours(ctx):
			report.tell(words.call(ctx), true))


func _is_ours(ctx: Dictionary) -> bool:
	return world != null and ctx.world == world


# --- The line to Claude -------------------------------------------------------------

func _start() -> void:
	if http != null:
		return
	var about: Variant = JSON.parse_string(FileAccess.get_file_as_string(api.mod.dir.path_join("tools.json")))
	if not about is Dictionary:
		api.log("tools.json cannot be read")
		return
	http = Http.new()
	_mcp = Mcp.new(http, Mcp.whole(about))
	_mcp.version = api.mod.version
	_mcp.call_tool = _call
	(Engine.get_main_loop() as SceneTree).process_frame.connect(_poll)
	_open()


func _open() -> void:
	var port := int(api.setting_value("port"))
	var err := http.listen(port)
	if err == OK:
		_complained = false
		api.log("Claude can connect to http://%s:%d%s" % [Http.HOST, port, http.path])
	elif not _complained:
		_complained = true
		api.log("port %d is taken (%s): another match? Trying again every %d s" % [port, error_string(err), int(RETRY)])
	_retry_at = Time.get_ticks_msec() + int(RETRY * 1000.0)


## Every frame, also in the lobby and in a pause.
func _poll() -> void:
	if not http.listening():
		if Time.get_ticks_msec() >= _retry_at:
			_open()
		return
	http.poll()
	if world != null and pause.watch(world):
		report.tell("the host has lifted your pause", true)
	if _waiting.is_empty():
		return
	var now := Time.get_ticks_msec()
	for one: Array in _waiting.duplicate():
		if now >= one[2] or world == null or (now >= one[1] + int(WAIT_LEAST * 1000.0) and (report.urgent or talk.pressing(now))):
			_waiting.erase(one)
			one[0].call(_look())


# --- The run ----------------------------------------------------------------------

func _begin(ctx: Dictionary) -> void:
	if not ctx.world.is_server:
		return
	_let_go()
	_start()
	world = ctx.world
	orders = Orders.new(world)
	purse = Purse.new(world, orders)
	report = Report.new(world, orders, purse)
	truce = Truce.new(world, orders)
	report.truce = truce
	map = Map.new(world)
	orders.tell = report.tell
	report.tell("the run has begun")


## The match is the game's again.
func _let_go() -> void:
	if world == null:
		return
	if is_instance_valid(world):
		orders.forget()
		truce.end(Orders.ALL)
		purse.give_back()
	pause.forget(world)
	_mind_targets()
	world = null


func _tick(ctx: Dictionary) -> void:
	if not _is_ours(ctx):
		return
	purse.step(ctx.delta)
	for squad: Orders.Squad in orders.squads.values():
		squad.complete = squad.complete or purse.coming() == 0
	orders.step(ctx.delta)
	truce.step(ctx.delta)
	report.step(ctx.delta)
	_mind_targets()
	if purse.on or not orders.given.is_empty() or not truce.until.is_empty():
		_silent = 0.0 if not _waiting.is_empty() else _silent + ctx.delta
		if _silent > PATIENCE:
			api.log("Claude has been silent for %d s: the game's own director goes on" % int(PATIENCE))
			report.tell("you said nothing for %d s: the game's own director took over" % int(PATIENCE), true)
			_release()


func _release() -> void:
	orders.release(Orders.ALL)
	truce.end(Orders.ALL)
	purse.give_back()


## Listens to the hooks that cost something only while there is a use for them.
func _mind_targets() -> void:
	var bound := truce != null and not truce.until.is_empty()
	if bound != _listening_to_blows:
		_listening_to_blows = bound
		if bound:
			api.on("enemy.telegraph", _telegraph, LAST)
			api.on("damage.before", _blow, -LAST)
		else:
			api.off("enemy.telegraph", _telegraph)
			api.off("damage.before", _blow)
	var wanted := orders != null and orders.names_player()
	if wanted == _listening_to_targets:
		return
	_listening_to_targets = wanted
	if wanted:
		api.on("enemy.target", _target, LAST)
	else:
		api.off("enemy.target", _target)


func _telegraph(ctx: Dictionary) -> void:
	truce.telegraph(ctx)


func _blow(ctx: Dictionary) -> void:
	truce.damage(ctx)


func _target(ctx: Dictionary) -> void:
	orders.target(ctx)


# --- The tools ----------------------------------------------------------------------

func _call(tool: String, given: Dictionary, reply: Callable) -> void:
	_silent = 0.0
	if world != null and not is_instance_valid(world):
		world = null
	if tool == "wait":
		var seconds := clampf(_number(given.get("seconds"), 15.0), WAIT_LEAST, WAIT_MOST)
		var now := Time.get_ticks_msec()
		if world == null:
			# Nothing to see until a run begins: the answer says so, after a while, so that nobody asks in a circle.
			seconds = minf(seconds, 5.0)
			(Engine.get_main_loop() as SceneTree).create_timer(seconds).timeout.connect(func() -> void: reply.call(_look()))
			return
		_waiting.append([reply, now, now + int(seconds * 1000.0)])
		return
	if tool == "look":
		reply.call(_look())
		return
	if tool == "say":
		var line := talk.say(_chat(), str(given.get("text", "")))
		if line.has("said"):
			api.log("says: %s" % line.said)
		reply.call(line)
		return
	if world == null:
		reply.call({"error": "no run is on. The players are in the lobby, or the last run is over; call wait"})
		return
	match tool:
		"bestiary":
			reply.call(report.bestiary())
		"take_over":
			if purse.on != bool(given.get("on", true)):
				if purse.on:
					_release()
				else:
					purse.take()
				api.log("Claude directs the match" if purse.on else "Claude has handed the match back")
			reply.call(_look())
		"map":
			reply.call(map.whole())
		"enemies":
			reply.call(_list(given))
		"squad":
			reply.call(_regroup(given))
		"truce":
			reply.call(_truce(given))
		"pause":
			reply.call(_pause(given))
		"spawn":
			reply.call(_spawn(given))
		"order":
			reply.call(_order(given))


func _look() -> Dictionary:
	var out := {"match": "no run is on: the players are in the lobby, or the last run is over"}
	if world != null:
		out = report.look()
		if pause.on():
			out["your_pause_seconds_left"] = pause.seconds_left()
	var said := talk.take()
	if not said.is_empty():
		out["chat"] = said
	return out


## The chat of the server, which is there before a run and after it too.
func _chat() -> Chat:
	if world != null:
		return world.chat
	return (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Main/Chat") as Chat


## What is wrong with a call of `spawn`, "" if nothing.
func _spawn_fault(given: Dictionary, units: Array, player: Player) -> String:
	var name := str(given.get("squad", ""))
	var side := str(given.get("side", "any"))
	var kind := str(given.get("order", ""))
	var out := ""
	if world.run_over or world.in_flight() or world.alive_player_count() == 0:
		out = "nobody can come now: the run is over, the players are between planets or all have fallen"
	elif units.is_empty() or units.size() > 12:
		out = "units: a list of 1 to 12 {enemy, count, elite}"
	elif side != "any" and not Purse.SIDES.has(side):
		out = "side is any, front, behind, left or right"
	elif player == null:
		out = "no such living player; look says who there is"
	elif name != "" and _squad_name(name) == "":
		out = "a squad's name is 1 to 24 letters, digits, - or _, not \"all\" and not an enemy's id"
	elif name != "" and not orders.squads.has(name) and orders.squads.size() >= Orders.MOST_SQUADS:
		out = "no more than %d squads at once" % Orders.MOST_SQUADS
	elif kind != "" and (name == "" or kind not in Orders.KINDS):
		out = "order needs a squad, and is one of %s" % ", ".join(Orders.KINDS)
	return out


func _spawn(given: Dictionary) -> Dictionary:
	var units: Array = given.units if given.get("units") is Array else []
	var player := _player(given.get("player"))
	var fault := _spawn_fault(given, units, player)
	if fault != "":
		return {"error": fault}
	var side := str(given.get("side", "any"))
	var squad := _squad_name(given.get("squad", ""))
	var kind := str(given.get("order", ""))
	if not purse.on:
		purse.take()
		# What the game's director had saved up is there at once, not a tick later.
		purse.money = world.director.credits
		world.director.credits = 0.0
		api.log("Claude directs the match")
	var asked := 0
	for unit: Variant in units:
		asked += clampi(int(_number(unit.get("count"), 1.0)), 1, Purse.MOST_AT_ONCE) if unit is Dictionary else 0
	var middle := purse.place(player, side, _number(given.get("distance"), 0.0))
	var out := {"units": [], "budget_left": 0.0}
	var bought := 0
	for unit: Variant in units:
		if unit is Dictionary:
			var line := purse.buy(str(unit.get("enemy", "")), clampi(int(_number(unit.get("count"), 1.0)), 1, Purse.MOST_AT_ONCE),
				str(unit.get("elite", "")), squad, middle, clampf(sqrt(asked) * 1.3, 1.5, 9.0))
			bought += line.bought
			out.units.append(line)
	out.budget_left = snappedf(purse.money, 0.1)
	if bought == 0:
		return out
	out["at"] = [int(middle.x), int(middle.z)]
	if squad != "":
		if not orders.squads.has(squad):
			orders.squads[squad] = Orders.Squad.new()
		orders.squads[squad].complete = false
		orders.squads[squad].told_half = false
		if kind != "":
			orders.give(squad, kind, ORDER_SECONDS[2], player.peer_id if given.has("player") else 0)
	return out


func _order(given: Dictionary) -> Dictionary:
	var who := str(given.get("who", Orders.ALL))
	var kind := str(given.get("order", ""))
	var fault := _whose_fault(who)
	if fault == "" and kind != "free":
		fault = _order_fault(given, kind)
	if fault != "":
		return {"error": fault}
	if kind == "free":
		orders.release(who)
		return {"done": "%s: on their own again" % who}
	var player := _player(given.player).peer_id if given.get("player") != null else 0
	var place: Variant = null
	if given.get("object") != null:
		place = map.place_of(int(_number(given.object, -1.0)))
	elif given.get("at") != null:
		place = _ground(given.at)
	var way: Array[Vector3] = []
	if kind == "patrol":
		way.assign((given.points as Array).map(_ground))
	var ring := clampf(_number(given.get("distance"), 0.0), RING[0], RING[1]) if given.get("distance") != null else 0.0
	var seconds := _seconds(given)
	var order := orders.give(who, kind, seconds, player, place, way, ring)
	var heard := 0
	for i in world.enemies.size:
		if orders.heeds(i) and orders.order_of(i) == order:
			heard += 1
	return {"done": "%s: %s for %d s" % [who, kind, int(seconds)], "enemies_under_it": heard}


## What is wrong with a call of `order`, "" if nothing.
func _order_fault(given: Dictionary, kind: String) -> String:
	var points: Variant = given.get("points")
	var out := ""
	if kind not in Orders.KINDS:
		out = "order is free or one of %s" % ", ".join(Orders.KINDS)
	elif given.get("player") != null and _player(given.player) == null:
		out = "no such living player; look says who there is"
	elif given.get("at") != null and not _is_point(given.at):
		out = "at: [x, z], as look and map give places"
	elif given.get("object") != null and map.place_of(int(_number(given.object, -1.0))) == null:
		out = "no such object; map says what there is"
	elif kind == "move" and given.get("at") == null and given.get("object") == null:
		out = "move needs at or object"
	elif kind == "patrol" and not (points is Array and points.size() >= 2 and points.size() <= MOST_POINTS and points.all(_is_point)):
		out = "patrol needs points: 2 to %d places [x, z]" % MOST_POINTS
	return out


func _whose_fault(who: String) -> String:
	if who == Orders.ALL or Content.enemies.has(who) or orders.squads.has(who):
		return ""
	return "who: \"all\", an enemy's id or a squad there is (%s)" % ", ".join(orders.squads.keys())


func _seconds(given: Dictionary) -> float:
	return clampf(_number(given.get("seconds"), ORDER_SECONDS[2]), ORDER_SECONDS[0], ORDER_SECONDS[1])


static func _is_point(v: Variant) -> bool:
	return v is Array and v.size() == 2 and v.all(func(n: Variant) -> bool: return (n is int or n is float) and is_finite(float(n)))


func _ground(v: Array) -> Vector3:
	var place := world.level.clamp_inside(Vector3(v[0], 0.0, v[1]))
	place.y = world.level.height_at(place.x, place.z)
	return place


# --- One by one -----------------------------------------------------------------------

## The slots of those who can take an order and are of `who`, the nearest to a place first.
func _those(who: String, near: Vector3) -> Array:
	var e := world.enemies
	var out := []
	for i in e.size:
		if orders.heeds(i) and (who == Orders.ALL or e.defs[e.etype[i]].id == who or orders.squad_of(i) == who):
			out.append(i)
	out.sort_custom(func(a: int, b: int) -> bool:
		return e.pos[a].distance_squared_to(near) < e.pos[b].distance_squared_to(near))
	return out


func _near(given: Dictionary) -> Vector3:
	if _is_point(given.get("near")):
		return _ground(given.near)
	var p := _player(given.get("player"))
	return p.position if p != null else Vector3.ZERO


func _list(given: Dictionary) -> Dictionary:
	var who := str(given.get("who", Orders.ALL))
	var fault := _whose_fault(who)
	if fault != "":
		return {"error": fault}
	var slots := _those(who, _near(given))
	var out := slots.slice(0, clampi(int(_number(given.get("most"), 30.0)), 1, MOST_LISTED)).map(report.one)
	return {"there_are": slots.size(), "enemies": out}


## A squad of those who are there: by their ids, or so many of a kind, the nearest first.
func _regroup(given: Dictionary) -> Dictionary:
	var name := _squad_name(given.get("squad", ""))
	var who := str(given.get("who", Orders.ALL))
	var fault := _whose_fault(who)
	if name == "":
		fault = "squad: a name of 1 to 24 letters, digits, - or _, not \"all\" and not an enemy's id"
	elif not orders.squads.has(name) and orders.squads.size() >= Orders.MOST_SQUADS:
		fault = "no more than %d squads at once" % Orders.MOST_SQUADS
	if fault != "":
		return {"error": fault}
	var slots := []
	if given.get("enemies") is Array:
		for id: Variant in given.enemies:
			var slot := report.slot_of(int(_number(id, -1.0)))
			if slot >= 0 and orders.heeds(slot) and slot not in slots:
				slots.append(slot)
	else:
		slots = _those(who, _near(given)).slice(0, clampi(int(_number(given.get("count"), 10.0)), 1, 300))
	if slots.is_empty():
		return {"error": "none of them is there any more, or takes orders; enemies says who is"}
	orders.regroup(name, slots)
	return {"squad": name, "joined": slots.size(), "strong": orders.squads[name].members.size()}


func _truce(given: Dictionary) -> Dictionary:
	var who := str(given.get("who", Orders.ALL))
	var fault := _whose_fault(who)
	if fault != "":
		return {"error": fault}
	if not bool(given.get("on", true)):
		truce.end(who)
		_mind_targets()
		return {"done": "%s may strike again" % who, "still_in_force": truce.list()}
	var seconds := _seconds(given)
	truce.call_it(who, seconds)
	_mind_targets()
	var bound := range(world.enemies.size).filter(truce.binds).size()
	return {"done": "%s may not strike for %d s" % [who, int(seconds)], "enemies_bound": bound}


func _pause(given: Dictionary) -> Dictionary:
	if not bool(given.get("on", true)):
		return pause.stop()
	return pause.start(world, clampf(_number(given.get("seconds"), Pause.SECONDS[2]), Pause.SECONDS[0], Pause.SECONDS[1]),
		str(given.get("reason", "")))


## The living player of an id, or anybody alive if none was named; null if there is none.
func _player(id: Variant) -> Player:
	if id != null:
		var named: Player = world.players.get(int(_number(id, 0.0)))
		return named if named != null and named.alive else null
	var alive := world.alive_player_targets()
	return null if alive.is_empty() else world.players.get(alive[world.rng.randi() % alive.size()][0])


## "" for one that will not do.
func _squad_name(given: Variant) -> String:
	var text := str(given)
	if text == Orders.ALL or Content.enemies.has(text) or text.length() > 24:
		return ""
	return text if RegEx.create_from_string("^[A-Za-z0-9_-]+$").search(text) != null else ""


static func _number(v: Variant, fallback: float) -> float:
	return float(v) if (v is float or v is int) and is_finite(float(v)) else fallback
