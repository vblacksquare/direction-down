extends RefCounted
## The Pawnbroker (Процентщица), who waits on the first planet beside the Rotten Tree: an old moneylender with an axe that
## has a percent sign cut through it and a bouquet of hydrangeas she never puts down. Her attacks, the items that carry
## them, the enemy itself and the curse she leaves. Her model is made by tools/blender/pawnbroker.py of the game's
## repository, her visuals are fx.gd, the sums she sets sums.gd.
##
## Near by she has one blow, a leap at whoever is nearest, axe first. From afar she plots two graphs over the ground, y
## = sin x and y = cos x (graph.gd). At those who are up in the air she knocks coins out of the ground with her axe:
## one, then two, then four, the interest on it. And she calls the debts in: every player, wherever they are, is seized
## by her promissory notes and set a sum of their own (a scene, World.play_scene). Whoever answers right is free at
## once, while she still stands and waits for the others. A wrong answer or none is a stack of "pawn_debt", which lowers
## damage and the health that comes back until the planet is left behind, through death too. Her fall frees whoever is
## still held.
## Under half her health she is out of patience: faster, with harder sums.
## Numbers are placeholders until balancing; tools/tests/perf/boss_balance.gd measures them against the other bosses.
##
## Other mods: the hook "pawnbroker.ask" may set other questions; the attack's `values` are the seconds to answer.

const PawnbrokerFx := preload("fx.gd")
const Graph := preload("graph.gd")
const Sums := preload("sums.gd")

const ID := "pawnbroker"
const AUDIT := "pawn_audit"
const DEBT := "pawn_debt"
## Share of her health where she loses patience; the model's bearing too.
const SECOND := 0.5
## Metres from her feet: where the coins come out of the ground, and where she sends them off.
const COINS_LIE := Vector3(1.7, 0.2, -3.4)
const COINS_LEAVE := Vector3(1.5, 3.6, -3.4)
const MOST_DEBT := 5
## The name of her scenes, for the hooks.
const SCENE := "pawnbroker"
## Seconds a scene may run over its time before the server ends it: the way there and back.
const LATE := 1.5
## Where the camera of the sum stands, from her feet: how far ahead of her and how high, and what it looks at. Metres
## for one of ordinary size.
const EYE := Vector2(8.6, 5.0)
const LOOK := Vector2(1.6, 6.5)
const FOV := 48.0

var api: ModApi
var graph: Graph
## Scene id -> {"peer", "telegraph" (id of the attack), "slot", "gen", "answer": the id of the right choice, "said": what
## it reads, "picked"}: who is being asked (server).
var _asked: Dictionary = {}
## Player name -> stacks of debt on this planet (server): death and a lost connection do not pay it.
var _debts: Dictionary = {}
## Enemy slot -> [generation, how often it has called the debts in].
var _rounds: Dictionary = {}


func _init(p_api: ModApi) -> void:
	api = p_api
	graph = Graph.new(api)


func register() -> void:
	_hooks()
	_sounds()
	_marks()
	PawnbrokerFx.register(api)
	graph.register()
	api.effect({"id": DEBT, "color": Color(0.62, 0.07, 0.09), "priority": 4, "tint": 0.35, "coils": true, "duration": 36000.0,
		"max_stacks": MOST_DEBT, "stats": {"damage_pct": -10.0}, "health_regen_pct": -15.0})
	api.attack_shape({"id": "pawn_audit", "outline": _nowhere, "aim": _aim_audit, "strike": _ask_everybody, "hold": _wait})
	_attacks()
	_items()
	_pawnbroker()
	api.on("scene.choice", _answered)
	api.on("scene.ended", _reckoned)
	api.on("enemy.killed", func(ctx: Dictionary) -> void: _let_go(ctx.world, ctx.enemy))
	api.on("player.revived", func(ctx: Dictionary) -> void: _remind(ctx.world, ctx.player.id))
	api.on("player.joined", func(ctx: Dictionary) -> void: _remind(ctx.world, ctx.player.id))
	api.on("run.started", func(_ctx: Dictionary) -> void: _forget())
	api.on("level.changed", func(_ctx: Dictionary) -> void: _forget())
	api.receive_on_client("verdict", _on_verdict)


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
			["death", 1, "", 0.0, 1, 180.0]]:
		var files: Array = []
		for i in int(own[1]):
			files.append("sounds/pawn_%s_%02d.wav" % [own[0], i + 1])
		var sound := {"id": "pawn_" + str(own[0]), "files": files, "volume_db": own[3], "pitch_random": 0.03,
			"max_voices": own[4], "min_interval": 0.06, "priority": 1, "max_distance": own[5]}
		if own[2] != "":
			sound.subtitle = own[2]
		api.sound(sound)


## Windups and recoveries are those of her clips (tools/blender/pawnbroker_anim.py).
func _attacks() -> void:
	# She comes down out of the sky, axe first.
	api.enemy_attack({"id": "pawn_arrival", "anim": "arrival", "shape": "circle", "radius": 6.5, "damage": 22.0, "windup": 3.4,
		"recover": 2.2, "knock": 14.0, "knock_up": 8.0, "shove": true, "warn_sound": "pawn_call", "hit_sound": "pawn_land",
		"mark": "crater", "warn_view": PawnbrokerFx.falling, "strike_view": PawnbrokerFx.arrival})
	# Her blow: she throws herself at the nearest one, who has only the windup to run out of the circle: 5 m, which is what
	# this grows to with her body.
	api.enemy_attack({"id": "pawn_lunge", "anim": "lunge", "shape": "leap", "radius": 3.3, "damage": 36.0, "windup": 1.3,
		"recover": 0.9, "cooldown": 3.8, "max_range": 60.0, "knock": 15.0, "knock_up": 7.5, "shove": true,
		"warn_sound": "pawn_warn_lunge", "hit_sound": "pawn_land", "mark": "crater", "warn_view": PawnbrokerFx.gather,
		"strike_view": PawnbrokerFx.lunge})
	# From afar, and quick: the graph of the sine to whoever is nearest, and that of the cosine right after it.
	var plot := {"shape": Graph.SHAPE, "length": 52.0, "width": 1.7, "height": 1.0, "damage": 17.0, "knock": 5.0, "knock_up": 4.0,
		"warn_sound": "pawn_warn_graph", "warn_view": PawnbrokerFx.plot, "strike_view": PawnbrokerFx.graph}
	api.enemy_attack(plot.merged({"id": "pawn_sine", "anim": "graph", "windup": 0.75, "recover": 0.6, "cooldown": 5.0,
		"min_range": 9.0, "max_range": 50.0, "values": {"fn": "sin", "amplitude": 5.0, "then": "pawn_cosine"}}))
	api.enemy_attack(plot.merged({"id": "pawn_cosine", "anim": "graph_back", "windup": 0.55, "recover": 0.7,
		"values": {"fn": "cos", "amplitude": 5.0}}))
	# At whoever is up in the air, or far off: what is owed, and the interest growing on it. Thrown ahead of one who moves.
	api.projectile({"id": "pawn_coin", "speed": 29.0, "gravity": 4.0, "radius": 0.42, "life": 6.0, "color": PawnbrokerFx.GOLD,
		"glow": 0.0, "hit_sound": "pawn_coin", "view": PawnbrokerFx.coin})
	api.enemy_attack({"id": "pawn_coins", "anim": "coins", "shape": "volley", "projectile": "pawn_coin", "salvos": [1, 2, 4],
		"duration": 0.9, "spread": 6.0, "pickup": COINS_LIE, "muzzle": COINS_LEAVE, "damage": 11.0, "windup": 1.1, "recover": 0.8,
		"cooldown": 6.0, "min_range": 9.0, "max_range": 70.0, "knock": 3.0, "knock_up": 2.0, "warn_sound": "pawn_warn_coins",
		"hit_sound": "pawn_coins"})
	# The debts are called in. `values.time`: seconds to answer the easiest sums, `values.less`: how many fewer for each
	# step harder. `duration`: the longest she waits.
	api.enemy_attack({"id": AUDIT, "anim": "audit", "shape": "pawn_audit", "damage": 0.0, "windup": 2.0, "recover": 1.0,
		"duration": 20.0, "cooldown": 34.0, "max_range": 1000.0, "warn_sound": "pawn_warn_audit", "hit_sound": "pawn_stamp",
		"values": {"time": 16.0, "less": 2.0}, "warn_view": PawnbrokerFx.audit})


func _items() -> void:
	var own := {"rarity": "yellow", "hidden": true}
	var item := func(d: Dictionary) -> void:
		d.merge(own)
		api.item(d)
	item.call({"id": "pawn_axe", "enemy_attacks": ["pawn_lunge"]})
	item.call({"id": "pawn_compasses", "enemy_attacks": ["pawn_sine"]})
	item.call({"id": "pawn_purse", "enemy_attacks": ["pawn_coins"]})
	item.call({"id": "pawn_ledger", "enemy_attacks": [AUDIT]})
	item.call({"id": "pawn_interest", "stats": {"attack_speed_pct": 35.0, "move_speed_pct": 25.0}})


func _pawnbroker() -> void:
	api.enemy({
		"id": ID,
		"health": 4500.0,
		"speed": 2.7,
		"behavior": _walk,
		"attack_range": 5.0,
		"radius": 2.0,
		"height": 9.8,
		"stats": {"size_pct": 50.0},  # half as large again, her blows with her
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
		# Out of patience she shoulders the axe and no longer smiles (the "@2" clips).
		"bearings": [SECOND],
		"charge": {"rest": [0.5, 1.3], "peak": 3.4},
		"boss": {
			# On the first planet either she comes or the Rotten Tree.
			"phases": [
				{"below": 1.0, "items": {"pawn_axe": 1, "pawn_compasses": 1, "pawn_purse": 1, "pawn_ledger": 1},
					"name_key": "PHASE_PAWN_LOAN"},
				{"below": SECOND, "items": {"pawn_interest": 1}, "name_key": "PHASE_PAWN_OVERDUE"},
			],
			"health_per_player": 0.8,
			"health_per_difficulty": 1.5,
			"health_difficulty_power": 1.3,
			# What it goes on with after an attack (BossMind).
			"chains": {
				"pawn_lunge": ["pawn_sine"],
				"pawn_coins": ["pawn_lunge"],
			},
			"arrival": "pawn_arrival",
			"call": "pawn_call",
			"roar": "pawn_roar",
			"line_key": "ENEMY_PAWNBROKER_LINE",
			"director_rate": 0.25,
			"finale": "evacuation",
		},
	})


## She only walks up to her target: all her blows are attacks shown before they land.
static func _walk(turn: EnemyTurn) -> bool:
	turn.facing = turn.to_target()
	if turn.distance > turn.world.enemies.attack_range_of(turn.enemy):
		turn.direction = turn.way()
	return true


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
	var hardness := _hardness(world, slot)
	var seconds := maxf(float(t.values.get("time", 16.0)) - float(t.values.get("less", 0.0)) * hardness, 3.0)
	for target: Array in world.alive_player_targets():
		_ask(world, t, slot, target[0], hardness, seconds)


## Harder when she is out of patience, and with every second time she asks.
func _hardness(world: World, slot: int) -> int:
	var gen := int(world.enemies.gen[slot])
	var so_far: Array = _rounds.get(slot, [gen, 0])
	if so_far[0] != gen:
		so_far = [gen, 0]
	_rounds[slot] = [gen, int(so_far[1]) + 1]
	var fight: Dictionary = world.boss_fight.fight(world.boss_fight.fight_of(slot))
	@warning_ignore("integer_division")
	return clampi(int(fight.get("phase", 1)) - 1 + int(so_far[1]) / 2, 0, Sums.HARDEST)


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
	if not right:
		_owe(world, asked.peer, 1, {"kind": "enemy", "id": asked.slot})
	world.push_event(["vfx", "pawn_paid" if right else "pawn_debt", (world.players[asked.peer] as Player).position,
		{"peer": asked.peer}])
	if not gone:
		api.send_to_client(asked.peer, "verdict", {"right": right, "answer": asked.said, "late": asked.picked == ""})


## The enemy in `slot` has fallen: whoever it still held goes free.
func _let_go(world: World, slot: int) -> void:
	_rounds.erase(slot)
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
	_rounds.clear()


## Client: what she says to the answer.
static func _on_verdict(ctx: Dictionary) -> void:
	var world: World = ctx.world
	if world == null or world.hud == null:
		return
	if ctx.data.right:
		world.hud.toast(TranslationServer.translate("PAWN_RIGHT"), UiStyle.spirit)
		Sfx.play("pawn_paid")
	else:
		world.hud.toast(str(TranslationServer.translate("PAWN_LATE" if ctx.data.late else "PAWN_WRONG")).format([ctx.data.answer]),
			Palette.DANGER)
		Sfx.play("pawn_debt")
