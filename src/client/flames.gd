class_name Flames
extends MultiMeshInstance3D
## Client: little flames on every burning body, enemy or player: one MultiMesh for all of them, one
## instance per body, and the shader makes each instance's tongues of flame rise and die. So a burning crowd
## costs one draw call and no node per body. A body burns when it has an effect with `flames` (EffectDef).
## The "particle amount" graphics setting sets how many tongues a body gets; the effects slider and a busy
## fight (EffectLoad) thin them out and dim them, the fight never on or around the watched player.
## The World adds it after the enemy view, so that bodies are where this frame draws them.

## Tongues on a body as slim as a player, before the settings thin them; bigger bodies get more.
const PER_BODY := 7
const MAX_PER_BODY := 18
## A player's body (its collision capsule).
const PLAYER_RADIUS := 0.4
const PLAYER_HEIGHT := 1.8

var world: World
## Tongues shown in the last frame, over all bodies.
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
	material.shader = preload("res://src/client/flames.gdshader")
	material_override = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Bodies are anywhere on the map, and tongues reach beyond their quads: never culled by a box.
	custom_aabb = AABB(Vector3(-4000.0, -1000.0, -4000.0), Vector3(8000.0, 2000.0, 8000.0))


## The colour of the flames of a body with the effects `indices` (Effects.defs()), that of the one with the
## highest priority among them that burns; null if none does.
static func color_of(indices: Array) -> Variant:
	var best: EffectDef = null
	var defs := Effects.defs()
	for e: int in indices:
		if defs[e].flames and (best == null or defs[e].priority > best.priority):
			best = defs[e]
	return best.color if best else null


func _process(delta: float) -> void:
	if world == null or world.enemy_view == null:
		return
	if not world.paused:
		_clock = fposmod(_clock + delta, 3600.0)
	var material := material_override as ShaderMaterial
	material.set_shader_parameter("clock", _clock)
	var camera := get_viewport().get_camera_3d()
	if camera:
		material.set_shader_parameter("hero", EffectLoad.focus if EffectLoad.focus.is_finite() else camera.global_position)
	var bodies: Array = world.enemy_view.burning + _burning_players()
	var mm := multimesh
	while mm.instance_count < bodies.size():
		mm.instance_count *= 2
	var n := 0
	shown = 0
	var intensity := float(Settings.values.effects_intensity)
	for body: Array in bodies:
		var at: Transform3D = body[0]
		var middle := at.origin + Vector3(0.0, body[2] * 0.5, 0.0)
		var protected := EffectLoad.protected([middle])
		var phase := fposmod(int(body[3]) * 0.618, 1.0)
		var full := Graphics.particles(roundi(PER_BODY * clampf(body[1] / 0.45, 1.0, 2.5)))
		# The fraction left over goes to some bodies and not others, always the same ones.
		var count := mini(floori(full * intensity * (1.0 if protected else EffectLoad.level) + phase), MAX_PER_BODY)
		if count <= 0:
			continue
		mm.set_instance_transform(n, at)
		mm.set_instance_color(n, Color(body[4], EffectLoad.shine([middle])))
		mm.set_instance_custom_data(n, Color(body[1], body[2], count, phase))
		shown += count
		n += 1
	mm.visible_instance_count = n


## Like EnemyView.burning, for the players drawn.
func _burning_players() -> Array:
	var out: Array = []
	for p: Player in world.players.values():
		if not p.alive or p.effects.is_empty() or (p.visual and not p.visual.visible):
			continue
		var color: Variant = color_of(p.effects.keys())
		if color != null:
			var at := p.visual.global_transform if p.visual else Transform3D(Basis.IDENTITY, p.position)
			out.append([at, PLAYER_RADIUS * p.size_scale(), PLAYER_HEIGHT * p.size_scale(), p.peer_id % 1000, color])
	return out


## MAX_PER_BODY unit quads standing on their middle point; UV2.x numbers them.
static func _mesh() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var numbers := PackedVector2Array()
	var indices := PackedInt32Array()
	for i in MAX_PER_BODY:
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
			vertices.append(Vector3(corner.x - 0.5, corner.y - 0.25, 0.0))
			uvs.append(corner)
			numbers.append(Vector2(i, 0.0))
		for k: int in [0, 1, 2, 0, 2, 3]:
			indices.append(i * 4 + k)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = numbers
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
