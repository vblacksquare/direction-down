extends RefCounted
## What a playtest run leaves behind: a record of the run, of each planet and of each minute, gathered from the
## game's own hooks. See docs/balance.md for the fields.

var world: World
var data: Dictionary = {"stages": [], "minutes": [], "deaths": [], "objects": {}, "camps": {}, "revives": 0,
	"dealt": {}, "taken": {}, "ttk": {}, "odd": [], "from": {}}
var _odd_seen: Dictionary = {}
## Peer id -> source -> damage that hero has dealt, and the damage it has taken.
var _dealt_by: Dictionary = {}
var _taken_by: Dictionary = {}
var _minute: Dictionary = {}
var _samples := 0
var _sample_wait := 0.0
## Enemy slot -> [gen, run time of the first blow], to time how long it takes to die.
var _first_hit: Dictionary = {}
## Peer id -> what hurt it last.
var _last_hurt: Dictionary = {}


func _init(p_world: World) -> void:
	world = p_world
	Hooks.on("damage.after", _damage)
	Hooks.on("enemy.killed", _killed)
	Hooks.on("player.died", _died)
	Hooks.on("player.revived", func(_ctx: Dictionary) -> void: data.revives += 1)
	Hooks.on("boss.activate", func(ctx: Dictionary) -> void:
		var s := _stage()
		s["boss_called"] = world.run_time
		s["boss"] = ctx.def_id)
	Hooks.on("boss.killed", func(_ctx: Dictionary) -> void: _stage()["boss_dead"] = world.run_time)
	Hooks.on("object.used", _used)
	Hooks.on("camp.cleared", func(ctx: Dictionary) -> void:
		data.camps[ctx.camp] = int(data.camps.get(ctx.camp, 0)) + 1)
	Hooks.on("gold.share", func(ctx: Dictionary) -> void: _minute.gold += float(ctx.amount) * Dials.of("gold") * Dials.of("gold_income"))
	# What each hero got, on average.
	Hooks.on("xp.gain", func(ctx: Dictionary) -> void: _minute.xp += float(ctx.amount) / world.players.size())
	_new_minute()


func _stage() -> Dictionary:
	var n := int(world.stages.info.stage)
	var list: Array = data.stages
	if list.is_empty() or int(list[-1].stage) != n:
		list.append({"stage": n, "planet": str(world.stages.info.planet), "start": world.run_time,
			"difficulty_start": world.difficulty, "dealt": 0.0, "taken": 0.0, "kills": 0, "deaths": 0})
	return list[-1]


func _new_minute() -> void:
	_minute = {"dealt": {}, "taken": {}, "kills": 0, "gold": 0.0, "xp": 0.0, "spent": 0.0, "enemies": 0.0, "peak": 0, "ttk": []}
	_samples = 0


static func _add(into: Dictionary, key: String, amount: float) -> void:
	into[key] = float(into.get(key, 0.0)) + amount


func _damage(ctx: Dictionary) -> void:
	if ctx.target.kind == "entity":
		return
	var amount := float(ctx.amount) - float(ctx.absorbed)
	var tags: Dictionary = ctx.tags
	if ctx.target.kind == "enemy":
		if ctx.attacker.kind != "player":
			return
		var slot: int = ctx.target.id
		# What goes past a body's last health is no damage done.
		var done := maxf(amount + minf(world.enemies.hp[slot], 0.0), 0.0)
		var source := str(tags.get("source", tags.get("effect", "?")))
		_add(_minute.dealt, source, done)
		_add(data.dealt, source, done)
		_add(_dealt_by.get_or_add(int(ctx.attacker.id), {}), source, done)
		_stage().dealt += done
		var first: Array = _first_hit.get(slot, [])
		if first.is_empty() or int(first[0]) != world.enemies.gen[slot]:
			_first_hit[slot] = [world.enemies.gen[slot], world.run_time]
		return
	var key := "other"
	var attacker: Dictionary = ctx.attacker
	if tags.has("effect"):
		key = "effect:%s" % tags.effect
	else:
		var who := ""
		if attacker.kind == "enemy":
			who = (world.enemies.defs[world.enemies.etype[attacker.id]] as EnemyDef).id
		var how := str(tags.get("enemy_attack", tags.get("source", "shot" if tags.has("projectile") else "hit")))
		key = "%s:%s" % [who if who != "" else "-", how]
	_add(_minute.taken, key, amount)
	_add(data.taken, key, amount)
	if tags.has("effect"):
		_add(data.from, "%s from %s" % [tags.effect, _setter(attacker)], amount)
	_add(_taken_by, str(ctx.target.id), amount)
	_stage().taken += amount
	_last_hurt[ctx.target.id] = key


## Who set an effect on a hero: a kind of enemy and whether it carries the ember heart of a fiery elite.
func _setter(attacker: Dictionary) -> String:
	if attacker.kind != "enemy" or world.enemies.alive[attacker.id] == 0:
		return str(attacker.kind)
	var elite := " (fiery elite)" if world.ref_stacks(attacker, "ember_heart") > 0 else ""
	return (world.enemies.defs[world.enemies.etype[attacker.id]] as EnemyDef).id + elite


func _killed(ctx: Dictionary) -> void:
	_minute.kills += 1
	_stage().kills += 1
	var first: Array = _first_hit.get(ctx.enemy, [])
	_first_hit.erase(ctx.enemy)
	if first.is_empty():
		return
	var seconds := world.run_time - float(first[1])
	_minute.ttk.append(seconds)
	var list: Array = data.ttk.get_or_add(ctx.def_id, [0, 0.0])
	list[0] += 1
	list[1] += seconds


func _died(ctx: Dictionary) -> void:
	_stage().deaths += 1
	data.deaths.append({"time": world.run_time, "stage": int(world.stages.info.stage), "difficulty": world.difficulty,
		"by": "left behind" if world.evacuation.stage in ["burning", "over"] else str(_last_hurt.get(ctx.player.id, "?")),
		"boss": world.boss_fight.stage,
		"evacuation": world.evacuation.stage, "enemies": world.enemies.alive_count,
		"peer": int(ctx.player.id)})


func _used(ctx: Dictionary) -> void:
	_add(data.objects, str(ctx.def_id), 1.0)
	_minute.spent += float(ctx.get("cost", 0))


## Something that should not be: kept once for each `key`, at most 40 of them.
func odd(entry: Dictionary, key: String) -> void:
	if _odd_seen.has(key) or data.odd.size() >= 40:
		return
	_odd_seen[key] = true
	entry["time"] = world.run_time
	entry["stage"] = int(world.stages.info.stage)
	data.odd.append(entry)


## Every tick of the run.
func step(delta: float) -> void:
	if world.players.is_empty():
		return
	_stage()
	_sample_wait -= delta
	if _sample_wait <= 0.0:
		_sample_wait = 5.0
		_samples += 1
		_minute.enemies += world.enemies.alive_count
		_minute.peak = maxi(_minute.peak, world.enemies.alive_count)
	if world.run_time >= (data.minutes.size() + 1) * 60.0:
		close_minute()


func close_minute() -> void:
	var out := _minute
	var ttk: Array = out.ttk
	ttk.sort()
	out.ttk = ttk[ttk.size() / 2] if not ttk.is_empty() else -1.0
	out.enemies = float(out.enemies) / maxi(_samples, 1)
	var alive := 0
	var health := 0.0
	var gold := 0.0
	var cards := 0.0
	var level := 0.0
	for p: Player in world.players.values():
		if p.alive:
			alive += 1
			health += p.hp / maxf(float(p.stats.max_health), 1.0)
		gold += p.gold
		level += p.hero_level
		for id: String in p.items:
			var def: ItemDef = Content.items.get(id)
			if def and not def.innate and def.ability == "":
				cards += int(p.items[id])
	out.merge({"minute": data.minutes.size(), "time": world.run_time, "stage": int(world.stages.info.stage),
		"difficulty": world.difficulty, "alive": alive, "health": health / maxi(alive, 1),
		"held": gold / world.players.size(), "cards": cards / world.players.size(),
		"level": level / world.players.size(),
		"boss": world.boss_fight.stage, "alarms": world.director.alarms.raised.duplicate()})
	data.minutes.append(out)
	_new_minute()


## Inborn item -> the levels chosen for it.
static func _raised(p: Player) -> Dictionary:
	var out := {}
	for id: String in p.items:
		var def: ItemDef = Content.items.get(id)
		if def and def.levels and int(p.items[id]) > 1:
			out[id] = int(p.items[id]) - 1
	return out


## The end of the run: what each hero carries.
func finish(outcome: String) -> Dictionary:
	close_minute()
	var heroes: Array = []
	for p: Player in world.players.values():
		var cards := {}
		for id: String in p.items:
			var def: ItemDef = Content.items.get(id)
			if def and not def.innate and def.ability == "":
				cards[id] = [int(p.items[id]), def.pack, def.rarity]
		heroes.append({"character": p.character, "alive": p.alive, "cards": cards, "level": p.hero_level,
			"raised": _raised(p),
			"max_health": float(p.stats.max_health), "peer": p.peer_id, "dealt": _dealt_by.get(p.peer_id, {}),
			"taken": float(_taken_by.get(str(p.peer_id), 0.0))})
	data.merge({"outcome": outcome, "time": world.run_time, "difficulty_end": world.difficulty,
		"cleared": world.journey.cleared, "heroes": heroes, "abilities": world.counters.abilities}, true)
	return data
