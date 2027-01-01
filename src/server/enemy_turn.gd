class_name EnemyTurn
extends RefCounted
## What an enemy's own behaviour (EnemyDef.behavior) or one of its moods (MoodDef.steer) knows and decides. The game walks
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
## Itself, as world.enemies has it, but at hand: where it stands, which way it looks (radians), how far its basic attack
## goes, and how fast it goes and turns next to usual (below 1 while it is slowed). A behaviour that is asked on several
## cores at once is quicker with these: whatever goes through `world` the cores wait for each other to read.
var position := Vector3.ZERO
var yaw := 0.0
var reach := 0.0
var pace := 1.0

## Moods only (MoodDef.steer). side: -1 or 1, the way round it goes, kept by the game and changed with every shot of a
## ranged enemy (set it to turn round). keep: the range a ranged one likes, 0 for melee. mood_time: seconds it has been in the mood. lift: metres over (or under) its height a flyer is to hang.
var side := 1.0
var keep := 0.0
var mood_time := 0.0
var lift := 0.0

## The decision: where to go (flat, 1 long for full speed; zero to stand) and which way to look (zero: where it goes).
var direction := Vector3.ZERO
var facing := Vector3.ZERO

var _targets: Array = []
## Who asks, where a behaviour is asked apart (EnemyDef.behavior_apart): what it wants done is only written down there.
var _thinker: EnemyThinker


## The target as a body: {"kind": "player" or "enemy", "id"}.
func target_body() -> Dictionary:
	return world.enemies.sides.body(target)


## The way to the target: straight, or round what is in the way.
func way() -> Vector3:
	return _thinker.turn_way() if _thinker else world.enemies.way_to(enemy, target, target_position)


func to_target() -> Vector3:
	var to := target_position - (position if _thinker else world.enemies.pos[enemy])
	return Vector3(to.x, 0.0, to.z).normalized()


## Starts the enemy's basic attack (melee or its projectile) if it is ready and the target in reach.
func attack() -> bool:
	return _thinker.turn_attack() if _thinker \
		else world.enemies.try_attack(enemy, target, target_position, distance, _targets)


## Starts a telegraphed attack (EnemyAttackDef), whether or not an item gives it, unless it is still on its cooldown.
## The enemy stands still until it is over.
func cast(attack_id: String) -> bool:
	if _thinker:
		return _thinker.turn_wish(false, attack_id)
	var def: EnemyAttackDef = Content.enemy_attacks.get(attack_id)
	if not is_instance_valid(def) or not world.enemies.ready_for(enemy, attack_id):
		return false
	if not world.enemy_attacks.cast(def, enemy, world.enemies.pos[enemy]):
		return false
	world.enemies.cool_down(enemy, attack_id, def.cooldown)
	return true


## Uses an ability (AbilityDef.use) at the target, whether or not an item gives it, unless it is still on its cooldown.
func use_ability(ability_id: String) -> bool:
	if _thinker:
		return _thinker.turn_wish(true, ability_id)
	var def: AbilityDef = Content.abilities.get(ability_id)
	if not is_instance_valid(def) or not def.use.is_valid() or not world.enemies.ready_for(enemy, "ability " + ability_id):
		return false
	world.enemies.cool_down(enemy, "ability " + ability_id, def.cooldown)
	world.enemy_attacks.use_ability(def, enemy, target_position, world.enemies.sides.size_of(target))
	return true
