class_name SyncedState
## A dictionary of a mod that the server writes and every client reads (ModApi.synced): shared, or one of each player
## (`player`: a peer id; 0 the shared one). Changes go to the clients together, once a tick (ModSynced); a player who
## joins and everybody after a level change get all of it.

## A value changed, on the server as it is set and on a client as it arrives; null: the key is gone.
signal changed(key: String, value: Variant, player: int)

## "mod id/name"
var id := ""
## Player -> key -> value; 0 the shared ones.
var tables: Dictionary = {}
## The bytes all of it takes as Godot encodes it, and each value's.
var _bytes := 0
var _sizes: Dictionary = {}


func _init(p_id: String = "") -> void:
	id = p_id


## A copy of the value under `key`, `fallback` if there is none.
func value(key: String, fallback: Variant = null, player: int = 0) -> Variant:
	var table: Dictionary = tables.get(player, {})
	return _copy(table[key]) if table.has(key) else fallback


## A copy of all of one table.
func values(player: int = 0) -> Dictionary:
	return (tables.get(player, {}) as Dictionary).duplicate(true)


## The players with something of their own.
func players() -> Array:
	return tables.keys().filter(func(p: int) -> bool: return p != 0)


## Server: false, and nothing changed, on a client or if the value is too big or not plain. The same value again costs
## nothing.
func set_value(key: String, v: Variant, player: int = 0) -> bool:
	if not ModSynced.may_write(self) or not ModSynced.fits(self, key, v, player):
		return false
	var table: Dictionary = tables.get(player, {})
	if table.has(key) and typeof(table[key]) == typeof(v) and table[key] == v:
		return true
	_put(key, _copy(v), player)
	ModSynced.dirty(self, key, player)
	changed.emit(key, value(key, null, player), player)
	return true


## Server: takes a key away.
func erase(key: String, player: int = 0) -> void:
	if ModSynced.may_write(self) and (tables.get(player, {}) as Dictionary).has(key):
		_drop(key, player)
		ModSynced.dirty(self, key, player)
		changed.emit(key, null, player)


## Server: takes away a player's table, or the shared one with 0.
func clear(player: int = 0) -> void:
	for key: String in (tables.get(player, {}) as Dictionary).keys():
		erase(key, player)


## The bytes a value would add to all of it.
func size_with(key: String, v: Variant, player: int) -> int:
	return _bytes - int(_sizes.get([player, key], 0)) + var_to_bytes(key).size() + var_to_bytes(v).size()


func _put(key: String, v: Variant, player: int) -> void:
	var size := var_to_bytes(key).size() + var_to_bytes(v).size()
	_bytes += size - int(_sizes.get([player, key], 0))
	_sizes[[player, key]] = size
	(tables.get_or_add(player, {}) as Dictionary)[key] = v


func _drop(key: String, player: int) -> void:
	_bytes -= int(_sizes.get([player, key], 0))
	_sizes.erase([player, key])
	var table: Dictionary = tables.get(player, {})
	table.erase(key)
	if table.is_empty():
		tables.erase(player)


static func _copy(v: Variant) -> Variant:
	if v is Dictionary or v is Array:
		return v.duplicate(true)
	return v
