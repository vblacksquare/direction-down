class_name ServerBook
## The servers this computer remembers: those joined lately and the player's favourites with names of their own.
## Kept in user://servers.cfg. Test switch: --servers=PATH reads and writes another file; bots, --write-movie
## recordings and headless runs without it remember nothing.

const DEFAULT_PATH := "user://servers.cfg"
const MAX_RECENT := 8
const MAX_FAVOURITES := 32

## [{"address": "host:port", "name": String}], newest first.
static var recent: Array = []
static var favourites: Array = []
static var path := DEFAULT_PATH
static var read_only := false


static func load_file(p: String = "") -> void:
	read_only = p == "" and not Net.has_arg("servers") and (Net.has_arg("bot") or OS.has_feature("movie")
		or DisplayServer.get_name() == "headless")
	path = p if p != "" else Net.arg("servers", DEFAULT_PATH)
	recent = []
	favourites = []
	var cfg := ConfigFile.new()
	if read_only or cfg.load(path) != OK:
		return
	recent = _read(cfg.get_value("servers", "recent", []), MAX_RECENT)
	favourites = _read(cfg.get_value("servers", "favourites", []), MAX_FAVOURITES)


static func save() -> void:
	if read_only:
		return
	var cfg := ConfigFile.new()
	cfg.set_value("servers", "recent", recent)
	cfg.set_value("servers", "favourites", favourites)
	cfg.save(path)


## "host:port" of what somebody typed, "" if it is no address. Without a port: the usual one. Messengers and browsers
## make a link of an address, "https://10.0.0.5:27015/": what they add is dropped.
static func normalize(text: String) -> String:
	var at := RegEx.create_from_string("^[A-Za-z][A-Za-z0-9+.-]*://").sub(text.strip_edges(), "").get_slice("/", 0)
	var host := at.get_slice(":", 0)
	var port := Net.DEFAULT_PORT
	if ":" in at:
		var number := at.substr(host.length() + 1)
		if not number.is_valid_int():
			return ""
		port = int(number)
	if port < 1 or port > 65535 or host.length() > 253 or RegEx.create_from_string("^[A-Za-z0-9_.-]+$").search(host) == null:
		return ""
	return "%s:%d" % [host, port]


static func add_recent(address: String, server_name: String = "") -> void:
	var at := normalize(address)
	if at == "":
		return
	_drop(recent, at)
	recent.push_front({"address": at, "name": Chat.clean(server_name).left(Discovery.MAX_NAME)})
	recent = recent.slice(0, MAX_RECENT)
	save()


static func forget_recent(address: String) -> void:
	_drop(recent, normalize(address))
	save()


## Adds a favourite, or renames it. False if the address is none or the list is full.
static func add_favourite(address: String, server_name: String = "") -> bool:
	var at := normalize(address)
	if at == "" or (favourites.size() >= MAX_FAVOURITES and not is_favourite(at)):
		return false
	var entry := {"address": at, "name": Chat.clean(server_name).left(Discovery.MAX_NAME)}
	var i := _find(favourites, at)
	if i < 0:
		favourites.append(entry)
	else:
		favourites[i] = entry
	save()
	return true


static func remove_favourite(address: String) -> void:
	_drop(favourites, normalize(address))
	save()


static func is_favourite(address: String) -> bool:
	return _find(favourites, normalize(address)) >= 0


static func _find(list: Array, address: String) -> int:
	for i in list.size():
		if list[i].address == address:
			return i
	return -1


static func _drop(list: Array, address: String) -> void:
	var i := _find(list, address)
	if i >= 0:
		list.remove_at(i)


static func _read(value: Variant, most: int) -> Array:
	var out: Array = []
	if value is Array:
		for e: Variant in value:
			if out.size() < most and e is Dictionary and e.get("address") is String and normalize(e.address) != "":
				out.append({"address": normalize(e.address), "name": Chat.clean(str(e.get("name", ""))).left(Discovery.MAX_NAME)})
	return out
