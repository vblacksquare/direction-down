class_name Director
extends RefCounted
## Spawns enemies: earns credits over time (faster as difficulty grows and with more players)
## and spends them on enemies and on items for those enemies. It picks the next enemy first and
## saves up for it, so expensive enemies come too instead of the cheapest one eating every credit.
##
## As difficulty grows some of them are elites (EliteDef), which cost more.
##
## When its income comes is the pace of the level: a calm at first, then waves (SpawnWaves).
## How much it earns, how hard enemies get and how many are elites are rules (Dials.RULES). Who lives on the planet of
## the level the planet and the mods say (Fauna); which factions it may buy, and how often, the alarms of the run say
## (Alarms).
##
## Hooks: "director.rate" (ctx.rate), "director.wave" (ctx.wave, ctx.credits), "director.spawn" (ctx.enemy, ctx.elite,
## ctx.position, ctx.items, ctx.hp_mult, ctx.cancel), "level.fauna" (ctx.weights, once a level).

## The most and the least the kill of one the waves sent pays, as a share of its plain gold (wave_pay). The most leaves
## room for what eight heroes share out in the first wave (2.9).
const PAY_MOST := 3.0
const PAY_LEAST := 0.25

var world: World
var alarms: Alarms
var waves: SpawnWaves
var credits := 0.0
var max_enemies := 300
## False: it buys nothing (the console's "director").
var enabled := true
## Test switch (--test-enemy-item=<id>): every enemy spawns with this item.
var forced_item := ""
## Benchmark switch (--bench-enemies=N): keep exactly N enemies alive, ignoring credits.
var bench_enemies := 0
## Test switch (--test-enemy=<id>,<id>): spawn only these enemy types.
var forced_enemies: Array[String] = []
## Test switch (--test-elite=<id>): every enemy bought is this elite.
var forced_elite := ""
## What the director is saving up for.
var _next: EnemyDef
var _next_elite: EliteDef
## Who lives on the level being played: enemy id -> weight, and the [planet, level] it was made for.
var _fauna: Dictionary = {}
var _fauna_of: Array = []
## The cards enemies may carry, held while one burst of spawns lasts: looking them up is every item times every
## achievement.
var _burst_pool: Array = []
var _in_burst := false


func _init(p_world: World) -> void:
	world = p_world
	alarms = Alarms.new(p_world)
	waves = SpawnWaves.new(p_world)
	max_enemies = int(Net.arg("max-enemies", "300"))
	forced_item = Net.arg("test-enemy-item", "")
	bench_enemies = int(Net.arg("bench-enemies", "0"))
	for id in Net.arg("test-enemy", "").split(",", false):
		if Content.enemies.has(id):
			forced_enemies.append(id)
		else:
			push_error("[director] unknown --test-enemy '%s'" % id)
	forced_elite = Net.arg("test-elite", "")
	if forced_elite != "" and not Content.elites.has(forced_elite):
		push_error("[director] unknown --test-elite '%s'" % forced_elite)
		forced_elite = ""
	if bench_enemies > 0:
		max_enemies = maxi(max_enemies, bench_enemies)


func step(dt: float) -> void:
	var n_players := world.alive_player_count()
	if n_players == 0 or not enabled or not GameModeDef.now().director:
		return
	alarms.step(dt)
	var rate := Dials.director_rate(world.difficulty)
	var ctx := {"world": world, "rate": rate * (1.0 + Dials.of("director_rate_per_player") * (n_players - 1))}
	ctx.rate = float(ctx.rate) * world.boss_fight.director_scale() * world.load_control.spawn_scale \
		* Dials.of("spawn_rate")
	Hooks.emit("director.rate", ctx)
	credits += waves.step(dt, float(ctx.rate))
	if bench_enemies > 0:
		credits = INF if world.enemies.hostile_count() < bench_enemies else 0.0
	_in_burst = true  # one search of the cards an enemy may carry serves the whole burst
	for attempt in (40 if bench_enemies > 0 else int(Dials.of("spawn_burst"))):
		if world.enemies.hostile_count() >= max_enemies:
			break
		# Picked anew also when the difficulty no longer allows it (a new run).
		if _next == null or _next.min_difficulty > world.difficulty or not alarms.allows(_next) \
				or (forced_enemies.is_empty() and weight(_next) <= 0.0) \
				or (_next_elite and forced_elite == "" and _next_elite.min_difficulty > world.difficulty):
			_next = _pick()
			_next_elite = _pick_elite()
		var def := _next
		var mod := _next_elite
		var price := 0.0 if def == null else def.cost * (mod.cost_mult if mod else 1.0)
		if def == null or price > credits:
			break
		var spawn_pos: Variant = world.pick_enemy_spawn_point()
		if spawn_pos == null:
			break
		credits -= price
		_next = null
		if bench_enemies > 0 and world.enemies.hostile_count() >= bench_enemies:
			break
		_send(def, mod, spawn_pos)
	_in_burst = false
	_burst_pool = []


## How big the crowd is that each hero is paid for, 1 for a lone one on normal in the first wave of a level: the size
## of the waves now and what more players bring, shared out between them.
func crowd() -> float:
	return _crowd_size() * _crowd_per_hero()


## The size of the waves now and the square root of the dial "spawn_rate" (not all of a bigger crowd falls).
func _crowd_size() -> float:
	return waves.growth() * sqrt(maxf(Dials.of("spawn_rate"), 0.0))


func _crowd_per_hero() -> float:
	var n := maxi(world.alive_player_count(), 1)
	return (1.0 + Dials.of("director_rate_per_player") * (n - 1)) / n


## The share of its experience the kill of one the waves sent brings: less the bigger the crowd, more the fewer bodies
## the difficulty sends next to a straight line (Dials.director_scarcity), both by the rule "kill_gold_crowd_power".
## The limits hold the part of the crowd alone.
func wave_pay() -> float:
	return _pay_for(crowd())


## The same for gold, except that a bigger crowd takes nothing from it: bigger waves or a higher "spawn_rate" pay the
## full price. Smaller ones and more players still pay more.
func wave_gold_pay() -> float:
	return _pay_for(minf(_crowd_size(), 1.0) * _crowd_per_hero())


func _pay_for(size: float) -> float:
	var power := Dials.of("kill_gold_crowd_power")
	return clampf(pow(maxf(size, 0.001), -power), PAY_LEAST, PAY_MOST) \
		* pow(Dials.director_scarcity(world.difficulty), power)


## Another level: nothing saved up, and it begins calm.
func level_cleared() -> void:
	credits = 0.0
	waves.reset()


## Buys one enemy at once, whatever it has saved: the credits go below zero and are earned back.
func buy(def: EnemyDef) -> void:
	if world.enemies.hostile_count() >= max_enemies:
		return
	var at: Variant = world.pick_enemy_spawn_point()
	if at != null:
		credits -= def.cost
		_send(def, null, at)


## Spawns an enemy at a place of the caller's choice, as if it were bought now but for free (camp guards). Returns its
## slot, -1 if the map is full or a hook refused it.
func put(id: String, at: Vector3) -> int:
	if world.enemies.hostile_count() >= max_enemies or not Content.enemies.has(id):
		return -1
	return _spawn(Content.enemies[id], null, at)


## Spawns one of those it could buy now, for free, at a place of the caller's choice (what a card calls); `elite`: with
## one of the present elites' powers, if there are any yet. Returns its slot, -1 if the map is full or nobody lives here.
func call_one(at: Vector3, elite: bool = false) -> int:
	var def := _pick()
	if def == null or world.enemies.hostile_count() >= max_enemies:
		return -1
	return _spawn(def, _any_elite() if elite else null, at)


## Spawns one the waves pay for: its kill pays by the crowd (wave_pay, wave_gold_pay).
## A boss or a mini-boss pays its gold in full, as does whoever comes by other means (bosses, camps, events).
func _send(def: EnemyDef, mod: EliteDef, at: Vector3) -> void:
	var slot := _spawn(def, mod, at)
	if slot >= 0 and world.enemies.defs[world.enemies.etype[slot]].boss.is_empty():
		world.enemies.paced[slot] = true


## Brings an enemy that has waited on the map up to the present difficulty: its health and its items.
func catch_up(i: int) -> void:
	var e := world.enemies
	var mult := Dials.enemy_health_growth(world.difficulty)
	if mult <= e.hp_mults[i]:
		return
	e.hp_mults[i] = mult
	e.add_items(i, _roll_items())


func _spawn(def: EnemyDef, mod: EliteDef, at: Vector3) -> int:
	var spawn := {
		"world": world, "enemy": def.id, "elite": mod.id if mod else "", "position": at, "items": _roll_items(),
		"hp_mult": Dials.enemy_health_growth(world.difficulty), "cancel": false,
	}
	Hooks.emit("director.spawn", spawn)
	if spawn.cancel:
		return -1
	return world.enemies.spawn(spawn.enemy, spawn.position, spawn.items, spawn.hp_mult, spawn.elite)


## The weight of an enemy on the level being played, 0 where it does not live (Fauna, hook "level.fauna").
func weight(def: EnemyDef) -> float:
	# One that fights for the players is never bought against them.
	if def.side == EnemySides.PLAYERS_NAME:
		return 0.0
	var planet := PlanetDef.current.id if PlanetDef.current else ""
	var key := [planet, int(world.stages.info.get("n", 0))]
	if key != _fauna_of:
		_fauna_of = key
		var ctx := {"world": world, "planet": planet, "stage": int(world.stages.info.get("stage", 0)),
			"weights": Fauna.of(planet)}
		Hooks.emit("level.fauna", ctx)
		_fauna = ctx.weights
	return float(_fauna.get(def.id, 0.0))


## A random enemy type allowed at the current difficulty, by weight.
func _pick() -> EnemyDef:
	if not forced_enemies.is_empty():
		return Content.enemies[forced_enemies[world.rng.randi() % forced_enemies.size()]]
	var total := 0.0
	var options: Array[EnemyDef] = []
	var weights := PackedFloat32Array()
	for def: EnemyDef in Content.enemies.values():
		var lives := weight(def)
		if def.min_difficulty <= world.difficulty and lives > 0.0 and def.bought() and alarms.allows(def):
			options.append(def)
			weights.append(lives * alarms.weight(def))
			total += weights[-1]
	if options.is_empty():
		return null
	var roll := world.rng.randf() * total
	for k in options.size():
		var def := options[k]
		roll -= weights[k]
		if roll <= 0.0:
			return def
	return options[-1]


## The modifier of the next enemy, null for an ordinary one: an elite now and then, more often as
## difficulty grows, by weight among those allowed. The director saves up for its price.
func _pick_elite() -> EliteDef:
	if forced_elite != "":
		return Content.elites[forced_elite]
	var chance := clampf((world.difficulty - 1.0) * Dials.of("elite_chance_per_difficulty"), 0.0,
		Dials.of("elite_chance_max"))
	if _elites_now().is_empty() or world.rng.randf() >= chance:
		return null
	return _any_elite()


## Those the present difficulty allows.
func _elites_now() -> Array[EliteDef]:
	return world.enemies.elite_defs.filter(func(def: EliteDef) -> bool:
		return def.min_difficulty <= world.difficulty and def.weight > 0.0)


## One of them by weight, null with none.
func _any_elite() -> EliteDef:
	var options := _elites_now()
	if options.is_empty():
		return null
	var total := 0.0
	for def in options:
		total += def.weight
	var roll := world.rng.randf() * total
	for def in options:
		roll -= def.weight
		if roll <= 0.0:
			return def
	return options[-1]


## Enemies get more items as difficulty grows, rare ones as seldom as their rarity weighs (RarityDef.weight).
func _roll_items() -> Dictionary:
	var out: Dictionary = {}
	if forced_item != "" and Content.items.has(forced_item):
		out[forced_item] = 1
	var rolls := int(world.difficulty * Dials.of("enemy_item_rolls_per_difficulty"))
	if rolls <= 0:
		return out
	var pool := _burst_pool
	if pool.is_empty():
		var shut := world.unlocks.shut("item")
		# An enemy is everybody's: its cards come from the packs of the whole group.
		var off := world.shared_packs_off()
		pool = Content.items.values().filter(func(d: ItemDef) -> bool:
			return d.enemy_allowed and d.pack != "" and RunOptions.has_pack(d.pack) and d.pack not in off \
				and not shut.has(d.id))
		if _in_burst:
			_burst_pool = pool
	if pool.is_empty():
		return out
	var chance := clampf((world.difficulty - 1.0) * Dials.of("enemy_item_chance_per_difficulty"), 0.0,
		Dials.of("enemy_item_chance_max"))
	for roll in rolls:
		if world.rng.randf() < chance:
			var def := _roll_item(pool)
			if def == null:
				break
			out[def.id] = int(out.get(def.id, 0)) + 1
	return out


## First the rarity, by weight among those in the pool, then a pack by its chance among those with such a card, then
## any card of it. Null if nothing weighs anything.
func _roll_item(pool: Array) -> ItemDef:
	var by_rarity: Dictionary = {}
	var total := 0.0
	for def: ItemDef in pool:
		var rarity: RarityDef = Content.rarities.get(def.rarity)
		if rarity == null or rarity.weight <= 0.0:
			continue
		if not by_rarity.has(def.rarity):
			by_rarity[def.rarity] = []
			total += rarity.weight
		by_rarity[def.rarity].append(def)
	var roll := world.rng.randf() * total
	var chosen: Array = []
	for id: String in by_rarity:
		chosen = by_rarity[id]
		roll -= (Content.rarities[id] as RarityDef).weight
		if roll <= 0.0:
			break
	if chosen.is_empty():
		return null
	var packs := Content.pack_weights()
	var of_pack := {}
	var pack_total := 0.0
	for def: ItemDef in chosen:
		if not of_pack.has(def.pack):
			of_pack[def.pack] = []
			pack_total += float(packs.get(def.pack, 0.0))
		of_pack[def.pack].append(def)
	var pack_roll := world.rng.randf() * pack_total
	var inside: Array = chosen
	for id: String in of_pack:
		inside = of_pack[id]
		pack_roll -= float(packs.get(id, 0.0))
		if pack_roll <= 0.0:
			break
	return inside[world.rng.randi() % inside.size()]
