class_name OrbitalSight
extends Node3D
## Client, looks only: the sight of the ship in orbit over the boss point. At first it is only a mark: a small reticle
## under a thin beam. It unfolds part by part as the boss loses health (`deploy`), locks and holds the point while the
## landing zone is open (`show_zone`); last of all the shot falls. EvacuationView says when.
## Its origin is the ground at the middle.

const COLOR := Level.TARGET_COLOR
const LOCK_COLOR := Color(1.0, 0.25, 0.08)
const SHOT_COLOR := Color(1.0, 0.42, 0.12)
const ZONE_COLOR := Palette.PLAYER_NEON
## The sight's half side on the ground, metres; the landing zone may need more.
const EXTENT := 14.0
## Rings over the point: [height, radius, the deployment it starts to open at].
const RINGS := [[8.0, 2.4, 0.15], [14.0, 4.2, 0.42], [22.0, 6.4, 0.68]]
## The rays that feel for the point from above, how high they come from and how far off they start.
const RAYS := 6
const SKY := 160.0
const RAY_SPREAD := 12.5
## The shot, seconds: it grows, holds and dies away.
const SHOT_GROW := 0.09
const SHOT_HOLD := 2.6
const SHOT_FADE := 1.3
const SHOT_RADIUS := 9.0
const ZONE_HEIGHT := 7.0
## ... and as the ship takes those in it.
const LIFT_HEIGHT := 60.0
## The zone's beacon stands out over the fog, so it is found from inside it (see VoidFog.PRIORITY).
const BEACON_PRIORITY := VoidFog.PRIORITY + 2

var _ground: ShaderMaterial
var _plane: MeshInstance3D
var _rings: Array[MeshInstance3D] = []
var _rays: Array[MeshInstance3D] = []
var _shot: Array[MeshInstance3D] = []
var _mark: MeshInstance3D
var _wall: MeshInstance3D
var _beacon: MeshInstance3D
var _light: OmniLight3D
var _time := 0.0


func _init() -> void:
	_ground = ShaderMaterial.new()
	_ground.shader = preload("res://src/client/orbital_sight.gdshader")
	_ground.set_shader_parameter("color", COLOR)
	_ground.set_shader_parameter("lock_color", LOCK_COLOR)
	_ground.set_shader_parameter("zone_color", ZONE_COLOR)
	_plane = MeshInstance3D.new()
	_plane.mesh = PlaneMesh.new()
	_plane.material_override = _ground
	_plane.position.y = 0.14
	_plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_plane)
	for ring: Array in RINGS:
		var torus := TorusMesh.new()
		torus.inner_radius = ring[1] - 0.07
		torus.outer_radius = ring[1] + 0.07
		torus.rings = 48
		torus.ring_segments = 6
		_rings.append(_shape(torus, COLOR, 3.0, {"soft": 0.0}))
	for i in RAYS:
		_rays.append(_shape(_shaft(8), COLOR, 3.0, {"fade_top": 1.0}))
	_mark = _shape(_shaft(8), COLOR, 3.0, {"fade_top": 1.0}, BEACON_PRIORITY)
	# A white core in a wide shaft of fire, over the flames it lights.
	_shot.append(_shape(_shaft(24), Color(1.0, 0.93, 0.8), 9.0, {"flow": 0.5}, Hellfire.PRIORITY + 1))
	_shot.append(_shape(_shaft(32), SHOT_COLOR, 4.0, {"flow": 1.0}, Hellfire.PRIORITY + 1))
	_wall = _shape(_shaft(64), ZONE_COLOR, 1.6, {"soft": 0.0, "wall": 1.0}, BEACON_PRIORITY)
	_beacon = _shape(_shaft(12), ZONE_COLOR, 1.8, {"fade_top": 1.0}, BEACON_PRIORITY)
	_light = OmniLight3D.new()
	_light.omni_range = 45.0
	_light.light_color = SHOT_COLOR
	_light.position.y = 5.0
	add_child(_light)
	show_sight(0.0, 0.0, 0.0)
	show_shot(-1.0)
	show_zone(0.0, Dials.of("evacuation_radius"))


## deploy, lock_on, alarm: 0 to 1; with deploy 0 only the mark is there. fade: how bright it still is. alarm: how close
## the shot is.
func show_sight(deploy: float, lock_on: float, fade: float, alarm := 0.0) -> void:
	var there := deploy > 0.0 and fade > 0.0
	var color := COLOR.lerp(LOCK_COLOR, lock_on)
	_mark.visible = fade > 0.0
	_stand(_mark, Vector3.ZERO, Vector3(0.0, SKY, 0.0), 0.07 + 0.05 * lock_on + 0.12 * alarm)
	_paint(_mark, color)
	_light_up(_mark, fade * (0.75 + 0.15 * sin(_time * 2.4)))
	_ground.set_shader_parameter("deploy", deploy)
	_ground.set_shader_parameter("lock_on", lock_on)
	_ground.set_shader_parameter("alarm", alarm)
	_ground.set_shader_parameter("sight", fade)
	for i in _rings.size():
		var part := smoothstep(RINGS[i][2], RINGS[i][2] + 0.25, deploy)
		var ring := _rings[i]
		ring.visible = there and part > 0.01
		if not ring.visible:
			continue
		# It opens standing on edge and lies down as it rises; locking, all three close in one behind the other.
		var spin := _time * (0.5 if i % 2 == 0 else -0.35) * (1.0 + lock_on)
		var tilt := (1.0 - part) * PI * 0.5 + sin(_time * 0.7 + i * 2.1) * 0.1 * (1.0 - lock_on)
		ring.basis = Basis(Vector3.UP, spin) * Basis(Vector3.RIGHT, tilt) \
			* Basis.from_scale(Vector3.ONE * maxf(part * (1.0 - 0.7 * lock_on * lock_on), 0.01))
		ring.position.y = lerpf(2.0, RINGS[i][0], part)
		_paint(ring, color)
		_light_up(ring, fade * (0.55 + 0.45 * alarm))
	for i in RAYS:
		var part := smoothstep(0.08 + 0.12 * i, 0.2 + 0.12 * i, deploy)
		var ray := _rays[i]
		ray.visible = there and part > 0.01
		if not ray.visible:
			continue
		var spread := RAY_SPREAD * (1.0 - 0.75 * smoothstep(0.0, 1.0, deploy)) * (1.0 - lock_on)
		var foot := Vector3(spread, 0.0, 0.0).rotated(Vector3.UP, TAU * i / RAYS + _time * 0.22)
		_stand(ray, foot, foot * 0.15 + Vector3(0.0, SKY, 0.0), 0.05 + 0.05 * lock_on)
		_paint(ray, color)
		_light_up(ray, fade * part * (0.35 + 0.65 * alarm))


## since: seconds since the ship fired, below 0 before it has.
func show_shot(since: float) -> void:
	var share := 0.0
	if since >= 0.0:
		share = minf(since / SHOT_GROW, 1.0) * (1.0 - smoothstep(SHOT_HOLD, SHOT_HOLD + SHOT_FADE, since))
	var shiver := 1.0 + 0.06 * sin(_time * 71.0) + 0.04 * sin(_time * 113.0)
	for i in _shot.size():
		_shot[i].visible = share > 0.001
		if _shot[i].visible:
			var width := SHOT_RADIUS * (0.4 if i == 0 else 1.0) * lerpf(0.15, 1.0, share) * shiver
			_stand(_shot[i], Vector3(0.0, -1.0, 0.0), Vector3(0.0, SKY * 2.0, 0.0), width)
			_light_up(_shot[i], share)
	_light.visible = share > 0.001
	_light.light_energy = 14.0 * share * shiver


## share: how far the landing zone has come up, lift: how far the ship has taken those in it, 0 to 1.
func show_zone(share: float, radius: float, lift := 0.0) -> void:
	var extent := maxf(EXTENT, radius + 3.0)
	(_plane.mesh as PlaneMesh).size = Vector2.ONE * extent * 2.0
	_ground.set_shader_parameter("extent", extent)
	_ground.set_shader_parameter("zone", share)
	_ground.set_shader_parameter("zone_radius", radius)
	for part: MeshInstance3D in [_wall, _beacon]:
		part.visible = share > 0.001
	_stand(_wall, Vector3.ZERO, Vector3(0.0, maxf(lerpf(ZONE_HEIGHT, LIFT_HEIGHT, lift) * share, 0.01), 0.0), radius)
	_light_up(_wall, share * 0.8)
	_stand(_beacon, Vector3.ZERO, Vector3(0.0, SKY, 0.0), lerpf(0.35, radius * 0.6, lift))
	_light_up(_beacon, share * (0.45 + 0.15 * sin(_time * 2.0)))


func advance(delta: float) -> void:
	_time += delta


## A shaft of radius and height 1, open at both ends, standing on nothing: _stand() puts it up.
func _shaft(sides: int) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 1.0
	mesh.bottom_radius = 1.0
	mesh.height = 1.0
	mesh.radial_segments = sides
	mesh.rings = 0
	mesh.cap_top = false
	mesh.cap_bottom = false
	return mesh


func _shape(mesh: Mesh, color: Color, gain: float, looks: Dictionary, priority := 0) -> MeshInstance3D:
	var m := ShaderMaterial.new()
	m.shader = preload("res://src/client/orbital_light.gdshader")
	m.render_priority = priority
	m.set_shader_parameter("color", color)
	m.set_shader_parameter("gain", gain)
	for key: String in looks:
		m.set_shader_parameter(key, looks[key])
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _paint(shape: MeshInstance3D, color: Color) -> void:
	(shape.material_override as ShaderMaterial).set_shader_parameter("color", color)


func _light_up(shape: MeshInstance3D, strength: float) -> void:
	(shape.material_override as ShaderMaterial).set_shader_parameter("strength", strength)


func _stand(shape: MeshInstance3D, from: Vector3, to: Vector3, radius: float) -> void:
	var way := to - from
	var turn := ThrownView.facing(way)
	shape.transform = Transform3D(Basis(turn.x * radius, turn.y * way.length(), turn.z * radius), from + way * 0.5)
