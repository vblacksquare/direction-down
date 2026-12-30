class_name BossMind
extends RefCounted
## Server: which of its attacks a boss (EnemyDef.boss) uses next, at whom, and how soon after the last one. Other enemies
## pick at random (EnemyAttacks). A boss weighs every attack that is ready against every target in its reach: whether it
## would still catch them when it lands, how many others it would catch too, and what goes well after its last one
## (EnemyDef.boss "chains"). It strikes where its target is going, not where they were, but never quite the same way, so a
## turn, a stop or a dodge in time gets out of it. The more it is hurt, the shorter it rests; after a chain it always
## takes a full rest.
##
## Hook: "boss.choose" (change what each attack is worth).

## The most metres a blow goes ahead of a runner, and the share of the windup it looks ahead, at random between the two.
const MOST_AHEAD := 8.0
const LOOKS_AHEAD := Vector2(0.5, 1.0)
## A step up or down this high in a target's way, metres, ends it: they will not run on through a wall or off a cliff.
const STEP := 1.2
## Shares of the rule "enemy_attack_pause" it rests: at the end of its health (all of it at the start), and between the
## links of a chain.
const LAST_REST := 0.5
const LINK_REST := 0.15
## Links after a chain's first blow: this many while it has most of its health, one more below HURT of it.
const LINKS := 1
const HURT := 0.5
## What an attack gains by being the next link, by each other target it catches as well, by a target with little health left,
## and by whim.
const LINK := 0.8
const EACH_MORE := 0.35
const WEAK := 0.3
const WHIM := 0.25
## What the attack it has just used is worth, how much of that comes back with each other one it uses, and what one is
## worth that has not been used for long: it comes to use everything it has.
const STALE := 0.45
const FRESHENS := 0.25
const FRESH := 1.5
## An attack it has not used yet counts as used this many attacks before its first.
const UNUSED := -2
## What one is worth at somebody in the air it may not reach: a summoning, or a mod's shape that acts by itself.
const UNSURE := 0.3

var attacks: EnemyAttacks
var world: World


func _init(p_attacks: EnemyAttacks) -> void:
	attacks = p_attacks
	world = p_attacks.world


## [attack id, target code] of the best attack for the boss in `slot` now, [] if none is worth it. `c`: its entry in
## EnemyAttacks.carriers. `foes`: [[code, feet], ...].
func choose(slot: int, c: Dictionary, foes: Array) -> Array:
	var notes := _notes(c)
	var scores := {}
	var targets := {}
	for id: String in attacks.attacks_of(slot):
		if float(c.cooldowns.get(id, 0.0)) > 0.0:
			continue
		var def: EnemyAttackDef = Content.enemy_attacks[id]
		var there := foresee(foes, def.windup * (LOOKS_AHEAD.x + LOOKS_AHEAD.y) * 0.5, world.enemies.pos[slot])
		var best := 0.0
		for k in foes.size():
			var worth := _worth(def, slot, foes, there, k)
			if worth > best:
				best = worth
				targets[id] = foes[k][0]
		if best <= 0.0:
			continue
		best *= minf(STALE + FRESHENS * (int(notes.count) - int(notes.used.get(id, UNUSED))), FRESH)
		if id in _links(slot, notes):
			best += LINK
		scores[id] = best + world.rng.randf() * WHIM
	if scores.is_empty():
		return []
	var ctx := {"world": world, "enemy": slot, "def_id": _def(slot).id, "last": notes.last, "scores": scores,
		"targets": targets}
	Hooks.emit("boss.choose", ctx)
	var pick := ""
	for id: String in ctx.scores:
		if targets.has(id) and float(ctx.scores[id]) > (float(ctx.scores[pick]) if pick != "" else 0.0):
			pick = id
	return [pick, targets[pick]] if pick != "" else []


## The attack `id` has begun: how long the boss rests after it.
func begun(slot: int, c: Dictionary, id: String) -> void:
	var notes := _notes(c)
	notes.links = int(notes.links) + 1 if id in _links(slot, notes) else 0
	notes.count = int(notes.count) + 1
	notes.used[id] = notes.count
	notes.last = id
	var share := lerpf(LAST_REST, 1.0, _health(slot))
	if not _links(slot, notes).is_empty():
		share = LINK_REST
	elif int(notes.links) > 0:
		share = 1.0
	c.wait = float(c.busy) + Dials.of("enemy_attack_pause") * share


## `foes` where each will be in `seconds`, going on as they do now round a boss at `middle`, for heroes circle what they
## fight; up to MOST_AHEAD metres and to the first wall or ledge in their way.
func foresee(foes: Array, seconds: float, middle: Vector3) -> Array:
	return foes.map(func(foe: Array) -> Array: return [foe[0], _ahead(foe[0], foe[1], seconds, middle)])


## How far ahead the next blow looks, seconds.
func looks_ahead(def: EnemyAttackDef) -> float:
	return def.windup * world.rng.randf_range(LOOKS_AHEAD.x, LOOKS_AHEAD.y)


func _ahead(code: int, feet: Vector3, seconds: float, middle: Vector3) -> Vector3:
	var way := attacks.velocity_of(code) * seconds
	way.y = 0.0
	way = way.limit_length(MOST_AHEAD)
	var arm := Vector3(feet.x - middle.x, 0.0, feet.z - middle.z)
	if arm.length() > 2.0:
		# So far out or in, and so far round.
		var out := arm.normalized()
		var round_it := way.dot(out.cross(Vector3.UP)) / arm.length()
		way = (out * maxf(arm.length() + way.dot(out), 1.0)).rotated(Vector3.UP, -round_it) - arm
	var far := way.length()
	if far < 0.1:
		return feet
	var level := world.level
	if attacks.is_up(feet):
		var over := level.clamp_inside(feet + way)
		return Vector3(over.x, maxf(feet.y, level.height_at(over.x, over.z)), over.z)
	var at := feet
	var ground := level.height_at(feet.x, feet.z)
	var steps := ceili(far)
	for k in range(1, steps + 1):
		var p := feet + way * (float(k) / steps)
		var inside := level.clamp_inside(p)
		var height := level.height_at(p.x, p.z)
		if Vector2(inside.x - p.x, inside.z - p.z).length() > 0.1 or absf(height - ground) > STEP:
			break
		ground = height
		at = Vector3(p.x, height, p.z)
	return at


## What an attack is worth aimed at foe `k`, 0 if it would not reach them. `there`: where all of them will be.
func _worth(def: EnemyAttackDef, slot: int, foes: Array, there: Array, k: int) -> float:
	var e := world.enemies
	var from := e.pos[slot]
	var big := attacks.grown(def, slot)
	var feet: Vector3 = foes[k][1]
	var code: int = foes[k][0]
	var dist := maxf(_flat(from, feet) - e.sides.extra_reach(code), 0.0)
	# Whoever hangs right over it is far from it all the same, for what reaches up there.
	var away := maxf(dist, feet.y - from.y) if def.air and attacks.is_up(feet) else dist
	if away < def.min_range * big or dist > def.max_range * big:
		return 0.0
	var worth := _fit(def, big, dist, _flat(from, there[k][1]), there[k][1])
	if worth <= 0.0:
		return 0.0
	for j in foes.size():
		if j != k and _catches(def, big, from, there[k][1], there[j][1]):
			worth += EACH_MORE
	var p: Player = world.players.get(code)
	return worth + (WEAK * (1.0 - clampf(p.hp / maxf(float(p.stats["max_health"]), 1.0), 0.0, 1.0)) if p else 0.0)


## How well an attack suits one who is `dist` metres off now and `far` as it lands.
func _fit(def: EnemyAttackDef, big: float, dist: float, far: float, feet: Vector3) -> float:
	var rise := feet.y - world.level.height_at(feet.x, feet.z)
	if attacks.is_up(feet):
		return _fit_high(def, rise)
	match def.shape:
		"cone":
			return 1.3 if far <= def.reach * big + EnemyAttacks.PLAYER_RADIUS else 0.0
		"wave":
			# Its blow, or only the ring, which can be jumped.
			if absf(far - def.reach * big) <= def.radius * big:
				return 1.2
			return 0.75 if far <= (def.reach + def.length) * big else 0.0
		"beams":
			return 0.95 if far <= def.length * big * 0.9 else 0.0
		"leap", "dive":
			# For who keeps away or is running off.
			return 1.25 if far > dist + 2.0 or far > 14.0 else 0.9
		"summon":
			return 0.9 if world.enemies.hostile_count() < world.director.max_enemies * 0.6 else 0.2
		"volley":
			return 1.0 if far > 14.0 else 0.75
		"circle":
			return 1.25 if def.at != "self" or far <= def.radius * big else 0.0
	return 1.0  # gdlint: ignore=max-returns


## ... one who is up in the air, `rise` metres over the ground.
func _fit_high(def: EnemyAttackDef, rise: float) -> float:
	if def.air or rise <= def.reach_up:
		return 1.3
	if def.shape == "beams":
		return 1.0 if rise <= def.beam_height else 0.0
	if def.shape == "dive":
		return 1.0
	var own: AttackShapeDef = Content.attack_shapes.get(def.shape)
	return UNSURE if def.shape == "summon" or (own and (own.strike.is_valid() or own.hold.is_valid())) else 0.0


## Whether an attack at one who will be at `aim` also catches one who will be at `feet`.
func _catches(def: EnemyAttackDef, big: float, from: Vector3, aim: Vector3, feet: Vector3) -> bool:
	if attacks.is_up(feet) and not def.air:
		return false
	match def.shape:
		"cone":
			var angle := Vector2(aim.x - from.x, aim.z - from.z).angle_to(Vector2(feet.x - from.x, feet.z - from.z))
			return _flat(from, feet) <= def.reach * big and absf(angle) <= deg_to_rad(def.angle)
		"leap", "dive":
			return _flat(aim, feet) <= def.radius * big
		"circle":
			if def.at == "players":
				return true
			return _flat(from if def.at == "self" else aim, feet) <= def.radius * big
		"wave":
			return _flat(from, feet) <= (def.reach + def.length) * big
		"beams":
			return _flat(from, feet) <= def.length * big
	return _flat(from, feet) <= def.max_range * big


## What goes well after the last attack, as long as the chain may go on.
func _links(slot: int, notes: Dictionary) -> Array:
	if int(notes.links) >= LINKS + (1 if _health(slot) < HURT else 0):
		return []
	return (_def(slot).boss.get("chains", {}) as Dictionary).get(notes.last, [])


## What a boss remembers of the fight: its last attack, how many links of a chain it is in, how many attacks it has
## made and which of them each was last used as.
static func _notes(c: Dictionary) -> Dictionary:
	if not c.has("mind"):
		c.mind = {"last": "", "links": 0, "count": 0, "used": {}}
	return c.mind


func _def(slot: int) -> EnemyDef:
	return world.enemies.defs[world.enemies.etype[slot]]


func _health(slot: int) -> float:
	return clampf(world.enemies.hp[slot] / maxf(world.enemies.max_hp[slot], 1.0), 0.0, 1.0)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(b.x - a.x, b.z - a.z).length()
