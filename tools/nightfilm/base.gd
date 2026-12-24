extends TrailerShot
## What the shots of the night's film share. The party of every session: ASH is Navij (spearman), KORA is Hex
## (walker), VOLT is Ruda (mage), MIRA a second spearman.

const NAVIJ := "ASH"
const HEX := "KORA"
const RUDA := "VOLT"
const SPARE := "MIRA"


## Server: whoever is not in the shot goes far behind the camera.
func away(w: World, names: Array, at := Vector2(150.0, 150.0)) -> void:
	for i in names.size():
		place(w, names[i], at + Vector2(i * 3.0, 0.0))


## Server: turns a player to look along `dir` without a step (their client's next input agrees).
func face(w: World, name: String, dir: Vector2) -> void:
	who(w, name).yaw = yaw_of(dir)


## Input that walks towards a point at `pace` of the full stick (0.5: a walk), looking where it goes; stands there.
func go(p: Player, to: Vector2, delta: float, pace := 0.5, pitch := 0.0, buttons := 0) -> Array:
	var way := to - Vector2(p.position.x, p.position.z)
	if way.length() < 0.6:
		return frame(p, Vector2.ZERO, p.yaw, lerpf(p.pitch, pitch, delta * 3.0), buttons)
	var yaw := lerp_angle(p.yaw, yaw_of(way), minf(delta * 5.0, 1.0))
	return frame(p, Vector2(0.0, -pace), yaw, lerpf(p.pitch, pitch, delta * 3.0), buttons)


## Input that stands and turns towards a point, gently.
func watch(p: Player, to: Vector3, delta: float, pull := 3.0, buttons := 0) -> Array:
	var see := turn(p, to, delta, pull)
	return frame(p, Vector2.ZERO, see.x, see.y, buttons)


var _done: Dictionary = {}


## True once, at the first tick of the shot that is past `at`.
func once(key: String, t: float, at: float) -> bool:
	if t < at or _done.has(key):
		return false
	_done[key] = true
	return true


## Where a player is drawn now (a remote one is drawn between the server's snapshots: only its visual says where).
func drawn(w: World, name: String) -> Vector3:
	var p := who(w, name)
	return p.visual.global_position if p.visual else p.position


static func smooth(u: float) -> float:
	u = clampf(u, 0.0, 1.0)
	return u * u * (3.0 - 2.0 * u)


## 0 to 1 over the shot, eased a little at both ends.
func along(t: float) -> float:
	var u := clampf((t + 0.3) / (length + 0.6), 0.0, 1.0)
	return lerpf(u, smooth(u), 0.5)


## A slow move of the camera from one pose to another over the shot: [eye, looks at, fov].
func dolly(t: float, from: Array, to: Array, breathe := 0.0025) -> void:
	var u := along(t)
	aim((from[0] as Vector3).lerp(to[0], u), (from[1] as Vector3).lerp(to[1], u), lerpf(from[2], to[2], u))
	sway(t, breathe)


## The ground's height there, for the camera.
func ground(w: World, x: float, z: float, lift := 0.0) -> Vector3:
	return Vector3(x, w.level.height_at(x, z) + lift, z)


## The map object of this kind nearest to `near`.
func object(w: World, kind: String, near := Vector3.ZERO) -> Vector3:
	var best := Vector3.INF
	for o: Dictionary in w.objects.list.values():
		if o.kind == kind and (best == Vector3.INF or o.pos.distance_to(near) < best.distance_to(near)):
			best = o.pos
	return best
