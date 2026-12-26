extends RefCounted
## How a boss fights while the warband is on. The game lets a boss walk up and picks one of its attacks at random; here it
## weighs every one it has: whether it would reach this hero where they will be, what it is worth against this very hero,
## how often it has hit them so far, and what goes well after the last one.
##
## It knows itself by NATURES (a boss of another mod is weighed by the shapes of its attacks alone) and the hero by
## Heroes. The attacks are the boss's own, plus one or two of EXTRA_ATTACKS for the game's three.

const Foe := preload("foe.gd")
const Kind := preload("kind.gd")
const Mind := preload("mind.gd")
const Shots := preload("shots.gd")

const HURL := "warband_hurl"

## extra: attacks it has only here. stance: metres at which one of ordinary size likes to stand. chains: attack -> what goes well right
## after it, instead of what EnemyDef.boss "chains" says of that attack. against: hero -> attack -> how much more (or less) it is worth against them.
const NATURES := {
	# Slow, long arms, and the forest obeys it: it drives the hero together with roots and slams.
	"rotten_treant": {"extra": ["warband_roots", "warband_boulders"], "stance": 5.0,
		"chains": {"warband_roots": ["treant_slam", "treant_vines"], "treant_vines": ["warband_roots", "treant_slam"],
			"treant_slam": ["treant_swipe_left", "treant_swipe_right"], "treant_swipe_right": ["treant_swipe_left", "treant_slam"],
			"treant_swipe_left": ["treant_slam", "warband_roots"]},
		"against": {
			# The thrown ones come between him and his spear.
			"navij": {"treant_vines": 1.3, "treant_slam": 1.15},
			"hex": {"warband_roots": 1.35, "warband_boulders": 1.3},
			"ruda": {"warband_boulders": 1.4, "treant_vines": 0.8}}},
	# It drags, and has its claw ready for what it has dragged up.
	"drowned_keeper": {"extra": ["warband_cage", "warband_brine"], "stance": 7.0,
		"chains": {"keeper_anchor": ["keeper_claw", "keeper_maelstrom"], "warband_cage": ["keeper_anchor", "keeper_claw"],
			"keeper_spout": ["keeper_anchor"], "keeper_surge": ["keeper_spout"], "keeper_claw": ["warband_cage"]},
		"against": {
			"navij": {"keeper_beacon": 1.2, "warband_cage": 1.2},
			"hex": {"keeper_anchor": 1.4, "warband_cage": 1.25},
			"ruda": {"warband_brine": 1.4, "keeper_surge": 0.7}}},
	# It closes in by leaps and lands on what it has shaken loose.
	"guardian": {"extra": ["warband_trail", "warband_fire"], "stance": 8.0,
		"chains": {"guardian_fissure": ["guardian_leap", "guardian_hammer"], "guardian_leap": ["guardian_lash", "guardian_hammer"],
			"guardian_masonry": ["guardian_vault"], "guardian_vault": ["guardian_flail", "guardian_quake", "warband_trail"],
			"guardian_erupt": ["guardian_vault", "guardian_quake"], "warband_trail": ["guardian_vault", "guardian_leap"],
			"guardian_quake": ["guardian_erupt"], "guardian_hammer": ["guardian_fissure", "guardian_quake"]},
		"against": {
			"navij": {"guardian_leap": 1.2, "guardian_vault": 1.2},
			"hex": {"guardian_leap": 1.35, "guardian_vault": 1.35, "warband_trail": 1.2},
			"ruda": {"guardian_crown": 1.5, "guardian_masonry": 1.5, "warband_fire": 1.3, "guardian_gaze": 0.5}}},
}

## Beams that hang this high reach somebody high up; so do the attacks that say so themselves (EnemyAttackDef.air).
const HIGH_BEAM := 3.5
## Farther than this from a boss of ordinary size a hero keeps off, metres.
const KEEPS_OFF := 7.0
## What an attack is worth that never hits, and how much more one is that always does.
const LEARNS := Vector2(0.4, 1.2)
## Shares of the game's pause between two attacks: between two that do not follow from each other, between the links of
## a chain, and after a chain, when it is out of breath and can be hit.
const PAUSE := 0.6
const LINK_PAUSE := 0.1
const BREATHER := 1.25
## The most links after a chain's first blow.
const LINKS := 2
## How much faster it goes on while the hero has nothing to answer with.
const PRESSES := 1.7
## What being the next link is worth, how much is left to whim, and what an attack is worth right after itself, how much
## of that comes back with every other attack, and what one is worth that was not used for long: nobody is to learn a
## boss by heart.
const LINK := 0.8
const WHIM := 0.25
const STALE := 0.45
const FRESHENS := 0.2
const FRESH := 1.25
## Seconds between two looks at the attacks while none of them fits, and after one was refused.
const LOOK := 0.15
const REFUSED := 1.0
## Seconds it keeps to one hero, and how many metres nearer the one who has hurt it most seems.
const KEEPS := 3.0
const WRATH := 10.0
const FORGIVES := 0.8
## Seconds before its first attack.
const FIRST := 1.0

var mind: Mind
var shots: Shots


func _init(p_mind: Mind, p_shots: Shots) -> void:
	mind = p_mind
	shots = p_shots


## "boss.phase", after everybody else: what the phase would give the game to pick from goes to its own head.
func phase(ctx: Dictionary) -> void:
	var e: EnemyWorld = ctx.world.enemies
	var slot: int = ctx.enemy
	var list: Array = []
	if ctx.attacks != null:
		list = (ctx.attacks as Array).duplicate()
	else:
		var items := (e.items[slot] as Dictionary).duplicate()
		items.merge(ctx.items)
		for id: String in items:
			var item: ItemDef = Content.items.get(id)
			for attack: Variant in (item.enemy_attacks if item else []):
				if str(attack) not in list:
					list.append(str(attack))
	list = list.filter(func(id: Variant) -> bool: return Content.enemy_attacks.has(str(id)))
	if list.is_empty():
		return
	for id: String in _nature(ctx.def_id).get("extra", []):
		if Content.enemy_attacks.has(id):
			list.append(id)
	var head := _head(e, slot)
	head.attacks = list
	head.chains = (e.defs[e.etype[slot]].boss.get("chains", {}) as Dictionary).merged(_nature(ctx.def_id).get("chains", {}), true)
	ctx.attacks = []


## The behaviour of a boss.
func act(turn: EnemyTurn) -> bool:
	var e := turn.world.enemies
	var i := turn.enemy
	var def := e.defs[e.etype[i]]
	var kind := mind.kinds[e.etype[i]]
	var head: Dictionary = turn.memory.get("warband_boss", {})
	var foe := _prey(turn, head) if not head.is_empty() and turn.target > 0 else null
	if foe != null and foe.peer != turn.target:
		turn.target = foe.peer
		turn.target_position = foe.player.position
		turn.distance = Vector2(foe.at.x - turn.position.x, foe.at.z - turn.position.z).length()
	var nature := _nature(def.id)
	if nature.is_empty() or foe == null:
		# Another mod's boss walks as it was taught to; so does one whose attacks are not ours to choose.
		if kind.own.is_valid() and kind.own.call(turn) != true:
			return false
	else:
		_walk(turn, nature, foe)
	if foe == null or e.rooted[i] > 0.0:
		return true
	head.pause = float(head.pause) - turn.delta * (PRESSES if foe.open or foe.kneeling else 1.0)
	if head.pause > 0.0:
		return true
	var pick := _choose(turn, head, nature, foe)
	if pick == "":
		head.pause = LOOK
	elif turn.cast(pick):
		_begun(head, pick)
	else:
		head.refused[pick] = turn.world.run_time + REFUSED
		head.pause = 0.0
	return true


## "enemy.telegraph" of a boss: its blow goes where its prey is going, and closes the ways out it knows of.
func telegraphed(ctx: Dictionary) -> void:
	var world: World = ctx.world
	var slot := int(ctx.enemy)
	var t: Dictionary = ctx.telegraph
	var foe: Foe = mind.foes.get(int(_head(world.enemies, slot).prey))
	if foe == null:
		foe = mind.nearest_foe(world.enemies.pos[slot])
	if foe == null:
		return
	var from := world.enemies.pos[slot]
	var windup := float(t.windup)
	var goal := shots.spot(world, foe, windup)
	match str(ctx.attack):
		"warband_roots":
			# They come up under the hero, who has to get out between them: no wider for the size of the boss.
			t.radius = (Content.enemy_attacks.warband_roots as EnemyAttackDef).radius
			t.points = _roots(world, foe, goal)
		"warband_cage":
			t.points = _cage(world, goal, from)
		"warband_trail":
			t.points = _trail(world, foe)
		HURL, "warband_boulders", "warband_brine", "warband_fire":
			t.yaw = _yaw(from, foe.at)
			t.values.peer = foe.peer
		_:
			_lead(world, t, foe, from, goal)
	_warn_own(t, from)


## "damage.after": what worked is remembered, and so is who hurts it.
func hurt(ctx: Dictionary) -> void:
	var e: EnemyWorld = ctx.world.enemies
	if ctx.target.kind == "player" and ctx.attacker.kind == "enemy":
		var head: Dictionary = e.memories[ctx.attacker.id].get("warband_boss", {})
		var id := str(ctx.tags.get("enemy_attack", ""))
		if not head.is_empty() and head.tally.has(id) and head.counted != id:
			head.counted = id
			head.tally[id][1] += 1
	elif ctx.target.kind == "enemy" and ctx.attacker.kind == "player":
		var head: Dictionary = e.memories[ctx.target.id].get("warband_boss", {})
		if not head.is_empty():
			head.wrath[ctx.attacker.id] = float(head.wrath.get(ctx.attacker.id, 0.0)) + float(ctx.amount)


# --- Choosing -----------------------------------------------------------------

func _choose(turn: EnemyTurn, head: Dictionary, nature: Dictionary, foe: Foe) -> String:
	var world := turn.world
	var against: Dictionary = (nature.get("against", {}) as Dictionary).get(foe.player.character, {})
	var links: Array = (head.chains as Dictionary).get(head.last, []) if int(head.links) < LINKS else []
	var scores := {}
	for id: String in head.attacks:
		var def: EnemyAttackDef = Content.enemy_attacks.get(id)
		if def == null or not world.enemies.ready_for(turn.enemy, id) or float(head.refused.get(id, 0.0)) > world.run_time:
			continue
		var fit := _fit(turn, def, foe)
		if fit <= 0.0:
			continue
		var score := fit * float(against.get(id, 1.0)) * _learnt(head, id)
		score *= clampf(STALE + FRESHENS * (int(head.count) - int(head.used.get(id, -100))), STALE, FRESH)
		if id != head.last and id in links:
			score += LINK
		scores[id] = score + world.rng.randf() * WHIM
	if scores.is_empty():
		return ""
	var targets := {}
	for id: String in scores:
		targets[id] = foe.peer
	# The same question BossMind asks for a boss without a head.
	var ctx := {"world": world, "enemy": turn.enemy, "def_id": world.enemies.defs[world.enemies.etype[turn.enemy]].id,
		"last": head.last, "scores": scores, "targets": targets}
	Hooks.emit("boss.choose", ctx)
	var best := ""
	for id: String in ctx.scores:
		if float(ctx.scores[id]) > (float(ctx.scores[best]) if best != "" else 0.0):
			best = id
	var meant := int(ctx.targets.get(best, foe.peer))
	if meant != foe.peer and mind.foes.has(meant):
		head.prey = meant
		head.prey_until = world.run_time + KEEPS
	return best


## How well an attack suits where the hero will be when it lands: 0 if it cannot reach them.
func _fit(turn: EnemyTurn, def: EnemyAttackDef, foe: Foe) -> float:
	var world := turn.world
	var big := world.enemies.scale_of(turn.enemy) if def.grows and def.at == "self" and def.shape not in ["leap", "dive", "vines", "summon", "volley"] else 1.0
	# Whoever hangs right over it is far from it all the same, for what reaches up there.
	var away := maxf(turn.distance, foe.at.y - turn.position.y) if def.air else turn.distance
	if away < def.min_range * big or turn.distance > def.max_range * big:
		return 0.0
	var there := foe.ahead(def.windup * Shots.GROUND_SHARE)
	var far := Vector2(there.x - turn.position.x, there.z - turn.position.z).length()
	var high := there.y - world.level.height_at(there.x, there.z) > def.reach_up
	var fleeing := far > turn.distance + 2.5
	if def.shape == HURL or def.shape == "volley":
		return _fit_thrown(turn, def, far, high, fleeing)
	if high:
		var reaches := def.air or (def.shape == "beams" and def.beam_height >= HIGH_BEAM)
		return 1.2 if reaches else (0.6 if def.shape == "summon" else 0.0)
	return _fit_low(turn, def, far, fleeing, big)


## What flies: for who cannot be got at otherwise, and the volleys also for who only keeps out of the reach of its arms.
func _fit_thrown(turn: EnemyTurn, def: EnemyAttackDef, far: float, high: bool, fleeing: bool) -> float:
	if high:
		return 1.3
	if def.shape == HURL:
		return 0.7 if fleeing and far > 22.0 else 0.0
	return 1.15 if far > KEEPS_OFF * turn.world.enemies.scale_of(turn.enemy) else 0.7


## How well one that comes on the ground suits a hero who is not up in the air, `far` metres off when it lands.
func _fit_low(turn: EnemyTurn, def: EnemyAttackDef, far: float, fleeing: bool, big: float) -> float:
	var world := turn.world
	match def.shape:
		"cone":
			return 1.3 if far <= def.reach * big + 0.5 else 0.0
		"wave":
			# Its blow, or only the ring, which can be jumped.
			return 1.2 if absf(far - def.reach * big) <= def.radius * big else (0.75 if far <= (def.reach + def.length) * big else 0.0)
		"beams":
			return 0.95 if far <= def.length * big * 0.9 and def.beam_height < HIGH_BEAM else 0.0
		"leap", "dive":
			return 1.25 if fleeing or far > 14.0 else 0.9
		"summon":
			var director := world.director
			return 0.9 if world.enemies.hostile_count() < director.max_enemies * 0.6 else 0.2
		"circle":
			return 1.0 if def.at != "self" else (1.25 if far <= def.radius * big else 0.0)
	return 1.0


## Attacks this boss has hit with are worth more, those that were dodged less.
func _learnt(head: Dictionary, id: String) -> float:
	var tally: Array = head.tally.get(id, [0, 0])
	return LEARNS.x + LEARNS.y * (float(tally[1]) + 1.0) / (float(tally[0]) + 2.0)


func _begun(head: Dictionary, id: String) -> void:
	var linked: bool = id in (head.chains as Dictionary).get(head.last, []) and int(head.links) < LINKS
	head.links = int(head.links) + 1 if linked else 0
	var tally: Array = head.tally.get(id, [0, 0])
	tally[0] += 1
	head.tally[id] = tally
	head.counted = ""
	head.last = id
	head.count = int(head.count) + 1
	head.used[id] = head.count
	var share := PAUSE
	if (head.chains as Dictionary).has(id):
		share = LINK_PAUSE if head.links < LINKS else BREATHER
	head.pause = Dials.of("enemy_attack_pause") * share


## Whom it goes for: the nearest, the weakest, or whoever hurts it.
func _prey(turn: EnemyTurn, head: Dictionary) -> Foe:
	var now := turn.world.run_time
	var held: Foe = mind.foes.get(int(head.prey))
	if held != null and now < float(head.prey_until):
		return held
	var most := 1.0
	for peer: int in head.wrath.keys():
		head.wrath[peer] = float(head.wrath[peer]) * FORGIVES
		most = maxf(most, head.wrath[peer])
	var best: Foe = null
	var least := INF
	for foe: Foe in mind.foes.values():
		var cost := mind.worth(foe, turn.position) - WRATH * float(head.wrath.get(foe.peer, 0.0)) / most
		if cost < least:
			least = cost
			best = foe
	head.prey = best.peer if best else 0
	head.prey_until = now + KEEPS
	return best


## Up to its hero, by the way that cuts off one who runs. While they have nothing to answer with it presses.
func _walk(turn: EnemyTurn, nature: Dictionary, foe: Foe) -> void:
	turn.facing = turn.to_target()
	var stance := float(nature.stance) * turn.world.enemies.scale_of(turn.enemy) * (0.6 if foe.open else 1.0)
	if turn.distance <= maxf(stance, 2.0):
		return
	turn.direction = turn.way()
	if turn.direction.dot(turn.to_target()) > 0.95:
		var cut := foe.ahead(Foe.FARTHEST) - turn.position
		cut.y = 0.0
		if cut.length() > 2.0:
			turn.direction = cut.normalized()


# --- Where the blows go -----------------------------------------------------------

func _lead(world: World, t: Dictionary, foe: Foe, from: Vector3, goal: Vector3) -> void:
	match str(t.shape):
		"cone":
			# Never past the hero's back: a step aside must not make it miss somebody who stood still.
			t.yaw = lerp_angle(_yaw(from, foe.at), _yaw(from, goal), 0.6)
		"wave":
			t.yaw = _yaw(from, goal)
			t.points = [Shots.ground(world, from + PlayerMotor.aim_dir(t.yaw, 0.0) * float(t.reach))]
		"beams":
			_cut_off(t, foe, from)
		"keeper_lane", "guardian_cracks":
			_fork(t, foe, from, goal)
		"keeper_spouts", "guardian_bursts", "guardian_blocks":
			_close_in(world, t, foe, goal)
		_:
			shots.bring_down(world, t, foe)


## The beams start ahead of the hero and turn against the way they run.
func _cut_off(t: Dictionary, foe: Foe, from: Vector3) -> void:
	var now := _yaw(from, foe.at)
	var run := angle_difference(now, _yaw(from, foe.ahead(0.5)))
	if absf(run) < 0.03:
		return
	t.spin = -signf(run) * absf(float(t.spin))
	t.yaw = now + signf(run) * PI / maxi(int(t.count), 1) * 0.8


## Its lanes are counted from the way it faces: one goes ahead of the hero, one to where they stand.
func _fork(t: Dictionary, foe: Foe, from: Vector3, goal: Vector3) -> void:
	var others: Array = (t.values.angles as Array).slice(1)
	var ahead := angle_difference(float(t.yaw), _yaw(from, goal))
	var here := angle_difference(float(t.yaw), _yaw(from, foe.at))
	# An angle of a lane grows to the right, a yaw to the left.
	var angles: Array = [-ahead]
	for angle: float in [-here] + others:
		if angles.all(func(a: float) -> bool: return absf(angle_difference(a, angle)) > 0.3):
			angles.append(angle)
	t.values.angles = angles.slice(0, maxi((t.values.angles as Array).size(), 2))


## Circles under everybody's feet go ahead of them, and those that fell anywhere now close the hero's ways out.
func _close_in(world: World, t: Dictionary, foe: Foe, goal: Vector3) -> void:
	var points: Array = t.points
	var heroes := mini(world.alive_player_targets().size(), points.size())
	var out: Array = []
	for k in heroes:
		var under := mind.nearest_foe(points[k])
		out.append(shots.spot(world, under, float(t.windup)) if under else points[k])
	var course := foe.course()
	var gap := float(t.values.get("radius", t.radius)) * 2.0 + 1.2
	var first := atan2(course.x, course.z) if course != Vector3.ZERO else world.rng.randf() * TAU
	var left := points.size() - heroes
	for k in left:
		if k >= 4:
			out.append(points[heroes + k])
			continue
		# Ahead first, then to the sides; the way back stays open.
		var angle: float = first + [0.0, 1.3, -1.3, 2.4][k]
		out.append(Shots.ground(world, goal + Vector3(sin(angle), 0.0, cos(angle)) * gap))
	t.points = out


## A row of roots across the hero's way, or a cross of them round one who stands.
func _roots(world: World, foe: Foe, goal: Vector3) -> Array:
	var course := foe.course()
	if course == Vector3.ZERO:
		course = foe.gaze()
	var side := Vector3(-course.z, 0.0, course.x)
	var gap := 7.8
	var out: Array = [goal]
	for way: Vector3 in [course, side, -side, course * 0.7 + side * 0.7]:
		out.append(Shots.ground(world, goal + way * gap))
	return out


## Spouts all round the hero but for one gap, on the side of the boss.
func _cage(world: World, goal: Vector3, from: Vector3) -> Array:
	var open := atan2(from.x - goal.x, from.z - goal.z)
	var out: Array = [goal]
	for k in 5:
		var angle := open + TAU * (k + 1) / 6.0
		out.append(Shots.ground(world, goal + Vector3(sin(angle), 0.0, cos(angle)) * 5.4))
	return out


## The ground bursts step by step along the way the hero runs.
func _trail(world: World, foe: Foe) -> Array:
	var course := foe.course()
	if course == Vector3.ZERO:
		course = -foe.gaze()
	var side := Vector3(-course.z, 0.0, course.x)
	var out: Array = []
	for k in 6:
		out.append(Shots.ground(world, foe.at + course * 3.4 * k + side * (1.1 if k % 2 == 0 else -1.1)))
	return out


## Those who fight beside it get out of its blow in time.
func _warn_own(t: Dictionary, from: Vector3) -> void:
	var seconds := float(t.windup) + 0.1
	match str(t.shape):
		"circle", "leap", "dive", "wave", "guardian_bursts", "keeper_spouts", "guardian_blocks":
			for p: Vector3 in (t.points as Array).slice(0, 6):
				mind.threats.spoil(p, float((t.values as Dictionary).get("radius", t.radius)), seconds)
		"cone":
			mind.threats.spoil(from + PlayerMotor.aim_dir(t.yaw, 0.0) * float(t.reach) * 0.5, float(t.reach) * 0.6, seconds)


## The yaw that faces from one place to another; forward is -Z.
static func _yaw(from: Vector3, to: Vector3) -> float:
	return atan2(from.x - to.x, from.z - to.z)


static func _nature(id: String) -> Dictionary:
	return NATURES.get(id, {})


## What a boss keeps in mind of this fight.
static func _head(e: EnemyWorld, slot: int) -> Dictionary:
	var memory := e.memories[slot]
	if not memory.has("warband_boss"):
		memory.warband_boss = {"attacks": [], "chains": {}, "last": "", "links": 0, "pause": FIRST, "prey": 0, "prey_until": 0.0, "tally": {},
			"counted": "", "refused": {}, "wrath": {}, "count": 0, "used": {}}
	return memory.warband_boss
