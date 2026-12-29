extends RefCounted
## What Claude has laid out in advance: when this happens, do that. The mod does it at the next tick, while Claude would
## still be thinking. What can be done are Claude's own tools, at their own prices and limits.

const MOST := 12
const MOST_STEPS := 5
const TOOLS: Array[String] = ["spawn", "order", "squad", "truce", "pause", "say", "sky", "task", "deal", "gift", "champion",
	"command", "place"]
## Event -> what may narrow it down.
const EVENTS := {
	"object_used": ["object", "kind"], "player_near": ["at", "object", "metres", "player"], "player_low": ["percent", "player"],
	"player_died": ["player"], "boss_came": [], "boss_phase": ["phase"], "boss_died": [], "squad_half": ["squad"], "squad_dead": ["squad"],
	"task_done": ["task"], "task_failed": ["task"], "deal_taken": [], "deal_refused": [], "champion_escaped": ["champion"],
	"champion_back": ["champion"], "champion_died": ["champion"], "seconds_later": ["seconds"],
}
const EVERY := 0.1
## Stands for the player the event is about.
const WHOM := "$player"

var world: World
## func(tool: String, given: Dictionary) -> Dictionary.
var act := Callable()
## func(text: String, urgent: bool).
var tell := Callable()
## func(id: int) -> Variant: where an object stands.
var place_of := Callable()
## Name -> {"when", "do", "until", "since"}.
var list := {}

## [name, steps, player], for the next tick: a hook is no place to put enemies on the map.
var _due: Array[Array] = []
var _wait := 0.0


func _init(p_world: World) -> void:
	world = p_world


func add(name: String, when: Dictionary, steps: Array, seconds: float) -> Dictionary:
	var fault := _fault(name, when, steps)
	if fault != "":
		return {"error": fault}
	list[name] = {"when": when, "do": steps, "until": world.run_time + seconds, "since": world.run_time}
	return {"ready": name, "seconds": int(seconds), "in_all": list.size()}


func _fault(name: String, when: Dictionary, steps: Array) -> String:
	var event := str(when.get("event", ""))
	var out := ""
	if name == "" or name.length() > 24:
		out = "name: 1 to 24 characters"
	elif not list.has(name) and list.size() >= MOST:
		out = "no more than %d reactions at once" % MOST
	elif not EVENTS.has(event):
		out = "when.event is one of %s" % ", ".join(EVENTS.keys())
	elif event == "player_near" and _place(when) == null:
		out = "player_near needs at [x, z] or an object there is"
	elif steps.is_empty() or steps.size() > MOST_STEPS:
		out = "do: 1 to %d steps" % MOST_STEPS
	elif not steps.all(func(s: Variant) -> bool: return s is Dictionary and s.get("tool") in TOOLS and s.get("with", {}) is Dictionary):
		out = "each step is {tool, with}, tool one of %s" % ", ".join(TOOLS)
	for key: String in when:
		if out == "" and key != "event" and key not in EVENTS[event]:
			out = "%s has no %s, only %s" % [event, key, ", ".join(EVENTS[event])]
	return out


func forget() -> void:
	list.clear()
	_due.clear()


## Something has happened; `facts` are what `when` may name.
func happened(event: String, facts: Dictionary) -> void:
	for name: String in list.keys():
		var when: Dictionary = list[name].when
		if when.event == event and when.keys().all(func(key: String) -> bool:
				return key == "event" or key not in facts or str(facts[key]) == str(when[key])):
			_fire(name, int(facts.get("player", 0)))


func step(delta: float) -> void:
	var late := false
	for one: Array in _due:
		# A command may end the run or change the level: not in the middle of a tick. What comes after it waits too.
		late = late or one[1].any(func(s: Dictionary) -> bool: return s.tool == "command")
		if late:
			_do.call_deferred(one[0], one[1], one[2])
		else:
			_do(one[0], one[1], one[2])
	_due.clear()
	_wait -= delta
	if _wait > 0.0 or list.is_empty():
		return
	_wait += EVERY
	for name: String in list.keys():
		var when: Dictionary = list[name].when
		if world.run_time >= list[name].until:
			list.erase(name)
			tell.call("the reaction %s has run out, unused" % name, false)
		elif when.event == "seconds_later":
			if world.run_time >= list[name].since + float(when.get("seconds", 10.0)):
				_fire(name, 0)
		elif when.event in ["player_near", "player_low"]:
			_look(name, when)


func _look(name: String, when: Dictionary) -> void:
	for p: Player in world.players.values():
		if not p.alive or (when.has("player") and int(when.player) != p.peer_id):
			continue
		var so := false
		if when.event == "player_low":
			so = p.hp <= float(p.stats.max_health) * float(when.get("percent", 30.0)) / 100.0
		else:
			var at: Variant = _place(when)
			so = at != null and Vector2(p.position.x - at.x, p.position.z - at.z).length() <= float(when.get("metres", 10.0))
		if so:
			_fire(name, p.peer_id)
			return


func _place(when: Dictionary) -> Variant:
	if when.get("object") is int:
		return place_of.call(when.object)
	var at: Variant = when.get("at")
	if at is Array and at.size() == 2 and at.all(func(n: Variant) -> bool: return n is int or n is float):
		return Vector3(at[0], 0.0, at[1])
	return null


## Each only once.
func _fire(name: String, player: int) -> void:
	_due.append([name, list[name].do, player])
	list.erase(name)


func _do(name: String, steps: Array, player: int) -> void:
	var said: Array[String] = []
	for one: Dictionary in steps:
		var given: Dictionary = (one.get("with", {}) as Dictionary).duplicate(true)
		for key: String in given.keys():
			if given[key] is String and given[key] == WHOM:
				if player != 0:
					given[key] = player
				else:
					given.erase(key)
		var result: Dictionary = act.call(one.tool, given)
		# Of several commands in one step some may have failed.
		var wrong: String = result.error if result.has("error") else "; ".join(result.get("failed", []))
		said.append("%s: %s" % [one.tool, wrong if wrong != "" else "done"])
	tell.call("your reaction %s went off (%s)" % [name, "; ".join(said)], true)


func told() -> Array:
	return list.keys().map(func(name: String) -> Dictionary:
		return {"name": name, "when": list[name].when, "seconds_left": int(list[name].until - world.run_time)})
