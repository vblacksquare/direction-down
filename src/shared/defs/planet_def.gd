class_name PlanetDef
extends RefCounted
## Where a level lies: its air and light, what it is made and dressed of, and what lays it out. The server names the planet
## of each level (Stages.info); "" is the first planet, which is whatever the mods registered without one.

## The name_key of the first planet, which has no PlanetDef.
const FIRST_NAME_KEY := "PLANET_FIRST"

## The planet of the level this process built last; null for the first one.
static var current: PlanetDef

var id := ""
## Texts: its name and the line under it, shown as a level begins (PlanetTitle).
var name_key := ""
var desc_key := ""
## A picture of it, a file of the mod (.png, .jpg, .webp), wider than high: on the lobby's cards of the modes that begin
## here and bring none of their own.
var picture := ""
## LevelAtmosphere.DEFAULTS key -> value: what differs from the first planet.
var atmosphere: Dictionary = {}
## LevelGenerator.DEFAULT_RULES key -> value; "level.rules" may still change them.
var rules: Dictionary = {}
## Folders of the mod, as for ModApi.level_blocks, level_textures, level_scatter and level_vista, for this planet only.
## What a planet has no textures, scatter kind or vista of its own for, it takes from the first one.
var blocks := ""
var textures := ""
var scatter := ""
var vista := ""
## Also built of the pieces that belong to no planet in particular.
var common_pieces := true
## Whether the story's journey comes here (Journey.route): 0 or more, it does; negative, it does not. The planets of a run
## are drawn (Journey.planet_at); only in a mode with a planet of its own they follow by this number, the first planet 0.
var journey_order := 100
## The journey is over here (Journey): a drawn run flies here after the planets of its round, always, and nowhere from
## here. Such a planet is not drawn among the others, whatever its journey_order.
var journey_end := false
## Such an end is not on the ship's way: no run is flown there, round follows round, until something on a planet leads
## there by another way (Journey.cross).
var journey_hidden := false
## Living green land: a run may begin here (Journey.planet_at). The first planet, which has no PlanetDef, always may.
var green := false
## The bosses that wait on it (EnemyDef ids with a `boss`): the boss point brings one of them. Empty: one of those no
## planet names. The dictionary's "boss" may be one id or an array of them; [] leaves no boss point at all.
var bosses: Array[String] = []
var has_boss := true
## func(run_seed: int, pieces: Array[LevelPieceDef], rules: Dictionary) -> LevelGenerator.Layout, instead of
## LevelGenerator.generate. The server and every client call it: the same arguments must give the same layout.
var generator := Callable()
## The generator touches nothing but its arguments: it may run on the level's worker thread, so the loading screen does
## not stand still for it and a journey makes the level ahead. Its rules then carry `parallel`: false, keep off the
## worker pool, the level is being made ahead while a match goes on.
var generator_threaded := false
## Clients join the meshes of the pieces that share a material, square by square (LevelMerge): for a level of
## hundreds of small pieces. A shader of such a piece reads its place from CUSTOM0.xyz, not from MODEL_MATRIX.
var merge_pieces := false
## func(layout: LevelGenerator.Layout, pieces: Array[LevelPieceDef], rules: Dictionary, run_seed: int) -> void: reshapes
## the ground of a layout once it is made (also one of `generator`). The server and every client call it, maybe on a
## worker thread: pure data, the same arguments must give the same ground.
var shape := Callable()
## A sea that comes and goes and slows whoever stands in it: TideClock.DEFAULTS key -> value. {}: no tide.
var tide: Dictionary = {}
## Enemy id -> its weight here: of the enemies of the faction "fauna" only those named live on this planet (Fauna).
## Empty: every enemy by its own `weight`.
var fauna: Dictionary = {}
## WeatherDef id -> its chance here; what is not named never comes. Empty: every weather by its own `weight`.
var weather: Dictionary = {}
## The chance, 0 to 1, that the weather turns into another one, once, while the level is played.
var weather_change := WeatherClock.CHANGE_CHANCE
## AmbienceDef ids heard on this planet, and no others. Empty: every one that names no planet, or names this one.
var ambience: Array = []
## LifeDef ids seen on this planet, and no others; the same way.
var ambient_life: Array = []
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	name_key = str(d.get("name_key", "PLANET_" + id.to_upper()))
	desc_key = str(d.get("desc_key", name_key + "_DESC"))
	picture = str(d.get("picture", ""))
	atmosphere = d.get("atmosphere", {})
	rules = d.get("rules", {})
	blocks = str(d.get("blocks", ""))
	textures = str(d.get("textures", ""))
	scatter = str(d.get("scatter", ""))
	vista = str(d.get("vista", ""))
	common_pieces = bool(d.get("common_pieces", true))
	journey_order = int(d.get("journey_order", journey_order))
	journey_end = bool(d.get("journey_end", false))
	journey_hidden = bool(d.get("journey_hidden", false))
	green = bool(d.get("green", false))
	var waiting: Variant = d.get("boss")
	has_boss = not (waiting is Array and (waiting as Array).is_empty())
	if waiting != null:
		for id: Variant in (waiting if waiting is Array else [waiting]):
			bosses.append(str(id))
	generator = d.get("generator", Callable())
	generator_threaded = bool(d.get("generator_threaded", false))
	merge_pieces = bool(d.get("merge_pieces", false))
	shape = d.get("shape", Callable())
	tide = d.get("tide", {})
	weather = d.get("weather", {})
	fauna = d.get("fauna", {})
	weather_change = clampf(float(d.get("weather_change", weather_change)), 0.0, 1.0)
	ambience = d.get("ambience", [])
	ambient_life = d.get("ambient_life", [])
	mod_id = p_mod_id


## The name of `planet` (null: the first), "" if nobody has written one.
static func title_of(planet: PlanetDef) -> String:
	return _text(planet.name_key if planet else FIRST_NAME_KEY)


## The line under its name, "" for none.
static func line_of(planet: PlanetDef) -> String:
	return _text(planet.desc_key if planet else FIRST_NAME_KEY + "_DESC")


## What the fog past the border of its map says (BorderWords): its own words under its name_key + "_BORDER", else everyone's.
static func border_words_of(planet: PlanetDef) -> String:
	var own := _text((planet.name_key if planet else FIRST_NAME_KEY) + "_BORDER")
	return own if own != "" else _text("BORDER_WORDS")


static func _text(key: String) -> String:
	var text := str(TranslationServer.translate(key))
	return "" if text == key else text


## The pieces a level of `planet` (null: the first) is built of.
static func pieces_of(planet: PlanetDef) -> Array[LevelPieceDef]:
	var out: Array[LevelPieceDef] = []
	for piece in Content.level_piece_list():
		if piece.planets.is_empty():
			if planet == null or planet.common_pieces:
				out.append(piece)
		elif planet and planet.id in piece.planets:
			out.append(piece)
	return LevelBuiltinPieces.all() if out.is_empty() else out


## What the clients dress the current planet with: Content.level_textures, level_scatter or level_vista with its own over it.
static func dress(kind: String) -> Variant:
	var common: Variant = Content.get("level_" + kind)
	var own: Variant = Content.planet_dress.get(current.id, {}).get(kind) if current else null
	if own == null:
		return common
	if kind == "vista":
		return own
	var out: Dictionary = (common as Dictionary).duplicate()
	for key: String in own:
		# Texture sets one by one, so a planet may bring only another ground.
		out[key] = (out[key] as Dictionary).merged(own[key], true) if own[key] is Dictionary and out.has(key) else own[key]
	return out
