extends RefCounted
## For the tests of what the enemies go by without their heads (mods/core/warband): moods, swarms, flocks and hordes, a
## boss that draws its attacks, blows and shots at where a hero stands. All of that is the game's as well, in runs with
## the modifier "mindless" and for whoever is left out (EnemyDef.warband).


## No enemy that is there by now thinks. After Mods.load_all, before the World.
static func off() -> void:
	for def: EnemyDef in Content.enemies.values():
		def.warband = false
