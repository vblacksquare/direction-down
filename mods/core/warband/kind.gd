extends RefCounted
## What one kind of enemy knows of itself: its place in the formation and what its body can do. It is read off the
## definition, so an enemy of another mod finds its place by itself.

## STILL: a nest, a beacon, or one that is left out (EnemyDef.warband): nobody of the formation. FRONT: a shield, which goes first. BITE: light melee, which goes
## round. BRUTE: heavy melee, which goes straight. SHOOT: keeps off and fires. OWN: has a head of its own (it casts,
## dives, heals); the warband only holds it back, sends it in and keeps it out of harm.
enum Role { STILL, FRONT, BITE, BRUTE, SHOOT, OWN, BOSS }

## A body this wide or this hard to push does not skip aside.
const HEAVY_RADIUS := 0.85
const HEAVY_RESIST := 40.0
## Seconds between shots up to which waiting for the others' volley costs next to nothing.
const VOLLEY_COOLDOWN := 2.4

var def: EnemyDef
var role := Role.BITE
## 0 to 1: how likely it is to see a shot coming and get out of its way.
var nimble := 0.0
var in_volleys := false
## The behaviour the definition came with, and what it said of it.
var own := Callable()
var own_apart := false


func _init(p_def: EnemyDef) -> void:
	def = p_def
	own = def.behavior
	own_apart = def.behavior_apart
	role = _place()
	if role != Role.STILL and role != Role.BOSS and not _heavy() and def.guard.is_empty():
		nimble = clampf(def.speed / 8.0, 0.3, 0.75)
	in_volleys = role == Role.SHOOT and def.attack_cooldown <= VOLLEY_COOLDOWN


## Whether it goes at its prey hand to hand.
func bites() -> bool:
	return role == Role.FRONT or role == Role.BITE or role == Role.BRUTE


## Whether it has a head of its own and comes up to its prey on foot: a squad counts on it as on those who bite.
func closes() -> bool:
	return role == Role.OWN and def.preferred_range <= 0.0 and def.fly_height <= 0.0


func _heavy() -> bool:
	return def.radius >= HEAVY_RADIUS or def.control_resist >= HEAVY_RESIST


func _place() -> Role:
	if not def.warband:
		return Role.STILL
	if not def.boss.is_empty():
		return Role.BOSS
	if def.speed <= 0.05 or def.control_resist >= 100.0:
		return Role.STILL
	if not def.guard.is_empty():
		return Role.FRONT
	if own.is_valid():
		return Role.OWN
	if def.projectile != "":
		return Role.SHOOT
	return Role.BRUTE if _heavy() else Role.BITE
