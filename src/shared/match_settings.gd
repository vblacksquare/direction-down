class_name MatchSettings
extends RefCounted
## The server's settings of a match: player limit, friendly fire and enemy limit.
##
## And the game mode, the difficulty, the modifiers and the packs of cards left out (RunOptions). A dedicated server takes them from the "settings" object of its config file (server.cfg) and from
## --max-players=N, --max-enemies=N and --friendly-fire[=false], --mode=ID, --difficulty=ID, --modifiers=ID,ID, --packs-off=ID,ID and --continue,
## which win over the file. A local server's host
## changes them in the lobby, all but the packs left out, which only the start of the server sets.
## Mods may change them through the "server.settings" hook.

const MIN_PLAYERS := 1
const MAX_PLAYERS := 64
const MAX_ENEMIES := 1000

var max_players := 8
var friendly_fire := false
var max_enemies := 300
## GameModeDef id.
var mode := GameModeDef.STORY
## DifficultyDef id and ModifierDef ids.
var difficulty := RunOptions.NORMAL
var modifiers: Array[String] = []
## PackDef ids this server leaves out for everybody, in every mode.
var packs_off: Array[String] = []
## Milliseconds a server tick may take before the server eases off (LoadControl); 0: never. Fixed at the start:
## the lobby does not show or change it.
var tick_budget_ms := LoadControl.DEFAULT_BUDGET_MS
## The most cores a tick may be shared among (ServerCores); 0: as many as help. Fixed at the start like the budget.
var cores := 0
## What the server calls itself to those who look for one ("server_name", --server-name=NAME); "": by its host's name.
var server_name := ""
## Whether it answers them at all ("announce": false, --no-announce). Both only at the start.
var announce := true
## Go on with the saved run if there is one (RunSave): --continue, or "continue" among the settings of the config file.
## Fixed at the start like the budget.
var continue_run := false


## Takes over the known keys of `values` that have a fitting type, within their limits; the rest is ignored
## (the values come from a file or the network).
func merge(values: Dictionary) -> void:
	var players: Variant = values.get("max_players")
	if players is int or players is float:
		max_players = clampi(int(players), MIN_PLAYERS, MAX_PLAYERS)
	var enemies: Variant = values.get("max_enemies")
	if enemies is int or enemies is float:
		max_enemies = clampi(int(enemies), 0, MAX_ENEMIES)
	var fire: Variant = values.get("friendly_fire")
	if fire is bool:
		friendly_fire = fire
	if values.get("mode") is String and Content.modes.has(values.mode):
		mode = values.mode
	if values.get("difficulty") is String and Content.difficulties.has(values.difficulty):
		difficulty = values.difficulty
	if values.get("modifiers") is Array:
		modifiers = RunOptions.clean(values).modifiers
	if values.get("packs_off") is Array:
		packs_off = RunOptions.clean(values).packs_off


func to_dict() -> Dictionary:
	return {"max_players": max_players, "friendly_fire": friendly_fire, "max_enemies": max_enemies,
		"mode": mode, "difficulty": difficulty, "modifiers": modifiers.duplicate(),
		"packs_off": packs_off.duplicate()}


## What the run is played with (RunOptions.select): a mode that takes no modifiers, such as a chapter of the story, has
## none, whatever was chosen. The choice itself stays for the next trial.
func run_options() -> Dictionary:
	return {"difficulty": difficulty, "packs_off": packs_off.duplicate(),
		"modifiers": modifiers.duplicate() if GameModeDef.takes_modifiers(mode) else []}


## Lets mods have their say ("server.settings").
func apply_hooks() -> void:
	merge(Hooks.emit("server.settings", to_dict()))


## The config file (if it has "settings"), then the command line.
func load_from(config_path: String, args: Dictionary) -> void:
	if FileAccess.file_exists(config_path):
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(config_path))
		if data is Dictionary and data.get("settings") is Dictionary:
			merge(data.settings)
			var budget: Variant = data.settings.get("tick_budget_ms")
			if budget is int or budget is float:
				tick_budget_ms = maxf(float(budget), 0.0)
			var most: Variant = data.settings.get("cores")
			if most is int or most is float:
				cores = maxi(int(most), 0)
			if data.settings.get("server_name") is String:
				server_name = Chat.clean(data.settings.server_name).left(Discovery.MAX_NAME)
			if data.settings.get("announce") is bool:
				announce = data.settings.announce
			if data.settings.get("continue") is bool:
				continue_run = data.settings.continue
	if args.has("server-name"):
		server_name = Chat.clean(str(args["server-name"])).left(Discovery.MAX_NAME)
	if args.has("no-announce"):
		announce = false
	if args.has("continue"):
		continue_run = str(args.continue) not in ["false", "0", "off"]
	if args.has("tick-budget"):
		tick_budget_ms = maxf(float(args["tick-budget"]), 0.0)
	if args.has("cores"):
		cores = maxi(int(args.cores), 0)
	var values := {}
	for key: String in ["max_players", "max_enemies"]:
		var option := key.replace("_", "-")
		if args.has(option):
			values[key] = int(args[option])
	if args.has("friendly-fire"):
		values["friendly_fire"] = str(args["friendly-fire"]) not in ["false", "0", "off"]
	if args.has("mode"):
		values["mode"] = str(args.mode)
		if not Content.modes.has(values.mode):
			printerr("[server] unknown --mode '%s'" % values.mode)
	if args.has("difficulty"):
		values["difficulty"] = str(args.difficulty)
		if not Content.difficulties.has(values.difficulty):
			printerr("[server] unknown --difficulty '%s'" % values.difficulty)
	if args.has("modifiers"):
		values["modifiers"] = Array(str(args.modifiers).split(",", false))
		for id: String in values.modifiers:
			if not Content.modifiers.has(id):
				printerr("[server] unknown modifier '%s'" % id)
	if args.has("packs-off"):
		values["packs_off"] = Array(str(args["packs-off"]).split(",", false))
		for id: String in values.packs_off:
			if not Content.packs.has(id):
				printerr("[server] unknown pack of cards '%s'" % id)
			elif not (Content.packs[id] as PackDef).optional():
				printerr("[server] the pack of cards '%s' cannot be left out" % id)
	merge(values)
	if not modifiers.is_empty() and not GameModeDef.takes_modifiers(mode):
		print("[server] the mode '%s' takes no modifiers: %s are left out (--mode=%s plays them)" % [
			mode, ",".join(modifiers), GameModeDef.TRIAL])
