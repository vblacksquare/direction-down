extends RefCounted
## A playtest bot: one hero played by rules a person plays by. It only says what a client says (an input frame every
## tick, a row picked in an object's panel) and only goes by what a player can see: the enemies as they stood its
## reaction time ago, those in front of its camera or close by for aiming, the minimap's marks for the rest, the
## announced attacks it has had time to notice, and its own HUD. Its hands are not exact: it turns at a limited speed
## and misses by a skill's aiming error.

const Nav := preload("res://tools/playtest/nav.gd")
const Senses := preload("res://tools/playtest/senses.gd")

## What tells a weak player from a good one (0, 0.5 and 1 of a skill; skill_of mixes what lies between). reaction: seconds; aim: standard deviation of the aim, radians; turn:
## radians a second; miss: the chance an announced attack goes unnoticed; dodge: the chance an enemy's shot is
## sidestepped; dash, jump, slide: how readily; charged: the chance a spear is held for a full throw; focus: picks
## targets by what they are rather than by how near; boss: minutes on a planet before it goes for the boss.
const SKILLS := {
	"weak": {"reaction": 0.45, "aim": 0.085, "turn": 3.8, "miss": 0.35, "dodge": 0.2, "dash": 0.35, "jump": 0.15,
		"slide": 0.0, "charged": 0.05, "focus": false, "boss": Vector2(4.0, 12.0), "heat": 1.01, "mana_keep": 0.0},
	"middling": {"reaction": 0.3, "aim": 0.042, "turn": 7.0, "miss": 0.15, "dodge": 0.55, "dash": 0.75, "jump": 0.4,
		"slide": 0.15, "charged": 0.2, "focus": false, "boss": Vector2(5.0, 8.0), "heat": 0.92, "mana_keep": 10.0},
	"good": {"reaction": 0.2, "aim": 0.018, "turn": 10.5, "miss": 0.05, "dodge": 0.85, "dash": 0.95, "jump": 0.7,
		"slide": 0.4, "charged": 0.35, "focus": true, "boss": Vector2(5.0, 7.0), "heat": 0.85, "mana_keep": 10.0},
}
## Metres kept from the nearest enemy, by the class of the main weapon: closer it backs off, farther it closes in.
const DISTANCE := {"throwing": Vector2(7.0, 15.0), "shotgun": Vector2(4.0, 8.0), "bow": Vector2(10.0, 22.0),
	"beam": Vector2(9.0, 18.0),
	"guns": Vector2(8.0, 18.0), "": Vector2(5.0, 12.0)}
## What the minimap shows, metres.
const MAP_RANGE := 70.0
## Half the width of the camera's view, radians, and how near an enemy is noticed all round.
const VIEW_HALF := 0.95
const HEARD := 9.0
## Skills by name, as numbers from 0 to 1.
const LEVELS := {"weak": 0.0, "middling": 0.5, "good": 1.0}
## Metres over the ground a flying hero fights at, a weak player and a good one.
const HOVER := Vector2(3.0, 9.0)
const DT := 1.0 / 60.0
## Seconds a person takes to read three cards in a fight.
const CHOICE_TIME := 3.0
const VALUE := {"white": 1.0, "green": 3.0, "epic": 6.0, "red": 18.0, "yellow": 18.0}

var world: World
var p: Player
var senses: Senses
var nav: Nav
var skill: Dictionary
## The skill as a number, 0 (weak) to 1 (good).
var level := 0.5
var rng := RandomNumberGenerator.new()
## Seconds it still thinks about what to raise with a new level.
var _choice_wait := CHOICE_TIME
## Shared by the bots of a run: {"boss_after": seconds on the planet, "level_start": run time, "seen": object ids,
## "visited": cells, "claims": object id -> [peer, run time it lapses]}.
var team: Dictionary

var yaw := 0.0
var pitch := 0.0
var seq := 0
var goal: Dictionary = {}
## The enemy being fought: {"slot", "gen", "at" (middle), "vel", "dist", "radius", "seen"}.
var target: Dictionary = {}
var threats: Array[Dictionary] = []
var _err := Vector2.ZERO
var _err_to := Vector2.ZERO
var _err_wait := 0.0
var _move := Vector3.ZERO
var _sprint := false
## Enemies are upon it: no time for a full draw.
var _crowded := false
## It stands where an announced blow or a shot is coming.
var _in_danger := false
var _jump := false
var _jump_wait := 0.0
var _slide := 0.0
var _dash := false
var _dash_wait := 0.0
var _interact_wait := 0.0
var _think := 0
var _path := PackedVector2Array()
var _path_to := Vector3.INF
var _path_age := 0.0
var _strafe := 1.0
var _strafe_wait := 0.0
## Telegraph id -> [run time it was first there, whether it is noticed].
var _telegraphs: Dictionary = {}
var _shots: Dictionary = {}
var _hold := 0
var _grasp := {}
var _grasp_wait := 0.0
var _blacklist: Dictionary = {}
var _stuck_at := Vector3.ZERO
var _stuck_wait := 2.0
var _detour := 0.0
var _detour_way := Vector3.ZERO
var _explore := Vector3.INF
## Seconds left in which it looks where it goes rather than at its target: a leap goes where one looks.
var _look_ahead := 0.0


## `p_skill`: a name of SKILLS or a number from 0 to 1. `reaction` (seconds) and `aim` (radians) say otherwise if >= 0.
func _init(p_world: World, player: Player, p_senses: Senses, p_skill: String, p_team: Dictionary, p_seed: int,
		reaction := -1.0, aim := -1.0) -> void:
	world = p_world
	p = player
	senses = p_senses
	level = level_of(p_skill)
	skill = skill_of(level)
	if reaction >= 0.0:
		skill.reaction = reaction
	if aim >= 0.0:
		skill.aim = aim
	team = p_team
	rng.seed = p_seed
	yaw = rng.randf_range(-PI, PI)


static func level_of(name_or_number: String) -> float:
	if LEVELS.has(name_or_number):
		return LEVELS[name_or_number]
	return clampf(float(name_or_number), 0.0, 1.0) if name_or_number.is_valid_float() else 0.5


## The skill at `at` (0 to 1): between the two named ones around it.
static func skill_of(at: float) -> Dictionary:
	var low: Dictionary = SKILLS["weak" if at < 0.5 else "middling"]
	var high: Dictionary = SKILLS["middling" if at < 0.5 else "good"]
	var t := at * 2.0 if at < 0.5 else at * 2.0 - 1.0
	var out := {}
	for key: String in low:
		if low[key] is bool:
			out[key] = high[key] if t >= 0.5 else low[key]
		else:
			out[key] = lerp(low[key], high[key], t)
	return out


## A new level: nothing of the old one is known.
func new_level(p_nav: Nav) -> void:
	nav = p_nav
	goal = {}
	target = {}
	threats = []
	_path = PackedVector2Array()
	_path_to = Vector3.INF
	_blacklist.clear()
	_telegraphs.clear()
	_shots.clear()
	_explore = Vector3.INF
	_hold = 0
	_grasp = {}


## The input frame of this tick.
func frame() -> Array:
	seq += 1
	if not p.alive or world.run_over:
		return [seq, 0.0, 0.0, yaw, pitch, 0, [], 0]
	_timers()
	_think -= 1
	if _think <= 0:
		_think = 6
		_look()
		_choose_goal()
		_steer()
	var buttons := 0
	var pressed: Array = []
	_aim()
	_fight(pressed)
	buttons |= _hands()
	_burst(pressed)
	buttons |= _wings()
	var local := Basis(Vector3.UP, yaw).inverse() * _move
	var move := Vector2(local.x, local.z).limit_length(1.0)
	if _sprint:
		buttons |= NetConst.BTN_SPRINT
	if _jump:
		_jump = false
		buttons |= NetConst.BTN_JUMP
	if _slide > 0.0:
		buttons |= NetConst.BTN_CROUCH
	return [seq, move.x, move.y, wrapf(yaw, -PI, PI), pitch, buttons, pressed, 0]


## Raises one of what a new level offers, whichever: which ability is worth more is not for it to know.
func _choose_level() -> void:
	if p.offer.is_empty():
		_choice_wait = CHOICE_TIME
		return
	_choice_wait -= DT
	if _choice_wait <= 0.0:
		_choice_wait = CHOICE_TIME
		world.experience.choose(p, p.offer_number, rng.randi_range(0, p.offer.size() - 1))


func _timers() -> void:
	_choose_level()
	_jump_wait -= DT
	_dash_wait -= DT
	_interact_wait -= DT
	_grasp_wait -= DT
	_slide -= DT
	_detour -= DT
	_look_ahead -= DT
	_path_age += DT
	_strafe_wait -= DT
	if _strafe_wait <= 0.0:
		_strafe = -_strafe
		_strafe_wait = rng.randf_range(0.7, 2.2)
	_err_wait -= DT
	if _err_wait <= 0.0:
		_err_wait = 0.25
		_err_to = Vector2(rng.randfn(0.0, skill.aim), rng.randfn(0.0, skill.aim) * 0.7)
	_err = _err.lerp(_err_to, 0.2)
	_stuck_wait -= DT


# --- Seeing ------------------------------------------------------------------

## The enemies as they were a reaction ago: all the minimap shows, nearest first, and which of them can be aimed at.
func _look() -> void:
	threats = []
	var look := senses.seen(skill.reaction)
	if look.is_empty():
		return
	var e := world.enemies
	var here := p.position
	var ahead := PlayerMotor.aim_dir(yaw, 0.0)
	var late := world.run_time - float(look.time)
	for i: int in look.size:
		if look.alive[i] == 0 or i >= e.size or e.alive[i] == 0 or e.gen[i] != look.gen[i]:
			continue
		var vel: Vector3 = look.vel[i]
		var at: Vector3 = look.pos[i] + vel * late
		var dx := at.x - here.x
		var dz := at.z - here.z
		var d2 := dx * dx + dz * dz
		if d2 > MAP_RANGE * MAP_RANGE:
			continue
		var dist := sqrt(d2)
		var def: EnemyDef = e.defs[e.etype[i]]
		var scale := e.scale_of(i)
		threats.append({"slot": i, "gen": e.gen[i], "def": def, "dist": dist, "vel": vel,
			"at": at + Vector3(0.0, def.height * scale * 0.5, 0.0), "radius": def.radius * scale,
			"elite": e.elite[i] > 0, "boss": world.boss_fight.is_boss(i),
			"seen": dist < HEARD or (dist > 0.01 and (dx * ahead.x + dz * ahead.z) / dist > cos(VIEW_HALF)),
			"gap": dist - def.radius * scale})
	threats.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.gap < b.gap)
	_pick_target()


## The one to shoot at: the nearest worth it, a good player minds what it is. Kept while it stays so.
func _pick_target() -> void:
	var reach := 45.0
	var best: Dictionary = {}
	var best_score := -INF
	var tried := 0
	var space := p.get_world_3d().direct_space_state
	var eye := p.eye(p.position, yaw)
	for t: Dictionary in threats:
		if t.dist > reach:
			continue
		var score := -float(t.gap)
		# The boss is what the run waits on; not while others are on top of it.
		if t.boss:
			score += 4.0 if _crowded else 16.0
		if skill.focus:
			if t.elite:
				score += 5.0
			if t.def.id == "army_beacon" or t.def.id == "nest_heart":
				score += 6.0
		if not target.is_empty() and t.slot == target.slot and t.gen == target.gen:
			score += 3.0
		# What shoots gets shot: left alone at range, the shooters pile up.
		if t.def.projectile != "":
			score += 7.0
		if not t.seen:
			score -= 10.0
		if score <= best_score:
			continue
		tried += 1
		if tried > 6:
			break
		var query := PhysicsRayQueryParameters3D.create(eye, t.at, 1)
		if not space.intersect_ray(query).is_empty():
			continue
		best = t
		best_score = score
	target = best


# --- Deciding where to go ----------------------------------------------------

func _choose_goal() -> void:
	_remember()
	# Aboard the ship there is one thing to do: stand on the hatch, and the rest follows.
	var next := _goal("hatch", ShipBay.ORIGIN + ShipBay.HATCH, "hatch") if world.flight.on() else _wanted_goal()
	if next.is_empty():
		goal = {}
		return
	if goal.get("key", "") != next.key:
		next["since"] = world.run_time
		next["closest"] = INF
		next["progress"] = world.run_time
		goal = next
		return
	goal.merge(next, true)
	var dist := _flat(p.position, goal.pos)
	if dist < float(goal.closest) - 1.0:
		goal.closest = dist
		goal.progress = world.run_time
	elif world.run_time - float(goal.progress) > 30.0 and goal.kind not in ["boss", "zone", "revive", "friend"]:
		_blacklist[goal.key] = world.run_time + 120.0
		goal = {}


func _remember() -> void:
	for o: Dictionary in world.objects.list.values():
		if _flat(p.position, o.pos) < MAP_RANGE:
			team.seen[o.id] = true
	team.visited[Vector2i(floori(p.position.x / 40.0), floori(p.position.z / 40.0))] = true


func _goal(kind: String, pos: Vector3, key: String, extra: Dictionary = {}) -> Dictionary:
	var out := {"kind": kind, "pos": pos, "key": key}
	out.merge(extra)
	return out


func _allowed(key: String) -> bool:
	return float(_blacklist.get(key, 0.0)) <= world.run_time


func _wanted_goal() -> Dictionary:
	var here := p.position
	var health := p.hp / maxf(float(p.stats.max_health), 1.0)
	# The fallen first.
	var fallen := _nearest_fallen()
	var fighting_boss := world.boss_fight.stage in ["arriving", "fight"]
	if fallen and _flat(here, fallen.position) < (60.0 if fighting_boss else 200.0) and (health > 0.3 or threats.is_empty()):
		return _goal("revive", fallen.position, "revive%d" % fallen.peer_id, {"player": fallen})
	# The sea is coming up over the ground it stands on.
	var tide := world.level.tide
	if tide and tide.phase in [TideClock.WARNING, TideClock.RISING, TideClock.HIGH]:
		var high := float(tide.clock.rules.high)
		if here.y < high + 0.05:
			var up := nav.ground_above(here, high + 0.15)
			return _goal("tide", up, "tide")
	var escape := world.evacuation
	if escape.stage in ["open", "leaving", "charge"]:
		if escape.stage == "leaving":
			var left := escape.ends_at - world.run_time
			var back := _flat(here, escape.center) / 4.0 + 50.0
			if left > back:
				var loot := _loot(escape.center, minf((left - back) * 2.0, 50.0))
				if not loot.is_empty():
					return loot
		elif escape.stage == "charge":
			var loot := _loot(escape.center, 25.0)
			if not loot.is_empty():
				return loot
		return _goal("zone", escape.center, "zone")
	var boss := world.boss_fight
	if boss.stage in ["arriving", "fight"]:
		# Stays near the boss, which the screen marks wherever it is.
		var point := _boss_at()
		if _flat(here, point) > 28.0:
			return _goal("boss", point, "fight")
		var near_pickup := _pickup(here, 12.0)
		return near_pickup
	var friend := _straggling()
	if friend:
		return _goal("friend", friend.position, "friend%d" % friend.peer_id)
	# Badly hurt, it breaks away until it has caught its breath.
	var fleeing: bool = goal.get("kind", "") == "retreat"
	if health < (0.55 if fleeing else 0.35) and not threats.is_empty() and threats[0].gap < (25.0 if fleeing else 12.0):
		return _retreat()
	var pickup := _pickup(here, 45.0)
	if not pickup.is_empty():
		return pickup
	var on_planet := world.run_time - float(team.level_start)
	var leader := _leader()
	var loot := _loot(here, INF) if leader == p or not leader else _loot(leader.position, 30.0)
	if boss.stage == "idle" and GameModeDef.now().boss:
		var ready := on_planet >= float(team.boss_after)
		if not ready and on_planet >= 210.0 and loot.is_empty() and p.gold < world.objects.cost_of({"kind": "chest_small"}, p):
			ready = true
		if (ready and health > 0.5) or on_planet > float(team.boss_after) + 180.0:
			return _goal("boss", boss.point(), "boss")
	# A camp once there is nothing to spend on close by.
	var strong := _cards() >= 8 and health > 0.65
	if strong and on_planet > 150.0 and level >= 0.25 and (loot.is_empty() or _flat(here, loot.pos) > 45.0):
		var camp := _camp()
		if not camp.is_empty():
			return camp
	if not loot.is_empty():
		team.claims[loot.object] = [p.peer_id, world.run_time + 3.0]
		return loot
	if leader and leader != p:
		return _goal("friend", leader.position, "friend%d" % leader.peer_id)
	return _wander()  # gdlint: ignore=max-returns


func _cards() -> int:
	var n := 0
	for id: String in p.items:
		var def: ItemDef = Content.items.get(id)
		if def and not def.innate and def.ability == "":
			n += int(p.items[id])
	return n


func _nearest_fallen() -> Player:
	var best: Player = null
	for other: Player in world.players.values():
		if other == p or other.alive or other.waiting or Dials.of("revival_allowed") < 0.5:
			continue
		if best == null or p.position.distance_squared_to(other.position) < p.position.distance_squared_to(best.position):
			best = other
	return best


## The one the group goes after: the first still standing.
func _leader() -> Player:
	var best: Player = null
	for other: Player in world.players.values():
		if other.alive and (best == null or other.peer_id < best.peer_id):
			best = other
	return best


## In a group nobody goes off alone: the leader picks the way, the others go after it once it is some way off.
func _straggling() -> Player:
	var leader := _leader()
	if not leader or leader == p:
		return null
	var far := 14.0 if goal.get("kind", "") == "friend" else 28.0
	return leader if _flat(p.position, leader.position) > far else null


## Whether another of the group is already on its way to this.
func _claimed(id: int) -> bool:
	var claim: Array = team.claims.get(id, [])
	if claim.is_empty() or claim[0] == p.peer_id or world.run_time > float(claim[1]):
		return false
	var other: Player = world.players.get(claim[0])
	return other != null and other.alive


func _pickup(around: Vector3, reach: float) -> Dictionary:
	var best: Dictionary = {}
	var best_d := reach
	for entry: Dictionary in world.pickups.list.values():
		var d := _flat(around, entry.pos)
		if d < best_d and _allowed("pickup%d" % entry.id):
			best_d = d
			best = _goal("pickup", entry.pos, "pickup%d" % entry.id)
	return best


## The thing worth walking to: a chest it can pay for, a shop or an altar it would use, a crate or a barrel close by.
func _loot(around: Vector3, reach: float) -> Dictionary:
	var best: Dictionary = {}
	var best_score := INF
	var health := p.hp / maxf(float(p.stats.max_health), 1.0)
	for id: int in team.seen:
		var o: Dictionary = world.objects.list.get(id, {})
		if o.is_empty() or o.used or not _allowed("object%d" % id) or _claimed(id):
			continue
		var d := _flat(around, o.pos)
		if d > reach:
			continue
		var def := MapObjects.def_of(o)
		var cost := world.objects.cost_of(o, p)
		# How far it is worth going for: the score is the distance, less what draws one there.
		var score := d + absf(o.pos.y - p.position.y) * 4.0
		if def.group == "chest":
			if cost > p.gold:
				continue
			score -= 25.0 + (10.0 if def.cost >= 50.0 else 0.0)
		elif def.id in ["nest_cache", "outpost_cache"]:
			if not bool(o.state.get("open", false)):
				continue
			score -= 40.0
		elif def.id == "barrel" or def.id == "crate":
			if d > 22.0:
				continue
			score += 12.0
		elif def.id == "terminal":
			if _best_row(o).is_empty():
				continue
			score -= 10.0
		elif def.id == "exchanger":
			if cost > p.gold or _spare() == "":
				continue
			score += 20.0
		elif def.id == "altar_chance":
			if p.gold < cost * 2.5:
				continue
		elif def.id == "altar_blood":
			if health < 0.95 or level < 0.25 or _cards() < 6 \
					or not threats.is_empty() and threats[0].dist < 25.0:
				continue
			score += 15.0
		elif def.id == "altar_challenge":
			if health < 0.8 or _cards() < 8 or o.get("busy", false):
				continue
		elif def.choose.is_valid() or cost > p.gold:
			continue
		if score < best_score:
			best_score = score
			best = _goal("object", o.pos, "object%d" % id, {"object": id})
	return best


## A card it has two or more of, of the commonest kind: what it would hand the exchanger.
func _spare() -> String:
	var best := ""
	for id: String in p.items:
		var def: ItemDef = Content.items.get(id)
		if def and def.rarity == "white" and int(p.items[id]) >= 3 and Pickups.can_drop(p.character, id):
			best = id
	return best


## The row of a terminal's panel it would take, {} if it can buy nothing. An untouched terminal is worth a look once
## it has the price of the cheapest card.
func _best_row(o: Dictionary) -> Dictionary:
	if not o.state.has("offers"):
		return {"key": -1} if p.gold >= world.objects.price(30.0, world.difficulty) else {}
	var def := MapObjects.def_of(o)
	var best: Dictionary = {}
	for row: Dictionary in def.choices.call(world, p, o):
		if not row.get("enabled", false):
			continue
		var item: ItemDef = Content.items.get(str(row.get("item", "")))
		if item and (best.is_empty() or VALUE.get(item.rarity, 1.0) > VALUE.get((Content.items[best.item] as ItemDef).rarity, 1.0)):
			best = row
	return best


func _camp() -> Dictionary:
	for camp: Dictionary in world.camps.list:
		if camp.cleared or not _allowed("camp%d" % camp.id) or _flat(p.position, camp.center) > 90.0:
			continue
		return _goal("camp", camp.center, "camp%d" % camp.id, {"camp": camp.id})
	return {}


## A way out: far from where the enemies near are thickest, on dry ground, kept until it is reached.
func _retreat() -> Dictionary:
	var here := p.position
	if goal.get("kind", "") == "retreat" and _flat(here, goal.pos) > 6.0 and world.run_time - float(goal.since) < 6.0:
		return goal
	var half := world.level.map_half - 8.0
	var best := here
	var best_score := -INF
	for k in 12:
		var way := Vector3(cos(TAU * k / 12.0), 0.0, sin(TAU * k / 12.0))
		var at := here + way * 30.0
		if absf(at.x) > half or absf(at.z) > half or world.level.is_water(at.x, at.z):
			continue
		var score := 0.0
		for t: Dictionary in threats:
			if t.dist < 30.0:
				score += minf(_flat(at, t.at), 40.0) * (2.0 if t.def.projectile != "" else 1.0)
				# Not through them.
				if way.dot((t.at - here).normalized()) > 0.7 and t.dist < 12.0:
					score -= 30.0
		if score > best_score:
			best_score = score
			best = at
	best.y = world.level.height_at(best.x, best.z)
	return _goal("retreat", best, "retreat%d" % roundi(best.x + best.z * 1000.0))


func _boss_at() -> Vector3:
	var e := world.enemies
	for i in e.size:
		if e.alive[i] != 0 and world.boss_fight.is_boss(i):
			return e.pos[i]
	return world.boss_fight.point()


## Where it has not been yet.
func _wander() -> Dictionary:
	var half := world.level.map_half - 12.0
	if _explore == Vector3.INF or _flat(p.position, _explore) < 10.0 or not _allowed("explore"):
		_blacklist.erase("explore")
		var best := Vector3.INF
		for i in 12:
			var at := Vector3(rng.randf_range(-half, half), 0.0, rng.randf_range(-half, half))
			var cell := Vector2i(floori(at.x / 40.0), floori(at.z / 40.0))
			if team.visited.has(cell) or world.level.is_water(at.x, at.z):
				continue
			if best == Vector3.INF or _flat(p.position, at) < _flat(p.position, best):
				best = at
		if best == Vector3.INF:
			team.visited.clear()
			best = Vector3(rng.randf_range(-half, half), 0.0, rng.randf_range(-half, half))
		best.y = world.level.height_at(best.x, best.z)
		_explore = best
	return _goal("explore", _explore, "explore")


# --- Moving ------------------------------------------------------------------

## The way it walks for the next few ticks: towards the goal, away from what is too near, clear of announced attacks.
func _steer() -> void:
	var here := p.position
	var dangers := _dangers()
	var keep := _keep()
	var near: Array[Dictionary] = []
	var high := _height() > 2.5
	for t: Dictionary in threats:
		if t.gap > keep.y + 4.0 or near.size() >= 24:
			break
		if high and not t.boss and t.def.projectile == "":
			continue
		near.append(t)
	var want := Vector3.ZERO
	var walking := false
	if not goal.is_empty():
		want = _way_to(goal)
		walking = want != Vector3.ZERO
	_sprint = walking and (_flat(here, goal.get("pos", here)) > 8.0 or goal.kind == "retreat")
	var pressing := 0
	for t: Dictionary in near:
		if t.gap < keep.x:
			pressing += 1
	var crowded: bool = pressing >= 3 or (pressing > 0 and near[0].gap < keep.x * 0.6)
	var fighting: bool = goal.is_empty() or goal.kind in ["boss", "camp"] and not walking \
		or crowded and goal.get("kind", "") not in ["revive", "tide", "retreat"]
	# A few steps from what it came for, it takes the blows and gets there.
	if walking and goal.kind in ["object", "pickup"] and _flat(here, goal.pos) < 12.0 and p.hp > p.stats.max_health * 0.6:
		fighting = false
	# Gets out of a crowd at a run.
	_crowded = crowded
	if crowded:
		_sprint = true
	if goal.get("kind", "") == "hatch":
		fighting = false
	if fighting and not target.is_empty():
		var to: Vector3 = target.at - here
		to.y = 0.0
		to = to.normalized()
		var side := Vector3(-to.z, 0.0, to.x) * _strafe
		if target.gap > keep.y:
			want = want + to * 1.5
		elif pressing > 0:
			want = want * 0.4 + side * 0.8 - to * 0.6
		else:
			want = want * 0.4 + side
	elif walking and not near.is_empty() and near[0].gap < keep.y:
		var to: Vector3 = near[0].at - here
		want += Vector3(-to.z, 0.0, to.x).normalized() * _strafe * 0.35
	if _detour > 0.0:
		want = _detour_way
	# The ship takes those in its zone: once the last of the countdown runs, or with nothing to fetch, it stays in it.
	var ring := 0.0
	if goal.get("kind", "") == "zone" and world.evacuation.stage != "charge":
		ring = float(world.evacuation.rules.radius) * 0.75
	var best := Vector3.ZERO
	var best_score := -INF
	for k in 17:
		var way := Vector3.ZERO if k == 16 else Vector3(cos(TAU * k / 16.0), 0.0, sin(TAU * k / 16.0))
		var at := here + way * 3.0
		var score := way.dot(want.limit_length(1.5)) * 3.0 + way.dot(_move) * 0.4
		# A crowd pushes no harder than a few of it would, or nothing else would count.
		var push := 0.0
		for t: Dictionary in near:
			var gap := Vector2(at.x - t.at.x, at.z - t.at.z).length() - float(t.radius)
			if gap < keep.x:
				push += (keep.x - gap) / keep.x * (3.0 if t.boss else 1.2)
		score -= push * minf(1.0, 4.0 / maxf(pressing, 1))
		if ring > 0.0:
			var out := _flat(at, goal.pos) - ring
			var now := _flat(here, goal.pos)
			if out > 0.0 and now < ring + 3.0:
				score -= 6.0 + out
		for danger: Dictionary in dangers:
			if _within(danger, at) or (way != Vector3.ZERO and _within(danger, here + way * 1.5)):
				score -= 40.0
		if way != Vector3.ZERO:
			var step := here + way * 1.6
			var rise := world.level.height_at(step.x, step.z) - here.y
			if rise > nav.climb and not (walking and way.dot(want) > 0.9):
				score -= 8.0
		# Not past the border; once there, the further back the better.
		var outside := world.level.distance_outside(at)
		if outside > 0.0:
			var now := world.level.distance_outside(here)
			score -= (outside - now) * 4.0 + (20.0 if now <= 0.0 else 0.0)
		if score > best_score:
			best_score = score
			best = way
	_move = best
	if goal.get("kind", "") == "hatch":
		# The room is its own place: straight across its floor.
		_move = want
	_reflexes(dangers, pressing, walking)


## Jumps, strafes and slides: what the feet do on their own.
func _reflexes(dangers: Array, pressing: int, walking: bool) -> void:
	var here := p.position
	_in_danger = dangers.any(func(danger: Dictionary) -> bool: return _within(danger, here))
	var health := p.hp / maxf(float(p.stats.max_health), 1.0)
	var ahead := here + _move * 1.4
	var rise := world.level.height_at(ahead.x, ahead.z) - here.y
	if _move != Vector3.ZERO and rise > 0.35 and rise <= nav.climb + 0.3:
		_hop()
	for danger: Dictionary in dangers:
		if not _within(danger, here):
			continue
		if danger.shape == "wave":
			if rng.randf() < skill.jump + 0.4:
				_hop()
		elif _dash_wait <= 0.0 and danger.left < 0.5 and _move != Vector3.ZERO and rng.randf() < skill.dash:
			_dash = true
			_dash_wait = 0.8
	if pressing > 0 and not threats.is_empty() and threats[0].gap < 2.2:
		if _dash_wait <= 0.0 and (health < 0.5 or pressing >= 5) and rng.randf() < skill.dash * 0.4:
			_dash = true
			_dash_wait = 1.0
		elif rng.randf() < skill.jump * 0.08:
			_hop()
	if walking and pressing >= 3 and _slide <= 0.0 and not bool(p.motor["grounded"]) and rng.randf() < skill.slide * 0.1:
		_slide = rng.randf_range(0.7, 1.4)
	if _stuck_wait <= 0.0:
		_stuck_wait = 2.0
		if walking and _flat(here, _stuck_at) < 1.2:
			_hop()
			_detour = 0.8
			_detour_way = Vector3(1.0, 0.0, 0.0).rotated(Vector3.UP, rng.randf() * TAU)
			_path_to = Vector3.INF
		_stuck_at = here


func _hop() -> void:
	if _jump_wait <= 0.0:
		_jump = true
		_jump_wait = 0.5


## Towards a goal, by the next point of the way there; nothing once it has arrived.
func _way_to(to: Dictionary) -> Vector3:
	var here := p.position
	var dist := _flat(here, to.pos)
	var arrive := 1.4
	if to.kind == "hatch":
		var way: Vector3 = to.pos - here
		way.y = 0.0
		# A fast hero needs metres to stop: let go of the keys in time, or it runs over the hatch and back for ever.
		var speed := maxf(Vector2(p.velocity.x, p.velocity.z).dot(Vector2(way.x, way.z).normalized()), 0.0)
		var brakes := speed * speed / (2.0 * PlayerMotor.tuned(p.stats, "ground_accel"))
		return way.normalized() if way.length() - brakes > ShipBay.HATCH_HALF * 0.6 else Vector3.ZERO
	match str(to.kind):
		"zone":
			arrive = float(world.evacuation.rules.radius) * 0.6
		"boss":
			arrive = 2.0 if to.key == "boss" else 25.0
		"camp":
			arrive = 10.0
		"friend":
			arrive = 15.0
		"revive":
			arrive = 1.8
		"object":
			var object: Dictionary = world.objects.list.get(int(to.get("object", -1)), {})
			# A structure is wider than that: beside it is as near as he gets.
			arrive = 1.8 if object.is_empty() else maxf(1.8, MapObjects.use_range(object) - 0.6)
		"pickup":
			arrive = 0.8
	if dist < arrive and absf(to.pos.y - here.y) < 2.5:
		return Vector3.ZERO
	if _path_to.distance_squared_to(to.pos) > 9.0 or _path_age > 3.0:
		_path = nav.path(here, to.pos)
		_path_to = to.pos
		_path_age = 0.0
	while _path.size() > 0 and Vector2(here.x, here.z).distance_to(_path[0]) < 1.6:
		_path.remove_at(0)
	var next: Vector3 = to.pos if _path.size() == 0 else Vector3(_path[0].x, here.y, _path[0].y)
	next.y = here.y
	return (next - here).normalized()


func _keep() -> Vector2:
	var kind := ""
	for id: String in p.ability_state:
		var def: AbilityDef = Content.abilities[id]
		if def.bind != "mouse_left":
			continue
		if def.weapon:
			kind = def.weapon.kind
		elif def.hold and def.reach > 0.0:
			kind = "guns"  # fired by an ability of its own, as Hex's twin guns are
	var keep: Vector2 = DISTANCE.get(kind, DISTANCE[""])
	# What bursts round the caster has to get near: a flying hero does it from above.
	if PlayerMotor.flies(p.stats):
		keep = Vector2(3.0, 9.0)
	if not target.is_empty() and target.boss:
		keep = Vector2(maxf(keep.x, 8.0), maxf(keep.y, 14.0))
	return keep


## The announced attacks it has noticed, each with the seconds left until it lands.
func _dangers() -> Array:
	var out: Array = []
	var here := {}
	for c: Dictionary in world.enemy_attacks.casts:
		var t: Dictionary = c.telegraph
		here[t.id] = true
		if not _telegraphs.has(t.id):
			_telegraphs[t.id] = [world.run_time, rng.randf() >= skill.miss]
		var seen: Array = _telegraphs[t.id]
		if not seen[1] or world.run_time - float(seen[0]) < skill.reaction:
			continue
		out.append({"cast": c, "t": t, "shape": str(t.shape), "left": float(c.time)})
	for id: Variant in _telegraphs.keys():
		if not here.has(id):
			_telegraphs.erase(id)
	var shots := world.projectiles
	for i in shots.count:
		if shots.by_player[i] == 1 or _flat(p.position, shots.pos[i]) > 18.0:
			continue
		var id := shots.pid[i]
		if not _shots.has(id):
			_shots[id] = [world.run_time, rng.randf() < skill.dodge]
		var seen: Array = _shots[id]
		if not seen[1] or world.run_time - float(seen[0]) < skill.reaction:
			continue
		var fall := shots.gravity[i]
		if fall > 0.0:
			var height := maxf(shots.pos[i].y - p.position.y - 0.5, 0.0)
			var lift := shots.vel[i].y
			var time := (lift + sqrt(lift * lift + 2.0 * fall * height)) / fall
			if time < 1.6:
				var spot: Vector3 = shots.pos[i] + Vector3(shots.vel[i].x, 0.0, shots.vel[i].z) * time
				out.append({"shape": "lob", "at": spot, "left": time})
		else:
			out.append({"shape": "shot", "at": shots.pos[i], "vel": shots.vel[i], "left": 0.4})
	return out


func _within(danger: Dictionary, at: Vector3) -> bool:
	if danger.shape == "shot":
		var flat := Vector2(danger.vel.x, danger.vel.z)
		if flat.length_squared() < 1.0:
			return Vector2(at.x - danger.at.x, at.z - danger.at.z).length() < 3.0
		var to := Vector2(at.x - danger.at.x, at.z - danger.at.z)
		var along := to.dot(flat.normalized())
		return along > -0.5 and along < flat.length() * 0.8 and absf(to.cross(flat.normalized())) < 1.1
	if danger.shape == "lob":
		return Vector2(at.x - danger.at.x, at.z - danger.at.z).length() < 3.0
	var t: Dictionary = danger.t
	var c: Dictionary = danger.cast
	var feet := Vector3(at.x, p.position.y, at.z)
	if danger.shape == "wave":
		# It matters as it comes: a ring a couple of metres wide at where it has got to.
		for point: Vector3 in t.points:
			var radius := EnemyAttacks.wave_radius(t, float(c.telegraph.active) - float(c.left)) if danger.left <= 0.0 else 1.0
			var d := Vector2(at.x - point.x, at.z - point.z).length()
			if d > radius - 0.5 and d < radius + 2.5:
				return true
		return false
	return world.enemy_attacks._inside(c.def, t, feet, 0.7)


# --- Aiming and fighting -----------------------------------------------------

func _aim() -> void:
	var point := Vector3.INF
	var weapon_speed := 0.0
	var drop := 0.0
	for id: String in p.ability_state:
		var def: AbilityDef = Content.abilities[id]
		if def.weapon and def.bind == "mouse_left" and def.weapon.projectile != "":
			var shot: ProjectileDef = Content.projectiles[def.weapon.projectile]
			weapon_speed = shot.speed
			drop = shot.gravity
	if not _grasp.is_empty():
		point = _grasp.at
		weapon_speed = 0.0
		drop = 0.0
	elif not target.is_empty() and _look_ahead <= 0.0:
		point = target.at
	if point == Vector3.INF:
		# Looks where it goes.
		if _move != Vector3.ZERO:
			_turn(atan2(-_move.x, -_move.z), 0.0)
		return
	var origin := p.eye(p.position, yaw)
	if weapon_speed > 0.0:
		var flight := origin.distance_to(point) / weapon_speed
		point += target.vel * flight * (0.9 if skill.focus else 0.5)
		point.y += 0.5 * drop * flight * flight
	var to := point - origin
	_turn(atan2(-to.x, -to.z) + _err.x, atan2(to.y, Vector2(to.x, to.z).length()) + _err.y)


func _turn(to_yaw: float, to_pitch: float) -> void:
	var step: float = skill.turn * DT
	# Quick to get there, slower for the last bit, as a hand is.
	var dy := wrapf(to_yaw - yaw, -PI, PI)
	yaw = wrapf(yaw + clampf(dy * 0.35, -step, step), -PI, PI)
	pitch += clampf((to_pitch - pitch) * 0.35, -step, step)
	pitch = clampf(pitch, -1.4, 1.4)


## Whether the crosshair is on the target, or near enough to fire: `slack` metres beside it.
func _on_target(slack: float) -> bool:
	if target.is_empty():
		return false
	var origin := p.eye(p.position, yaw)
	var to: Vector3 = target.at - origin
	var off := PlayerMotor.aim_dir(yaw, pitch).angle_to(to)
	return off < atan2(float(target.radius) + slack, maxf(to.length(), 0.5)) + skill.aim


func _press_ability(id: String, pressed: Array) -> void:
	if p.ability_state.has(id):
		pressed.append(Abilities.index_of(id))


func _fight(pressed: Array) -> void:
	var primary_ready := false
	var ids: Array = p.ability_state.keys()
	var reach := 0.0 if target.is_empty() else p.position.distance_to(target.at)
	for id: String in ids:
		var def: AbilityDef = Content.abilities[id]
		var s: Array = p.ability_state[id]
		var w := def.weapon
		if def.movement:
			continue
		if w:
			match w.kind:
				"throwing":
					primary_ready = w.ready(s)
					if _hold > 0:
						_hold -= 1
						_press_ability(id, pressed)
					elif w.ready(s) and float(s[WeaponDef.GAUGE]) <= 0.0 and reach > 0.0 and reach < 30.0 and _on_target(0.8):
						var charged: bool = w.charge_time > 0.0 and reach > 8.0 and rng.randf() < skill.charged
						_hold = int(w.charge_time / p.attack_speed() * 60.0) + 2 if charged else 1
						_hold -= 1
						_press_ability(id, pressed)
				"bow":
					var drawn := float(s[WeaponDef.GAUGE])
					var want := 1.0 if reach > 9.0 and not _crowded else 0.45
					if target.is_empty():
						if drawn > 0.0:
							_press_ability(id, pressed)
					elif w.ready(s) and (drawn < want or not _on_target(0.6)) or drawn > 0.0 and drawn < want:
						_press_ability(id, pressed)
				"shotgun":
					primary_ready = int(s[WeaponDef.ROUNDS]) > 0 and float(s[WeaponDef.RELOAD]) <= 0.0
					if reach > 0.0 and reach < 12.0 and w.ready(s) and _on_target(1.2) and rng.randf() < 0.5:
						_press_ability(id, pressed)
				"beam":
					if reach > 0.0 and reach < w.reach - 1.0 and int(s[WeaponDef.ROUNDS]) > 0 \
							and float(s[WeaponDef.GAUGE]) < skill.heat and (reach > 9.0 or not primary_ready) and _on_target(0.8):
						_press_ability(id, pressed)
			continue
		if int(s[0]) < 1 or p.mana < def.mana_cost:
			continue
		var around := _burst_radius(def)
		if around > 0.0:
			if _worth_bursting(around, def.special):
				_press_ability(id, pressed)
			continue
		if target.is_empty():
			continue
		if def.zone > 0.0:
			_throw_grasp(id, def, pressed)
		elif def.hold:
			var keep: float = skill.mana_keep if def.mana_cost > 0.0 else 0.0
			if reach < def.reach and p.mana >= def.mana_cost + keep and _on_target(0.5):
				_press_ability(id, pressed)
		elif def.reach > 0.0:
			if reach < def.reach and _on_target(0.8):
				_press_ability(id, pressed)
		elif rng.randf() < 0.01:
			_press_ability(id, pressed)


## The radius of an ability that goes off round its caster (it names a radius and no range), 0 for any other.
func _burst_radius(def: AbilityDef) -> float:
	if def.zone > 0.0:
		return 0.0
	var radius := 0.0
	for fact: Dictionary in def.facts:
		if fact.name == "range":
			return 0.0
		if fact.name == "radius":
			radius = float(fact.value)
	return radius


## Whether enough stands within that radius: any one for an everyday ability, a crowd or the boss for an ultimate.
func _worth_bursting(radius: float, special: bool) -> bool:
	var n := 0
	for t: Dictionary in threats:
		if Vector2(t.at.x - p.position.x, t.at.z - p.position.z).length() < radius * 0.9:
			if t.boss:
				return true
			n += 1
	return n >= (5 if special else 1)


## The way out of a tight spot: the dash, or what moves this hero instead. A leap goes where one looks, so it first
## turns that way.
func _burst(pressed: Array) -> void:
	if p.ability_state.has("dash"):
		if _dash:
			_press_ability("dash", pressed)
		_dash = false
		return
	var leap := ""
	for id: String in p.ability_state:
		if (Content.abilities[id] as AbilityDef).movement:
			leap = id
	if leap == "" or int(p.ability_state[leap][0]) < 1 or p.mana < (Content.abilities[leap] as AbilityDef).mana_cost \
			or _move == Vector3.ZERO:
		_dash = false
		return
	if _dash:
		_dash = false
		_look_ahead = 0.5
	if _look_ahead > 0.0 and PlayerMotor.aim_dir(yaw, 0.0).dot(_move) > 0.7:
		_press_ability(leap, pressed)
		_look_ahead = 0.0


## The height a flying hero wants over the ground: up where nothing that only bites reaches, down for whatever lies
## on the ground. 0 for one that does not fly.
func _height() -> float:
	if not PlayerMotor.flies(p.stats) or world.flight.on():
		return 0.0
	var kind := str(goal.get("kind", ""))
	var dist := _flat(p.position, goal.get("pos", p.position))
	if kind in ["object", "pickup", "revive"] and dist < 9.0 or kind == "boss" and goal.key == "boss" and dist < 10.0 \
			or kind == "zone" and dist < float(world.evacuation.rules.radius):
		return 0.0
	var fight: bool = world.boss_fight.stage in ["arriving", "fight"] or not threats.is_empty() and threats[0].gap < 25.0
	return lerpf(HOVER.x, HOVER.y, level) if fight else 1.5


## The jump and crouch keys that hold a flying hero at that height, or take one off a wall it has to leave.
func _wings() -> int:
	if not PlayerMotor.flies(p.stats):
		# Up on a wall or a ceiling with what it came for below: crouch lets go. The ship's hatch counts no one up there.
		var up: float = p.position.y - float(goal.get("pos", p.position).y)
		return NetConst.BTN_CROUCH if SurfaceWalk.normal(p.motor) != Vector3.ZERO and up > ShipBay.HATCH_REACH else 0
	var want := _height()
	var here := p.position
	var floor_at := ShipBay.ORIGIN.y + ShipBay.floor_at(here) if world.flight.on() else world.level.height_at(here.x, here.z)
	var height := here.y - floor_at
	if height < want - 0.7:
		return NetConst.BTN_JUMP_HELD | (NetConst.BTN_JUMP if bool(p.motor["grounded"]) else 0)
	if height > want + 0.7 and not bool(p.motor["grounded"]):
		return NetConst.BTN_CROUCH
	return 0


## A zone on the ground where they stand thickest.
func _throw_grasp(id: String, def: AbilityDef, pressed: Array) -> void:
	if not _grasp.is_empty():
		if _grasp.id != id:
			return
		_grasp.wait -= 1
		var origin := p.eye(p.position, yaw)
		if PlayerMotor.aim_dir(yaw, pitch).angle_to(_grasp.at - origin) < 0.08 or _grasp.wait <= 0:
			_press_ability(id, pressed)
			_grasp = {}
			_grasp_wait = 1.0
		return
	if _grasp_wait > 0.0:
		return
	var best := Vector3.INF
	var most := 3
	for k in mini(threats.size(), 8):
		var t: Dictionary = threats[k]
		if not t.seen or t.dist > def.reach - 2.0:
			continue
		var n := 0
		for other: Dictionary in threats:
			if Vector2(other.at.x - t.at.x, other.at.z - t.at.z).length() < def.zone_at(p.level_of(id, "radius")):
				n += 1
		if t.boss or t.elite:
			n += 3
		if n > most:
			most = n
			best = t.at
	if best != Vector3.INF:
		best.y = world.level.height_at(best.x, best.z)
		_grasp = {"id": id, "at": best, "wait": 30}
	_grasp_wait = 0.5


# --- Hands -------------------------------------------------------------------

## The interact and reload keys.
func _hands() -> int:
	var buttons := 0
	# A drawn-out reload while nothing is near.
	if target.is_empty() or target.dist > 16.0:
		for id: String in p.ability_state:
			var w := (Content.abilities[id] as AbilityDef).weapon
			if w and w.kind == "shotgun" and int(p.ability_state[id][WeaponDef.ROUNDS]) < int(p.ability_state[id][WeaponDef.TOP]) \
					and float(p.ability_state[id][WeaponDef.RELOAD]) <= 0.0 and rng.randf() < 0.05:
				buttons |= NetConst.BTN_RELOAD
	var fallen := Revival.nearest(world, p)
	if fallen:
		buttons |= NetConst.BTN_INTERACT_HELD
		# Stands through the hits to get them up, unless it is about to fall itself.
		if not _in_danger or p.hp > p.stats.max_health * 0.3:
			_move = Vector3.ZERO
			_jump = false
			_dash = false
		return buttons
	if _interact_wait > 0.0:
		return buttons
	# The boss point, when that is what it came for.
	if goal.get("key", "") == "boss" and world.boss_fight.stage == "idle" \
			and p.position.distance_to(world.boss_fight.point()) < Dials.of("boss_activate_range") - 0.3:
		_interact_wait = 0.6
		return buttons | NetConst.BTN_INTERACT
	var pickup := world.pickups.nearest(p.position)
	var object := world.objects.nearest(p.position)
	if not pickup.is_empty() and (object.is_empty()
			or p.position.distance_squared_to(pickup.pos) <= p.position.distance_squared_to(object.pos)):
		_interact_wait = 0.35
		return buttons | NetConst.BTN_INTERACT
	if not object.is_empty() and goal.get("object", -1) == object.id:
		_interact_wait = 0.6
		return buttons | _use(object)
	# Into the ship's zone and the word to leave: once, a second press would ask to go home.
	var escape := world.evacuation
	if escape.stage == "open" and object.is_empty() and Evacuation.can_leave(escape.state(), p):
		_interact_wait = 1.0
		return buttons | NetConst.BTN_INTERACT
	return buttons


func _use(object: Dictionary) -> int:
	var def := MapObjects.def_of(object)
	if not def.choose.is_valid():
		return NetConst.BTN_INTERACT
	if not object.state.has("offers") and def.on_use.is_valid():
		return NetConst.BTN_INTERACT
	var row := {}
	if def.id == "exchanger":
		var spare := _spare()
		for r: Dictionary in def.choices.call(world, p, object):
			if r.get("key") == spare and r.get("enabled", false):
				row = r
	else:
		row = _best_row(object)
	if row.is_empty():
		_blacklist["object%d" % object.id] = world.run_time + 90.0
	else:
		world.objects.choose(p, object.id, row.key)
		if def.id == "exchanger":
			_blacklist["object%d" % object.id] = world.run_time + 60.0
	# It has no panel to close: the visit ends with the choice.
	world.objects.leave(p, object.id)
	return 0


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
