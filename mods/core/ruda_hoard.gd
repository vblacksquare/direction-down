extends Node3D
## What the mage's fire wins from a defiled body: a clot of its blood with an ember in it tears itself out, hangs for a moment
## and flies to her, drawing a thread behind it; where it goes in there is a flash. Clients only.
## args: position (the middle of the body), peer (whose it is).

const RudaFx := preload("ruda_fx.gd")
const TRAIL := preload("ruda_trail.gdshader")

## Seconds it rises and hangs, seconds it flies, and seconds its thread takes to run in after it.
const HANGS := 0.24
const FLIES := 0.5
const RUNS_IN := 0.2
const POINTS := 16
const STEP := 0.016

var _player: Player
var _from := Vector3.ZERO
var _over := Vector3.ZERO  # where it hangs
var _aside := Vector3.ZERO
var _at := Vector3.ZERO
var _time := 0.0
var _past: Array = []  # [time, place] of every frame, the oldest first
var _thread: MeshInstance3D
var _look: ShaderMaterial
var _glow: MeshInstance3D
var _arrived := false


static func play(parent: Node3D, args: Dictionary) -> Node:
	var world := parent.get_parent() as World
	var clot := new()
	clot._player = args.get("player", world.players.get(int(args.get("peer", 0))) if world else null)
	clot._from = args.position
	parent.add_child(clot)
	return clot


func _ready() -> void:
	_at = _from
	_over = _from + Vector3(randf_range(-0.5, 0.5), randf_range(0.7, 1.3), randf_range(-0.5, 0.5))
	_aside = Vector3(randf_range(-1.0, 1.0), randf_range(0.5, 1.4), randf_range(-1.0, 1.0)) * 1.6
	_look = ShaderMaterial.new()
	_look.shader = TRAIL
	_look.set_shader_parameter("noise", RudaFx.NOISE)
	_look.set_shader_parameter("count", POINTS)
	_look.set_shader_parameter("wide", 0.10)
	_look.set_shader_parameter("blood", 1.0)
	_thread = RudaFx.part(self, RudaFx.strips_mesh(1, 26), _look)
	_thread.custom_aabb = AABB(-Vector3.ONE * 4000.0, Vector3.ONE * 8000.0)
	_glow = RudaFx.glow(self, Color(0.85, 0.07, 0.012), 0.42)
	_follow()


func _process(delta: float) -> void:
	if is_instance_valid(_player) and _player.world and _player.world.paused:
		return
	_time += delta
	var gone := _time - HANGS - FLIES
	if gone > RUNS_IN or not is_instance_valid(_player):
		queue_free()
		return
	_follow()


func _follow() -> void:
	var to := _player.middle() if is_instance_valid(_player) else _over
	if is_instance_valid(_player) and _player.visual:
		to += _player.visual.global_position - _player.position
	var flown := clampf((_time - HANGS) / FLIES, 0.0, 1.0)
	if flown <= 0.0:
		_at = _from.lerp(_over, ease(clampf(_time / HANGS, 0.0, 1.0), 0.35))
	else:
		# Slow at first, then torn towards her.
		var k := flown * flown * (1.7 - 0.7 * flown)
		_at = _over.lerp(to, k) + _aside * sin(PI * k) * (1.0 - k)
	var gone := clampf((_time - HANGS - FLIES) / RUNS_IN, 0.0, 1.0)
	_past.append([_time, _at])
	var points := PackedVector3Array()
	var i := _past.size() - 1
	for n in POINTS:
		var when := _time - STEP * n * (1.0 - gone)
		while i > 0 and float(_past[i - 1][0]) > when:
			i -= 1
		var newer: Array = _past[i]
		var older: Array = _past[maxi(i - 1, 0)]
		var gap := float(newer[0]) - float(older[0])
		points.append((older[1] as Vector3).lerp(newer[1], clampf((when - float(older[0])) / gap, 0.0, 1.0) if gap > 0.0 else 1.0))
	points.reverse()
	_look.set_shader_parameter("points", points)
	_look.set_shader_parameter("time", _time)
	_look.set_shader_parameter("strength", smoothstep(0.0, 0.1, _time) * (1.0 - gone))
	_glow.position = _at
	var beats := 0.8 + 0.2 * sin(_time * 40.0)
	var shine := _glow.material_override as ShaderMaterial
	shine.set_shader_parameter("size", 0.42 if flown < 1.0 else lerpf(0.45, 1.0, gone))
	shine.set_shader_parameter("strength", (0.9 * beats * smoothstep(0.0, 0.1, _time)) if flown < 1.0 else 0.8 * (1.0 - gone) * Access.flash())
	if flown >= 1.0 and not _arrived:
		_arrived = true
		if is_instance_valid(_player) and _player.animator:
			_player.animator.flare_up(0.8, 0.25)
