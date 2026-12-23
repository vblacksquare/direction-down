class_name ModRequirements
## What a mod needs to run (mod.json): `api`, the version of the mod API it was written for, `requires`, other
## mods with the least version of each, and `load_after`, mods it only wants to come after.
## A mod whose needs are not met is not started: refused with a reason, instead of failing in the middle of a run.

## ModApi.VERSION, which says when it changes. It stands here because this is read before the game's classes are loaded
## (ModSet), and naming ModApi would load them.
const API_VERSION := "1.15"


## `ids` with every mod after the ones it requires or loads after, otherwise in the same order.
## by_id: mod id -> ModInfo. Mods that need each other stay as they are.
static func ordered(ids: Array, by_id: Dictionary) -> Array:
	var out: Array = []
	var visiting: Dictionary = {}
	for id: String in ids:
		_visit(id, ids, by_id, visiting, out)
	return out


static func _visit(id: String, ids: Array, by_id: Dictionary, visiting: Dictionary, out: Array) -> void:
	if id in out or visiting.has(id):
		return
	visiting[id] = true
	var info: ModInfo = by_id[id]
	for before: String in info.requires.keys() + info.load_after:
		if before in ids:
			_visit(before, ids, by_id, visiting, out)
	out.append(id)


## Which of `running` cannot run, and why: mod id -> [translation key, values...], the first reason found.
## `running` are the mods meant to run together; one that is refused takes those that require it along.
## installed: every mod found, by id, to tell a mod that is switched off from one that is not there.
static func problems(running: Array, installed: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var left: Dictionary = {}
	for info: ModInfo in running:
		var reason := api_problem(info)
		if reason.is_empty():
			left[info.id] = info
		else:
			out[info.id] = reason
	var changed := true
	while changed:
		changed = false
		for id: String in left.keys():
			var reason := _missing(left[id], left, installed)
			if not reason.is_empty():
				out[id] = reason
				left.erase(id)
				changed = true
	return out


## Why this game cannot run a mod written for `info.api`, or []. The same major number is needed, and a game that
## has everything the mod may use: at least its minor number. A mod that names no version is let through.
static func api_problem(info: ModInfo) -> Array:
	if info.api == "":
		return []
	var wanted := numbers(info.api)
	var ours := numbers(API_VERSION)
	if wanted[0] < ours[0]:
		return ["MODS_API_OLD", info.api, API_VERSION]
	if compare(info.api, API_VERSION) > 0:
		return ["MODS_API_NEW", info.api, API_VERSION]
	return []


static func _missing(info: ModInfo, running: Dictionary, installed: Dictionary) -> Array:
	for id: String in info.requires:
		var least := str(info.requires[id])
		var found: ModInfo = installed.get(id)
		if found == null:
			return ["MODS_NEEDS_MISSING", id, least]
		if compare(found.version, least) < 0:
			return ["MODS_NEEDS_NEWER", id, least, found.version]
		# Otherwise the server and the clients would disagree on whether the mod runs.
		if found.side != "both" and found.side != info.side:
			return ["MODS_NEEDS_SIDE", id, found.side, info.side]
		if not running.has(id):
			return ["MODS_NEEDS_OFF", id]
	return []


## The reason in English, for the log.
static func describe(reason: Array) -> String:
	match reason[0]:
		"MODS_API_OLD":
			return "written for mod API %s, this game has %s: the mod needs an update" % reason.slice(1)
		"MODS_API_NEW":
			return "written for mod API %s, this game has %s: the game needs an update" % reason.slice(1)
		"MODS_NEEDS_MISSING":
			return "needs the mod %s (%s or newer), which is not installed" % reason.slice(1)
		"MODS_NEEDS_NEWER":
			return "needs the mod %s %s or newer, %s is installed" % reason.slice(1)
		"MODS_NEEDS_SIDE":
			return "needs the mod %s, whose side \"%s\" does not cover \"%s\"" % reason.slice(1)
		"MODS_BROKEN_SCRIPTS":
			return "a script of the game it replaces does not work with this version"
		"MODS_NEEDS_OFF":
			return "needs the mod %s, which does not run" % reason.slice(1)
	return str(reason)


## -1, 0 or 1. Numbers separated by dots, a missing one is 0; "v" in front and a suffix like "-beta" are ignored.
static func compare(a: String, b: String) -> int:
	var x := numbers(a)
	var y := numbers(b)
	for i in 3:
		if x[i] != y[i]:
			return -1 if x[i] < y[i] else 1
	return 0


## The first three numbers of a version.
static func numbers(version: String) -> Array[int]:
	var parts := version.strip_edges().trim_prefix("v").get_slice("-", 0).get_slice("+", 0).split(".")
	var out: Array[int] = []
	for i in 3:
		out.append(int(parts[i]) if i < parts.size() else 0)
	return out
