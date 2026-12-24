class_name Alarms
extends RefCounted
## Server: the alarms of the run (AlarmDef). Each goes up once, when difficulty reaches it, and stays up over changes
## of level until the run ends. The director asks here which enemies it may buy and how often.
##
## Hooks: "alarm.raise" (change the squad, or cancel: asked again a while later), "alarm.raised".

## Seconds before an alarm a hook cancelled is tried again.
const RETRY := 5.0

var world: World
## Ids of the alarms that are up, in the order they went up.
var raised: Array[String] = []
var _retry := 0.0


func _init(p_world: World) -> void:
	world = p_world


## For a new run.
func reset() -> void:
	raised.clear()
	_retry = 0.0


func step(dt: float) -> void:
	_retry -= dt
	if _retry > 0.0:
		return
	for def: AlarmDef in Content.alarms.values():
		if def.id not in raised and world.difficulty >= def.difficulty * Dials.of("alarm_difficulty_scale"):
			raise(def.id)


## Raises alarm `id` now, whatever the difficulty; `quiet`: its mark alone goes up, without horn, word or flares. False: it is up already, unknown, or a hook kept it down.
func raise(id: String, quiet: bool = false) -> bool:
	var def: AlarmDef = Content.alarms.get(id)
	if def == null or id in raised:
		return false
	var ctx := {"world": world, "alarm": id, "squad": def.squad.duplicate(), "cancel": false}
	Hooks.emit("alarm.raise", ctx)
	if ctx.cancel:
		_retry = RETRY
		return false
	raised.append(id)
	# A quiet one is told by its mark alone, so not among the events of the tick: those may be lost.
	if quiet:
		world.tell_alarms()
	else:
		world.push_event(["alarm", id, false])
	var players := maxi(world.alive_player_count(), 1)
	for enemy_id: String in ctx.squad:
		var enemy: EnemyDef = Content.enemies.get(enemy_id)
		if enemy == null:
			continue
		for k in roundi(int(ctx.squad[enemy_id]) * (1.0 + def.per_player * (players - 1))):
			world.director.buy(enemy)
	Hooks.emit("alarm.raised", {"world": world, "alarm": id})
	return true


## Whether the director may buy this enemy: its faction is not held back, or an alarm that wakes it is up.
func allows(def: EnemyDef) -> bool:
	if def.faction == "":
		return true
	var held := false
	for alarm: AlarmDef in Content.alarms.values():
		if def.faction in alarm.factions:
			if alarm.id in raised:
				return true
			held = true
	return not held


## How many times as often as its weight says the director picks this enemy now.
func weight(def: EnemyDef) -> float:
	var out := 1.0
	for id in raised:
		var alarm: AlarmDef = Content.alarms.get(id)
		if alarm:
			out *= float(alarm.weights.get(def.faction, 1.0))
	return out
