extends Node3D
## Client: the rows of one sown field of the Barren Fields (barren_fields_sowing.gd): the stalks, turned after the
## heroes by their shader, cut where the furrow's side was cut, lain down once the field has woken, and the dust and
## the dry rush of it waking. Nothing of where they look is sent: every client turns them after the heroes it draws.

const Sowing := preload("barren_fields_sowing.gd")
const StalkShader := preload("barren_fields_stalk.gdshader")
const MODELS: Array[String] = ["res://mods/core/models/barren_fields/stalk_a.glb",
	"res://mods/core/models/barren_fields/stalk_b.glb", "res://mods/core/models/barren_fields/stalk_c.glb",
	"res://mods/core/models/barren_fields/stalk_d.glb"]
## Stalks along a row, metres apart.
const SPACING := 0.55
const SEEN := 170.0
## Seconds the field takes to lie down.
const FALL := 1.6

var entity: Dictionary
var _field: Dictionary = {}
var _material: ShaderMaterial
var _world: World
var _stir := 0.0
var _slump := 0.0
var _woke := -1.0
var _cuts := 0
var _last := Vector3.ZERO


func _init(p_entity: Dictionary = {}) -> void:
	entity = p_entity


func _ready() -> void:
	var node: Node = self
	while node != null and not node is World:
		node = node.get_parent()
	_world = node as World
	if _world == null or _world.level == null or _world.level.layout == null:
		return
	var sown: Array = _world.level.layout.notes.get("bf_sown", [])
	var index := int(entity.get("state", {}).get("i", -1))
	if index < 0 or index >= sown.size():
		return
	_field = sown[index]
	_material = ShaderMaterial.new()
	_material.shader = StalkShader
	_plant()
	# Already woken when this client came in: lying, with no show of it.
	_woke = float(entity.state.get("woke", -1.0))
	_slump = 1.0 if _woke >= 0.0 else 0.0


## The stalks of the field, in four sheets so that what is behind the camera is not drawn.
func _plant() -> void:
	var store: Vector2 = _field.store
	var half: Vector2 = _field.half
	var axis: int = _field.axis
	var layout := _world.level.layout
	var sheets: Array = []
	for k in 4 * MODELS.size():
		sheets.append([])
	var rows := int(half[1 - axis] / Sowing.ROW)
	var count := int(half[axis] * 2.0 / SPACING)
	var seed := int(absf(store.x) * 31.0 + absf(store.y) * 17.0)
	for r in range(-rows, rows + 1):
		for c in count:
			var at := store
			at[1 - axis] += r * Sowing.ROW + (LevelNoise.hash2(c, r, seed) - 0.5) * 0.4
			at[axis] += -half[axis] + (c + LevelNoise.hash2(c, r, seed + 1)) * SPACING
			if LevelNoise.hash2(c, r, seed + 2) < 0.09 or Sowing.in_furrow(_field, at):
				continue
			var y := layout.terrain_at(at.x, at.y)
			# Not one height: whole stretches of a row came up low, and here and there one lies where it fell.
			var tall := (0.72 + 0.45 * LevelNoise.hash2(c, r, seed + 3)) * (0.8 + 0.4 * LevelNoise.hash2(c / 7, r, seed + 7))
			var quarter := (1 if at.x > store.x else 0) + (2 if at.y > store.y else 0)
			var model := mini(int(LevelNoise.hash2(c, r, seed + 4) * MODELS.size()), MODELS.size() - 1)
			var stood := Basis.from_scale(Vector3(tall, tall, tall))
			if LevelNoise.hash2(c, r, seed + 8) < 0.06:
				stood = Basis(Vector3.FORWARD, 1.35 + 0.2 * LevelNoise.hash2(c, r, seed + 9)) * stood
			sheets[quarter * MODELS.size() + model].append([Transform3D(stood, Vector3(at.x - store.x, y - position.y, at.y - store.y)),
				Color(LevelNoise.hash2(c, r, seed + 5), LevelNoise.hash2(c, r, seed + 6), 0.0)])
	var meshes: Array[Mesh] = []
	for path in MODELS:
		var scene: Node = (load(path) as PackedScene).instantiate()
		var found := scene.find_children("*", "MeshInstance3D", true, false)
		meshes.append((found[0] as MeshInstance3D).mesh)
		scene.free()
	for k in sheets.size():
		var list: Array = sheets[k]
		if list.is_empty():
			continue
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.use_custom_data = true
		multi.mesh = meshes[k % MODELS.size()]
		multi.instance_count = list.size()
		for i in list.size():
			multi.set_instance_transform(i, list[i][0])
			multi.set_instance_custom_data(i, list[i][1])
		var drawn := MultiMeshInstance3D.new()
		drawn.multimesh = multi
		drawn.material_override = _material
		drawn.visibility_range_end = SEEN
		drawn.visibility_range_end_margin = 20.0
		drawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(drawn)


func _process(delta: float) -> void:
	if _material == null or not is_instance_valid(_world) or _world.level == null:
		return
	var state: Dictionary = entity.get("state", {})
	var heroes := PackedVector3Array()
	var rushed := false
	for p: Player in _world.players.values():
		if not p.alive:
			continue
		var at := p.global_position
		if heroes.size() < 8:
			heroes.append(at)
		var flat := Vector2(at.x, at.z)
		if Sowing.in_field(_field, flat) and not Sowing.in_furrow(_field, flat) and Vector2(p.velocity.x, p.velocity.z).length() > Sowing.SLOW:
			rushed = true
	_material.set_shader_parameter("hero_count", heroes.size())
	heroes.resize(8)
	_material.set_shader_parameter("heroes", heroes)

	var woke := float(state.get("woke", -1.0))
	if woke >= 0.0 and _woke < 0.0:
		_wake_show(state.get("at", global_position))
	_woke = woke
	_slump = move_toward(_slump, 1.0 if woke >= 0.0 else 0.0, delta / FALL)
	_material.set_shader_parameter("slump", _slump * _slump * (3.0 - 2.0 * _slump))

	var was := _stir
	_stir = move_toward(_stir, 1.0 if rushed and woke < 0.0 else 0.0, delta * 4.0)
	_material.set_shader_parameter("stir", _stir)
	if was == 0.0 and _stir > 0.0 and _world.local_player != null:
		Sfx.play_at("bf_rustle", _world.local_player.global_position)

	var cuts: Array = state.get("cut", [])
	if cuts.size() != _cuts or not cuts.is_empty() and cuts.back() != _last:
		_cuts = cuts.size()
		_last = cuts.back() if not cuts.is_empty() else Vector3.ZERO
		var told := PackedVector3Array(cuts)
		var n := told.size()
		told.resize(48)
		_material.set_shader_parameter("cuts", told)
		_material.set_shader_parameter("cut_count", n)


## The field wakes round `at`: dust thrown up out of the rows, and the dry rush of them.
func _wake_show(at: Vector3) -> void:
	Sfx.play_at("bf_wake", at)
	var dust := CPUParticles3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(1.6, 1.6)
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	look.billboard_keep_scale = true
	look.vertex_color_use_as_albedo = true
	var puff := GradientTexture2D.new()
	puff.fill = GradientTexture2D.FILL_RADIAL
	puff.fill_from = Vector2(0.5, 0.5)
	puff.fill_to = Vector2(1.0, 0.5)
	var fade := Gradient.new()
	fade.set_color(0, Color(1.0, 1.0, 1.0, 0.8))
	fade.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	puff.gradient = fade
	look.albedo_texture = puff
	quad.material = look
	dust.mesh = quad
	dust.one_shot = true
	dust.explosiveness = 0.85
	dust.amount = 60
	dust.lifetime = 2.4
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	dust.emission_box_extents = Vector3(9.0, 0.2, 9.0)
	dust.direction = Vector3.UP
	dust.spread = 35.0
	dust.initial_velocity_min = 0.8
	dust.initial_velocity_max = 2.6
	dust.gravity = Vector3(0.0, -0.9, 0.0)
	dust.scale_amount_min = 0.5
	dust.scale_amount_max = 1.6
	dust.color = Color(0.33, 0.26, 0.19, 0.55)
	dust.emitting = true
	add_child(dust)
	dust.global_position = at + Vector3(0.0, 0.3, 0.0)
	get_tree().create_timer(4.0).timeout.connect(dust.queue_free)
