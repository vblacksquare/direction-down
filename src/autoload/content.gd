# gdlint: disable=max-public-methods
extends Node
## Registry of all game content. Base content (mod "core") and user mods register here the same way.
## Ids are plain Strings; a later registration with the same id replaces the earlier one,
## which is how a mod lower in the load order overrides content.

var stats: Dictionary = {}     # id -> StatDef
var rarities: Dictionary = {}  # id -> RarityDef
var packs: Dictionary = {}     # id -> PackDef
var items: Dictionary = {}     # id -> ItemDef
var enemies: Dictionary = {}   # id -> EnemyDef
var effects: Dictionary = {}   # id -> EffectDef
var abilities: Dictionary = {} # id -> AbilityDef
var characters: Dictionary = {} # id -> CharacterDef, the first registered is the default
var projectiles: Dictionary = {} # id -> ProjectileDef
var sounds: Dictionary = {}    # id -> SoundDef
var enemy_attacks: Dictionary = {} # id -> EnemyAttackDef
var attack_shapes: Dictionary = {} # id -> AttackShapeDef
var moods: Dictionary = {}     # id -> MoodDef, how enemies act for a while (EnemyTactics)
var alarms: Dictionary = {}    # id -> AlarmDef
var camps: Dictionary = {}  # id -> CampDef
var elites: Dictionary = {}    # id -> EliteDef
var looks: Dictionary = {}     # id -> LookDef, what the server puts on a body (World.set_look)
var music: Dictionary = {}     # id -> MusicDef, a layer of a track
var intro: IntroDef            # the opening, null for none
var endings: Dictionary = {}    # how runs end, id -> EndingDef
var ambiences: Dictionary = {} # id -> AmbienceDef, the sound of the place
var ambient_life: Dictionary = {} # id -> LifeDef, the harmless life round the players
var planets: Dictionary = {}   # id -> PlanetDef
var fauna: Dictionary = {}     # planet id ("" the first) -> {enemy id: weight} that mods add or change (Fauna)
var journey_route: Array[String] = []  # planet ids, "" the first; empty: by PlanetDef.journey_order
## Planet id -> what only it is dressed with: "textures", "scatter", "vista", as below (PlanetDef.dress).
var planet_dress: Dictionary = {}
var planet_moods: Dictionary = {}  # id -> PlanetMoodDef
var weathers: Dictionary = {}  # id -> WeatherDef
var ground_marks: Dictionary = {}  # id -> GroundMarkDef
var modes: Dictionary = {}     # id -> GameModeDef
var teams: Dictionary = {}     # id -> TeamDef
var difficulties: Dictionary = {}  # id -> DifficultyDef
var modifiers: Dictionary = {}     # id -> ModifierDef
var achievements: Dictionary = {}  # id -> AchievementDef
var kits: Dictionary = {}          # id -> KitDef
var skins: Dictionary = {}         # id -> SkinDef
var records: Dictionary = {}       # id -> RecordDef
var places: Dictionary = {}        # id -> PlaceDef
var commands: Dictionary = {}  # id -> CommandDef, the mods' console commands
var hints: Dictionary = {}     # id -> HintDef, hints for a newcomer (FirstHints)
var access_presets: Dictionary = {}  # id -> {"name_key", "values"}, the mods' ready sets of accessibility settings
var actions: Dictionary = {}   # id -> ActionDef, keys of mods
var damage_types: Dictionary = {}  # id -> DamageTypeDef, the mods' beside physical, magical and pure
var currencies: Dictionary = {}  # id -> CurrencyDef, the mods' beside gold
var threats: Dictionary = {}  # id -> ThreatDef, the stages the HUD names the difficulty by
## [kind, id, mod it was of, mod that replaced it] of every definition one mod took from another.
var replaced: Array = []
var screens: Dictionary = {}     # id -> {"title_key", "build", "width", "mod_id"}, pages of mods (ModScreen)
var ping_kinds: Dictionary = {} # id -> PingDef, what players can mark (Pings)
var phrases: Dictionary = {}   # id -> PhraseDef, quick phrases of the chat
## Ids of the actions that travel in the input frame, sorted (ActionDef.bit).
var shared_actions: Array[String] = []
var movement: Dictionary = {}  # PlayerMotor.TUNING key -> value
var dials: Dictionary = {}     # id -> DialDef, the mods' own (the game's: Dials.GAME)
var dial_base: Dictionary = {} # mod id -> {dial id: value}, what mods set as they load
var rule_base: Dictionary = {} # mod id -> {rule id: value}, the same for rules; in load order
## What mods add to the predicted movement state: name -> its value at first, and the names, sorted.
var motor_state: Dictionary = {}
var motor_fields: Array = []
## The mods' paths and vehicles of moving platforms (Platforms): id -> func, id -> {"drive", "predict"}.
var platform_paths: Dictionary = {}
var platform_drives: Dictionary = {}
var motor_owners: Dictionary = {} # name -> the mod that added it
var level_pieces: Dictionary = {} # id -> LevelPieceDef
var vfx: Dictionary = {}        # id -> VfxDef, the mods' visual effects and changes to the game's (Fx)
var animations: Dictionary = {} # id -> AnimationDef, the mods' hero animations
var map_objects: Dictionary = {} # id -> MapObjectDef
var map_object_groups: Dictionary = {} # id -> {"count", "per_player", "mod_id"}
var entities: Dictionary = {} # id -> EntityDef
## Far scenery models the client places beyond the world edge: {"path", "min_distance", "max_distance", "count_min", "count_max"}.
var level_vista: Array[Dictionary] = []
## The tileable terrain and water textures of the level, from textures.json (see ModApi.level_textures):
## {"terrain": {set id -> {"albedo", "normal", "orm" (paths), "tile" (metres)}}, "water": {id -> {"file", "tile"}},
## "flip_green": bool}. Empty when no mod brings any: the terrain then keeps its vertex colours.
var level_textures: Dictionary = {}
var level_scatter: Dictionary = {} # kind ("grass", "flower", "bush", "pebble", "debris") -> Array of model paths


func register_stat(def: StatDef) -> void:
	_note_replaced("stat", stats.get(def.id), def)
	stats[def.id] = def


func register_rarity(def: RarityDef) -> void:
	_note_replaced("rarity", rarities.get(def.id), def)
	rarities[def.id] = def


func register_pack(def: PackDef) -> void:
	_note_replaced("pack", packs.get(def.id), def)
	packs[def.id] = def


func register_item(def: ItemDef) -> void:
	_note_replaced("item", items.get(def.id), def)
	items[def.id] = def


func register_enemy(def: EnemyDef) -> void:
	_note_replaced("enemy", enemies.get(def.id), def)
	enemies[def.id] = def


func register_enemy_attack(def: EnemyAttackDef) -> void:
	_note_replaced("enemy attack", enemy_attacks.get(def.id), def)
	enemy_attacks[def.id] = def


func register_mood(def: MoodDef) -> void:
	_note_replaced("mood", moods.get(def.id), def)
	moods[def.id] = def


func register_attack_shape(def: AttackShapeDef) -> void:
	_note_replaced("attack shape", attack_shapes.get(def.id), def)
	attack_shapes[def.id] = def


func register_camp(def: CampDef) -> void:
	_note_replaced("camp", camps.get(def.id), def)
	camps[def.id] = def


func register_alarm(def: AlarmDef) -> void:
	_note_replaced("alarm", alarms.get(def.id), def)
	alarms[def.id] = def


func register_elite(def: EliteDef) -> void:
	_note_replaced("elite", elites.get(def.id), def)
	elites[def.id] = def


func register_look(def: LookDef) -> void:
	_note_replaced("look", looks.get(def.id), def)
	looks[def.id] = def


func register_effect(def: EffectDef) -> void:
	_note_replaced("effect", effects.get(def.id), def)
	effects[def.id] = def


func register_ability(def: AbilityDef) -> void:
	_note_replaced("ability", abilities.get(def.id), def)
	abilities[def.id] = def


func register_character(def: CharacterDef) -> void:
	_note_replaced("character", characters.get(def.id), def)
	characters[def.id] = def


## The character with this id, or the default one (null when no mod registered any).
func character(id: String) -> CharacterDef:
	id = FormerIds.hero(id)
	if characters.has(id):
		return characters[id]
	return characters.values()[0] if not characters.is_empty() else null


## Replacing another mod's definition is allowed (that is how mods change base content); the log says so,
## which explains a lot when two mods disagree.
func _note_replaced(kind: String, old: Variant, def: Variant) -> void:
	if old != null and old.mod_id != def.mod_id:
		replaced.append([kind, def.id, old.mod_id, def.mod_id])
		print("[content] %s %s from %s replaced by %s" % [kind, def.id, old.mod_id, def.mod_id])
func register_map_object(def: MapObjectDef) -> void:
	_note_replaced("map object", map_objects.get(def.id), def)
	map_objects[def.id] = def


func register_entity(def: EntityDef) -> void:
	_note_replaced("entity", entities.get(def.id), def)
	entities[def.id] = def


func register_projectile(def: ProjectileDef) -> void:
	_note_replaced("projectile", projectiles.get(def.id), def)
	projectiles[def.id] = def


func register_sound(def: SoundDef) -> void:
	_note_replaced("sound", sounds.get(def.id), def)
	sounds[def.id] = def


func register_music(def: MusicDef) -> void:
	_note_replaced("music", music.get(def.id), def)
	music[def.id] = def


## Merges a textures description into level_textures: sets and water textures of a later call replace earlier ones.
## planet: only for that one.
func register_level_textures(data: Dictionary, planet: String = "") -> void:
	var into: Dictionary = level_textures if planet == "" else _dress_of(planet, "textures", {})
	for group: String in ["terrain", "water"]:
		var merged: Dictionary = into.get(group, {})
		merged.merge(data.get(group, {}), true)
		into[group] = merged
	into["flip_green"] = bool(data.get("flip_green", into.get("flip_green", false)))


func _dress_of(planet: String, kind: String, empty: Variant) -> Variant:
	var all: Dictionary = planet_dress.get_or_add(planet, {})
	return all.get_or_add(kind, empty)


func register_level_vista(entry: Dictionary, planet: String = "") -> void:
	if planet == "":
		level_vista.append(entry)
	else:
		_dress_of(planet, "vista", []).append(entry)


## Models (.glb paths) the client scatters over the terrain, per kind; a later call adds to the kind.
func register_level_scatter(kind: String, paths: Array, planet: String = "") -> void:
	var into: Dictionary = level_scatter if planet == "" else _dress_of(planet, "scatter", {})
	var list: Array = into.get(kind, [])
	for p: Variant in paths:
		if str(p) not in list:
			list.append(str(p))
	into[kind] = list


func register_ambience(def: AmbienceDef) -> void:
	_note_replaced("ambience", ambiences.get(def.id), def)
	ambiences[def.id] = def


func register_ambient_life(def: LifeDef) -> void:
	_note_replaced("ambient life", ambient_life.get(def.id), def)
	ambient_life[def.id] = def


func register_planet(def: PlanetDef) -> void:
	_note_replaced("planet", planets.get(def.id), def)
	planets[def.id] = def


func register_planet_mood(def: PlanetMoodDef) -> void:
	_note_replaced("planet mood", planet_moods.get(def.id), def)
	planet_moods[def.id] = def


func register_damage_type(def: DamageTypeDef) -> void:
	_note_replaced("damage type", damage_types.get(def.id), def)
	damage_types[def.id] = def


func register_currency(def: CurrencyDef) -> void:
	_note_replaced("currency", currencies.get(def.id), def)
	currencies[def.id] = def


func register_weather(def: WeatherDef) -> void:
	_note_replaced("weather", weathers.get(def.id), def)
	weathers[def.id] = def


func register_ground_mark(def: GroundMarkDef) -> void:
	_note_replaced("ground mark", ground_marks.get(def.id), def)
	ground_marks[def.id] = def


func register_threat(def: ThreatDef) -> void:
	_note_replaced("threat stage", threats.get(def.id), def)
	threats[def.id] = def


func register_vfx(def: VfxDef) -> void:
	_note_replaced("effect look", vfx.get(def.id), def)
	vfx[def.id] = def


func register_animation(def: AnimationDef) -> void:
	_note_replaced("animation", animations.get(def.id), def)
	animations.erase(def.id)  # the last one registered for a state wins: keep the order
	animations[def.id] = def


func register_mode(def: GameModeDef) -> void:
	_note_replaced("mode", modes.get(def.id), def)
	modes[def.id] = def


func register_team(def: TeamDef) -> void:
	_note_replaced("team", teams.get(def.id), def)
	teams[def.id] = def


func register_difficulty(def: DifficultyDef) -> void:
	_note_replaced("difficulty", difficulties.get(def.id), def)
	difficulties[def.id] = def


func register_modifier(def: ModifierDef) -> void:
	_note_replaced("modifier", modifiers.get(def.id), def)
	modifiers[def.id] = def


func register_achievement(def: AchievementDef) -> void:
	_note_replaced("achievement", achievements.get(def.id), def)
	achievements[def.id] = def


func register_kit(def: KitDef) -> void:
	_note_replaced("kit", kits.get(def.id), def)
	kits[def.id] = def


func register_skin(def: SkinDef) -> void:
	_note_replaced("skin", skins.get(def.id), def)
	skins[def.id] = def


func register_record(def: RecordDef) -> void:
	_note_replaced("record", records.get(def.id), def)
	records[def.id] = def


func register_place(def: PlaceDef) -> void:
	_note_replaced("place", places.get(def.id), def)
	places[def.id] = def


func register_intro(def: IntroDef) -> void:
	_note_replaced("intro", intro, def)
	intro = def


func register_ending(def: EndingDef) -> void:
	_note_replaced("ending", endings.get(def.id), def)
	endings[def.id] = def


func register_action(def: ActionDef) -> void:
	_note_replaced("action", actions.get(def.id), def)
	actions[def.id] = def
	shared_actions.erase(def.id)
	if def.shared:
		shared_actions.append(def.id)
		shared_actions.sort()


func register_hint(def: HintDef) -> void:
	_note_replaced("hint", hints.get(def.id), def)
	hints[def.id] = def


func register_ping_kind(def: PingDef) -> void:
	_note_replaced("ping kind", ping_kinds.get(def.id), def)
	ping_kinds[def.id] = def


func register_phrase(def: PhraseDef) -> void:
	_note_replaced("phrase", phrases.get(def.id), def)
	phrases[def.id] = def


func register_command(def: CommandDef) -> void:
	_note_replaced("command", commands.get(def.id), def)
	commands[def.id] = def


func register_motor_field(field: String, value: Variant, mod_id: String = "") -> void:
	motor_state[field] = value
	motor_owners[field] = mod_id
	motor_fields = motor_state.keys()
	motor_fields.sort()


func register_level_piece(def: LevelPieceDef) -> void:
	_note_replaced("level piece", level_pieces.get(def.id), def)
	level_pieces[def.id] = def


## The level pieces in a stable order (sorted by id), the same wherever the same mods are loaded.
func level_piece_list() -> Array[LevelPieceDef]:
	var ids: Array = level_pieces.keys()
	ids.sort()
	var out: Array[LevelPieceDef] = []
	for id: String in ids:
		out.append(level_pieces[id])
	return out


func items_of_rarity(rarity: String) -> Array:
	var out: Array = []
	for def: ItemDef in items.values():
		if def.rarity == rarity:
			out.append(def)
	return out


## The chance of every pack against the others in a chest: pack id -> weight, 0 for one this server leaves out of the
## run or one of `left_out`: the packs a player has switched off (Player.packs_off), or those the whole group has
## (World.shared_packs_off).
func pack_weights(left_out: Array = []) -> Dictionary:
	var out := {}
	for def: PackDef in packs.values():
		out[def.id] = def.weight if RunOptions.has_pack(def.id) and def.id not in left_out else 0.0
	return out


## The name of the pack an item belongs to, "" for none.
func pack_name(def: ItemDef) -> String:
	var pack: PackDef = packs.get(def.pack)
	return Describe.label(pack.name_key, pack.id) if pack else ""


## Items every character gets from the game (ItemDef.innate): item id -> 1. character_id: without those this one does not
## get (CharacterDef.without).
func innate_items(character_id: String = "") -> Dictionary:
	var out: Dictionary = {}
	var who: CharacterDef = characters.get(character_id)
	for def: ItemDef in items.values():
		if def.innate and not (who and who.without.has(def.id)):
			out[def.id] = 1
	return out


## Only the items the player is shown (ItemDef.hidden ones left out), in the same order.
func visible_items(owned: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for item_id: String in owned:
		var def: ItemDef = items.get(item_id)
		if def and not def.hidden:
			out[item_id] = owned[item_id]
	return out


## The owned items a character has from the start and is told about: hidden ones that belong to a pack.
func inborn_items(owned: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for item_id: String in owned:
		var def: ItemDef = items.get(item_id)
		if def and def.hidden and def.pack != "":
			out[item_id] = owned[item_id]
	return out


## The inborn item this one is a variation of (ItemDef.variant_of), or itself.
func root_of(item_id: String) -> String:
	var def: ItemDef = items.get(item_id)
	return def.variant_of if def and def.variant_of != "" else item_id


## The ids of the variations of an inborn item, in the order they were registered.
func variations(root: String) -> Array[String]:
	var out: Array[String] = []
	for def: ItemDef in items.values():
		if def.variant_of == root and not def.archived:
			out.append(def.id)
	return out


## The owned items that are inborn skills working by themselves (sprint, a passive): nothing to press.
func inborn_passives(owned: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var inborn := inborn_items(owned)
	for item_id: String in owned:
		var def: ItemDef = items.get(item_id)
		if def and def.ability == "" and (inborn.has(item_id) or def.innate):
			out[item_id] = owned[item_id]
	return out


func rarity_name(rarity: String) -> String:
	var def: RarityDef = rarities.get(rarity)
	return Describe.label(def.name_key, def.id) if def else rarity


func rarity_color(rarity: String) -> Color:
	var def: RarityDef = rarities.get(rarity)
	return Access.color(def.color, def.blind_colors) if def else Color.WHITE


## The shape that goes with the colour.
func rarity_mark(rarity: String) -> String:
	var def: RarityDef = rarities.get(rarity)
	return def.mark if def else "square"


func clear() -> void:
	ModSettings.clear()
	ContentPatches.clear()
	replaced.clear()
	damage_types.clear()
	currencies.clear()
	threats.clear()
	screens.clear()
	stats.clear()
	rarities.clear()
	packs.clear()
	items.clear()
	enemies.clear()
	effects.clear()
	abilities.clear()
	characters.clear()
	projectiles.clear()
	sounds.clear()
	enemy_attacks.clear()
	attack_shapes.clear()
	moods.clear()
	alarms.clear()
	camps.clear()
	elites.clear()
	looks.clear()
	music.clear()
	actions.clear()
	commands.clear()
	intro = null
	endings.clear()
	hints.clear()
	ping_kinds.clear()
	phrases.clear()
	access_presets.clear()
	modes.clear()
	teams.clear()
	difficulties.clear()
	modifiers.clear()
	achievements.clear()
	kits.clear()
	skins.clear()
	records.clear()
	places.clear()
	planets.clear()
	fauna.clear()
	journey_route.clear()
	weathers.clear()
	ground_marks.clear()
	vfx.clear()
	animations.clear()
	planet_dress.clear()
	planet_moods.clear()
	shared_actions.clear()
	movement.clear()
	dials.clear()
	dial_base.clear()
	rule_base.clear()
	Dials.refresh()
	motor_state.clear()
	motor_fields.clear()
	platform_paths.clear()
	platform_drives.clear()
	motor_owners.clear()
	level_pieces.clear()
	PieceSolid.forget()
	map_objects.clear()
	map_object_groups.clear()
	entities.clear()
	level_scatter.clear()
	level_vista.clear()
	level_textures.clear()
