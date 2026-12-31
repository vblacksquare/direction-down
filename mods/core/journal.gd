extends RefCounted
## The journal of the base game: the records that tell the story, the places, and the stone of the ancients that
## stands far from the landing and holds the records nothing else gives. Creatures, cards and planets are in the
## journal by themselves.

## Where the stone is put: the farthest from the landing of this many places.
const STONE_TRIES := 10
## Metres of open, fairly level ground it needs round it.
const STONE_ROOM := 0.6
const Altars := preload("altars.gd")

var api: ModApi
var _order := 0


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	_stone()
	_records()
	_places()


func _stone() -> void:
	api.map_object({"id": "record_stone", "count": 1, "placement": _far_from_landing, "model": "models/record_stone.glb",
		"body_size": Vector3(4.7, 6.5, 3.1), "scale": Altars.STRUCTURE_SCALE, "upright": true, "obstacle": true, "bot": false, "mark": "dot", "sound": "altar_use", "voice": "voice_stone",
		"glow": Color(0.92, 0.95, 1.0), "color": Color(0.45, 0.45, 0.43), "trim": Color(0.6, 0.56, 0.46),
		"hint": _hint, "report": _report})


static func _far_from_landing(level: Level, rng: RandomNumberGenerator) -> Variant:
	var best := level.ground_point(rng, STONE_ROOM)
	for i in STONE_TRIES - 1:
		var other := level.ground_point(rng, STONE_ROOM)
		if Vector2(other.x, other.z).length_squared() > Vector2(best.x, best.z).length_squared():
			best = other
	return best


static func _hint(_world: World, _p: Player, _object: Dictionary) -> String:
	return String(TranslationServer.translate("JOURNAL_STONE_HINT"))


static func _report(_world: World, _p: Player, _object: Dictionary, _result: Dictionary) -> Array:
	return ["JOURNAL_STONE_READ"]


func _record(id: String, found_by: String, extra: Dictionary = {}) -> void:
	var d := {"id": id, "found_by": found_by, "order": _order}
	d.merge(extra, true)
	_order += 1
	api.record(d)


## In the order of the story. Those of the stone come one for each stone read.
func _records() -> void:
	var stone := "object:record_stone"
	_record("briefing", "planet:first")
	_record("stone_first", stone)
	_record("order", "cleared:1")
	_record("stone_root", stone)
	_record("stone_stones", stone)
	_record("bowl", "object:altar_blood")
	_record("airlock", "revived")
	_record("stone_letter", stone)
	_record("log", "cleared:2")
	_record("stone_axe", stone)
	_record("nest", "camp:nest", {"needs": {"camps": ["nest"]}})
	_record("scout", "died")
	_record("stone_answer", stone)
	_record("outpost", "camp:outpost", {"needs": {"camps": ["outpost"]}})
	_record("post", "object:altar_challenge")
	_record("harbour", "planet:ashen_coast", {"needs": {"planets": ["ashen_coast"]}})
	_record("last_city", "planet:native_city", {"needs": {"planets": ["native_city"]}})
	_record("letter", "cleared:3")
	_record("stone_tree", stone)
	_record("biologist", "boss:rotten_treant")
	_record("chain_order", "boss:guardian", {"needs": {"planets": ["native_city"]}})
	_record("stone_stayed", stone)
	_record("stone_left", stone)
	_record("return", "won")
	_record("stone_last", stone)
	# The end of the chapter.
	var at_threshold := {"needs": {"planets": ["threshold"]}}
	_record("station", "planet:threshold", at_threshold)
	_record("guard_plate", "seen:threshold_holder", at_threshold)
	_record("dock_report", "boss:threshold_holder", at_threshold)
	_record("carried_out", "left:threshold", at_threshold)
	_record("on_watch", "held:threshold", at_threshold)


func _place(id: String, found_by: String, extra: Dictionary = {}) -> void:
	var d := {"id": id, "found_by": found_by, "order": _order}
	d.merge(extra, true)
	_order += 1
	api.place(d)


func _places() -> void:
	_place("record_stone", "object:record_stone")
	_place("altar_blood", "object:altar_blood")
	_place("altar_chance", "object:altar_chance")
	_place("altar_challenge", "object:altar_challenge")
	_place("terminal", "object:terminal")
	_place("exchanger", "object:exchanger")
	_place("nest", "camp:nest", {"needs": {"camps": ["nest"]}})
	_place("outpost", "camp:outpost", {"needs": {"camps": ["outpost"]}})
