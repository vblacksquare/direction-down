extends RefCounted
## The whole game for Claude, past the director's budget and limits: the commands of the server's console, enemies, cards
## and objects put where it likes, and the lobby. The host switches it with the setting `full_access`.
##
## `eval` runs any code on the host's computer, not only in the match, and what strangers type in the chat reaches Claude.
## So it is not part of the full access: the setting `any_code` opens it, and no tool can change a setting of this mod.

const NOT_ALLOWED := "the host has switched full access off (setting claude_director.full_access)"
const NO_CODE := "eval runs code on the host's computer: the host has to allow it (setting claude_director.any_code)"
const NO_RUN := "no run is on, or the level is still being built. In the lobby use the tool lobby"
const MOST_COMMANDS := 20
const MOST_AT_ONCE := 200
## The console answers with whole tables at times.
const LONGEST_ANSWER := 6000
const WHAT: Array[String] = ["enemy", "card", "object"]
const GAP := 0.6
const HEALTH := [0.01, 1000.0]

## func(setting: String) -> Variant, func(text: String) -> void.
var setting := Callable()
var write_log := Callable()


func fault(line: String = "") -> String:
	if not bool(setting.call("full_access")):
		return NOT_ALLOWED
	return NO_CODE if _id(line) == "eval" and not bool(setting.call("any_code")) else ""


# --- Commands -----------------------------------------------------------------------

## The tool `command`: a line as the console takes it, several separated by ";". `player`: who is "me" in it. "failed"
## says which of several did.
func command(given: Dictionary) -> Dictionary:
	var why := fault()
	var lines := Commands.split(_text(given, "line"))
	if why == "" and lines.is_empty():
		why = "line: a command, or several with ; between them. commands says which there are"
	elif why == "" and lines.size() > MOST_COMMANDS:
		why = "no more than %d commands at once" % MOST_COMMANDS
	if why != "":
		return {"error": why}
	var out := []
	var failed: Array[String] = []
	for line in lines:
		var one := {"command": line}
		one.merge(_run(line, given.get("player")))
		if one.has("error"):
			failed.append("%s: %s" % [line, one.error])
		out.append(one)
	if failed.size() == lines.size():
		return {"error": "; ".join(failed)}
	return {"results": out} if failed.is_empty() else {"results": out, "failed": failed}


func _run(line: String, player: Variant) -> Dictionary:
	var world := ModMessages.world
	var console := _console()
	var def := Commands.find(_id(line))
	var me: Player = null
	var why := fault(line)
	if why == "":
		if def == null:
			why = "no such command; commands says which there are"
		elif def.side != "server":
			why = "it runs in a player's own game, which you cannot reach"
		elif console == null or world == null or is_held() or world.stages.busy():
			why = NO_RUN
		else:
			me = _me(world, player)
			if me == null and player != null:
				why = "no such player; look says who there is"
			elif def.id == "kick" and _is_host_meant(def, line, world, me):
				why = "the match runs on the host's computer: the host cannot be kicked"
	if why != "":
		return {"error": why}
	write_log.call("command: %s" % line)
	var reply: Variant = console.run(def, line, me.peer_id if me != null else 0)
	if reply is Dictionary:
		return {"error": Commands.text_of(reply.error)}
	var text := Commands.text_of(reply)
	return {"answer": text.left(LONGEST_ANSWER) if text != "" else "done"}


static func _id(line: String) -> String:
	var words := Commands.words(line)
	return "" if words.is_empty() else str(words[0][0]).to_lower()


## The player named, without one the host, dead or alive. On a server without a host only one who is there alone: nobody
## gets what was meant for another.
static func _me(world: World, player: Variant) -> Player:
	if player != null:
		return world.players.get(int(player)) if player is int or player is float else null
	var host: Player = world.players.get(world.host_peer())
	return world.players.values()[0] if world.host_peer() == 0 and world.players.size() == 1 else host


static func _is_host_meant(def: CommandDef, line: String, world: World, me: Player) -> bool:
	var parsed := Commands.parse(def, line, world, me)
	return parsed.has("args") and parsed.args.player.any(func(p: Player) -> bool: return p.peer_id == world.host_peer())


## The tool `commands`: what there is to write, or the ids a kind of argument takes.
func list(given: Dictionary) -> Dictionary:
	var why := fault()
	if why != "":
		return {"error": why}
	var filter := _text(given, "filter").to_lower()
	if given.get("ids_of") != null:
		return _ids(str(given.ids_of), filter)
	var out := []
	for def: CommandDef in Commands.all().values():
		if def.side != "server" or fault(def.id) != "":
			continue
		var text := String(TranslationServer.translate(def.desc_key))
		if filter == "" or filter in (def.id + " " + text).to_lower():
			out.append(def.usage() + ("" if text == def.desc_key else ": " + text))
	return {"commands": out, "ids_of": _kinds()}


static func _kinds() -> Array:
	return Commands.ids().keys().filter(func(kind: String) -> bool: return kind not in ["setting", "command"])


static func _ids(kind: String, filter: String) -> Dictionary:
	if kind not in _kinds():
		return {"error": "ids_of is one of %s" % ", ".join(_kinds())}
	var defs: Dictionary = Commands.ids()[kind]
	var out := []
	for id: String in defs:
		var name := ""
		if defs[id] is Object and defs[id].get("name_key"):
			name = String(TranslationServer.translate(defs[id].name_key)).get_slice("|", 0)
			name = "" if name == defs[id].name_key else name
		if filter == "" or filter in (id + " " + name).to_lower():
			out.append(id + (": " + name if name != "" else ""))
	return {"ids": out}


# --- Things on the map ----------------------------------------------------------------

## The tool `place`: `count` of a thing round `at`, for nothing. `slots`, if given, gets those of the enemies.
func place(given: Dictionary, world: World, at: Variant, slots: Array = []) -> Dictionary:
	if given.get("remove") != null:
		return _remove(given.remove, world)
	var what := _text(given, "what")
	var id := _text(given, "id")
	var elite := _text(given, "elite")
	var count := clampi(_whole(given.get("count"), 1), 1, MOST_AT_ONCE)
	var known: Dictionary = {"enemy": Content.enemies, "card": Content.items, "object": Content.map_objects}.get(what, {})
	var why := fault()
	if why == "":
		if what not in WHAT:
			why = "what is one of %s" % ", ".join(WHAT)
		elif not known.has(id):
			why = "no such %s; commands with ids_of says which there are" % what
		elif at == null:
			why = "at [x, z], an object there is or a living player: where to put it"
		elif elite != "" and (what != "enemy" or not Content.elites.has(elite)):
			why = "elite: an id of ids_of elite, only for an enemy"
		elif is_held() or world.stages.busy():
			why = NO_RUN
		elif world.run_over or world.in_flight():
			why = "nothing can be placed now: the run is over or the players are between planets"
	if why != "":
		return {"error": why}
	if what == "enemy":
		count = mini(count, MatchSettings.MAX_ENEMIES - world.enemies.alive_count)
	var gap: float = {"enemy": Content.enemies[id].radius * 2.0 * Dials.of("enemy_size") + GAP if what == "enemy" else 0.0,
		"card": 1.2, "object": 2.5}[what]
	var health := clampf(_real(given.get("health"), 1.0), HEALTH[0], HEALTH[1])
	var ids := []
	for n in count:
		var spot := _spot(world, at, n, gap)
		var made := -1
		match what:
			"enemy":
				made = world.enemies.spawn(id, spot, {}, health, elite)
				slots.append(made)
			"card":
				made = world.pickups.place(id, spot)
			"object":
				made = world.objects.add(id, spot)
		if made >= 0:
			ids.append(made)
	if ids.is_empty():
		return {"error": "the map is full" if what == "enemy" else "that one cannot lie on the ground; the command give hands it over"}
	write_log.call("places %d %s" % [ids.size(), id])
	var out := {"placed": ids.size(), "at": [int(at.x), int(at.z)]}
	if what == "object":
		out["objects"] = ids
	return out


func _remove(id: Variant, world: World) -> Dictionary:
	if fault() != "":
		return {"error": fault()}
	if not (id is int and world.objects.list.has(id)):
		return {"error": "no such object; map says what there is"}
	world.objects.remove(id)
	return {"removed": id}


## A spiral that fills a disc.
static func _spot(world: World, at: Vector3, n: int, gap: float) -> Vector3:
	if n == 0:
		return at
	var out := world.level.clamp_inside(at + Vector3.FORWARD.rotated(Vector3.UP, n * 2.39996) * gap * sqrt(n))
	out.y = world.level.height_at(out.x, out.z)
	return out


# --- The lobby --------------------------------------------------------------------------

## The tool `lobby`: how it stands, its settings, the start of the run.
func lobby_tool(given: Dictionary) -> Dictionary:
	var lobby := _lobby()
	var why := fault()
	var values: Dictionary = given.settings if given.get("settings") is Dictionary else {}
	var options: Dictionary = given.options if given.get("options") is Dictionary else {}
	var start: bool = given.get("start", false) is bool and given.get("start", false)
	if why == "":
		if lobby == null or not lobby.enabled or lobby.settings == null:
			why = "this server has no lobby"
		elif not lobby.open and (start or not values.is_empty() or not options.is_empty()):
			why = "a run is on; the command lobby brings everybody back to the lobby, restart begins anew"
		elif start and lobby.members.is_empty():
			why = "nobody is in the lobby"
		elif not values.is_empty() and lobby.host_peer() == 0:
			why = "this server has no host in the lobby whose settings could be changed"
	if why != "":
		return {"error": why}
	var refused := []
	if not values.is_empty():
		lobby.change_settings(lobby.host_peer(), values)
		var now := lobby.settings.to_dict()
		for key: String in values:
			if not now.has(key) or not _same(now[key], values[key]):
				refused.append(key)
	refused.append_array(_set_options(lobby, options))
	if start:
		write_log.call("starts the run")
		lobby.start()
	var out := _told(lobby)
	if not refused.is_empty():
		out["not_taken"] = refused
	return out


## The options of the mode chosen, and no other setting of a mod.
static func _set_options(lobby: Lobby, options: Dictionary) -> Array:
	var mode: GameModeDef = Content.modes.get(lobby.settings.mode)
	var refused := []
	for key: String in options:
		if mode == null or key not in mode.options or not ModSettings.set_by_mod(key, options[key], true) \
				or not _same(ModSettings.value(key), options[key]):
			refused.append(key)
	return refused


static func _told(lobby: Lobby) -> Dictionary:
	var settings := lobby.settings.to_dict()
	settings.erase("packs_off")
	var mode: GameModeDef = Content.modes.get(lobby.settings.mode)
	var options := {}
	for key: String in (mode.options if mode != null else []):
		options[key] = ModSettings.value(key)
	var players := []
	for peer: int in lobby.members:
		var m: Dictionary = lobby.members[peer]
		players.append({"id": peer, "name": str(Net.accepted_peers.get(peer, "?")).replace("\n", " ").left(24), "hero": m.character,
			"ready": m.ready, "host": m.host})
	return {"in_the_lobby": lobby.open, "players": players, "settings": settings, "options": options, "to_choose_from": {
		"mode": Content.modes.keys(), "difficulty": Content.difficulties.keys(), "modifiers": Content.modifiers.keys()}}


## Numbers come as whole ones or not, lists in any order.
static func _same(a: Variant, b: Variant) -> bool:
	if (a is int or a is float) and (b is int or b is float):
		return is_equal_approx(float(a), float(b))
	if a is Array and b is Array:
		return a.size() == b.size() and a.all(func(v: Variant) -> bool: return v in b)
	return typeof(a) == typeof(b) and a == b


# --- Where the game keeps them ------------------------------------------------------------

static func _node(name: String) -> Node:
	return (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Main/" + name)


func _console() -> Console:
	return _node("Console") as Console


func _lobby() -> Lobby:
	return _node("Lobby") as Lobby


## Whether the players are in the lobby.
func is_in_lobby() -> bool:
	var lobby := _lobby()
	return lobby != null and lobby.open


func is_held() -> bool:
	var lobby := _lobby()
	return lobby != null and lobby.holds_run()


## "" for what is left out or null.
static func _text(given: Dictionary, key: String) -> String:
	return "" if given.get(key) == null else str(given[key])


static func _real(v: Variant, fallback: float) -> float:
	return float(v) if (v is float or v is int) and is_finite(float(v)) else fallback


static func _whole(v: Variant, fallback: int) -> int:
	return int(clampf(_real(v, fallback), -1.0e6, 1.0e6))
