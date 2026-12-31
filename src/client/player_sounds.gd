class_name PlayerSounds
extends Node
## What the local player hears of their own body: steps, jumps, landings, the slide, a heartbeat when nearly
## dead, the barrier, effects taking hold, gold coming in. It watches the player's state every frame
## instead of being told, so predicted moves are heard at once and replays after a correction stay silent.

## Metres walked between two steps.
const STEP_LENGTH := 1.7
## A fall shorter than this many seconds lands without a sound.
const LAND_AIR_TIME := 0.35
## So soon after a splash the feet meet the bed under water: that is not heard, seconds.
const SPLASH_COVERS := 0.5
## The heartbeat starts under this share of the health.
const LOW_HEALTH := 0.25
## Only an ability that took this long to come back says that it is ready, seconds.
const READY_COOLDOWN := 4.0
## ... and that was away at least this long: less is the server correcting what was predicted.
const READY_AWAY := 1.5
## Health that Blood Debt has to have given back before it is heard, and how fast what it gave is forgotten, a second.
const DEBT_HEARD := 4.0
const DEBT_FADES := 1.0
## An upward speed gained in one frame that is at least this share of a jump's is a jump.
const JUMP_SHARE := 0.8

var _player: Player
var _step_left := STEP_LENGTH * 0.5
var _air_time := 0.0
var _last_pos := Vector3.ZERO
var _last_rise := 0.0
var _air_jumps := 0
var _gold := 0.0
var _barrier := 0.0
var _effects: Array = []
## Ability id -> seconds it has had no charge left.
var _spent: Dictionary = {}
var _hp := INF
## Seconds since the health last changed, and what came back beyond its own slow return.
var _hp_still := 0.0
var _drawn := 0.0
## id -> the player of a loop that sounds now.
var _loops: Dictionary = {}


func _init(player: Player) -> void:
	_player = player


## `pos`: where the body is drawn this frame.
func advance(pos: Vector3, delta: float) -> void:
	var running := _player.alive and not _player.world.paused
	_jumps(running)
	_footsteps(pos, delta, running)
	_condition()
	_abilities(delta)
	_blood(delta)
	hold("slide", running and _player.motor["slide_vel"] != Vector3.ZERO and bool(_player.motor["grounded"]), 0.05, 0.15)
	hold("low_health", running and _player.hp < float(_player.stats["max_health"]) * LOW_HEALTH, 0.4, 0.8)


## Starts or stops a loop, fading it in and out.
func hold(id: String, on: bool, fade_in: float, fade_out: float) -> void:
	if on == _loops.has(id):
		return
	if on:
		var p := Sfx.loop(id, self) as AudioStreamPlayer
		if p == null:
			return
		_loops[id] = p
		p.create_tween().set_ignore_time_scale().tween_property(p, "volume_linear", p.volume_linear, fade_in).from(0.0)
	else:
		var p: AudioStreamPlayer = _loops[id]
		_loops.erase(id)
		var fade := p.create_tween().set_ignore_time_scale()  # a pause ends the loops
		fade.tween_property(p, "volume_linear", 0.0, fade_out)
		fade.tween_callback(p.queue_free)


func _jumps(running: bool) -> void:
	var rise := _player.velocity.y
	var air_jumps := int(_player.motor["air_jumps"])
	var enough := PlayerMotor.jump_velocity(_player.stats) * JUMP_SHARE
	if running and enough > 0.0 and rise > enough and rise - _last_rise > enough * 0.5:
		Sfx.play("jump_double" if air_jumps > _air_jumps else "jump")
	_last_rise = rise
	_air_jumps = air_jumps


## Steps and landings, from how far the drawn body moved on the ground.
func _footsteps(pos: Vector3, delta: float, running: bool) -> void:
	if running and bool(_player.motor["grounded"]):
		if _air_time > LAND_AIR_TIME:
			if _player.water_entry.since > SPLASH_COVERS:
				Sfx.play("land")
			_step_left = STEP_LENGTH * 0.5
		var way := pos - _last_pos
		var moved := way.length() if SurfaceWalk.normal(_player.motor) != Vector3.ZERO else Vector2(way.x, way.z).length()
		# A teleport or a dash is not walking.
		# Carried by a teammate is not walking either.
		if moved < 1.0 and not TeammateHold.holding(_player.motor) and float(_player.motor["burst_time"]) <= 0.0 and _player.motor["slide_vel"] == Vector3.ZERO:
			_step_left -= moved
			if _step_left <= 0.0 and not _steps_itself() and not PlayerMotor.flies(_player.stats):
				_step_left += STEP_LENGTH
				Sfx.play("step")
		_air_time = 0.0
	else:
		_air_time += delta
	_last_pos = pos


## Whether the figure says itself when a foot comes down.
func _steps_itself() -> bool:
	var def: CharacterDef = Content.characters.get(_player.character)
	return _player.rig != null or def != null and def.own_steps


## One quiet note when a long ability comes back; several at once are one note (the sound's min_interval).
func _abilities(delta: float) -> void:
	if not _player.alive:
		_spent.clear()
		return
	for id: String in _player.ability_state:
		var def: AbilityDef = Content.abilities.get(id)
		if def == null or def.attack or def.weapon or Abilities.cooldown_of(def, _player.stats, _player.level_of(id, "cooldown")) < READY_COOLDOWN:
			continue
		if int(_player.ability_state[id][0]) < 1:
			_spent[id] = float(_spent.get(id, 0.0)) + delta
			continue
		if float(_spent.get(id, 0.0)) >= READY_AWAY:
			Sfx.play("ability_ready")
		_spent.erase(id)


## Blood Debt ("vow_blood"): wounds that close faster than they would by themselves are heard now and then.
func _blood(delta: float) -> void:
	_hp_still += delta
	_drawn = maxf(_drawn - DEBT_FADES * delta, 0.0)
	var hp: float = _player.hp
	if hp == _hp:
		return
	# A body that was down and is up again has not drunk its health.
	if _player.alive and _hp > 0.0 and hp > _hp and int(_player.items.get("vow_blood", 0)) > 0:
		_drawn += maxf(hp - _hp - float(_player.stats.get("health_regen", 0.0)) * _hp_still, 0.0)
		if _drawn >= DEBT_HEARD:
			_drawn = 0.0
			Sfx.play("blood_debt")
	_hp = hp
	_hp_still = 0.0


## Gold, barrier and effects, against what they were a frame ago.
func _condition() -> void:
	if float(_player.gold) > _gold:
		Sfx.play("gold")
	_gold = float(_player.gold)
	var barrier: float = _player.barrier[0] + _player.barrier[1] + _player.barrier[2]
	if _player.alive and barrier != _barrier:
		if barrier > _barrier:
			Sfx.play("barrier_gain")
		else:
			Sfx.play("barrier_hit" if barrier > 0.0 else "barrier_break")
	_barrier = barrier
	for e: int in _player.effects:
		if e not in _effects and Effects.defs()[e].sound != "":
			Sfx.play(Effects.defs()[e].sound)
	_effects = _player.effects.keys()
