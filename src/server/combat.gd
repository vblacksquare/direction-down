class_name Combat
## Damage pipeline, the same for players and enemies (server only).
##
## A reference to a body is {"kind": "player" | "enemy" | "entity", "id": int}
## (peer id for players, slot index for enemies, Entities' id). The attacker may also be {"kind": "none"}
## (damage left behind by a body that no longer exists).
##
## proc > 0 marks a real attack: it can crit, be evaded and trigger on-hit items.
## Item effects deal their extra damage with proc = 0 so they don't trigger each other endlessly.
##
## Order: damage_pct and crits ("damage.crit" sets their chance), "damage.before", evasion (physical attacks only), armor
## or magic resist (pure ignores both), "damage.apply", barriers, health, lifesteal ("lifesteal" for attacks, "spell_lifesteal"
## for the rest: abilities, item effects, damage over time), "damage.after".


static func deal(world: World, attacker: Dictionary, target: Dictionary, amount: float, dtype: String,
		proc: float = 1.0, tags: Dictionary = {}) -> Dictionary:
	if not world.ref_alive(target) or world.ref_invulnerable(target) \
			or (world.boss_fight and world.boss_fight.shielded(target)):
		return {}
	# An attack that went off again by itself (Abilities.repeats): what it sets off is its owner's like any other.
	if attacker.has("share"):
		amount *= float(attacker.share)
		proc *= float(attacker.share)
		attacker = {"kind": attacker.kind, "id": attacker.id}
	var sides := world.enemies.sides
	# One's own: teammates, allies, entities.
	var entity: bool = target.kind == "entity" or attacker.get("kind") == "entity"
	if (sides.allies > 0 or entity or world.teams.active) and world.teams.spares(attacker, target):
		return {}
	var a_stats: Dictionary = world.ref_stats(attacker)
	var t_stats: Dictionary = world.ref_stats(target)
	var ctx := {
		"world": world, "attacker": attacker, "target": target,
		"amount": amount * (1.0 + float(a_stats.get("damage_pct", 0.0)) / 100.0)
			* _dial("player" if (sides.allies > 0 or entity) and sides.fights_for_players(attacker)
				else attacker.get("kind", "none")),
		"type": dtype, "proc": proc, "tags": tags,
		"crits": 0, "evaded": false, "absorbed": 0.0, "killed": false, "cancel": false,
	}
	# What enemies' blows gain with the difficulty, before the hooks, which see what is about to land.
	if proc > 0.0 and _enemy_blow(world, attacker, target, tags):
		ctx.amount *= Dials.enemy_damage_growth(world.difficulty)
	if proc > 0.0:
		var chance := float(a_stats.get("crit_chance", 0.0)) / 100.0
		var mult := float(a_stats.get("crit_mult", 2.0))
		if Hooks.has_handlers("damage.crit"):
			var rolled := {"world": world, "attacker": attacker, "target": target, "amount": ctx.amount, "type": dtype,
				"proc": proc, "tags": tags, "chance": chance, "mult": mult, "cancel": false}
			Hooks.emit("damage.crit", rolled)
			chance = 0.0 if rolled.cancel else maxf(float(rolled.chance), 0.0)
			mult = float(rolled.mult)
		var crits := int(floor(chance))
		if roll(world, attacker, chance - floor(chance)):
			crits += 1
		if crits > 0:
			ctx.crits = crits
			ctx.amount *= 1.0 + (mult - 1.0) * crits

	# A shield bearer's cover: only against what a player strikes with.
	if proc > 0.0 and target.kind == "enemy" and not tags.get("dot", false) and (attacker.get("kind") == "player"
			or (sides.sided > 0 and attacker.get("kind") == "enemy" and sides.opposed(attacker.id, target.id))):
		world.enemy_roles.guard(ctx)
	Hooks.emit("damage.before", ctx)
	if ctx.cancel:
		return ctx

	var own: DamageTypeDef = Content.damage_types.get(ctx.type)
	if (ctx.type == "physical" or own and own.evadable) and proc > 0.0 \
			and world.rng.randf() * 100.0 < float(t_stats.get("evasion", 0.0)):
		ctx.evaded = true
		world.push_event(["evade", world.ref_pos(target)])
		return ctx

	match own.defence if own else str(ctx.type):
		"armor", "physical":
			ctx.amount *= 1.0 - StatBlock.armor_reduction(float(t_stats.get("armor", 0.0)) + world.ref_effect_armor(target)) \
				- world.ref_effect_resist(target) / 100.0
		"magic", "magical":
			ctx.amount *= 1.0 - (float(t_stats.get("magic_resist", 0.0)) + world.ref_effect_magic_resist(target)) / 100.0
		_:
			pass  # "pure" ignores defences
	if own and own.resist_stat != "":
		ctx.amount *= 1.0 - minf(float(t_stats.get(own.resist_stat, 0.0)), 100.0) / 100.0
	ctx.amount = maxf(ctx.amount, 0.0)
	Hooks.emit("damage.apply", ctx)
	if ctx.cancel:
		return ctx
	ctx.amount = maxf(float(ctx.amount), 0.0)
	# Barriers take their share first; `amount` stays the whole hit, `absorbed` is the barriers' part.
	ctx.absorbed = Barriers.absorb(world, target, ctx.type, ctx.amount)
	# A boss does not go past a phase that waits to be seen (EnemyDef.boss "gate").
	var hurt: float = ctx.amount - ctx.absorbed
	if world.boss_fight:
		hurt = minf(hurt, world.boss_fight.room(target))
	ctx.killed = world.ref_apply_damage(target, hurt)
	# The push, the interrupted attack and how the blow is to look (EnemyShoves).
	var blow := 0
	if target.kind == "enemy" and not tags.get("dot", false):
		blow = world.enemies.shoves.hit(attacker, target.id, ctx)

	var attacker_peer: int = attacker.id if attacker.kind == "player" else 0
	# Damage over time ticks on many bodies at once: only a few of its numbers are sent.
	var dot: bool = ctx.tags.get("dot", false)
	# "quiet": no damage number for this one (items in a horde show only a few).
	if not ctx.tags.get("quiet", false) and (not dot or world.take_dot_number()):
		var event := ["dmg", world.ref_pos(target), ctx.amount, ctx.crits, attacker_peer,
			# A mod's type keeps its colour over time as well. -1: a player was hit, -2: an entity.
			target.id if target.kind == "enemy" else (-2 if target.kind == "entity" else -1),
			"dot" if dot and not Content.damage_types.has(ctx.type) else ctx.type,
			target.id if target.kind == "player" else 0]
		if blow != 0:
			event.append(blow)
		world.push_event(event)

	var lifesteal := float(a_stats.get("lifesteal" if proc > 0.0 else "spell_lifesteal", 0.0))
	if lifesteal > 0.0 and world.ref_alive(attacker) and not tags.get("feeds_nothing", false):
		var back: float = ctx.amount * lifesteal / 100.0
		# Hits grow far faster than health: what returns to the heroes' side has an end a second.
		if attacker.kind == "player" or sides.fights_for_players(attacker):
			back = lifesteal_room(world, attacker, back)
		if back > 0.0:
			world.ref_heal(attacker, back, attacker, "lifesteal")

	Hooks.emit("damage.after", ctx)
	if target.kind == "entity":
		world.entities.struck(target.id, ctx)
	if ctx.killed:
		world.on_killed(attacker, target, ctx)
	return ctx


## What of `amount` the rule "lifesteal_cap" lets `body` have now: a second's worth at once at most, which fills up
## again as the run goes on. What it lets through is used up: cards that drink from their damage ask it too.
static func lifesteal_room(world: World, body: Dictionary, amount: float) -> float:
	var second := world.ref_max_health(body) * Dials.of("lifesteal_cap") / 100.0
	if second <= 0.0:
		return amount
	var key := world.encode_ref(body)
	var last: Array = world.lifesteal_room.get(key, [second, world.run_time])
	var room := minf(float(last[0]) + clampf(world.run_time - float(last[1]), 0.0, 1.0) * second, second)
	var taken := minf(amount, room)
	world.lifesteal_room[key] = [room - taken, world.run_time]
	return taken


## What the dials make of the damage of a side. That of nobody is the enemies': of one that is dead by now, mostly.
static func _dial(kind: String) -> float:
	return Dials.of("player_damage" if kind == "player" else "enemy_damage")


## Whether this is an enemy's own blow at a player or an ally: what grows with the difficulty. What the level, an
## effect or an item deals is not. The shot or cast of an enemy that is dead by now is nobody's, so its tags tell.
static func _enemy_blow(world: World, attacker: Dictionary, target: Dictionary, tags: Dictionary) -> bool:
	var sides := world.enemies.sides
	if target.kind != "player" and not sides.fights_for_players(target):
		return false
	if attacker.kind == "enemy":
		return not sides.fights_for_players(attacker)
	return attacker.kind == "none" and (tags.has("enemy_attack") or tags.has("projectile"))


## Whether something of the attacker's with this chance (0..1) happens. Each point of its "luck" stat is one
## more try, so 10% with 1 luck is 19%; a fraction of a point counts in part. Use it for every chance an
## item gives its owner.
static func roll(world: World, attacker: Dictionary, chance: float) -> bool:
	return world.rng.randf() < lucky_chance(chance, float(world.ref_stats(attacker).get("luck", 0.0)))


static func lucky_chance(chance: float, luck: float) -> float:
	return 1.0 - pow(1.0 - clampf(chance, 0.0, 1.0), 1.0 + maxf(luck, 0.0))
