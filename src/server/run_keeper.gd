class_name RunKeeper
extends RefCounted
## Server: keeps the run on disk so that it can be gone on with (RunSave). It saves at one safe point, the arrival on a
## planet: at the run's first tick and as everybody has built the next one. A player who enters later and plays is added
## to that arrival as they are on entering. The run's end, in death or victory, removes the save: it cannot undo one.
## Going on starts the planet of the save over.
##
## One file, one run. A newer run that takes the file over is left alone.
##
## Mods keep their own part through the hooks "run.save" and "run.load".

## After the mods' own handlers of the same hooks: they have set up the planet.
const LATE := 1000

var world: World
## Where the run is saved; "" saves nothing.
var path := ""
## The run was read from the save and has not ended.
var resuming := false
## The last arrival as RunSave writes it; {} before the first one.
var _arrival: Dictionary = {}
## This process has written or read the file for the run in hand.
var _holds := false
## Another run has taken the file, or somebody removed it: this one is not saved any more.
var _lost := false
## The save the run goes on from.
var _loaded: Dictionary = {}


func _init(p_world: World) -> void:
	world = p_world
	Hooks.on("run.started", _on_started, LATE)
	Hooks.on("level.changed", _on_arrived, LATE)
	Hooks.on("player.joined", _on_joined, LATE)


## A new run begins here: the save of the one before is gone, if it is still this one's.
func forget_run() -> void:
	remove()
	resuming = false
	_loaded = {}
	_arrival = {}
	_holds = false
	_lost = false


## The run is over, won or lost.
func remove() -> void:
	if path != "" and _holds and not _lost and RunSave.run_of(path) == world.stats.run_id:
		RunSave.remove(path)
		print("[server] the saved run is removed")
	resuming = false
	_arrival = {}


# --- Saving ------------------------------------------------------------------

func _on_started(ctx: Dictionary) -> void:
	if ctx.world != world:
		return
	if resuming:
		# The mods have just forgotten the last run; now they get this one's back. The objectives first: a mod's own
		# handler of "run.load" may say otherwise.
		world.objectives.restore(_loaded.get("objectives", {}))
		Hooks.emit("run.load", {"world": world, "data": (_loaded.mod_data as Dictionary).duplicate(true)})
		return
	_take()


func _on_arrived(ctx: Dictionary) -> void:
	if ctx.world == world and not world.run_over:
		_take()


## Somebody new who plays is part of the arrival from now on; a latecomer who only watches is not.
func _on_joined(ctx: Dictionary) -> void:
	if ctx.world != world or ctx.returning or _arrival.is_empty() or world.run_over:
		return
	var p: Player = world.players.get(ctx.player.id)
	if p == null or not p.alive or _arrival.players.has(p.player_name) or _arrival.players.size() >= RunSave.MAX_PLAYERS:
		return
	_arrival.players[p.player_name] = player_entry(p.save_state())
	_arrival.party = maxi(int(_arrival.get("party", 1)), mini(world.objects.dealt_for(), RunSave.MAX_PLAYERS))
	_arrival.purses.merge(world.currencies.state([p.player_name]), true)
	_write()


func _take() -> void:
	if path == "" or _lost:
		return
	_arrival = gather()
	if _arrival.players.is_empty():
		_arrival = {}
		return
	_write()


## The run as it stands, as the save holds it.
func gather() -> Dictionary:
	var info := world.stages.info
	var players := {}
	for p: Player in world.players.values():
		players[p.player_name] = player_entry(p.save_state())
	for pname: String in world.saved_players:
		if players.size() < RunSave.MAX_PLAYERS and not players.has(pname):
			players[pname] = player_entry(world.saved_players[pname])
	var data := RunSave.plain_copy(info.get("data", {}))
	# The records of those in the save: a long-lived server has seen more names than a file holds.
	var stats := world.stats.state()
	var facts := world.stats.facts.state()
	for records: Dictionary in [stats, facts]:
		for pname: String in records.keys():
			if not players.has(pname):
				records.erase(pname)
	return {"format": RunSave.FORMAT, "version": RunSave.VERSION, "run_id": world.stats.run_id,
		"saved_at": int(Time.get_unix_time_from_system()), "mods": RunSave.mods_here(), "seed": world.run_seed,
		"level": {"seed": int(info.seed), "stage": int(info.stage), "cleared": world.journey.cleared,
			"planet": str(info.planet), "mood": str(info.get("mood", "")), "data": data.value if data.ok else {}, "mode": str(info.mode),
			"options": RunOptions.state()},
		"objects_rng": str(world.objects_rng), "party": mini(world.objects.dealt_for(), RunSave.MAX_PLAYERS),
		"time": world.run_time, "difficulty": world.difficulty,
		"floor": world.difficulty_floor, "growth": world.growth_ahead,
		"settings": {"friendly_fire": world.friendly_fire, "max_players": Net.player_limit if Net.player_limit > 0
			else MatchSettings.MAX_PLAYERS, "max_enemies": world.director.max_enemies},
		"alarms": world.director.alarms.raised.duplicate(), "players": players,
		"purses": world.currencies.state(players.keys()), "objectives": world.objectives.state(),
		"stats": stats, "facts": facts, "mod_data": _mod_data()}


## The part of Player.save_state that outlives the planet it was taken on.
static func player_entry(state: Dictionary) -> Dictionary:
	# A killing blow or a barrier that just ran out may have left a number below zero.
	var above := func(v: float) -> float: return maxf(v, 0.0)
	return {"character": state.character, "items": state.items.duplicate(), "gold": above.call(state.gold),
		# A revival that waits for the next planet holds "all of it".
		"hp": clampf(state.hp, 0.0, RunSave.FULL_HEALTH), "mana": clampf(state.mana, 0.0, RunSave.FULL_HEALTH),
		"alive": state.alive, "waiting": state.waiting, "own_size": state.get("own_size", 1.0),
		"own_time": state.get("own_time", 1.0), "barrier": state.barrier.map(above),
		"barrier_time": state.barrier_time.map(above),
		"packs_off": state.get("packs_off", []).duplicate(), "hero_level": state.get("hero_level", 1),
		"xp": above.call(state.get("xp", 0.0)), "choices": state.get("choices", 0),
		"raised": state.get("raised", {}).duplicate(true), "owed": state.get("owed", {}).duplicate(),
		"owed_stage": state.get("owed_stage", 0), "star_offer": state.get("star_offer", []).duplicate(),
		"star_change": state.get("star_change", []).duplicate(),
		"planet_levels": state.get("planet_levels", 0), "planet_stage": state.get("planet_stage", 0),
		"bought": state.get("bought", {}).duplicate()}


## What the mods want kept, mod by mod: one that hands over something else than plain values loses its own only.
func _mod_data() -> Dictionary:
	var ctx := {"world": world, "data": {}}
	Hooks.emit("run.save", ctx)
	var out := {}
	# One allowance for all of them, as the reader of the file has.
	var budget := [RunSave.MAX_VALUES]
	for id: Variant in ctx.data:
		var copy := RunSave.plain_copy(ctx.data[id], budget)
		if copy.ok and (id is String or id is StringName):
			out[str(id)] = copy.value
		else:
			Mods.report("%s: \"run.save\" takes plain values only, and not too many; nothing of this mod is saved" % id)
	return out


func _write() -> void:
	var there := RunSave.run_of(path)
	if _holds:
		# A newer run has the file, or this run's save was removed: writing would take it back or bring a dead run back.
		if there != str(_arrival.run_id):
			_lost = true
			print("[server] the saved run is no longer this one: it is not saved any more")
			return
	elif RunSave.exists(path) and there != str(_arrival.run_id):
		# Kept, in case it was started over by mistake.
		DirAccess.rename_absolute(path, path + ".old")
	if not RunSave.write(path, _arrival):
		printerr("[server] cannot save the run to %s" % path)
		return
	_holds = true
	print("[server] the run is saved: stage %d, %d players" % [int(_arrival.level.stage) + 1, _arrival.players.size()])


# --- Going on ----------------------------------------------------------------

## Whether everything a save names is here: "" or what is wrong. The mods are compared first, so that a mod that is
## missing is not called a broken file. What a mod removed, and what a newer version of a mod no longer has (save_from),
## is taken out of the save instead (SaveContent); its players are looked at only after "run.migrate", in restore().
static func unfit(save: Dictionary) -> String:
	var here := RunSave.mods_here()
	if not RunSave.mods_match(save.mods, here, true):
		return "mods"
	var migrated := not RunSave.migrations(save.mods, here).is_empty()
	SaveContent.clean_level(save, migrated)
	var level: Dictionary = save.level
	var options: Dictionary = level.options
	if not Content.modes.has(level.mode) or (level.planet != "" and not Content.planets.has(level.planet)) \
			or not (options.difficulty == RunOptions.NORMAL or Content.difficulties.has(options.difficulty)) \
			or not options.modifiers.all(func(id: String) -> bool: return Content.modifiers.has(id)) \
			or not save.alarms.all(func(id: String) -> bool: return Content.alarms.has(id)) \
			or not (migrated or SaveContent.players_fit(save)):
		return "broken"
	return ""


## Lets the mods that changed since the save was made bring their part of it up to date ("run.migrate"), then takes out
## what names content that is not there.
func _migrate(save: Dictionary) -> void:
	var migrations := RunSave.migrations(save.mods, RunSave.mods_here())
	var data: Dictionary = save.get("mod_data", {})
	for m: Array in migrations:
		var ctx := {"world": world, "mod": m[0], "from": m[1], "to": m[2], "save": save,
			"data": (data[m[0]] as Variant) if data.has(m[0]) else {}}
		Hooks.emit("run.migrate", ctx)
		var copy := RunSave.plain_copy(ctx.data)
		if not copy.ok:
			Mods.report("%s: \"run.migrate\" takes plain values only; what was saved stays as it was" % m[0])
		elif data.has(m[0]) or not (copy.value is Dictionary and (copy.value as Dictionary).is_empty()):
			data[m[0]] = copy.value
		print("[server] the saved run goes from %s %s to %s" % m)
	save.mod_data = data
	SaveContent.clean_players(save, not migrations.is_empty())


## The level of a save, as Stages.info.
static func level_info(save: Dictionary) -> Dictionary:
	var level: Dictionary = save.level
	# A save that names none, or one no mod has now, takes the seed's own.
	var mood := str(level.get("mood", ""))
	if PlanetMoodDef.named(level.planet, mood) == null:
		mood = PlanetMoodDef.pick(level.planet, level.seed)
	return {"n": 1, "seed": level.seed, "run": int(save.get("seed", 0)), "stage": level.stage, "cleared": level.cleared, "planet": level.planet, "mood": mood,
		"data": level.data.duplicate(true), "mode": level.mode, "time": save.time,
		"options": RunOptions.clean(level.options)}


## Puts the run of `save` (fit: unfit() said nothing) into a world that has built its level and placed its objects.
## Its players are those who have left and not come back yet, so each gets their own back on entering.
func restore(save: Dictionary) -> void:
	_migrate(save)
	_loaded = save
	_arrival = save.duplicate(true)
	resuming = true
	_holds = true
	_lost = false
	world.run_time = save.time
	world.difficulty = save.difficulty
	world.difficulty_floor = save.floor
	world.growth_ahead = save.growth
	world.journey.cleared = save.level.cleared
	world.director.alarms.raised.assign(save.alarms)
	for pname: String in save.players:
		var state: Dictionary = save.players[pname].duplicate(true)
		# The run goes on from an arrival, where nothing is bought yet; a save from before prices were set for a planet
		# holds the count of the whole run.
		state.bought = {}
		state.merge({"position": world.level.player_spawn_point(world.rng), "velocity": Vector3.ZERO, "yaw": 0.0,
			"pitch": 0.0, "motor": PlayerMotor.new_state()})
		world.saved_players[pname] = state
	world.currencies.restore(save.get("purses", {}))
	world.stats.restore(save.run_id, save.stats)
	world.stats.facts.restore(save.facts)
	print("[server] going on with the run: stage %d at %.0fs, %d players saved" % [
		int(save.level.stage) + 1, save.time, save.players.size()])


## The settings of the save that belong to the run, for MatchSettings.merge.
func run_settings() -> Dictionary:
	if _loaded.is_empty():
		return {}
	return {"mode": _loaded.level.mode, "difficulty": _loaded.level.options.difficulty,
		"modifiers": _loaded.level.options.modifiers, "packs_off": _loaded.level.options.packs_off,
		"friendly_fire": _loaded.settings.friendly_fire}
