class_name EnemySides
extends RefCounted
## Server: who each enemy fights for (EnemyDef.side, EnemyWorld.set_side), whom it goes for, and how an ally keeps by
## its owner. All of it rests until somebody takes a side, a player is hidden or taunting (World.set_targeting) or a
## mod listens to "enemy.target".
##
## With teams of players (Teams) an ally belongs to its owner's team and fights the other teams and their allies.
##
## A side: "" hostile, "players" with them, any other string a faction of its own, hostile to all the rest. A target
## is a body as one number (World.encode_ref): a peer id above 0, an enemy or an entity (Entities) below 0, 0 for
## nobody. Entities that can be hurt have a side too and are targets like enemies of it.

const HOSTILE := 0
const PLAYERS := 1
const PLAYERS_NAME := "players"
## A target is picked anew every this many steps (about 0.2 s), and at once when the one picked is gone.
const RETARGET := 6
## Enemies of another side further than this are not gone for, metres; a hostile one goes for players at any distance.
const FOE_REACH := 25.0
## An ally fights what is this near it, and no further than LEASH from its owner.
const ALLY_REACH := 18.0
const LEASH := 25.0
## Following: how near its owner it stands, how far it may fall behind before it is brought back, and for how long it
## may stay further than STRAY before the same.
const FOLLOW_NEAR := 4.0
const BRING_BACK := 40.0
const STRAY := 16.0
const STRAY_TIME := 6.0
## How far beside its owner a brought back ally appears.
const BRING_RING := 2.5
const PLAYER_RADIUS := 0.4
const PLAYER_HEIGHT := 1.7
const WEIGHT_MIN := 0.01
const WEIGHT_MAX := 100.0

var enemies: EnemyWorld
## Side number -> its name.
var names: Array[String] = ["", PLAYERS_NAME]
## Per enemy slot: its side, its owner (World.encode_ref, 0 none), the target picked and when to pick again, and the
## seconds an ally has been straying.
var side := PackedInt32Array()
var owner := PackedInt64Array()
var pick := PackedInt64Array()
var pick_at := PackedInt32Array()
var stray := PackedFloat32Array()
## Living enemies with a side of their own, and those of them with the players.
var sided := 0
var allies := 0
## Whether this step picks targets here rather than "the nearest player" (begin_step).
var active := false
## Where the target that target_of() gave stands.
var target_position := Vector3.ZERO
## The side and owner of the next enemy spawned, set around EnemyWorld.spawn so that "enemy.spawned" sees them.
var next_side := -1
var next_owner := 0
## Body (World.encode_ref) -> {source: {"hidden", "weight"}}, and what those add up to: [hidden, weight].
var _targeting: Dictionary = {}
var _combined: Dictionary = {}
## Peer -> position of the living players who are not hidden, this step.
var _players: Dictionary = {}
var _slots := PackedInt32Array()
var _dirty := false
var _step := 0


func _init(p_enemies: EnemyWorld) -> void:
	enemies = p_enemies


# --- Sides --------------------------------------------------------------------

## A new enemy in slot `i`: its definition's side, unless the spawner said otherwise.
func reset(i: int, def: EnemyDef) -> void:
	if i >= side.size():
		side.resize(i + 1)
		owner.resize(i + 1)
		pick.resize(i + 1)
		pick_at.resize(i + 1)
		stray.resize(i + 1)
	var id := next_side if next_side >= 0 else _intern(def.side if def.boss.is_empty() else "")
	owner[i] = next_owner
	next_side = -1
	next_owner = 0
	pick[i] = 0
	pick_at[i] = 0
	stray[i] = 0.0
	side[i] = HOSTILE
	if id != HOSTILE:
		_count(i, id)
		_tell(i)


## The enemy in slot `i` is gone. Its side and owner stay until the slot is taken again: what it fired or set alight
## still counts as theirs.
func forget(i: int) -> void:
	if not _targeting.is_empty():
		var code := code_of(i)
		_targeting.erase(code)
		_combined.erase(code)
	if side[i] != HOSTILE:
		sided -= 1
		allies -= int(side[i] == PLAYERS)
		_dirty = true


## False: no such enemy, a boss (which takes no side), or no room for one more ally (rule "ally_max").
func set_side(i: int, p_side: String, owner_ref: Dictionary = {}) -> bool:
	if i < 0 or i >= enemies.size or enemies.alive[i] == 0:
		return false
	if p_side != "" and not enemies.defs[enemies.etype[i]].boss.is_empty():
		return false
	var id := _intern(p_side)
	var held := 0 if owner_ref.is_empty() else enemies.world.encode_ref(owner_ref)
	if id == side[i] and owner[i] == held:
		return true
	if id == PLAYERS and side[i] != PLAYERS and not has_room():
		return false
	owner[i] = held
	stray[i] = 0.0
	if id != side[i]:
		_count(i, id)
		# It starts over: no attack half struck, no post to go back to, and nobody keeps it in mind.
		pick[i] = 0
		pick_at[i] = 0
		enemies.strike_wait[i] = -1.0
		enemies.posts.erase(i)
		var code := code_of(i)
		for j in pick.size():
			if pick[j] == code:
				pick[j] = 0
				pick_at[j] = 0
	_tell(i)
	return true


## A player who reconnects has a new peer id: what was theirs is theirs again.
func owner_returned(was: int, now: int) -> void:
	for i in owner.size():
		if owner[i] == was and i < enemies.size and enemies.alive[i] == 1 and side[i] != HOSTILE:
			owner[i] = now
			_tell(i)


func side_of(i: int) -> String:
	return names[side[i]] if i >= 0 and i < enemies.size and enemies.alive[i] == 1 else ""


## The body the enemy belongs to, {"kind": "none"} for none or one that is gone.
func owner_of(i: int) -> Dictionary:
	return enemies.world.decode_ref(owner[i] if i >= 0 and i < enemies.size else 0)


func is_ally(i: int) -> bool:
	return i >= 0 and i < side.size() and side[i] == PLAYERS and enemies.alive[i] == 1


## Whether a player's attacks pass over the enemy. peer: whose, by default whoever's ability is running.
func spared(i: int, peer: int = 0) -> bool:
	if side[i] != PLAYERS:
		return false
	var teams := enemies.world.teams
	if teams.active:
		var mine := teams.team_of(peer if peer != 0 else enemies.world.lag_comp.shooter)
		var own := team_id(i)
		if mine != "" and own != "":
			return mine == own
	return not enemies.world.friendly_fire


## Whether any ally may be passed over at all.
func sparing() -> bool:
	return allies > 0 and (not enemies.world.friendly_fire or enemies.world.teams.active)


## The team an ally belongs to: its owner's, "" for none, no ally or no teams.
func team_id(i: int) -> String:
	var teams := enemies.world.teams
	if not teams.active or i < 0 or i >= side.size() or side[i] != PLAYERS:
		return ""
	var held: int = owner[i]
	if held > 0:
		return teams.team_of(held)
	if held <= -Entities.REF_BASE:
		return enemies.world.entities.team_id(Entities.id_of(held))
	var j := slot_of(held) if held < 0 else -1
	return team_id(j) if j >= 0 and j != i else ""


func has_room() -> bool:
	return allies < int(Dials.of("ally_max"))


## One made by the enemy in `parent` (a summon) is on its side and belongs to its owner.
func inherit(i: int, parent: int) -> void:
	if parent >= 0 and parent < side.size() and side[parent] != HOSTILE:
		set_side(i, names[side[parent]], enemies.world.decode_ref(owner[parent]))


## A new enemy that fights for the players (World.spawn_ally): its slot, or -1 with no room left (rule "ally_max"),
## no such enemy, or a boss. Its health grows with the difficulty as a director's enemy's does.
func spawn_ally(def_id: String, at: Vector3, owner_ref: Dictionary, options: Dictionary) -> int:
	var def: EnemyDef = Content.enemies.get(def_id)
	if def == null or not def.boss.is_empty() or not has_room():
		return -1
	var world := enemies.world
	var health := 1.0 + (world.difficulty - 1.0) * Dials.of("enemy_health_per_difficulty")
	next_side = PLAYERS
	next_owner = 0 if owner_ref.is_empty() else world.encode_ref(owner_ref)
	var i := enemies.spawn(def_id, at, options.get("items", {}), float(options.get("health_mult", health)),
		str(options.get("elite", "")))
	next_side = -1
	next_owner = 0
	return i


## An ally fell (World.on_killed). It pays no gold and counts as no kill.
func ally_died(attacker: Dictionary, i: int) -> void:
	var world := enemies.world
	var def := enemies.defs[enemies.etype[i]]
	var at := enemies.center_of(i)
	Hooks.emit("ally.died", {"world": world, "attacker": attacker, "enemy": i, "def_id": def.id, "position": at,
		"owner": owner_of(i)})
	enemies.kill(i)
	world.push_event(["kill", at, def.id, 0, i, enemies.gen[i]])


## The slots of the living enemies with a side of their own.
func slots() -> PackedInt32Array:
	if _dirty:
		_dirty = false
		_slots.clear()
		for i in enemies.size:
			if enemies.alive[i] == 1 and side[i] != HOSTILE:
				_slots.append(i)
	return _slots


## The number of a side by its name.
func team_named(p_side: String) -> int:
	return _intern(p_side)


func _intern(p_side: String) -> int:
	var id := names.find(p_side)
	if id < 0:
		id = names.size()
		names.append(p_side)
	return id


## Moves slot `i` to side `id` and keeps the counts.
func _count(i: int, id: int) -> void:
	sided += int(id != HOSTILE) - int(side[i] != HOSTILE)
	allies += int(id == PLAYERS) - int(side[i] == PLAYERS)
	side[i] = id
	_dirty = true


# --- Clients ------------------------------------------------------------------

## [slot, generation, 0 hostile, 1 with the players, 2 a faction, owner's peer id or 0, players' attacks pass over it]
func _record(i: int) -> Array:
	# Who of a team passes over it each client works out itself (EnemyView.spared).
	return [i, int(enemies.gen[i]), mini(side[i], 2), maxi(owner[i], 0),
		side[i] == PLAYERS and not enemies.world.friendly_fire]


func _tell(i: int) -> void:
	var world := enemies.world
	for rp: int in world.ready_peers:
		if world._reachable(rp):
			world._s_sides.rpc_id(rp, [_record(i)])


## A player who joins gets every side there is.
func send_to(peer: int) -> void:
	if sided == 0:
		return
	var records: Array = []
	for i in slots():
		records.append(_record(i))
	enemies.world._s_sides.rpc_id(peer, records)


# --- Damage -------------------------------------------------------------------

## Whether damage (or a harmful effect) of one body does not reach another because of an ally: players spare allies
## (unless friendly fire is on), allies never hurt players or each other.
func blocks(attacker: Dictionary, target: Dictionary) -> bool:
	if attacker == target:
		return false
	# With an entity on either end it is plainly the sides: one's own are spared, but by a player with friendly fire.
	if attacker.get("kind") == "entity" or target.get("kind") == "entity":
		return attacker.get("kind", "none") != "none" and team_of(attacker) == team_of(target) \
			and not (attacker.kind == "player" and enemies.world.friendly_fire)
	var from_ally: bool = attacker.get("kind") == "enemy" and attacker.id < side.size() and side[attacker.id] == PLAYERS
	if target.kind == "player":
		return from_ally
	if target.id >= side.size() or side[target.id] != PLAYERS:
		return false
	return from_ally or (attacker.get("kind") == "player" and not enemies.world.friendly_fire)


func fights_for_players(body: Dictionary) -> bool:
	if body.get("kind") == "entity":
		return team_of(body) == PLAYERS
	return body.get("kind") == "enemy" and body.id < side.size() and side[body.id] == PLAYERS


## Whether two enemies are of different sides, or allies of different teams.
func opposed(a: int, b: int) -> bool:
	if a >= side.size() or b >= side.size():
		return false
	if side[a] != side[b]:
		return true
	return side[a] == PLAYERS and enemies.world.teams.active and Teams.apart(team_id(a), team_id(b))


## Whether an ally of `team` goes for a player: one of another team.
func _foreign(team: String, peer: int) -> bool:
	return team != "" and Teams.apart(team, enemies.world.teams.team_of(peer))


## Who a kill by `attacker` counts for: the player an ally or an entity belongs to, else the attacker itself.
func credit(attacker: Dictionary) -> Dictionary:
	if not fights_for_players(attacker):
		return attacker
	var held: int = owner[attacker.id] if attacker.kind == "enemy" else int(enemies.world.entities.info(attacker.id).owner)
	return {"kind": "player", "id": held} if held > 0 and enemies.world.players.has(held) else attacker


## Whether a kill is one of enemies fighting among themselves, which pays nobody.
func infight(attacker: Dictionary, target: int) -> bool:
	if attacker.get("kind") == "entity":
		return team_of(attacker) != PLAYERS
	return attacker.get("kind") == "enemy" and attacker.id < side.size() and side[attacker.id] != PLAYERS \
		and opposed(attacker.id, target)


# --- Bodies as numbers ----------------------------------------------------------

## The body of the enemy in slot `i`, as World.encode_ref.
func code_of(i: int) -> int:
	return enemies.world.encode_ref({"kind": "enemy", "id": i})


## The slot of an enemy's code, -1 once it is gone.
func slot_of(code: int) -> int:
	if code >= 0 or code <= -Entities.REF_BASE:
		return -1
	var v := -code - 1
	var i := v % 65536
	return i if i < enemies.size and enemies.alive[i] == 1 and enemies.gen[i] == v / 65536 else -1


func body(code: int) -> Dictionary:
	if code > 0:
		return {"kind": "player", "id": code}
	if code <= -Entities.REF_BASE:
		var entity := Entities.id_of(code)
		return Entities.ref(entity) if enemies.world.entities.alive(entity) else {"kind": "none", "id": 0}
	var i := slot_of(code)
	return {"kind": "enemy", "id": i} if i >= 0 else {"kind": "none", "id": 0}


## How many times as tall as a player the body is, how thick it is, and how much thicker than a player: what an
## attack aimed at a player needs to know of another body.
func size_of(code: int) -> float:
	if code >= 0:
		return enemies.world.size_of_player(code)
	if code <= -Entities.REF_BASE:
		var entity := enemies.world.entities.info(Entities.id_of(code))
		return 1.0 if entity.is_empty() else Entities.def_of(entity).height / PLAYER_HEIGHT
	var i := slot_of(code)
	return enemies.height_of(i) / PLAYER_HEIGHT if i >= 0 else 1.0


func width_of(code: int) -> float:
	if code >= 0:
		return PLAYER_RADIUS * enemies.world.size_of_player(code)
	if code <= -Entities.REF_BASE:
		var entity := enemies.world.entities.info(Entities.id_of(code))
		return PLAYER_RADIUS if entity.is_empty() else Entities.def_of(entity).radius
	var i := slot_of(code)
	return enemies.radius_of(i) if i >= 0 else PLAYER_RADIUS


func extra_reach(code: int) -> float:
	return 0.0 if code >= 0 else maxf(width_of(code) - PLAYER_RADIUS, 0.0)


# --- Targeting ----------------------------------------------------------------

## {"hidden": bool, "weight": float} of one source for one body; an empty `data` takes the source's back.
func set_targeting(target: Dictionary, data: Dictionary, source: String) -> bool:
	if not enemies.world.ref_alive(target):
		return false
	var code := enemies.world.encode_ref(target)
	var own: Dictionary = _targeting.get(code, {})
	if data.is_empty():
		own.erase(source)
	else:
		own[source] = {"hidden": bool(data.get("hidden", false)),
			"weight": clampf(float(data.get("weight", 1.0)), WEIGHT_MIN, WEIGHT_MAX)}
	if own.is_empty():
		_targeting.erase(code)
		_combined.erase(code)
	else:
		_targeting[code] = own
		var hidden := false
		var weight := 1.0
		for s: Dictionary in own.values():
			hidden = hidden or s.hidden
			weight *= float(s.weight)
		_combined[code] = [hidden, clampf(weight, WEIGHT_MIN, WEIGHT_MAX)]
	# Everybody looks again.
	pick_at.fill(0)
	return true


## A player left the match.
func forget_peer(peer: int) -> void:
	forget_code(peer)


## A body that is gone for good.
func forget_code(code: int) -> void:
	_targeting.erase(code)
	_combined.erase(code)


## For a new run.
func clear_targeting() -> void:
	_targeting.clear()
	_combined.clear()


func is_hidden(code: int) -> bool:
	return _combined.has(code) and _combined[code][0]


func _weight(code: int) -> float:
	return _combined[code][1] if _combined.has(code) else 1.0


## Once a step, before the enemies move. True: they ask target_of() instead of taking the nearest player.
func begin_step(targets: Array, dt: float) -> bool:
	_step += 1
	active = sided > 0 or not _targeting.is_empty() or enemies.world.entities.targetable > 0 \
		or Hooks.has_handlers("enemy.target")
	if not active:
		return false
	_players.clear()
	for t: Array in targets:
		if not is_hidden(t[0]):
			_players[t[0]] = t[1]
	if allies > 0 and not targets.is_empty():
		_bring_back(dt)
	return true


## Whom enemy `i` goes for this step (its code, 0 for nobody); target_position says where that is.
func target_of(i: int) -> int:
	var code: int = pick[i]
	if _step >= pick_at[i] or (code != 0 and not _valid(code)):
		# Spread over the steps, so that a crowd does not all look at once.
		pick_at[i] = _step + RETARGET if pick_at[i] > 0 else _step + 1 + i % RETARGET
		code = _choose(i)
		pick[i] = code
	if code != 0:
		target_position = _position(code)
	return code


func _valid(code: int) -> bool:
	if code > 0:
		var p: Player = enemies.world.players.get(code)
		return p != null and p.alive and not is_hidden(code)
	if code <= -Entities.REF_BASE:
		var entity := enemies.world.entities.info(Entities.id_of(code))
		return not entity.is_empty() and entity.health > 0.0 and not is_hidden(code)
	return slot_of(code) >= 0 and not is_hidden(code)


func _position(code: int) -> Vector3:
	if code > 0:
		return (enemies.world.players[code] as Player).position
	if code <= -Entities.REF_BASE:
		return enemies.world.entities.info(Entities.id_of(code)).position
	return enemies.pos[slot_of(code)]


func _choose(i: int) -> int:
	var here := enemies.pos[i]
	var mine := side[i]
	var best := 0
	var best_score := INF
	var team := team_id(i)
	if mine != PLAYERS or team != "":
		for peer: int in _players:
			if mine == PLAYERS and (not _foreign(team, peer) or here.distance_to(_players[peer]) > ALLY_REACH):
				continue
			var score := here.distance_to(_players[peer]) / _weight(peer)
			if score < best_score:
				best = peer
				best_score = score
	# A boss keeps to the players: its fight is made for them.
	var boss := not enemies.defs[enemies.etype[i]].boss.is_empty()
	var reach := ALLY_REACH if mine == PLAYERS else FOE_REACH
	var lead := _lead(i) if mine == PLAYERS and not boss else []
	if (sided > 0 or not _targeting.is_empty()) and not boss:
		var among: Variant = slots() if mine == HOSTILE else range(enemies.size)
		for j: int in among:
			if enemies.alive[j] == 0 or (side[j] == mine and (team == "" or not opposed(i, j))):
				continue
			# An ally starts no fight with a camp that sleeps.
			if mine == PLAYERS and enemies.posts.has(j):
				continue
			var at := enemies.pos[j]
			var score := here.distance_to(at)
			if score > reach * WEIGHT_MAX or (not lead.is_empty() and (lead[1] as Vector3).distance_to(at) > LEASH):
				continue
			if not _combined.is_empty():
				var code := code_of(j)
				if is_hidden(code):
					continue
				score /= _weight(code)
			if score <= reach and score < best_score:
				best = code_of(j)
				best_score = score
	if enemies.world.entities.targetable > 0 and not boss:
		for e: Dictionary in enemies.world.entities.foes(mine, team):
			var at: Vector3 = e.position
			var code := Entities.code_of(e.id)
			if is_hidden(code) or (not lead.is_empty() and (lead[1] as Vector3).distance_to(at) > LEASH):
				continue
			var score := here.distance_to(at) / _weight(code)
			if score <= reach and score < best_score:
				best = code
				best_score = score
	if Hooks.has_handlers("enemy.target"):
		var world := enemies.world
		var ctx := {"world": world, "enemy": i, "target": world.decode_ref(best)}
		Hooks.emit("enemy.target", ctx)
		var chosen: Dictionary = ctx.target
		best = world.encode_ref(chosen) if world.ref_alive(chosen) else 0
	return best


# --- Attacks ------------------------------------------------------------------

## The enemies of another side than `mine` (or of another team's than `team`) that an attack of that side looks at.
func _others(mine: int, team: String = "") -> Array:
	var out: Array = []
	if sided == 0:
		return out
	var among: Variant = slots() if mine == HOSTILE else range(enemies.size)
	for j: int in among:
		if enemies.alive[j] == 1 and (side[j] != mine or (team != "" and Teams.apart(team, team_id(j)))):
			out.append(j)
	return out


## Whom the attacks of enemy `slot` (-1: nobody's) may be aimed at, the one it goes for first: [[code, feet], ...].
## `players`: the living ones, as World.alive_player_targets().
func aimed(slot: int, players: Array) -> Array:
	if not active:
		return players
	var mine := side[slot] if slot >= 0 else HOSTILE
	var out: Array = []
	var from := enemies.pos[slot] if slot >= 0 else Vector3.ZERO
	var team := team_id(slot)
	if mine != PLAYERS or team != "":
		for t: Array in players:
			if not is_hidden(t[0]) and (mine != PLAYERS or _foreign(team, t[0])):
				out.append(t)
	if slot >= 0:
		for j: int in _others(mine, team):
			if from.distance_to(enemies.pos[j]) <= FOE_REACH and not is_hidden(code_of(j)):
				out.append([code_of(j), enemies.pos[j]])
		for e: Dictionary in enemies.world.entities.foes(mine, team):
			if from.distance_to(e.position) <= FOE_REACH and not is_hidden(Entities.code_of(e.id)):
				out.append([Entities.code_of(e.id), e.position])
	if slot < 0 or out.size() < 2:
		return out
	var held: int = pick[slot]
	var score := func(t: Array) -> float:
		return -1.0 if t[0] == held else from.distance_to(t[1]) / _weight(t[0])
	var best := 0
	for k in range(1, out.size()):
		if score.call(out[k]) < score.call(out[best]):
			best = k
	var first: Array = out[best]
	out.remove_at(best)
	out.push_front(first)
	return out


## Whom the attacks of enemy `slot` (-1: nobody's) hurt: [[code, feet], ...], hidden players too.
func victims(slot: int, players: Array) -> Array:
	if sided == 0 and enemies.world.entities.targetable == 0:
		return players
	var mine := side[slot] if slot >= 0 else HOSTILE
	var team := team_id(slot)
	var out: Array = players.duplicate() if mine != PLAYERS else [] if team == "" \
		else players.filter(func(t: Array) -> bool: return _foreign(team, t[0]))
	for j: int in _others(mine, team):
		out.append([code_of(j), enemies.pos[j]])
	for e: Dictionary in enemies.world.entities.foes(mine, team):
		out.append([Entities.code_of(e.id), e.position])
	return out


## The side a shot of `shooter` is fired for.
func team_of(shooter: Dictionary) -> int:
	match shooter.get("kind", ""):
		"player":
			return PLAYERS
		"enemy":
			return side[shooter.id] if shooter.id < side.size() else HOSTILE
		"entity":
			return int(enemies.world.entities.info(shooter.id).get("team", HOSTILE))
	return HOSTILE


## Enemies of another side than `team` within `radius` of a point, as bodies.
func around(team: int, at: Vector3, radius: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for j in enemies.nearest(at, radius, 64, [], true):
		if side[j] != team:
			out.append({"kind": "enemy", "id": j})
	return out


## The first enemy of another side than `mine` along a ray, closer than `max_range`, past the one in `except`:
## {"slot", "distance"}, or empty. team: the team of players the ray is of, whose foes the allies of others are.
func on_ray(mine: int, except: int, origin: Vector3, dir: Vector3, max_range: float, team: String = "") -> Dictionary:
	var best := {}
	var far := max_range
	# With nobody sided every enemy is hostile, and so a foe of any other side.
	var among: Variant = _others(mine, team) if sided > 0 or mine == HOSTILE else range(enemies.size)
	for j: int in among:
		if enemies.alive[j] == 0:
			continue
		var to := enemies.center_of(j) - origin
		var t := to.dot(dir)
		var r := enemies.radius_of(j) * 1.2
		if j != except and t >= 0.0 and t < far and to.length_squared() - t * t <= r * r:
			best = {"slot": j, "distance": t}
			far = t
	return best


# --- Following ------------------------------------------------------------------

## [peer (0: an enemy's), position] of whom ally `i` keeps by: its owner, the nearest living player while that one is
## down or gone, nobody without an owner.
func _lead(i: int) -> Array:
	var held: int = owner[i]
	if held <= -Entities.REF_BASE:
		var entity := enemies.world.entities.info(Entities.id_of(held))
		return [] if entity.is_empty() else [0, entity.position]
	if held < 0:
		var j := slot_of(held)
		return [] if j < 0 else [0, enemies.pos[j]]
	if held == 0:
		return []
	var world := enemies.world
	var p: Player = world.players.get(held)
	if p and p.alive:
		return [held, p.position]
	var best: Array = []
	var team := team_id(i)
	for other: Player in world.players.values():
		if other.alive and not _foreign(team, other.peer_id) and (best.is_empty()
				or enemies.pos[i].distance_squared_to(other.position) < enemies.pos[i].distance_squared_to(best[1])):
			best = [other.peer_id, other.position]
	return best


## Where ally `i` of `def`, at `p` with nothing to fight, walks: a direction, zero to stand.
func follow(i: int, def: EnemyDef, p: Vector3) -> Vector3:
	var lead := _lead(i)
	if lead.is_empty():
		return Vector3.ZERO
	var to: Vector3 = (lead[1] as Vector3) - p
	to.y = 0.0
	if to.length() <= FOLLOW_NEAR:
		return Vector3.ZERO
	var peer: int = lead[0]
	if peer > 0 and def.fly_height <= 0.0 and enemies._look(i, def, p, lead[1], peer):
		var way := enemies.nav.direction(enemies.etype[i], p, peer)
		if way != Vector3.ZERO:
			return way
	return to.normalized()


## Allies left far behind, or stuck on the way, appear beside their owner.
func _bring_back(dt: float) -> void:
	for i: int in slots():
		if side[i] != PLAYERS or owner[i] == 0 or enemies.tossed[i] != 0 or enemies.hold_time[i] > 0.0:
			continue
		var lead := _lead(i)
		if lead.is_empty():
			continue
		var at: Vector3 = lead[1]
		var away := enemies.pos[i].distance_to(at)
		stray[i] = stray[i] + dt if away > STRAY and pick[i] == 0 else 0.0
		if away > BRING_BACK or stray[i] > STRAY_TIME:
			_bring(i, at)


func _bring(i: int, at: Vector3) -> void:
	var level := enemies.world.level
	var spot := at + Vector3(BRING_RING, 0.0, 0.0).rotated(Vector3.UP, i * 2.4)
	spot.y = level.height_at(spot.x, spot.z)
	# Not beside it into a wall, water or off a ledge: then right where the owner is.
	if absf(spot.y - at.y) > EnemyWorld.MELEE_REACH_Y or level.is_water(spot.x, spot.z) \
			or level.distance_outside(spot) > 0.0:
		spot = at
	spot.y += enemies.defs[enemies.etype[i]].fly_height
	enemies.pos[i] = spot
	enemies.vel[i] = Vector3.ZERO
	enemies.carrier[i] = -1
	enemies.strike_wait[i] = -1.0
	stray[i] = 0.0
