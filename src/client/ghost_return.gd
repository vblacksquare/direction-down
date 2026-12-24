class_name GhostReturn
extends Node3D
## One thrown weapon's way back: it tears itself loose and flies butt first to a ghost hand, which has come out of
## nothing somewhere round its owner, always above the shoulders, catches it and puts it away in the bundle at the
## owner's waist (WeaponBundle), then opens and fades. Runs through advance().

## Of the whole time: the hand is all there, the weapon is in it, it is at the mouth of the bundle.
const THERE := 0.3
const CAUGHT := 0.58
const AT_BUNDLE := 0.86
## How long the hand takes to go when it is done, seconds.
const FADE := 0.3
## It is as solid as the ghostly parts of its owner, but never fainter than this.
const FAINTEST := 0.45
## Where the hand comes up: metres round the owner's middle, metres above the shoulders, and how far to either side
## from straight ahead, radians. Not right behind: the camera is there.
const AWAY := Vector2(0.55, 0.95)
const ABOVE := Vector2(0.3, 0.75)
const ROUND := 2.3
## Where it holds the weapon, metres from the polearm's origin: near the butt, clear of the rope and the owner's hand.
const HELD_AT := -0.3
## It goes into the bundle from this far in front, metres.
const PUSH := 0.75
const GIVE := 0.16  # the catch carries the hand along, metres
const ARC := 0.08  # the way to the hand rises by this part of its length ...
const ARC_MAX := 1.0  # ... at most, metres

var hand: GhostHand
## Whoever it serves: when that is gone, so is this.
var whose: Node
var _weapon: Node3D
var _body: Callable
var _shoulders: Callable
var _home: Callable
var _start: Transform3D
var _spot: Vector3
var _above := 0.0
var _seconds := 1.0
var _time := 0.0


## weapon: the drawn polearm, wherever it is now. body(): the owner's feet and turn; shoulders(): their height over
## those, metres; home(): the weapon's place in the bundle. All in global space.
func _init(p_whose: Node, weapon: Node3D, seconds: float, body: Callable, shoulders: Callable, home: Callable) -> void:
	whose = p_whose
	_weapon = weapon
	_seconds = maxf(seconds, 0.05)
	_body = body
	_shoulders = shoulders
	_home = home
	_start = weapon.global_transform
	_spot = Basis(Vector3.UP, randf_range(-ROUND, ROUND)) * Vector3(0.0, 0.0, -randf_range(AWAY.x, AWAY.y))
	_above = randf_range(ABOVE.x, ABOVE.y)
	hand = GhostHand.new()
	add_child(hand)


## The weapon is in the bundle: from now on that draws it.
func stowed() -> bool:
	return _time >= _seconds


## True when the hand is gone too.
func advance(delta: float) -> bool:
	_time += delta
	if is_instance_valid(whose) and whose is Player:
		hand.set_presence(maxf((whose as Player).ghost_presence(), FAINTEST))
	var t := _time / _seconds
	if t >= 1.0:
		var gone := (_time - _seconds) / FADE
		hand.hold((_home.call() as Transform3D).translated_local(Vector3(0.0, -0.12 * gone, 0.0)), HELD_AT)
		hand.set_curl(1.0 - smoothstep(0.0, 0.5, gone))
		hand.set_shown(1.0 - smoothstep(0.2, 1.0, gone))
		return gone >= 1.0
	var catch := _catch_pose()
	var pole := catch
	# Whoever drew the weapon may take it away a moment before the hand is done with it: the hand goes on.
	var there := is_instance_valid(_weapon)
	if t < CAUGHT:
		var k := t / CAUGHT
		if there:
			_weapon.global_transform = _flying(catch, k)
		# The hand comes up a little lower and reaches for it.
		pole.origin += Vector3.DOWN * 0.2 * (1.0 - smoothstep(0.0, THERE, t)) \
			+ _toward(catch) * 0.12 * smoothstep(0.4, 0.9, k) * (1.0 - smoothstep(0.93, 1.0, k))
	else:
		pole = _carried(catch, (t - CAUGHT) / (1.0 - CAUGHT))
		if there:
			_weapon.global_transform = pole
	hand.hold(pole, HELD_AT)
	# Half closed, it opens wide for the weapon and snaps shut on it.
	var shut := smoothstep(CAUGHT - 0.05, CAUGHT + 0.02, t)
	hand.set_curl(lerpf(0.3 * (1.0 - smoothstep(THERE, CAUGHT - 0.08, t)), 1.0, shut))
	hand.set_shown(smoothstep(0.02, THERE, t))
	return false


## Where the hand waits, in global space.
func spot() -> Vector3:
	var body: Transform3D = _body.call()
	return body * _spot + Vector3.UP * (float(_shoulders.call()) + _above)


## From the hand back along the way the weapon comes.
func _toward(catch: Transform3D) -> Vector3:
	return catch.basis.y


## The polearm at the moment it is caught: butt first, the hand round it at the spot.
func _catch_pose() -> Transform3D:
	var at := spot()
	var way := _start.origin - at
	if way.length() < 0.5:
		way = Vector3.UP
	# Never steeply up out of the ground: the hand would hold it upside down.
	way = way.normalized()
	way.y = clampf(way.y, -0.6, 0.6)
	var b := ThrownView.facing(way)
	return Transform3D(b, at - b.y * HELD_AT)


func _flying(catch: Transform3D, t: float) -> Transform3D:
	var k := lerpf(t * t, smoothstep(0.0, 1.0, t), 0.4)  # torn out, then faster and faster
	var turned := _start.basis.orthonormalized().slerp(catch.basis, smoothstep(0.0, 0.4, t))
	var at := _start.origin.lerp(catch.origin, k)
	at.y += minf(_start.origin.distance_to(catch.origin) * ARC, ARC_MAX) * sin(PI * k)
	return Transform3D(turned, at)


## From the catch into the bundle: it gives with the blow, swings over to the bundle's mouth and pushes home.
func _carried(catch: Transform3D, t: float) -> Transform3D:
	var home: Transform3D = _home.call()
	home = home.orthonormalized()
	var mouth := home.translated_local(Vector3(0.0, -PUSH, 0.0))
	var turn := (AT_BUNDLE - CAUGHT) / (1.0 - CAUGHT)
	if t >= turn:
		return mouth.interpolate_with(home, smoothstep(0.0, 1.0, (t - turn) / (1.0 - turn)))
	var k := t / turn
	var over := smoothstep(0.12, 1.0, k)
	var given := catch.translated(-_toward(catch) * GIVE * sin(PI * minf(k * 1.6, 1.0)))
	# The hand goes round in front of the body, not the polearm's origin through it.
	var from := given * Vector3(0.0, HELD_AT, 0.0)
	var to := mouth * Vector3(0.0, HELD_AT, 0.0)
	var body: Transform3D = _body.call()
	var out := body.basis * Vector3(-0.35, 0.1, -0.35) * sin(PI * over)
	var b := given.basis.slerp(mouth.basis, over)
	return Transform3D(b, from.lerp(to, over) + out - b.y * HELD_AT)
