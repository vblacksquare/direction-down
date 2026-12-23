class_name Discovery
## Finding servers without typing an address: a small question over UDP and the server's answer (Announcer,
## ServerFinder). A server listens on the first free port of a short range of its own; a client asks the whole
## range, by broadcast in the local network and by name the servers the player saved.
##
## Nothing here is trusted: a question is exactly QUERY_SIZE bytes and no answer is longer, so an answer can't be
## used to flood somebody else; an answer must carry the question's number back, and each of its fields is checked
## and cut to size.

const FIRST_PORT := 26990
const PORTS := 10
const QUERY_SIZE := 1200
const REPLY_MAX := 1200
const QUERY_MAGIC := "DDQ1"
const REPLY_MAGIC := "DDR1"
const MAX_NAME := 32
const MAX_MODS := 32
const MAX_MOD := 64


static func ports() -> Array:
	return range(FIRST_PORT, FIRST_PORT + PORTS)


static func query(nonce: int) -> PackedByteArray:
	var out := QUERY_MAGIC.to_ascii_buffer()
	out.resize(QUERY_SIZE)
	out.encode_u32(4, nonce)
	return out


## The number of a question, -1 if this is not one.
static func read_query(bytes: PackedByteArray) -> int:
	if bytes.size() != QUERY_SIZE or bytes.slice(0, 4) != QUERY_MAGIC.to_ascii_buffer():
		return -1
	return bytes.decode_u32(4)


## The answer. Mods that don't fit are only counted ("more").
static func reply(nonce: int, info: Dictionary) -> PackedByteArray:
	var body := info.duplicate()
	body["nonce"] = nonce
	var mods: Array = (info.get("mods", []) as Array).duplicate()
	var more := maxi(mods.size() - MAX_MODS, 0)
	mods = mods.slice(0, MAX_MODS)
	while true:
		body["mods"] = mods
		body["more"] = more
		var out := REPLY_MAGIC.to_ascii_buffer()
		out.append_array(JSON.stringify(body).to_utf8_buffer())
		if out.size() <= REPLY_MAX:
			return out
		if mods.is_empty():
			break
		mods.pop_back()
		more += 1
	return PackedByteArray()


## What an answer to question `nonce` says, every field checked; {} if it is not one.
static func read_reply(bytes: PackedByteArray, nonce: int) -> Dictionary:
	if bytes.size() > REPLY_MAX or bytes.size() < 6 or bytes.slice(0, 4) != REPLY_MAGIC.to_ascii_buffer():
		return {}
	var json := JSON.new()
	if json.parse(bytes.slice(4).get_string_from_utf8()) != OK or not json.data is Dictionary:
		return {}
	var data: Dictionary = json.data
	if _number(data, "nonce", -1, 0xffffffff) != nonce:
		return {}
	var port := _number(data, "port", 0, 65535)
	if port <= 0:
		return {}
	var mods: Array = []
	if data.get("mods") is Array:
		for m: Variant in (data.mods as Array).slice(0, MAX_MODS):
			if m is String:
				mods.append(_word(m, MAX_MOD))
	return {"id": _word(data.get("id"), MAX_NAME), "port": port, "name": _word(data.get("name"), MAX_NAME),
		"host": _word(data.get("host"), MAX_NAME), "players": _number(data, "players", 0, MatchSettings.MAX_PLAYERS),
		"max": _number(data, "max", 0, MatchSettings.MAX_PLAYERS), "mode": _word(data.get("mode"), MAX_NAME),
		"stage": _number(data, "stage", 0, 999), "difficulty": clampf(float(data.difficulty), 0.0, 999999.0)
			if (data.get("difficulty") is int or data.get("difficulty") is float) and is_finite(float(data.difficulty)) else 0.0,
		"lobby": data.get("lobby") is bool and data.lobby, "version": _word(data.get("version"), MAX_NAME),
		"protocol": _number(data, "protocol", 0, 0xffffffff), "mods": mods, "more": _number(data, "more", 0, 999)}


static func _word(value: Variant, length: int) -> String:
	return Chat.clean(value).left(length) if value is String else ""


static func _number(data: Dictionary, key: String, least: int, most: int) -> int:
	var v: Variant = data.get(key)
	if not (v is int or v is float) or not is_finite(float(v)):
		return least
	return int(clampf(float(v), least, most))
