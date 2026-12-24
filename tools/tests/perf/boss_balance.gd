extends Node
## One boss fight, played by simple bots on a server World ticked by hand: how long the boss lasts, what it does to
## them and what its server tick costs. The game's bosses are all played by the same bots with the same things, so
## their numbers can be compared. The bots keep their distance, use every attack in reach and get out of telegraphs
## after a reaction time, missing some of them: they measure one boss against another, not what a person would feel.
## They cannot die: their health is made whole every tick, and everything taken is counted.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/perf/boss_balance.gd
##     --boss=rotten_treant|drowned_keeper|guardian --players=N --seed=S [--minute=10] [--reaction=0.45] [--missed=0.2]
##     [--range=10]
## Prints one line: [balance] boss=... players=... seed=... ttk=... taken=... per_player_minute=... hits=... by=...

const LIMIT := 900.0
## What a player has by the second planet: a mix of the base pack's cards.
const GEAR := {"power_cell": 4, "reflex_booster": 3, "targeting_module": 2, "vitality_gel": 2, "armor_plate": 2,
	"nanobots": 2, "leg_servos": 2, "overload_coil": 1, "leech_filter": 1, "star_reactor": 1}

var _world: World
var _players: Array[Player] = []
var _frames := 0
var _boss_id := "drowned_keeper"
var _count := 1
var _seed := 1
var _minute := 10.0
## Seconds before a bot answers a telegraph, the share of them it does not notice, and how far it keeps from the boss.
var _reaction := 0.45
var _missed := 0.2
var _range := 10.0
var _rng := RandomNumberGenerator.new()
var _taken := 0.0
var _hits := 0
var _by: Dictionary = {}  # attack or source -> damage
var _noticed: Array[Dictionary] = []  # per bot: telegraph id -> [age, noticed]


func _ready() -> void:
	_boss_id = _arg("boss", _boss_id)
	_count = int(_arg("players", "1"))
	_seed = int(_arg("seed", "1"))
	_minute = float(_arg("minute", "10"))
	_reaction = float(_arg("reaction", "0.45"))
	_missed = float(_arg("missed", "0.2"))
	_range = float(_arg("range", "10"))
	_rng.seed = _seed * 977 + _count
	Mods.load_all("server")
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	if _boss_id == "drowned_keeper":
		Hooks.on("level.choose", func(ctx: Dictionary) -> void: ctx.planet = "ashen_coast")
	Hooks.on("boss.activate", func(ctx: Dictionary) -> void: ctx.def_id = _boss_id)
	Hooks.on("damage.after", func(ctx: Dictionary) -> void:
		if ctx.target.get("kind", "") == "player":
			_taken += ctx.amount
			_hits += 1
			var what := str(ctx.tags.get("enemy_attack", ctx.tags.get("source", "other")))
			_by[what] = int(_by.get(what, 0)) + roundi(ctx.amount))
	_world = World.new()
	add_child(_world)
	_world.setup_server(_seed)
	_world.set_physics_process(false)
	_world.set_process(false)


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.get_slice("=", 1)
	return fallback


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames == 3:
		set_physics_process(false)
		_run()


func _run() -> void:
	seed(_seed * 31 + _count)
	_world.rng.seed = _seed * 131
	for i in _count:
		var p := _world._join_player(i + 1, "B%d" % i, "")
		p.set_process(false)
		p.set_physics_process(false)
		for item: String in GEAR:
			_world.give_item(p, item, GEAR[item])
		p.hp = p.stats.max_health
		_players.append(p)
		_noticed.append({})
	_world.run_time = _minute * 60.0
	var fight := _world.boss_fight
	var at := fight.point()
	for i in _count:
		var spot := at + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / _count) * 2.5
		spot.y = _world.level.height_at(spot.x, spot.z)
		_players[i].teleport(spot)
	_tick()
	if not fight.try_activate(_players[0]):
		print("[balance] could not wake the boss")
		get_tree().quit(1)
		return
	var waited := 0
	while fight.stage != "fight" and waited < 1200:
		_tick()
		waited += 1
	_taken = 0.0
	_hits = 0
	_by.clear()
	var health := _world.enemies.max_hp[fight.slot]
	var ticks: PackedFloat32Array = []
	var seconds := 0.0
	var phases: Array = []
	var phase := 1
	var carried := 0.0
	while fight.stage == "fight" and seconds < LIMIT:
		for i in _count:
			_think(i, NetConst.PHYS_DT)
		var started := Time.get_ticks_usec()
		_tick()
		ticks.append((Time.get_ticks_usec() - started) / 1000.0)
		seconds += NetConst.PHYS_DT
		if fight.phase > phase:
			phase = fight.phase
			phases.append(snappedf(seconds, 1.0))
	ticks.sort()
	var mean := 0.0
	for t in ticks:
		mean += t
	mean /= maxi(ticks.size(), 1)
	print("[balance] boss=%s players=%d seed=%d difficulty=%.2f health=%.0f ttk=%.1f killed=%s taken=%.0f per_player_minute=%.0f hits=%d phases_at=%s tick_mean=%.3f tick_p99=%.3f by=%s" % [
		_boss_id, _count, _seed, _world.difficulty, health, seconds, fight.stage != "fight", _taken,
		_taken / _count / maxf(seconds / 60.0, 0.01), _hits, phases, mean,
		ticks[int(ticks.size() * 0.99)] if not ticks.is_empty() else 0.0,
		JSON.stringify(_by).replace(" ", "")])
	get_tree().quit()


func _tick() -> void:
	_world._server_tick(NetConst.PHYS_DT)
	for p in _players:
		p.alive = true
		p.hp = p.stats.max_health


## One bot's input for this tick.
func _think(i: int, delta: float) -> void:
	var p := _players[i]
	var e := _world.enemies
	var slot := _world.boss_fight.slot
	var def: EnemyDef = Content.enemies[_boss_id]
	var feet := p.position
	var boss: Vector3 = e.pos[slot]
	var aim_from := PlayerMotor.aim_origin(feet, p.yaw, p.size_scale())
	var aim_at := boss + Vector3(0.0, def.height * 0.35, 0.0)
	var d := aim_at - aim_from
	var yaw := PlayerMotor.yaw_to(aim_from, aim_at)
	var pitch := atan2(d.y, Vector2(d.x, d.z).length())
	var dist := feet.distance_to(boss)

	# What it has noticed of the attacks under way.
	var threats: Array = []
	var jump := false
	var soonest := INF
	var seen := _noticed[i]
	for c: Dictionary in _world.enemy_attacks.casts:
		var id: int = c.telegraph.id
		if not seen.has(id):
			seen[id] = [0.0, _rng.randf() >= _missed]
		seen[id][0] += delta
		if not seen[id][1] or seen[id][0] < _reaction:
			continue
		match c.def.shape:
			"beams":
				if _beam_due(c, feet):
					jump = true
			"wave":
				if c.time <= 0.0:
					var radius := EnemyAttacks.wave_radius(c.telegraph, float(c.telegraph.active) - float(c.left))
					var away := Vector2(feet.x - c.telegraph.points[0].x, feet.z - c.telegraph.points[0].z).length()
					if away - radius > 0.0 and away - radius < 2.0:
						jump = true
			"vines", "summon":
				pass
			_:
				if c.time > 0.0:
					threats.append(c)
					soonest = minf(soonest, c.time)

	var move := Vector3.ZERO
	var dash := false
	if _struck(threats, feet):
		var escape := _escape(threats, feet)
		move = (escape - feet) * Vector3(1.0, 0.0, 1.0)
		var left := move.length()
		if left > 7.0 * soonest * 0.8:
			dash = true
		if soonest < 0.3:
			jump = true
	else:
		# Keeps its distance, circling; each its own way round.
		var out := (feet - boss) * Vector3(1.0, 0.0, 1.0)
		var away := out.length()
		out = out.normalized() if away > 0.1 else Vector3.FORWARD
		var round_it := out.cross(Vector3.UP) * (1.0 if i % 2 == 0 else -1.0)
		move = round_it * 0.6 + out * clampf((_range - away) / 4.0, -1.0, 1.0)

	var buttons := NetConst.BTN_SPRINT
	if jump and bool(p.motor["grounded"]):
		buttons |= NetConst.BTN_JUMP
	var pressed: Array = []
	for id: String in p.ability_state:
		var ability: AbilityDef = Content.abilities[id]
		if id == "dash":
			if dash:
				pressed.append(Abilities.index_of(id))
			continue
		var full := ability.weapon != null and ability.weapon.charge_time > 0.0 \
			and float(p.ability_state[id][WeaponDef.GAUGE]) >= 1.0
		if ability.reach > 0.0 and dist - def.radius <= ability.reach and not full:
			pressed.append(Abilities.index_of(id))
	var mv := Vector2.ZERO
	if move.length() > 0.05:
		var local := Basis(Vector3.UP, yaw).inverse() * move.normalized()
		mv = Vector2(local.x, local.z)
	p.receive_input([[p.last_received_seq + 1, mv.x, mv.y, yaw, pitch, buttons, pressed, _world.tick]])


## Whether a body at `feet` would be caught by one of these.
func _struck(threats: Array, feet: Vector3) -> bool:
	for c: Dictionary in threats:
		if _world.enemy_attacks._inside(c.def, c.telegraph, feet, 0.8):
			return true
	return false


## The nearest place round `feet` that none of these would catch.
func _escape(threats: Array, feet: Vector3) -> Vector3:
	var best := feet
	var best_d := INF
	var candidates: Array = []
	for c: Dictionary in threats:
		for safe: Array in c.telegraph.get("safe", []):
			candidates.append(safe[0])
	for far: float in [2.0, 3.5, 5.0, 7.0, 10.0, 14.0]:
		for k in 16:
			candidates.append(feet + Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 16.0) * far)
	for spot: Vector3 in candidates:
		spot = _world.level.clamp_inside(spot)
		spot.y = _world.level.height_at(spot.x, spot.z)
		var away := feet.distance_to(spot)
		if away < best_d and not _struck(threats, spot):
			best = spot
			best_d = away
	return best


## Whether a beam of this cast will sweep `feet` within the next quarter of a second.
func _beam_due(c: Dictionary, feet: Vector3) -> bool:
	if c.time > 0.0:
		return false
	var t: Dictionary = c.telegraph
	var d := Vector2(feet.x - t.points[0].x, feet.z - t.points[0].z)
	if d.length() > float(t.length) or d.length() < 0.5:
		return false
	var turned := float(t.yaw) + float(t.spin) * (float(t.active) - float(c.left))
	var here := atan2(-d.x, -d.y)
	var spin := float(t.spin)
	var between := TAU / int(t.count)
	var to_go := fposmod((here - turned) * signf(spin), between)
	var half := atan2(float(t.width) * 0.5 + 0.4, d.length())
	return (to_go - half) / maxf(absf(spin), 0.01) < 0.22
