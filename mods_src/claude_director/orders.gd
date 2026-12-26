extends RefCounted
## The orders enemies are under, and how each of them carries one out. An order is given to everybody, to a kind or to a
## squad, and lasts for a time; the narrowest one counts. Who is under none lives as the game (or another mod) has it.
##
## Orders are carried out by a behaviour (EnemyDef.behavior), which a kind has only while somebody of it is under one: what
## was there before is kept, asked for everybody without an order, and put back. Camps asleep take none; bosses only what is said to them by name.

const KINDS: Array[String] = ["attack", "surround", "flank", "harass", "hold", "fall_back", "move", "patrol"]
## These say where to go and nothing else: nobody strikes under them.
const MEEK: Array[String] = ["fall_back", "move"]
const ALL := "all"
## Every boss there is; "all" does not mean them.
const BOSS := "boss"
const LOOK_EVERY := 0.25
const MOST_SQUADS := 24
## What we keep in an enemy's memory (EnemyTurn.memory).
const NOTES := "claude_director"
## A melee enemy whose target is higher over it than this goes on as the game has it: up walls, by leaps.
const TOO_HIGH := 3.0
## Rings round the target, metres: of those who bite when they surround, when they go round, and when they harass.
const RING := 9.0
const FLANK_RING := 13.0
const HARASS_RING := 14.0
const AWAY := 34.0
## Who holds a place leaves it for a target this near to it.
const GUARDS := 9.0
## One that got less far than this in STUCK_AFTER seconds goes sidelong for as long.
const STUCK_AFTER := 0.8
const HEADWAY := 0.5


class Order:
	extends RefCounted
	var number := 0
	var kind := ""
	var who := ""
	## Peer id of the player they go for, 0: whoever is nearest to each.
	var player := 0
	var place: Variant = null
	## The way of a patrol, in a circle.
	var way: Array[Vector3] = []
	## How far from the target they keep, metres; 0: as each order has it.
	var ring := 0.0
	var until := 0.0


class Squad:
	extends RefCounted
	## Slot -> its gen.
	var members := {}
	var formed := 0
	var told_half := false
	## The last of it is still on its way (Purse).
	var complete := false


var world: World
## func(text: String, urgent: bool): something the director should hear of.
var tell := Callable()
## func(name: String, facts: Dictionary): for reactions.
var happened := Callable()
## "all", "kind:<enemy id>" or "squad:<name>" -> Order.
var given := {}
var squads := {}

var _squad_of := {}
## Enemy id -> [behavior, behavior_apart] as they were.
var _own := {}
## Slot -> gen: taken out of the game's swarms, whose minds would not ask a behaviour.
var _apart := {}
## Whether the head of its own of the one whose turn it is has had its say.
var _led := false
var _numbers := 0
var _wait := 0.0


func _init(p_world: World) -> void:
	world = p_world


# --- Giving them ----------------------------------------------------------------

static func key_of(who: String) -> String:
	if who in [ALL, BOSS]:
		return who
	return ("kind:" if Content.enemies.has(who) else "squad:") + who


func give(who: String, kind: String, seconds: float, player: int = 0, place: Variant = null, way: Array[Vector3] = [],
		ring: float = 0.0) -> Order:
	var order := Order.new()
	_numbers += 1
	order.number = _numbers
	order.kind = kind
	order.who = who
	order.player = player
	order.place = place
	order.way = way
	order.ring = ring
	order.until = world.run_time + seconds
	if who == ALL:
		given.clear()  # the last word is to everybody
	given[key_of(who)] = order
	_look()
	return order


func release(who: String) -> void:
	if who == ALL:
		given.clear()
	else:
		given.erase(key_of(who))
	_look()


## Makes a squad, or more of one, of enemies who are there already; they leave the squads they were in.
func regroup(squad_name: String, slots: Array) -> void:
	for slot: int in slots:
		var old: Squad = squads.get(squad_of(slot))
		if old != null:
			old.members.erase(slot)
			old.formed -= 1
		enlist(squad_name, slot)
	_look()


func enlist(squad_name: String, slot: int) -> void:
	var squad: Squad = squads.get(squad_name)
	if squad == null:
		squad = Squad.new()
		squads[squad_name] = squad
	squad.members[slot] = world.enemies.gen[slot]
	squad.formed += 1
	_squad_of[slot] = [world.enemies.gen[slot], squad_name]


## Everything back as it was.
func forget() -> void:
	given.clear()
	squads.clear()
	_squad_of.clear()
	_look()


## Whether enemy i can take an order at all: no boss, no ally of the players, nobody of a camp that sleeps, nothing rooted.
func heeds(i: int) -> bool:
	var e := world.enemies
	var def := e.defs[e.etype[i]]
	return e.alive[i] == 1 and def.boss.is_empty() and def.speed > 0.0 and not e.posts.has(i) and e.side_of(i) == ""


## Whether enemy i is a boss, who listens only to an order to BOSS or to its own kind.
func is_boss(i: int) -> bool:
	var e := world.enemies
	var def := e.defs[e.etype[i]]
	return e.alive[i] == 1 and not def.boss.is_empty() and def.speed > 0.0 and e.side_of(i) == ""


## The behaviour a kind has without us.
func own_of(def: EnemyDef) -> Callable:
	return _own[def.id][0] if _own.has(def.id) else def.behavior


## The order enemy i is under, null for none.
func order_of(i: int) -> Order:
	if given.is_empty():
		return null
	var e := world.enemies
	if not e.defs[e.etype[i]].boss.is_empty():
		return given.get("kind:" + e.defs[e.etype[i]].id, given.get(BOSS))
	var place: Variant = _squad_of.get(i)
	if place != null and place[0] == e.gen[i]:
		var its: Order = given.get("squad:" + str(place[1]))
		if its != null:
			return its
	var of_kind: Order = given.get("kind:" + e.defs[e.etype[i]].id)
	return of_kind if of_kind != null else given.get(ALL)


func squad_of(i: int) -> String:
	var place: Variant = _squad_of.get(i)
	return place[1] if place != null and place[0] == world.enemies.gen[i] else ""


## Whether any order names a player: only then has the hook "enemy.target" to be listened to, for it costs something.
func names_player() -> bool:
	return given.values().any(func(o: Order) -> bool: return o.player != 0)


## The hook "enemy.target". Who is lured by a decoy or sees nobody stays so.
func target(ctx: Dictionary) -> void:
	if ctx.world != world or ctx.target.get("kind", "") != "player":
		return
	var order := order_of(ctx.enemy)
	if order != null and order.player != 0:
		var p: Player = world.players.get(order.player)
		if p != null and p.alive and world.enemies.side_of(ctx.enemy) == "":
			ctx.target = {"kind": "player", "id": order.player}


# --- Keeping them ---------------------------------------------------------------

func step(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0 or (given.is_empty() and squads.is_empty() and _own.is_empty() and _apart.is_empty()):
		return
	_wait = LOOK_EVERY
	for key: String in given.keys():
		var order: Order = given[key]
		if world.run_time >= order.until:
			given.erase(key)
			tell.call("the order \"%s\" to %s has run out" % [order.kind, order.who], false)
	_tally()
	_look()


func _tally() -> void:
	var e := world.enemies
	for squad_name: String in squads.keys():
		var squad: Squad = squads[squad_name]
		for slot: int in squad.members.keys():
			if e.alive[slot] == 0 or e.gen[slot] != squad.members[slot]:
				squad.members.erase(slot)
				if _squad_of.has(slot) and _squad_of[slot][1] == squad_name:
					_squad_of.erase(slot)
		if not squad.complete:
			continue
		if squad.members.is_empty():
			squads.erase(squad_name)
			given.erase("squad:" + squad_name)
			tell.call("squad %s is wiped out" % squad_name, true)
			_happened("squad_dead", squad_name)
		elif not squad.told_half and squad.members.size() * 2 <= squad.formed:
			squad.told_half = true
			tell.call("squad %s has lost half of its %d" % [squad_name, squad.formed], true)
			_happened("squad_half", squad_name)


func _happened(event: String, squad_name: String) -> void:
	if happened.is_valid():
		happened.call(event, {"squad": squad_name})


## Gives the kinds that need it our behaviour and the others their own back, and keeps those under an order out of swarms.
func _look() -> void:
	var e := world.enemies
	var needed := {}
	for i in e.size:
		if e.alive[i] == 0:
			continue
		var def := e.defs[e.etype[i]]
		if order_of(i) != null and (heeds(i) or is_boss(i)):
			needed[def.id] = def
			if e.tactics.on[i] == 1:
				e.tactics.on[i] = 0
				_apart[i] = e.gen[i]
		elif _apart.has(i):
			if _apart[i] == e.gen[i]:
				e.tactics.on[i] = 1
			_apart.erase(i)
	for i: int in _apart.keys():
		if e.alive[i] == 0 or e.gen[i] != _apart[i]:
			_apart.erase(i)
	for id: String in needed:
		if not _own.has(id):
			var def: EnemyDef = needed[id]
			_own[id] = [def.behavior, def.behavior_apart]
			def.behavior = act
			# It reads what the main thread writes.
			def.behavior_apart = false
	for id: String in _own.keys():
		if not needed.has(id):
			var def: EnemyDef = Content.enemies.get(id)
			# Unless somebody else has put another one there since.
			if def != null and def.behavior == act:
				def.behavior = _own[id][0]
				def.behavior_apart = _own[id][1]
			_own.erase(id)
			# The enemies step in shares, and read the definitions into tables only for the first: the others would ask for a
			# behaviour that is not there any more. With an empty table they read them again at once.
			e.kinds.rise.clear()


# --- Carrying them out ------------------------------------------------------------

func act(turn: EnemyTurn) -> bool:
	var i := turn.enemy
	var order := order_of(i)
	# An ally of the players, or after a turret or a decoy: as ever.
	if order == null or turn.target <= 0 or turn.world.enemies.side_of(i) != "":
		return _as_ever(turn)
	var def := turn.world.enemies.defs[turn.world.enemies.etype[i]]
	var notes: Dictionary = turn.memory.get(NOTES, {})
	if notes.get("order", -1) != order.number:
		notes = {"order": order.number, "from": turn.position, "at": turn.position, "looked": 0.0, "sidelong": 0.0}
		turn.memory[NOTES] = notes
	# One with a head of its own keeps its attacks (a mortar its shots): the order only says where to go.
	_led = order.kind not in MEEK and _as_ever(turn)
	if not _led or turn.facing == Vector3.ZERO:
		turn.facing = turn.to_target()
	match order.kind:
		"attack":
			return _attack(turn, def)
		"surround":
			_surround(turn, def, order)
		"flank":
			return _flank(turn, def, order, notes)
		"harass":
			return _harass(turn, def, order, notes)
		"hold":
			return _hold(turn, def, order, notes)
		"patrol":
			return _patrol(turn, def, order, notes)
		"move":
			_go(turn, _post(turn, order, notes))
		"fall_back":
			var away := order.ring if order.ring > 0.0 else AWAY
			turn.direction = -turn.to_target() if turn.distance < away else Vector3.ZERO
			if turn.distance < away:
				turn.facing = Vector3.ZERO
	turn.direction = _unstuck(turn, notes)
	return true


func _as_ever(turn: EnemyTurn) -> bool:
	var own: Array = _own.get(turn.world.enemies.defs[turn.world.enemies.etype[turn.enemy]].id, [])
	if own.is_empty() or not (own[0] as Callable).is_valid():
		return false
	var decided: Variant = (own[0] as Callable).call(turn)
	return decided is bool and decided


func _attack(turn: EnemyTurn, def: EnemyDef) -> bool:
	if _led:
		return true
	if def.projectile == "" and absf(turn.target_position.y - turn.position.y) > TOO_HIGH and def.fly_height <= 0.0:
		return false
	turn.attack()
	var near := turn.reach * (0.8 if def.projectile != "" else 0.6)
	turn.direction = turn.way() if turn.distance > near else Vector3.ZERO
	return true


## Each at its own place of a ring, out of reach; who can shoot shoots, and who comes to them is bitten.
func _surround(turn: EnemyTurn, def: EnemyDef, order: Order) -> void:
	turn.attack()
	var ring := _ring_of(turn, def, order, RING)
	turn.direction = _round(turn, _share(turn.enemy) * TAU, ring)


## Round to the target's back first, then in.
func _flank(turn: EnemyTurn, def: EnemyDef, order: Order, notes: Dictionary) -> bool:
	var p: Player = turn.world.players.get(turn.target)
	if p == null or notes.has("in"):
		return _attack(turn, def)
	var back := PlayerMotor.aim_dir(p.yaw, 0.0) * -1.0
	var to_back := atan2(back.z, back.x) + (_share(turn.enemy) - 0.5) * 1.2
	var from := turn.position - turn.target_position
	if absf(angle_difference(atan2(from.z, from.x), to_back)) < 0.35 and turn.distance < maxf(order.ring, FLANK_RING) + 5.0:
		notes["in"] = true
		return _attack(turn, def)
	turn.direction = _round(turn, to_back, _ring_of(turn, def, order, FLANK_RING))
	turn.direction = _unstuck(turn, notes)
	return true


## Circles out of reach. Shooters shoot, the others dart in by turns and out again.
func _harass(turn: EnemyTurn, def: EnemyDef, order: Order, notes: Dictionary) -> bool:
	if def.projectile != "":
		turn.attack()
	else:
		notes["rest"] = float(notes.get("rest", 1.0 + 5.0 * _share(turn.enemy))) - turn.delta
		if notes.rest < -3.0:
			notes.rest = 4.0 + 2.0 * _share(turn.enemy)
		elif notes.rest < 0.0:
			if turn.attack():
				notes.rest = 4.0 + 2.0 * _share(turn.enemy)
			return _attack(turn, def)
	var from := turn.position - turn.target_position
	var on := 0.6 if turn.enemy & 1 == 0 else -0.6
	turn.direction = _round(turn, atan2(from.z, from.x) + on, _ring_of(turn, def, order, HARASS_RING))
	turn.direction = _unstuck(turn, notes)
	return true


## At a place, or where it stood when it heard the order.
func _hold(turn: EnemyTurn, def: EnemyDef, order: Order, notes: Dictionary) -> bool:
	var post := _post(turn, order, notes)
	if _flat(turn.target_position - post).length() < GUARDS:
		return _attack(turn, def)
	turn.attack()
	_go(turn, post)
	turn.direction = _unstuck(turn, notes)
	return true


## From place to place, and after whoever comes near.
func _patrol(turn: EnemyTurn, def: EnemyDef, order: Order, notes: Dictionary) -> bool:
	if turn.distance < GUARDS:
		return _attack(turn, def)
	turn.attack()
	var leg := int(notes.get("leg", 0)) % order.way.size()
	var post := _beside(turn.enemy, order.way[leg])
	if _flat(post - turn.position).length() < 2.5:
		notes["leg"] = leg + 1
	_go(turn, post)
	turn.direction = _unstuck(turn, notes)
	return true


func _go(turn: EnemyTurn, post: Vector3) -> void:
	var to := _flat(post - turn.position)
	turn.direction = to.normalized() if to.length() > 1.5 else Vector3.ZERO
	if turn.direction != Vector3.ZERO:
		turn.facing = Vector3.ZERO


## Its own spot at the order's place, or where it stood when it heard the order.
func _post(turn: EnemyTurn, order: Order, notes: Dictionary) -> Vector3:
	return notes.from if order.place == null else _beside(turn.enemy, order.place)


static func _beside(i: int, place: Vector3) -> Vector3:
	var angle := _share(i) * TAU
	return place + Vector3(cos(angle), 0.0, sin(angle)) * (1.0 + 4.0 * _share(i * 7 + 3))


## Towards the point of a ring round the target at an angle, along the ring rather than across it.
func _round(turn: EnemyTurn, angle: float, ring: float) -> Vector3:
	if turn.distance > ring + 10.0:
		return turn.way()
	var from := turn.position - turn.target_position
	var here := atan2(from.z, from.x)
	var out := Vector3(cos(here), 0.0, sin(here))
	var along := Vector3(-sin(here), 0.0, cos(here))
	var left := angle_difference(here, angle) * ring
	var step_ := along * clampf(left / 2.0, -1.0, 1.0) + out * clampf((ring - turn.distance) / 2.0, -1.0, 1.0)
	return step_.limit_length(1.0) if step_.length() > 0.2 else Vector3.ZERO


func _ring_of(turn: EnemyTurn, def: EnemyDef, order: Order, ring: float) -> float:
	if order.ring > 0.0:
		return order.ring
	return clampf(turn.reach * 0.75, ring * 0.6, 18.0) if def.projectile != "" else ring


## Another way for a moment for who gets nowhere: these ways do not look for a path.
func _unstuck(turn: EnemyTurn, notes: Dictionary) -> Vector3:
	if turn.direction == Vector3.ZERO:
		notes.looked = 0.0
		notes.at = turn.position
		return turn.direction
	if notes.sidelong > 0.0:
		notes.sidelong -= turn.delta
		return turn.direction.rotated(Vector3.UP, 1.3 if turn.enemy & 1 == 0 else -1.3)
	notes.looked += turn.delta
	if notes.looked >= STUCK_AFTER:
		if _flat(turn.position - notes.at).length() < HEADWAY * turn.pace:
			notes.sidelong = STUCK_AFTER
		notes.looked = 0.0
		notes.at = turn.position
	return turn.direction


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


## A number of its own between 0 and 1 for every slot, neighbours far apart.
static func _share(i: int) -> float:
	return fposmod(i * 0.61803399, 1.0)
