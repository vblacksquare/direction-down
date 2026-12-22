class_name Director
extends RefCounted
## Spawns enemies: earns credits over time (faster as difficulty grows and with more players)
## and spends them on enemies and on items for those enemies. It picks the next enemy first and
## saves up for it, so expensive enemies come too instead of the cheapest one eating every credit.
##
## Hooks: "director.rate" (ctx.rate), "director.spawn" (ctx.enemy, ctx.position, ctx.items, ctx.hp_mult, ctx.cancel).

var world: World
var credits := 0.0
var max_enemies := 300
## Test switch (--test-enemy-item=<id>): every enemy spawns with this item.
var forced_item := ""
## Benchmark switch (--bench-enemies=N): keep exactly N enemies alive, ignoring credits.
var bench_enemies := 0
## Test switch (--test-enemy=<id>,<id>): spawn only these enemy types.
var forced_enemies: Array[String] = []
## What the director is saving up for.
var _next: EnemyDef


func _init(p_world: World) -> void:
	world = p_world
	max_enemies = int(Net.arg("max-enemies", "300"))
	forced_item = Net.arg("test-enemy-item", "")
	bench_enemies = int(Net.arg("bench-enemies", "0"))
	for id in Net.arg("test-enemy", "").split(",", false):
		if Content.enemies.has(id):
			forced_enemies.append(id)
		else:
			push_error("[director] unknown --test-enemy '%s'" % id)
	if bench_enemies > 0:
		max_enemies = maxi(max_enemies, bench_enemies)


func step(dt: float) -> void:
	var n_players := world.alive_player_count()
	if n_players == 0:
		return
	var ctx := {"world": world, "rate": (1.5 + world.difficulty * 1.5) * (1.0 + 0.5 * (n_players - 1))}
	ctx.rate = float(ctx.rate) * world.boss_fight.director_scale() * world.load_control.spawn_scale
	Hooks.emit("director.rate", ctx)
	credits += dt * float(ctx.rate)
	if bench_enemies > 0:
		credits = INF if world.enemies.alive_count < bench_enemies else 0.0
	for attempt in (40 if bench_enemies > 0 else 8):
		if world.enemies.alive_count >= max_enemies:
			break
		if _next == null or _next.min_difficulty > world.difficulty:
			_next = _pick()
		var def := _next
		if def == null or def.cost > credits:
			break
		var spawn_pos: Variant = world.pick_enemy_spawn_point()
		if spawn_pos == null:
			break
		credits -= def.cost
		_next = null
		if bench_enemies > 0 and world.enemies.alive_count >= bench_enemies:
			break
		var spawn := {
			"world": world, "enemy": def.id, "position": spawn_pos, "items": _roll_items(),
			"hp_mult": 1.0 + (world.difficulty - 1.0) * 0.4, "cancel": false,
		}
		Hooks.emit("director.spawn", spawn)
		if spawn.cancel:
			continue
		world.enemies.spawn(spawn.enemy, spawn.position, spawn.items, spawn.hp_mult)


## A random enemy type allowed at the current difficulty, by weight.
func _pick() -> EnemyDef:
	if not forced_enemies.is_empty():
		return Content.enemies[forced_enemies[world.rng.randi() % forced_enemies.size()]]
	var total := 0.0
	var options: Array[EnemyDef] = []
	for def: EnemyDef in Content.enemies.values():
		if def.min_difficulty <= world.difficulty and def.weight > 0.0 and def.boss.is_empty():
			options.append(def)
			total += def.weight
	if options.is_empty():
		return null
	var roll := world.rng.randf() * total
	for def in options:
		roll -= def.weight
		if roll <= 0.0:
			return def
	return options[-1]


## Enemies get more items as difficulty grows (elites will be "more / rarer items").
func _roll_items() -> Dictionary:
	var out: Dictionary = {}
	if forced_item != "" and Content.items.has(forced_item):
		out[forced_item] = 1
	var pool: Array = Content.items.values().filter(func(d: ItemDef) -> bool: return d.enemy_allowed)
	if pool.is_empty():
		return out
	var chance := clampf((world.difficulty - 1.0) * 0.15, 0.0, 0.8)
	for roll in int(world.difficulty):
		if world.rng.randf() < chance:
			var def: ItemDef = pool[world.rng.randi() % pool.size()]
			out[def.id] = int(out.get(def.id, 0)) + 1
	return out
