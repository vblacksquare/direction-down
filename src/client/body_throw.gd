class_name BodyThrow
extends RefCounted
## Client, looks only: a dead body flung by the blow that killed it. No physics body: its whole flight is
## worked out at once from the level's height map (up, over, down, stopped by walls), then played by time:
## it turns over away from the blow and lies where it comes down until it burns (EnemyView draws it).

## Bodies in the air at once; EffectLoad thins them out in a busy fight.
const MAX_FLYING := 24
## Metres per second along the ground and up, by the force of the blow (Impact), before the body's mass.
const SPEED: Array[float] = [2.0, 4.0, 6.5]
const UP: Array[float] = [2.0, 3.2, 4.6]
## Mass slows a body down by mass to this power.
const HEAVINESS := 0.6
const GRAVITY := 18.0
const STEP := 1.0 / 30.0
const MAX_STEPS := 75
## A rise of the ground this much over the body is a wall.
const WALL := 0.4
## Seconds it lies before it starts to burn.
const REST := 0.8

## Where its feet are every STEP of the flight.
var path := PackedVector3Array()
## Seconds it holds still first (the hit stop of a kill).
var delay := 0.0
var axis := Vector3.RIGHT
## How far it turns over, radians; 0: its own death clip does the falling.
var angle := 0.0
## Metres: the body's height as drawn, and how high its middle lies when it is down.
var height := 1.0
var rests := 0.5


## dir: level, length 1. size: the body's height and radius as drawn. tumbles: false for a body that plays a
## death clip, which only slides then. power: 1 as the blow has it.
static func make(level: Level, at: Vector3, dir: Vector3, force: int, mass: float, body_radius: float,
		body_height: float, tumbles: bool, power: float = 1.0) -> BodyThrow:
	var out := BodyThrow.new()
	var heft := power / pow(maxf(mass, 1.0), HEAVINESS)
	var spread := randf_range(0.85, 1.15)
	var turn := randf_range(-0.25, 0.25)
	var flat := dir.rotated(Vector3.UP, turn) * SPEED[force] * heft * spread
	var vy := UP[force] * heft * spread
	out.height = body_height
	out.rests = minf(body_height * 0.5, body_radius) * 0.7 if tumbles else body_height * 0.5
	out.axis = Vector3.UP.cross(dir).normalized()
	if out.axis == Vector3.ZERO:
		out.axis = Vector3.RIGHT
	if tumbles:
		# A low, wide body ends belly up, a tall one on its back.
		out.angle = (PI if body_height < body_radius * 2.2 else PI * 0.5) * minf(heft, 1.0)
	var p := at
	out.path.append(p)
	var gravity := GRAVITY * Dials.of("gravity")
	for n in MAX_STEPS:
		var next := p + flat * STEP + Vector3(0.0, vy * STEP, 0.0)
		vy -= gravity * STEP
		var ground := level.height_at(next.x, next.z)
		if ground > next.y + WALL:
			flat = Vector3.ZERO
			next.x = p.x
			next.z = p.z
			ground = level.height_at(p.x, p.z)
		p = next
		if vy <= 0.0 and p.y <= ground:
			p.y = ground
			out.path.append(p)
			break
		out.path.append(p)
	return out


## Seconds it is on the move, its hit stop aside.
func flight() -> float:
	return (path.size() - 1) * STEP


func landing() -> Vector3:
	return path[path.size() - 1]


func flying(time: float) -> bool:
	return time < delay + flight()


## Where the body is `time` seconds after its death: [where its feet were and are now turned to, how far it has
## turned (Basis), the point its middle is at].
func pose(time: float) -> Array:
	var k := maxf(time - delay, 0.0) / STEP
	var n := mini(int(k), path.size() - 1)
	var p := path[n].lerp(path[mini(n + 1, path.size() - 1)], clampf(k - n, 0.0, 1.0))
	var done := clampf(k / maxf(path.size() - 1, 1.0), 0.0, 1.0)
	var basis := Basis(axis, angle * smoothstep(0.0, 1.0, done))
	var middle := p + Vector3(0.0, lerpf(height * 0.5, rests, done * done), 0.0)
	return [p, basis, middle]
