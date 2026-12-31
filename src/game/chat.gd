class_name Chat
extends Node
## Talking without voice: typed lines, quick phrases and the server's notices (joined, left, died, was revived,
## took a card of a rarity worth telling), in the lobby and in the run.
##
## It sits at /root/Main/Chat on the server and on clients, from the lobby into the run and back, and carries its
## own RPCs. The server strips what a client sends of control and formatting characters, limits its length and how
## often it comes, and hands it to everyone. Notices and phrases travel as translation keys and ids, so each reads
## them in their own language. Muting is this computer's business: the server knows nothing of it.

## Characters of one typed line.
const MAX_TEXT := 200
## More than this is not even looked at.
const MAX_RAW := 2000
## Times the tags are taken out of one text.
const TAG_PASSES := 4
## Lines a client keeps to scroll back through.
const MAX_LINES := 100
## Values one notice can carry.
const MAX_VALUES := 8
const MUTES_PATH := "user://chat.cfg"
## Tags of Godot's rich text, which have no business in a line from somebody else.
const TAGS := "b|i|u|s|code|char|p|br|hr|center|left|right|fill|indent|url|hint|img|font|font_size|dropcap|color|bgcolor|fgcolor|" \
	+ "outline_size|outline_color|table|cell|ul|ol|li|lb|rb|pulse|wave|tornado|shake|fade|rainbow|lang|opentype_features"

## A line arrived (client), see `lines`.
signal added(line: Dictionary)
## Client: who is here or who is muted changed.
signal people_changed

## Server: the match.
var world: World
## Client: {"kind": "say" | "phrase" | "note" | "system" | "error", "peer", "name", "text", "key", "values", "at"}, oldest first.
var lines: Array[Dictionary] = []
## Client: the players who are here, by name.
var people: PackedStringArray = []
## Client: name -> true for those this computer does not listen to.
var muted: Dictionary = {}
var mutes_path := MUTES_PATH
## Server: the peers whose chat has said it is there (_c_who); lines go to no others.
var _ears: Dictionary = {}
var _limit := RateLimit.new(5.0, 0.8, 0.3)
var _warn_limit := RateLimit.new(1.0, 0.5)
var _vote_limit := RateLimit.new(3.0, 0.2)

static var _tag_re: RegEx


func _init() -> void:
	name = "Chat"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


## Takes from a text what could break the lines of others or dress them up: control and invisible characters,
## tags of rich text and runs of spaces.
static func clean(text: String) -> String:
	var out := ""
	for i in mini(text.length(), MAX_RAW):
		var c := text.unicode_at(i)
		if c == 0x09 or c == 0x0a or c == 0x0d or c == 0x2028 or c == 0x2029 or c == 0xa0:
			out += " "
		elif c < 0x20 or (c >= 0x7f and c < 0xa0) or c == 0xad or c == 0x061c or c == 0x180e or c == 0xfeff \
				or (c >= 0x200b and c <= 0x200f) or (c >= 0x202a and c <= 0x202e) or (c >= 0x2060 and c <= 0x2069) \
				or (c >= 0xd800 and c <= 0xdfff) or (c >= 0xfff9 and c <= 0xfffb) or (c >= 0xe0000 and c <= 0xe007f):
			continue
		else:
			out += String.chr(c)
	if _tag_re == null:
		_tag_re = RegEx.create_from_string("(?i)\\[/?(%s)([= ][^\\[\\]]*)?\\]" % TAGS)
	# Again while a tag is left: what is around one can make another. A text built to take pass after pass loses its
	# brackets instead: cleaning has to stay cheap.
	for i in TAG_PASSES:
		var next := _tag_re.sub(out, "", true)
		if next == out:
			break
		out = next
	if _tag_re.search(out):
		out = out.replace("[", "").replace("]", "")
	while out.contains("  "):
		out = out.replace("  ", " ")
	return out.strip_edges().left(MAX_TEXT).strip_edges()


## The words of a line, in this computer's language.
static func text_of(line: Dictionary) -> String:
	match line.kind:
		"phrase":
			var def: PhraseDef = Content.phrases.get(line.key)
			return String(TranslationServer.translate(def.text_key)) if def else ""
		"system":
			return format(line.key, line.values)
		_:
			return line.text


## A notice: the key's "%s" filled with the values; a value {"tr": key} is translated here.
static func format(key: String, values: Array) -> String:
	var text := String(TranslationServer.translate(key))
	var words: Array = values.map(func(v: Variant) -> String:
		return String(TranslationServer.translate(str(v.tr))) if v is Dictionary and v.has("tr") else str(v))
	if text.count("%s") != words.size():
		return " ".join([text] + words)
	return text % words if not words.is_empty() else text


# === Server ==================================================================

## Listens to the match for what is worth telling.
func setup_server(p_world: World) -> void:
	world = p_world
	Net.peer_accepted.connect(_on_joined)
	Net.peer_left.connect(_on_left)
	Hooks.on("player.died", _on_died, 1000)
	Hooks.on("player.revived", _on_revived, 1000)
	Hooks.on("item.picked", _on_item, 1000)
	Hooks.on("boss.killed", _on_boss, 1000)
	Hooks.on("camp.cleared", _on_camp, 1000)
	Hooks.on("planet.cleared", _on_planet, 1000)
	Hooks.on("evacuation.vote", _on_vote, 1000)
	Hooks.on("evacuation.hold", _on_hold, 1000)


## A player says something, with `team_only` to their own team alone. False if it goes nowhere.
func say(peer: int, text: String, team_only: bool = false) -> bool:
	# Counted before the text is looked at: whoever floods must not buy the cleaning.
	return _may_talk(peer) and _say(peer, clean(text), "", team_only)


## A player says a quick phrase.
func say_phrase(peer: int, id: String, team_only: bool = false) -> bool:
	return Content.phrases.has(id) and _may_talk(peer) and _say(peer, "", id, team_only)


## The team a player talks in: the one in the match, in the lobby the one they are dealt.
func _team_of(peer: int) -> String:
	if world == null:
		return ""
	var team := world.teams.team_of(peer)
	if team == "" and world.lobby and world.lobby.open:
		team = str(world.lobby.members.get(peer, {}).get("team", ""))
	return team


## A notice to everyone: a translation key and what goes into its "%s", strings or {"tr": key}.
func system(key: String, values: Array = [], but: int = 0) -> void:
	for peer: int in _listeners():
		if peer != but:
			tell(peer, key, values)


## A notice to one player.
func tell(peer: int, key: String, values: Array = []) -> void:
	if _ears.has(peer) and _reachable(peer):
		_s_system.rpc_id(peer, key, values.slice(0, MAX_VALUES))


## Whether this peer is one of the players and has not said too much; counts it.
func _may_talk(peer: int) -> bool:
	if not Net.accepted_peers.has(peer):
		return false
	if _limit.allow(peer):
		return true
	if _warn_limit.allow(peer):
		tell(peer, "CHAT_SLOW")
	return false


func _say(peer: int, text: String, phrase: String, team_only: bool) -> bool:
	if text == "" and phrase == "":
		return false
	var team := _team_of(peer) if team_only else ""
	var ctx := {"world": world, "peer": peer, "name": clean(Net.accepted_peers[peer]), "text": text, "phrase": phrase,
		"team": team, "cancel": false}
	Hooks.emit("chat.message", ctx)
	if ctx.cancel:
		return false
	text = clean(str(ctx.text))
	if text == "" and phrase == "":
		return false
	print("[chat] %s: %s" % [ctx.name, text if phrase == "" else "(%s)" % phrase])
	for other: int in _listeners():
		if _reachable(other) and (team == "" or _team_of(other) == team):
			_s_line.rpc_id(other, peer, ctx.name, text, phrase, team)
	return true


func _listeners() -> Array:
	return _ears.keys()


## False for a peer ENet has already dropped but Godot has not reported yet.
func _reachable(peer: int) -> bool:
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if enet == null or peer not in multiplayer.get_peers():
		return false
	return enet.get_peer(peer).get_state() == ENetPacketPeer.STATE_CONNECTED


func _send_people() -> void:
	var names := PackedStringArray(Net.accepted_peers.values())
	for peer: int in _listeners():
		if _reachable(peer):
			_s_people.rpc_id(peer, names)


func _on_joined(peer: int, player_name: String) -> void:
	_send_people()
	system("CHAT_JOINED", [clean(player_name)], peer)


func _on_left(peer: int, player_name: String) -> void:
	_ears.erase(peer)
	_limit.forget(peer)
	_warn_limit.forget(peer)
	_vote_limit.forget(peer)
	_send_people()
	system("CHAT_LEFT" if Net.left_on_purpose else "CHAT_LOST", [clean(player_name)])


func _name_of(ref: Dictionary) -> String:
	var p: Player = world.players.get(ref.get("id")) if ref.get("kind") == "player" else null
	return clean(p.player_name) if p else ""


func _on_died(ctx: Dictionary) -> void:
	if ctx.world != world:
		return
	# A player brought down by another is told with both names.
	var by := _name_of(world.enemies.sides.credit(ctx.attacker))
	if by != "" and by != _name_of(ctx.player):
		system("CHAT_KILLED_BY", [by, _name_of(ctx.player)])
	else:
		system("CHAT_DIED", [_name_of(ctx.player)])


func _on_revived(ctx: Dictionary) -> void:
	if ctx.world != world:
		return
	var by := _name_of(ctx.get("by", {}))
	if by != "":
		system("CHAT_REVIVED_BY", [by, _name_of(ctx.player)])
	else:
		system("CHAT_REVIVED", [_name_of(ctx.player)])


func _on_item(ctx: Dictionary) -> void:
	if ctx.world != world:
		return
	var def: ItemDef = Content.items.get(ctx.item)
	if def == null or def.hidden:
		return
	var rarity: RarityDef = Content.rarities.get(def.rarity)
	if rarity and rarity.announce:
		system("CHAT_TOOK", [_name_of(ctx.player), {"tr": rarity.name_key}, {"tr": def.name_key}])


func _on_boss(ctx: Dictionary) -> void:
	if ctx.world != world:
		return
	var def: EnemyDef = Content.enemies.get(ctx.def_id)
	if def and not def.is_mini():
		system("CHAT_BOSS_DOWN", [{"tr": def.name_key}])


func _on_camp(ctx: Dictionary) -> void:
	if ctx.world != world:
		return
	var def: CampDef = Content.camps.get(ctx.camp)
	if def:
		system("CHAT_CAMP_CLEARED", [{"tr": def.name_key}])


func _on_planet(ctx: Dictionary) -> void:
	if ctx.world == world:
		system("CHAT_PLANET_CLEARED", [world.journey.cleared])


func _on_hold(ctx: Dictionary) -> void:
	if ctx.world == world:
		system("CHAT_HOLD_TAKEN" if ctx.holding else "CHAT_HOLD_LEFT", [_name_of(ctx.player)])


## A vote is a key held down by one player: it is told a few times, then not.
func _on_vote(ctx: Dictionary) -> void:
	if ctx.world == world and _vote_limit.allow(ctx.player.id):
		system("CHAT_VOTE_HOME" if ctx.home else "CHAT_VOTE_ON", [_name_of(ctx.player)])


@rpc("any_peer", "reliable")
func _c_say(text: String, team_only: bool) -> void:
	if multiplayer.is_server():
		say(multiplayer.get_remote_sender_id(), text, team_only)


@rpc("any_peer", "reliable")
func _c_phrase(id: String, team_only: bool) -> void:
	if multiplayer.is_server():
		say_phrase(multiplayer.get_remote_sender_id(), id, team_only)


@rpc("any_peer", "reliable")
func _c_who() -> void:
	if multiplayer.is_server():
		var peer := multiplayer.get_remote_sender_id()
		if Net.accepted_peers.has(peer) and not _ears.has(peer) and _reachable(peer):
			_ears[peer] = true
			_s_people.rpc_id(peer, PackedStringArray(Net.accepted_peers.values()))


# === Client ==================================================================

## Reads whom this computer muted before, and asks who is here.
func setup_client(p_mutes_path: String = "") -> void:
	if p_mutes_path != "":
		mutes_path = p_mutes_path
	var cfg := ConfigFile.new()
	if cfg.load(mutes_path) == OK:
		for who: Variant in cfg.get_value("chat", "muted", []):
			muted[str(who)] = true
	if _online():
		_c_who.rpc_id(1)


## Sends a typed line, with `team_only` to the team alone. False if there is nothing in it.
func send(text: String, team_only: bool = false) -> bool:
	text = clean(text)
	if text == "" or not _online():
		return false
	_c_say.rpc_id(1, text, team_only)
	return true


func send_phrase(id: String, team_only: bool = false) -> void:
	if _online() and Content.phrases.has(id):
		_c_phrase.rpc_id(1, id, team_only)


## A line of this computer's own, seen by nobody else: an answer of a command.
func note(text: String, failed: bool = false) -> void:
	_add({"kind": "error" if failed else "note", "text": text})


func is_muted(player_name: String) -> bool:
	return muted.has(clean(player_name))


func mute(player_name: String, on: bool) -> void:
	var who := clean(player_name)
	if on:
		muted[who] = true
	else:
		muted.erase(who)
	var cfg := ConfigFile.new()
	cfg.set_value("chat", "muted", muted.keys())
	cfg.save(mutes_path)
	people_changed.emit()


func _online() -> bool:
	var peer := multiplayer.multiplayer_peer
	return peer is ENetMultiplayerPeer and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func _add(line: Dictionary) -> void:
	for key: String in ["peer", "name", "text", "key", "values", "team"]:
		if not line.has(key):
			line[key] = 0 if key == "peer" else [] if key == "values" else ""
	line["at"] = Time.get_ticks_msec()
	if Hooks.has_handlers("chat.line"):
		var ctx := {"line": line, "cancel": false}
		if Hooks.emit("chat.line", ctx).cancel:
			return
	lines.append(line)
	while lines.size() > MAX_LINES:
		lines.pop_front()
	added.emit(line)


@rpc("authority", "reliable")
func _s_line(peer: int, who: String, text: String, phrase: String, team: String) -> void:
	# Cleaned again: a server is somebody else too.
	who = clean(who)
	if muted.has(who):
		return
	var def: PhraseDef = Content.phrases.get(phrase)
	if phrase != "" and def == null:
		return
	if def:
		_add({"kind": "phrase", "peer": peer, "name": who, "key": phrase, "team": team})
		Sfx.play(def.sound if def.sound != "" else "chat_line")
	else:
		_add({"kind": "say", "peer": peer, "name": who, "text": clean(text), "team": team})
		Sfx.play("chat_line")


@rpc("authority", "reliable")
func _s_system(key: String, values: Array) -> void:
	_add({"kind": "system", "key": key, "values": values.slice(0, MAX_VALUES).map(func(v: Variant) -> Variant:
		return {"tr": str(v.get("tr", ""))} if v is Dictionary else clean(str(v)))})


@rpc("authority", "reliable")
func _s_people(names: PackedStringArray) -> void:
	people = names
	people_changed.emit()
