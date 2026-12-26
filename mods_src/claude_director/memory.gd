extends RefCounted
## What is kept from match to match, on this computer (ModApi.server_data): how each player has fared, by name, what Claude
## wanted to remember, and the champions that were never beaten. Names are what strangers call themselves, and nothing proves
## that the same name is the same person.

const VERSION := 1
const MOST_PLAYERS := 60
const MOST_NOTES := 40
const MOST_DEATHS := 6
const MOST_GRUDGES := 5
const NOTE_LENGTH := 240
const NAME_LENGTH := 24

## func() -> Dictionary and func(data: Dictionary) -> bool.
var read := Callable()
var write := Callable()

var _data := {}
var _loaded := false


static func name_of(text: String) -> String:
	return Chat.clean(text).left(NAME_LENGTH)


func note(about: String, text: String) -> Dictionary:
	text = Chat.clean(text)
	if text == "" or text.length() > NOTE_LENGTH:
		return {"error": "text: 1 to %d characters" % NOTE_LENGTH}
	_load()
	_data.notes.append({"about": name_of(about), "text": text, "on": Time.get_date_string_from_system()})
	while _data.notes.size() > MOST_NOTES:
		_data.notes.pop_front()
	return {"remembered": true, "notes": _data.notes.size()} if write.call(_data) else {"error": "it could not be written down"}


## Everything about those in `names` and about nobody in particular; every note if `names` is empty.
func recall(names: Array) -> Dictionary:
	_load()
	var players := {}
	for name: String in names:
		if _data.players.has(name):
			players[name] = _data.players[name]
	var notes: Array = _data.notes.filter(func(n: Dictionary) -> bool:
		return names.is_empty() or n.about == "" or n.about in names)
	return {"players": players, "notes": notes, "champions_never_beaten": _data.grudges}


func clear() -> Dictionary:
	_data = _empty()
	return {"done": "everything is forgotten"} if write.call(_data) else {"error": "it could not be written down"}


func died(name: String, how: Dictionary) -> void:
	_load()
	var one := _player(name)
	one.deaths = int(one.deaths) + 1
	one.last_deaths.append(how)
	while one.last_deaths.size() > MOST_DEATHS:
		one.last_deaths.pop_front()
	write.call(_data)


## The run is over: [name, hero, {enemy id: damage}] of each, and [{"name", "kind", "grudge_against"}] of the champions left.
func over(won: bool, players: Array, champions: Array) -> void:
	if players.is_empty():
		return
	_load()
	for p: Array in players:
		var one := _player(p[0])
		one.matches = int(one.matches) + 1
		one.won = int(one.won) + int(won)
		one.hero = p[1]
		one.last_seen = Time.get_date_string_from_system()
		for id: String in p[2]:
			one.hurt_by[id] = int(one.hurt_by.get(id, 0)) + int(p[2][id])
	_data.grudges.append_array(champions)
	while _data.grudges.size() > MOST_GRUDGES:
		_data.grudges.pop_front()
	write.call(_data)


## A champion of an earlier match has been called again.
func settle(name: String) -> void:
	_load()
	_data.grudges = _data.grudges.filter(func(g: Dictionary) -> bool: return str(g.name).to_lower() != name.to_lower())
	write.call(_data)


func _player(name: String) -> Dictionary:
	name = name_of(name)
	var one: Dictionary = _data.players.get(name, {"matches": 0, "won": 0, "deaths": 0, "hero": "", "last_seen": "", "last_deaths": [], "hurt_by": {}})
	# The last to be written about goes last: the first is the one forgotten.
	_data.players.erase(name)
	_data.players[name] = one
	while _data.players.size() > MOST_PLAYERS:
		_data.players.erase(_data.players.keys()[0])
	return one


func _load() -> void:
	if _loaded:
		return
	_loaded = true
	_data = _empty()
	var kept: Dictionary = read.call()
	for key: String in _data:
		if typeof(kept.get(key)) == typeof(_data[key]) and key != "version":
			_data[key] = kept[key]


static func _empty() -> Dictionary:
	return {"version": VERSION, "players": {}, "notes": [], "grudges": []}
