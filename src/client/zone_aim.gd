class_name ZoneAim
extends Node3D
## Owning client: choosing where an ability with a zone (AbilityDef.zone) goes off. Its key shows a circle on the ground
## under the crosshair, clear inside with a bright rim; CONFIRM uses it there, CANCEL or the key again puts it away.
## Only the choice: the server finds the place by itself from the aim of the frame that uses it (World.zone_point).

const CONFIRM := "zone_confirm"
const CANCEL := "zone_cancel"
## The circle's mesh: corners round it, and rings from its middle to its rim, close enough to bend over the terrain.
const SEGMENTS := 96
const RINGS := 20
const CURTAIN_RINGS := 3
## Behind grass, rocks and hills it shines through with this much of its strength.
const THROUGH := 0.35
## A place this much higher than the terrain is on top of something, metres.
const ON_TOP := 0.4

const CIRCLE_SHADER: Shader = preload("res://src/client/zone_circle.gdshader")

static var _circle: ArrayMesh
static var _through: Shader

## The ability a place is chosen for, "" for none.
var ability := ""
## Whichever of the two buttons was pressed for a zone does nothing else until it is let go.
var _taken: Array[String] = []
var _mark: MeshInstance3D


func _init() -> void:
	top_level = true
	visible = false


func active() -> bool:
	return ability != ""


func begin(id: String) -> void:
	ability = id


func stop() -> void:
	ability = ""
	visible = false


## Every input frame, before the abilities are read. True: the place is chosen.
func read_buttons() -> bool:
	_taken = _taken.filter(func(a: String) -> bool: return Gamepad.pressed(a))
	if not active():
		return false
	var chosen := false
	for a: String in [CONFIRM, CANCEL]:
		if Gamepad.just_pressed(a):
			_taken.append(a)
			chosen = chosen or a == CONFIRM
			if a == CANCEL:
				stop()
	return chosen and active()


## Whether the ability's own button is busy with a zone.
func takes(id: String) -> bool:
	var own := AbilityBinds.action(id)
	return _taken.any(func(a: String) -> bool:
		return Binds.same(Binds.event_of(a), Binds.event_of(own)) or Binds.same(Binds.pad_of(a), Binds.pad_of(own)))


## Every drawn frame: the circle lies where the ability would go off now. drawn_off: how far from its
## place in the last tick the player is drawn, so that the circle moves as smoothly as he does.
func follow(world: World, peer_id: int, drawn_off := Vector3.ZERO) -> void:
	visible = active()
	if not visible:
		return
	var def: AbilityDef = Content.abilities[ability]
	if _mark == null:
		_mark = _make()
		for m: ShaderMaterial in [_mark.material_override, _mark.material_override.next_pass]:
			GroundBlend.register(m)
		add_child(_mark)
	var at := world.zone_point({"kind": "player", "id": peer_id}, def.reach)
	var over := at.y - world.level.layout.terrain_at(at.x, at.z)
	var p: Player = world.players.get(peer_id)
	_dress(_mark, def.color, def.zone_at(p.level_of(ability, "radius") if p else 1), over if over > ON_TOP else 0.0)
	global_position = at + drawn_off


## One that lies flat in the middle of `parent`, knowing no terrain: for EffectWarmup.
static func sample(parent: Node3D) -> void:
	parent.add_child(_make())


## The same circle for something else that takes up a place on the ground, bent over the terrain: hand it to dress() to
## change it. curtain: how high the light on its rim stands, metres.
static func circle(color: Color, radius: float, strength := 1.0, curtain := 1.6) -> MeshInstance3D:
	var mark := _make()
	var m := mark.material_override as ShaderMaterial
	while m:
		GroundBlend.register(m)
		m.set_shader_parameter("curtain", curtain)
		m = m.next_pass as ShaderMaterial
	dress(mark, color, radius, strength)
	return mark


## strength: how bright it is, 0 for not at all.
static func dress(mark: MeshInstance3D, color: Color, radius: float, strength: float) -> void:
	_dress(mark, color, radius, 0.0)
	var m := mark.material_override as ShaderMaterial
	m.set_shader_parameter("strength", strength)
	(m.next_pass as ShaderMaterial).set_shader_parameter("strength", strength * THROUGH)


## Drawn twice: as it lies there, and faintly through whatever hides it. After the fog, which would swallow it.
static func _make() -> MeshInstance3D:
	if _through == null:
		_through = Shader.new()
		_through.code = CIRCLE_SHADER.code.replace("depth_draw_never", "depth_draw_never, depth_test_disabled")
	var mark := MeshInstance3D.new()
	mark.mesh = _mesh()
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The shader moves its corners: never culled by where they were.
	mark.custom_aabb = AABB(Vector3(-60.0, -60.0, -60.0), Vector3(120.0, 120.0, 120.0))
	var seen := ShaderMaterial.new()
	seen.shader = CIRCLE_SHADER
	var hidden := ShaderMaterial.new()
	hidden.shader = _through
	hidden.set_shader_parameter("strength", THROUGH)
	for m: ShaderMaterial in [seen, hidden]:
		m.render_priority = VoidFog.PRIORITY + 2
	seen.next_pass = hidden
	mark.material_override = seen
	return mark


static func _dress(mark: MeshInstance3D, color: Color, radius: float, lift: float) -> void:
	var m := mark.material_override as ShaderMaterial
	while m:
		m.set_shader_parameter("color", color)
		m.set_shader_parameter("radius", radius)
		m.set_shader_parameter("lift", lift)
		m = m.next_pass as ShaderMaterial


## A disc of radius 1 and the curtain on its rim (zone_circle.gdshader).
static func _mesh() -> ArrayMesh:
	if _circle:
		return _circle
	var corners := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var rows: Array[Vector2] = []
	for k in RINGS + 1:
		rows.append(Vector2(float(k) / RINGS, 0.0))
	for k in CURTAIN_RINGS:
		rows.append(Vector2(1.0, float(k + 1) / CURTAIN_RINGS))
	for row in rows.size():
		for i in SEGMENTS + 1:
			var turn := TAU * i / SEGMENTS
			corners.append(Vector3(cos(turn), 0.0, sin(turn)) * rows[row].x)
			uvs.append(rows[row])
			if row > 0 and i > 0:
				var a := row * (SEGMENTS + 1) + i
				var b := a - SEGMENTS - 1
				indices.append_array([a, a - 1, b, b, a - 1, b - 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = corners
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	_circle = ArrayMesh.new()
	_circle.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return _circle
