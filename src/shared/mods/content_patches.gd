class_name ContentPatches
## Changes mods make to definitions that are already there (ModApi.patch and ModApi.remove). Nothing is changed at once:
## the changes are queued and applied when every mod has registered, mod by mod in load order, on both sides. So a patch
## sees what the mods registered, whoever stands where in the list, and a mod that runs again (ModDev) does not apply
## its changes twice: every change is undone first (undo), then all of them are applied anew (apply).
##
## What was changed is kept as it was: the same object is put back in order, so whoever holds a reference to it sees the
## original again.

## Kind (as the log names it) -> the registry of Content.
const KINDS := {
	"stat": "stats", "rarity": "rarities", "pack": "packs", "item": "items", "enemy": "enemies", "effect": "effects",
	"ability": "abilities", "character": "characters", "projectile": "projectiles", "sound": "sounds",
	"enemy attack": "enemy_attacks", "attack shape": "attack_shapes", "alarm": "alarms", "camp": "camps",
	"elite": "elites", "music": "music", "ambience": "ambiences", "ambient life": "ambient_life", "planet": "planets",
	"weather": "weathers", "ground mark": "ground_marks", "mode": "modes", "team": "teams", "difficulty": "difficulties",
	"modifier": "modifiers", "achievement": "achievements", "kit": "kits", "skin": "skins", "record": "records",
	"place": "places", "command": "commands", "hint": "hints", "action": "actions", "damage type": "damage_types",
	"currency": "currencies", "threat stage": "threats", "ping kind": "ping_kinds", "phrase": "phrases",
	"level piece": "level_pieces", "effect look": "vfx", "look": "looks", "animation": "animations", "map object": "map_objects",
	"entity": "entities", "ending": "endings",
}
## Kinds that may be taken away: the game copes with their absence. Not: what the game's own code names (stats, ping
## kinds), what travels over the network by its place in the list (abilities, effects) and what definitions of other
## kinds cannot do without (rarities, projectiles, enemy attacks, damage types): patch those instead.
const REMOVABLE := ["pack", "item", "enemy", "elite", "map object", "planet", "camp", "alarm", "character", "kit",
	"skin", "achievement", "record", "place", "mode", "difficulty", "modifier", "sound", "music", "ambience",
	"ambient life", "weather", "ground mark", "effect look", "look", "animation", "hint", "phrase", "command", "threat stage",
	"entity", "ending"]
## Of those, the ones that only change looks and sounds: a client mod may take them away too. The rest has to be the same
## for server and clients, so only a mod of both sides may.
const PRESENTATION := ["sound", "music", "ambience", "ambient life", "ground mark", "effect look", "animation", "hint",
	"threat stage", "ending"]
## Modes the game falls back on.
const KEPT_MODES := [GameModeDef.STORY, GameModeDef.TRIAL]


## A definition held inside another one (AbilityDef.weapon), as it was.
class Nested:
	var object: Object
	var fields: Dictionary


## Mod id -> [{"op": "patch" or "remove", "kind", "target", "fn"}], in the order asked for.
static var ops: Dictionary = {}
## [kind, id, mod it was of, mod that changed it, the fields it changed ("" for a removal)], in the order applied.
static var changes: Array = []
## Kind -> {id: mod that removed it}.
static var removed: Dictionary = {}
## The changes are in the registries; asking for more now does nothing.
static var applied := false
## Definition -> its fields before the first change.
static var _kept: Dictionary = {}
## Kind -> the registry's ids in their order, before the first removal from it.
static var _order: Dictionary = {}
## Kind -> {id: definition} taken out.
static var _taken: Dictionary = {}


static func clear() -> void:
	ops.clear()
	_forget()


static func _forget() -> void:
	changes.clear()
	removed.clear()
	_kept.clear()
	_order.clear()
	_taken.clear()
	applied = false


## ModDev: what the mod `mod_id` asked for, gone; it asks again as it runs again.
static func drop(mod_id: String) -> void:
	ops.erase(mod_id)


## Queues one change. `info` is the asking mod's; `target` an id, "*" or func(def) -> bool.
static func queue(info: ModInfo, op: String, kind: String, target: Variant, fn: Callable = Callable()) -> void:
	var what := "api.%s(\"%s\")" % [op, kind]
	var known := kind.replace("_", " ").to_lower()
	if not KINDS.has(known):
		Mods.report("%s: %s: unknown kind \"%s\"%s" % [info.id, what, kind, ModCheck.hint(known, KINDS.keys())])
		return
	if not (target is String or target is Callable):
		Mods.report("%s: %s: takes an id, \"*\" or func(def) -> bool" % [info.id, what])
		return
	if target is String:
		target = FormerIds.hero(target) if known == "character" else FormerIds.today(target)
	if target is Callable and not ModLint.takes(target, 1):
		Mods.report("%s: %s: the filter takes one argument, the definition" % [info.id, what])
		return
	if op == "patch" and not (fn.is_valid() and ModLint.takes(fn, 1)):
		Mods.report("%s: %s: takes func(def)" % [info.id, what])
		return
	if op == "remove":
		if known not in REMOVABLE:
			Mods.report("%s: %s: a %s cannot be removed, patch it instead" % [info.id, what, known])
			return
		if info.side != "both" and not (info.side == "client" and known in PRESENTATION):
			Mods.report("%s: %s: only a mod of side \"both\" may remove this kind, or server and clients would differ"
				% [info.id, what])
			return
	if applied:
		Mods.report("%s: %s: too late, call it from _mod_init" % [info.id, what])
		return
	var list: Array = ops.get_or_add(info.id, [])
	list.append({"op": op, "kind": known, "target": target, "fn": fn})


## Applies everything queued, the mods of `order` first and as they stand there.
static func apply(order: Array) -> void:
	if applied:
		return
	applied = true
	var mods: Array = order.filter(func(id: String) -> bool: return ops.has(id))
	mods.append_array(ops.keys().filter(func(id: String) -> bool: return id not in mods))
	for mod_id: String in mods:
		for op: Dictionary in ops[mod_id]:
			_run(mod_id, op)
	_tidy()
	_log()


## One line for each mod's change of one kind, with every definition it touched: "*" may touch hundreds.
static func _log() -> void:
	var lines := {}  # [kind, owner, by, fields] -> ids
	for change: Array in changes:
		if change[2] != change[3]:
			var ids: Array = lines.get_or_add([change[0], change[2], change[3], change[4]], [])
			if change[1] not in ids:
				ids.append(change[1])
	for key: Array in lines:
		var what := "%s %s from %s" % [key[0], ", ".join(lines[key]), key[1]]
		if key[3] == "":
			print("[content] %s removed by %s" % [what, key[2]])
		else:
			print("[content] %s changed by %s: %s" % [what, key[2], key[3]])


## Puts every definition back as it was registered.
static func undo() -> void:
	for def: Object in _kept:
		_restore(def, _kept[def])
	for kind: String in _order:
		var registry: Dictionary = Content.get(KINDS[kind])
		var all := registry.duplicate()
		all.merge(_taken.get(kind, {}))
		registry.clear()
		for id: Variant in _order[kind]:
			if all.has(id):
				registry[id] = all[id]
				all.erase(id)
		registry.merge(all)
	_forget()
	_after_change()


## " (changed by x, y)" for "kind id" that other mods changed, "" otherwise: a problem in it may be theirs.
static func blame(what: String) -> String:
	var who: PackedStringArray = []
	for change: Array in changes:
		if change[2] != change[3] and change[3] not in who and what == "%s %s" % [change[0], change[1]]:
			who.append(change[3])
	return " (changed by %s)" % ", ".join(who) if not who.is_empty() else ""


## Whether a mod removed this definition.
static func is_gone(kind: String, id: String) -> bool:
	return removed.has(kind) and (removed[kind] as Dictionary).has(id)


static func _run(mod_id: String, op: Dictionary) -> void:
	var kind: String = op.kind
	var registry: Dictionary = Content.get(KINDS[kind])
	var target: Variant = op.target
	var ids: Array = []
	if target is Callable:
		if not (target as Callable).is_valid():
			return
		for id: Variant in registry:
			if (target as Callable).call(registry[id]) == true:
				ids.append(id)
	elif target == "*":
		ids = registry.keys()
	elif registry.has(target):
		ids = [target]
	elif is_gone(kind, target):
		Mods.report("%s: api.%s(\"%s\", \"%s\"): the mod %s removed it" % [mod_id, op.op, kind, target,
			removed[kind][target]])
	else:
		Mods.report("%s: api.%s(\"%s\"): unknown %s \"%s\"%s" % [mod_id, op.op, kind, kind, target,
			ModCheck.hint(target, registry.keys())])
	for id: String in ids:
		if op.op == "remove":
			_remove(mod_id, kind, id)
		elif (op.fn as Callable).is_valid() and registry.has(id):
			_patch(mod_id, kind, id, op.fn)


static func _patch(mod_id: String, kind: String, id: String, fn: Callable) -> void:
	var def: Object = Content.get(KINDS[kind])[id]
	var before := _snapshot(def)
	fn.call(def)
	for fixed: String in ["id", "mod_id"]:
		if before.has(fixed) and def.get(fixed) != before[fixed]:
			Mods.report("%s: api.patch(\"%s\", \"%s\"): \"%s\" cannot be changed" % [mod_id, kind, id, fixed])
			def.set(fixed, before[fixed])
	_record(mod_id, kind, id, def, before)


## Notes what `def` differs in from `before`, and keeps `before` if it is the first change.
static func _record(mod_id: String, kind: String, id: String, def: Object, before: Dictionary) -> void:
	var fields: PackedStringArray = []
	var now := _snapshot(def)
	for name: String in now:
		if not _same(before[name], now[name]):
			fields.append(name)
	if fields.is_empty():
		return
	if not _kept.has(def):
		_kept[def] = before
	var owner := str(def.get("mod_id"))
	changes.append([kind, id, owner, mod_id, ", ".join(fields)])


static func _remove(mod_id: String, kind: String, id: String) -> void:
	var registry: Dictionary = Content.get(KINDS[kind])
	if not registry.has(id):
		return
	if kind == "mode" and id in KEPT_MODES:
		Mods.report("%s: api.remove(\"mode\", \"%s\"): the game falls back on it, it stays" % [mod_id, id])
		return
	if kind == "character" and registry.size() == 1:
		Mods.report("%s: api.remove(\"character\", \"%s\"): the last character stays" % [mod_id, id])
		return
	if not _order.has(kind):
		_order[kind] = registry.keys()
		_taken[kind] = {}
	var def: Object = registry[id]
	_taken[kind][id] = def
	registry.erase(id)
	(removed.get_or_add(kind, {}) as Dictionary)[id] = mod_id
	var owner := str(def.get("mod_id"))
	changes.append([kind, id, owner, mod_id, ""])


# --- What still names a removed definition ------------------------------------

## Definitions that name something removed are changed so that nothing looks for it: noted like any change, by the mod
## that removed it.
static func _tidy() -> void:
	if not removed.is_empty():
		for def: CharacterDef in Content.characters.values():
			_erase_keys("character", def, "items", "item")
		for def: EliteDef in Content.elites.values():
			_erase_keys("elite", def, "items", "item")
		for def: KitDef in Content.kits.values():
			if is_gone("character", def.character):
				_remove(removed.character[def.character], "kit", def.id)
			else:
				_erase_keys("kit", def, "items", "item")
		for def: SkinDef in Content.skins.values():
			if is_gone("character", def.character):
				_remove(removed.character[def.character], "skin", def.id)
		_tidy_packs()
		_tidy_planets()
		_tidy_enemies()
		for def: CampDef in Content.camps.values():
			if is_gone("map object", def.cache):
				_edit(removed["map object"][def.cache], "camp", def, func() -> void: def.cache = "")
		for def: GameModeDef in Content.modes.values():
			if is_gone("planet", def.planet):
				_edit(removed.planet[def.planet], "mode", def, func() -> void: def.planet = "")
	if not changes.is_empty():
		_after_change()


## The cards of a pack that is gone stay defined, so that whoever starts with one still has it, but are no longer given.
static func _tidy_packs() -> void:
	for def: ItemDef in Content.items.values():
		if is_gone("pack", def.pack) and (def.chest_allowed or def.enemy_allowed or def.duplicates != ""):
			_edit(removed.pack[def.pack], "item", def, func() -> void:
				def.chest_allowed = false
				def.enemy_allowed = false
				def.duplicates = "")


## The boss of a planet that is gone stays that planet's: it must not come to another one as nobody's (BossFight.bosses).
static func _tidy_planets() -> void:
	var claimed: Array = []
	for def: PlanetDef in Content.planets.values():
		claimed.append_array(def.bosses)
	for planet_id: String in removed.get("planet", {}):
		for boss_id: String in (_taken.planet[planet_id] as PlanetDef).bosses:
			var def: EnemyDef = Content.enemies.get(boss_id)
			if def and boss_id not in claimed and not def.boss.is_empty():
				_edit(removed.planet[planet_id], "enemy", def, func() -> void:
					var boss: Dictionary = def.boss.duplicate()
					boss["planets"] = (boss.get("planets", []) as Array) + [planet_id]
					def.boss = boss)


static func _tidy_enemies() -> void:
	if not removed.has("enemy"):
		return
	for def: CampDef in Content.camps.values():
		var had := def.guards.size()
		_erase_keys("camp", def, "guards", "enemy")
		if is_gone("enemy", def.core):
			_edit(removed.enemy[def.core], "camp", def, func() -> void: def.core = "")
		var squad: Variant = def.reinforce.get("squad")
		if squad is Dictionary and (squad as Dictionary).keys().any(func(id: String) -> bool: return is_gone("enemy", id)):
			_edit(_who("enemy", (squad as Dictionary).keys()), "camp", def, func() -> void:
				var left: Dictionary = def.reinforce.duplicate(true)
				for id: String in (left.squad as Dictionary).keys():
					if is_gone("enemy", id):
						left.squad.erase(id)
				def.reinforce = left)
		# Nobody is left to guard it: the camp would be beaten as it is placed, and its cache given away.
		if had > 0 and def.guards.is_empty() and def.core == "":
			_remove(changes.back()[3], "camp", def.id)
	for def: AlarmDef in Content.alarms.values():
		_erase_keys("alarm", def, "weights", "enemy")
		_erase_keys("alarm", def, "squad", "enemy")


## Takes the removed ids of `kind` out of the dictionary `def.field`, whose keys are ids.
static func _erase_keys(of: String, def: Object, field: String, kind: String) -> void:
	var dict: Dictionary = def.get(field)
	var gone := dict.keys().filter(func(id: Variant) -> bool: return is_gone(kind, str(id)))
	if gone.is_empty():
		return
	_edit(removed[kind][str(gone[0])], of, def, func() -> void:
		var left := dict.duplicate()
		for id: Variant in gone:
			left.erase(id)
		def.set(field, left))


static func _who(kind: String, ids: Array) -> String:
	for id: String in ids:
		if is_gone(kind, id):
			return removed[kind][id]
	return ""


static func _edit(mod_id: String, kind: String, def: Object, change: Callable) -> void:
	var before := _snapshot(def)
	change.call()
	_record(mod_id, kind, str(def.get("id")), def, before)


## What is worked out from the definitions, worked out anew.
static func _after_change() -> void:
	Content.shared_actions.clear()
	for def: ActionDef in Content.actions.values():
		if def.shared:
			Content.shared_actions.append(def.id)
	Content.shared_actions.sort()
	PieceSolid.forget()


# --- Keeping a definition as it was -------------------------------------------

static func _snapshot(def: Object) -> Dictionary:
	var out := {}
	for property: Dictionary in def.get_property_list():
		if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			out[property.name] = _copy(def.get(property.name))
	return out


static func _restore(def: Object, fields: Dictionary) -> void:
	for name: String in fields:
		var value: Variant = fields[name]
		if value is Nested:
			_restore((value as Nested).object, (value as Nested).fields)
			def.set(name, (value as Nested).object)
		else:
			def.set(name, _copy(value))


## Lists and dictionaries are copied all the way down; the game's definitions held inside are kept with their fields; any
## other object is only referred to.
static func _copy(v: Variant) -> Variant:
	if v is Dictionary:
		var out: Dictionary = (v as Dictionary).duplicate()
		for key: Variant in out:
			out[key] = _copy(out[key])
		return out
	if v is Array:
		var out: Array = (v as Array).duplicate()
		for i in out.size():
			out[i] = _copy(out[i])
		return out
	if typeof(v) >= TYPE_PACKED_BYTE_ARRAY:
		return v.duplicate()
	if v is Object and not v is Nested and (v as Object).get_script() \
			and ((v as Object).get_script() as Script).resource_path.begins_with("res://src/shared/defs/"):
		var nested := Nested.new()
		nested.object = v
		nested.fields = _snapshot(v)
		return nested
	return v


static func _same(a: Variant, b: Variant) -> bool:
	if typeof(a) != typeof(b):
		return false
	if a is Dictionary:
		if (a as Dictionary).size() != (b as Dictionary).size():
			return false
		for key: Variant in a:
			if not (b as Dictionary).has(key) or not _same(a[key], b[key]):
				return false
		return true
	if a is Array:
		if (a as Array).size() != (b as Array).size():
			return false
		for i in (a as Array).size():
			if not _same(a[i], b[i]):
				return false
		return true
	if a is Nested:
		return (a as Nested).object == (b as Nested).object and _same((a as Nested).fields, (b as Nested).fields)
	return a == b  # gdlint: ignore=max-returns
