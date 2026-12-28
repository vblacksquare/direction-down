# gdlint: disable=max-public-methods
class_name ModApi
extends RefCounted
## What a mod uses to plug into the game. Thin and stable on purpose:
## content goes through Content, behaviour through Hooks.

## Version of what mods build on: this class, the hooks and the definitions. Raise the second number when something
## is added, the first when something a mod may use changes or goes; mod.json names it as "api" (ModRequirements).
const VERSION := ModRequirements.API_VERSION
## The keys of a level piece (see LevelPieceDef).
const PIECE_KEYS := ["id", "size", "weight", "tags", "glb", "heights", "boxes", "water_level", "planets"]

var mod: ModInfo
## "kind id" of what this mod registered, to tell an id used twice.
var _registered: Dictionary = {}


func _init(p_mod: ModInfo) -> void:
	mod = p_mod


func stat(d: Dictionary) -> StatDef:
	var def := StatDef.new(d, mod.id)
	_check_fields("stat", def, d, ["default", "min", "max"])
	Content.register_stat(def)
	return def


func rarity(d: Dictionary) -> RarityDef:
	var def := RarityDef.new(d, mod.id)
	_check_fields("rarity", def, d)
	Content.register_rarity(def)
	return def


## A pack of cards: items join it with their `pack` field (PackDef).
func pack(d: Dictionary) -> PackDef:
	var def := PackDef.new(d, mod.id)
	_check_fields("pack", def, d)
	Content.register_pack(def)
	return def


func item(d: Dictionary) -> ItemDef:
	var def := ItemDef.new(d, mod.id)
	_check_fields("item", def, d)
	Content.register_item(def)
	return def


func enemy(d: Dictionary) -> EnemyDef:
	var def := EnemyDef.new(d, mod.id)
	_check_fields("enemy", def, d)
	for text in EnemyTactics.problems(d.get("tactics")):
		Mods.report("%s: enemy %s: %s" % [mod.id, def.id, text])
	for text in SwarmMind.problems(d.get("flock")):
		Mods.report("%s: enemy %s: %s" % [mod.id, def.id, text])
	for text in EnemyAppear.problems(d.get("appear")):
		Mods.report("%s: enemy %s: %s" % [mod.id, def.id, text])
	if not def.model.is_empty() and not def.model.begins_with("res://"):
		def.model = mod.dir.path_join(def.model)
	Content.register_enemy(def)
	return def


## A way for an enemy on its own to act for a while (MoodDef). One of the game's ids replaces the game's.
func mood(d: Dictionary) -> MoodDef:
	var def := MoodDef.new(d, mod.id)
	_check_fields("mood", def, d)
	_check_values("mood %s: weights" % def.id, def.weights, MoodDef.KINDS)
	if not def.steer.is_valid():
		Mods.report("%s: mood %s: no steer (a static func, or a method of an object you keep)" % [mod.id, def.id])
	Content.register_mood(def)
	return def


## A camp on the map (CampDef): guards, a core that calls more of them, a cache that opens when all are dead.
func camp(d: Dictionary) -> CampDef:
	var def := CampDef.new(d, mod.id)
	_check_fields("camp", def, d)
	var named: Array = def.guards.keys() + (def.reinforce.get("squad", {}) as Dictionary).keys()
	if def.core != "":
		named.append(def.core)
	for id: String in named:
		if not Content.enemies.has(id):
			Mods.report("%s: camp %s: unknown enemy \"%s\"%s" % [mod.id, def.id, id, ModCheck.hint(id, Content.enemies.keys())])
	if def.cache != "" and not Content.map_objects.has(def.cache):
		Mods.report("%s: camp %s: unknown map object \"%s\"%s" % [mod.id, def.id, def.cache,
			ModCheck.hint(def.cache, Content.map_objects.keys())])
	Content.register_camp(def)
	return def


## An alarm the planet raises at a difficulty (AlarmDef): from then on the director buys the factions it wakes.
func alarm(d: Dictionary) -> AlarmDef:
	var def := AlarmDef.new(d, mod.id)
	_check_fields("alarm", def, d)
	if def.sound != "" and not Content.sounds.has(def.sound):
		Mods.report("%s: alarm %s: unknown sound \"%s\"%s" % [mod.id, def.id, def.sound,
			ModCheck.hint(def.sound, Content.sounds.keys())])
	Content.register_alarm(def)
	return def


## An elite modifier (EliteDef) the director can give an ordinary enemy. A both-side mod has to bring it.
func elite(d: Dictionary) -> EliteDef:
	var def := EliteDef.new(d, mod.id)
	_check_fields("elite", def, d, ["size"])
	Content.register_elite(def)
	return def


## A look the server puts on bodies with world.set_look (LookDef): a tint, a glow, a model hung on them, a size.
## A both-side mod has to bring it.
func look(d: Dictionary) -> LookDef:
	var def := LookDef.new(d, mod.id)
	_check_fields("look", def, d)
	if def.model != "":
		def.model = _asset("look " + def.id, def.model)
	Content.register_look(def)
	return def


## A ready `view` for an enemy, a projectile, an item or a weapon (ModelView): a .glb of the mod with its textures,
## its AnimationPlayer's clips played by what the body is doing. No Blender baking.
func model_view(path: String, options: Dictionary = {}) -> Callable:
	for key: Variant in options:
		if key not in ["height", "scale", "yaw", "corpse"]:
			Mods.report("%s: model_view %s: unknown option \"%s\"%s" % [mod.id, path, key,
				ModCheck.hint(str(key), ["height", "scale", "yaw", "corpse"])])
	return ModelView.view_of(_asset("model_view", path), options)


## The full path of a mod's file; one that isn't there is reported, and the path is "".
func _asset(what: String, path: String) -> String:
	var full := path if path.begins_with("res://") else mod.dir.path_join(path)
	if ModFiles.exists(full):
		return full
	Mods.report("%s: %s: no file %s" % [mod.id, what, full])
	return ""


## A new shape for enemy_attack (AttackShapeDef); register it before the attacks that use it. A both-side mod has to
## bring it.
func attack_shape(d: Dictionary) -> AttackShapeDef:
	var def := AttackShapeDef.new(d, mod.id)
	_check_fields("attack shape", def, d)
	if def.id in EnemyAttackDef.SHAPES or not def.outline.is_valid():
		Mods.report("%s: attack shape %s: %s" % [mod.id, def.id,
			"the game has one of this name" if def.id in EnemyAttackDef.SHAPES else "no outline"])
		return def
	Content.register_attack_shape(def)
	return def


## A telegraphed attack an enemy gets from an item (ItemDef.enemy_attacks).
func enemy_attack(d: Dictionary) -> EnemyAttackDef:
	var def := EnemyAttackDef.new(d, mod.id)
	_check_fields("enemy attack", def, d)
	var shapes: Array = EnemyAttackDef.SHAPES + Content.attack_shapes.keys()
	if def.shape not in shapes:
		Mods.report("%s: enemy attack %s: unknown shape \"%s\"%s" % [mod.id, def.id, def.shape, ModCheck.hint(def.shape, shapes)])
		return def
	Content.register_enemy_attack(def)
	return def


func effect(d: Dictionary) -> EffectDef:
	var def := EffectDef.new(d, mod.id)
	_check_fields("effect", def, d)
	Content.register_effect(def)
	return def


func ability(d: Dictionary) -> AbilityDef:
	var def := AbilityDef.new(d, mod.id)
	_check_fields("ability", def, d)
	if def.weapon:
		_check_fields("weapon of", def.weapon, (d.weapon as Dictionary).merged({"id": def.id}), ["class", "id"])
	Content.register_ability(def)
	return def


## Another working of an inborn ability or passive (ItemDef.levels), one of those a shard of a dead star may turn it into
## (Variations). `of`: the id of the inborn item; `d`: an item as in item(), and "ability": what is different in the ability
## that `of` grants, all the rest being as it is there (a "weapon" is laid over that one's too; null for none). Both have the
## id and the texts of the item. Without `values` the numbers for its text are those of the ability (`facts`, `upgrades`).
func variation(of: String, d: Dictionary) -> ItemDef:
	of = FormerIds.today(of)
	var root: ItemDef = Content.items.get(of)
	if root == null:
		Mods.report("%s: variation %s: unknown item \"%s\"%s" % [mod.id, d.get("id", ""), of,
			ModCheck.hint(of, Content.items.keys())])
		return null
	var own := d.duplicate()
	own.erase("ability")
	own.merge({"variant_of": of, "lore_key": root.lore_key, "rarity": root.rarity, "pack": root.pack, "hidden": true, "levels": true,
		"max_copies": root.max_copies})
	# A level is two copies of an item whose cards come in rarities and one of an older mod's (StatLevels.rated): what
	# is taken over from the original is counted over (Variations.put does the copies).
	var halves := mod.builtin or ModRequirements.compare(mod.api, StatLevels.RATED_SINCE) >= 0
	var recount := halves != StatLevels.rated(root)
	if recount and root.max_copies > 0 and not d.has("max_copies"):
		own["max_copies"] = StatLevels.recounted(root.max_copies, {}, not halves)[0]
	var id := str(own.get("id", ""))
	var base: AbilityDef = Content.abilities.get(root.ability)
	if base and d.get("ability") is Dictionary:
		var changed: Dictionary = (d.ability as Dictionary).duplicate()
		if changed.get("weapon") is Dictionary and base.raw.get("weapon") is Dictionary:
			changed.weapon = (changed.weapon as Dictionary).merged(base.raw.weapon)
		if recount and not changed.has("upgrades") and base.raw.get("upgrades") is Dictionary:
			var upgrades: Dictionary = (base.raw.upgrades as Dictionary).duplicate(true)
			for name: String in upgrades:
				if upgrades[name] is Array and upgrades[name].size() > 1:
					upgrades[name][1] = float(upgrades[name][1]) * (0.5 if halves else 2.0)
			changed["upgrades"] = upgrades
		changed.merge(base.raw)
		if changed.get("weapon") == null:
			changed.erase("weapon")
		changed.merge({"id": id, "variant_of": base.id, "name_key": "ITEM_%s_NAME" % id.to_upper(),
			"desc_key": "ITEM_%s_DESC" % id.to_upper()}, true)
		var made := ability(changed)
		own["ability"] = id
		if not own.has("values"):
			var told := {}
			for fact in made.facts:
				told[fact.name] = [fact.value, 0.0, fact.get("unit", "")]
			told.merge(made.upgrades, true)
			own["values"] = told
	return item(own)


func character(d: Dictionary) -> CharacterDef:
	var def := CharacterDef.new(d, mod.id)
	_check_fields("character", def, d)
	if def.model != "":
		if not def.model.begins_with("res://"):
			def.model = mod.dir.path_join(def.model)
		if not ModFiles.exists(def.model):
			Mods.report("%s: character %s: no file %s" % [mod.id, def.id, def.model])
			def.model = ""
	var turrets: Dictionary = def.rig.get("turrets", {})
	for ability: String in turrets.keys():
		if not str(turrets[ability]).begins_with("res://"):
			turrets[ability] = mod.dir.path_join(turrets[ability])
		if not ModFiles.exists(turrets[ability]):
			Mods.report("%s: character %s: no file %s" % [mod.id, def.id, turrets[ability]])
			turrets.erase(ability)
	for surface: String in def.surfaces:
		for key: String in def.surfaces[surface]:
			if key not in CharacterDef.SURFACE_KEYS:
				Mods.report("%s: character %s: surface %s: unknown field \"%s\"%s" % [mod.id, def.id, surface, key,
					ModCheck.hint(key, CharacterDef.SURFACE_KEYS)])
	Content.register_character(def)
	return def


func projectile(d: Dictionary) -> ProjectileDef:
	var def := ProjectileDef.new(d, mod.id)
	_check_fields("projectile", def, d)
	if def.shape not in ProjectileDef.SHAPES:
		Mods.report("%s: projectile %s: unknown shape \"%s\"%s" % [mod.id, def.id, def.shape,
			ModCheck.hint(def.shape, ProjectileDef.SHAPES)])
		def.shape = "ball"
	Content.register_projectile(def)
	return def


## Files are relative to the mod's folder (or res:// paths). A file that doesn't exist is reported.
func sound(d: Dictionary) -> SoundDef:
	var def := SoundDef.new(d, mod.id)
	_check_fields("sound", def, d)
	var paths := PackedStringArray()
	for f in def.files:
		var path := f if f.begins_with("res://") else mod.dir.path_join(f)
		if not ModFiles.exists(path):
			Mods.report("%s: sound %s: no file %s" % [mod.id, def.id, path])
			continue
		paths.append(path)
	def.files = paths
	Content.register_sound(def)
	return def


## A looping layer of a music track (MusicDef). The file is relative to the mod's folder (or a res://
## path); a missing one is reported. `"file": ""` removes the layer registered under this id.
func music(d: Dictionary) -> MusicDef:
	var def := MusicDef.new(d, mod.id)
	_check_fields("music", def, d)
	if def.file == "":
		Content.music.erase(def.id)
		return def
	if not def.file.begins_with("res://"):
		def.file = mod.dir.path_join(def.file)
	if ModFiles.exists(def.file):
		Content.register_music(def)
	else:
		Mods.report("%s: music %s: no file %s" % [mod.id, def.id, def.file])
	return def


## A layer of the sound of a place (AmbienceDef): a loop that follows the listener's surroundings, or a call heard now
## and then ("kind": "call"). Looks only, so any mod may bring one. `"sound": ""` removes the one under this id.
func ambience(d: Dictionary) -> AmbienceDef:
	var def := AmbienceDef.new(d, mod.id)
	_check_fields("ambience", def, d)
	if def.sound == "":
		Content.ambiences.erase(def.id)
		return def
	if def.kind not in [AmbienceDef.LOOP, AmbienceDef.CALL]:
		Mods.report("%s: ambience %s: kind is \"loop\" or \"call\", not \"%s\"" % [mod.id, def.id, def.kind])
		def.kind = AmbienceDef.LOOP
	Content.register_ambience(def)
	return def


## Harmless life or small motion round the players (LifeDef): creatures that flee, motes among the plants, birds far
## off, flakes on the wind. Looks only, so any mod may bring some. `"model": ""` removes the one under this id.
func ambient_life(d: Dictionary) -> LifeDef:
	var def := LifeDef.new(d, mod.id)
	_check_fields("ambient life", def, d)
	if def.model == "":
		Content.ambient_life.erase(def.id)
		return def
	if def.kind not in LifeDef.KINDS:
		Mods.report("%s: ambient life %s: unknown kind \"%s\"%s" % [mod.id, def.id, def.kind, ModCheck.hint(def.kind, LifeDef.KINDS)])
		def.kind = LifeDef.CRAWLER
	Content.register_ambient_life(def)
	return def


## A visual effect (VfxDef), looks only: a new one, or a change to one of the game's (Fx.BUILTIN) by its id. Play
## it with Fx.play(id, world.fx_root(), {"position": ...}).
func vfx(d: Dictionary) -> VfxDef:
	var id := str(d.get("id", ""))
	var def := VfxDef.new(d, mod.id, Content.vfx.get(id))
	_check_fields("effect look", def, d)
	if def.base != "" and def.base not in Fx.BUILTIN:
		Mods.report("%s: effect look %s: unknown base \"%s\"%s" % [mod.id, id, def.base, ModCheck.hint(def.base, Fx.BUILTIN)])
		def.base = ""
	if id not in Fx.BUILTIN and def.base == "" and not def.play.is_valid():
		Mods.report("%s: effect look %s: no play and no base, and the game has none of this name%s" % [mod.id, id,
			ModCheck.hint(id, Fx.BUILTIN)])
		return def
	Content.register_vfx(def)
	return def


## A hero animation (AnimationDef), looks only. Its `file` is relative to the mod's folder.
func animation(d: Dictionary) -> AnimationDef:
	var def := AnimationDef.new(d, mod.id)
	_check_fields("animation", def, d)
	if def.state != "" and def.state not in AnimationDef.states():
		Mods.report("%s: animation %s: unknown state \"%s\"%s" % [mod.id, def.id, def.state,
			ModCheck.hint(def.state, AnimationDef.states())])
		return def
	if def.file != "":
		if not def.file.begins_with("res://"):
			def.file = mod.dir.path_join(def.file)
		if not ModFiles.exists(def.file):
			Mods.report("%s: animation %s: no file %s" % [mod.id, def.id, def.file])
			return def
	Content.register_animation(def)
	return def


## Changes how every player moves: PlayerMotor.TUNING key -> value ({"gravity": 12.0}). For one body instead, register a
## stat of that name. Belongs in a both-side mod: the clients predict with it.
func movement(d: Dictionary) -> void:
	for key: String in d:
		if PlayerMotor.TUNING.has(key):
			Content.movement[key] = float(d[key])
		else:
			Mods.report("%s: movement: unknown field \"%s\"%s" % [mod.id, key, ModCheck.hint(key, PlayerMotor.TUNING.keys())])


## Turns dials of the game (Dials): {"enemy_size": 2.0, "time": 0.8}. 1 is the ordinary game; what several mods set is
## multiplied. During a match a server turns them with World.set_dial, a mode has its own (GameModeDef.dials).
func dials(d: Dictionary) -> void:
	var known := Dials.limits()
	var own: Dictionary = Content.dial_base.get_or_add(mod.id, {})
	for id: String in d:
		if known.has(id):
			own[id] = float(d[id])
		else:
			Mods.report("%s: dials: unknown dial \"%s\"%s" % [mod.id, id, ModCheck.hint(id, known.keys())])
	Dials.refresh()


## Sets rules of the game (Dials.RULES): {"revive_time": 2.0, "enemy_spawn_near": 15.0}, plain values. Of several mods
## that set one rule, the one loaded last counts; a mode (GameModeDef.rules), World.set_rule and the console override it.
func rules(d: Dictionary) -> void:
	var known := Dials.rules()
	var own: Dictionary = Content.rule_base.get_or_add(mod.id, {})
	for id: String in d:
		if not _check_rule("rules", known, id, d[id]):
			continue
		for other: String in Content.rule_base:
			if other != mod.id and Content.rule_base[other].has(id):
				print("[mods] rule %s: %s overrides %s" % [id, mod.id, other])
		own[id] = float(d[id])
	Dials.refresh()


func _check_rule(what: String, known: Dictionary, id: String, value: Variant) -> bool:
	if not known.has(id):
		Mods.report("%s: %s: unknown rule \"%s\"%s" % [mod.id, what, id, ModCheck.hint(id, known.keys())])
		return false
	if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(value):
		Mods.report("%s: %s: rule %s must be a number" % [mod.id, what, id])
		return false
	if value < known[id][1] or value > known[id][2]:
		Mods.report("%s: %s: rule %s is kept within %s..%s" % [mod.id, what, id, known[id][1], known[id][2]])
	return true


## A dial of the mod's own (DialDef: "id", "min", "max"), to be turned like the game's, also from the console; with a
## "default" it is a rule. Read it with Dials.of(id). Belongs in a both-side mod if the clients read it.
func dial(d: Dictionary) -> DialDef:
	var def := DialDef.new(d, mod.id)
	_check_fields("dial", def, d, ["min", "max", "default"])
	if Dials.GAME.has(def.id) or Dials.RULES.has(def.id):
		Mods.report("%s: dial %s: the game has one of this name" % [mod.id, def.id])
		return def
	Content.dials[def.id] = def
	Dials.refresh()
	return def


## Adds fields to every player's predicted movement state, `motor`: name -> its value at first (a bool, a number or a
## vector). The server sends them to the clients, so a move of the mod's own, made in the "move." hooks or in
## AbilityDef.predict, stays right after a correction. Belongs in a both-side mod.
func motor_state(d: Dictionary) -> void:
	for field: String in d:
		# A mod that is run again declares its own anew.
		if PlayerMotor.new_state().has(field) and Content.motor_owners.get(field) != mod.id:
			Mods.report("%s: motor state \"%s\" is taken" % [mod.id, field])
		elif typeof(d[field]) not in [TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_VECTOR2, TYPE_VECTOR3]:
			Mods.report("%s: motor state \"%s\" must be a bool, a number or a vector" % [mod.id, field])
		else:
			Content.register_motor_field(field, d[field], mod.id)


## A way for a moving platform to go, told by time (`world.platforms.add({"path": {"func": id, "args": ...}})`):
## func(t, args) -> Vector3 (where its middle is), [Vector3, yaw] or {"center", "yaw"}; `t`: seconds since it set off.
## It must give the same for the same `t` everywhere: no random numbers, nothing of the match. Belongs in a both-side mod.
func platform_path(id: String, fn: Callable) -> void:
	if not fn.is_valid() or not ModLint.takes(fn, 2):
		Mods.report("%s: api.platform_path(\"%s\"): takes func(t, args)" % [mod.id, id])
	else:
		Content.platform_paths[id] = fn


## What a driver's input does to a vehicle (`world.platforms.add({"drive": id})`): func(input, state, delta) changes
## `state` {center, yaw, velocity, data}; the game then moves it. Run by the server, and by the driver's own client if
## `predict` (then it must go by `input`, `state` and the level alone). Belongs in a both-side mod.
func platform_drive(id: String, fn: Callable, predict: bool = true) -> void:
	if not fn.is_valid() or not ModLint.takes(fn, 3):
		Mods.report("%s: api.platform_drive(\"%s\"): takes func(input, state, delta)" % [mod.id, id])
	else:
		Content.platform_drives[id] = {"drive": fn, "predict": predict}


## A planet of its own for levels to lie on (PlanetDef): air and light, pieces, textures, far scenery, rules, a generator.
## A level goes there when the server names it: a mode's "planet", World.change_level({"planet": id}), or the hook
## "level.choose". Belongs in a both-side mod.
func planet(d: Dictionary) -> PlanetDef:
	var def := PlanetDef.new(d, mod.id)
	_check_fields("planet", def, d, ["boss"])
	if def.picture != "":
		def.picture = _asset("planet %s: picture" % def.id, def.picture)
	_check_values("planet %s: atmosphere" % def.id, def.atmosphere, LevelAtmosphere.DEFAULTS.keys())
	for key: String in def.atmosphere:
		if LevelAtmosphere.DEFAULTS.has(key) and not LevelAtmosphere.fits(key, def.atmosphere[key]):
			Mods.report("%s: planet %s: atmosphere: %s has the wrong type" % [mod.id, def.id, key])
	_check_values("planet %s: rules" % def.id, def.rules, LevelGenerator.DEFAULT_RULES.keys())
	_check_values("planet %s: tide" % def.id, def.tide, TideClock.DEFAULTS.keys())
	for key: String in def.tide:
		if TideClock.DEFAULTS.has(key) and not TideClock.fits(key, def.tide[key]):
			Mods.report("%s: planet %s: tide: %s has the wrong type" % [mod.id, def.id, key])
	Content.register_planet(def)
	for loader: Array in [[def.blocks, level_blocks], [def.textures, level_textures], [def.scatter, level_scatter],
			[def.vista, level_vista]]:
		if loader[0] != "" and (loader[1] as Callable).call(loader[0], def.id) == 0:
			Mods.report("%s: planet %s: nothing found in %s" % [mod.id, def.id, loader[0]])
	return def


## One of the ways a planet may look in a run (PlanetMoodDef): light, fog, sky, ground tint and the odds of its weather,
## over the planet's own. The level's seed picks one; "level.choose" or World.change_level may name one ("mood").
## Belongs in a both-side mod.
func planet_mood(d: Dictionary) -> PlanetMoodDef:
	var def := PlanetMoodDef.new(d, mod.id)
	_check_fields("planet mood", def, d)
	_check_values("planet mood %s: air" % def.id, def.air, LevelAtmosphere.DEFAULTS.keys())
	for key: String in def.air:
		if LevelAtmosphere.DEFAULTS.has(key) and not LevelAtmosphere.fits(key, def.air[key]):
			Mods.report("%s: planet mood %s: air: %s has the wrong type" % [mod.id, def.id, key])
	Content.register_planet_mood(def)
	return def


## Creatures of a planet ("" is the first one): enemy id -> weight, added to what it has or in place of it; 0 takes one
## away. A planet's own list is its "fauna" (PlanetDef). Belongs in a both-side mod.
func fauna(planet_id: String, weights: Dictionary) -> void:
	var into: Dictionary = Content.fauna.get_or_add(planet_id, {})
	into.merge(weights, true)


## The planets of the story in a fixed order, instead of the game's draw among all of them: PlanetDef ids, "" for the
## first planet. The ship goes round them without end. An id nobody registers is left out. Belongs in a both-side mod.
func journey(planet_ids: Array) -> void:
	var route: Array[String] = []
	for id: Variant in planet_ids:
		route.append(str(id))
	Content.journey_route = route


## A setting of the mod's own on the settings page (ModSettingDef): "id", "type" ("switch", "number", "choice",
## "key"), "default", "min", "max", "step", "choices", "server", "changed": func(value). Read it with setting_value.
func setting(d: Dictionary) -> ModSettingDef:
	var def := ModSettingDef.new(d, mod.id)
	_check_fields("setting", def, d)
	if def.type not in ModSettingDef.TYPES:
		Mods.report("%s: setting %s: unknown type \"%s\"%s" % [mod.id, def.id, def.type,
			ModCheck.hint(def.type, ModSettingDef.TYPES)])
	if def.type == "choice" and def.choices.is_empty():
		Mods.report("%s: setting %s: a choice without \"choices\"" % [mod.id, def.id])
	ModSettings.add(def)
	if def.type == "key":
		action({"id": "%s_%s" % [mod.id, def.id], "name_key": def.name_key, "bind": def.bind, "pad": def.pad,
			"hold": def.hold, "shared": def.shared})
	return def


## What counts now of the mod's setting `id`: a bool, a float, the chosen id, or a key setting's input action.
func setting_value(id: String) -> Variant:
	return ModSettings.value("%s.%s" % [mod.id, id])


## Sets the mod's setting `id` (since API 1.18). On the server a server setting's value in the match, told to every
## client; on a client the player's own, as from the settings page. False if there is no such setting or a client that
## does not host asks for a server's one.
func set_setting(id: String, value: Variant) -> bool:
	return ModSettings.set_by_mod("%s.%s" % [mod.id, id], value, Mods.side == "server")


## A kind of weather (WeatherDef). Belongs in a both-side mod; which one comes is worked out from the level's seed.
## A kind of damage beside "physical", "magical" and "pure" (DamageTypeDef): "id", "color", "defence" ("armor", "magic"
## or "none"), "resist_stat", "evadable", "barrier". Its name is DAMAGE_TYPE_<ID>.
func damage_type(d: Dictionary) -> DamageTypeDef:
	var def := DamageTypeDef.new(d, mod.id)
	_check_fields("damage type", def, d)
	if def.id in ["physical", "magical", "pure"]:
		Mods.report("%s: damage type %s is the game's own" % [mod.id, def.id])
		return def
	Content.register_damage_type(def)
	return def


## A currency beside gold (CurrencyDef): "id", "color", "start", "keep", "always". Its name is CURRENCY_<ID>.
func currency(d: Dictionary) -> CurrencyDef:
	var def := CurrencyDef.new(d, mod.id)
	_check_fields("currency", def, d)
	Content.register_currency(def)
	return def


## A page of the mod's own, shown over the game or the menu (ModScreen.open(id, data)): "id", "title_key", "build":
## func(box: VBoxContainer, data: Dictionary, screen: ModScreen), "width", "kind" (ModScreen.KINDS: "modal", closed by
## Esc, B or its button; "panel", beside the game, which goes on; "full", the whole screen) and a panel's "place".
func screen(d: Dictionary) -> void:
	var id := str(d.get("id", ""))
	var build: Variant = d.get("build")
	if id == "" or not (build is Callable and (build as Callable).is_valid()):
		Mods.report("%s: screen %s: \"id\" and \"build\" are needed" % [mod.id, id])
		return
	var kind := str(d.get("kind", "modal"))
	var place := str(d.get("place", "right"))
	for pair: Array in [["kind", kind, ModScreen.KINDS], ["place", place, ModScreen.PLACES.keys()]]:
		if pair[1] not in pair[2]:
			Mods.report("%s: screen %s: unknown %s \"%s\"%s" % [mod.id, id, pair[0], pair[1],
				ModCheck.hint(pair[1], pair[2])])
	Content.screens[id] = {"title_key": str(d.get("title_key", "SCREEN_" + id.to_upper())), "build": build,
		"width": float(d.get("width", Modal.WIDTH if kind == "modal" else ModScreen.PANEL_WIDTH)), "mod_id": mod.id,
		"kind": kind if kind in ModScreen.KINDS else "modal", "place": place if ModScreen.PLACES.has(place) else "right"}


func weather(d: Dictionary) -> WeatherDef:
	var def := WeatherDef.new(d, mod.id)
	_check_fields("weather", def, d)
	_check_values("weather %s: air" % def.id, def.air, LevelAtmosphere.DEFAULTS.keys())
	_check_values("weather %s: fall" % def.id, d.get("fall", {}), WeatherDef.FALL.keys())
	for key: String in def.air:
		if LevelAtmosphere.DEFAULTS.has(key) and not WeatherDef.fits(key, def.air[key]):
			Mods.report("%s: weather %s: air: %s cannot be multiplied by that" % [mod.id, def.id, key])
	Content.register_weather(def)
	return def


## A mark on the ground (GroundMarkDef): prints, scorched earth, cracks. Definitions name it (ProjectileDef.mark...), or
## the mod leaves it itself: `world.tracks.leave(id, position)`. Looks only.
func ground_mark(d: Dictionary) -> GroundMarkDef:
	var def := GroundMarkDef.new(d, mod.id)
	_check_fields("ground mark", def, d)
	if def.shape not in GroundMarkDef.SHAPES:
		Mods.report("%s: ground mark %s: unknown shape \"%s\"%s" % [mod.id, def.id, def.shape,
			ModCheck.hint(def.shape, GroundMarkDef.SHAPES)])
		def.shape = "burn"
	if def.shape == "picture":
		if not def.texture.begins_with("res://"):
			def.texture = mod.dir.path_join(def.texture)
		if not ModFiles.exists(def.texture):
			Mods.report("%s: ground mark %s: no file %s" % [mod.id, def.id, def.texture])
			def.shape = "burn"
	Content.register_ground_mark(def)
	return def


func _check_values(what: String, d: Dictionary, known: Array) -> void:
	for key: Variant in d:
		if str(key) not in known:
			Mods.report("%s: %s: unknown field \"%s\"%s" % [mod.id, what, key, ModCheck.hint(str(key), known)])


## A game mode (GameModeDef), offered in the lobby. Its "hooks" run only while it is played. Belongs in a both-side mod.
func mode(d: Dictionary) -> GameModeDef:
	var def := GameModeDef.new(d, mod.id)
	_check_fields("mode", def, d)
	if def.picture != "":
		def.picture = _asset("mode %s: picture" % def.id, def.picture)
	_check_turned("mode " + def.id, def.dials, def.rules)
	Content.register_mode(def)
	for event: String in def.hooks:
		var handler: Callable = def.hooks[event]
		on(event, func(ctx: Dictionary) -> void:
			if GameModeDef.now() == def:
				handler.call(ctx))
	return def


## A team of players (TeamDef): "id", "color", "name_key", "mark" (Access.MARKS). A mode names its teams in "teams";
## World.set_team puts a player into one. Belongs in a both-side mod (since API 1.18).
func team(d: Dictionary) -> TeamDef:
	var def := TeamDef.new(d, mod.id)
	_check_fields("team", def, d)
	Content.register_team(def)
	return def


## A difficulty the lobby offers (DifficultyDef): "id", "order", "dials", "rules". Belongs in a both-side mod.
func difficulty(d: Dictionary) -> DifficultyDef:
	var def := DifficultyDef.new(d, mod.id)
	_check_fields("difficulty", def, d)
	_check_turned("difficulty " + def.id, def.dials, def.rules)
	Content.register_difficulty(def)
	return def


## A stage of threat the HUD shows the difficulty by (ThreatDef): "id", "from" (the difficulty it begins at), "color",
## "name_key". An id that is there already replaces that stage. Clients read it: a both-side mod has to bring it.
func threat(d: Dictionary) -> ThreatDef:
	var def := ThreatDef.new(d, mod.id)
	_check_fields("threat stage", def, d)
	Content.register_threat(def)
	return def


## A twist of the run, offered in the lobby (ModifierDef): "id", "dials", "rules", "hooks", which run only while it is
## on. Belongs in a both-side mod.
func modifier(d: Dictionary) -> ModifierDef:
	var def := ModifierDef.new(d, mod.id)
	_check_fields("modifier", def, d)
	_check_turned("modifier " + def.id, def.dials, def.rules)
	Content.register_modifier(def)
	for event: String in def.hooks:
		var handler: Callable = def.hooks[event]
		on(event, func(ctx: Dictionary) -> void:
			# The newest definition of the id counts.
			if RunOptions.has(def.id) and Content.modifiers.get(def.id) == def:
				handler.call(ctx))
	return def


## Reports the dials and rules of a definition that do not exist.
func _check_turned(what: String, dials: Dictionary, rules: Dictionary) -> void:
	for id: String in dials:
		if not Dials.limits().has(id):
			Mods.report("%s: %s: unknown dial \"%s\"%s" % [mod.id, what, id, ModCheck.hint(id, Dials.limits().keys())])
	for id: String in rules:
		_check_rule(what, Dials.rules(), id, rules[id])


## Something a player can earn and what it opens (AchievementDef): "id", "fact", "goal", "rewards". The progress is in
## the player's profile. Belongs in a both-side mod: the server must know what is closed.
func achievement(d: Dictionary) -> AchievementDef:
	var def := AchievementDef.new(d, mod.id)
	_check_fields("achievement", def, d)
	if def.fact == "" and not def.check.is_valid():
		Mods.report("%s: achievement %s: neither a fact nor a check" % [mod.id, def.id])
	for reward: Variant in def.rewards:
		if not (reward is Array and reward.size() == 2 and reward[0] in Unlocks.KINDS and reward[1] is String):
			Mods.report("%s: achievement %s: a reward is [kind, id] with kind one of %s, not %s" % [mod.id, def.id,
				", ".join(Unlocks.KINDS), reward])
			def.rewards = []
			break
	Content.register_achievement(def)
	return def


## Another starting set for a character (KitDef): "id", "character", "items". Open from the start unless an achievement
## names it. Belongs in a both-side mod.
func kit(d: Dictionary) -> KitDef:
	var def := KitDef.new(d, mod.id)
	_check_fields("kit", def, d)
	Content.register_kit(def)
	return def


## Other colours for a character's model (SkinDef): "id", "character" ("" every one), "colors" (surface name ->
## Color), "surfaces" (surface name -> shader parameters), "neon". Open from the start unless an achievement names it.
## Belongs in a both-side mod.
func skin(d: Dictionary) -> SkinDef:
	var def := SkinDef.new(d, mod.id)
	_check_fields("skin", def, d)
	Content.register_skin(def)
	return def


## Server: adds to a fact of the player of this peer in the run under way (RunFacts), for achievements to count. Name
## facts of your own "<mod id>:<name>".
func count(peer: int, fact: String, amount: int = 1) -> void:
	if ModMessages.world and ModMessages.world.stats:
		ModMessages.world.stats.facts.add(peer, fact, amount)


## A record of the journal (RecordDef): "id", "order", "found_by" (a deed, RunJournal); RECORD_<ID>_TITLE and _TEXT.
## Creatures and cards of a mod are in the journal by themselves.
func record(d: Dictionary) -> RecordDef:
	var def := RecordDef.new(d, mod.id)
	_check_fields("record", def, d)
	if def.found_by == "":
		Mods.report("%s: record %s: no found_by" % [mod.id, def.id])
	Content.register_record(def)
	return def


## A place of the journal (PlaceDef): "id", "order", "found_by"; PLACE_<ID>_NAME and _DESC. Planets are there by
## themselves.
func place(d: Dictionary) -> PlaceDef:
	var def := PlaceDef.new(d, mod.id)
	_check_fields("place", def, d)
	if def.found_by == "":
		Mods.report("%s: place %s: no found_by" % [mod.id, def.id])
	Content.register_place(def)
	return def


## Server: a deed of the player of this peer, for records and places to be found by (RunJournal). Name your own
## "<mod id>:<name>".
func deed(peer: int, what: String) -> void:
	if ModMessages.world and ModMessages.world.stats:
		ModMessages.world.stats.journal.add(peer, what)


## The short opening before the first run (IntroDef): "lines", "build", "length". Replaces the one there is. A client's
## matter: it is shown before anything is connected.
func intro(d: Dictionary) -> IntroDef:
	var def := IntroDef.new(d, mod.id)
	_check_values("intro", d, ["lines", "build", "length"])
	for entry: Variant in def.lines:
		if not (entry is Array and entry.size() == 2 and entry[0] is String and (entry[1] is float or entry[1] is int)):
			Mods.report("%s: intro: a line is [translation key, seconds], not %s" % [mod.id, entry])
			def.lines = []
			break
	Content.register_intro(def)
	return def


## How a run ends before the table of results (EndingDef): "id", "won", "lines", "when", "priority", "picture",
## "build", "length". One of the game's ids ("home", "lost") replaces the game's. A client's matter.
func ending(d: Dictionary) -> EndingDef:
	var def := EndingDef.new(d, mod.id)
	_check_values("ending %s" % def.id, d, ["id", "won", "lines", "when", "priority", "picture", "build", "length"])
	if def.id == "":
		Mods.report("%s: ending: no id" % mod.id)
		return def
	var problems := def.problems()
	for text in problems:
		Mods.report("%s: ending %s: %s" % [mod.id, def.id, text])
	# Kept without its broken condition it would fit every run, and be shown instead of the game's.
	if not problems.is_empty():
		return def
	Content.register_ending(def)
	return def


## A key of the mod's own (ActionDef): "id", "bind", "hold". Its name is ACTION_<ID>.
func action(d: Dictionary) -> ActionDef:
	var def := ActionDef.new(d, mod.id)
	_check_fields("action", def, d)
	def.shared = mod.side == "both"
	if def.shared and not Content.shared_actions.has(def.id) and Content.shared_actions.size() >= ActionDef.MOST:
		Mods.report("%s: action %s: the mods have more than %d keys" % [mod.id, def.id, ActionDef.MOST])
		return def
	Content.register_action(def)
	return def


## A hint for a newcomer (HintDef): "id", "text_key" and the "actions" whose keys fill it (or "text"), "when" it is
## needed, "done" when the thing was done, "order". The client shows them (FirstHints).
func hint(d: Dictionary) -> HintDef:
	var def := HintDef.new(d, mod.id)
	_check_fields("hint", def, d)
	if not def.when.is_valid() or (def.text_key == "" and not def.text.is_valid()):
		Mods.report("%s: hint %s: \"when\" and \"text_key\" or \"text\" are needed" % [mod.id, def.id])
		return def
	Content.register_hint(def)
	return def


## A kind of mark players put on the world (PingDef): "id", "find" (what is under the crosshair), "where", "label",
## "icon", "sound", "seconds". A both-side mod has to bring it: the server and every client need it.
func ping_kind(d: Dictionary) -> PingDef:
	var def := PingDef.new(d, mod.id)
	_check_fields("ping kind", def, d)
	Content.register_ping_kind(def)
	return def


## A quick phrase of the chat (PhraseDef): "id", "text_key" (default PHRASE_<ID>), "order", "sound". A both-side mod
## has to bring it.
func phrase(d: Dictionary) -> PhraseDef:
	var def := PhraseDef.new(d, mod.id)
	_check_fields("phrase", def, d)
	Content.register_phrase(def)
	return def


## A ready set of accessibility settings (Access): "id", "name_key" and "values" (setting name -> value). It is
## offered with the game's own, in the settings and at the first start; one with a game's id replaces it.
func access_preset(d: Dictionary) -> void:
	var id := str(d.get("id", ""))
	if id == "" or not d.get("values") is Dictionary or (d.values as Dictionary).is_empty():
		Mods.report("%s: access_preset %s: \"id\" and \"values\" are needed" % [mod.id, id])
		return
	for name: Variant in d.values:
		if not Settings.SCHEMA.has(str(name)):
			Mods.report("%s: access_preset %s: no setting \"%s\"%s" % [mod.id, id, name, ModCheck.hint(str(name), Settings.SCHEMA.keys())])
	Content.access_presets[id] = {"name_key": str(d.get("name_key", "PRESET_" + id.to_upper())), "values": d.values}


## A command of the console (CommandDef): "id", "args", "side", "run". Its description is COMMAND_<ID>. One of the server
## can come from a `server` mod too; the players then only miss its completion.
func command(d: Dictionary) -> CommandDef:
	var def := CommandDef.new(d, mod.id)
	_check_fields("command", def, d)
	if def.side not in ["server", "client"] or not def.run.is_valid():
		Mods.report("%s: command %s: %s" % [mod.id, def.id, "no run" if def.side in ["server", "client"] else "side is server or client"])
		return def
	Content.register_command(def)
	return def


## Something on the map that can be used once (MapObjectDef). The model is relative to the mod's folder.
func map_object(d: Dictionary) -> MapObjectDef:
	var def := MapObjectDef.new(d, mod.id)
	_check_fields("map object", def, d)
	if def.model != "" and not def.model.begins_with("res://"):
		def.model = mod.dir.path_join(def.model)
	Content.register_map_object(def)
	return def


## A networked thing of the mod's own: a turret, a payload, a totem, somebody to talk to (EntityDef). The server spawns
## them (world.entities.spawn). The model is relative to the mod's folder.
func entity(d: Dictionary) -> EntityDef:
	var def := EntityDef.new(d, mod.id)
	_check_fields("entity", def, d)
	if def.model != "" and not def.model.begins_with("res://"):
		def.model = mod.dir.path_join(def.model)
	Content.register_entity(def)
	return def


## Map objects sharing one count, rolled by their weights: {"id", "count", "per_player"}: "per_player" is the share of
## "count" added for every player after the first (since API 1.32; 0).
func map_object_group(d: Dictionary) -> void:
	Content.map_object_groups[str(d.get("id", ""))] = {"count": int(d.get("count", 0)),
		"per_player": float(d.get("per_player", 0.0)), "mod_id": mod.id}


## A piece of the level (docs/level-blocks.md): `id`, `size` ([w, d] in blocks), `weight`, `tags`, `glb`,
## `heights`, `boxes`. A piece that breaks the rules is reported and left out.
func level_piece(d: Dictionary) -> LevelPieceDef:
	var def := LevelPieceDef.new(d, mod.id)
	_check_fields("level piece", def, d)
	var problems := def.problems()
	for text in problems:
		Mods.report("%s: level piece %s: %s" % [mod.id, def.id, text])
	if problems.is_empty():
		if def.glb != "" and not "://" in def.glb:
			def.glb = mod.dir.path_join(def.glb)
		Content.register_level_piece(def)
	return def


## Registers every piece of a blocks.json (the format of docs/level-blocks.md) found in `folder`, a folder
## of the mod; the .glb models named in it are looked for there too. Returns how many pieces it added.
func level_blocks(folder: String, planet: String = "") -> int:
	var dir := folder if "://" in folder else mod.dir.path_join(folder)
	var path := dir.path_join("blocks.json")
	if not FileAccess.file_exists(path):
		return 0
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(data) != TYPE_DICTIONARY or typeof(data.get("pieces")) != TYPE_ARRAY:
		Mods.report("%s: %s is not a blocks.json" % [mod.id, path])
		return 0
	var added := 0
	for entry: Variant in data.pieces:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		# The file may carry more than the game reads (names, notes): only the known keys are passed on.
		var d: Dictionary = {}
		for key: String in PIECE_KEYS:
			if entry.has(key):
				d[key] = entry[key]
		if str(d.get("glb", "")) != "":
			d["glb"] = dir.path_join(str(d.glb))
		if planet != "":
			d["planets"] = [planet]
		if level_piece(d).problems().is_empty():
			added += 1
	return added


## Registers the scatter models of a `scatter.json` ({"grass": ["a.glb"], "flower": [...], "bush": [...],
## "pebble": [...], "debris": [...]}) found in `folder` of the mod. Returns how many models it added.
func level_scatter(folder: String, planet: String = "") -> int:
	var dir := folder if "://" in folder else mod.dir.path_join(folder)
	var path := dir.path_join("scatter.json")
	if not FileAccess.file_exists(path):
		return 0
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(data) != TYPE_DICTIONARY:
		Mods.report("%s: %s is not a scatter.json" % [mod.id, path])
		return 0
	var added := 0
	for kind: String in data:
		if typeof(data[kind]) != TYPE_ARRAY:
			continue
		var paths: Array = []
		for f: Variant in data[kind]:
			paths.append(dir.path_join(str(f)))
		Content.register_level_scatter(kind, paths, planet)
		added += paths.size()
	return added


## Registers the terrain and water textures of a `textures.json` found in `folder` of the mod:
## {"convention": {"normal": "... OpenGL ..." or "... DirectX ..."}, "sets": {"grass": {"albedo": "a.png",
## "normal": "n.png", "orm": "o.png", "tile_m": 4.0}, ...}, "water": {"normal_large": {"file": "w.png", "tile_m": 24.0}, ...}}.
## Paths are relative to the folder. Returns how many sets and water textures it added.
func level_textures(folder: String, planet: String = "") -> int:
	var dir := folder if "://" in folder else mod.dir.path_join(folder)
	var path := dir.path_join("textures.json")
	if not FileAccess.file_exists(path):
		return 0
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(data) != TYPE_DICTIONARY:
		Mods.report("%s: %s is not a textures.json" % [mod.id, path])
		return 0
	var terrain := {}
	var sets: Dictionary = data.get("sets", {}) if typeof(data.get("sets")) == TYPE_DICTIONARY else {}
	for id: String in sets:
		var s: Variant = sets[id]
		if typeof(s) != TYPE_DICTIONARY or not s.has("albedo"):
			continue
		var entry := {"tile": float(s.get("tile_m", 4.0))}
		for key: String in ["albedo", "normal", "orm"]:
			entry[key] = dir.path_join(str(s[key])) if s.has(key) else ""
		terrain[id] = entry
	var water := {}
	var waters: Dictionary = data.get("water", {}) if typeof(data.get("water")) == TYPE_DICTIONARY else {}
	for id: String in waters:
		var w: Variant = waters[id]
		if typeof(w) == TYPE_DICTIONARY and w.has("file"):
			water[id] = {"file": dir.path_join(str(w.file)), "tile": float(w.get("tile_m", 8.0))}
	var convention: Variant = data.get("convention", {})
	var flip := typeof(convention) == TYPE_DICTIONARY and "directx" in str(convention.get("normal", "")).to_lower()
	Content.register_level_textures({"terrain": terrain, "water": water, "flip_green": flip}, planet)
	return terrain.size() + water.size()


## Registers the far scenery of a `vista.json` ({"models": [{"file", "min_distance", "max_distance", "count": [a, b]}]})
## found in `folder` of the mod. Returns how many entries it added.
func level_vista(folder: String, planet: String = "") -> int:
	var dir := folder if "://" in folder else mod.dir.path_join(folder)
	var path := dir.path_join("vista.json")
	if not FileAccess.file_exists(path):
		return 0
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(data) != TYPE_DICTIONARY or typeof(data.get("models")) != TYPE_ARRAY:
		Mods.report("%s: %s is not a vista.json" % [mod.id, path])
		return 0
	var added := 0
	for m: Variant in data.models:
		if typeof(m) != TYPE_DICTIONARY or not m.has("file"):
			continue
		var count: Array = m.get("count", [1, 1]) if typeof(m.get("count", [1, 1])) == TYPE_ARRAY else [1, 1]
		Content.register_level_vista({"path": dir.path_join(str(m.file)),
			"min_distance": float(m.get("min_distance", 800.0)), "max_distance": float(m.get("max_distance", 3000.0)),
			"count_min": int(count[0]) if count.size() > 0 else 1, "count_max": int(count[count.size() - 1]) if count.size() > 0 else 1}, planet)
		added += 1
	return added


# --- Interface ---------------------------------------------------------------

## Client: the colours and fonts of the whole interface (UiStyle): {"colors": {"bone": Color}, "fonts": {"display":
## "fonts/my.ttf"}}. Names: UiStyle.COLORS and UiStyle.FONTS; files are relative to the mod's folder. Later mods win.
## Styleboxes, sizes and icons are changed in the hook "ui.theme", single parts of the HUD in "hud.ready" (Hud.part).
func ui_theme(d: Dictionary) -> void:
	_check_values("ui theme", d, ["colors", "fonts"])
	var colors: Dictionary = d.get("colors", {})
	_check_values("ui theme: colors", colors, Array(UiStyle.COLORS))
	var good_colors := {}
	for key: String in colors:
		if key in UiStyle.COLORS:
			if typeof(colors[key]) == TYPE_COLOR:
				good_colors[key] = colors[key]
			else:
				Mods.report("%s: ui theme: color %s is not a Color" % [mod.id, key])
	var fonts: Dictionary = d.get("fonts", {})
	_check_values("ui theme: fonts", fonts, Array(UiStyle.FONTS))
	var good_fonts := {}
	for key: String in fonts:
		if key not in UiStyle.FONTS:
			continue
		var path := str(fonts[key])
		if not path.begins_with("res://"):
			path = mod.dir.path_join(path)
		if ModFiles.exists(path) or ResourceLoader.exists(path):
			good_fonts[key] = path
		else:
			Mods.report("%s: ui theme: no file %s" % [mod.id, path])
	UiStyle.change(good_colors, good_fonts)


## Subscribes to a game hook. See docs/modding.md for the list of hooks and their context keys.
func on(event: String, handler: Callable, priority: int = 0) -> void:
	Mods.subscriptions.append([mod.id, event, handler])
	Hooks.on(event, handler, priority, mod.id)


## Unsubscribes a handler given to on().
func off(event: String, handler: Callable) -> void:
	Hooks.off(event, handler)


## Declares a hook of this mod, for other mods to subscribe to; emit it with Hooks.emit(event, ctx).
## Subscribing to a hook nobody declared is reported as a typo.
func declare(event: String, description: String) -> void:
	Hooks.declare(event, description)


## Calls func() after `seconds` of the run's clock, and then every `seconds` if `repeat`; on both sides. The clock stands
## still in a pause. The timer goes with the run's end, with leaving the match, when the mod runs again and with the
## object `fn` belongs to. One made outside a match counts from the next one. `cancel()` on what is returned stops it.
func after(seconds: float, fn: Callable, repeat: bool = false) -> ModTimer:
	if not fn.is_valid() or not ModLint.takes(fn, 0):
		Mods.report("%s: api.after: takes func()" % mod.id)
		var none := ModTimer.new()
		none.cancelled = true
		return none
	return ModTimers.add(mod.id, seconds, fn, repeat)


## What this mod keeps on the server from run to run (ModStore), a copy: {} before anything was kept, and on a client.
## Numbers come back as floats. Since a file is read each time, keep what you use often in a variable.
func server_data() -> Dictionary:
	if Mods.side == "client":
		Mods.report("%s: server_data: kept by the server, a client has none" % mod.id)
		return {}
	return ModStore.read(mod.id)


## Server: keeps `data` in the place of what was there. Plain values and text keys, at most ModStore.MAX_BYTES; false,
## and the file as it was, if it is not.
func set_server_data(data: Dictionary) -> bool:
	if Mods.side == "client":
		Mods.report("%s: set_server_data: kept by the server, a client has none" % mod.id)
		return false
	return ModStore.write(mod.id, data)


## A dictionary the server writes and every client reads (SyncedState); the same one for the same name. `defaults` fill
## the keys it does not have yet. Declare it in _mod_init on both sides: it belongs in a both-side mod.
func synced(name: String, defaults: Dictionary = {}) -> SyncedState:
	if mod.side != "both":
		Mods.report("%s: api.synced: server and clients share it, so the mod has to be of side \"both\"" % mod.id)
	return ModSynced.of(mod.id, name, defaults)


## Server: handles what this mod's clients send as `name` with send_to_server. func(ctx: {"world", "player" (body
## reference of the sender), "data"}). Never trust `data`: check its type and whether the player may do this.
func receive_on_server(name: String, handler: Callable) -> void:
	ModMessages.receive("server", mod.id, name, handler)


## Client: handles what this mod's server sends as `name`. func(ctx: {"world", "data"}); world is null in the lobby.
func receive_on_client(name: String, handler: Callable) -> void:
	ModMessages.receive("client", mod.id, name, handler)


## Whether the mod `id` runs on this side, in a version of `wanted` (">=1.2 <2.0", "1.2" for that or newer, "" for any):
## for what a mod does only beside another one (mod.json "optional").
func has_mod(id: String, wanted: String = "") -> bool:
	if not ModRequirements.valid_range(wanted):
		Mods.report("%s: api.has_mod(\"%s\"): \"%s\" is no version range" % [mod.id, id, wanted])
		return false
	return Mods.has(id, wanted)


## Changes definitions that are already there, the game's or another mod's (ContentPatches): `target` is an id, "*" for
## all of the kind, or func(def) -> bool that picks them; `fn` is func(def) and changes the definition in place. Applied
## once every mod has registered, in load order, on the side the mod runs on. Call it from _mod_init.
func patch(kind: String, target: Variant, fn: Callable) -> void:
	ContentPatches.queue(mod, "patch", kind, target, fn)


## Takes a definition away (ContentPatches.REMOVABLE), applied with the patches and in their order.
func remove(kind: String, target: Variant) -> void:
	ContentPatches.queue(mod, "remove", kind, target)


## Client: a reliable message to this mod on the server; `data` is any value without objects, at most
## ModMessages.MAX_BYTES. Returns false if it could not be sent.
func send_to_server(name: String, data: Variant = null) -> bool:
	return ModMessages.fits(mod.id, name, data) and not Net.multiplayer.is_server() and Net.send_to_mod(1, mod.id, name, data)


## Server: a reliable message to this mod at one player, by peer id.
func send_to_client(peer: int, name: String, data: Variant = null) -> bool:
	return ModMessages.fits(mod.id, name, data) and Net.multiplayer.is_server() and Net.send_to_mod(peer, mod.id, name, data)


## Server: the same to everybody in the match. Someone who joins later gets it only if you send it again
## (hook "player.joined").
func send_to_all(name: String, data: Variant = null) -> void:
	if ModMessages.world == null or not Net.multiplayer.is_server() or not ModMessages.fits(mod.id, name, data):
		return
	for peer: int in ModMessages.world.ready_peers:
		Net.send_to_mod(peer, mod.id, name, data)


## Client: a copy of the player's local profile (see Profile; empty on a server).
func profile() -> Dictionary:
	return Profile.snapshot()


## Client: this mod's own data in the profile, a copy.
func profile_data() -> Dictionary:
	return Profile.mod_data(mod.id)


## Client: stores this mod's data in the profile (JSON types). False if it was not saved.
func set_profile_data(value: Dictionary) -> bool:
	return Profile.set_mod_data(mod.id, value)


func log(text: String) -> void:
	print("[mod %s] %s" % [mod.id, text])


## A field the definition doesn't have would be silently ignored and its default used: report it.
## aliases: dictionary keys that differ from the definition's variable names.
func _check_fields(kind: String, def: Object, d: Dictionary, aliases: Array = []) -> void:
	var id := str(d.get("id", ""))
	if id == "":
		Mods.report("%s: %s without an id" % [mod.id, kind])
	elif _registered.has(kind + " " + id):
		Mods.report("%s: %s %s: the id \"%s\" is registered twice, the second replaces the first" % [mod.id, kind, id, id])
	_registered[kind + " " + id] = true
	var known: Array = aliases.duplicate()
	for p: Dictionary in def.get_property_list():
		if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and p.name != "mod_id":
			known.append(p.name)
	for key: Variant in d:
		if str(key) not in known:
			Mods.report("%s: %s %s: unknown field \"%s\"%s" % [mod.id, kind, d.get("id", ""), key, ModCheck.hint(str(key), known)])
