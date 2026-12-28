class_name ConsoleServerCommands
## The game's own commands that run on the server (CommandDef, side "server"): players, items, enemies, the map and the run.
## They change the match the way the game itself does, so clients learn of it by the usual messages; what clients predict
## with goes through Cheats.

const MAX_SPAWN := 500
const MAX_OBJECTS := 100
const SPEED_MIN := 0.1
const SPEED_MAX := 4.0
const FLY_SPEED := 14.0
## How far ahead of the player things appear at most.
const PLACE_RANGE := 60.0
## The attacker when there is none.
const NOBODY := {"kind": "none", "id": 0}


static func list() -> Array[CommandDef]:
	var out: Array[CommandDef] = []
	for row: Array in [
		# Players
		["players", "", _players],
		["god", "on?:toggle player:player=me", _god],
		["undying", "on?:toggle", _undying],
		["fly", "speed:float=%s player:player=me" % FLY_SPEED, _fly],
		["walk", "player:player=me", _walk],
		["heal", "player:player=me", _heal],
		["hp", "amount:amount player:player=me", _hp],
		["mana", "amount:amount player:player=me", _mana],
		["gold", "amount:amount player:player=me", _gold],
		["xp", "amount:amount player:player=me", _xp],
		["vary", "item:item player:player=me", _vary],
		["stat", "stat:stat value?:word player:player=me", _stat],
		["character", "character:character player:player=me", _character],
		["kill", "player:player=me", _kill],
		["revive", "player:player=me", _revive],
		["tp", "place:text", _tp],
		["bring", "player:player", _bring],
		["pos", "", _pos],
		["kick", "player:player", _kick],
		# Items and abilities
		["give", "item:item count:int=1 player:player=me", _give],
		["giveall", "player:player=me", _give_all],
		["take", "item:item count:int=1 player:player=me", _take],
		["clearitems", "player:player=me", _clear_items],
		["loot", "item:item count:int=1", _loot],
		["nocooldowns", "on?:toggle", _no_cooldowns],
		["infinitemana", "on?:toggle", _infinite_mana],
		# Effects and damage
		["effect", "effect:effect seconds:float=-1 stacks:int=1 target:target=me", _effect],
		["cleareffects", "target:target=me", _clear_effects],
		["barrier", "amount:float type:any|physical|magical=any seconds:float=60 target:target=me", _barrier],
		["damage", "amount:float target:target=aim type:pure|physical|magical=pure", _damage],
		["size", "factor:float target:target=aim", _body.bind("size")],
		["pace", "factor:float target:target=aim", _body.bind("time")],
		# Enemies
		["spawn", "enemy:enemy count:int=1 elite?:elite health:float=1", _spawn],
		["killall", "enemy?:enemy", _kill_all],
		["despawn", "enemy?:enemy", _despawn],
		["freeze", "on?:toggle", _freeze],
		["director", "on?:toggle", _director],
		["maxenemies", "count:int", _max_enemies],
		["enemies", "", _enemies],
		["boss", "what:start|kill|reset=start who?:enemy", _boss],
		# The map
		["object", "object:object count:int=1", _object],
		["refill", "", _refill],
		["level", "planet?:planet seed?:int stage?:int", _level],
		["flight", "", _flight],
		# The run
		["status", "", _status],
		["time", "seconds:amount", _time],
		["difficulty", "value:word", _difficulty],
		["speed", "factor:float=1", _speed],
		["dial", "dial:dial value?:word", _dial],
		["dials", "", _dials],
		["rule", "rule:rule value?:word", _rule],
		["rules", "", _rules],
		["weather", "weather?:weather", _weather],
		["pause", "", _pause],
		["resume", "", _resume],
		["win", "", _finish.bind(true)],
		["lose", "", _finish.bind(false)],
		["restart", "", _restart],
		["lobby", "", _lobby],
		["mode", "mode:mode", _mode],
		["friendlyfire", "on?:toggle", _friendly_fire],
		["movement", "key:movement value?:word", _movement],
		["reset", "", _reset],
		["eval", "expression:text", _eval],
	]:
		out.append(CommandDef.new({"id": row[0], "args": row[1], "run": row[2], "host_only": row[0] in ["eval", "kick"]}))
	return out


# --- Helpers -------------------------------------------------------------------

static func _ref(p: Player) -> Dictionary:
	return {"kind": "player", "id": p.peer_id}


static func _names(players: Array) -> String:
	return ", ".join(players.map(func(p: Player) -> String: return p.player_name))


## What a toggle becomes: the word given, or the other way round.
static func _switched(ctx: Dictionary, now: bool) -> bool:
	return not now if ctx.args.on == null else ctx.args.on


static func _value(what: String, value: Variant) -> Array:
	return ["CONSOLE_VALUE", what, value]


static func _num(v: float) -> String:
	return String.num(v, 2)


## Where the player looks: the first thing in the way, or the ground under the end of the look.
static func _place(ctx: Dictionary) -> Vector3:
	var world: World = ctx.world
	var aim := world.ref_aim(_ref(ctx.player))
	var hit := world.aim_ray(aim.origin, aim.dir, PLACE_RANGE)
	var at: Vector3 = hit.position - aim.dir * 0.5
	if not hit.hit or hit.enemy >= 0:
		at = world.level.clamp_inside(at)
		at.y = world.level.height_at(at.x, at.z)
	return at


## `count` spots around `center`, a spiral that fills a disc, `gap` metres apart.
static func _spots(world: World, center: Vector3, count: int, gap: float) -> Array[Vector3]:
	var out: Array[Vector3] = [center]
	for i in range(1, count):
		var p := world.level.clamp_inside(center + Vector3.FORWARD.rotated(Vector3.UP, i * 2.39996) * gap * sqrt(i))
		p.y = world.level.height_at(p.x, p.z)
		out.append(p)
	return out


static func _matching_enemies(ctx: Dictionary) -> Array[int]:
	var e: EnemyWorld = ctx.world.enemies
	var out: Array[int] = []
	for i in e.size:
		if e.alive[i] == 1 and (ctx.args.enemy == null or e.defs[e.etype[i]].id == ctx.args.enemy):
			out.append(i)
	return out


static func _send_objects(world: World) -> void:
	for rp: int in world.ready_peers:
		if world._reachable(rp):
			world._s_objects.rpc_id(rp, world.objects.pack())


# --- Players -------------------------------------------------------------------

static func _players(ctx: Dictionary) -> String:
	var lines := PackedStringArray()
	for p: Player in ctx.world.players.values():
		lines.append("%s  #%d  %s  hp %d/%d  mana %d/%d  $%d  (%.0f, %.0f, %.0f)%s" % [p.player_name, p.peer_id, p.character,
			ceili(p.hp), roundi(p.stats["max_health"]), p.mana, p.stats["max_mana"], p.gold, p.position.x, p.position.y,
			p.position.z, "" if p.alive else "  †"])
	return "\n".join(lines)


static func _god(ctx: Dictionary) -> Array:
	var on := false
	for p: Player in ctx.args.player:
		on = _switched(ctx, p.god)
		p.god = on
	return _value("god, " + _names(ctx.args.player), on)


static func _undying(ctx: Dictionary) -> Array:
	ctx.world.invulnerable = _switched(ctx, ctx.world.invulnerable)
	return _value("undying", ctx.world.invulnerable)


static func _fly(ctx: Dictionary) -> Array:
	return _set_flying(ctx, clampf(ctx.args.speed, 1.0, 200.0))


static func _walk(ctx: Dictionary) -> Array:
	return _set_flying(ctx, 0.0)


static func _set_flying(ctx: Dictionary, speed: float) -> Array:
	var cheats: Cheats = ctx.console.shared_cheats()
	for p: Player in ctx.args.player:
		if speed > 0.0:
			cheats.flying[p.peer_id] = speed
		else:
			cheats.flying.erase(p.peer_id)
			p.velocity = Vector3.ZERO
	ctx.console.share_cheats()
	return _value("fly, " + _names(ctx.args.player), _num(speed) if speed > 0.0 else false)


static func _heal(ctx: Dictionary) -> Array:
	for p: Player in ctx.args.player:
		if p.alive:
			p.effects.clear()
			p._sync_motor_effects()
			p.hp = p.stats["max_health"]
			p.mana = p.stats["max_mana"]
	return ["CONSOLE_HEALED", _names(ctx.args.player)]


static func _hp(ctx: Dictionary) -> Array:
	var shown := 0.0
	for p: Player in ctx.args.player:
		if not p.alive:
			continue
		shown = clampf(Commands.amount(ctx.args.amount, p.hp, p.stats["max_health"]), 0.0, p.stats["max_health"])
		if shown > 0.0:
			p.hp = shown
		else:
			_slay(ctx.world, p)
	return _value("hp, " + _names(ctx.args.player), _num(shown))


static func _mana(ctx: Dictionary) -> Array:
	for p: Player in ctx.args.player:
		p.mana = clampf(Commands.amount(ctx.args.amount, p.mana, p.stats["max_mana"]), 0.0, p.stats["max_mana"])
	return _value("mana, " + _names(ctx.args.player), ctx.args.amount)


static func _gold(ctx: Dictionary) -> Array:
	for p: Player in ctx.args.player:
		p.gold = maxf(Commands.amount(ctx.args.amount, p.gold), 0.0)
	return _value("gold, " + _names(ctx.args.player), ctx.args.amount)


## What a shard of a dead star does: an inborn ability becomes one of its variations, the one named or any.
static func _vary(ctx: Dictionary) -> Array:
	var root := Content.root_of(ctx.args.item)
	var names: PackedStringArray = []
	for p: Player in ctx.args.player:
		var has: String = ctx.world.ref_variation({"kind": "player", "id": p.peer_id}, root)
		var became: String = ctx.world.variations.vary(p, has, "" if ctx.args.item == root else str(ctx.args.item))
		if became != "":
			names.append(became)
	return _value("vary, " + _names(ctx.args.player), ", ".join(names))


## Experience as if it had been earned: the levels it makes are to be chosen for.
static func _xp(ctx: Dictionary) -> Array:
	for p: Player in ctx.args.player:
		ctx.world.experience.gain(p, Commands.amount(ctx.args.amount, 0.0))
	return _value("xp, " + _names(ctx.args.player), ctx.args.amount)


## Without a value: what it is. "reset": what the items make of it.
static func _stat(ctx: Dictionary) -> Variant:
	var id: String = ctx.args.stat
	var text: Variant = ctx.args.value
	if text != null:
		if text != "reset" and not (str(text).is_valid_float() and is_finite(float(text))):
			return Commands.error("CONSOLE_NOT_NUMBER", [text])
		var cheats: Cheats = ctx.console.shared_cheats()
		for p: Player in ctx.args.player:
			var own: Dictionary = cheats.stats.get_or_add(p.peer_id, {})
			if text == "reset":
				own.erase(id)
			else:
				own[id] = maxf(float(text), 1.0) if id in ["max_health", "max_mana"] else float(text)
		ctx.console.share_cheats()
	return "\n".join(ctx.args.player.map(func(p: Player) -> String:
		return "%s: %s = %s" % [p.player_name, id, _num(p.stats.get(id, 0.0))]))


static func _character(ctx: Dictionary) -> Array:
	var world: World = ctx.world
	for p: Player in ctx.args.player:
		world.set_character(p, ctx.args.character)
		p.hp = p.stats["max_health"] if p.alive else 0.0
		p.mana = p.stats["max_mana"]
		if world.lobby:
			world.lobby.set_character(p.peer_id, p.character)
	return _value(_names(ctx.args.player), ctx.args.character)


static func _kill(ctx: Dictionary) -> Array:
	for p: Player in ctx.args.player:
		if p.alive:
			_slay(ctx.world, p)
	return ["CONSOLE_KILLED", _names(ctx.args.player)]


## Past "god" and "undying", which only stop damage.
static func _slay(world: World, p: Player) -> void:
	p.hp = 0.0
	world.on_killed(NOBODY, _ref(p), {})


static func _revive(ctx: Dictionary) -> Array:
	var up: Array = ctx.args.player.filter(func(p: Player) -> bool:
		return ctx.world.revive_player(_ref(p), NOBODY, 1.0, not p.waiting))
	return ["CONSOLE_REVIVED", _names(up) if not up.is_empty() else "—"]


## "boss", "spawn", "aim", a player, "x z" or "x y z".
static func _tp(ctx: Dictionary) -> Variant:
	var world: World = ctx.world
	var me: Player = ctx.player
	if me == null:
		return Commands.error("CONSOLE_NO_PLAYER")
	var words := Commands.words(ctx.args.place).map(func(w: Array) -> String: return w[0])
	var to := Vector3.ZERO
	if words.size() in [2, 3] and words.all(func(w: String) -> bool: return w.is_valid_float() and is_finite(float(w))):
		to = Vector3(float(words[0]), 0.0, float(words[-1]))
		to.y = float(words[1]) if words.size() == 3 else world.level.height_at(to.x, to.z) + 0.1
	elif words == ["boss"]:
		to = world.boss_fight.point() + Vector3(BossFight.TEST_DISTANCE, 0.5, 0.0)
	elif words == ["spawn"]:
		to = world.level.player_spawn_point(world.rng)
	elif words == ["aim"]:
		to = _place(ctx)
	else:
		var found: Variant = Commands._players(" ".join(words), world, me)
		if found is Dictionary:
			return found
		if found.is_empty():
			return Commands.error("CONSOLE_NO_PLAYER")
		to = found[0].position
	me.teleport(to)
	return _pos(ctx)


static func _bring(ctx: Dictionary) -> Variant:
	if ctx.player == null:
		return Commands.error("CONSOLE_NO_PLAYER")
	for p: Player in ctx.args.player:
		if p != ctx.player:
			p.teleport(ctx.player.position)
	return ["CONSOLE_BROUGHT", _names(ctx.args.player)]


static func _pos(ctx: Dictionary) -> Variant:
	if ctx.player == null:
		return Commands.error("CONSOLE_NO_PLAYER")
	var p: Vector3 = ctx.player.position
	return "%.1f %.1f %.1f" % [p.x, p.y, p.z]


static func _kick(ctx: Dictionary) -> Array:
	var out: Array = ctx.args.player.filter(func(p: Player) -> bool: return p.peer_id != ctx.peer)
	for p: Player in out:
		if ctx.world._reachable(p.peer_id):
			ctx.world.multiplayer.multiplayer_peer.disconnect_peer(p.peer_id)
	return ["CONSOLE_KICKED", _names(out) if not out.is_empty() else "—"]


# --- Items and abilities ---------------------------------------------------------

static func _give(ctx: Dictionary) -> Variant:
	if ctx.args.count < 1:
		return Commands.error("CONSOLE_NOT_NUMBER", [ctx.args.count])
	for p: Player in ctx.args.player:
		if ctx.world.give_item(p, ctx.args.item, ctx.args.count) == 0:
			return Commands.error("CONSOLE_REFUSED_ITEM", [p.player_name, ctx.args.item])
	return ["CONSOLE_GAVE", ctx.args.item, ctx.args.count, _names(ctx.args.player)]


## One of every card that can be had in a run.
static func _give_all(ctx: Dictionary) -> Array:
	var ids: Array = Content.items.values().filter(func(d: ItemDef) -> bool: return d.pack != "" and not d.hidden and not d.archived) \
		.map(func(d: ItemDef) -> String: return d.id)
	for p: Player in ctx.args.player:
		var before := p.items.duplicate()
		for id: String in ids:
			p.items[id] = int(p.items.get(id, 0)) + 1
		p.recompute_stats()
		ctx.world.pickups._send_items(p)
		ctx.world.builds.changed(p, before)
	return ["CONSOLE_GAVE", ", ".join(ids), 1, _names(ctx.args.player)]


static func _take(ctx: Dictionary) -> Array:
	var id: String = ctx.args.item
	for p: Player in ctx.args.player:
		var before := p.items.duplicate()
		p.items[id] = int(p.items.get(id, 0)) - maxi(ctx.args.count, 0)
		if p.items[id] <= 0:
			p.items.erase(id)
		p.recompute_stats()
		ctx.world.pickups._send_items(p)
		ctx.world.builds.changed(p, before)
	return ["CONSOLE_TOOK", id, ctx.args.count, _names(ctx.args.player)]


## Back to what the character starts with.
static func _clear_items(ctx: Dictionary) -> Array:
	for p: Player in ctx.args.player:
		ctx.world.set_character(p, p.character)
		ctx.world.pickups._send_items(p)
	return ["CONSOLE_CLEARED_ITEMS", _names(ctx.args.player)]


static func _loot(ctx: Dictionary) -> Variant:
	if ctx.player == null:
		return Commands.error("CONSOLE_NO_PLAYER")
	var at := _place(ctx)
	var count := clampi(ctx.args.count, 1, MAX_OBJECTS)
	for i in count:
		ctx.world.pickups.launch(ctx.args.item, at, ctx.player)
	return ["CONSOLE_PLACED", ctx.args.item, count]


static func _no_cooldowns(ctx: Dictionary) -> Array:
	var cheats: Cheats = ctx.console.shared_cheats()
	cheats.no_cooldowns = _switched(ctx, cheats.no_cooldowns)
	ctx.console.share_cheats()
	return _value("nocooldowns", cheats.no_cooldowns)


static func _infinite_mana(ctx: Dictionary) -> Array:
	var cheats: Cheats = ctx.console.shared_cheats()
	cheats.infinite_mana = _switched(ctx, cheats.infinite_mana)
	ctx.console.share_cheats()
	return _value("infinitemana", cheats.infinite_mana)


# --- Effects and damage ------------------------------------------------------------

static func _effect(ctx: Dictionary) -> Array:
	var n := 0
	for r: Dictionary in ctx.args.target:
		if Effects.apply(ctx.world, NOBODY, r, ctx.args.effect, ctx.args.seconds, 1.0, ctx.args.stacks):
			n += 1
	return ["CONSOLE_AFFECTED", ctx.args.effect, n]


static func _clear_effects(ctx: Dictionary) -> Array:
	for r: Dictionary in ctx.args.target:
		if r.kind == "enemy":
			ctx.world.enemies._clear_effects(r.id)
			continue
		var p: Player = ctx.world.players[r.id]
		p.effects.clear()
		p._sync_motor_effects()
	return ["CONSOLE_AFFECTED", "cleareffects", ctx.args.target.size()]


static func _barrier(ctx: Dictionary) -> Array:
	var n := 0
	for r: Dictionary in ctx.args.target:
		if Barriers.add(ctx.world, r, ctx.args.amount, ctx.args.type, ctx.args.seconds):
			n += 1
	return ["CONSOLE_AFFECTED", "barrier", n]


static func _damage(ctx: Dictionary) -> Array:
	var by := _ref(ctx.player) if ctx.player else NOBODY
	var n := 0
	for r: Dictionary in ctx.args.target:
		if not Combat.deal(ctx.world, by, r, maxf(ctx.args.amount, 0.0), ctx.args.type, 0.0).is_empty():
			n += 1
	return ["CONSOLE_AFFECTED", "damage", n]


# --- Enemies -------------------------------------------------------------------------

static func _spawn(ctx: Dictionary) -> Variant:
	var world: World = ctx.world
	if ctx.player == null:
		return Commands.error("CONSOLE_NO_PLAYER")
	var def: EnemyDef = Content.enemies[ctx.args.enemy]
	var count := clampi(ctx.args.count, 1, MAX_SPAWN)
	for at in _spots(world, _place(ctx), count, def.radius * 2.0 * Dials.of("enemy_size") + 0.4):
		world.enemies.spawn(def.id, at, {}, maxf(ctx.args.health, 0.01), ctx.args.elite if ctx.args.elite else "")
	return ["CONSOLE_SPAWNED", def.id, count, world.enemies.alive_count]


## As if the player had killed them: gold, items' effects on kills, the finale after the boss.
static func _kill_all(ctx: Dictionary) -> Array:
	var world: World = ctx.world
	var by := _ref(ctx.player) if ctx.player else NOBODY
	var n := 0
	for i in _matching_enemies(ctx):
		# A death may take others along, or end the run.
		if world.enemies.alive[i] == 1:
			world.enemies.hp[i] = 0.0
			world.on_killed(by, {"kind": "enemy", "id": i}, {})
			n += 1
	return ["CONSOLE_ENEMIES_GONE", n]


static func _despawn(ctx: Dictionary) -> Array:
	var slots := _matching_enemies(ctx)
	for i in slots:
		ctx.world.enemies.kill(i)
	return ["CONSOLE_ENEMIES_GONE", slots.size()]


static func _freeze(ctx: Dictionary) -> Array:
	ctx.world.enemies_frozen = _switched(ctx, ctx.world.enemies_frozen)
	return _value("freeze", ctx.world.enemies_frozen)


static func _director(ctx: Dictionary) -> Array:
	var director: Director = ctx.world.director
	director.enabled = _switched(ctx, director.enabled)
	return _value("director", director.enabled)


static func _max_enemies(ctx: Dictionary) -> Array:
	ctx.world.director.max_enemies = clampi(ctx.args.count, 0, MatchSettings.MAX_ENEMIES)
	return _value("maxenemies", ctx.world.director.max_enemies)


static func _enemies(ctx: Dictionary) -> String:
	var e: EnemyWorld = ctx.world.enemies
	var by_type := {}
	for i in e.size:
		if e.alive[i] == 1:
			var id := e.defs[e.etype[i]].id
			by_type[id] = int(by_type.get(id, 0)) + 1
	var lines := PackedStringArray(["%d / %d" % [e.alive_count, ctx.world.director.max_enemies]])
	for id: String in by_type:
		lines.append("%s: %d" % [id, by_type[id]])
	return "\n".join(lines)


static func _boss(ctx: Dictionary) -> Variant:
	var fight: BossFight = ctx.world.boss_fight
	match ctx.args.what:
		"start":
			if not fight.activate(_ref(ctx.player) if ctx.player else NOBODY, str(ctx.args.get("who", ""))):
				return Commands.error("CONSOLE_BOSS", [fight.stage])
		"kill":
			if fight.stage != "fight":
				return Commands.error("CONSOLE_BOSS", [fight.stage])
			ctx.world.enemies.hp[fight.slot] = 0.0
			ctx.world.on_killed(_ref(ctx.player) if ctx.player else NOBODY, {"kind": "enemy", "id": fight.slot}, {})
		"reset":
			if fight.stage == "fight":
				ctx.world.enemies.kill(fight.slot)
			fight.reset()
	return _value("boss", fight.stage)


# --- The map ---------------------------------------------------------------------------

static func _object(ctx: Dictionary) -> Variant:
	if ctx.player == null:
		return Commands.error("CONSOLE_NO_PLAYER")
	var count := clampi(ctx.args.count, 1, MAX_OBJECTS)
	for at in _spots(ctx.world, _place(ctx), count, 2.5):
		ctx.world.objects.add(ctx.args.object, at)
	_send_objects(ctx.world)
	return ["CONSOLE_PLACED", ctx.args.object, count]


static func _refill(ctx: Dictionary) -> Array:
	ctx.world.objects.spawn()
	ctx.world.camps.stock()
	ctx.world.objects.fill()
	_send_objects(ctx.world)
	return ["CONSOLE_PLACED", "refill", ctx.world.objects.list.size()]


static func _level(ctx: Dictionary) -> Variant:
	if ctx.world.run_over:
		return Commands.error("CONSOLE_RUN_OVER")
	var wanted := {}
	for key: String in ["planet", "seed", "stage"]:
		if ctx.args[key] != null:
			wanted[key] = ctx.args[key]
	if wanted.has("stage"):
		wanted.stage = maxi(wanted.stage, 0)
	ctx.world.change_level(wanted)
	return ["CONSOLE_LEVEL"]


## Aboard the ship to the next planet; there, the jump.
static func _flight(ctx: Dictionary) -> Variant:
	var world: World = ctx.world
	if world.run_over:
		return Commands.error("CONSOLE_RUN_OVER")
	if world.flight.on():
		world.flight.jump()
		return ["CONSOLE_FLIGHT_JUMP"]
	world.journey.go_on()
	return ["CONSOLE_FLIGHT"]


# --- The run -----------------------------------------------------------------------------

static func _status(ctx: Dictionary) -> String:
	var world: World = ctx.world
	var info := world.stages.info
	return "\n".join([
		"time %d s, difficulty %.2f%s, speed %.2f%s" % [world.run_time, world.difficulty, " (fixed)" if world.fixed_difficulty > 0.0 else "",
			MatchClock.speed(), ", paused" if world.paused else ""],
		"mode %s, stage %d, seed %d, planet \"%s\"" % [info.mode, info.stage, info.seed, info.planet],
		"players %d, enemies %d / %d, projectiles %d" % [world.players.size(), world.enemies.alive_count, world.director.max_enemies,
			world.counters.projectiles],
		"director %s, freeze %s, undying %s, friendly fire %s, boss %s" % [world.director.enabled, world.enemies_frozen, world.invulnerable,
			world.friendly_fire, world.boss_fight.stage],
		"server tick %.2f ms" % (Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)])


static func _time(ctx: Dictionary) -> Array:
	var world: World = ctx.world
	var before := world.run_time
	world.run_time = maxf(Commands.amount(ctx.args.seconds, world.run_time), 0.0)
	if world.run_time < before:
		# What waits for a moment of the run would wait for it to come round again.
		world.difficulty_floor = 1.0
		world.growth_ahead = 0.0
		world.pickups._last_drop.clear()
		for entry: Dictionary in world.pickups.list.values():
			entry.erase("lands_at")
	return _value("time", _num(world.run_time))


static func _difficulty(ctx: Dictionary) -> Variant:
	var text: String = ctx.args.value
	if text != "auto" and not (text.is_valid_float() and is_finite(float(text))):
		return Commands.error("CONSOLE_NOT_NUMBER", [text])
	ctx.world.fixed_difficulty = 0.0 if text == "auto" else clampf(float(text), 1.0, 1000.0)
	return _value("difficulty", text if text == "auto" else _num(ctx.world.fixed_difficulty))


static func _speed(ctx: Dictionary) -> Array:
	var speed := clampf(ctx.args.factor, SPEED_MIN, SPEED_MAX)
	Dials.set_value("time", speed, "console")
	return _value("speed", _num(speed))


## Without a value: what it is, everything that turns it multiplied. "reset": without what the console did.
static func _dial(ctx: Dictionary) -> Variant:
	var id: String = ctx.args.dial
	var text: Variant = ctx.args.value
	if text != null:
		if text != "reset" and not (str(text).is_valid_float() and is_finite(float(text))):
			return Commands.error("CONSOLE_NOT_NUMBER", [text])
		var range: Array = Dials.limits()[id]
		Dials.set_value(id, 1.0 if text == "reset" else clampf(float(text), range[0], range[1]), "console")
	return _value(id, _num(Dials.of(id)))


static func _dials(_ctx: Dictionary) -> String:
	var lines := PackedStringArray()
	var range := Dials.limits()
	for id: String in range:
		lines.append("%s %s  (%s-%s)" % [id, _num(Dials.of(id)), _num(range[id][0]), _num(range[id][1])])
	return "\n".join(lines)


## Without a value: what it stands at. "reset": without what the console set.
static func _rule(ctx: Dictionary) -> Variant:
	var id: String = ctx.args.rule
	var text: Variant = ctx.args.value
	if text != null:
		if text == "reset":
			Dials.reset_rule(id, "console")
		elif str(text).is_valid_float() and is_finite(float(text)):
			var limits: Array = Dials.rules()[id]
			Dials.set_rule(id, clampf(float(text), limits[1], limits[2]), "console")
		else:
			return Commands.error("CONSOLE_NOT_NUMBER", [text])
	return _value(id, _num(Dials.of(id)))


static func _rules(_ctx: Dictionary) -> Array:
	var lines: Array = []
	var all := Dials.rules()
	for id: String in all:
		lines.append(["%s %s  (%s; %s-%s)  %s", id, _num(Dials.of(id)), _num(all[id][0]), _num(all[id][1]),
			_num(all[id][2]), {"tr": Dials.rule_desc_key(id)}])
	return lines


## The size or the pace of time of single bodies (World.set_body).
static func _body(ctx: Dictionary, what: String) -> Array:
	var n := 0
	for r: Dictionary in ctx.args.target:
		if ctx.world.set_body(r, {what: ctx.args.factor}):
			n += 1
	return ["CONSOLE_AFFECTED", what, n]


static func _weather(ctx: Dictionary) -> Array:
	if ctx.args.weather != null:
		var cheats: Cheats = ctx.console.shared_cheats()
		cheats.weather = WeatherClock.NONE if ctx.args.weather == "auto" else ctx.args.weather
		ctx.console.share_cheats()
	return _value("weather", ctx.world.level.weather.at(ctx.world.run_time).weather)


static func _pause(ctx: Dictionary) -> Variant:
	if ctx.world.run_over:
		return Commands.error("CONSOLE_RUN_OVER")
	ctx.world._pause(Net.accepted_peers.get(ctx.peer, "?"), false)
	return null


## At once, without the countdown.
static func _resume(ctx: Dictionary) -> Variant:
	ctx.world.pause_holds.release_all()
	if ctx.world.paused:
		ctx.world.resume_in = 0.001
	return null


static func _finish(ctx: Dictionary, won: bool) -> Variant:
	if ctx.world.run_over:
		return Commands.error("CONSOLE_RUN_OVER")
	ctx.world.finish_run(won)
	return null


static func _restart(ctx: Dictionary) -> Variant:
	var world: World = ctx.world
	if world.paused:
		world.paused = false
		world.resume_in = 0.0
		world._send_pause(world.ready_peers.keys())
	world._reset_run()
	return ["CONSOLE_RESTARTED"]


static func _lobby(ctx: Dictionary) -> Variant:
	var world: World = ctx.world
	if world.lobby == null or not world.lobby.enabled:
		return Commands.error("CONSOLE_NO_LOBBY")
	world.lobby.reopen()
	return null


## The mode of a run is chosen at its start: a new one begins.
static func _mode(ctx: Dictionary) -> Variant:
	var lobby: Lobby = ctx.world.lobby
	if lobby:
		lobby.settings.mode = ctx.args.mode
	GameModeDef.select(ctx.args.mode)
	# The modifiers chosen are played only by a mode that takes them.
	if lobby:
		RunOptions.select(lobby.settings.run_options())
	return _restart(ctx)


static func _friendly_fire(ctx: Dictionary) -> Array:
	var world: World = ctx.world
	world.friendly_fire = _switched(ctx, world.friendly_fire)
	if world.lobby:
		world.lobby.settings.friendly_fire = world.friendly_fire
	return _value("friendlyfire", world.friendly_fire)


## Without a value: what it is. "reset": as the game and its mods have it.
static func _movement(ctx: Dictionary) -> Variant:
	var key: String = ctx.args.key
	var text: Variant = ctx.args.value
	if text != null:
		var cheats: Cheats = ctx.console.shared_cheats()
		if text == "reset":
			cheats.movement.erase(key)
		elif str(text).is_valid_float() and is_finite(float(text)):
			cheats.movement[key] = float(text)
		else:
			return Commands.error("CONSOLE_NOT_NUMBER", [text])
		ctx.console.share_cheats()
	return _value(key, _num(PlayerMotor.tuned({}, key)))


## Everything these commands switch on is off again; items, gold and the run stay.
static func _reset(ctx: Dictionary) -> Array:
	var world: World = ctx.world
	for p: Player in world.players.values():
		p.god = false
		world.set_body(_ref(p), {"size": 1.0, "time": 1.0})
	Dials.clear("console")
	world.fixed_difficulty = 0.0
	world.enemies_frozen = false
	world.director.enabled = true
	ctx.console.reset_cheats()
	return ["CONSOLE_RESET"]


## Any expression of Godot (Expression): `world` is also what a bare function name is looked for in, `me` is the player.
static func _eval(ctx: Dictionary) -> Variant:
	var e := Expression.new()
	if e.parse(ctx.args.expression, ["world", "me", "Content", "Net"]) != OK:
		return Commands.error("CONSOLE_EVAL", [e.get_error_text()])
	var result: Variant = e.execute([ctx.world, ctx.player, Content, Net], ctx.world, false)
	if e.has_execute_failed():
		return Commands.error("CONSOLE_EVAL", [e.get_error_text()])
	return str(result).left(4000)
