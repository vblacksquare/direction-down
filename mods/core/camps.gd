extends RefCounted
## The camps of the first planet: the nests of its fauna and the outposts of its army, with their cores and the
## caches that open when they are cleared. A mod adds its own the same way (ModApi.camp).

var api: ModApi


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	_register_cores()
	_register_caches()
	_register_camps()


## What stands in the middle of a camp: an enemy that neither walks nor strikes, never bought by the director.
func _register_cores() -> void:
	var still := {"speed": 0.0, "damage": 0.0, "attack_range": 0.0, "weight": 0.0, "control_resist": 100.0,
		"behavior": _still, "behavior_apart": true}
	api.enemy(_with(still, {"id": "nest_heart", "faction": "fauna", "health": 420.0, "radius": 1.3, "height": 2.2,
		"cost": 40.0, "gold": 25.0, "model": "models/nest_heart.glb", "death_sound": "spider_death"}))
	api.enemy(_with(still, {"id": "army_beacon", "faction": "army", "health": 620.0, "radius": 0.9, "height": 5.0,
		"cost": 60.0, "gold": 35.0, "model": "models/army_beacon.glb", "death_sound": "army_death"}))


func _still(_turn: EnemyTurn) -> bool:
	return true


func _register_caches() -> void:
	var cache := {"model": "models/chest.glb", "mark": "", "sound": "chest_open", "bot": false, "per_player": true,
		"body_size": Vector3(1.3, 1.05, 0.9), "scale": 1.15, "can_use": _refuse, "hint": _hint, "cost": 0.0}
	api.map_object(_with(cache, {"id": "nest_cache", "gold": 10.0, "rarity": "green", "roll_tier": "small",
		"rarities": {"white": 65.0, "green": 24.0, "epic": 10.0, "red": 1.0}, "color": Color(0.22, 0.13, 0.11),
		"trim": Color(0.5, 0.27, 0.1)}))
	api.map_object(_with(cache, {"id": "outpost_cache", "gold": 20.0, "rarity": "epic", "roll_tier": "large",
		"rarities": {"green": 55.0, "epic": 110.0 / 3.0, "red": 25.0 / 3.0}, "color": Color(0.1, 0.085, 0.14),
		"trim": Color(0.55, 0.12, 0.3)}))


func _refuse(_world: World, _player: Player, object: Dictionary) -> String:
	return "" if object.state.get("open", false) else "HUD_CAMP_LOCKED"


func _hint(_world: World, _player: Player, object: Dictionary) -> String:
	if not object.state.get("open", false):
		return String(TranslationServer.translate("HUD_CAMP_LOCKED"))
	return String(TranslationServer.translate("HUD_CAMP_CACHE"))


func _register_camps() -> void:
	api.camp({"id": "nest", "count": 2, "min_from_start": 45.0, "spacing": 60.0, "radius": 6.0, "wake": 20.0,
		"leash": 32.0, "core": "nest_heart", "guards": {"spider": 6, "wisp": 2}, "per_player": 0.5,
		"cache": "nest_cache", "gold": 30.0, "mark": "nest", "color": Color(1.0, 0.55, 0.12),
		"reinforce": {"first": 3.0, "every": 9.0, "squad": {"spider": 3}, "max": 6, "waves": 4,
			"sound": "spider_attack"}})
	api.camp({"id": "outpost", "count": 1, "min_from_start": 70.0, "spacing": 80.0, "radius": 7.0, "wake": 26.0,
		"leash": 40.0, "core": "army_beacon",
		"guards": {"army_bulwark": 2, "army_mortar": 1, "army_herald": 1, "army_stinger": 2}, "per_player": 0.34,
		"cache": "outpost_cache", "gold": 70.0, "mark": "outpost", "color": Color(1.0, 0.28, 0.08),
		"reinforce": {"first": 5.0, "every": 14.0, "squad": {"army_bulwark": 1, "army_stinger": 2}, "max": 6,
			"waves": 4, "sound": "army_rally", "vfx": "shockwave", "look": {"color": Color(1.0, 0.2, 0.05), "duration": 1.6}}})


static func _with(base: Dictionary, extra: Dictionary) -> Dictionary:
	var out := base.duplicate()
	out.merge(extra, true)
	return out
