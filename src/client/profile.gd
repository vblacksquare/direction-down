class_name Profile
## The player's local profile: statistics, items found, the last name, character and card packs, what the player has
## earned (achievements and what they open, Achievements) and mods' data. Client only; nothing in it makes a hero
## stronger.
##
## Saved to user://profile.json (readable JSON with a "version" for migrations). Writing is atomic: a new
## file beside the old one, then renamed over it, with the previous state kept as profile.json.bak. A file
## that cannot be read is put aside (profile.json.broken-<time>) and the backup is used.
##
## A run is credited from the record the server sends the player (see RunStats.record_for): every few
## seconds and at the run's end. Records of one run add only what is new, so a run counts once however
## often it is recorded, also after leaving and coming back.
##
## Test switch: --profile=PATH reads and writes another file. Bots, --autoplay, --write-movie recordings
## and headless runs without it see an empty profile and save nothing.

const VERSION := 2
const DEFAULT_PATH := "user://profile.json"
## Runs remembered to tell a repeated record from a new run.
const RECENT_RUNS := 8
## A mod's own data, as JSON text.
const MOD_DATA_LIMIT := 65536
## The most deeds the journal keeps, and the longest one.
const MAX_DEEDS := 4096
const MAX_DEED_LENGTH := 128
const TOTALS := ["runs", "wins", "planets", "deaths", "kills", "damage", "play_time"]
## fastest_win is 0 until a run is won.
const BEST := ["longest_run", "highest_difficulty", "fastest_win", "most_planets"]
## Per run, what was credited already.
const CREDITED := ["kills", "damage", "deaths", "play_time", "planets"]
const COUNTERS := ["enemies_killed", "bosses_beaten", "difficulty_runs", "difficulty_wins", "modifier_runs",
	"modifier_wins", "facts"]

static var data: Dictionary = empty()
## Run id -> the bests as they were before it (records_of).
static var _before: Dictionary = {}
static var path := DEFAULT_PATH
## Stays true until load_file: code that never loads the profile (server, tests) cannot write it.
static var read_only := true
## The file was written by a newer version of the game: shown, never overwritten.
static var newer := false


static func empty() -> Dictionary:
	return {
		"version": VERSION,
		"name": "",
		"character": "",
		"packs_off": [],  # ids of the card packs the player leaves out for themself
		"totals": {"runs": 0, "wins": 0, "planets": 0, "deaths": 0, "kills": 0, "damage": 0, "play_time": 0.0},
		"best": {"longest_run": 0.0, "highest_difficulty": 0.0, "fastest_win": 0.0, "most_planets": 0.0},
		"characters": {},  # id -> {"runs", "wins"}
		"items_found": [],
		"hints": [],  # ids of the newcomer's hints that are done with
		"enemies_killed": {},  # enemy id -> count
		"bosses_beaten": {},  # boss id -> count
		"difficulty_runs": {},  # difficulty id -> runs
		"difficulty_wins": {},  # difficulty id -> runs won
		"modifier_runs": {},  # modifier id -> runs
		"modifier_wins": {},  # modifier id -> runs won
		"facts": {},  # fact of the runs -> how much in all (RunFacts)
		"facts_best": {},  # fact of the runs -> the most in one run
		"unlocks": {},  # achievement id -> when it was earned, unix time
		"loadout": {},  # character id -> {"kit": id, "skin": id}
		# What the journal holds: deeds (RunJournal) -> 1, and records found -> when.
		"journal": {"deeds": {}, "records": {}},
		"mods": {},  # mod id -> the mod's own data
		"recent_runs": [],
		# The best run there has been (better()): character, won, planets, kills, damage, time, difficulty.
		"best_run": {},
	}


## Whether this run of the game must leave the real profile alone.
static func is_protected(args: Dictionary, movie: bool, headless: bool) -> bool:
	return not args.has("profile") and (args.has("bot") or args.has("autoplay") or movie or headless)


## Reads the profile (`p`, or the default one).
static func load_file(p: String = "") -> void:
	read_only = p == "" and is_protected(Net.args, OS.has_feature("movie"), DisplayServer.get_name() == "headless")
	path = p if p != "" else Net.arg("profile", DEFAULT_PATH)
	newer = false
	data = empty()
	if not read_only:
		_reload()


## The file again: another instance of the game may have written it since.
static func _reload() -> void:
	var found: Variant = _read(path)
	if found == null and FileAccess.file_exists(path):
		var aside := "%s.broken-%d" % [path, int(Time.get_unix_time_from_system())]
		DirAccess.rename_absolute(path, aside)
		push_warning("cannot read the profile %s, put aside as %s" % [path, aside])
		found = _read(path + ".bak")
		data = migrate(found) if found != null else empty()
		# At once, so that the next start finds it.
		save()
		return
	if found == null:
		# Stopped between writing and renaming the very first time.
		found = _read(path + ".tmp")
	if found != null:
		newer = _int(found.get("version", 0)) > VERSION
		data = migrate(found)


## The file's content, or null if there is none or it is no JSON object.
static func _read(p: String) -> Variant:
	if not FileAccess.file_exists(p):
		return null
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(p)) != OK or not json.data is Dictionary:
		return null
	return json.data


static func save() -> bool:
	if read_only or newer:
		return false
	var tmp := path + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		push_warning("cannot save the profile to %s: %s" % [tmp, error_string(FileAccess.get_open_error())])
		return false
	file.store_string(JSON.stringify(data, "\t"))
	file.flush()
	var err := file.get_error()
	file.close()
	# A full disk must not replace a good file with half of one.
	if err != OK or _read(tmp) == null:
		push_warning("cannot save the profile to %s" % tmp)
		return false
	if _read(path) != null:
		DirAccess.copy_absolute(path, path + ".bak")
	err = DirAccess.rename_absolute(tmp, path)
	if err != OK:
		push_warning("cannot save the profile to %s: %s" % [path, error_string(err)])
	return err == OK


## Whether a newcomer's hint (HintDef) is done with.
static func hint_done(id: String) -> bool:
	return id in data.hints


static func mark_hint(id: String) -> void:
	if hint_done(id):
		return
	if not read_only and not newer:
		_reload()
	if not hint_done(id):
		data.hints.append(id)
	save()


## A file's content brought to this version, with every value of the right type. Keys this version does
## not know are kept.
static func migrate(raw: Dictionary) -> Dictionary:
	var d: Dictionary = raw.duplicate(true)
	var version := _int(d.get("version", 0))
	while version < VERSION:
		match version:
			0:
				_from_0(d)
		version += 1
	var out := empty()
	for key: Variant in d:
		if not out.has(key):
			out[key] = d[key]
	out.version = maxi(version, VERSION)
	out.name = str(d.get("name", ""))
	out.character = FormerIds.hero(str(d.get("character", "")))
	for id: Variant in _array(d.get("packs_off")):
		if id is String and id not in out.packs_off:
			out.packs_off.append(id)
	var totals := _dict(d.get("totals"))
	for key: String in TOTALS:
		out.totals[key] = _number(totals.get(key), key == "play_time")
	var best := _dict(d.get("best"))
	for key: String in BEST:
		out.best[key] = _number(best.get(key), true)
	var characters := _dict(d.get("characters"))
	for id: String in characters:
		var c := _dict(characters[id])
		# Both the old and the new name of a hero stand in a profile that an older version of the game has written to since.
		var sum: Dictionary = out.characters.get_or_add(FormerIds.hero(id), {"runs": 0, "wins": 0})
		sum.runs += _int(c.get("runs"))
		sum.wins += _int(c.get("wins"))
	for id: Variant in _array(d.get("items_found")):
		if id is String and FormerIds.today(id) not in out.items_found:
			out.items_found.append(FormerIds.today(id))
	for id: Variant in _array(d.get("hints")):
		if id is String and id not in out.hints:
			out.hints.append(id)
	for key: String in COUNTERS:
		var counts := _dict(d.get(key))
		for id: String in counts:
			var today := FormerIds.today(id) if key == "facts" else id
			out[key][today] = _int(out[key].get(today)) + _int(counts[id])
	var facts_best := _dict(d.get("facts_best"))
	for id: String in facts_best:
		var today := FormerIds.today(id)
		out.facts_best[today] = maxi(_int(out.facts_best.get(today)), _int(facts_best[id]))
	out.unlocks = FormerIds.keys(_dict(d.get("unlocks")))
	var loadout := _dict(d.get("loadout"))
	for id: String in loadout:
		var chosen := {}
		for part: String in ["kit", "skin"]:
			var value: Variant = _dict(loadout[id]).get(part)
			if value is String and value != "":
				chosen[part] = FormerIds.today(value)
		if not chosen.is_empty() and (id == FormerIds.hero(id) or not loadout.has(FormerIds.hero(id))):
			out.loadout[FormerIds.hero(id)] = chosen
	var journal := _dict(d.get("journal"))
	for part: String in ["deeds", "records"]:
		var had := _dict(journal.get(part))
		for id: String in had:
			out.journal[part][id] = _int(had[id])
	out.mods = _dict(d.get("mods"))
	for run: Variant in _array(d.get("recent_runs")):
		if run is Dictionary and run.get("id") is String:
			if run.get("character") is String:
				run.character = FormerIds.hero(run.character)
			if run.get("facts") is Dictionary:
				run.facts = FormerIds.keys(run.facts)
			out.recent_runs.append(run)
	var best_run := _dict(d.get("best_run"))
	if best_run.get("id") is String:
		out.best_run = _best_run_of(best_run)
	return out


## Version 0 is a file without "version": the totals lay at the top level.
static func _from_0(d: Dictionary) -> void:
	var totals := _dict(d.get("totals"))
	for key: String in TOTALS:
		if d.has(key):
			totals[key] = d[key]
			d.erase(key)
	d["totals"] = totals


## Credits what `record` holds beyond what the same run was credited with before. A player who only
## watched is not credited. True if the profile changed.
static func record_run(record: Dictionary) -> bool:
	var id := str(record.get("run_id", ""))
	if read_only or newer or id == "" or not bool(record.get("played", false)):
		return false
	_reload()
	var before := JSON.stringify(data)
	# What the bests were when this run was first written down, for the marks on the end screen.
	if not _before.has(id):
		_before[id] = {"best": data.best.duplicate(), "best_run": str(data.best_run.get("id", ""))}
	_credit(record)
	var earned := Achievements.earn(data)
	if JSON.stringify(data) == before:
		return false
	save()
	Achievements.announce(earned)
	Hooks.emit("profile.recorded", {"profile": snapshot(), "run": record.duplicate(true)})
	return true


## Which of the bests (`best`'s keys, and "best_run") run `id` has set since it was first recorded here. A first
## run sets none: there was nothing to be better than.
static func records_of(id: String) -> Array[String]:
	var out: Array[String] = []
	if not _before.has(id):
		return out
	var was: Dictionary = _before[id].best
	for key: String in was:
		var old := float(was[key])
		var now := float(data.best.get(key, 0.0))
		if old > 0.0 and (now < old if key == "fastest_win" else now > old):
			out.append(key)
	var best_run: String = _before[id].best_run
	if best_run != "" and best_run != id and str(data.best_run.get("id", "")) == id:
		out.append("best_run")
	return out


## Whether crediting `record` now would earn something: the game records a run at once then, without waiting for
## its end.
static func would_earn(record: Dictionary) -> bool:
	if read_only or newer or str(record.get("run_id", "")) == "" or not bool(record.get("played", false)):
		return false
	var kept := data
	data = kept.duplicate(true)
	_credit(record)
	var earned := Achievements.earn(data)
	data = kept
	return not earned.is_empty()


## Marks what the profile as it stands has earned already (an older profile, a new achievement).
static func earn_past() -> void:
	if read_only or newer:
		return
	_reload()
	if not Achievements.earn(data).is_empty():
		save()


## Adds `record` to `data`.
static func _credit(record: Dictionary) -> void:
	var id := str(record.get("run_id", ""))
	var run: Dictionary = {}
	for entry: Dictionary in data.recent_runs:
		if entry.id == id:
			run = entry
	var first := run.is_empty()
	if first:
		run = {"id": id, "won": false, "character": str(record.get("character", ""))}
		data.recent_runs.append(run)
		while data.recent_runs.size() > RECENT_RUNS:
			data.recent_runs.pop_front()
		data.totals.runs += 1
		_character(run.character).runs += 1

	for key: String in CREDITED:
		var now: Variant = _number(record.get(key), key == "play_time")
		var had: Variant = _number(run.get(key), key == "play_time")
		if now > had:
			data.totals[key] += now - had
			run[key] = now
	for key: String in COUNTERS:
		var now := _dict(record.get(key))
		var had := _dict(run.get(key))
		for what: String in now:
			var more := _int(now[what]) - _int(had.get(what))
			if more > 0:
				data[key][what] = _int(data[key].get(what)) + more
				had[what] = _int(now[what])
		run[key] = had
	var facts := _dict(record.get("facts"))
	for fact: String in facts:
		data.facts_best[fact] = maxi(_int(data.facts_best.get(fact)), _int(facts[fact]))
	for item: Variant in _array(record.get("items_found")):
		if item is String and item not in data.items_found:
			data.items_found.append(item)

	var time: float = _number(record.get("time"), true)
	data.best.longest_run = maxf(data.best.longest_run, time)
	data.best.highest_difficulty = maxf(data.best.highest_difficulty, _number(record.get("difficulty"), true))
	data.best.most_planets = maxf(data.best.most_planets, _number(record.get("planets"), true))
	if bool(record.get("won", false)) and not bool(run.get("won", false)):
		run.won = true
		data.totals.wins += 1
		_character(str(run.get("character", ""))).wins += 1
		if data.best.fastest_win <= 0.0 or time < data.best.fastest_win:
			data.best.fastest_win = time
	_keep_best(run, record)


## Writes the run down as the best one if it is, or brings it up to date if it already was.
static func _keep_best(run: Dictionary, record: Dictionary) -> void:
	var whole := run.duplicate()
	whole.merge({"time": record.get("time"), "difficulty": record.get("difficulty")}, true)
	var kept := _best_run_of(whole)
	if data.best_run.get("id") == kept.id or better(kept, data.best_run):
		data.best_run = kept


## A kept best run with every value of its type, as it is written and as it comes back from the file.
static func _best_run_of(d: Dictionary) -> Dictionary:
	return {"id": str(d.get("id", "")), "character": FormerIds.hero(str(d.get("character", ""))), "won": bool(d.get("won", false)),
		"planets": _int(d.get("planets")), "kills": _int(d.get("kills")), "damage": _int(d.get("damage")),
		"time": _number(d.get("time"), true), "difficulty": _number(d.get("difficulty"), true)}


## Whether run `a` went better than run `b`: a win over a loss, then more planets, then more killed.
static func better(a: Dictionary, b: Dictionary) -> bool:
	if b.is_empty():
		return true
	for key: String in ["won", "planets", "kills"]:
		var mine := int(a.get(key, 0))
		var theirs := int(b.get(key, 0))
		if mine != theirs:
			return mine > theirs
	return false


static func _character(id: String) -> Dictionary:
	if not data.characters.has(id):
		data.characters[id] = {"runs": 0, "wins": 0}
	return data.characters[id]


## The name and the character chosen last; "" leaves one as it is.
static func set_choice(player_name: String, character: String) -> void:
	if read_only or newer:
		return
	_reload()
	var changed := false
	if player_name != "" and data.name != player_name:
		data.name = player_name
		changed = true
	if character != "" and data.character != character:
		data.character = character
		changed = true
	if changed:
		save()


## The card packs chosen last: `off` are those the player leaves out for themself. A pack no mod registers now keeps
## the choice made about it: its mod may only be switched off for a while. Where nothing is saved (a bot, a profile of a
## newer version) the choice still holds until the game is closed.
static func set_packs_off(off: Array) -> void:
	if not read_only and not newer:
		_reload()
	var next: Array = data.packs_off.filter(func(id: String) -> bool: return not Content.packs.has(id))
	for id: String in off:
		if id not in next:
			next.append(id)
	next.sort()
	if next != data.packs_off:
		data.packs_off = next
		save()


## Puts what the server said happened (RunJournal) into the journal. Returns the records found by it: of the records
## with one deed, each time it happens finds the next.
static func add_journal(deeds: Array) -> Array[String]:
	var found: Array[String] = []
	if read_only or newer:
		return found
	_reload()
	var journal: Dictionary = data.journal
	var changed := false
	var records := Journal.records()
	for deed: Variant in deeds:
		if not deed is String or deed == "" or (deed as String).length() > MAX_DEED_LENGTH:
			continue
		if not journal.deeds.has(deed) and journal.deeds.size() < MAX_DEEDS:
			journal.deeds[deed] = 1
			changed = true
		for def in records:
			if def.found_by == deed and not journal.records.has(def.id):
				journal.records[def.id] = int(Time.get_unix_time_from_system())
				found.append(def.id)
				changed = true
				break
	if changed:
		save()
	return found


## The starting kit and the skin the player wears as `character`; "" for the usual ones.
static func set_loadout(character: String, kit: String, skin: String) -> void:
	if read_only or newer or character == "":
		return
	_reload()
	var chosen := {}
	if kit != "":
		chosen["kit"] = kit
	if skin != "":
		chosen["skin"] = skin
	if chosen == _dict(data.loadout.get(character)):
		return
	if chosen.is_empty():
		data.loadout.erase(character)
	else:
		data.loadout[character] = chosen
	save()


## A copy, for reading.
static func snapshot() -> Dictionary:
	return data.duplicate(true)


static func mod_data(mod_id: String) -> Dictionary:
	return _dict(data.mods.get(mod_id)).duplicate(true)


## Stores a mod's own data (JSON types only, numbers come back as floats after a restart). False if it
## cannot be stored: not JSON, too large, or the profile is read-only.
static func set_mod_data(mod_id: String, value: Dictionary) -> bool:
	if not _is_json(value, 0) or JSON.stringify(value).length() > MOD_DATA_LIMIT:
		return false
	if read_only or newer:
		return false
	_reload()
	data.mods[mod_id] = value.duplicate(true)
	return save()


static func _is_json(v: Variant, depth: int) -> bool:
	if depth > 16:
		return false
	match typeof(v):
		TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_STRING:
			return true
		TYPE_FLOAT:
			return is_finite(v)
		TYPE_ARRAY:
			return v.all(func(e: Variant) -> bool: return _is_json(e, depth + 1))
		TYPE_DICTIONARY:
			return v.keys().all(func(k: Variant) -> bool: return k is String and _is_json(v[k], depth + 1))
	return false


static func _dict(v: Variant) -> Dictionary:
	return v if v is Dictionary else {}


static func _array(v: Variant) -> Array:
	return v if v is Array else []


static func _int(v: Variant) -> int:
	return int(_number(v, false))


## A count or a time from the file or a record: never negative, never NaN.
static func _number(v: Variant, fraction: bool) -> Variant:
	var f := 0.0
	if (v is int or v is float) and is_finite(float(v)):
		f = maxf(float(v), 0.0)
	return f if fraction else int(f)
