extends Node
## Balance of a fight: a server World is played by three scripted heroes (they keep their distance and attack
## the nearest enemy) against the director for some minutes, over several seeds. Prints the damage the heroes
## took and what they killed, to compare two versions of the game: what changes how hard the first minutes are
## shows here. Heroes cannot die. It is not a player: compare only runs of the same script.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/perf/balance.gd \
##          [--seeds=8] [--minutes=4] [--first=1]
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
var _seeds := 8
var _minutes := 4
var _first := 1
var _seed := 0
var _tick := 0
var _held: Dictionary = {}  # [peer, ability] -> ticks the button has been down
var _sum := [0.0, 0.0]
var _minute_damage: PackedFloat64Array = []
var _started := 0


func _ready() -> void:
	Mods.load_all("server")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seeds="):
			_seeds = int(a.get_slice("=", 1))
		elif a.begins_with("--minutes="):
			_minutes = int(a.get_slice("=", 1))
		elif a.begins_with("--first="):
			_first = int(a.get_slice("=", 1))
	_minute_damage.resize(_minutes)
	_seed = _first


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _world == null:
		if _seed >= _first + _seeds:
			var damage: float = _sum[0] / _seeds
			var kills: float = _sum[1] / _seeds
			var by_minute: Array = []
			for m in _minutes:
				by_minute.append(snappedf(_minute_damage[m] / _seeds, 1.0))
			print("[balance] mean of %d seeds, %d min: damage taken %.0f (by minute %s), kills %.1f" % [
				_seeds, _minutes, damage, by_minute, kills])
			get_tree().quit(0)
			return
		_start()
		return
	if _frames - _started < 3:
		return
	# Many ticks of the match to one of the engine: nothing here waits for the screen.
	for n in 600:
		var before: float = _world.counters.player_damage_taken
		_drive()
		_world._server_tick(DT)
		_tick += 1
		var minute := mini(int(_tick * DT / 60.0), _minutes - 1)
		_minute_damage[minute] += _world.counters.player_damage_taken - before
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
	_tick = 0
	_held.clear()
	_started = _frames
	var peer := 1
	for character: String in HEROES:
		var p := _world._join_player(peer, "P%d" % peer, character)
		p.set_process(false)
		p.set_physics_process(false)
		peer += 1


func _finish() -> void:
	var damage: float = _world.counters.player_damage_taken
	var kills: int = _world.counters.kills
	print("[balance] seed %d: damage taken %.0f, kills %d, alive %d, difficulty %.2f" % [_seed, damage, kills,
		_world.enemies.alive_count, _world.difficulty])
	_sum[0] += damage
	_sum[1] += kills
	_world.queue_free()
	remove_child(_world)
	_world = null
	_seed += 1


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
					_held[key] = 0  # let go for one frame
					continue
				_held[key] = held + 1
				wanted.append(Abilities.index_of(id))
		else:
			# Back towards the middle, where the fight is.
			yaw = PlayerMotor.yaw_to(p.position, Vector3.ZERO)
			move.y = -1.0
		p.receive_input([[_tick + 1, move.x, move.y, yaw, pitch, 0, wanted, 0]])
