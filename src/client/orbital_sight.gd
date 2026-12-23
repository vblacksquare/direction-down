class_name OrbitalSight
extends Node3D
## Client, looks only: the sight of the ship in orbit over the boss point. At first five stones of the ancients lie half
## sunk round a lens in the ground, a broken ring hovers over it and a thread of cold light comes down from the sky. As
## the boss loses health (`deploy`) a shaft of light is drawn down and narrows, and the stones rise one by one and turn
## their points to the lens. When the gun has locked they snap into an aperture high over the point and the light turns
## amber; it holds while the landing zone is open (`show_zone`); last of all the shot falls. EvacuationView says when.
## Its origin is the ground at the middle. The model (tools/blender/gun_sight.py) and the colours are LOOK, which a mod
## changes with the hook "finale.look". Nothing here collides: what lies on the ground is no higher than a step.

const ZONE_COLOR := Palette.PLAYER_NEON
const LOOK := {
	"model": "res://mods/core/models/gun_sight.glb",
	## The light while the gun is taking aim, and once it has it.
	"cold": Color(0.42, 0.72, 1.0),
	"locked": Color(1.0, 0.5, 0.1),
	## The shot: the shaft of fire and its white core.
	"shot": Color(1.0, 0.42, 0.12),
	"shot_core": Color(1.0, 0.93, 0.8),
}
## The sight's half side on the ground, metres; the landing zone may need more.
const EXTENT := 14.0
## The stones: how many, the angle of the first, and when each has risen (as EvacuationView.PARTS, which sounds them).
const PETALS := 5
const PETAL_TURN := 0.3
const PETAL_AT: Array[float] = [0.1, 0.32, 0.55, 0.78, 0.98]
## How much of `deploy` one takes to rise.
const PETAL_RISE := 0.16
## Where a stone is [metres out from the middle, metres up]: sunk, hovering, and in the locked aperture.
const SUNK := Vector2(4.7, -0.02)
const HOVER := Vector2(8.0, 8.0)
const LOCKED := Vector2(4.3, 11.0)
## Radians below level its point looks while it hovers, and the pinwheel's twist once locked.
const HOVER_DIP := 0.95
const IRIS_TWIST := 0.42
## From the middle of a stone to its point, metres.
const TIP := 2.3
## The broken ring: metres up before the fight and at its highest; locked, it sits in the middle of the aperture.
const KEY_LOW := 5.6
const KEY_HIGH := 13.6
const SKY := 160.0
## The shot, seconds: it grows, holds and dies away.
const SHOT_GROW := 0.09
const SHOT_HOLD := 2.6
const SHOT_FADE := 1.3
const SHOT_RADIUS := 9.0
## The shot's foot, metres it spreads over, and by how much of its radius.
const SHOT_FOOT := 12.0
const SHOT_FLARE := 1.3
const ZONE_HEIGHT := 7.0
## ... and as the ship takes those in it.
const LIFT_HEIGHT := 60.0
## The zone's beacon stands out over the fog, so it is found from inside it (see VoidFog.PRIORITY).
const BEACON_PRIORITY := VoidFog.PRIORITY + 2

var _look: Dictionary
var _ground: ShaderMaterial
var _plane: MeshInstance3D
var _stones: Node3D
var _petals: Array[MeshInstance3D] = []
var _seams: Array[ShaderMaterial] = []
var _key: MeshInstance3D
var _lens_light: ShaderMaterial
var _dish_light: ShaderMaterial
## The lines of light from stone to stone, and from each point down into the lens.
var _rings: Array[MeshInstance3D] = []
var _rays: Array[MeshInstance3D] = []
var _shot: Array[MeshInstance3D] = []
var _mark: MeshInstance3D
var _funnel: MeshInstance3D
var _wall: MeshInstance3D
var _beacon: MeshInstance3D
var _light: OmniLight3D
## The lens lights the stones from under.
var _eye_light: OmniLight3D
## The ground under each stone, over the origin, metres.
var _floor := PackedFloat32Array()
var _time := 0.0


func _init() -> void:
	_look = LOOK.duplicate()
	if Hooks.has_handlers("finale.look"):
		_look = Hooks.emit("finale.look", {"part": "sight", "look": _look}).look
	_floor.resize(PETALS)
	_ground = ShaderMaterial.new()
	_ground.shader = preload("res://src/client/orbital_sight.gdshader")
	_ground.set_shader_parameter("color", _look.cold)
	_ground.set_shader_parameter("lock_color", _look.locked)
	_ground.set_shader_parameter("zone_color", ZONE_COLOR)
	_ground.set_shader_parameter("first_turn", PETAL_TURN)
	_plane = MeshInstance3D.new()
	_plane.mesh = PlaneMesh.new()
	_plane.material_override = _ground
	_plane.position.y = 0.14
	_plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_plane)
	_raise_stones(str(_look.model))
	for i in PETALS:
		_rings.append(_shape(_shaft(8), _look.cold, 2.6, {}))
		_rays.append(_shape(_shaft(8), _look.cold, 2.8, {}))
	_mark = _shape(_shaft(8), _look.cold, 3.0, {"fade_top": 1.0}, BEACON_PRIORITY)
	var funnel := _shaft(32)
	funnel.top_radius = 3.0
	_funnel = _shape(funnel, _look.cold, 1.5, {"fade_top": 1.0, "flow": 0.25}, BEACON_PRIORITY)
	# A white core in a wide shaft of fire, over the flames it lights.
	_shot.append(_shape(_footed(24), _look.shot_core, 9.0,
		{"flow": 0.5, "foot": SHOT_FOOT * 0.6, "flare": SHOT_FLARE}, Hellfire.PRIORITY + 2))
	_shot.append(_shape(_footed(40), _look.shot, 4.0,
		{"flow": 1.0, "foot": SHOT_FOOT, "flare": SHOT_FLARE}, Hellfire.PRIORITY + 2))
	_wall = _shape(_shaft(64), ZONE_COLOR, 1.6, {"soft": 0.0, "wall": 1.0}, BEACON_PRIORITY)
	_beacon = _shape(_shaft(12), ZONE_COLOR, 1.8, {"fade_top": 1.0}, BEACON_PRIORITY)
	_light = OmniLight3D.new()
	_light.omni_range = 45.0
	_light.light_color = _look.shot
	_light.position.y = 5.0
	add_child(_light)
	_eye_light = OmniLight3D.new()
	_eye_light.omni_range = 20.0
	_eye_light.omni_attenuation = 0.7
	_eye_light.position.y = 2.5
	add_child(_eye_light)
	show_sight(0.0, 0.0, 0.0)
	show_shot(-1.0)
	show_zone(0.0, Dials.of("evacuation_radius"))


## The stones take the ground's height: `height` is func(x, z) of the world, `at` where the origin stands.
func settle(height: Callable, at: Vector3) -> void:
	for i in PETALS:
		var out := _out(PETAL_TURN + TAU * i / PETALS) * SUNK.x
		_floor[i] = float(height.call(at.x + out.x, at.z + out.z)) - at.y


## deploy, lock_on, alarm, hush: 0 to 1; with deploy 0 the stones lie and only the thread of light and the ring are
## there. fade: how bright it still is, 0 takes it all away. alarm: how close the shot is. hush: the breath before it,
## when all but goes dark.
func show_sight(deploy: float, lock_on: float, fade: float, alarm := 0.0, hush := 0.0) -> void:
	var color: Color = (_look.cold as Color).lerp(_look.locked, lock_on)
	var calm := 1.0 - 0.92 * hush
	var there := fade > 0.0
	_stones.visible = there
	_mark.visible = there
	_funnel.visible = there
	_ground.set_shader_parameter("deploy", deploy)
	_ground.set_shader_parameter("lock_on", lock_on)
	_ground.set_shader_parameter("alarm", alarm)
	_ground.set_shader_parameter("sight", fade * calm)

	# The thread from orbit, and the shaft drawn down along it which narrows as the aim gets better.
	_stand(_mark, Vector3.ZERO, Vector3(0.0, SKY, 0.0), (0.18 + 0.08 * lock_on + 0.18 * alarm) * (1.0 - 0.7 * hush))
	_paint(_mark, color)
	_light_up(_mark, fade * calm * (0.7 + 0.15 * sin(_time * 2.4) + 0.25 * lock_on))
	var drawn := smoothstep(0.0, 0.25, deploy)
	var width := lerpf(lerpf(1.6, 3.0, drawn), 0.8, smoothstep(0.25, 1.0, deploy)) * (1.0 - 0.45 * lock_on)
	_stand(_funnel, Vector3(0.0, lerpf(KEY_LOW, 0.1, drawn), 0.0), Vector3(0.0, SKY, 0.0),
		width * (1.0 + 0.4 * alarm) * (1.0 - 0.85 * hush))
	_paint(_funnel, color)
	_light_up(_funnel, fade * calm * (0.16 + 0.16 * deploy + 0.18 * lock_on + 0.3 * alarm))

	var glow := fade * calm
	_eye_light.visible = glow > 0.001
	_eye_light.light_color = color
	_eye_light.light_energy = glow * (1.6 + 2.6 * deploy + 2.5 * alarm)
	_lens_light.set_shader_parameter("color", color)
	_lens_light.set_shader_parameter("energy", glow * (0.7 + 1.2 * deploy + 1.6 * alarm))
	_dish_light.set_shader_parameter("color", color)
	_dish_light.set_shader_parameter("energy", glow * (0.5 + 0.9 * deploy + 1.0 * alarm))

	var tips: Array[Vector3] = []
	var risen := PackedFloat32Array()
	for i in PETALS:
		var part := smoothstep(maxf(PETAL_AT[i] - PETAL_RISE, 0.0), PETAL_AT[i], deploy)
		risen.append(part)
		var petal := _petals[i]
		petal.transform = _petal(i, part, lock_on)
		tips.append(petal.transform * Vector3(0.0, -0.3, -TIP))
		_seams[i].set_shader_parameter("color", color)
		_seams[i].set_shader_parameter("energy", glow * (0.45 + 1.1 * part + 1.4 * alarm * part))
	_ground.set_shader_parameter("parts", risen)

	for i in PETALS:
		var next := (i + 1) % PETALS
		var both := smoothstep(0.85, 1.0, minf(risen[i], risen[next]))
		var ring := _rings[i]
		ring.visible = there and both > 0.01
		if ring.visible:
			_stand(ring, tips[i], tips[next], 0.11 + 0.08 * lock_on)
			_paint(ring, color)
			_light_up(ring, glow * both * (0.22 + 0.3 * lock_on + 0.4 * alarm) * (0.85 + 0.15 * sin(_time * 3.1 + i * 2.0)))
		var up := smoothstep(0.75, 1.0, risen[i])
		var ray := _rays[i]
		ray.visible = there and up > 0.01
		if ray.visible:
			_stand(ray, tips[i], Vector3(0.0, 0.3, 0.0), 0.12 + 0.12 * lock_on + 0.1 * alarm)
			_paint(ray, color)
			_light_up(ray, glow * up * (0.22 + 0.25 * lock_on + 0.4 * alarm) * (0.8 + 0.2 * sin(_time * 5.3 + i * 1.3)))

	# The broken ring climbs over them, and lies still and whole-looking once the gun has its point.
	var lift := smoothstep(0.0, 1.0, deploy)
	var still := smoothstep(0.0, 1.0, lock_on)
	var turn := _time * 0.35 * (1.0 - still) + PETAL_TURN * still
	_key.transform = Transform3D(Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, 0.3 * (1.0 - still))
		* Basis.from_scale(Vector3.ONE * lerpf(lerpf(1.0, 1.45, lift), 1.05, still)),
		Vector3(0.0, lerpf(lerpf(KEY_LOW, KEY_HIGH, lift), LOCKED.y, _snap(still)) + 0.18 * sin(_time * 0.9) * (1.0 - still), 0.0))


## How strong the shot is `since` seconds after the ship fired, 0 to 1.
static func shot_share(since: float) -> float:
	if since < 0.0:
		return 0.0
	return minf(since / SHOT_GROW, 1.0) * (1.0 - smoothstep(SHOT_HOLD, SHOT_HOLD + SHOT_FADE, since))


## since: seconds since the ship fired, below 0 before it has.
func show_shot(since: float) -> void:
	var share := shot_share(since)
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


## Away from the middle at this angle.
func _out(angle: float) -> Vector3:
	return Vector3(sin(angle), 0.0, cos(angle))


## Where stone `i` is: `part` risen, `lock_on` of the way into the aperture.
func _petal(i: int, part: float, lock_on: float) -> Transform3D:
	var rest := PETAL_TURN + TAU * i / PETALS
	# Each lies its own way, fallen.
	var odd := Vector3(sin(i * 2.7), sin(i * 4.1 + 1.0), sin(i * 5.9 + 2.0))
	var sunk := _turned(rest + odd.x * 0.09, 0.05 * odd.y, 0.09 * odd.z)
	# It comes out of the ground first and swings out after, and settles with a knock.
	var up := _snap(part)
	var away := smoothstep(0.25, 1.0, part)
	var shake := sin(_time * 37.0 + i) * 0.04 * part * (1.0 - part) * 4.0
	var bob := sin(_time * 0.8 + i * 1.9) * 0.22 * away * (1.0 - lock_on)
	var sway := sin(_time * 0.23) * 0.16 * away
	var hover := _turned(rest + sway, -HOVER_DIP, 0.06 * sin(_time * 0.5 + i))
	var basis := Basis(Quaternion(sunk).slerp(Quaternion(hover), smoothstep(0.2, 1.0, part)))
	var angle := rest + sway
	var out := lerpf(SUNK.x, HOVER.x, away)
	var height := lerpf(_floor[i] + SUNK.y, HOVER.y, up) + bob + shake
	if lock_on > 0.0:
		var shut := _snap(lock_on)
		var iris := _turned(rest, 0.0, 0.0).rotated(Vector3.UP, IRIS_TWIST)
		basis = Basis(Quaternion(basis).slerp(Quaternion(iris), clampf(shut, 0.0, 1.0)))
		angle = lerpf(angle, rest, smoothstep(0.0, 1.0, lock_on))
		out = lerpf(out, LOCKED.x, shut)
		height = lerpf(height, LOCKED.y, shut)
	return Transform3D(basis, _out(angle) * out + Vector3(0.0, height, 0.0))


## A stone's basis at this angle round the middle, its point (-Z) towards it, raised by `pitch`, rolled by `roll`.
func _turned(angle: float, pitch: float, roll: float) -> Basis:
	return Basis(Vector3.UP, angle) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, roll)


## Quick, a little past its place, and back.
func _snap(t: float) -> float:
	var rest := clampf(t, 0.0, 1.0) - 1.0
	return 1.0 + 2.4 * rest * rest * rest + 1.4 * rest * rest


## The stones of the model: the five round the lens, the dish, the lens and the hovering ring.
func _raise_stones(path: String) -> void:
	_stones = Node3D.new()
	add_child(_stones)
	var meshes := {}
	var scene := ModFiles.scene(path)
	if scene:
		var root := scene.instantiate()
		for part_name: String in ["petal", "dish", "lens", "key"]:
			var found := root.find_child(part_name, true, false) as MeshInstance3D
			if found:
				meshes[part_name] = found.mesh
		root.free()
	if meshes.size() < 4:
		push_warning("[finale] no sight model %s" % path)
	var parts: Array[MeshInstance3D] = []
	for part_name: String in ["dish", "lens", "key"] + ["petal", "petal", "petal", "petal", "petal"]:
		var mi := MeshInstance3D.new()
		mi.mesh = meshes.get(part_name)
		_stones.add_child(mi)
		parts.append(mi)
	_key = parts[2]
	_petals.assign(parts.slice(3))
	RelicMaterials.dress(_stones)
	_dish_light = _light_of(parts[0], _glow(0.0))
	_lens_light = _light_of(parts[1], _glow(1.0))
	_light_of(_key, _dish_light)
	for petal in _petals:
		_seams.append(_light_of(petal, _glow(0.0)))


func _glow(eye: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://src/client/sight_glow.gdshader")
	m.set_shader_parameter("color", _look.cold)
	m.set_shader_parameter("eye", eye)
	return m


## Puts `light` on the surfaces of the model that shine.
func _light_of(mi: MeshInstance3D, light: ShaderMaterial) -> ShaderMaterial:
	if mi.mesh:
		for i in mi.mesh.get_surface_count():
			var made := mi.mesh.surface_get_material(i)
			if made and made.resource_name.begins_with("sight_"):
				mi.set_surface_override_material(i, light)
	return light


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


## A shaft as _shaft's, with its rows close together at the bottom, where the shader spreads it over the ground.
func _footed(sides: int) -> ArrayMesh:
	const ROWS := 28
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for row in ROWS + 1:
		var y := pow(float(row) / ROWS, 4.0) - 0.5
		for s in sides:
			var a := TAU * s / sides
			vertices.append(Vector3(sin(a), y, cos(a)))
			normals.append(Vector3(sin(a), 0.0, cos(a)))
	for row in ROWS:
		for s in sides:
			var a := row * sides + s
			var b := row * sides + (s + 1) % sides
			indices.append_array(PackedInt32Array([a, a + sides, b, b, a + sides, b + sides]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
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
