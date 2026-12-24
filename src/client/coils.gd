class_name Coils
extends MultiMeshInstance3D
## Client: threads of liquid that wind round every body under an effect with `coils` (EffectDef), one for each of its stacks,
## in its colour, and drip. One MultiMesh for all of them, one instance per body, as Flames has it.
## The World adds it after the enemy view, so that bodies are where this frame draws them.

## Threads a body can have, however many stacks; the drops that go with them; and into how many pieces a thread bends.
const MOST := 8
const DROPS := 10
const PIECES := 18

var world: World
## Threads shown in the last frame, over all bodies.
var shown := 0
var _clock := 0.0


func _init() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = _mesh()
	mm.instance_count = 32
	mm.visible_instance_count = 0
	multimesh = mm
	var material := ShaderMaterial.new()
	material.shader = preload("res://src/client/coils.gdshader")
	material_override = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Bodies are anywhere on the map: never culled by a box.
	custom_aabb = AABB(Vector3(-4000.0, -1000.0, -4000.0), Vector3(8000.0, 2000.0, 8000.0))


## Of the effects on a body, pairs of an index of Effects.defs() and its stacks, the one with the highest priority that has
## coils: [its colour, its stacks]; empty if none has.
static func of(pairs: PackedByteArray) -> Array:
	var best: EffectDef = null
	var stacks := 0
	var defs := Effects.defs()
	for k in range(0, pairs.size() - 1, 2):
		var def := defs[pairs[k]] if pairs[k] < defs.size() else null
		if def and def.coils and (best == null or def.priority > best.priority):
			best = def
			stacks = pairs[k + 1]
	return [best.color, stacks] if best else []


func _process(delta: float) -> void:
	if world == null or world.enemy_view == null:
		return
	if not world.paused:
		_clock = fposmod(_clock + delta, 3600.0)
	(material_override as ShaderMaterial).set_shader_parameter("clock", _clock)
	var bodies: Array = (world.enemy_view.coiled + _coiled_players()) if float(Settings.values.effects_intensity) > 0.0 else []
	var mm := multimesh
	while mm.instance_count < bodies.size():
		mm.instance_count *= 2
	shown = 0
	for n in bodies.size():
		var body: Array = bodies[n]
		var count := mini(body[5], MOST)
		mm.set_instance_transform(n, body[0])
		mm.set_instance_color(n, body[4])
		mm.set_instance_custom_data(n, Color(body[1], body[2], count, fposmod(int(body[3]) * 0.618, 1.0)))
		shown += count
	mm.visible_instance_count = bodies.size()


## Like EnemyView.coiled, for the players drawn.
func _coiled_players() -> Array:
	var out: Array = []
	for p: Player in world.players.values():
		if not p.alive or p.effects.is_empty() or (p.visual and not p.visual.visible):
			continue
		var pairs := PackedByteArray()
		for e: int in p.effects:
			pairs.append_array([e, clampi(int(p.effects[e][1]), 0, 255)])
		var coil := of(pairs)
		if not coil.is_empty():
			var at := p.visual.global_transform if p.visual else Transform3D(Basis.IDENTITY, p.position)
			out.append([at, Flames.PLAYER_RADIUS * p.size_scale(), Flames.PLAYER_HEIGHT * p.size_scale(), p.peer_id % 1000, coil[0], coil[1]])
	return out


## MOST ribbons and DROPS quads for the shader to place: across, along; UV: the same from 0 to 1; UV2: number, a drop or not.
static func _mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in MOST + DROPS:
		var pieces := PIECES if i < MOST else 1
		for piece in pieces:
			for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
				var along := (piece + corner.y) / pieces
				st.set_uv(Vector2(corner.x, along))
				st.set_uv2(Vector2(i, 0.0) if i < MOST else Vector2(i - MOST, 1.0))
				st.add_vertex(Vector3(corner.x * 2.0 - 1.0, along, 0.0))
	st.index()
	return st.commit()
