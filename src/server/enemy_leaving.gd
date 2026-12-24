class_name EnemyLeaving
extends RefCounted
## Server: once a run is lost the enemies lose interest and walk off from where the party fell, one after another, at an
## easy pace (the picture of EndingWorld). Only their places and facing change, which the snapshots carry to everybody;
## nothing fights any more.

## Each one turns away after its own while, seconds.
const NOTICE_LEAST := 0.3
const NOTICE_SPREAD := 1.6
## The share of its own speed it walks at.
const PACE := 0.42
## Ground higher than this against where it stands is not walked onto: it takes another way, or stays.
const STEP_UP := 0.6
## Ways tried, radians off the one straight away from the fallen.
const WAYS: Array[float] = [0.0, 0.7, -0.7, 1.5, -1.5]
## Nobody is looked at any longer after this: they stand where they got to.
const LONGEST := 20.0

var world: World
var _time := 0.0
## Where they walk away from: the middle of the fallen.
var _from := Vector3.INF


func _init(p_world: World) -> void:
	world = p_world


func reset() -> void:
	_time = 0.0
	_from = Vector3.INF


## Every tick after a lost run.
func step(delta: float) -> void:
	_time += delta
	if _time > LONGEST:
		return
	if _from == Vector3.INF:
		_from = _middle()
	var level := world.level
	var enemies := world.enemies
	for i in enemies.size:
		if enemies.alive[i] == 0:
			continue
		var def: EnemyDef = enemies.defs[enemies.etype[i]]
		var p := enemies.pos[i]
		# Its own from its slot: no dice of the run are thrown after its end.
		var own := fposmod(i * 0.618034, 1.0)
		var v := Vector3.ZERO
		if _time >= NOTICE_LEAST + NOTICE_SPREAD * own:
			var away := Vector3(p.x - _from.x, 0.0, p.z - _from.z)
			away = away.normalized() if away.length_squared() > 0.01 else Vector3.RIGHT.rotated(Vector3.UP, own * TAU)
			away = away.rotated(Vector3.UP, (fposmod(i * 0.414214, 1.0) - 0.5) * 0.9)
			var pace := enemies.speed[i] * PACE
			for turn in WAYS:
				var way := away.rotated(Vector3.UP, turn)
				var to := p + way * pace * delta
				var ahead := p + way * 0.8
				if def.fly_height > 0.0:
					to.y = move_toward(p.y, level.height_at(to.x, to.z) + def.fly_height, pace * delta)
				else:
					var ground := level.height_at(ahead.x, ahead.z)
					# No wall, no drop off a roof or a cliff.
					if ground > p.y + STEP_UP or ground < p.y - STEP_UP:
						continue
					to.y = level.height_at(to.x, to.z)
				v = way * pace
				enemies.pos[i] = to
				enemies.yaw[i] = atan2(-way.x, -way.z)
				break
		enemies.vel[i] = v


func _middle() -> Vector3:
	var sum := Vector3.ZERO
	var count := 0
	for p: Player in world.players.values():
		if not p.waiting:
			sum += p.position
			count += 1
	return sum / count if count > 0 else Vector3.ZERO
