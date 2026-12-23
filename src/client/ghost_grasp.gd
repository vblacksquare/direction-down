class_name GhostGrasp
extends Node3D
## A ghost hand as big as a house: a ring runs out to mark whom it takes, gas gathers where it is to
## hang, and it falls out of the sky with its fingers spread. The ground cracks, the ring and everyone in it are drawn
## in (drag()), and it holds them up in its fist, squeezing, lightning running from it to the ground, until it bursts
## open and goes up in gas. Only the look: the server takes hold of the enemies (EnemyWorld.hold). Both go by the times
## and the height here. It frees itself.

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
## As solid as the hero's own ghostly parts with full mana; a little less while it holds somebody: they have to be
## aimed at.
const SOLID := 1.0
const THIN := 0.75
const COLOR := Color(0.3, 0.88, 1.0)
## Up to this far away the blow jars the view, metres.
const FELT := 35.0

## Metres across the cracks it leaves in the ground.
const CRATER := 9.0
## The ring is all the way out after this share of the fall. It is this deep, for slopes, and ends this wide, metres.
const RING_OUT := 0.5
const RING_DEPTH := 18.0
const RING_END := 2.0
## Rings that run out along the ground after the blow: [seconds after it, metres].
const WAVES := [[0.0, 7.0], [0.09, 12.0], [0.2, 17.0]]
const PLUMES := 9
## While it squeezes, lightning runs from the fist to the ground this often, seconds, up to so far from it, metres.
const SPARK_EVERY := 0.3
const SPARK_REACH := 6.0
const SPARK_POWER := 0.5
const DRAG_POWER := 0.6
## Bolts thrown out in all directions as it bursts open.
const LAST_BOLTS := 7

static var _ring: GradientTexture2D
static var _ring_glow: GradientTexture2D

var _hand: GhostHand
var _mark: Decal
var _light: OmniLight3D
var _viewer: Player
var _radius := 0.0
var _middle := Vector3.ZERO  # of the ring, from the hand's place
var _seconds := 0.0
var _turn := 0.0
var _color := COLOR
var _tips := 0.0
var _time := 0.0
var _struck := false
var _waves := 0  # sent so far
var _spark_in := 0.0
var _let_go := false


## It falls on `at` (global) and holds on for so many seconds. viewer: whose view the blow shakes, may be null. middle:
## of the ring it takes everyone from; `at` without one.
static func fall(parent: Node3D, at: Vector3, radius: float, seconds: float, viewer: Player = null,
		middle := Vector3.INF, color: Color = COLOR) -> GhostGrasp:
	var grasp := GhostGrasp.new()
	grasp._color = color
	grasp._radius = radius
	grasp._seconds = seconds
	grasp._viewer = viewer
	grasp._middle = middle - at if middle.is_finite() else Vector3.ZERO
	parent.add_child(grasp)
	grasp.global_position = at
	grasp._build()
	return grasp


## The liquid that drags somebody at `from` into the fist over `at` (global).
static func drag(parent: Node3D, from: Vector3, at: Vector3) -> void:
	GhostLightning.strike(parent, at + Vector3.UP * HEIGHT, from, Callable(), 0.0, DRAG_POWER)


## A small one that hangs still at `at` (global), with its mark: for EffectWarmup.
static func sample(parent: Node3D, at: Vector3) -> void:
	var hand := GhostHand.new()
	parent.add_child(hand)
	hand.hang(at, 0.0, 2.0)
	hand.set_shown(1.0)
	var mark := Decal.new()
	mark.texture_albedo = _ring_texture()
	mark.texture_emission = _glow_texture()
	parent.add_child(mark)
	var here := func() -> Variant: return at
	GhostGas.gather(parent, here, 0.1)
	GhostGas.leave(parent, here, 0.2)
	GhostGas.kick(parent, at, Vector3.RIGHT)


func _build() -> void:
	_turn = randf() * TAU
	_tips = maxf(GhostHand.reach() * SIZE, HEIGHT)
	_hand = GhostHand.new()
	add_child(_hand)
	_hand.calm()
	_mark = Decal.new()
	_mark.texture_albedo = _ring_texture()
	_mark.texture_emission = _glow_texture()
	_mark.modulate = _color
	add_child(_mark)
	_light = OmniLight3D.new()
	_light.light_color = _color
	_light.omni_range = _radius * 2.5
	_light.position.y = HEIGHT
	add_child(_light)
	if _much() > 0.0:
		var fist := global_position + Vector3.UP * HEIGHT
		GhostGas.gather(get_parent(), func() -> Variant: return fist, FALL)
	_process(0.0)


## The share of the decorative effects to show.
static func _much() -> float:
	return float(Settings.values.effects_intensity) * EffectLoad.level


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


## The same as light. A decal glows with the colour alone, whatever its alpha: what is clear in the ring is black here, or
## the whole square would shine.
static func _glow_texture() -> GradientTexture2D:
	if _ring_glow == null:
		_ring_glow = _ring_texture().duplicate()
		var gradient: Gradient = _ring.gradient.duplicate()
		for i in gradient.get_point_count():
			gradient.set_color(i, Color.BLACK.lerp(Color.WHITE, gradient.get_color(i).a))
		_ring_glow.gradient = gradient
	return _ring_glow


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
	_send_waves()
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
	var camera := get_viewport().get_camera_3d()
	if camera:
		_hand.turn_sky(camera.global_position)
	_hand.set_curl(curl)
	_hand.set_presence(lerpf(SOLID, THIN, closed))
	_hand.set_shown(minf(1.0, _time / 0.12) * (1.0 - smoothstep(0.1, GONE, gone)))
	_crackle(delta, strain)
	# The ring runs out, then is drawn in under the fist with everyone in it.
	var out := ease(minf(1.0, fallen / RING_OUT), 0.4)
	var drawn := closed * closed
	var wide := lerpf(_radius * out, RING_END, drawn) * 2.0
	_mark.size = Vector3(maxf(wide, 0.1), RING_DEPTH, maxf(wide, 0.1))
	_mark.position = _middle.lerp(Vector3.ZERO, drawn)
	_mark.visible = closed < 1.0
	_mark.albedo_mix = 0.6 * (1.0 - drawn)
	_mark.emission_energy = 2.5 * (1.0 - drawn) + 2.0 * maxf(0.0, 1.0 - absf(_time - FALL) / 0.15)
	_light.light_energy = (1.5 * fallen + 4.0 * maxf(0.0, 1.0 - absf(_time - FALL) / 0.2) + 0.8 * pull) \
			* (1.0 - smoothstep(0.0, GONE, gone))


func _strike() -> void:
	_struck = true
	var around := get_parent() as Node3D
	for k in roundi(PLUMES * minf(1.0, _much())):
		var way := Vector3.FORWARD.rotated(Vector3.UP, (k + randf_range(-0.3, 0.3)) * TAU / PLUMES)
		GhostGas.kick(around, global_position + way * 1.5 + Vector3.UP * 0.3, way)
	GhostSplash.burst(around, global_position + Vector3.UP, Vector3.DOWN, 4.0)
	_jar(1.0)


## Shakes the view, the harder the nearer it is.
func _jar(power: float) -> void:
	if is_instance_valid(_viewer):
		var near := 1.0 - _viewer.global_position.distance_to(global_position) / FELT
		if near > 0.0:
			_viewer.shake = maxf(_viewer.shake, near * power)


func _send_waves() -> void:
	while _waves < WAVES.size() and _time >= FALL + float(WAVES[_waves][0]):
		Fx.shockwave(get_parent() as Node3D, global_position, WAVES[_waves][1])
		_waves += 1


## Lightning from the fist to the ground round it, while it squeezes.
func _crackle(delta: float, strain: float) -> void:
	_spark_in -= delta
	if strain < 1.0 or _spark_in > 0.0:
		return
	_spark_in = SPARK_EVERY * randf_range(0.6, 1.4)
	if randf() >= _much():
		return
	var aside := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(1.5, SPARK_REACH)
	GhostLightning.strike(get_parent() as Node3D, global_position + Vector3.UP * HEIGHT + aside.normalized(),
		global_position + aside, Callable(), 0.0, SPARK_POWER)


func _release() -> void:
	_let_go = true
	var middle := global_position + Vector3.UP * HEIGHT
	var around := get_parent() as Node3D
	GhostSplash.burst(around, middle, Vector3.UP, 3.0)
	Fx.shockwave(around, global_position, _radius)
	for k in roundi(LAST_BOLTS * minf(1.0, _much())):
		var way := Vector3(0.0, randf_range(-0.6, 0.5), -1.0).rotated(Vector3.UP, k * TAU / LAST_BOLTS)
		GhostLightning.strike(around, middle, middle + way * SPARK_REACH, Callable(), 0.0, SPARK_POWER)
	_jar(0.45)
	GhostGas.leave(get_parent(), func() -> Variant: return middle, GONE)
