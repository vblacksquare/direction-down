extends Node
## Teams of players on a real server-side World (ModApi.team, World.set_team, World.hostile): who hurts and heals whom,
## allies and shots by team, chains, items, revives and gold, "player.killed", "player.place", World.respawn, the winner
## of a run, and dealing players into teams. Also loads tools/tests/mods/example_arena and plays its rules. Exits with code 1 if
## a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/teams.gd

const DT := 1.0 / 30.0
const HOME := Vector3(0.0, 0.0, 20.0)
const A := {"kind": "player", "id": 1}
const B := {"kind": "player", "id": 2}
const C := {"kind": "player", "id": 3}
const NOBODY := {"kind": "none", "id": 0}

var _world: World
var _api: ModApi
var _a: Player
var _b: Player
var _c: Player
var _frames := 0
var _failed := 0
var _killed: Array = []
var _places: Array = []


func _ready() -> void:
	Mods.load_all("server")
	var info := ModInfo.new()
	info.id = "test"
	_api = ModApi.new(info)
	Mods._activate(ModInfo.from_file("res://tools/tests/mods/example_arena/mod.json"))
	_register()
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	Hooks.on("player.killed", func(ctx: Dictionary) -> void:
		_killed.append([ctx.player.id, ctx.attacker.id, ctx.tags.get("ally", -1) >= 0]))
	Hooks.on("player.place", func(ctx: Dictionary) -> void: _places.append([ctx.player.id, ctx.reason]))
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_flatten()
	GameModeDef.select("t_teams")
	_a = _world._create_player(1, "T1", false, HOME)
	_b = _world._create_player(2, "T2", false, HOME + Vector3(0.0, 0.0, -4.0))
	_c = _world._create_player(3, "T3", false, HOME + Vector3(3.0, 0.0, 0.0))
	_check_dealing()
	_check_hostile()
	_check_damage()
	_check_allies()
	_check_shots()
	_check_entities()
	_check_items()
	_check_helping()
	_check_kills()
	_check_respawn()
	_check_finish()
	_check_arena()
	print("[test] teams: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _register() -> void:
	var known := Mods.problems.size()
	_api.team({"id": "t_red", "color": "#ff0000", "mark": "triangle"})
	_api.team({"id": "t_blue", "color": Color.BLUE})
	_api.mode({"id": "t_teams", "teams": ["t_red", "t_blue"]})
	_api.enemy({"id": "t_brute", "health": 100.0, "speed": 5.0, "damage": 10.0, "attack_range": 2.0,
		"attack_cooldown": 0.5})
	_api.enemy({"id": "t_still", "health": 100.0, "speed": 0.0, "damage": 10.0, "attack_range": 2.0})
	_api.effect({"id": "t_boon", "buff": true, "duration": 5.0})
	_api.entity({"id": "t_post", "health": 100.0, "radius": 0.5, "height": 1.8})
	_api.projectile({"id": "t_bolt", "speed": 40.0, "radius": 0.2, "life": 2.0})
	_check("a team and a mode with teams", [Mods.problems.size(), Content.teams.has("t_red"),
		Content.teams.t_red.color, GameModeDef.new({"id": "x"}).teams], [known, true, Color.RED, []])
	_api.mode({"id": "t_typo", "teams": ["t_rde"]})
	_check("... a team nobody registered is told of",
		ModCheck.run([]).filter(func(line: String) -> bool: return "t_rde" in line).size(), 1)


func _check_dealing() -> void:
	var ids := ["t_red", "t_blue"]
	var rows := {1: {}, 2: {}, 3: {}, 4: {}}
	Teams.deal(ids, rows, true)
	_check("the server deals in turn", rows.values().map(func(r: Dictionary) -> String: return r.team),
		["t_red", "t_blue", "t_red", "t_blue"])
	rows.erase(2)
	rows.erase(4)
	Teams.deal(ids, rows, true)
	_check("... and evens out after people leave", rows.values().map(func(r: Dictionary) -> String: return r.team),
		["t_red", "t_blue"])
	var picked := {1: {"team": "t_red", "picked": true}, 2: {"team": "t_red", "picked": true}, 3: {}}
	Teams.deal(ids, picked, false)
	_check("who picked keeps their pick", picked.values().map(func(r: Dictionary) -> String: return r.team),
		["t_red", "t_red", "t_blue"])
	_check("no team, no teams", [_world.teams.active, _world.team_of(1), _world.team_members("t_red")], [false, "", []])
	_check("set_team", [_world.set_team(1, "t_red"), _world.set_team(2, "t_blue"), _world.set_team(3, "t_red"),
		_world.set_team(3, "nonsense"), _world.set_team(9, "t_red")], [true, true, true, false, false])
	_check("team_of and team_members", [_world.team_of(2), _world.team_members("t_red")], ["t_blue", [1, 3]])


func _check_hostile() -> void:
	for ff: bool in [false, true]:
		_world.friendly_fire = ff
		_check("hostile with friendly fire %s: teammates never, other teams always" % ("on" if ff else "off"),
			[_world.hostile(A, C), _world.hostile(A, B), _world.hostile(B, A), _world.hostile(A, A)],
			[false, true, true, false])
	_world.friendly_fire = false
	_world.set_team(3, "")
	_check("with no team, friendly fire decides", _world.hostile(A, C), false)
	_world.friendly_fire = true
	_check("... either way", _world.hostile(A, C), true)
	_world.friendly_fire = false
	_world.set_team(3, "t_red")


func _check_damage() -> void:
	_reset()
	_world.friendly_fire = true
	_check("a teammate is not hurt, friendly fire or not", Combat.deal(_world, A, C, 10.0, "pure", 0.0).is_empty(), true)
	_world.friendly_fire = false
	_check("another team is", [Combat.deal(_world, A, B, 10.0, "pure", 0.0).is_empty(), _b.hp], [false, 990.0])
	_check("a harmful effect the same way", [Effects.apply(_world, A, C, "stun"), Effects.apply(_world, A, B, "stun")],
		[false, true])
	_check("a buff reaches one's own alone", [Effects.apply(_world, A, B, "t_boon"), Effects.apply(_world, A, C, "t_boon")],
		[false, true])
	_b.hp = 10.0
	_c.hp = 10.0
	_world.ref_heal(B, 20.0, A)
	_world.ref_heal(C, 20.0, A)
	_check("... and so does a heal", [_b.hp, _c.hp], [10.0, 30.0])
	_check("a chain jumps through the other team, not one's own", _world.chain_bodies(A, _a.middle(), 10.0, 3), [B])


func _check_allies() -> void:
	_reset()
	var e := _world.enemies
	var red := _world.spawn_ally("t_still", HOME + Vector3(0.0, 0.0, -2.0), A)
	var blue := _world.spawn_ally("t_still", HOME + Vector3(0.0, 0.0, -10.0), B)
	_check("a minion belongs to its owner's team", [e.sides.team_id(red), e.sides.team_id(blue)], ["t_red", "t_blue"])
	_check("... is spared by that team alone", [e.sides.spared(red, 1), e.sides.spared(red, 3), e.sides.spared(red, 2),
		e.sides.spared(blue, 1)], [true, true, false, false])
	_check("... and hostile to the other", [_world.hostile(A, _body(red)), _world.hostile(A, _body(blue)),
		_world.hostile(_body(red), B), _world.hostile(_body(red), C), _world.hostile(_body(red), _body(blue))],
		[false, true, true, false, true])
	_check("damage follows", [Combat.deal(_world, A, _body(red), 10.0, "pure", 0.0).is_empty(),
		Combat.deal(_world, A, _body(blue), 10.0, "pure", 0.0).is_empty(),
		Combat.deal(_world, _body(red), C, 10.0, "pure", 0.0).is_empty(),
		Combat.deal(_world, _body(red), B, 10.0, "pure", 0.0).is_empty()], [true, false, true, false])
	_world.lag_comp.shooter = 1
	_check("a ray and a search of a player's ability pass their own team's minion",
		[e.nearest(_a.position, 20.0, 8), Array(_world.melee_targets(_a, 12.0, 180.0))], [PackedInt32Array([blue]), [blue]])
	_world.lag_comp.shooter = 0
	e.clear()
	var hunter := _world.spawn_ally("t_brute", HOME + Vector3(0.0, 0.0, -6.0), A)
	_b.position = HOME + Vector3(0.0, 0.0, -9.0)
	_steps(2.0)
	_check("a minion fights the other team's player", [e.sides.body(e.sides.pick[hunter]), _b.hp < 1000.0,
		_a.hp, _c.hp], [B, true, 1000.0, 1000.0])
	e.clear()
	red = _world.spawn_ally("t_brute", HOME + Vector3(20.0, 0.0, 0.0), A)
	blue = _world.spawn_ally("t_brute", HOME + Vector3(23.0, 0.0, 0.0), B)
	_steps(2.0)
	_check("minions of two teams fight", [e.hp[red] < 100.0, e.hp[blue] < 100.0], [true, true])


func _check_shots() -> void:
	_reset()
	var fly := func(shooter: Dictionary) -> void:
		_world.projectiles.spawn("t_bolt", shooter, HOME + Vector3(0.0, 0.9, -0.6), Vector3.FORWARD * 40.0, 10.0)
		for k in 30:
			_world.projectiles.step(DT)
	# The teammate stands in the way of the enemy.
	_c.position = HOME + Vector3(0.0, 0.0, -2.0)
	_b.position = HOME + Vector3(0.0, 0.0, -5.0)
	fly.call(A)
	_check("a shot flies past a teammate into the other team", [_c.hp, _b.hp < 1000.0], [1000.0, true])
	var shot := _world.shot_ray(A, _a.middle(), Vector3.FORWARD, 30.0)
	_check("... and so does a ray", shot.body, B)
	_reset()
	var mine := _world.spawn_ally("t_still", HOME + Vector3(8.0, 0.0, 0.0), A)
	var other := _world.spawn_ally("t_still", HOME + Vector3(8.0, 0.0, -4.0), B)
	var e := _world.enemies
	_c.position = e.pos[mine] + Vector3(0.0, 0.0, -2.0)
	_world.projectiles.spawn("t_bolt", _body(mine), e.pos[mine] + Vector3(0.0, 0.9, -0.6), Vector3.FORWARD * 40.0, 10.0)
	for k in 30:
		_world.projectiles.step(DT)
	_check("a minion's shot flies past its team into the other's minion", [_c.hp, e.hp[other]], [1000.0, 90.0])
	_reset()
	_b.position = HOME + Vector3(0.0, 0.0, -5.0)
	_check("a blast reaches the other team alone",
		_world.projectiles.explode(A, true, _b.position, 5.0, 10.0, "physical", 0.0), [B])


## An entity of the players is of its owner's team.
func _check_entities() -> void:
	for ff: bool in [false, true]:
		_reset()
		_world.friendly_fire = ff
		_b.position = HOME + Vector3(9.0, 0.0, 9.0)
		var word := " (friendly fire %s)" % ("on" if ff else "off")
		var red := _world.entities.spawn("t_post", HOME + Vector3(0.0, 0.0, -2.0), {"owner": A, "side": "players"})
		var blue := _world.entities.spawn("t_post", HOME + Vector3(0.0, 0.0, -5.0), {"owner": B, "side": "players"})
		var mine := Entities.ref(red)
		var other := Entities.ref(blue)
		_check("an entity belongs to its owner's team" + word, [_world.teams.of_body(mine), _world.teams.of_body(other)],
			["t_red", "t_blue"])
		_check("... and is hostile to the other" + word, [_world.hostile(C, mine), _world.hostile(C, other),
			_world.hostile(mine, C), _world.hostile(mine, B), _world.hostile(mine, other)],
			[false, true, false, true, true])
		_check("damage and harmful effects follow" + word, [Combat.deal(_world, C, mine, 10.0, "pure", 0.0).is_empty(),
			Combat.deal(_world, C, other, 10.0, "pure", 0.0).is_empty(),
			Combat.deal(_world, mine, C, 10.0, "pure", 0.0).is_empty(),
			Combat.deal(_world, mine, B, 10.0, "pure", 0.0).is_empty(),
			Effects.apply(_world, mine, C, "stun"), Effects.apply(_world, mine, B, "stun")],
			[true, false, true, false, false, true])
		_check("a ray passes one's own and stops at the other's" + word,
			_world.shot_ray(A, _a.middle(), Vector3.FORWARD, 30.0).body, other)
		_check("... and so does a blow" + word, _world.melee_bodies(_a, 12.0, 60.0).filter(
			func(b: Dictionary) -> bool: return b.kind == "entity"), [other])
		_check("... a blast" + word, _world.projectiles.explode(A, true, HOME + Vector3(0.0, 0.9, -3.5), 4.0, 0.0,
			"physical", 0.0).filter(func(b: Dictionary) -> bool: return b.kind == "entity"), [other])
		var before: float = _world.entities.info(red).health
		var theirs: float = _world.entities.info(blue).health
		_world.projectiles.spawn("t_bolt", A, HOME + Vector3(0.0, 0.9, -0.6), Vector3.FORWARD * 40.0, 10.0)
		for k in 30:
			_world.projectiles.step(DT)
		_check("... and a shot" + word, [_world.entities.info(red).health, _world.entities.info(blue).health < theirs],
			[before, true])
		_world.entities.remove(blue)
		_c.position = HOME + Vector3(0.0, 0.0, -4.0)
		_b.position = HOME + Vector3(0.0, 0.0, -7.0)
		_check("the entity's ray passes its team's players" + word,
			_world.shot_ray(mine, HOME + Vector3(0.0, 0.9, -2.6), Vector3.FORWARD, 30.0).body, B)
		_world.entities.clear(false)
	_world.friendly_fire = false
	_reset()
	var post := _world.entities.spawn("t_post", HOME + Vector3(20.0, 0.0, 0.0), {"owner": B, "side": "players"})
	_world.spawn_ally("t_brute", HOME + Vector3(23.0, 0.0, 0.0), A)
	_world.spawn_ally("t_brute", HOME + Vector3(17.0, 0.0, 0.0), B)
	_steps(2.0)
	_check("a minion attacks the other team's entity", _world.entities.info(post).get("health", 0.0) < 100.0, true)
	_killed.clear()
	Combat.deal(_world, Entities.ref(_world.entities.spawn("t_post", HOME, {"owner": A, "side": "players"})), B, 5000.0,
		"pure", 0.0)
	_check("an entity's kill is its owner's", _killed.map(func(k: Array) -> Array: return k.slice(0, 2)), [[2, 1]])
	# The items hear of it now, not in the next check.
	Hooks.emit("run.tick", {"world": _world, "delta": DT})
	_world.entities.clear(false)


func _check_items() -> void:
	_reset()
	var t := ItemTriggers.Trigger.new()
	t.world = _world
	t.owner = A
	var targets := t.foes(_a.position, 30.0, 8)
	_check("items look for foes among the other team", targets, [B])
	_api.item({"id": "t_trophy", "triggers": {"kill": func(t: ItemTriggers.Trigger) -> void:
		t.world.ref_heal(t.owner, 7.0, t.owner)}})
	_world.give_item(_a, "t_trophy")
	_world.give_item(_c, "t_trophy")
	_a.hp = 10.0
	_c.hp = 10.0
	Combat.deal(_world, A, B, 5000.0, "pure", 0.0)
	Hooks.emit("run.tick", {"world": _world, "delta": DT})
	_check("a player brought down sets off the killer's kill trigger alone", [_a.hp, _c.hp], [17.0, 10.0])


func _check_helping() -> void:
	_reset()
	_b.alive = false
	_c.alive = false
	_b.position = _a.position
	_c.position = _a.position
	_check("revives within a team", [Revival.in_reach(_a, _b), Revival.in_reach(_a, _c)], [false, true])
	_reset()
	var gold := [_a.gold, _b.gold, _c.gold]
	_world._share_gold(30.0, Vector3.INF, "t_red")
	_check("gold for the team that earned it", [_a.gold > gold[0], _b.gold - gold[1], _c.gold > gold[2]],
		[true, 0.0, true])
	_world.set_rule("team_gold", 0.0, "test")
	gold = [_a.gold, _b.gold, _c.gold]
	_world._share_gold(30.0, Vector3.INF, "t_red")
	_check("... for everybody where the rule says so", _b.gold > gold[1], true)
	_world.set_rule("team_gold", 1.0, "test")
	_world.give_item(_a, "t_trophy")
	_check("items are passed within the team", [_world.pass_item(_a, _b, "t_trophy"), _world.pass_item(_a, _c, "t_trophy")],
		[false, true])
	_check("pings and the team channel are seen by the team", [_world.teams.sees(1, 3), _world.teams.sees(1, 2)],
		[true, false])


func _check_kills() -> void:
	_reset()
	_killed.clear()
	Combat.deal(_world, A, B, 5000.0, "pure", 0.0)
	_check("player.killed names both", [_b.alive, _killed], [false, [[2, 1, false]]])
	_reset()
	_killed.clear()
	Combat.deal(_world, NOBODY, B, 5000.0, "pure", 0.0)
	_check("a death by the world is no kill", [_b.alive, _killed], [false, []])
	_reset()
	_killed.clear()
	var red := _world.spawn_ally("t_still", HOME + Vector3(8.0, 0.0, 0.0), A)
	Combat.deal(_world, _body(red), B, 5000.0, "pure", 0.0)
	_check("a minion's kill is its owner's", _killed, [[2, 1, true]])


func _check_respawn() -> void:
	_reset()
	Combat.deal(_world, A, B, 5000.0, "pure", 0.0)
	_places.clear()
	_check("respawn takes the fallen only", [_world.respawn(A, {"delay": 2.0}), _world.respawn(B, {"delay": 2.0})],
		[false, true])
	for k in 45:
		_world.respawns.step(DT)
	_check("... not before its time", _b.alive, false)
	for k in 20:
		_world.respawns.step(DT)
	_check("... then with a place asked for", [_b.alive, _places, _world.respawns.waiting()],
		[true, [[2, "respawn"]], false])
	_reset()
	var where := Vector3(30.0, 0.5, 5.0)
	var move := func(ctx: Dictionary) -> void:
		ctx.position = where
		ctx.yaw = 1.0
	Hooks.on("player.place", move)
	Combat.deal(_world, A, B, 5000.0, "pure", 0.0)
	_world.respawn(B, {"health": 0.5})
	Hooks.off("player.place", move)
	_check("player.place moves them", [_b.alive, _b.position.distance_to(where) < 0.1, _b.yaw], [true, true, 1.0])
	_check("... with the health asked for", is_equal_approx(_b.hp, _b.stats.max_health * 0.5), true)
	_reset()
	for p: Player in [_a, _c]:
		Combat.deal(_world, B, _ref(p), 5000.0, "pure", 0.0)
		_world.respawn(_ref(p), {"delay": 3.0})
	Combat.deal(_world, NOBODY, B, 5000.0, "pure", 0.0)
	_check("a run does not end while somebody is coming back", _world.run_over, false)
	_world.respawns.clear()


func _check_finish() -> void:
	_reset()
	var ending: Array = []
	var seen := func(ctx: Dictionary) -> void: ending.append([ctx.won, ctx.team, ctx.winners])
	Hooks.on("run.ended", seen)
	_world.finish_run(true, "t_blue")
	Hooks.off("run.ended", seen)
	_check("a run won by one team", [_world.run_over, ending], [true, [[true, "t_blue", [2]]]])
	var summary: Dictionary = _world.run_summary
	_check("the summary says who, the winners first", [summary.winner_team, summary.winners,
		summary.players.map(func(r: Dictionary) -> String: return r.team)], ["t_blue", [2], ["t_blue", "t_red", "t_red"]])
	_check("only the winners are told they won", [_world._summary_for(2).won, _world._summary_for(1).won], [true, false])
	_world._reset_run(false)
	_check("a new run deals the teams anew", [_world.team_of(1) != "", _world.team_members("t_red").size()
		+ _world.team_members("t_blue").size()], [true, 3])
	_check("... evenly", absi(_world.team_members("t_red").size() - _world.team_members("t_blue").size()), 1)


## The example mod: two teams, respawns at their own ends, first to the score of the lobby wins.
func _check_arena() -> void:
	GameModeDef.select("example_arena")
	ModSettings.set_by_mod("example_arena.score_to_win", 2.0, true)
	_world._reset_run(false)
	_check("the arena deals its teams", [_world.team_of(1), _world.team_of(2), _world.team_of(3)],
		["example_arena_red", "example_arena_blue", "example_arena_red"])
	Hooks.emit("run.started", {"world": _world})
	_world.set_team(3, "example_arena_blue")
	_a.hp = 1000.0
	Combat.deal(_world, A, B, 1e9, "pure", 0.0)
	_check("a kill counts and the fallen are on their way", [_world.objectives.list.example_arena_score.values,
		_world.respawns.waiting()], [[1, 0, 2], true])
	for k in 160:
		_world.respawns.step(DT)
	var half := _world.level.map_half
	_check("... back after five seconds at their own end", [_b.alive, _b.position.x > half * 0.3], [true, true])
	Combat.deal(_world, B, A, 1e9, "pure", 0.0)
	for k in 160:
		_world.respawns.step(DT)
	_check("the other team at the other end", [_a.alive, _a.position.x < -half * 0.3], [true, true])
	Combat.deal(_world, A, B, 1e9, "pure", 0.0)
	_check("the first to the score wins", [_world.run_over, _world.run_summary.get("winner_team")],
		[true, "example_arena_red"])


# --- Helpers -------------------------------------------------------------------

func _reset() -> void:
	_world.enemies.clear()
	_world.projectiles.clear()
	var places := [HOME, HOME + Vector3(0.0, 0.0, -4.0), HOME + Vector3(3.0, 0.0, 0.0)]
	var i := 0
	for p: Player in [_a, _b, _c]:
		if not p.alive:
			p.alive = true
		p.position = places[i]
		p.hp = 1000.0
		i += 1


func _ref(p: Player) -> Dictionary:
	return {"kind": "player", "id": p.peer_id}


func _body(slot: int) -> Dictionary:
	return {"kind": "enemy", "id": slot}


func _steps(seconds: float) -> void:
	for k in int(seconds / DT):
		_world.enemies.step(DT)


func _flatten() -> void:
	var level := _world.level
	for z in range(-70, 60):
		for x in range(-20, 31):
			var cx := floori((x + level.outer_half) / Level.HCELL)
			var cz := floori((z + level.outer_half) / Level.HCELL)
			var k := cz * level._hsize + cx
			if k >= 0 and k < level.heights.size():
				level.heights[k] = 0.0


func _check(name: String, got: Variant, expected: Variant) -> void:
	if str(got) == str(expected):
		print("[test] %s: ok" % name)
	else:
		_failed += 1
		print("[test] %s: FAILED, got %s, expected %s" % [name, got, expected])
