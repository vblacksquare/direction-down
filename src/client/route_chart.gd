class_name RouteChart
extends Node3D
## Client, looks only: the way of the run as light inside the ship's gyroscope (ShipBayView): the planets burned, embers
## by now, the one that burns under the window, the one flown to, and those after it, small and faint, joined by lines.
## A spark goes along the line from the planet left to the next one as long as the flight lasts.
## The colours are the keys "route_*" of ShipBayView.LOOK, so the hook "flight.look" may change them.

const SHADER := preload("res://src/client/hologram.gdshader")
## Where the planets of the chain are, by their place from the one that burns (0); it hangs left to right. Metres.
const FIRST := -3
const POINTS: Array[Vector3] = [Vector3(-1.3, 0.1, 0.12), Vector3(-1.08, -0.42, -0.2), Vector3(-0.82, 0.28, 0.2),
	Vector3(-0.42, -0.36, 0.0), Vector3(0.36, 0.42, 0.1), Vector3(0.82, -0.4, -0.2), Vector3(1.26, 0.12, 0.12)]
## How large they are: burned long ago, burning, the next, after it.
const BURNED := 0.12
const BURNING := 0.28
const NEXT := 0.34
const LATER := 0.11
const LINE := 0.03
## Where the journey is over (PlanetDef.journey_end) there is no planet but a hole: this dark, and how wide its ring is.
const HOLE_DARK := Color(0.004, 0.005, 0.012)
const HOLE_RING := 0.035
## Seconds for about two thirds of the way to the next planet: nobody knows how long a flight is.
const FLY_TIME := 45.0
## The whole chain sways this far to either side, radians, and seconds one sway takes: it stays broad to who comes in.
const SWAY := 0.55
const SWAY_TIME := 40.0

var _spark: MeshInstance3D
var _burning: ShaderMaterial
var _next: ShaderMaterial
var _look: Dictionary


## `route`: ShipFlight.state().route, {"done": ids of the planets burned, the last one burning now, "ahead": ids of those
## to come, the next one first}. Both may be longer than there is room for.
func setup(look: Dictionary, route: Dictionary) -> void:
	name = "RouteChart"
	_look = look
	var done: Array = route.get("done", [])
	var ahead: Array = route.get("ahead", [])
	var from := maxi(-(done.size() - 1), FIRST)
	var to := mini(ahead.size(), POINTS.size() + FIRST - 1)
	for i in range(from, to + 1):
		if i == 0 and done.is_empty():
			continue
		var id := str(done[done.size() - 1 + i] if i <= 0 else ahead[i - 1])
		_put_planet(i, id)
		if i < to:
			_put_line(i)
	if to > 0 and not done.is_empty():
		_spark = _ball(0.06, _light(_look.route_color, 1.25, 0.0), 6)
	advance(0.0, 0.0)


## Every frame. `age`: seconds of the flight, `clock`: seconds, for what breathes.
func advance(age: float, clock: float) -> void:
	rotation.y = SWAY * sin(clock * TAU / SWAY_TIME)
	if _spark:
		_spark.position = _point(0).lerp(_point(1), 0.12 + 0.76 * (1.0 - exp(-maxf(age, 0.0) / FLY_TIME)))
	if _burning:
		_burning.set_shader_parameter("energy", 0.92 + 0.1 * sin(clock * 0.9) + 0.06 * sin(clock * 2.7 + 1.3))
	if _next:
		_next.set_shader_parameter("energy", 0.95 + 0.12 * sin(clock * 1.7))


static func _point(i: int) -> Vector3:
	return POINTS[i - FIRST]


func _put_planet(i: int, id: String) -> void:
	var land := float(posmod(hash(id), 97))
	var def: PlanetDef = Content.planets.get(id)
	if def and def.journey_end:
		_put_hole(i)
		return
	var material: ShaderMaterial
	var size := LATER
	if i < 0:
		size = BURNED
		material = _light(_look.route_burned, 0.55, 0.3)
	elif i == 0:
		size = BURNING
		material = _light(_look.route_burning, 1.0, 0.35, land)
		_burning = material
	elif i == 1:
		size = NEXT
		material = _light(_look.route_color, 1.0, 0.55, land)
		_next = material
	else:
		material = _light(_look.route_color, 0.5, 0.5)
	_ball(size, material).position = _point(i)
	if i == 1:
		# A thin ring round the one flown to, and a second one across it.
		for tilt: float in [0.35, -1.1]:
			var ring := MeshInstance3D.new()
			var torus := TorusMesh.new()
			torus.inner_radius = NEXT + 0.09
			torus.outer_radius = NEXT + 0.112
			torus.rings = 40
			torus.ring_segments = 4
			ring.mesh = torus
			ring.material_override = _light(_look.route_color, 0.7, 0.0)
			ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ring.position = _point(i)
			ring.rotation = Vector3(tilt, 0.0, 0.3)
			add_child(ring)


## The end of the way, at place `i`: a black ball with a thin ring of light lying round it.
func _put_hole(i: int) -> void:
	var size := NEXT if i == 1 else BURNING if i <= 0 else LATER * 1.6
	var dark := StandardMaterial3D.new()
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dark.albedo_color = HOLE_DARK
	_ball(size, dark).position = _point(i)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = size * 1.25
	torus.outer_radius = size * 1.25 + HOLE_RING
	torus.rings = 40
	torus.ring_segments = 4
	ring.mesh = torus
	var light := _light(_look.route_color, 1.2 if i >= 0 else 0.6, 0.0)
	ring.material_override = light
	if i == 1:
		_next = light
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position = _point(i)
	ring.rotation = Vector3(0.45, 0.0, 0.25)
	add_child(ring)


## From planet `i` to the one after it, short of both.
func _put_line(i: int) -> void:
	var a := _point(i)
	var b := _point(i + 1)
	var way := (b - a).normalized()
	a += way * (_size(i) + 0.05)
	b -= way * (_size(i + 1) + (0.15 if i == 0 else 0.05))
	var bar := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(LINE, LINE, a.distance_to(b))
	bar.mesh = box
	bar.material_override = _light(_look.route_burned if i < 0 else _look.route_color, 0.45 if i != 0 else 0.7, 0.0)
	bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bar)
	bar.transform = Transform3D(Basis.looking_at(way, Vector3.UP), (a + b) * 0.5)


static func _size(i: int) -> float:
	return BURNED if i < 0 else BURNING if i == 0 else NEXT if i == 1 else LATER


func _ball(radius: float, material: Material, segments: int = 24) -> MeshInstance3D:
	var ball := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = segments
	sphere.rings = maxi(segments / 2, 3)
	ball.mesh = sphere
	ball.material_override = material
	ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ball)
	return ball


static func _light(color: Color, energy: float, hollow: float, land: float = -1.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("color", color)
	m.set_shader_parameter("energy", energy)
	m.set_shader_parameter("hollow", hollow)
	m.set_shader_parameter("land", land)
	return m
