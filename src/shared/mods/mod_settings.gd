class_name ModSettings
## The settings of mods (ModApi.setting): what there is, what this player chose (saved in Settings.mods) and, for the
## ones that are the server's, what counts in the match. A client sends its server settings when it joins and when it
## changes one; the server takes them from the host only (and from anybody on a --cheats server), and tells everybody.
## A dedicated server takes them from "mod_settings" of its config file ({"mod": {"id": value}}) and from
## --mod-setting=mod.id=value,mod.id=value.

## The reserved mod id of the game's own messages (ModMessages).
const CHANNEL := "_settings"
const MOST_SENT := 256

## "mod.id" -> ModSettingDef, in the order they were declared.
static var defs: Dictionary = {}
## Server settings as the match has them, "mod.id" -> value. Empty until a server said.
static var match_values: Dictionary = {}
## Client: the server's word on whether this player is its host.
static var hosting := false
## Goes up whenever a value that counts changes.
static var revision := 0


static func clear() -> void:
	defs.clear()
	match_values.clear()
	hosting = false


static func forget(mod_id: String) -> void:
	for key: String in defs.keys():
		if (defs[key] as ModSettingDef).mod_id == mod_id:
			defs.erase(key)


static func add(def: ModSettingDef) -> void:
	defs[def.key()] = def


## The mod's settings, in the order declared.
static func of_mod(mod_id: String) -> Array[ModSettingDef]:
	var out: Array[ModSettingDef] = []
	for def: ModSettingDef in defs.values():
		if def.mod_id == mod_id:
			out.append(def)
	return out


## What counts now: the match's for a server setting, else this player's own.
static func value(key: String) -> Variant:
	var def: ModSettingDef = defs.get(key)
	if def == null:
		return null
	if def.type == "key":
		return def.action()
	if def.server and match_values.has(key):
		return match_values[key]
	return own(key)


## What this player chose, or the default.
static func own(key: String) -> Variant:
	var def: ModSettingDef = defs[key]
	return def.clean(Settings.mods[key]) if Settings.mods.has(key) else def.default


## The player set it on this computer: saved by whoever calls Settings.save, told to the server if it is its own.
static func set_value(key: String, v: Variant) -> void:
	var def: ModSettingDef = defs.get(key)
	if def == null or def.type == "key":
		return
	var before: Variant = value(key)
	Settings.mods[key] = def.clean(v)
	if def.server and connected():
		send()
	elif value(key) != before:
		_tell(def, value(key))


## A mod sets one of its settings (ModApi.set_setting): on a server a server setting's value that counts, told to
## everybody; on a client as if the player had set it. False: no such setting, or it is the server's to say.
static func set_by_mod(key: String, v: Variant, on_server: bool) -> bool:
	var def: ModSettingDef = defs.get(key)
	if def == null or def.type == "key":
		push_warning("[mods] set_setting: no setting %s%s" % [key, ModCheck.hint(key, defs.keys())])
		return false
	if on_server and def.server:
		if _apply(key, v):
			var values := {key: value(key)}
			for peer: int in Net.accepted_peers:
				Net.send_to_mod(peer, CHANNEL, "values", {"values": values})
		return true
	if not may_change(def):
		return false
	set_value(key, v)
	return true


static func connected() -> bool:
	return ModMessages.client_connected()


## Whether this computer may change a server setting now: it is on no server, or hosts it.
static func may_change(def: ModSettingDef) -> bool:
	return not def.server or not connected() or hosting


## Called once the mods are loaded, on either side.
static func start(args: Dictionary, config_path: String) -> void:
	ModMessages.receive("server", CHANNEL, "set", _from_client)
	ModMessages.receive("client", CHANNEL, "values", _from_server)
	if args.has("server"):
		_load_server(args, config_path)


## Client: this player's server settings, to the server; it answers with what counts. Sent on joining and on a change.
static func send() -> void:
	var out: Dictionary = {}
	for key: String in defs:
		var def: ModSettingDef = defs[key]
		if def.server and def.type != "key":
			out[key] = own(key)
	if not out.is_empty():
		Net.send_to_mod(1, CHANNEL, "set", out)


static func _load_server(args: Dictionary, config_path: String) -> void:
	if FileAccess.file_exists(config_path):
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(config_path))
		if data is Dictionary and data.get("mod_settings") is Dictionary:
			for mod_id: String in data.mod_settings:
				if data.mod_settings[mod_id] is Dictionary:
					for id: String in data.mod_settings[mod_id]:
						_apply("%s.%s" % [mod_id, id], data.mod_settings[mod_id][id], true)
	for part: String in str(args.get("mod-setting", "")).split(",", false):
		var key := part.get_slice("=", 0)
		var text := part.substr(key.length() + 1)
		var def: ModSettingDef = defs.get(key)
		if def == null:
			printerr("[mods] --mod-setting: no setting %s%s" % [key, ModCheck.hint(key, defs.keys())])
		else:
			_apply(key, text if def.type == "choice" else str_to_var(text), true)


## Server: takes a value into the match. False if it is no server setting or nothing changed.
static func _apply(key: String, v: Variant, warn: bool = false) -> bool:
	var def: ModSettingDef = defs.get(key)
	if def == null or not def.server or def.type == "key":
		if warn:
			printerr("[mods] no server setting %s%s" % [key, ModCheck.hint(key, defs.keys())])
		return false
	var clean: Variant = def.clean(v)
	if match_values.get(key, def.default) == clean:
		match_values[key] = clean
		return false
	match_values[key] = clean
	_tell(def, clean)
	return true


static func _from_client(ctx: Dictionary) -> void:
	var data: Variant = ctx.data
	if not data is Dictionary or (data as Dictionary).size() > MOST_SENT:
		return
	var peer: int = ctx.player.id
	var world: World = ctx.world
	var host: bool = world != null and world.lobby != null and bool(world.lobby.members.get(peer, {}).get("host", false))
	var changed := false
	if host or Net.has_arg("cheats"):
		for key: Variant in data:
			changed = _apply(str(key), data[key]) or changed
	var all: Dictionary = {}
	for key: String in defs:
		if (defs[key] as ModSettingDef).server and (defs[key] as ModSettingDef).type != "key":
			all[key] = value(key)
	Net.send_to_mod(peer, CHANNEL, "values", {"values": all, "host": host})
	if changed:
		for other: int in Net.accepted_peers:
			if other != peer:
				Net.send_to_mod(other, CHANNEL, "values", {"values": all})


static func _from_server(ctx: Dictionary) -> void:
	if not ctx.data is Dictionary or not ctx.data.get("values") is Dictionary:
		return
	if ctx.data.has("host"):
		hosting = bool(ctx.data.host)
	var values: Dictionary = ctx.data.values
	for key: Variant in values:
		var def: ModSettingDef = defs.get(str(key))
		if def and def.server:
			var clean: Variant = def.clean(values[key])
			if match_values.get(str(key), null) != clean:
				match_values[str(key)] = clean
				_tell(def, clean)


static func _tell(def: ModSettingDef, v: Variant) -> void:
	revision += 1
	if def.changed.is_valid():
		def.changed.call(v)
