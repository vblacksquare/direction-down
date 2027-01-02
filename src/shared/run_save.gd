class_name RunSave
## The saved run: one readable JSON file that the server writes as the players arrive on a planet (RunKeeper), and that
## the main menu reads to offer going on with it. Plain data and the file only; what the game makes of it is the
## server's.
##
## The file may be old, cut short or edited by hand, so nothing of it is used before check() has gone over all of it: a
## save is taken whole or not at all.
##
## Written beside the old file and renamed over it: a crash while writing leaves the old one.

const FORMAT := "direction_down_run"
## 2: a level of an inborn ability is two copies of its item, not one (StatLevels.points). Older files are read.
const VERSION := 2
const DEFAULT_PATH := "user://run_save.json"
## A file this big is no save of ours.
const MAX_BYTES := 4 * 1024 * 1024
## The most players a save holds, those who left included.
const MAX_PLAYERS := 64
const MAX_NAME := 48
## The most entries a list or dictionary holds, and how deep a mod's data may go.
const MAX_ENTRIES := 4096
const MAX_DEPTH := 16
## The most values of all mods' data together.
const MAX_VALUES := 50000
## Stands for "full health" where the game holds an endless number.
const FULL_HEALTH := 1.0e9


## Collects what is wrong while the values are read: after the first fault the result is thrown away.
class Reader:
	var ok := true

	func fail() -> void:
		ok = false

	func table(v: Variant, most: int = MAX_ENTRIES) -> Dictionary:
		if v is Dictionary and (v as Dictionary).size() <= most:
			return v
		fail()
		return {}

	func list(v: Variant, most: int = MAX_ENTRIES) -> Array:
		if v is Array and (v as Array).size() <= most:
			return v
		fail()
		return []

	func text(v: Variant, most: int = 128) -> String:
		if v is String and (v as String).length() <= most:
			return v
		fail()
		return ""

	func flag(v: Variant) -> bool:
		if v is bool:
			return v
		fail()
		return false

	func number(v: Variant, least: float = 0.0, most: float = 1.0e12) -> float:
		if (v is float or v is int) and is_finite(float(v)) and float(v) >= least and float(v) <= most:
			return float(v)
		fail()
		return least

	func whole(v: Variant, least: int = 0, most: int = 1000000000) -> int:
		var out := number(v, least, most)
		if out != floorf(out):
			fail()
		return int(out)

	## Name -> a whole number.
	func counts(v: Variant, least: int = 0) -> Dictionary:
		var out := {}
		var from := table(v)
		for key: Variant in from:
			out[text(key)] = whole(from[key], least)
		return out


## Where the run is saved: --run-save=PATH, else the ordinary file.
static func path_of(args: Dictionary) -> String:
	return str(args.get("run-save", DEFAULT_PATH))


## Where this server saves, "" for nowhere: a test run (a --test-… switch, --quit-after-sec, --autoplay) must not
## take the place of a player's saved run unless it names a file of its own.
static func server_path(args: Dictionary) -> String:
	if not args.has("run-save") and args.keys().any(func(k: String) -> bool:
			return k.begins_with("test-") or k == "quit-after-sec" or k == "autoplay"):
		return ""
	return path_of(args)


## Whether there is anything where the run is saved, readable or not.
static func exists(path: String) -> bool:
	return FileAccess.file_exists(path) or FileAccess.file_exists(path + ".tmp")


## {"error": "", "save": Dictionary} or {"error": "none", "broken", "version" or "mods"} and an empty save.
static func load_file(path: String) -> Dictionary:
	var source := path
	if not FileAccess.file_exists(source):
		# Stopped between removing the old file and renaming the new one.
		source = path + ".tmp"
		if not FileAccess.file_exists(source):
			return {"error": "none", "save": {}}
	var raw: Variant = _read(source)
	if raw == null:
		return {"error": "broken", "save": {}}
	return check(raw)


## The id of the run in the file, "" if there is none to be read.
static func run_of(path: String) -> String:
	var raw: Variant = _read(path)
	return str((raw as Dictionary).get("run_id", "")) if raw != null else ""


static func _read(path: String) -> Variant:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > MAX_BYTES:
		return null
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK or not json.data is Dictionary:
		return null
	return json.data


## False if it could not be written. What the reader would refuse is never put over an older save.
static func write(path: String, save: Dictionary) -> bool:
	var text := JSON.stringify(save, "\t", false, true)
	var read_back: Variant = JSON.parse_string(text)
	if text.to_utf8_buffer().size() > MAX_BYTES or not read_back is Dictionary or check(read_back).error != "":
		return false
	var tmp := path + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(text)
	file.flush()
	var ok := file.get_error() == OK
	file.close()
	return ok and DirAccess.rename_absolute(tmp, path) == OK


static func remove(path: String) -> void:
	for p: String in [path, path + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


## The mods that decide how a run plays: those a server runs.
static func mods_here() -> Array:
	var out: Array = []
	for info: ModInfo in Mods.loaded:
		if info.side != "client":
			var entry := {"id": info.id, "version": info.version, "side": info.side}
			if info.save_from != "":
				entry["save_from"] = info.save_from
			out.append(entry)
	return out


## Whether this process runs the mods of the save. A client does not load the server's own mods, so it compares only
## the mods of both sides; the server compares all. A mod may be newer than the one of the save, if its "save_from"
## (mod.json) goes back that far.
static func mods_match(saved: Array, mine: Array, server: bool) -> bool:
	var names := func(mods: Array) -> Dictionary:
		var out := {}
		for m: Dictionary in mods:
			if server or m.side == "both":
				out[m.id] = m
		return out
	var then: Dictionary = names.call(saved)
	var now: Dictionary = names.call(mine)
	if then.size() != now.size():
		return false
	return then.keys().all(func(id: String) -> bool:
		if not now.has(id):
			return false
		var old := str(then[id].version)
		if old == str(now[id].version):
			return true
		var from := str(now[id].get("save_from", ""))
		return from != "" and ModRequirements.compare(old, from) >= 0 \
			and ModRequirements.compare(old, str(now[id].version)) <= 0)


## The mods whose version is not the save's: [[id, version of the save, version here]], in the order they are loaded.
static func migrations(saved: Array, mine: Array) -> Array:
	var then := {}
	for m: Dictionary in saved:
		then[m.id] = str(m.version)
	var out: Array = []
	for m: Dictionary in mine:
		if then.has(m.id) and then[m.id] != str(m.version):
			out.append([m.id, then[m.id], str(m.version)])
	return out


## The save inside `raw`, with nothing but what is known and of the right kind.
static func check(raw: Dictionary) -> Dictionary:
	if str(raw.get("format")) != FORMAT:
		return {"error": "broken", "save": {}}
	var version: Variant = raw.get("version")
	if not (version is float or version is int) or int(version) < 1 or int(version) > VERSION:
		return {"error": "version", "save": {}}
	var r := Reader.new()
	var save := {"format": FORMAT, "version": VERSION, "run_id": r.text(raw.get("run_id"), 32),
		"saved_at": r.whole(raw.get("saved_at"), 0, 1 << 52), "seed": r.whole(raw.get("seed"), 0, 1 << 52),
		"objects_rng": r.text(raw.get("objects_rng"), 24),
		# How many players the map's chests were dealt for; a save from before has none.
		"party": r.whole(raw.get("party", 1), 1, MAX_PLAYERS), "time": r.number(raw.get("time")),
		"difficulty": r.number(raw.get("difficulty")), "floor": r.number(raw.get("floor")),
		"growth": r.number(raw.get("growth"), -1.0e12)}
	if not str(save.objects_rng).is_valid_int():
		r.fail()

	var mods: Array = []
	for entry: Variant in r.list(raw.get("mods")):
		var mod := r.table(entry)
		mods.append({"id": r.text(mod.get("id")), "version": r.text(mod.get("version")), "side": r.text(mod.get("side"))})
	save["mods"] = mods

	var level := r.table(raw.get("level"))
	var options := r.table(level.get("options"))
	var modifiers: Array = []
	for id: Variant in r.list(options.get("modifiers")):
		modifiers.append(r.text(id))
	# A save from before packs could be left out has none.
	var packs_off: Array = []
	for id: Variant in r.list(options.get("packs_off", [])):
		packs_off.append(r.text(id))
	save["level"] = {"seed": r.whole(level.get("seed"), -(1 << 52), 1 << 52), "stage": r.whole(level.get("stage"), 0, 100000),
		"cleared": r.whole(level.get("cleared"), 0, 100000), "planet": r.text(level.get("planet")),
		"mood": r.text(level.get("mood", "")),
		"data": _plain(r, level.get("data"), 0, [MAX_VALUES]), "mode": r.text(level.get("mode")),
		"options": {"difficulty": r.text(options.get("difficulty")), "modifiers": modifiers,
			"packs_off": packs_off}}
	if not save.level.data is Dictionary:
		r.fail()
	# Saved with modifiers in a mode that takes none (the story before the trials): it goes on as the trial it was.
	if not modifiers.is_empty() and Content.modes.has(save.level.mode) and not GameModeDef.takes_modifiers(save.level.mode) \
			and Content.modes.has(GameModeDef.TRIAL):
		save.level.mode = GameModeDef.TRIAL

	var settings := r.table(raw.get("settings"))
	save["settings"] = {"friendly_fire": r.flag(settings.get("friendly_fire")),
		"max_players": r.whole(settings.get("max_players"), 1), "max_enemies": r.whole(settings.get("max_enemies"))}

	var alarms: Array = []
	for id: Variant in r.list(raw.get("alarms")):
		alarms.append(r.text(id))
	save["alarms"] = alarms

	var players := {}
	var listed := r.table(raw.get("players"), MAX_PLAYERS)
	for pname: Variant in listed:
		var player := _player(r, r.table(listed[pname]))
		if int(version) < 2:
			_to_points(player)
		players[r.text(pname, MAX_NAME)] = player
	save["players"] = players

	var stats := {}
	var recorded := r.table(raw.get("stats"), MAX_PLAYERS * 4)
	for pname: Variant in recorded:
		stats[r.text(pname, MAX_NAME)] = _record(r, r.table(recorded[pname]))
	save["stats"] = stats

	var facts := {}
	var counted := r.table(raw.get("facts"), MAX_PLAYERS * 4)
	for pname: Variant in counted:
		facts[r.text(pname, MAX_NAME)] = FormerIds.keys(r.counts(counted[pname], -1000000000), _sum)
	save["facts"] = facts

	# A save made before mods' currencies and objectives were kept has neither.
	var purses := {}
	var held := r.table(raw.get("purses", {}), MAX_PLAYERS)
	for pname: Variant in held:
		var purse := {}
		var of_one := r.table(held[pname])
		for id: Variant in of_one:
			purse[r.text(id)] = r.number(of_one[id])
		purses[r.text(pname, MAX_NAME)] = purse
	save["purses"] = purses
	var objectives := {}
	var set_up := r.table(raw.get("objectives", {}), Objectives.MAX)
	var room := [MAX_VALUES]
	for id: Variant in set_up:
		var fields: Variant = _plain(r, set_up[id], 0, room)
		if not fields is Dictionary:
			r.fail()
		objectives[r.text(id)] = fields
	save["objectives"] = objectives

	var budget := [MAX_VALUES]
	var mod_data := {}
	var kept := r.table(raw.get("mod_data"))
	for id: Variant in kept:
		mod_data[r.text(id)] = _plain(r, kept[id], 0, budget)
	save["mod_data"] = mod_data
	if players.is_empty():
		r.fail()
	return {"error": "", "save": save} if r.ok else {"error": "broken", "save": {}}


## Item id -> how many.
static func _items(r: Reader, v: Variant) -> Dictionary:
	return FormerIds.keys(r.counts(v), _sum)


static func _sum(a: int, b: int) -> int:
	return a + b


static func _player(r: Reader, from: Dictionary) -> Dictionary:
	var out := {"character": FormerIds.hero(r.text(from.get("character"))), "items": _items(r, from.get("items")),
		"gold": r.number(from.get("gold")), "hp": r.number(from.get("hp")), "mana": r.number(from.get("mana")),
		"alive": r.flag(from.get("alive")), "waiting": r.flag(from.get("waiting")),
		"own_size": r.number(from.get("own_size"), 0.0, 100.0), "own_time": r.number(from.get("own_time"), 0.0, 100.0)}
	for key: String in ["barrier", "barrier_time"]:
		var values: Array[float] = []
		for v: Variant in r.list(from.get(key), 3):
			values.append(r.number(v))
		if values.size() != 3:
			r.fail()
		out[key] = values
	# A save from before players had packs of their own has none: they had what the run had.
	var packs_off: Array = []
	for id: Variant in r.list(from.get("packs_off", [])):
		packs_off.append(r.text(id))
	out["packs_off"] = packs_off
	# Nor has one from before heroes had levels.
	out["hero_level"] = r.whole(from.get("hero_level", 1), 1, 100000)
	out["xp"] = r.number(from.get("xp", 0.0))
	out["choices"] = r.whole(from.get("choices", 0), 0, 100000)
	# Nor, from before a level raised one number alone, which they raised: all of them.
	var raised := {}
	var listed := r.table(from.get("raised", {}))
	for id: Variant in listed:
		var own := {}
		var numbers := r.table(listed[id])
		for stat: Variant in numbers:
			own[r.text(stat)] = r.whole(numbers[stat], 0, 100000)
		raised[FormerIds.today(r.text(id))] = own
	out["raised"] = raised
	# The cards that wait, so that going on with a run deals no other ones. A save from before has none: they are dealt.
	for key: String in ["offer", "offer_stats", "offer_rarities"]:
		out[key] = r.list(from.get(key, []), Experience.CHOICES).map(func(v: Variant) -> String: return r.text(v))
	out["offer"] = (out.offer as Array).map(func(id: String) -> String: return FormerIds.today(id))
	# Nor what a boss still owes, or a shard's three, before shards were handed out aboard.
	var owed := {}
	var due := r.table(from.get("owed", {}))
	for id: Variant in due:
		owed[FormerIds.today(r.text(id))] = r.whole(due[id], 0, 100000)
	out["owed"] = owed
	out["owed_stage"] = r.whole(from.get("owed_stage", 0), 0, 100000)
	var offered: Array = []
	for id: Variant in r.list(from.get("star_offer", [])):
		offered.append(FormerIds.today(r.text(id)))
	out["star_offer"] = offered
	# Before a shard offered variations it was spent on one ability first, and what it had made waited to be taken: he has
	# the shard again.
	if not r.list(from.get("star_change", [])).is_empty():
		for def: ItemDef in Content.items.values():
			if def.reforges:
				out.items[def.id] = int(out.items.get(def.id, 0)) + 1
				break
	# Nor the count of a planet's levels, if it was made before there was a limit.
	out["planet_levels"] = r.whole(from.get("planet_levels", 0), 0, 100000)
	out["planet_stage"] = r.whole(from.get("planet_stage", 0), 0, 100000)
	# Nor what was bought, before chests grew dearer by it.
	out["bought"] = r.counts(from.get("bought", {}))
	_split_debt(out)
	_give_stomp(out)
	return out


## Toll of a save from before his levy was a passive of its own (0.8.1): he held it and the debt in one, or in one
## variation of it that belongs to either today. He gets the other half, with the levels that raised its number.
static func _split_debt(player: Dictionary) -> void:
	const NUMBERS := {"toll_debt": "share", "toll_levy": "back"}
	if player.character != "toll" or not NUMBERS.keys().all(func(id: String) -> bool: return Content.items.has(id)):
		return
	var held := {}
	for id: String in player.items:
		var root := Content.root_of(id)
		if NUMBERS.has(root):
			held[root] = id
	if held.size() != 1:
		return
	var other := "toll_levy" if held.has("toll_debt") else "toll_debt"
	var times := int((player.raised.get(held.values()[0], {}) as Dictionary).get(NUMBERS[other], 0))
	player.items[other] = 1 + times
	if times > 0:
		player.raised[other] = {NUMBERS[other]: times}
	# The cards that wait may name a number that has moved: they are dealt anew.
	for key: String in ["offer", "offer_stats", "offer_rarities"]:
		player[key] = []


## Hex of a save from before its rail and mortar went into its ultimate (0.9.0): what they and the swap had learnt is the
## stomp's now, as levels of its damage. Whoever traded the mortar for a second leap never had a stomp to get.
static func _give_stomp(player: Dictionary) -> void:
	const GONE: Array[String] = ["hex_rail", "hex_mortar", "hot_swap", "rail_split", "rail_gravity", "rail_nail", "rail_sweep", "rail_mark",
		"mortar_cluster", "mortar_well", "mortar_turret", "mortar_carpet", "mortar_frost", "swap_double", "swap_cooling", "swap_shield",
		"swap_rain", "swap_inverse"]
	if player.character != "hex" or not Content.items.has("hex_stomp"):
		return
	var learnt := 0
	var had := false
	for id in GONE:
		if player.items.has(id):
			had = true
			learnt += maxi(int(player.items[id]) - 1, 0)
			player.items.erase(id)
			player.raised.erase(id)
	if not had:
		return
	# The pulse a dead star made of the ultimate is the stomp's now.
	var pulse: bool = player.items.has("overrun_emp")
	if pulse:
		player.items["hex_overrun"] = player.items["overrun_emp"]
		player.items.erase("overrun_emp")
		if player.raised.has("overrun_emp"):
			player.raised["hex_overrun"] = player.raised["overrun_emp"]
			player.raised.erase("overrun_emp")
	if pulse or not player.items.has("hex_second_leap"):
		var stomp := "stomp_pulse" if pulse else "hex_stomp"
		player.items[stomp] = 1 + learnt
		if learnt > 0:
			player.raised[stomp] = {"damage": learnt}
	# What raised the slam of the ultimate raises its turrets.
	var ult: Dictionary = player.raised.get("hex_overrun", {})
	for stat: String in ult.keys():
		if stat not in ["arms", "time", "armor", "cooldown"]:
			ult["arms"] = int(ult.get("arms", 0)) + int(ult[stat])
			ult.erase(stat)
	for key: String in ["offer", "offer_stats", "offer_rarities", "star_offer"]:
		player[key] = []


## A player of a version 1 save: what his inborn abilities have gained over the first copy is told in two copies each.
static func _to_points(player: Dictionary) -> void:
	var items: Dictionary = player.items
	for id: String in items:
		if StatLevels.rated(Content.items.get(id)):
			items[id] = maxi(int(items[id]) * 2 - 1, 0)
	for id: String in player.raised:
		if StatLevels.rated(Content.items.get(id)):
			for stat: String in player.raised[id]:
				player.raised[id][stat] = int(player.raised[id][stat]) * 2


## A player's record of the run (RunStats).
static func _record(r: Reader, from: Dictionary) -> Dictionary:
	var sources := {}
	var listed := r.table(from.get("sources"))
	for id: Variant in listed:
		var today := FormerIds.today(r.text(id))
		sources[today] = float(sources.get(today, 0.0)) + r.number(listed[id], -1.0e12)
	var dots := {}
	var effects := r.table(from.get("dot_items"))
	for id: Variant in effects:
		dots[r.text(id)] = FormerIds.today(r.text(effects[id]))
	var found := {}
	for id: Variant in r.table(from.get("found")):
		found[FormerIds.today(r.text(id))] = true
	return {"kills": r.whole(from.get("kills")), "damage": r.number(from.get("damage")),
		"taken": r.number(from.get("taken")), "deaths": r.whole(from.get("deaths")),
		"picked": r.whole(from.get("picked")), "sources": sources, "dot_items": dots,
		"last_hit": _foe(r, from.get("last_hit")), "killer": _foe(r, from.get("killer")),
		"played": r.flag(from.get("played")), "play_time": r.number(from.get("play_time")), "found": found,
		"enemies_killed": r.counts(from.get("enemies_killed")), "bosses_beaten": r.counts(from.get("bosses_beaten"))}


## {} or an enemy that hit a player: {"enemy", "items", ("elite")}.
static func _foe(r: Reader, v: Variant) -> Dictionary:
	var from := r.table(v)
	if from.is_empty():
		return {}
	var out := {"enemy": r.text(from.get("enemy")), "items": _items(r, from.get("items"))}
	if from.has("elite"):
		out["elite"] = r.text(from.get("elite"))
	return out


## A copy of a value of plain kinds (nothing, yes or no, numbers, text, lists, dictionaries with text keys), no deeper
## than MAX_DEPTH and of no more than `budget` values. Anything else is a fault.
static func _plain(r: Reader, v: Variant, depth: int, budget: Array) -> Variant:
	budget[0] -= 1
	if depth > MAX_DEPTH or budget[0] < 0:
		r.fail()
		return null
	if v == null or v is bool or v is int:
		return v
	if v is float:
		if not is_finite(v):
			r.fail()
		return v
	if v is String or v is StringName:
		return r.text(str(v), 65536)
	if v is Array:
		var out: Array = []
		for item: Variant in v:
			out.append(_plain(r, item, depth + 1, budget))
		return out
	if v is Dictionary:
		var table := {}
		for key: Variant in v:
			if not (key is String or key is StringName):
				r.fail()
				continue
			table[str(key)] = _plain(r, (v as Dictionary)[key], depth + 1, budget)
		return table
	r.fail()
	return null


## {"ok": false} if `v` is not plain, else {"ok": true, "value": its copy}. `budget`: how many values are left, taken
## from as they are copied.
static func plain_copy(v: Variant, budget: Array = [MAX_VALUES]) -> Dictionary:
	var r := Reader.new()
	var left := [budget[0]]
	var out: Variant = _plain(r, v, 0, left)
	if r.ok:
		budget[0] = left[0]
	return {"ok": r.ok, "value": out if r.ok else null}


## What the main menu says of a save: where the run stands, how hard it is and who was in it.
static func summary(save: Dictionary) -> String:
	var level: Dictionary = save.level
	var seconds := int(save.time)
	var planet := PlanetDef.title_of(Content.planets.get(level.planet))
	var mode: GameModeDef = Content.modes.get(level.mode)
	var place := Journey.place_of(int(level.stage), mode, str(level.planet))
	var lines: PackedStringArray = [str(TranslationServer.translate("SAVE_WHERE")) % [place.y + 1,
		planet if planet != "" else str(level.planet), "%d:%02d" % [seconds / 60, seconds % 60]]]
	if place.x > 0:
		lines[0] = "%s · %s" % [str(TranslationServer.translate("RUN_ROUND")) % (place.x + 1), lines[0]]
	var how: PackedStringArray = []
	if mode and mode.id != GameModeDef.STORY:
		how.append(Describe.t(mode.name_key))
	var options := RunOptions.text_of(level.options)
	how.append(options if options != "" else str(TranslationServer.translate("SAVE_NORMAL")))
	lines.append(" · ".join(how))
	var crew: PackedStringArray = []
	for pname: String in save.players:
		var who: CharacterDef = Content.characters.get(save.players[pname].character)
		crew.append("%s (%s)" % [pname, Describe.t(who.name_key)] if who else pname)
	lines.append(", ".join(crew))
	return "\n".join(lines)


## The key of the text for why a save cannot be gone on with.
static func error_key(error: String) -> String:
	return "REJECT_SAVE_" + error.to_upper()
