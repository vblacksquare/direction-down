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
			if _step_left <= 0.0 and _player.rig == null and not PlayerMotor.flies(_player.stats):  # a rig says itself when a foot comes down
				_step_left += STEP_LENGTH
				Sfx.play("step")
		_air_time = 0.0
	else:
		_air_time += delta
	_last_pos = pos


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
