extends RefCounted
## The client's side of the watchtowers (city_watch.gd): the lamp that turns after its beam, the broken one left of
## it, and the word on the screen of a hero who stands in the light.

const Watch := preload("city_watch.gd")
const BeamShader := preload("city_beam.gdshader")


static func lamp(entity: Dictionary) -> Node3D:
	var node := Lamp.new()
	node.entity = entity
	return node


static func dark(entity: Dictionary) -> Node3D:
	var node := Broken.new()
	node.entity = entity
	return node


static func warning() -> RefCounted:
	return Warning.new()


class Lamp:
	extends Node3D
	## How bright the disc under the beam is.
	const POOL_ENERGY := 0.22
	var entity: Dictionary
	var _world: World
	var _head: Node3D
	var _light: SpotLight3D
	var _cone: MeshInstance3D
	var _beam: ShaderMaterial
	var _pool: Decal
	var _lens: StandardMaterial3D
	var _called := -1.0e9
	var _color := Watch.COLD

	func _ready() -> void:
		_world = Watch.world_of(self)
		_lens = StandardMaterial3D.new()
		_lens.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_lens.albedo_color = Watch.COLD
		_head = Watch.head(_lens)
		_head.position.y = Watch.HALF
		add_child(_head)
		_light = SpotLight3D.new()
		_light.light_color = Watch.COLD
		_light.light_energy = 16.0
		_light.light_specular = 0.2
		_light.spot_attenuation = 0.25
		_light.spot_angle_attenuation = 1.1
		_light.shadow_enabled = true
		_light.distance_fade_enabled = true
		_light.distance_fade_begin = 90.0
		_light.distance_fade_shadow = 55.0
		_light.distance_fade_length = 20.0
		_light.position.z = -0.8
		_head.add_child(_light)
		var mesh := CylinderMesh.new()
		# A cone a metre long, its tip at the lamp: scaled to reach the ground.
		mesh.top_radius = 0.06
		mesh.bottom_radius = 1.0
		mesh.height = 1.0
		mesh.radial_segments = 24
		mesh.rings = 6
		mesh.cap_top = false
		mesh.cap_bottom = false
		_beam = ShaderMaterial.new()
		_beam.shader = BeamShader
		_cone = MeshInstance3D.new()
		_cone.mesh = mesh
		_cone.material_override = _beam
		_cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_cone.top_level = true
		add_child(_cone)
		# Where the beam stands: a soft disc laid over whatever is there (ground, stairs, a roof), so that its edge is
		# read from the street and one can step out of it.
		_pool = Decal.new()
		_pool.size = Vector3(Watch.RADIUS * 2.3, 7.0, Watch.RADIUS * 2.3)
		_pool.texture_albedo = _disc(false)
		_pool.texture_emission = _disc(true)
		_pool.albedo_mix = 0.0
		_pool.emission_energy = POOL_ENERGY
		_pool.distance_fade_enabled = true
		_pool.distance_fade_begin = 110.0
		_pool.distance_fade_length = 30.0
		_pool.top_level = true
		add_child(_pool)
		_called = float(entity.get("state", {}).get("lock_at", -1.0e9))

	## The beam's footprint: nearly even, a little brighter before the rim, and gone softly just past it. As a mask
	## its alpha carries the shape, as a light its grey does.
	static func _disc(light: bool) -> GradientTexture2D:
		var ramp := Gradient.new()
		ramp.offsets = PackedFloat32Array([0.0, 0.66, 0.82, 1.0])
		var levels := [0.5, 0.62, 0.8, 0.0]
		var colors := PackedColorArray()
		for v: float in levels:
			colors.append(Color(v, v, v, 1.0) if light else Color(1, 1, 1, v))
		ramp.colors = colors
		var out := GradientTexture2D.new()
		out.gradient = ramp
		out.width = 128
		out.height = 128
		out.fill = GradientTexture2D.FILL_RADIAL
		out.fill_from = Vector2(0.5, 0.5)
		out.fill_to = Vector2(1.0, 0.5)
		return out

	func _process(delta: float) -> void:
		if _world == null or _world.level == null or _world.level.layout == null:
			return
		var state: Dictionary = entity.get("state", {})
		var time := _world.run_time
		var at := Watch.spot(state, time)
		at.y = _world.level.height_at(at.x, at.z)
		var from := global_position + Vector3(0.0, Watch.HALF, 0.0)
		var to := at - from
		var far := to.length()
		if far < 1.0:
			return
		var dir := to / far
		_head.global_basis = Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT)
		_light.spot_range = far + 8.0
		_light.spot_angle = rad_to_deg(atan(Watch.RADIUS * 1.3 / far))
		# The cone reaches a little under the ground, where the shader lets it fade out.
		var length := far + 1.5
		var across := Watch.RADIUS * length / far
		var side := dir.cross(Vector3.UP).normalized()
		var shape := Basis(side * across, -dir * length, side.cross(-dir).normalized() * across)
		_cone.global_transform = Transform3D(shape, from + dir * (length * 0.5))
		_pool.global_position = at
		var want := Watch.RED if Watch.locked(state, time) else Watch.COLD
		_color = _color.lerp(want, minf(delta * 8.0, 1.0))
		_light.light_color = _color
		_pool.modulate = _color
		_lens.albedo_color = _color * 2.2
		_beam.set_shader_parameter("color", _color)
		var called := float(state.get("lock_at", -1.0e9))
		if called > _called:
			_called = called
			if time - called < 2.0:
				Sfx.play_at("watch_bell", from)


class Broken:
	extends Node3D
	var entity: Dictionary

	func _ready() -> void:
		var glass := StandardMaterial3D.new()
		glass.albedo_color = Color(0.03, 0.035, 0.05)
		glass.roughness = 0.2
		var hung := Watch.head(glass)
		hung.position.y = Watch.HALF
		# Hanging, as it was left.
		hung.rotation = Vector3(-1.25, float(entity.get("id", 0)) * 2.4, 0.2)
		add_child(hung)
		var world := Watch.world_of(self)
		if world and world.run_time - float(entity.get("state", {}).get("at", -1.0e9)) < 2.0:
			Sfx.play_at("watch_break", global_position)


## The word on the screen of a hero in the light: how close the tower is to seeing them.
class Warning:
	extends RefCounted
	## Seconds out of the light before the player is lost, and how far the tower had to get to be worth telling.
	const LOST_AFTER := 0.35
	const HEARD := 0.3
	var _box: VBoxContainer
	var _bar: ProgressBar
	var _seen := 0.0
	## The hum of the lamp that holds the player, its loudness at full, and the seconds since the light was last on them.
	var _hum: AudioStreamPlayer
	var _loud := 1.0
	var _away := 0.0
	var _held := false

	func attach(hud: Node) -> void:
		_box = VBoxContainer.new()
		_box.name = "CityWatch"
		_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		_box.offset_left = -140.0
		_box.offset_right = 140.0
		_box.offset_top = 170.0
		_box.add_theme_constant_override("separation", 4)
		var word := Label.new()
		word.text = "HUD_CITY_WATCH"
		word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		word.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.04, 0.9))
		word.add_theme_constant_override("outline_size", 6)
		_box.add_child(word)
		_bar = ProgressBar.new()
		_bar.show_percentage = false
		_bar.max_value = 1.0
		_bar.step = 0.0
		_bar.custom_minimum_size = Vector2(240, 6)
		_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var back := StyleBoxFlat.new()
		back.bg_color = Color(0.02, 0.02, 0.04, 0.6)
		var fill := StyleBoxFlat.new()
		fill.bg_color = Color.WHITE
		_bar.add_theme_stylebox_override("background", back)
		_bar.add_theme_stylebox_override("fill", fill)
		_box.add_child(_bar)
		_box.visible = false
		hud.add_child(_box)

	func tick(world: World, delta: float) -> void:
		if not is_instance_valid(_box):
			return
		var p: Player = world.local_player
		var caught := false
		var lit := false
		if p and p.alive and world.level and world.entities:
			for e: Dictionary in world.entities.list.values():
				if e.def != Watch.LAMP:
					continue
				var middle := Watch.spot(e.state, world.run_time)
				if Watch.lit(world, (e.position as Vector3) + Vector3(0.0, Watch.HALF, 0.0), middle, p.position):
					lit = true
					caught = caught or Watch.locked(e.state, world.run_time)
		if lit and _seen <= 0.0:
			Sfx.play_at("watch_sweep", p.position)
		_seen = minf(_seen + delta / Watch.NOTICE, 1.0) if lit else maxf(_seen - delta * Watch.CALM / Watch.NOTICE, 0.0)
		_hear(p, lit or caught, delta)
		_box.visible = _seen > 0.0
		_bar.value = 1.0 if caught else _seen
		_box.modulate = Watch.RED if caught or _seen >= 1.0 else Watch.COLD

	## The hum grows while the light is on the player; only one that had them a while says that it lost them, and not
	## for a step over the rim of the beam.
	func _hear(p: Player, held: bool, delta: float) -> void:
		var alive := p != null and p.alive
		_away = 0.0 if held else _away + delta
		# Set only in the light: what is left of the bar fading out is not being held again.
		_held = alive and (_held or (held and _seen >= HEARD))
		if _held and _away >= LOST_AFTER:
			_held = false
			Sfx.play("watch_lose")
		var on := alive and _away < LOST_AFTER
		if on and not is_instance_valid(_hum):
			_hum = Sfx.loop("watch_hold", _box) as AudioStreamPlayer
			if _hum:
				_loud = _hum.volume_linear
		elif not on and is_instance_valid(_hum):
			_hum.queue_free()
			_hum = null
		if is_instance_valid(_hum):
			_hum.volume_linear = _loud * clampf(_seen, 0.2, 1.0) * clampf(1.0 - _away / LOST_AFTER, 0.0, 1.0)
