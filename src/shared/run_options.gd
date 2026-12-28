class_name RunOptions
## What the players chose about the run of this process: the difficulty (DifficultyDef) and the modifiers (ModifierDef).
## Both sides know it before they build the level (Stages.info "options"). Their dials and rules are one source of
## Dials, "options": a client gets the server's numbers like any other dials.
## And the packs of cards this server leaves out for everybody (PackDef): nobody finds a card of theirs, neither in a
## chest nor on an enemy. It is settled as the server starts (MatchSettings); each player also leaves out packs for
## themself (Player.packs_off), which is not the run's and is not kept here. It is what is left out that is kept, so
## that the pack of a mod added later is in.

const NORMAL := "normal"
const SOURCE := "options"

static var difficulty := NORMAL
## Sorted, without repeats, only registered ones.
static var modifiers: Array[String] = []
## Sorted, without repeats, only registered ones that may be left out (PackDef.optional).
static var packs_off: Array[String] = []


## `options` as state() gives them, or parts of it; what is unknown is left out.
static func clean(options: Dictionary) -> Dictionary:
	var wanted := str(options.get("difficulty", NORMAL))
	var chosen: Array[String] = []
	var list: Variant = options.get("modifiers", [])
	if list is Array:
		for id: Variant in list:
			if id is String and Content.modifiers.has(id) and id not in chosen:
				chosen.append(id)
	chosen.sort()
	var off: Array[String] = []
	var left_out: Variant = options.get("packs_off", [])
	if left_out is Array:
		for id: Variant in left_out:
			if id is String and Content.packs.has(id) and (Content.packs[id] as PackDef).optional() and id not in off:
				off.append(id)
	off.sort()
	return {"difficulty": wanted if Content.difficulties.has(wanted) else NORMAL, "modifiers": chosen, "packs_off": off}


static func select(options: Dictionary) -> void:
	var now := clean(options)
	difficulty = now.difficulty
	modifiers = now.modifiers
	packs_off = now.packs_off
	var dials := {}
	var rules := {}
	var known := Dials.limits()
	var known_rules := Dials.rules()
	var chosen: Array = modifier_defs()
	if difficulty_def():
		chosen.push_front(difficulty_def())
	for def: RefCounted in chosen:
		# Two that turn one dial are multiplied; of one rule the last counts.
		for id: String in def.dials:
			if known.has(id):
				dials[id] = float(dials.get(id, 1.0)) * float(def.dials[id])
		for id: String in def.rules:
			if known_rules.has(id):
				rules[id] = float(def.rules[id])
	Dials.set_all(dials, SOURCE)
	Dials.set_all_rules(rules, SOURCE)


## The match is over for this process: the menu's numbers are those of an ordinary run. Their dials and rules go with
## Dials.restore.
static func forget() -> void:
	difficulty = NORMAL
	modifiers = []
	packs_off = []


static func state() -> Dictionary:
	return {"difficulty": difficulty, "modifiers": modifiers.duplicate(), "packs_off": packs_off.duplicate()}


static func has(modifier: String) -> bool:
	return modifier in modifiers


## Whether a modifier of the run leaves out the levels of this item (ModifierDef.no_growth).
static func stunts(root: String) -> bool:
	return modifier_defs().any(func(def: ModifierDef) -> bool: return root in def.no_growth)


## Whether this server has a pack in the run at all; a player may still leave it out (Player.packs_off).
static func has_pack(pack: String) -> bool:
	return pack not in packs_off


## Null if no mod registers difficulties.
static func difficulty_def() -> DifficultyDef:
	return Content.difficulties.get(difficulty)


static func modifier_defs() -> Array:
	return modifiers.map(func(id: String) -> ModifierDef: return Content.modifiers.get(id))\
		.filter(func(def: ModifierDef) -> bool: return def != null)


## Every difficulty there is, easiest first.
static func difficulties() -> Array:
	var out: Array = Content.difficulties.values()
	out.sort_custom(func(a: DifficultyDef, b: DifficultyDef) -> bool:
		return a.order < b.order if a.order != b.order else a.id < b.id)
	return out


## The names of `options` (state()) in the player's language; "" for the ordinary run.
static func text_of(options: Dictionary) -> String:
	var names: PackedStringArray = []
	var tier: DifficultyDef = Content.difficulties.get(str(options.get("difficulty", NORMAL)))
	if tier and tier.id != NORMAL:
		names.append(Describe.t(tier.name_key))
	for id: Variant in options.get("modifiers", []):
		var def: ModifierDef = Content.modifiers.get(str(id))
		if def:
			names.append(Describe.t(def.name_key))
	return " · ".join(names)
