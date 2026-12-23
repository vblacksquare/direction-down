class_name ModSynced
## The server's side of the synced states of mods (SyncedState) and the clients' copies of them. Once a physics tick the
## server sends what changed to everybody in the match, and all of it to who is new there: a player who joins, or
## everybody after a level change. Nothing runs before a mod asks for a state.

## The reserved mod id of the game's own messages (ModMessages).
const CHANNEL := "_synced"
## The most bytes of one value, and of one state in all (as Godot encodes them).
const MAX_VALUE := 8192
const MAX_STATE := 65536
const MAX_KEYS := 1024
const MAX_KEY := 128
## The most states of one mod.
const MAX_STATES := 32
## Room of one message for its changes: ModMessages.MAX_BYTES less what wraps them.
const CHUNK := ModMessages.MAX_BYTES - 1024

## "mod id/name" -> SyncedState
static var states: Dictionary = {}
## Server: "mod id/name" -> {[player, key]: true} changed since the last message.
static var _dirty: Dictionary = {}
## Server: peer -> the level it has all of the states for.
static var _served: Dictionary = {}
## The instance id of the match last seen, 0 for none.
static var _world := 0
static var _running := false
static var _warned: Dictionary = {}


static func clear() -> void:
	states.clear()
	_dirty.clear()
	_served.clear()
	_warned.clear()
	_whole.clear()
	_world = 0


## The state `name` of the mod, made on the first call; `defaults` fill the shared keys it lacks.
static func of(mod_id: String, name: String, defaults: Dictionary) -> SyncedState:
	var id := "%s/%s" % [mod_id, name]
	var state: SyncedState = states.get(id)
	if state == null:
		if states.keys().filter(func(k: String) -> bool: return k.begins_with(mod_id + "/")).size() >= MAX_STATES:
			Mods.report("%s: synced \"%s\": no more than %d states a mod" % [mod_id, name, MAX_STATES])
			return SyncedState.new(id)  # never sent
		state = SyncedState.new(id)
		states[id] = state
	for key: Variant in defaults:
		if not (state.tables.get(0, {}) as Dictionary).has(str(key)) and fits(state, str(key), defaults[key], 0):
			state._put(str(key), SyncedState._copy(defaults[key]), 0)
			dirty(state, str(key), 0)
	_start()
	return state


## A mod runs again (ModDev): its values stay, what its old script had connected does not.
static func disconnect_mod(mod_id: String) -> void:
	for id: String in states:
		if id.begins_with(mod_id + "/"):
			var state: SyncedState = states[id]
			for connection: Dictionary in state.changed.get_connections():
				state.changed.disconnect(connection.callable)


static func may_write(state: SyncedState) -> bool:
	if Mods.side != "client":
		return true
	_warn("write " + state.id, "[mods] synced %s: only the server writes it" % state.id)
	return false


static func fits(state: SyncedState, key: String, v: Variant, player: int) -> bool:
	var why := ""
	if key.length() > MAX_KEY:
		why = "the key is longer than %d" % MAX_KEY
	elif not _plain(v, 0):
		why = "objects and the like cannot be sent"
	elif var_to_bytes(v).size() > MAX_VALUE:
		why = "the value is more than %d bytes" % MAX_VALUE
	elif not (state.tables.get(player, {}) as Dictionary).has(key) and state._sizes.size() >= MAX_KEYS:
		why = "no more than %d keys" % MAX_KEYS
	elif state.size_with(key, v, player) > MAX_STATE:
		why = "all of it would be more than %d bytes" % MAX_STATE
	if why == "":
		return true
	_warn(state.id + why, "[mods] synced %s: \"%s\" is not set: %s" % [state.id, key.left(MAX_KEY), why])
	return false


static func dirty(state: SyncedState, key: String, player: int) -> void:
	if states.get(state.id) == state:
		(_dirty.get_or_add(state.id, {}) as Dictionary)[[player, key]] = true


static func _start() -> void:
	ModMessages.receive("client", CHANNEL, "data", _from_server)
	if _running:
		return
	_running = true
	(Engine.get_main_loop() as SceneTree).physics_frame.connect(_tick)
	# After the mods' own handlers, which may still read what the player had.
	Hooks.on("player.left", _on_left, 1000000)


static func _on_left(ctx: Dictionary) -> void:
	for state: SyncedState in states.values():
		state.clear(ctx.player.id)


static func _tick() -> void:
	var world := ModMessages.world
	var now := world.get_instance_id() if is_instance_valid(world) else 0
	if now != _world:
		# Left a match: a client keeps nothing of that server.
		if _world != 0 and Mods.side == "client":
			_forget_values()
		_world = now
		_served.clear()
	if now == 0 or not world.is_server:
		return
	flush(world.ready_peers.keys(), int(world.stages.info.get("n", 0)), func(peer: int, data: Dictionary) -> void:
		Net.send_to_mod(peer, CHANNEL, "data", data))


## Sends what is due to `peers`, those in the match, on the level number `level`: all of it to one who has not had it for
## that level, else the changes. `send`: func(peer, data).
static func flush(peers: Array, level: int, send: Callable) -> void:
	for peer: int in _served.keys():
		if peer not in peers:
			_served.erase(peer)
	var fresh := peers.filter(func(peer: int) -> bool: return _served.get(peer) != level)
	if not fresh.is_empty():
		var all: Array = []
		for id: String in states:
			var state: SyncedState = states[id]
			for player: int in state.tables:
				for key: String in state.tables[player]:
					all.append([id, player, key, state.tables[player][key]])
		for message: Dictionary in _messages(all, true):
			for peer: int in fresh:
				send.call(peer, message)
		for peer: int in fresh:
			_served[peer] = level
	if _dirty.is_empty():
		return
	var changes: Array = []
	for id: String in _dirty:
		var state: SyncedState = states.get(id)
		if state == null:
			continue
		for at: Array in _dirty[id]:
			var table: Dictionary = state.tables.get(at[0], {})
			changes.append([id, at[0], at[1], table[at[1]]] if table.has(at[1]) else [id, at[0], at[1]])
	_dirty.clear()
	var messages := _messages(changes, false)
	for peer: int in peers:
		if peer not in fresh:
			for message: Dictionary in messages:
				send.call(peer, message)


## `entries` ([state, player, key, value], without a value for a key that is gone) in messages that fit. `reset`: they
## are all there is; "more" says that the rest of it follows.
static func _messages(entries: Array, reset: bool) -> Array:
	var out: Array = []
	var part: Array = []
	var bytes := 0
	for entry: Array in entries:
		var size := var_to_bytes(entry).size()
		if not part.is_empty() and bytes + size > CHUNK:
			out.append({"reset": reset, "more": true, "set": part})
			part = []
			bytes = 0
		part.append(entry)
		bytes += size
	if not part.is_empty() or (reset and out.is_empty()):
		out.append({"reset": reset, "more": false, "set": part})
	return out


static func _from_server(ctx: Dictionary) -> void:
	if ctx.data is Dictionary and ctx.data.get("set") is Array:
		take(ctx.data)


## A full copy comes in several messages: it is put in place when all of it is here, so that nothing seems to vanish.
static var _whole: Array = []


## Client: applies a message of the server.
static func take(message: Dictionary) -> void:
	var entries: Array = message.set
	if message.get("reset", false):
		_whole.append_array(entries)
		if message.get("more", false):
			return
		entries = _whole.duplicate()
		_whole.clear()
	var told: Array = []  # [state, key, player], to be said once all of it is in
	var before := {}  # [state id, player, key] -> what it was, for a reset
	if message.get("reset", false):
		for id: String in states:
			var state: SyncedState = states[id]
			for player: int in state.tables.keys():
				for key: String in state.tables[player].keys():
					before[[id, player, key]] = state.tables[player][key]
					state._drop(key, player)
	for entry: Variant in entries:
		if not (entry is Array and entry.size() >= 3 and entry[0] is String and entry[1] is int and entry[2] is String):
			continue
		var state: SyncedState = states.get(entry[0])
		if state == null:
			state = SyncedState.new(entry[0])
			states[entry[0]] = state
		var at := [entry[0], entry[1], entry[2]]
		var table: Dictionary = state.tables.get(entry[1], {})
		var had: bool = before.has(at) or table.has(entry[2])
		var was: Variant = before[at] if before.has(at) else table.get(entry[2])
		before.erase(at)
		if entry.size() > 3:
			state._put(entry[2], entry[3], entry[1])
			if not had or typeof(was) != typeof(entry[3]) or was != entry[3]:
				told.append([state, entry[2], entry[1]])
		elif had:
			state._drop(entry[2], entry[1])
			told.append([state, entry[2], entry[1]])
	for at: Array in before:
		told.append([states[at[0]], at[2], at[1]])
	for t: Array in told:
		(t[0] as SyncedState).changed.emit(t[1], (t[0] as SyncedState).value(t[1], null, t[2]), t[2])


static func _forget_values() -> void:
	_whole.clear()
	take({"reset": true, "set": []})


## Whether a value can be sent: no objects and the like, not too deep.
static func plain(v: Variant) -> bool:
	return _plain(v, 0)


static func _plain(v: Variant, depth: int) -> bool:
	if depth > RunSave.MAX_DEPTH:
		return false
	match typeof(v):
		TYPE_OBJECT, TYPE_CALLABLE, TYPE_SIGNAL, TYPE_RID:
			return false
		TYPE_DICTIONARY:
			return v.keys().all(func(k: Variant) -> bool: return _plain(k, depth + 1) and _plain(v[k], depth + 1))
		TYPE_ARRAY:
			return v.all(func(e: Variant) -> bool: return _plain(e, depth + 1))
	return true


static func _warn(key: String, text: String) -> void:
	if not _warned.has(key) and _warned.size() < 64:
		_warned[key] = true
		push_warning(text)
