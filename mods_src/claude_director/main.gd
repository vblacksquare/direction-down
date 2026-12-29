extends ModBase
## Claude as the director of the match. The server of the match speaks MCP to this computer (http.gd, mcp.gd): Claude looks
## at the fight (report.gd), buys enemies with what the game's director would have earned (purse.gd) and gives them orders
## (orders.gd). Beyond that seat it has the whole game: the console's commands and the lobby (access.gd).
##
## Nothing changes until Claude takes over, and the game's own director is back as soon as Claude lets go, falls silent or
## the run ends. The mod is the server's alone: players who join need nothing.

const Access := preload("access.gd")
const Bosses := preload("bosses.gd")
const Builds := preload("builds.gd")
const Champions := preload("champions.gd")
const Deals := preload("deals.gd")
const Http := preload("http.gd")
const Map := preload("map.gd")
const Mcp := preload("mcp.gd")
const Memory := preload("memory.gd")
const Orders := preload("orders.gd")
const Pause := preload("pause.gd")
const Purse := preload("purse.gd")
const Reactions := preload("reactions.gd")
const Report := preload("report.gd")
const Skies := preload("sky.gd")
const Talk := preload("talk.gd")
const Tasks := preload("tasks.gd")
const Treasury := preload("treasury.gd")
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
## A boss that only walks away is no fight: so long at the most, and not again for as many seconds more.
const BOSS_MEEK := 15.0
const BOSS_REST := 25.0
const REACTION := [5.0, 600.0, 180.0]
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
var treasury: Treasury
var tasks: Tasks
var deals: Deals
var champions: Champions
var reactions: Reactions
var sky: Skies
var bosses: Bosses
var memory := Memory.new()
var access := Access.new()

var _mcp: Mcp
var _retry_at := 0
var _complained := false
## Run seconds since Claude last said something.
var _silent := 0.0
## Those who wait: [reply, from, until] in real milliseconds.
var _waiting: Array[Array] = []
var _listening_to_targets := false
var _listening_to_blows := false
## Run seconds from which a boss may be sent away again.
var _boss_meek_at := 0.0


func _mod_init() -> void:
	api.setting({"id": "port", "type": "number", "default": float(PORT), "min": 1024.0, "max": 65535.0, "step": 1.0,
		"server": true, "changed": func(_value: Variant) -> void:
			if http != null:
				_open()})
	api.setting({"id": "full_access", "type": "switch", "default": true, "server": true})
	api.setting({"id": "any_code", "type": "switch", "default": false, "server": true})
	access.setting = api.setting_value
	access.write_log = api.log
	# The server is up, or the run has begun, or the mod was read again: whichever is first.
	api.on("server.settings", func(_ctx: Dictionary) -> void: _start())
	api.on("mods.reloaded", func(ctx: Dictionary) -> void:
		if ctx.id == api.mod.id and ctx.world != null and ctx.world.is_server:
			_start()
			_begin(ctx))
	# Before the game (mods/core/warband) and other mods, which put their behaviours in place here.
	api.on("run.started", _begin, -LAST - 100)
	memory.read = api.server_data
	memory.write = api.set_server_data
	api.on("run.ended", func(ctx: Dictionary) -> void:
		if world != null:
			report.tell("the run is over", true)
			_write_down(bool(ctx.get("won", false)))
			_let_go())
	api.on("level.changed", func(ctx: Dictionary) -> void:
		if _is_ours(ctx):
			orders.forget()
			truce.forget()
			purse.forget()
			tasks.forget()
			deals.forget()
			reactions.forget()
			sky.forget()
			bosses.choice = ""
			_boss_meek_at = 0.0
			champions.level_changed()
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
			report.killed(ctx.def_id)
			champions.killed(int(ctx.enemy))
			tasks.killed(int(ctx.enemy), ctx.def_id))
	api.on("damage.after", func(ctx: Dictionary) -> void:
		if _is_ours(ctx):
			report.hurt(ctx)
			champions.hurt(ctx))
	# As it goes out to the others: after those who change or stop it.
	api.on("chat.message", talk.hear, LAST)
	api.on("chat.message", func(ctx: Dictionary) -> void:
		if world != null and str(ctx.get("team", "")) == "":
			deals.hear(ctx), LAST + 1)
	api.on("boss.activate", func(ctx: Dictionary) -> void:
		if _is_ours(ctx):
			bosses.activate(ctx))
	_hear("player.died", func(ctx: Dictionary) -> String:
		_fell(ctx)
		return "%s has fallen" % report.name_of(ctx.player.id))
	_hear("player.revived", func(ctx: Dictionary) -> String: return "%s is back up" % report.name_of(ctx.player.id))
	api.on("object.used", func(ctx: Dictionary) -> void:
		var what := map.used(ctx) if _is_ours(ctx) else ""
		if what != "":
			report.tell("%s %s" % [report.name_of(ctx.player.id), what])
			tasks.used(int(ctx.id))
			reactions.happened("object_used", {"object": int(ctx.id), "kind": ctx.def_id, "player": int(ctx.player.id)}))
	_hear("boss.spawned", func(ctx: Dictionary) -> String:
		reactions.happened("boss_came", {})
		return "the boss %s has come" % ctx.def_id)
	_hear("boss.phase", func(ctx: Dictionary) -> String:
		reactions.happened("boss_phase", {"phase": int(ctx.phase)})
		return "the boss %s is in its phase %d" % [ctx.def_id, ctx.phase])
	_hear("boss.killed", func(ctx: Dictionary) -> String:
		reactions.happened("boss_died", {})
		return "the boss %s has fallen" % ctx.def_id)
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
	_mind_lobby()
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
	_leave_run()
	_start()
	world = ctx.world
	orders = Orders.new(world)
	purse = Purse.new(world, orders)
	report = Report.new(world, orders, purse)
	truce = Truce.new(world, orders)
	report.truce = truce
	map = Map.new(world)
	orders.tell = report.tell
	treasury = Treasury.new(world)
	tasks = Tasks.new(world, report, treasury)
	deals = Deals.new(world, report, treasury, truce)
	champions = Champions.new(world, orders, report, treasury)
	reactions = Reactions.new(world)
	sky = Skies.new(world)
	bosses = Bosses.new(world)
	_boss_meek_at = 0.0
	tasks.announce = _announce
	deals.announce = _announce
	for one: Object in [tasks, deals, champions, orders]:
		one.happened = reactions.happened
	champions.place = func(near: Player) -> Vector3: return purse.place(near, "any", 0.0)
	reactions.act = _react_with
	reactions.tell = report.tell
	reactions.place_of = map.place_of
	report.tell("the run has begun")


## The run was left without an end (the commands restart and lobby): what was saved up in it is not for the next one.
func _leave_run() -> void:
	if world != null and is_instance_valid(world):
		purse.forget()
	_let_go()


## The match is the game's again.
func _let_go() -> void:
	if world == null:
		return
	if is_instance_valid(world):
		orders.forget()
		truce.forget()
		purse.give_back()
		tasks.forget()
		deals.forget()
		champions.forget()
		reactions.forget()
		sky.release()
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
	tasks.step(ctx.delta)
	deals.step(ctx.delta)
	champions.step(ctx.delta)
	reactions.step(ctx.delta)
	sky.step()
	report.step(ctx.delta)
	_mind_targets()
	if _is_directing():
		_silent = 0.0 if not _waiting.is_empty() else _silent + ctx.delta
		if _silent > PATIENCE:
			api.log("Claude has been silent for %d s: the game's own director goes on" % int(PATIENCE))
			report.tell("you said nothing for %d s: the game's own director took over" % int(PATIENCE), true)
			_release()
			_silent = 0.0


func _is_directing() -> bool:
	return purse.on or not (orders.given.is_empty() and (truce.until.is_empty() or truce.is_sworn()) and deals.open.is_empty()
		and reactions.list.is_empty()) or sky.now != ""


## What was promised to the players stays: tasks, a paid peace. An offer nobody has taken does not.
func _release() -> void:
	deals.withdraw()
	reactions.forget()
	sky.release()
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
	_mind_lobby()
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
		reply.call(_say(given))
		return
	if tool in ["remember", "recall"]:
		reply.call(_remember(given) if tool == "remember" else _recall(given))
		return
	# The lobby is there without a run, and commands say themselves when there is none.
	if tool in ["command", "commands", "lobby"]:
		reply.call({"command": access.command, "commands": access.list, "lobby": access.lobby_tool}[tool].call(given))
		return
	if world == null:
		reply.call({"error": "no run is on. The players are in the lobby, or the last run is over; call wait"})
		return
	reply.call(_do(tool, given))


## The tools that need a run and answer at once. Reactions come this way too.
func _do(tool: String, given: Dictionary) -> Dictionary:
	var hands := {
		"look": _look, "bestiary": report.bestiary, "map": map.whole, "players": Builds.of.bind(world, report),
		"take_over": _take_over.bind(given), "enemies": _list.bind(given), "squad": _regroup.bind(given), "truce": _truce.bind(given),
		"pause": _pause.bind(given), "spawn": _spawn.bind(given), "order": _order.bind(given), "task": _task.bind(given),
		"deal": _deal.bind(given), "gift": _gift.bind(given), "champion": _champion.bind(given), "react": _react.bind(given),
		"sky": _sky.bind(given), "boss": _boss.bind(given), "say": _say.bind(given), "place": _place.bind(given),
	}
	return hands[tool].call() if hands.has(tool) else {"error": "no tool %s" % tool}


## A step of a reaction. The step before it may have ended the run.
func _react_with(tool: String, given: Dictionary) -> Dictionary:
	_mind_lobby()
	if tool == "command":
		return access.command(given)
	return {"error": "the run is over"} if world == null else _do(tool, given)


## The command `lobby` brings the players back there without an end of the run: it is over for us all the same. The next
## one is told by "run.started".
func _mind_lobby() -> void:
	if world != null and access.is_in_lobby():
		_leave_run()


func _take_over(given: Dictionary) -> Dictionary:
	if purse.on != bool(given.get("on", true)):
		if purse.on:
			_release()
		else:
			purse.take()
		api.log("Claude directs the match" if purse.on else "Claude has handed the match back")
	return _look()


func _say(given: Dictionary) -> Dictionary:
	var line := talk.say(_chat(), str(given.get("text", "")))
	if line.has("said"):
		api.log("says: %s" % line.said)
	return line


## A task or a deal, said to everybody: it does not count among the lines Claude may say.
func _announce(text: String) -> void:
	if world.chat != null:
		talk.announce(world.chat, text)


func _look() -> Dictionary:
	var out := {"match": "no run is on: the players are in the lobby, or the last run is over"}
	if world != null:
		out = report.look()
		if pause.on():
			out["your_pause_seconds_left"] = pause.seconds_left()
		var more := {"tasks": tasks.told(), "deal": deals.told() if not deals.open.is_empty() else {}, "champions": champions.told(),
			"reactions": reactions.told(), "sky": sky.now, "boss_will_be": bosses.choice}
		for key: String in more:
			if not more[key].is_empty():
				out[key] = more[key]
		out["your_pot"] = treasury.pot
		out["most_gold_a_task_may_pay_each"] = treasury.most_gold()
		if truce.is_sworn():
			out["paid_peace_seconds_left"] = int(truce.sworn - world.run_time)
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
	if _is_boss_name(who) and kind in Orders.MEEK:
		if world.run_time < _boss_meek_at:
			return {"error": "a boss may be sent away again in %d s" % ceili(_boss_meek_at - world.run_time)}
		seconds = minf(seconds, BOSS_MEEK)
		_boss_meek_at = world.run_time + seconds + BOSS_REST
	var order := orders.give(who, kind, seconds, player, place, way, ring)
	var heard := 0
	for i in world.enemies.size:
		if (orders.heeds(i) or orders.is_boss(i)) and orders.order_of(i) == order:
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
	if who in [Orders.ALL, Orders.BOSS] or Content.enemies.has(who) or orders.squads.has(who):
		return ""
	return "who: \"all\", \"boss\", an enemy's id or a squad there is (%s)" % ", ".join(orders.squads.keys())


func _is_boss_name(who: String) -> bool:
	return who == Orders.BOSS or (Content.enemies.has(who) and not Content.enemies[who].boss.is_empty())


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
	var fault := "bosses keep to no truce" if _is_boss_name(who) else _whose_fault(who)
	if fault != "":
		return {"error": fault}
	if not bool(given.get("on", true)):
		if truce.is_sworn() and who == Orders.ALL:
			return {"error": "the players have paid for this peace: it holds for %d s more" % ceili(truce.sworn - world.run_time)}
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


# --- Scenes ---------------------------------------------------------------------------

static func _within(v: Variant, limits: Array) -> float:
	return clampf(_number(v, limits[2]), limits[0], limits[1])


## A place given as "at" or as "object", null for neither.
func _spot(given: Dictionary) -> Variant:
	if given.get("object") != null:
		return map.place_of(int(_number(given.object, -1.0)))
	return _ground(given.at) if _is_point(given.get("at")) else null


func _task(given: Dictionary) -> Dictionary:
	if given.get("call_off") != null:
		return {"done": "called off"} if tasks.call_off(int(_number(given.call_off, -1.0))) else {"error": "no such task"}
	var task := Tasks.Task.new()
	task.kind = str(given.get("kind", ""))
	task.text = Chat.clean(str(given.get("text", "")))
	task.reward = given.reward if given.get("reward") is Dictionary else {}
	task.place = _spot(given)
	task.radius = _within(given.get("metres"), Tasks.RADIUS)
	task.lasts = _within(given.get("seconds"), Tasks.LASTS)
	var fault := treasury.fault(task.reward)
	if world.run_over or world.in_flight() or world.alive_player_count() == 0:
		fault = "nobody can take a task now"
	elif task.kind not in Tasks.KINDS:
		fault = "kind is one of %s" % ", ".join(Tasks.KINDS)
	elif task.text == "" or task.text.length() > Tasks.TEXT_LENGTH:
		fault = "text: what to do, in the players' language, up to %d characters" % Tasks.TEXT_LENGTH
	elif task.kind in ["hold", "reach"] and task.place == null:
		fault = "%s needs at [x, z] or an object there is" % task.kind
	elif task.kind == "open":
		task.object = int(_number(given.get("object"), -1.0))
		if task.place == null or world.objects.list[task.object].used:
			fault = "open needs an object that is not spent; map says which"
	elif task.kind == "kill":
		fault = _mark(task, str(given.get("who", "")), given)
	if fault != "":
		return {"error": fault}
	return tasks.start(task, _within(given.get("limit"), Tasks.LIMIT))


## Whom a task is after: a champion, a squad, one enemy by its id, or so many of a kind.
func _mark(task: Tasks.Task, who: String, given: Dictionary) -> String:
	var e := world.enemies
	var slots := []
	var champion := champions.by_name(who)
	if given.get("enemy") != null:
		slots = [report.slot_of(int(_number(given.enemy, -1.0)))].filter(func(i: int) -> bool: return i >= 0)
	elif champion != null and champions.there(champion):
		slots = [champion.slot]
	elif orders.squads.has(who):
		slots = orders.squads[who].members.keys().filter(func(i: int) -> bool:
			return e.alive[i] == 1 and e.gen[i] == orders.squads[who].members[i])
	elif who == Orders.ALL or Content.enemies.has(who):
		task.who = who
		task.count = clampi(int(_number(given.get("count"), 10.0)), 1, Tasks.MOST_KILLS)
		return ""
	for i: int in slots:
		task.marked[i] = e.gen[i]
	task.count = slots.size()
	return "" if not slots.is_empty() else "kill needs who (a champion there, a squad, a kind or all, with count) or enemy, an id from enemies"


func _deal(given: Dictionary) -> Dictionary:
	if given.get("withdraw", false) is bool and given.get("withdraw", false):
		return {"done": "withdrawn"} if deals.withdraw() else {"error": "no offer is open"}
	var gives: Dictionary = given.gives.duplicate() if given.get("gives") is Dictionary else {}
	if gives.has("truce_seconds"):
		gives.truce_seconds = clampf(_number(gives.truce_seconds, 0.0), Deals.TRUCE[0], Deals.TRUCE[1])
	elif int(_number(gives.get("heal_percent"), 0.0)) <= 0 and not (gives.get("card") is bool and gives.card):
		return {"error": "gives: truce_seconds, heal_percent or card: what they get for it"}
	var player := 0
	if given.get("player") != null:
		if _player(given.player) == null:
			return {"error": "no such living player; look says who there is"}
		player = _player(given.player).peer_id
	return deals.offer(Chat.clean(str(given.get("text", ""))), int(_number(given.get("price"), 0.0)), gives, player,
		_within(given.get("seconds"), Deals.OPEN))


func _gift(given: Dictionary) -> Dictionary:
	return treasury.gift(_player(given.get("player")), int(_number(given.get("gold"), 0.0)), _number(given.get("heal_percent"), 0.0))


func _champion(given: Dictionary) -> Dictionary:
	var name := Chat.clean(str(given.get("name", "")))
	var player := _player(given.get("player"))
	var slot := report.slot_of(int(_number(given.enemy, -1.0))) if given.get("enemy") != null else -1
	var def: EnemyDef = Content.enemies.get(str(given.get("kind", "")))
	if slot >= 0 and orders.heeds(slot):
		def = world.enemies.defs[world.enemies.etype[slot]]
	var fault := ""
	if name == "" or name.length() > Champions.NAME_LENGTH:
		fault = "name: 1 to %d characters" % Champions.NAME_LENGTH
	elif champions.by_name(name) != null:
		fault = "there is a champion of that name"
	elif champions.list.size() >= Champions.MOST or orders.squads.size() >= Orders.MOST_SQUADS:
		fault = "no more than %d champions at once" % Champions.MOST
	elif player == null or world.in_flight() or world.run_over:
		fault = "nobody can come now, or no such living player"
	elif given.get("enemy") != null and (slot < 0 or not orders.heeds(slot) or world.enemies.elite_of(slot) != null):
		fault = "that enemy is gone, is an elite or takes no orders"
	elif def == null or not def.boss.is_empty() or def.speed <= 0.0:
		fault = "kind: an id from the bestiary that moves and is no boss; or enemy, an id from enemies"
	elif slot < 0:
		fault = purse.refusal(def)
	if fault == "" and not purse.on:
		purse.take()
		purse.money = world.director.credits
		world.director.credits = 0.0
	var price := Champions.price(def) - (def.cost if slot >= 0 else 0.0) if def != null else 0.0
	if fault == "" and purse.money < price:
		fault = "not enough budget: it costs %s, you have %s" % [snappedf(price, 0.1), snappedf(purse.money, 0.1)]
	if fault != "":
		return {"error": fault}
	if slot < 0:
		slot = world.director.put(def.id, purse.place(player, str(given.get("side", "any")), _number(given.get("distance"), 0.0)))
		if slot < 0:
			return {"error": "the map is full"}
		Purse.of_the_crowd(world, slot)
	purse.money -= price
	var one := champions.name_it(slot, name, clampi(int(_number(given.get("get_away"), 1.0)), 0, 2))
	memory.settle(name)
	var kind := str(given.get("order", ""))
	if kind in Orders.KINDS and kind not in ["move", "patrol"]:
		orders.give(Champions.squad(one), kind, ORDER_SECONDS[2], player.peer_id if given.has("player") else 0)
	return {"champion": name, "squad": Champions.squad(one), "budget_left": snappedf(purse.money, 0.1)}


func _react(given: Dictionary) -> Dictionary:
	var name := str(given.get("name", ""))
	if given.get("forget", false) is bool and given.get("forget", false):
		return {"done": "forgotten"} if reactions.list.erase(name) else {"error": "no such reaction"}
	return reactions.add(name, given.when if given.get("when") is Dictionary else {}, given["do"] if given.get("do") is Array else [],
		_within(given.get("seconds"), REACTION))


func _sky(given: Dictionary) -> Dictionary:
	return sky.turn(str(given.get("weather", "")), _within(given.get("seconds"), Skies.LASTS))


func _place(given: Dictionary) -> Dictionary:
	var name := _squad_name(given.get("squad", "")) if given.get("squad") != null else ""
	if given.get("squad") != null and (name == "" or str(given.get("what", "")) != "enemy"):
		return {"error": "squad: only for enemies, a name of 1 to 24 letters, digits, - or _, not \"all\" and not an enemy's id"}
	if name != "" and not orders.squads.has(name) and orders.squads.size() >= Orders.MOST_SQUADS:
		return {"error": "no more than %d squads at once" % Orders.MOST_SQUADS}
	var at: Variant = _spot(given)
	if at == null and given.get("at") == null and given.get("object") == null:
		var near := _player(given.get("player"))
		# On the ground, also under one who flies.
		at = _ground([near.position.x, near.position.z]) if near != null else null
	var slots := []
	var out := access.place(given, world, at, slots)
	slots = slots.filter(func(i: int) -> bool: return i >= 0 and orders.heeds(i))
	if name != "" and not slots.is_empty():
		orders.regroup(name, slots)
		out["squad"] = name
	return out


func _boss(given: Dictionary) -> Dictionary:
	return bosses.choose(str(given.get("boss", "")))


# --- From match to match ----------------------------------------------------------------

func _remember(given: Dictionary) -> Dictionary:
	if given.get("forget_all", false) is bool and given.get("forget_all", false):
		return memory.clear()
	return memory.note(str(given.get("about", "")), str(given.get("text", "")))


func _recall(given: Dictionary) -> Dictionary:
	if given.get("all_notes", false) is bool and given.get("all_notes", false):
		return memory.recall([])
	var names := []
	if world != null:
		names = world.players.values().map(func(p: Player) -> String: return Memory.name_of(p.player_name))
	return memory.recall(names)


func _fell(ctx: Dictionary) -> void:
	tasks.fell()
	reactions.happened("player_died", {"player": int(ctx.player.id)})
	var p: Player = world.players.get(ctx.player.id)
	if p == null:
		return
	var how := {"second": int(world.run_time), "planet": str(world.level_info().get("planet", "")), "stage": int(world.level_info().get("stage", 0)) + 1}
	var slot := int(ctx.attacker.get("id", -1)) if ctx.attacker.get("kind", "") == "enemy" else -1
	if slot >= 0 and slot < world.enemies.size:
		how["by"] = world.enemies.defs[world.enemies.etype[slot]].id
	var near := map.nearest(p.position)
	if near != "":
		how["near"] = near
	memory.died(p.player_name, how)


func _write_down(won: bool) -> void:
	memory.over(won, world.players.values().map(func(p: Player) -> Array: return [p.player_name, p.character, report.taken_by(p.peer_id)]),
		champions.list.map(func(one: Champions.Champion) -> Dictionary:
			return {"name": one.name, "kind": one.kind, "grudge_against": Memory.name_of(one.grudge_name)}))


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
	if text in [Orders.ALL, Orders.BOSS] or Content.enemies.has(text) or text.length() > 24:
		return ""
	return text if RegEx.create_from_string("^[A-Za-z0-9_-]+$").search(text) != null else ""


static func _number(v: Variant, fallback: float) -> float:
	return float(v) if (v is float or v is int) and is_finite(float(v)) else fallback
