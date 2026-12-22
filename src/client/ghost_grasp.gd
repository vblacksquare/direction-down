class_name GhostGrasp
extends Node3D
## A ghost hand as big as a house: it falls out of the sky on a marked place with its fingers spread, closes round
## whoever stands there, holds them up in its fist, squeezing, and at last opens and goes up in gas. Only the look: the
## server takes hold of the enemies (EnemyWorld.hold). Both go by the times and the height here. It frees itself.

## Seconds it falls, and then closes.
const FALL := 0.55
const CLOSE := 0.35
## Seconds it takes to open and to be gone.
const OPEN := 0.25
const GONE := 0.8
## How high over the ground the middle of the fist is, metres.
const HEIGHT := 4.5
## Where it falls from, metres over that.
const SKY := 34.0
## Times the size of the hero's own hand.
const SIZE := 44.0
const SPREAD := -0.35
const SQUEEZE := 0.7
## Seen through while it holds somebody: they have to be aimed at.
const SOLID := 0.9
const THIN := 0.4
const COLOR := Color(0.3, 0.88, 1.0)
## Up to this far away the blow jars the view, metres.
const FELT := 35.0

static var _ring: GradientTexture2D

var _hand: GhostHand
var _mark: Decal
var _light: OmniLight3D
var _viewer: Player
var _radius := 0.0
var _seconds := 0.0
var _turn := 0.0
var _tips := 0.0
var _time := 0.0
var _struck := false
var _let_go := false


## It falls on `at` (global) and holds on for so many seconds. viewer: whose view the blow shakes, may be null.
static func fall(parent: Node3D, at: Vector3, radius: float, seconds: float, viewer: Player = null) -> GhostGrasp:
	var grasp := GhostGrasp.new()
	grasp._radius = radius
	grasp._seconds = seconds
	grasp._viewer = viewer
	parent.add_child(grasp)
	grasp.global_position = at
	grasp._build()
	return grasp


## A small one that hangs still at `at` (global), with its mark: for EffectWarmup.
static func sample(parent: Node3D, at: Vector3) -> void:
	var hand := GhostHand.new()
	parent.add_child(hand)
	hand.hang(at, 0.0, 2.0)
	hand.set_shown(1.0)
	var mark := Decal.new()
	mark.texture_albedo = _ring_texture()
	mark.texture_emission = mark.texture_albedo
	parent.add_child(mark)


func _build() -> void:
	_turn = randf() * TAU
	_tips = maxf(GhostHand.reach() * SIZE, HEIGHT)
	_hand = GhostHand.new()
	add_child(_hand)
	_mark = Decal.new()
	_mark.texture_albedo = _ring_texture()
	_mark.texture_emission = _mark.texture_albedo
	_mark.modulate = COLOR
	_mark.size = Vector3(_radius * 2.0, 8.0, _radius * 2.0)
	add_child(_mark)
	_light = OmniLight3D.new()
	_light.light_color = COLOR
	_light.omni_range = _radius * 2.5
	_light.position.y = HEIGHT
	add_child(_light)
	_process(0.0)


## The place it falls on: a soft disc with a bright rim.
static func _ring_texture() -> GradientTexture2D:
	if _ring == null:
		var gradient := Gradient.new()
		gradient.offsets = PackedFloat32Array([0.0, 0.8, 0.93, 1.0])
		gradient.colors = PackedColorArray([Color(1, 1, 1, 0.12), Color(1, 1, 1, 0.3), Color(1, 1, 1, 0.95), Color(1, 1, 1, 0.0)])
		_ring = GradientTexture2D.new()
		_ring.gradient = gradient
		_ring.fill = GradientTexture2D.FILL_RADIAL
		_ring.fill_from = Vector2(0.5, 0.5)
		_ring.fill_to = Vector2(1.0, 0.5)
	return _ring


func _process(delta: float) -> void:
	_time += delta
	var end := FALL + CLOSE + _seconds
	if _time > end + GONE:
		queue_free()
		return
	if _time >= FALL and not _struck:
		_strike()
	if _time >= end and not _let_go:
		_release()
	var fallen := minf(1.0, _time / FALL)
	var closed := clampf((_time - FALL) / CLOSE, 0.0, 1.0)
	var gone := maxf(0.0, _time - end)
	# The fingertips reach the ground, then the fist is drawn to where it stays.
	var height := lerpf(_tips, HEIGHT, smoothstep(0.0, 1.0, closed)) + SKY * (1.0 - fallen * fallen)
	var curl := lerpf(SPREAD, SQUEEZE, ease(closed, 0.5))
	var strain := closed * (1.0 - minf(1.0, gone / OPEN))
	# It squeezes in slow pulls and trembles with them.
	var pull := pow(0.5 + 0.5 * sin(_time * 4.2), 3.0) * strain
	curl = lerpf(curl + 0.1 * pull, SPREAD * 0.5, smoothstep(0.0, OPEN, gone))
	height += 3.0 * smoothstep(0.0, GONE, gone)
	var tremble := Vector3(sin(_time * 61.0), sin(_time * 47.0), sin(_time * 53.0)) * 0.035 * pull
	_hand.hang(global_position + Vector3.UP * height + tremble, _turn, SIZE)
	_hand.set_curl(curl)
	_hand.set_presence(lerpf(SOLID, THIN, closed))
	_hand.set_shown(minf(1.0, _time / 0.12) * (1.0 - smoothstep(0.1, GONE, gone)))
	var marked := fallen * (1.0 - closed)
	_mark.visible = marked > 0.0
	_mark.albedo_mix = marked * 0.6
	_mark.emission_energy = marked * 2.5
	_light.light_energy = (1.5 * fallen + 4.0 * maxf(0.0, 1.0 - absf(_time - FALL) / 0.2) + 0.8 * pull) \
			* (1.0 - smoothstep(0.0, GONE, gone))


func _strike() -> void:
	_struck = true
	var around := get_parent() as Node3D
	Fx.shockwave(around, global_position, _radius * 1.4)
	GhostSplash.burst(around, global_position + Vector3.UP, Vector3.DOWN, 4.0)
	if is_instance_valid(_viewer):
		var near := 1.0 - _viewer.global_position.distance_to(global_position) / FELT
		if near > 0.0:
			_viewer.shake = maxf(_viewer.shake, near)


func _release() -> void:
	_let_go = true
	var middle := global_position + Vector3.UP * HEIGHT
	GhostSplash.burst(get_parent() as Node3D, middle, Vector3.UP, 3.0)
	GhostGas.leave(get_parent(), func() -> Variant: return middle, GONE)
