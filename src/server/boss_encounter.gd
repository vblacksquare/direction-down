class_name BossEncounter
extends RefCounted
## Server: one boss fight of BossFight: who fights, at which stage and phase, where it arrived and what was asked of it.
## BossFight keeps the list; what follows a fight's end is its business.

## Seconds between health updates to the clients.
const HEALTH_EVERY := 0.2
## A called fight whose boss loses no health is told again this often: the updates may be lost.
const HEALTH_AGAIN := 2.0

var world: World
## 0: the main fight, the boss point's; then 1, 2, ... for those called (BossFight.call_boss) or met (a mini-boss).
var id := 0
## "idle", "arriving", "fight" or "dead".
var stage := "idle"
var def_id := ""
## The boss's slot while stage is "fight".
var slot := -1
var gen := 0
## 1 = the first phase.
var phase := 0
## The enemy attacks of the current phase ("attacks"), null for what its items give.
var attacks: Variant = null
## Where it arrives; the sea its phases call is counted from the ground here.
var position := Vector3.ZERO
## Fights of one group share a bar, and their finale runs when the last of them has fallen.
var group := ""
## What its death leads to; null: what its definition says.
var finale: Variant = null
## null: the definition's name, the definition's music track, and the usual warnings.
var name_key := ""
var music: Variant = null
var warning: Variant = null
var health_mult := 1.0
## true: health grows with the players of the run; false: as for one player; a number: as for that many.
var count_players: Variant = true
## A mini-boss (EnemyDef.boss "mini"): no ceremony.
var mini := false
## Its health at the most, kept once it is dead: a group's bar still counts it.
var max_hp := 1.0

var _immune := 0.0
var _wait := 0.0
var _health_wait := 0.0
var _again_wait := 0.0
var _told_hp := -1.0
## The telegraph of its arrival, -1 for none.
var _arrival := -1


func _init(p_world: World, p_id: int = 0) -> void:
	world = p_world
	id = p_id


func running() -> bool:
	return stage == "arriving" or stage == "fight"


## Whether a slot holds this fight's boss, alive or just killed.
func holds(p_slot: int) -> bool:
	return stage == "fight" and p_slot == slot and world.enemies.gen[p_slot] == gen


## Whether the boss was taken off the map without being killed (a mod, a test, a new level).
func gone() -> bool:
	return stage == "fight" and (world.enemies.alive[slot] == 0 or world.enemies.gen[slot] != gen)


func data() -> Dictionary:
	var def: EnemyDef = Content.enemies.get(def_id)
	return def.boss if def else {}


## Back to nothing called: the fields of a new fight.
func clear() -> void:
	stage = "idle"
	def_id = ""
	slot = -1
	phase = 0
	attacks = null
	group = ""
	max_hp = 1.0
	_immune = 0.0
	_arrival = -1


## The boss is on its way: the blow it arrives with is telegraphed, and it is there after that windup.
func arrive(p_def_id: String, at: Vector3) -> void:
	def_id = p_def_id
	position = at
	stage = "arriving"
	var def: EnemyDef = Content.enemies[def_id]
	mini = def.is_mini()
	var arrival: EnemyAttackDef = Content.enemy_attacks.get(str(data().get("arrival", "")))
	_wait = arrival.windup if arrival else 0.0
	_arrival = -1
	if arrival and world.enemy_attacks.cast(arrival, -1, at, def.size_scale()):
		_arrival = world.enemy_attacks.casts[-1].telegraph.id
	call_tide(data().get("arrival_tide", {}))


func arrival_telegraph() -> int:
	return _arrival


## A boss already on the map (a mini-boss the director or a camp has put there) begins its fight.
func take(p_slot: int) -> void:
	slot = p_slot
	gen = world.enemies.gen[slot]
	def_id = world.enemies.defs[world.enemies.etype[slot]].id
	position = world.enemies.pos[slot]
	mini = (Content.enemies[def_id] as EnemyDef).is_mini()
	_begin_fight()


func step(dt: float) -> void:
	if stage == "arriving":
		_wait -= dt
		if _wait <= 0.0:
			_spawn()
	if stage != "fight" or gone():
		return
	var e := world.enemies
	var phases: Array = data().get("phases", [])
	if _immune > 0.0:
		_immune -= dt
		if _immune <= 0.0:
			Hooks.emit("boss.phase_started", {"world": world, "enemy": slot, "def_id": def_id, "phase": phase,
				"fight": id})
			send(world.ready_peers.keys())
	while stage == "fight" and phase < phases.size() \
			and e.hp[slot] <= e.max_hp[slot] * float(phases[phase].get("below", 1.0)):
		_enter_phase()
	_health_wait -= dt
	_again_wait -= dt
	if _health_wait <= 0.0 and stage == "fight":
		_health_wait = HEALTH_EVERY
		if id == 0 or e.hp[slot] != _told_hp or _again_wait <= 0.0:
			_told_hp = e.hp[slot]
			_again_wait = HEALTH_AGAIN
			world.push_event(["bosshp", e.hp[slot], e.max_hp[slot], id])


## Whether the boss is between two phases (a phase's "immune"), which nothing hurts.
func immune() -> bool:
	return _immune > 0.0


## How much health the boss may still lose: it stops at the edge of a phase with "gate".
func room() -> float:
	var phases: Array = data().get("phases", [])
	if phase >= phases.size() or not bool((phases[phase] as Dictionary).get("gate", false)):
		return INF
	var e := world.enemies
	# A hair past the edge, so that the phase does begin.
	return maxf(e.hp[slot] - e.max_hp[slot] * float(phases[phase].get("below", 1.0)) * 0.9999, 0.0)


## Its death: nothing more to do than to remember what a bar still shows of it.
func fell() -> void:
	max_hp = world.enemies.max_hp[slot]
	stage = "dead"
	_immune = 0.0


## What clients know of the fight.
func state() -> Dictionary:
	var def: EnemyDef = Content.enemies.get(def_id)
	var out := {"id": id, "stage": stage, "def_id": def_id, "slot": slot, "phase": phase,
		"phases": (data().get("phases", []) as Array).size(), "hp": 0.0, "max_hp": max_hp, "position": position,
		"group": group, "mini": mini, "name_key": name_key if name_key != "" else (def.name_key if def else ""),
		"music": str(music) if music != null else ("" if mini else str(data().get("music", Music.BOSS))),
		"warning": warning if warning != null else not mini}
	if stage == "fight":
		out.hp = world.enemies.hp[slot]
		out.max_hp = world.enemies.max_hp[slot]
	return out


func send(peers: Array) -> void:
	for rp: int in peers:
		if world._reachable(rp):
			world._s_boss.rpc_id(rp, state())


## Where a "tide" of a boss sends the sea: {"above": metres over the ground at `base`}, {"height": as the planet's tide
## counts it} or {"low": true}, the planet's own low water. NAN for none or no tide here.
static func tide_height(p_world: World, spec: Dictionary, base: Vector3) -> float:
	if spec.is_empty() or p_world.level.tide == null:
		return NAN
	if spec.has("above"):
		return base.y + float(spec.above)
	if spec.has("height"):
		return float(spec.height)
	return float(p_world.level.tide.clock.rules.low) if spec.get("low", false) else NAN


func call_tide(spec: Dictionary) -> void:
	var height := tide_height(world, spec, position)
	if not is_nan(height):
		world.call_tide(height, float(spec.get("seconds", 6.0)))


## How many players the boss's health is made for.
func _players() -> int:
	if count_players is bool:
		return maxi(world.run_player_count(), 1) if count_players else 1
	return maxi(int(count_players), 1)


func _spawn() -> void:
	var from := data()
	var players := _players()
	var harder := pow(maxf(world.difficulty - 1.0, 0.0), float(from.get("health_difficulty_power", 1.0)))
	var mult := (1.0 + float(from.get("health_per_difficulty", 0.0)) * harder) \
		* (1.0 + float(from.get("health_per_player", 0.0)) * (players - 1)) * health_mult
	# The boss point's boss comes where the point is now: the call may have come while the last level still stood.
	if id == 0:
		position = world.boss_fight.arrival_point(def_id)
	world.boss_fight.spawning = true
	var at := world.enemies.spawn(def_id, position, {}, mult)
	world.boss_fight.spawning = false
	if at < 0:
		stage = "idle"
		return
	slot = at
	gen = world.enemies.gen[slot]
	print("[server] boss %s arrived: %.0f health for %d players" % [def_id, world.enemies.max_hp[slot], players])
	_begin_fight()


func _begin_fight() -> void:
	stage = "fight"
	phase = 0
	max_hp = world.enemies.max_hp[slot]
	_health_wait = 0.0
	_told_hp = -1.0
	world.boss_fight.holds_slot(self)
	Hooks.emit("boss.spawned", {"world": world, "enemy": slot, "def_id": def_id, "fight": id})
	if stage != "fight" or gone():
		return
	if not (data().get("phases", []) as Array).is_empty():
		_enter_phase()
	else:
		send(world.ready_peers.keys())


func _enter_phase() -> void:
	var from: Dictionary = (data().phases as Array)[phase]
	phase += 1
	var ctx := {"world": world, "enemy": slot, "def_id": def_id, "phase": phase, "fight": id,
		"items": (from.get("items", {}) as Dictionary).duplicate(), "tide": (from.get("tide", {}) as Dictionary).duplicate(),
		"immune": float(from.get("immune", 0.0)), "attacks": from.get("attacks")}
	Hooks.emit("boss.phase", ctx)
	if stage != "fight" or gone():
		return
	if ctx.attacks != null:
		attacks = (ctx.attacks as Array).duplicate()
	_immune = float(ctx.immune)
	world.enemies.add_items(slot, ctx.items)
	world.enemy_attacks.watch(slot)
	call_tide(ctx.tide)
	print("[server] boss phase %d at %.0fs" % [phase, world.run_time])
	send(world.ready_peers.keys())
