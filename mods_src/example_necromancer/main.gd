extends ModBase
## Example mod: allies. A bell raises a freshly killed enemy as a minion of whoever rings it, for half a minute; a
## thread wins a living one over for ten seconds. All of it is the server's work: the game shows allies by itself.

## Seconds a corpse can still be raised, how near the bell must be, metres, and how long the minion lasts.
const CORPSE_TIME := 10.0
const RAISE_REACH := 10.0
const MINION_TIME := 30.0
const CHARM_TIME := 10.0
const CHARM_REACH := 30.0
## The corpses remembered at once.
const CORPSES := 16

## [def id, position, World.run_time of the death], the newest last.
var _corpses: Array = []


func _mod_init() -> void:
	api.ability({"id": "example_raise", "cooldown": 8.0, "mana_cost": 25.0, "use": _raise, "color": Color(0.6, 1.0, 0.7)})
	api.ability({"id": "example_charm", "cooldown": 15.0, "mana_cost": 30.0, "use": _charm, "reach": CHARM_REACH,
		"color": Color(1.0, 0.35, 0.45)})
	# Every item belongs to a pack: a chest draws the pack first, by its weight against the others.
	api.pack({"id": "example_necromancy", "weight": 10.0})
	for pair: Array in [["example_bone_bell", "example_raise"], ["example_red_thread", "example_charm"]]:
		api.item({"id": pair[0], "pack": "example_necromancy", "rarity": "green", "ability": pair[1],
			"enemy_allowed": false})
	api.on("enemy.killed", _on_killed)


func _on_killed(ctx: Dictionary) -> void:
	var def: EnemyDef = Content.enemies[ctx.def_id]
	# A boss is not to be raised, nor what never walked (a nest, a beacon).
	if not def.boss.is_empty() or def.speed <= 0.0:
		return
	_corpses.append([ctx.def_id, ctx.position, (ctx.world as World).run_time])
	if _corpses.size() > CORPSES:
		_corpses.pop_front()


func _raise(world: World, caster: Dictionary, _stacks: int) -> void:
	var here := world.ref_pos(caster)
	var best := -1
	for k in _corpses.size():
		var age: float = world.run_time - float(_corpses[k][2])
		# A negative age: left over from the run before.
		if age >= 0.0 and age <= CORPSE_TIME and here.distance_to(_corpses[k][1]) <= RAISE_REACH \
				and (best < 0 or here.distance_to(_corpses[k][1]) < here.distance_to(_corpses[best][1])):
			best = k
	if best < 0:
		return
	var slot := world.spawn_ally(_corpses[best][0], _corpses[best][1], caster)
	if slot < 0:
		return  # No room for another ally: the corpse stays.
	_corpses.remove_at(best)
	var gen := world.enemies.gen[slot]
	# It falls by itself when its time is out; a new level or run takes it anyway.
	world.after(MINION_TIME, func() -> void:
		if world.enemies.alive[slot] == 1 and world.enemies.gen[slot] == gen:
			Combat.deal(world, {"kind": "none", "id": 0}, {"kind": "enemy", "id": slot}, 1e9, "pure", 0.0))


func _charm(world: World, caster: Dictionary, _stacks: int) -> void:
	var aim := world.ref_aim(caster)
	var slot: int = world.aim_ray(aim.origin, aim.dir, CHARM_REACH, caster, 0.6).enemy
	if slot < 0:
		return
	var before := world.enemies.side_of(slot)
	# False for a boss, and when there are too many allies already.
	if not world.enemies.set_side(slot, "players", caster):
		return
	var gen := world.enemies.gen[slot]
	world.after(CHARM_TIME, func() -> void:
		if world.enemies.alive[slot] == 1 and world.enemies.gen[slot] == gen:
			world.enemies.set_side(slot, before))
