class_name Commands
## The console's language: finds commands, takes a line apart, checks the arguments and completes them. The same on the
## server and on the clients.
##
## Kinds of arguments (CommandDef.args) and what the command gets:
## - "word", "text" (the rest of the line as it is written): String
## - "int", "float": a number
## - "amount": String, a number, "+N", "-N" or "full" (see amount())
## - "toggle": bool, or null when left out: the other way round
## - "player": Array[Player]: "me", "all", or a name or its beginning
## - "target": Array of body references: as "player", or "enemies" (all of them), "aim" (the enemy aimed at)
## - "a|b|c": one of these words
## - the ids of ids(): "item", "enemy", "elite"...: String

const ON: Array[String] = ["on", "1", "true", "yes"]
const OFF: Array[String] = ["off", "0", "false", "no"]
## What leaves out an optional argument that has others behind it.
const SKIP := "-"
const AIM_RANGE := 200.0
## Most names in an answer about a wrong one.
const MAX_HINTS := 8

static var _builtin: Dictionary = {}


## Every command: id -> CommandDef. A mod's replaces the game's of the same id.
static func all() -> Dictionary:
	if _builtin.is_empty():
		for def: CommandDef in ConsoleServerCommands.list() + ConsoleClientCommands.list():
			_builtin[def.id] = def
	return _builtin.merged(Content.commands, true)


static func find(id: String) -> CommandDef:
	return all().get(id.to_lower())


## What a command answers when it refuses: `key` is a translation key, `values` go into it.
static func error(key: String, values: Array = []) -> Dictionary:
	return {"error": [key] + values}


## An answer as text in the player's language. A list of answers is a line each; a value {"tr": key} is translated
## here, where the answer is read, not on the server that gave it.
static func text_of(reply: Variant) -> String:
	if not reply is Array or reply.is_empty():
		return "" if reply == null else str(reply)
	if reply[0] is Array:
		return "\n".join(reply.map(text_of))
	var text := String(TranslationServer.translate(str(reply[0])))
	var values: Array = reply.slice(1).map(func(v: Variant) -> Variant:
		if v is Dictionary and v.has("tr"):
			return String(TranslationServer.translate(str(v.tr)))
		return String(TranslationServer.translate("CONSOLE_ON" if v else "CONSOLE_OFF")) if v is bool else v)
	return text % values if text.count("%s") == values.size() and not values.is_empty() else text


## The commands of a line, which ";" separates outside of quotes.
static func split(line: String) -> PackedStringArray:
	var out := PackedStringArray()
	var from := 0
	var quoted := false
	for i in line.length():
		if line[i] == "\"":
			quoted = not quoted
		elif line[i] == ";" and not quoted:
			out.append(line.substr(from, i - from).strip_edges())
			from = i + 1
	out.append(line.substr(from).strip_edges())
	var filled := PackedStringArray()
	for part in out:
		if part != "":
			filled.append(part)
	return filled


## The words of one command: [[word, where it starts]]. Quotes hold a word with spaces together.
static func words(line: String) -> Array:
	var out: Array = []
	var word := ""
	var start := -1
	var quoted := false
	for i in line.length():
		var c := line[i]
		if c == " " and not quoted:
			if start >= 0:
				out.append([word, start])
			word = ""
			start = -1
			continue
		if start < 0:
			start = i
		if c == "\"":
			quoted = not quoted
		else:
			word += c
	if start >= 0:
		out.append([word, start])
	return out


## The arguments of a command as its `run` gets them: {"args"}, or an error(). `me`: the player who gave it, or null.
static func parse(def: CommandDef, line: String, world: World, me: Player) -> Dictionary:
	var given := words(line)
	var out := {}
	var at := 1
	for a in def.arguments():
		var text := ""
		var has: bool = at < given.size()
		if has:
			text = line.substr(given[at][1]) if a.kind == "text" else given[at][0]
			at = given.size() if a.kind == "text" else at + 1
		if not has or (a.optional and text == SKIP):
			if a.default == null:
				if not a.optional:
					return error("CONSOLE_USAGE", [def.usage()])
				out[a.name] = null
				continue
			text = a.default
		var value: Variant = _value(a.kind, text, world, me)
		if value is Dictionary:
			return value
		out[a.name] = value
	if at < given.size():
		return error("CONSOLE_USAGE", [def.usage()])
	return {"args": out}


## The value of one argument, or an error().
static func _value(kind: String, text: String, world: World, me: Player) -> Variant:
	match kind:
		"word", "text":
			return text
		"int":
			return int(text) if text.is_valid_int() else error("CONSOLE_NOT_NUMBER", [text])
		"float":
			return float(text) if _number(text) else error("CONSOLE_NOT_NUMBER", [text])
		"amount":
			return text if text == "full" or _number(text) else error("CONSOLE_NOT_NUMBER", [text])
		"toggle":
			if text.to_lower() in ON + OFF:
				return text.to_lower() in ON
			return error("CONSOLE_NO_SUCH", ["on|off", text, "on, off"])
		"player":
			return _players(text, world, me)
		"target":
			return _targets(text, world, me)
	var names := options(kind, world)
	return _pick(kind, text, names)  # gdlint: ignore=max-returns


static func _number(text: String) -> bool:
	return text.is_valid_float() and is_finite(float(text))


## The one of `names` meant by `text`: itself, or the only one that begins with it or contains it.
static func _pick(kind: String, text: String, names: Array[String]) -> Variant:
	if text in names:
		return text
	for n in names:
		if n.to_lower() == text.to_lower():
			return n
	var close := matching(names, text)
	var beginning := close.filter(func(n: String) -> bool: return n.to_lower().begins_with(text.to_lower()))
	for list: Array in [close, beginning]:
		if list.size() == 1 and text != "":
			return list[0]
	if close.is_empty():
		close.assign(names.filter(func(n: String) -> bool: return n.similarity(text) >= 0.4))
	if close.is_empty():
		close = names
	return error("CONSOLE_NO_SUCH", [kind, text, ", ".join(close.slice(0, MAX_HINTS)) + (", …" if close.size() > MAX_HINTS else "")])


static func _players(text: String, world: World, me: Player) -> Variant:
	var out: Array[Player] = []
	if text == "all":
		out.assign(world.players.values())
		return out
	if text == "me":
		if me == null:
			return error("CONSOLE_NO_PLAYER")
		out.append(me)
		return out
	var name: Variant = _pick("player", text, options("player", world))
	if name is Dictionary:
		return name
	for p: Player in world.players.values():
		if p.player_name == name:
			out.append(p)
	return out


static func _targets(text: String, world: World, me: Player) -> Variant:
	var out: Array[Dictionary] = []
	if text == "enemies":
		for i in world.enemies.size:
			if world.enemies.alive[i] == 1:
				out.append({"kind": "enemy", "id": i})
		return out
	if text == "aim":
		if me == null:
			return error("CONSOLE_NO_PLAYER")
		var aim := world.ref_aim({"kind": "player", "id": me.peer_id})
		var hit := world.aim_ray(aim.origin, aim.dir, AIM_RANGE)
		if hit.enemy < 0:
			return error("CONSOLE_NO_AIM")
		out.append({"kind": "enemy", "id": hit.enemy})
		return out
	var players: Variant = _players(text, world, me)
	if players is Dictionary:
		return players
	for p: Player in players:
		out.append({"kind": "player", "id": p.peer_id})
	return out


## `text` applied to a number that is `now` and at most `top`: "50" sets it, "+50" and "-50" change it, "full" fills it.
static func amount(text: String, now: float, top: float = INF) -> float:
	if text == "full":
		return top if top < INF else now
	return now + float(text) if text[0] in "+-" else float(text)


## The kinds that name something registered -> its ids.
static func ids() -> Dictionary:
	return {"item": Content.items, "enemy": Content.enemies, "elite": Content.elites, "effect": Content.effects,
		"stat": Content.stats, "object": Content.map_objects, "planet": Content.planets, "weather": Content.weathers, "mode": Content.modes,
		"character": Content.characters, "movement": PlayerMotor.TUNING, "dial": Dials.limits(), "rule": Dials.rules(), "setting": Settings.SCHEMA, "command": all()}


## What can be written for an argument of this kind; empty if anything can. `world` may be null.
static func options(kind: String, world: World) -> Array[String]:
	var out: Array[String] = []
	if "|" in kind:
		out.assign(kind.split("|"))
		return out
	match kind:
		"toggle":
			out.assign(["on", "off"])
		"amount":
			out.append("full")
		"kind":
			out.assign(ids().keys())
		"player", "target":
			for p: Player in (world.players.values() if world else []):
				out.append(p.player_name)
		_:
			out.assign((ids().get(kind, {}) as Dictionary).keys())
			if kind == "weather":
				out.append("auto")  # as the clock has it
	return out


## The names `text` may mean: those that begin with it, then those that contain it.
static func matching(names: Array[String], text: String) -> Array[String]:
	var low := text.to_lower()
	var out: Array[String] = names.filter(func(n: String) -> bool: return n.to_lower().begins_with(low))
	out.append_array(names.filter(func(n: String) -> bool: return low in n.to_lower() and n not in out))
	return out


## What the last word of an unfinished line can become: {"from": where that word starts, "options": Array[String]}.
static func complete(line: String, world: World) -> Dictionary:
	# Only the last command of the line.
	var skipped := 0
	var quoted := false
	for i in line.length():
		if line[i] == "\"":
			quoted = not quoted
		elif line[i] == ";" and not quoted:
			skipped = i + 1
	var part := line.substr(skipped)
	var given := words(part)
	var typing: bool = not given.is_empty() and (quoted or not part.ends_with(" "))
	var word: String = given.back()[0] if typing else ""
	var from: int = skipped + (int(given.back()[1]) if typing else part.length())
	var index := given.size() - (1 if typing else 0)
	var names: Array[String] = []
	if index == 0:
		names.assign(all().keys())
		names.sort()
	else:
		var def := find(given[0][0])
		var list: Array[Dictionary] = def.arguments() if def else ([] as Array[Dictionary])
		if index <= list.size():
			var kind: String = list[index - 1].kind
			names = options(kind, world)
			if kind in ["player", "target"]:
				names.append_array(["me", "all"])
			if kind == "target":
				names.append_array(["enemies", "aim"])
	return {"from": from, "options": matching(names, word)}
