class_name EnemyTurn
extends RefCounted
## What an enemy's own behaviour (EnemyDef.behavior) knows and decides, once per update of that enemy. The game walks
## it there: walls, ledges, crowds, shoves, roots and stuns are not the behaviour's concern.
## One object serves all enemies, so keep nothing of it but `memory`.

var world: World
## The enemy: its slot in world.enemies (pos, hp, items, stats...).
var enemy := -1
## Seconds since its last update: longer than a tick for an enemy far from every player.
var delta := 0.0
## Whom it goes for: the nearest living player, unless sides or targeting say otherwise (EnemyWorld.set_side,
## World.set_targeting). `target` is a peer id, or below 0 for another enemy or an entity (target_body()); then where it stands and
## how far that is, level, metres.
var target := 0
var target_position := Vector3.ZERO
var distance := 0.0
## This enemy's own notes, kept until it dies.
var memory: Dictionary = {}

## The decision: where to go (flat, 1 long for full speed; zero to stand) and which way to look (zero: where it goes).
var direction := Vector3.ZERO
var facing := Vector3.ZERO

var _targets: Array = []


## The target as a body: {"kind": "player" or "enemy", "id"}.
func target_body() -> Dictionary:
	return world.enemies.sides.body(target)


## The way to the target: straight, or round what is in the way.
func way() -> Vector3:
	return world.enemies.way_to(enemy, target, target_position)


func to_target() -> Vector3:
	var to := target_position - world.enemies.pos[enemy]
	return Vector3(to.x, 0.0, to.z).normalized()


## Starts the enemy's basic attack (melee or its projectile) if it is ready and the target in reach.
func attack() -> bool:
	return world.enemies.try_attack(enemy, target, target_position, distance, _targets)


## Starts a telegraphed attack (EnemyAttackDef), whether or not an item gives it, unless it is still on its cooldown.
## The enemy stands still until it is over.
func cast(attack_id: String) -> bool:
	var def: EnemyAttackDef = Content.enemy_attacks.get(attack_id)
	if def == null or not world.enemies.ready_for(enemy, attack_id):
		return false
	if not world.enemy_attacks.cast(def, enemy, world.enemies.pos[enemy]):
		return false
	world.enemies.cool_down(enemy, attack_id, def.cooldown)
	return true


## Uses an ability (AbilityDef.use) at the target, whether or not an item gives it, unless it is still on its cooldown.
func use_ability(ability_id: String) -> bool:
	var def: AbilityDef = Content.abilities.get(ability_id)
	if def == null or not def.use.is_valid() or not world.enemies.ready_for(enemy, "ability " + ability_id):
		return false
	world.enemies.cool_down(enemy, "ability " + ability_id, def.cooldown)
	world.enemy_attacks.use_ability(def, enemy, target_position, world.enemies.sides.size_of(target))
	return true
