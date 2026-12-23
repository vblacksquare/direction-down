extends Node
## How hard each planet's fauna fights: a server World is played by three scripted heroes (they keep their distance,
## jump out of every other announced ring (--dodge) and attack the nearest enemy) against the director at a fixed difficulty, once per planet
## and seed. Prints the damage they took and what they killed per minute, the mean seconds an enemy lived after it was
## first hit, and who did the damage. Heroes cannot die. It is not a player: compare only the planets of one run.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/perf/fauna_balance.gd \
##          [--seeds=6] [--first=1] [--minutes=3] [--difficulty=2.0] [--planets=,ashen_coast] [--army=0] [--dodge=0.5]
## The natives' army, which is the same everywhere, is kept out unless --army=1.
## (tools/tests/run.gd gives up after its timeout: ask for fewer seeds or minutes if it does.)

## character -> [distance it keeps, {ability id: seconds it holds the button before letting go (0: held all the time)}]
const HEROES := {
	"spearman": [8.0, {"spear_throw": 0.7, "hand_bolt": 0.0}],
	"cyborg": [6.0, {"shotgun_blast": 0.0, "heat_beam": 0.0}],
	"archer": [11.0, {"bow_shot": 1.0, "hand_bolt": 0.0}],
}
const DT := 1.0 / 60.0

var _frames := 0
var _world: World
var _seeds := 6
var _minutes := 3
var _difficulty := 2.0
var _planets := PackedStringArray(["", "ashen_coast"])
var _planet := 0
var _army := false
var _dodge := 0.5
var _seed := 1
var _first := 1
var _tick := 0
var _started := 0
var _held: Dictionary = {}
var _first_hit: Dictionary = {}  # slot -> [tick, generation]
var _sum := {}


func _ready() -> void:
	Mods.load_all("server")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seeds="):
			_seeds = int(a.get_slice("=", 1))
		elif a.begins_with("--minutes="):
			_minutes = int(a.get_slice("=", 1))
		elif a.begins_with("--difficulty="):
			_difficulty = float(a.get_slice("=", 1))
		elif a.begins_with("--first="):
			_first = int(a.get_slice("=", 1))
		elif a.begins_with("--army="):
			_army = a.get_slice("=", 1) == "1"
		elif a.begins_with("--dodge="):
			_dodge = float(a.get_slice("=", 1))
		elif a.begins_with("--planets="):
			_planets = a.get_slice("=", 1).split(",")
	Hooks.on("level.choose", func(ctx: Dictionary) -> void:
		ctx.planet = _planets[_planet])
	Hooks.on("damage.after", _hurt)
	# Not bought, so that the director spends all it has on the fauna; a camp's guards of the army do not come.
	Hooks.on("level.fauna", func(ctx: Dictionary) -> void:
		for id: String in ctx.weights.keys():
			if not _army and Content.enemies[id].faction == "army":
				ctx.weights.erase(id))
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void:
		if not _army and (Content.enemies[ctx.enemy] as EnemyDef).faction == "army":
			ctx.cancel = true)
	_seed = _first
	_sum = _nothing()


func _nothing() -> Dictionary:
	return {"damage": 0.0, "kills": 0.0, "lived": 0.0, "timed": 0, "by": {}, "seen": {}}


func _hurt(ctx: Dictionary) -> void:
	if ctx.target.kind == "player" and ctx.attacker.kind == "enemy" and not ctx.evaded:
		var id: String = _def(ctx.attacker.id).id
		_sum.by[id] = float(_sum.by.get(id, 0.0)) + float(ctx.amount)
	elif ctx.target.kind == "enemy":
		var slot: int = ctx.target.id
		var gen: int = _world.enemies.gen[slot]
		if not _first_hit.has(slot) or _first_hit[slot][1] != gen:
			_first_hit[slot] = [_tick, gen]
			var id: String = _def(slot).id
			_sum.seen[id] = int(_sum.seen.get(id, 0)) + 1
		if ctx.killed:
			_sum.lived += (_tick - _first_hit[slot][0]) * DT
			_sum.timed += 1


func _def(slot: int) -> EnemyDef:
	return _world.enemies.defs[_world.enemies.etype[slot]]


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _world == null:
		if _seed >= _first + _seeds:
			_report()
			_planet += 1
			_seed = _first
			_sum = _nothing()
			if _planet >= _planets.size():
				get_tree().quit(0)
				return
		_start()
		return
	if _frames - _started < 3:
		return
	for n in 600:
		_drive()
		_world._server_tick(DT)
		_tick += 1
		if _tick * DT >= _minutes * 60.0:
			_finish()
			return


func _start() -> void:
	seed(_seed)
	_world = World.new()
	add_child(_world)
	_world.setup_server(_seed)
	_world.rng.seed = _seed
	_world.set_physics_process(false)
	_world.set_process(false)
	_world.invulnerable = true
	_world.fixed_difficulty = _difficulty
	_tick = 0
	_held.clear()
	_first_hit.clear()
	_started = _frames
	var peer := 1
	for character: String in HEROES:
		var p := _world._join_player(peer, "P%d" % peer, character)
		p.set_process(false)
		p.set_physics_process(false)
		peer += 1


func _finish() -> void:
	_sum.damage += _world.counters.player_damage_taken
	_sum.kills += _world.counters.kills
	_world.queue_free()
	remove_child(_world)
	_world = null
	_seed += 1


func _report() -> void:
	var minutes := float(_seeds * _minutes)
	var by := {}
	for id: String in _sum.by:
		by[id] = snappedf(_sum.by[id] / minutes, 1.0)
	print("[fauna] planet \"%s\", difficulty %.1f, %d seeds x %d min: damage taken %.0f/min, kills %.1f/min, an enemy lives %.1f s after the first hit; damage by %s; met %s" % [
		_planets[_planet], _difficulty, _seeds, _minutes, _sum.damage / minutes, _sum.kills / minutes,
		_sum.lived / maxf(_sum.timed, 1.0), by, _sum.seen])


## One frame of input for every hero.
func _drive() -> void:
	var enemies := _world.enemies
	for p: Player in _world.players.values():
		var plan: Array = HEROES[p.character]
		var origin := PlayerMotor.aim_origin(p.position, p.yaw)
		var target := -1
		var nearest := 35.0 * 35.0
		for i in enemies.size:
			if enemies.alive[i] == 1:
				var d := p.position.distance_squared_to(enemies.pos[i])
				if d < nearest:
					nearest = d
					target = i
		var yaw := p.yaw
		var pitch := 0.0
		var move := Vector2.ZERO
		var wanted: Array = []
		if target >= 0:
			var to := enemies.center_of(target) - origin
			yaw = atan2(-to.x, -to.z)
			pitch = atan2(to.y, Vector2(to.x, to.z).length())
			var dist := sqrt(nearest)
			var keep: float = plan[0]
			move.y = 1.0 if dist < keep else (-1.0 if dist > keep + 5.0 else 0.0)
			move.x = 0.6 if fmod(_tick * DT + p.peer_id * 1.7, 6.0) < 3.0 else -0.6
			for id: String in plan[1]:
				var hold := int(float(plan[1][id]) / DT)
				var key := [p.peer_id, id]
				var held := int(_held.get(key, 0))
				if hold > 0 and held >= hold:
					_held[key] = 0
					continue
				_held[key] = held + 1
				wanted.append(Abilities.index_of(id))
		else:
			yaw = PlayerMotor.yaw_to(p.position, Vector3.ZERO)
			move.y = -1.0
		p.receive_input([[_tick + 1, move.x, move.y, yaw, pitch, _jump(p), wanted, 0]])


## A jump out of a ring that is about to go off under the hero, as a player would.
func _jump(p: Player) -> int:
	for c: Dictionary in _world.enemy_attacks.casts:
		if c.def.height > 0.0 and c.time > 0.0 and c.time < 0.3 \
				and float(hash(int(c.telegraph.id)) % 100) < _dodge * 100.0:
			for point: Vector3 in c.telegraph.points:
				if Vector2(point.x - p.position.x, point.z - p.position.z).length() < c.def.radius:
					return NetConst.BTN_JUMP
	return 0
