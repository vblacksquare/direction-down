class_name ModInfo
extends RefCounted
## Parsed mod.json of one mod.

const SIDES := ["server", "client", "both"]

var id := ""
var name := ""
var version := "0.0.0"
var author := ""
## "server": only the server loads it; "client": only clients (graphics, UI), never checked by servers;
## "both": gameplay content, must match exactly between server and clients.
var side := "both"
var entry := "main.gd"
var languages: Array = []
## res:// folder of the mod, always res://mods/<id>.
var dir := ""
var builtin := false
## Path of the .pck it came from, empty for built-in mods.
var pack_path := ""
var enabled := true


static func from_file(path: String) -> ModInfo:
	return from_json(FileAccess.get_file_as_string(path), path)


## path is the mod.json location inside res://.
static func from_json(text: String, path: String) -> ModInfo:
	var data: Variant = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		push_error("[mods] invalid mod.json: %s" % path)
		return null
	var m := ModInfo.new()
	m.dir = path.get_base_dir()
	m.id = str(data.get("id", m.dir.get_file()))
	m.name = str(data.get("name", m.id))
	m.version = str(data.get("version", "0.0.0"))
	m.author = str(data.get("author", ""))
	m.side = str(data.get("side", "both"))
	if m.side not in SIDES:
		push_error("[mods] %s: unknown side '%s', using 'both'" % [m.id, m.side])
		m.side = "both"
	m.entry = str(data.get("entry", "main.gd"))
	m.languages = data.get("languages", [])
	if m.id != m.dir.get_file():
		push_error("[mods] %s: id must match its folder name '%s'" % [m.id, m.dir.get_file()])
		return null
	return m


func signature() -> String:
	return "%s@%s" % [id, version]
