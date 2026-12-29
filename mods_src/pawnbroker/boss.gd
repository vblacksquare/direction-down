extends RefCounted
## The Pawnbroker (Процентщица), who waits on the first planet beside the Rotten Tree: an old moneylender with an axe that
## has a percent sign cut through it and a bouquet of hydrangeas she never puts down. Her attacks, the items that carry
## them, the enemy itself, how she reads a hero, her sums and the curse she leaves. Her model is made by
## tools/blender/pawnbroker.py of the game's repository, her visuals are fx.gd, her graphs graph.gd, her coins coins.gd,
## the sums she sets sums.gd. How she fights is written down in docs/bosses/pawnbroker.md there.
##
## She has no phases: all she can do is there from the first second. Near her the axe sweeps round; at whoever keeps off
## she leaps; over the ground she plots y = sin x and y = cos x, which then slide along their axis; at all, up in the air
## too, she knocks coins out of the ground. Interest runs through the whole fight: coins lie where her axe came down and
## where her thrown ones missed, they grow, and she calls them back in unless the heroes take them first. And now and
## then she calls the debts in: every player, wherever they are, is seized by her promissory notes and set a sum of their
## own (a scene, World.play_scene), harder the longer the fight has lasted and the deeper they are in debt. A wrong
## answer or none is a stack of "pawn_debt", which lowers damage and the health that comes back until the planet is left
## behind, through death too; her coins pay it off.
## Health and blows are counted in docs/rebalance/bosses.md of the game's repository.
##
## Other mods: the hook "pawnbroker.ask" may set other questions; the attack's `values` are the seconds to answer.

const PawnbrokerFx := preload("fx.gd")
const Graph := preload("graph.gd")
const Coins := preload("coins.gd")
const Sums := preload("sums.gd")

const ID := "pawnbroker"
const AUDIT := "pawn_audit"
const COLLECT := "pawn_collect"
const SWEEP := "pawn_sweep"
const LUNGE := "pawn_lunge"
const DEBT := "pawn_debt"
## Under this share of health she shoulders the axe and no longer smiles (the "@2" clips). Looks only.
const GRIM := 0.5
## Metres from her feet: where the coins come out of the ground, and where she sends them off.
const COINS_LIE := Vector3(1.7, 0.2, -3.4)
const COINS_LEAVE := Vector3(1.5, 3.6, -3.4)
const MOST_DEBT := 5
## What a stack of debt costs in her coins (coins.gd VALUE).
const PRICE := 4
## The name of her scenes, for the hooks.
const SCENE := "pawnbroker"
## Seconds a scene may run over its time before the server ends it: the way there and back.
const LATE := 1.5
## Where the camera of the sum stands, from her feet: how far ahead of her and how high, and what it looks at. Metres
## for one of ordinary size.
const EYE := Vector2(8.6, 5.0)
const LOOK := Vector2(1.6, 6.5)
const FOV := 48.0
## Metres from her target she walks up to, for one of ordinary size, and how far ahead of a runner she heads, seconds.
const STANCE := 5.0
const CUT := 1.2
## Seconds of the fight before she calls the debts in for the first time.
## What the calling in of debts is worth on top once it is ready: it is her signature, so it is what she does next.
const SIGNATURE := 4.0
const FIRST_AUDIT := 20.0
## Seconds of the fight that make her sums a step harder.
const HARDER_EVERY := 60.0
## Coins that have to lie before she calls them in.
const FEWEST := 3
## Coins that come out of the ground round a blow of her axe, and how far beyond its circle they land, metres.
const CRATER_COINS := 3
const CRATER_FROM := 2.5
## A hero this near (for one of ordinary size) is at her legs.
const AT_HER_LEGS := 6.0
## A hero this fast round her or away from her, m/s, is circling or running.
const FAST := 4.0
## Seconds after an ability with a long cooldown that she takes a hero to be without it.
const SPENT := 2.0
const LONG := 4.0

var api: ModApi
var graph: Graph
var coins: Coins
## Scene id -> {"peer", "telegraph" (id of the attack), "slot", "gen", "answer": the id of the right choice, "said": what
## it reads, "picked"}: who is being asked (server).
var _asked: Dictionary = {}
## Player name -> stacks of debt on this planet (server): death and a lost connection do not pay it.
var _debts: Dictionary = {}
## Player name -> what they hold of her coins, at most PRICE (server).
var _purses: Dictionary = {}
## Enemy slot -> the second of the run her fight began.
var _born: Dictionary = {}
## Peer -> the second of the run they spent an ability.
var _spent: Dictionary = {}


func _init(p_api: ModApi) -> void:
	api = p_api
	graph = Graph.new(api)
	coins = Coins.new(api)
	coins.taken = _paid_in


func register() -> void:
	_hooks()
	_sounds()
	_marks()
	coins.register()
	PawnbrokerFx.register(api, coins)
	graph.register()
	api.effect({"id": DEBT, "color": Color(0.62, 0.07, 0.09), "priority": 4, "tint": 0.35, "coils": true, "duration": 36000.0,
		"max_stacks": MOST_DEBT, "stats": {"damage_pct": -10.0}, "health_regen_pct": -15.0})
	api.attack_shape({"id": "pawn_audit", "outline": _nowhere, "aim": _aim_audit, "strike": _ask_everybody, "hold": _wait})
	_attacks()
	_items()
	_pawnbroker()
	api.on("scene.choice", _answered)
	api.on("scene.ended", _reckoned)
	api.on("boss.spawned", _arrived)
	api.on("boss.choose", _choose)
	api.on("enemy.strike", _struck)
	api.on("projectile.end", _coin_fell)
	api.on("ability.used", _used)
	api.on("enemy.killed", func(ctx: Dictionary) -> void: _let_go(ctx.world, ctx.enemy))
	api.on("player.revived", func(ctx: Dictionary) -> void: _remind(ctx.world, ctx.player.id))
	api.on("player.joined", func(ctx: Dictionary) -> void: _remind(ctx.world, ctx.player.id))
	api.on("run.started", func(_ctx: Dictionary) -> void: _forget())
	api.on("level.changed", func(_ctx: Dictionary) -> void: _forget())
	api.receive_on_client("verdict", _on_verdict)
	api.receive_on_client("coin", _on_coin)


func _hooks() -> void:
	api.declare("pawnbroker.ask", "`world, player` (body reference), `enemy` (slot), `hardness` (0-2) and mutable `text` "
		+ "(translation key), `values` (for its {0}, {1}, ...), `choices` (Array of texts), `right` (index of the right one), "
		+ "`time` (seconds), `cancel`: the Pawnbroker is about to set a player a sum; ask something else, or nothing")


## What she leaves on the ground: her boots, the furrow of the axe she drags, the graphs she has plotted.
func _marks() -> void:
	api.ground_mark({"id": "pawn_track", "shape": "foot", "size": Vector2(1.1, 1.75), "color": Color(0.05, 0.047, 0.045, 0.92),
		"life": 60.0, "dry": 0.75, "stride": 2.4, "side": 1.04, "press": true, "count": 64})
	api.ground_mark({"id": "pawn_drag", "shape": "block", "size": Vector2(0.34, 0.85), "color": Color(0.05, 0.043, 0.038, 0.9),
		"life": 45.0, "dry": 0.8, "press": true, "count": 160})
	api.ground_mark({"id": "pawn_line", "shape": "block", "size": Vector2(0.5, 1.5), "color": Color(0.045, 0.04, 0.05, 0.92),
		"life": 22.0, "dry": 0.8, "press": true, "count": 240})


## Made by tools/sounds/make_sounds.py of the game's repository.
func _sounds() -> void:
	# [id, files, subtitle, volume, voices, how far it carries]
	for own: Array in [["call", 1, "CAPTION_PAWN_CALL", 0.0, 1, 200.0], ["warn_lunge", 3, "CAPTION_PAWN_WARN_LUNGE", 0.0, 2, 90.0],
			["warn_graph", 3, "CAPTION_PAWN_WARN_GRAPH", 0.0, 2, 110.0], ["graph", 3, "CAPTION_PAWN_GRAPH", 0.5, 3, 110.0],
			["warn_coins", 2, "CAPTION_PAWN_WARN_COINS", 2.0, 2, 112.0], ["coins", 3, "", -1.0, 3, 110.0], ["coin", 3, "", -4.0, 4, 70.0],
			["warn_audit", 1, "CAPTION_PAWN_WARN_AUDIT", 0.5, 1, 200.0], ["land", 3, "CAPTION_PAWN_LAND", 0.5, 3, 110.0],
			["stamp", 2, "CAPTION_PAWN_STAMP", 0.0, 2, 120.0], ["tap", 3, "", -5.0, 2, 70.0], ["notes", 3, "", -4.0, 3, 60.0],
			["paid", 1, "CAPTION_PAWN_PAID", -2.0, 2, 60.0], ["debt", 1, "CAPTION_PAWN_DEBT", 0.0, 2, 60.0],
			["drag", 3, "", -7.0, 2, 60.0], ["step", 3, "", -4.0, 3, 80.0], ["roar", 1, "CAPTION_PAWN_ROAR", 0.0, 1, 200.0],
			["death", 1, "", 0.0, 1, 180.0], ["warn_sweep", 3, "CAPTION_PAWN_WARN_SWEEP", 2.0, 2, 80.0, "drag"],
			["warn_collect", 1, "CAPTION_PAWN_WARN_COLLECT", 0.5, 1, 200.0, "call"]]:
		var files: Array = []
		for i in int(own[1]):
			# The warnings at the end of the list are sounds of hers told by another name.
			files.append("sounds/pawn_%s_%02d.wav" % [own[6] if own.size() > 6 else own[0], i + 1])
		var sound := {"id": "pawn_" + str(own[0]), "files": files, "volume_db": own[3], "pitch_random": 0.03,
			"max_voices": own[4], "min_interval": 0.06, "priority": 1, "max_distance": own[5]}
		if own[2] != "":
			sound.subtitle = own[2]
		api.sound(sound)


## Windups and recoveries are those of her clips (tools/blender/pawnbroker_anim.py). The damage is written without her
## own "damage_pct", but for the sliding graphs, which are cast in nobody's name.
func _attacks() -> void:
	# She comes down out of the sky, axe first, on a circle that grows with her. Her leap's does not: it must be run out of.
	api.enemy_attack({"id": "pawn_arrival", "anim": "arrival", "shape": "circle", "radius": 6.5, "damage": 22.0,
		"windup": 3.4, "recover": 2.2, "knock": 14.0, "knock_up": 8.0, "shove": true, "warn_sound": "pawn_call",
		"hit_sound": "pawn_land", "mark": "crater", "warn_view": PawnbrokerFx.falling, "strike_view": PawnbrokerFx.arrival})
	# Pressure: the axe swept round at whoever stands by her. Jumped over, or stepped out of behind her.
	api.enemy_attack({"id": SWEEP, "anim": "sweep", "shape": "cone", "reach": 6.5, "angle": 80.0, "height": 1.0, "damage": 22.0,
		"windup": 0.9, "recover": 1.0, "cooldown": 5.0, "max_range": 6.0, "knock": 12.0, "knock_up": 5.0, "shove": true,
		"warn_sound": "pawn_warn_sweep", "hit_sound": "pawn_land", "warn_view": PawnbrokerFx.sweep_gather,
		"strike_view": PawnbrokerFx.sweep})
	# Distance: she throws herself at whoever keeps off, and stands bent over her axe afterwards.
	api.enemy_attack({"id": LUNGE, "anim": "lunge", "shape": "leap", "radius": 5.0, "grows": false, "damage": 32.0,
		"windup": 1.3, "recover": 1.9, "cooldown": 7.0, "min_range": 8.0, "max_range": 60.0, "knock": 15.0, "knock_up": 7.5,
		"shove": true, "warn_sound": "pawn_warn_lunge", "hit_sound": "pawn_land", "mark": "crater",
		"warn_view": PawnbrokerFx.gather, "strike_view": PawnbrokerFx.lunge})
	# Ground: the graph of the sine to whoever is nearest, that of the cosine right after it, and then both slide.
	var plot := {"shape": Graph.SHAPE, "length": 52.0, "width": 1.7, "height": 1.0, "damage": 12.0, "knock": 5.0, "knock_up": 4.0,
		"moves": 0.5, "warn_sound": "pawn_warn_graph", "warn_view": PawnbrokerFx.plot, "strike_view": PawnbrokerFx.graph}
	api.enemy_attack(plot.merged({"id": "pawn_sine", "anim": "graph", "windup": 0.75, "recover": 0.6, "cooldown": 9.0,
		"min_range": 6.0, "max_range": 50.0, "values": {"fn": "sin", "amplitude": 5.0, "then": "pawn_cosine"}}))
	api.enemy_attack(plot.merged({"id": "pawn_cosine", "anim": "graph_back", "windup": 0.55, "recover": 0.7,
		"values": {"fn": "cos", "amplitude": 5.0}}))
	api.enemy_attack({"id": Graph.RUN, "shape": Graph.RUN, "length": 52.0, "width": 1.7, "damage": 10.0, "windup": 0.6,
		"duration": 3.5, "recover": 0.0, "warn_view": PawnbrokerFx.sliding})
	# Air: what is owed, and the interest growing on it, at everybody who is up or far off. What misses lies there.
	api.projectile({"id": "pawn_coin", "speed": 29.0, "gravity": 4.0, "radius": 0.42, "life": 6.0, "color": PawnbrokerFx.GOLD,
		"glow": 0.0, "hit_sound": "pawn_coin", "view": PawnbrokerFx.coin})
	api.enemy_attack({"id": "pawn_coins", "anim": "coins", "shape": "volley", "projectile": "pawn_coin", "salvos": [1, 2, 4],
		"duration": 0.9, "spread": 6.0, "pickup": COINS_LIE, "muzzle": COINS_LEAVE, "damage": 5.0, "windup": 1.1, "recover": 0.8,
		"cooldown": 8.0, "min_range": 9.0, "max_range": 70.0, "knock": 3.0, "knock_up": 2.0, "moves": 0.5,
		"warn_sound": "pawn_warn_coins", "hit_sound": "pawn_coins"})
	# Interest: what lies comes home, along a line from every coin to her.
	api.enemy_attack({"id": COLLECT, "anim": "collect", "shape": Coins.SHAPE, "grows": false, "damage": 14.0, "windup": 1.6,
		"recover": 0.8, "cooldown": 14.0, "max_range": 1000.0, "knock": 7.0, "knock_up": 4.0, "moves": 0.4,
		"warn_sound": "pawn_warn_collect", "hit_sound": "pawn_coins", "warn_view": PawnbrokerFx.collect,
		"strike_view": PawnbrokerFx.collected})
	# The signature: the debts are called in. `values.time`: seconds to answer the easiest sums, `values.less`: how many
	# fewer for each step harder. `duration`: the longest she waits. It reaches who flies too.
	api.enemy_attack({"id": AUDIT, "anim": "audit", "shape": "pawn_audit", "damage": 0.0, "windup": 2.0, "recover": 1.0,
		"duration": 20.0, "cooldown": 36.0, "max_range": 1000.0, "air": true, "warn_sound": "pawn_warn_audit",
		"hit_sound": "pawn_stamp", "values": {"time": 14.0, "less": 2.0}, "warn_view": PawnbrokerFx.audit})


func _items() -> void:
	var own := {"rarity": "yellow", "hidden": true}
	var item := func(d: Dictionary) -> void:
		d.merge(own)
		api.item(d)
	item.call({"id": "pawn_axe", "enemy_attacks": [LUNGE, SWEEP]})
	item.call({"id": "pawn_compasses", "enemy_attacks": ["pawn_sine"]})
	item.call({"id": "pawn_purse", "enemy_attacks": ["pawn_coins", COLLECT]})
	item.call({"id": "pawn_ledger", "enemy_attacks": [AUDIT]})


func _pawnbroker() -> void:
	api.enemy({
		"id": ID,
		"health": 3850.0,
		"speed": 2.7,
		"behavior": _walk,
		"attack_range": 5.0,
		"radius": 2.0,
		"height": 9.8,
		"stats": {"size_pct": 50.0, "damage_pct": 30.0},  # half as large again, her blows with her
		"cost": 0.0,
		"weight": 0.0,
		"gold": 200.0,
		"control_resist": 80.0,
		"color": Color(0.36, 0.33, 0.47),
		# tools/blender/pawnbroker.py, made as tall as `height`.
		"model": "models/pawnbroker.glb",
		"tracks": "pawn_track",
		"death_sound": "pawn_death",
		"death_view": PawnbrokerFx.dies,
		# Worn down she shoulders the axe and no longer smiles; nothing about the fight changes with it.
		"bearings": [GRIM],
		"charge": {"rest": [0.5, 1.3], "peak": 3.4},
		"boss": {
			# On the first planet either she comes or the Rotten Tree.
			"phases": [
				{"below": 1.0, "items": {"pawn_axe": 1, "pawn_compasses": 1, "pawn_purse": 1, "pawn_ledger": 1}},
			],
			"health_per_player": 0.8,
			"health_per_difficulty": 2.15,
			"health_difficulty_power": 1.3,
			# What she goes on with after an attack: she lands and sweeps, the swept one is plotted at, she scatters
			# coins and calls them in, and leaps after whoever got clear.
			"chains": {
				"pawn_lunge": ["pawn_sweep"],
				"pawn_sweep": ["pawn_sine"],
				"pawn_sine": ["pawn_coins"],
				"pawn_coins": ["pawn_collect", "pawn_lunge"],
				"pawn_collect": ["pawn_lunge"],
			},
			"nature": {"against": {
				"navij": {"pawn_sweep": 1.2, "pawn_sine": 1.1},
				"hex": {"pawn_lunge": 1.3, "pawn_sine": 1.2},
				"ruda": {"pawn_coins": 1.5, "pawn_sine": 0.7},
				"toll": {"pawn_sweep": 1.2, "pawn_collect": 1.2}}},
			"arrival": "pawn_arrival",
			"call": "pawn_call",
			"roar": "pawn_roar",
			"line_key": "ENEMY_PAWNBROKER_LINE",
			"director_rate": 0.25,
			"finale": "evacuation",
		},
	})


## She walks up to her target, heading off one who runs; all her blows are attacks shown before they land. While she
## plots or throws on the move she keeps looking where she began, so that the clip and the telegraph agree.
func _walk(turn: EnemyTurn) -> bool:
	var world := turn.world
	var striding := world.enemy_attacks.is_striding(turn.enemy)
	turn.facing = PlayerMotor.aim_dir(turn.yaw, 0.0) if striding else turn.to_target()
	if turn.distance <= STANCE * world.enemies.scale_of(turn.enemy):
		return true
	turn.direction = turn.way()
	if turn.target > 0 and turn.direction.dot(turn.to_target()) > 0.95:
		var cut := turn.target_position + world.enemy_attacks.velocity_of(turn.target) * CUT - turn.position
		cut.y = 0.0
		if cut.length() > 2.0:
			turn.direction = cut.normalized()
	return true


## What an attack of hers is worth against the hero it is meant for, on top of what the game's own head makes of it.
func _choose(ctx: Dictionary) -> void:
	if ctx.def_id != ID:
		return
	var world: World = ctx.world
	var slot: int = ctx.enemy
	var scores: Dictionary = ctx.scores
	if world.run_time - float(_born.get(slot, 0.0)) < FIRST_AUDIT:
		scores.erase(AUDIT)
	elif scores.has(AUDIT):
		scores[AUDIT] += SIGNATURE
	if coins.of(slot).size() < FEWEST:
		scores.erase(COLLECT)
	elif scores.has(COLLECT):
		# The more has grown on the ground, the sooner she wants it.
		scores[COLLECT] *= clampf(0.5 + 0.12 * coins.worth(slot), 0.5, 2.0)
	for id: String in scores:
		var peer := int(ctx.targets.get(id, 0))
		if world.players.has(peer):
			scores[id] *= _against(world, slot, peer, id)


func _against(world: World, slot: int, peer: int, id: String) -> float:
	var p: Player = world.players[peer]
	var e := world.enemies
	var from := e.pos[slot]
	var to := p.position - from
	var up := world.enemy_attacks.is_up(p.position)
	to.y = 0.0
	var far := to.length()
	var way := world.enemy_attacks.velocity_of(peer)
	way.y = 0.0
	var out := far > 0.1 and way.dot(to / far) > FAST
	var round_her := far > 0.1 and absf(way.cross(to / far).y) > FAST
	# One who hangs in the air: only what reaches up there is worth anything, the coins the most.
	if up:
		return 1.8 if id == "pawn_coins" else 1.0
	var worth := 1.0
	# One who hugs her legs.
	if far <= AT_HER_LEGS * e.scale_of(slot) and id == SWEEP:
		worth *= 1.8
	# One behind cover: go there, or plot along the ground, which runs on past it. A coin would hit the rock.
	if hidden(world, from + Vector3(0.0, e.height_of(slot) * 0.6, 0.0), p.position + Vector3(0.0, 1.2, 0.0)):
		worth *= 1.8 if id == LUNGE else 1.3 if id == "pawn_sine" else 0.4 if id == "pawn_coins" else 1.0
	if round_her and id == "pawn_sine":
		worth *= 1.6
	if out and id == LUNGE:
		worth *= 1.4
	# One who has just spent what would have got them away.
	if world.run_time - float(_spent.get(peer, -INF)) < SPENT and (id == LUNGE or id == SWEEP):
		worth *= 1.4
	return worth


## Whether the level stands between two points.
static func hidden(world: World, from: Vector3, to: Vector3) -> bool:
	var n := ceili(from.distance_to(to) / 1.5)
	for k in range(1, n):
		var q := from.lerp(to, float(k) / n)
		if world.level.height_at(q.x, q.z) > q.y:
			return true
	return false


func _used(ctx: Dictionary) -> void:
	var caster: Dictionary = ctx.caster
	var def: AbilityDef = Content.abilities.get(ctx.ability)
	if caster.kind == "player" and def and def.cooldown >= LONG:
		_spent[caster.id] = (ctx.world as World).run_time


# --- The coins ----------------------------------------------------------------


## She has come down: the first coins lie round where she landed.
func _arrived(ctx: Dictionary) -> void:
	if ctx.def_id != ID:
		return
	var world: World = ctx.world
	var slot: int = ctx.enemy
	_born[slot] = world.run_time
	_scatter(world, slot, world.enemies.pos[slot], 9.5 + CRATER_FROM, CRATER_COINS + 1)


## Her axe has come down out of a leap: coins come up round the crater.
func _struck(ctx: Dictionary) -> void:
	if ctx.attack != LUNGE or int(ctx.enemy) < 0 or ctx.telegraph.get("friendly", false):
		return
	var def: EnemyAttackDef = Content.enemy_attacks[LUNGE]
	_scatter(ctx.world, ctx.enemy, ctx.telegraph.points[0], def.radius + CRATER_FROM, CRATER_COINS)


func _scatter(world: World, slot: int, at: Vector3, away: float, count: int) -> void:
	var first := world.rng.randf() * TAU
	for i in count:
		coins.drop(world, slot, at + PlayerMotor.aim_dir(first + TAU * i / count, 0.0) * away)


## A coin she threw has come to the ground without finding anybody.
func _coin_fell(ctx: Dictionary) -> void:
	if ctx.projectile != "pawn_coin" or ctx.reason == "lost" or ctx.target.kind == "player":
		return
	var world: World = ctx.world
	var owner: Dictionary = ctx.owner
	if owner.get("kind", "") != "enemy" or not world.ref_alive(owner) or world.enemies.sides.is_ally(owner.id):
		return
	var at: Vector3 = ctx.position
	if at.y - world.level.height_at(at.x, at.z) <= 1.5:
		coins.drop(world, owner.id, at)


## A hero has taken a coin: it pays what they owe, and what is over waits in their purse for the next wrong answer.
func _paid_in(world: World, peer: int, value: int) -> void:
	var p: Player = world.players[peer]
	var held := int(_purses.get(p.player_name, 0))
	var purse := held + value
	var paid := 0
	while purse >= PRICE and int(_debts.get(p.player_name, 0)) > 0:
		purse -= PRICE
		_forgive(world, peer)
		paid += 1
	_purses[p.player_name] = mini(purse, PRICE)
	if paid == 0 and _purses[p.player_name] == held:
		return  # a full purse: nothing to say
	api.send_to_client(peer, "coin", {"paid": paid, "purse": _purses[p.player_name], "debt": int(_debts.get(p.player_name, 0))})


## One stack of debt less.
func _forgive(world: World, peer: int) -> void:
	var p: Player = world.players[peer]
	_debts[p.player_name] = maxi(int(_debts.get(p.player_name, 0)) - 1, 0)
	var e := Effects.index_of(DEBT)
	var s: Array = p.effects.get(e, [])
	if s.is_empty():
		return
	if int(s[1]) > 1:
		p.add_effect(e, 0.0, -1, 0.0, s[3])
	else:
		s[0] = 0.0  # it runs out on the next tick


# --- The audit ---------------------------------------------------------------


## It has no place on the ground: nobody can step out of it, so nothing is drawn in the danger colour.
static func _nowhere(_telegraph: Dictionary) -> Array:
	return []


## Tells the clients whom the notes fly to.
static func _aim_audit(world: World, t: Dictionary) -> void:
	var peers: Array = []
	if not t.get("friendly", false):
		for target: Array in world.alive_player_targets():
			peers.append(target[0])
	t.values.peers = peers


## Every living player gets a sum of their own.
func _ask_everybody(world: World, t: Dictionary, slot: int) -> void:
	if slot < 0 or t.get("friendly", false):
		return
	for target: Array in world.alive_player_targets():
		var hardness := hardness_of(world, slot, target[0])
		var seconds := maxf(float(t.values.get("time", 14.0)) - float(t.values.get("less", 0.0)) * hardness, 3.0)
		_ask(world, t, slot, target[0], hardness, seconds)


## Harder the longer the fight has lasted, and for one who is deep in debt.
func hardness_of(world: World, slot: int, peer: int) -> int:
	var age := world.run_time - float(_born.get(slot, world.run_time))
	var deep := 1 if int(_debts.get((world.players[peer] as Player).player_name, 0)) >= 2 else 0
	return clampi(int(age / HARDER_EVERY) + deep, 0, Sums.HARDEST)


func _ask(world: World, t: Dictionary, slot: int, peer: int, hardness: int, seconds: float) -> void:
	if _asked.values().any(func(a: Dictionary) -> bool: return a.peer == peer):
		return  # another one has them already
	var sum := Sums.make(world.rng, hardness)
	var choices: Array = Sums.offered(world.rng, sum).map(func(n: int) -> String: return str(n))
	var ctx := Hooks.emit("pawnbroker.ask", {"world": world, "player": {"kind": "player", "id": peer}, "enemy": slot,
		"hardness": hardness, "text": sum.text, "values": sum.values, "choices": choices,
		"right": choices.find(str(sum.answer)), "time": seconds, "cancel": false})
	if ctx.cancel or (ctx.choices as Array).is_empty():
		return
	var offered: Array = []
	for i in (ctx.choices as Array).size():
		offered.append({"id": "answer_%d" % i, "text": str(ctx.choices[i])})
	var time := maxf(float(ctx.time), 1.0)
	var id := world.play_scene([{"speaker": "ENEMY_PAWNBROKER", "text": str(ctx.text), "values": ctx.values, "choices": offered,
		"time": time, "camera": _view(world, slot), "move": 0.7, "ease": "out", "fov": FOV}], peer,
		{"id": SCENE, "skippable": false, "hide_hero": true})
	if id == 0:
		return
	var right := clampi(int(ctx.right), 0, offered.size() - 1)
	_asked[id] = {"peer": peer, "telegraph": t.id, "slot": slot, "gen": world.enemies.gen[slot], "answer": "answer_%d" % right,
		"said": offered[right].text, "picked": ""}
	world.after(time + LATE, func() -> void:
		if _asked.has(id):
			world.stop_scene(id))


## Face to face with her, from the height of those she bends down to; round to a side if something stands in the way.
static func _view(world: World, slot: int) -> Dictionary:
	var e := world.enemies
	var size := e.scale_of(slot) * Dials.of("enemy_size")
	var feet: Vector3 = e.pos[slot]
	var space := world.get_world_3d().direct_space_state if world.is_inside_tree() else null
	var out := {}
	for turned: float in [0.0, 0.35, -0.35, 0.7, -0.7]:
		var way := PlayerMotor.aim_dir(e.yaw[slot] + turned, 0.0)
		var at := feet + (way * EYE.x + Vector3.UP * EYE.y) * size
		at.y = maxf(at.y, world.level.height_at(at.x, at.z) + 1.0)
		var look := feet + (PlayerMotor.aim_dir(e.yaw[slot], 0.0) * LOOK.x + Vector3.UP * LOOK.y) * size
		if out.is_empty():
			out = {"at": at, "look": look}
		if space == null or space.intersect_ray(PhysicsRayQueryParameters3D.create(look, at, 1)).is_empty():
			return {"at": at, "look": look}
	return out


## She waits for as long as anybody of this audit has not answered.
func _wait(_world: World, t: Dictionary, _slot: int, _dt: float) -> bool:
	return _asked.values().any(func(a: Dictionary) -> bool: return a.telegraph == t.id)


func _answered(ctx: Dictionary) -> void:
	if _asked.has(ctx.scene):
		_asked[ctx.scene].picked = ctx.choice


## A scene is over: answered, out of time, or its watcher is gone. Only now does anything reach the player again
## (Scenes.shields).
func _reckoned(ctx: Dictionary) -> void:
	var asked: Dictionary = _asked.get(ctx.scene, {})
	if asked.is_empty():
		return
	_asked.erase(ctx.scene)
	var world: World = ctx.world
	var body := {"kind": "player", "id": asked.peer}
	if not world.players.has(asked.peer) or not world.ref_alive(body):
		return
	# She fell meanwhile, or the level is gone: nobody is left to owe to.
	var gone: bool = asked.get("forgiven", false) or world.run_over or world.enemies.alive[asked.slot] == 0 or world.enemies.gen[asked.slot] != asked.gen
	var right: bool = gone or asked.picked == asked.answer
	var p: Player = world.players[asked.peer]
	# What a hero holds of her coins pays a wrong answer before it is written down.
	var from_purse: bool = not right and int(_purses.get(p.player_name, 0)) >= PRICE
	if from_purse:
		_purses[p.player_name] = int(_purses[p.player_name]) - PRICE
	elif not right:
		_owe(world, asked.peer, 1, {"kind": "enemy", "id": asked.slot})
	world.push_event(["vfx", "pawn_paid" if right or from_purse else "pawn_debt", p.position, {"peer": asked.peer}])
	if not gone:
		api.send_to_client(asked.peer, "verdict", {"right": right, "answer": asked.said, "late": asked.picked == "",
			"purse": from_purse})


## The enemy in `slot` has fallen: whoever it still held goes free, and what it left on the ground goes with it.
func _let_go(world: World, slot: int) -> void:
	if _born.erase(slot):
		coins.clear(slot)
		graph.stop(world)
	for id: int in _asked.keys():
		if _asked.has(id) and _asked[id].slot == slot:
			_asked[id].forgiven = true
			world.stop_scene(id)


# --- The debt ----------------------------------------------------------------


func _owe(world: World, peer: int, stacks: int, to: Dictionary) -> void:
	var p: Player = world.players[peer]
	if Effects.apply(world, to, {"kind": "player", "id": peer}, DEBT, -1.0, 1.0, stacks):
		_debts[p.player_name] = Effects.stacks(world, {"kind": "player", "id": peer}, DEBT)


## Somebody is back, from the dead or into the match: they owe what they owed. Tried again while nothing can touch them.
func _remind(world: World, peer: int) -> void:
	var p: Player = world.players.get(peer)
	if p == null or not p.alive:
		return
	var body := {"kind": "player", "id": peer}
	var missing := int(_debts.get(p.player_name, 0)) - Effects.stacks(world, body, DEBT)
	if missing <= 0:
		return
	if world.ref_invulnerable(body):
		world.after(0.5, _remind.bind(world, peer))
	else:
		_owe(world, peer, missing, {"kind": "none", "id": 0})


func _forget() -> void:
	_asked.clear()
	_debts.clear()
	_purses.clear()
	_born.clear()
	_spent.clear()
	graph.forget()
	coins.forget()


## Client: what she says to the answer.
static func _on_verdict(ctx: Dictionary) -> void:
	var world: World = ctx.world
	if world == null or world.hud == null:
		return
	if ctx.data.right:
		world.hud.toast(TranslationServer.translate("PAWN_RIGHT"), UiStyle.spirit)
		Sfx.play("pawn_paid")
	elif ctx.data.get("purse", false):
		world.hud.toast(str(TranslationServer.translate("PAWN_FROM_PURSE")).format([ctx.data.answer]), UiStyle.spirit)
		Sfx.play("pawn_paid")
	else:
		world.hud.toast(str(TranslationServer.translate("PAWN_LATE" if ctx.data.late else "PAWN_WRONG")).format([ctx.data.answer]),
			Palette.DANGER)
		Sfx.play("pawn_debt")


## Client: what a coin of hers has done for whoever took it.
static func _on_coin(ctx: Dictionary) -> void:
	var world: World = ctx.world
	if world == null or world.hud == null:
		return
	if int(ctx.data.paid) > 0:
		world.hud.toast(str(TranslationServer.translate("PAWN_COIN_PAID")).format([ctx.data.debt]), UiStyle.spirit)
		Sfx.play("pawn_paid")
	else:
		world.hud.toast(str(TranslationServer.translate("PAWN_COIN_PURSE")).format([ctx.data.purse, PRICE]), UiStyle.spirit)
		Sfx.play("pawn_coin")
