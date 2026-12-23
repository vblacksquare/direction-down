class_name Fauna
extends RefCounted
## Which creatures live on which planet, and how often the director picks them there.
##
## A planet may name its fauna with weights (PlanetDef.fauna), as it names its weather: of the enemies of the faction
## "fauna" only those named then live on it. A planet that names none has every enemy at its own weight
## (EnemyDef.weight), so a creature of weight 0 lives only where a planet names it. Mods add to a planet's list, or
## change it, with ModApi.fauna; "" is the first planet.

const FACTION := "fauna"


## The weight of `def` on the planet `planet_id`; 0 where it does not live.
static func weight(def: EnemyDef, planet_id: String) -> float:
	var added: Dictionary = Content.fauna.get(planet_id, {})
	if added.has(def.id):
		return maxf(float(added[def.id]), 0.0)
	var planet: PlanetDef = Content.planets.get(planet_id)
	if planet and not planet.fauna.is_empty() and def.faction == FACTION:
		return maxf(float(planet.fauna.get(def.id, 0.0)), 0.0)
	return def.weight


## Enemy id -> weight of everyone the director may buy on that planet (of the bosses only a mini-boss is bought).
static func of(planet_id: String) -> Dictionary:
	var out: Dictionary = {}
	for def: EnemyDef in Content.enemies.values():
		var w := weight(def, planet_id)
		if w > 0.0 and def.bought():
			out[def.id] = w
	return out
