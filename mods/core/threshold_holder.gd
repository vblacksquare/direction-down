extends RefCounted
## The boss of the Threshold and of the chapter, the Holder (Держащий): the last of those who guarded the living
## planets. One arm holds the black hole by its chains, the other fights. (A stand-in until the real one is made.)

const Site := preload("threshold_site.gd")

const ID := Site.BOSS


static func register(api: ModApi) -> void:
	api.enemy({"id": ID, "health": 4000.0, "speed": 2.3, "attack_range": 5.0, "radius": 3.0, "height": 11.0,
		"stats": {"size_pct": 50.0, "damage_pct": 30.0}, "cost": 0.0, "weight": 0.0, "gold": 220.0, "control_resist": 80.0,
		"color": Color(0.3, 0.32, 0.35), "model": "models/hollow_pillar.glb",
		"boss": {"planets": [Site.ID], "phases": [{"below": 1.0, "items": {"pillar_fists": 1}}], "health_per_player": 0.8,
			"health_per_difficulty": 2.15, "health_difficulty_power": 1.3, "line_key": "ENEMY_THRESHOLD_HOLDER_LINE",
			"director_rate": 0.25, "finale": "evacuation"}})
