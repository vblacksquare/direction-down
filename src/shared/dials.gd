class_name Dials
## The dials of the match: multipliers of its time, sizes, damage and the rest, 1 each in the ordinary game. The same on
## the server and on every client, which predict and draw by them: the server decides and World sends every change.
##
## A dial is turned by several at once: each source (a mod, the mode, the console, whoever calls set_value) has a value of
## its own, and they are multiplied. So two mods that both touch one dial do not undo each other, and taking a source
## away leaves the rest as they were. The product stays within the dial's limits.

## The game's own: id -> [least, most]. Mods add theirs with ModApi.dial.
const GAME := {
	# Time. "time" runs the whole match, sounds and effects apart; the others only their part of it, on top.
	"time": [0.1, 4.0], "player_time": [0.1, 4.0], "enemy_time": [0.0, 4.0], "projectile_time": [0.0, 4.0],
	# Sizes, with what is hit and what is drawn alike; of pickups only the looks.
	"player_size": [0.2, 5.0], "enemy_size": [0.2, 5.0], "projectile_size": [0.1, 10.0], "pickup_size": [0.2, 5.0],
	# Fighting.
	"player_damage": [0.0, 100.0], "enemy_damage": [0.0, 100.0], "player_health": [0.01, 100.0],
	"enemy_health": [0.01, 100.0], "player_attack_speed": [0.1, 5.0], "cooldown_speed": [0.0, 20.0],
	"knockback": [0.0, 10.0],
	# Movement.
	"player_speed": [0.0, 5.0], "enemy_speed": [0.0, 5.0], "gravity": [0.05, 5.0],
	# The run.
	"spawn_rate": [0.0, 20.0], "gold": [0.0, 100.0], "difficulty_growth": [0.0, 20.0],
}
## The sources that outlive a run; the others are gone with it.
const LASTING: Array[String] = ["console", "mode"]

## Raised by every change: World sends the state and tells the bodies when it sees another number.
static var revision := 0
## Source -> {dial id: value}, besides what mods set as they load (Content.dial_base).
static var _turned: Dictionary = {}
## On a client: the server's Content.dial_base, which counts instead of its own. Null: its own.
static var _served_base: Variant = null
## Dial id -> the product, only of those that are not 1.
static var _values: Dictionary = {}


static func of(id: String) -> float:
	return _values.get(id, 1.0)


## Every dial there is: id -> [least, most].
static func limits() -> Dictionary:
	var out := GAME.duplicate()
	for def: DialDef in Content.dials.values():
		out[def.id] = [def.min_value, def.max_value]
	return out


## Turns a dial for one source; 1 takes that source's part back. False if there is no such dial or the value is no number.
static func set_value(id: String, value: float, source: String = "mod") -> bool:
	if not limits().has(id) or not is_finite(value):
		push_error("[dials] no dial '%s', or a bad value %s" % [id, value])
		return false
	var own: Dictionary = _turned.get(source, {})
	if float(own.get(id, 1.0)) == value:
		return true
	if value == 1.0:
		own.erase(id)
	else:
		own[id] = value
	if own.is_empty():
		_turned.erase(source)
	else:
		_turned[source] = own
	refresh()
	return true


## Everything a source sets, in place of what it set before.
static func set_all(values: Dictionary, source: String) -> void:
	# A client goes by the server's word once it has it.
	if _served_base != null or values == _turned.get(source, {}):
		return
	_turned.erase(source)
	for id: String in values:
		set_value(id, float(values[id]), source)
	refresh()


static func clear(source: String) -> void:
	if _turned.erase(source):
		refresh()


## Another run: what was turned during the last one is back.
static func new_run() -> void:
	for source: String in _turned.keys():
		if source not in LASTING:
			clear(source)


## The match is over for this process: only what its own mods set as they loaded is left.
static func restore() -> void:
	_turned = {}
	_served_base = null
	refresh()


static func state() -> Dictionary:
	return {"base": Content.dial_base, "turned": _turned}


## Client: the server's dials.
static func take_state(s: Dictionary) -> void:
	_served_base = s.base
	_turned = s.turned
	refresh()


## Works the products out anew.
static func refresh() -> void:
	var known := limits()
	var base: Dictionary = Content.dial_base if _served_base == null else _served_base
	_values = {}
	for own: Dictionary in base.values() + _turned.values():
		for id: String in own:
			_values[id] = of(id) * float(own[id])
	for id: String in _values.keys():
		# A server mod's own dial has no limits here: the server keeps to them, and its value is only read there.
		if known.has(id):
			_values[id] = clampf(_values[id], known[id][0], known[id][1])
	revision += 1
	MatchClock.set_speed(of("time"))
