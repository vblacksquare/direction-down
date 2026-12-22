class_name Fx
## Small client-side visual effects: damage numbers, tracers, bursts.

const MAX_NUMBERS := 60

static var _numbers := 0


static func damage_number(parent: Node3D, pos: Vector3, amount: float, crits: int, on_player: bool, dtype: String) -> void:
	if _numbers >= MAX_NUMBERS or amount < 0.5:
		return
	_numbers += 1
	var label := Label3D.new()
	label.text = str(roundi(amount)) + ("!" if crits > 1 else "")
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.fixed_size = true
	label.pixel_size = 0.0012
	label.font = HudStyle.display()
	label.font_size = 40 if crits == 0 else 56
	label.outline_size = 7
	label.outline_modulate = Color(Ink.INK, 0.9)
	if on_player:
		label.modulate = Ink.BLOOD
	elif crits > 0:
		label.modulate = HudStyle.GOLD
	elif dtype == "magical":
		label.modulate = Ink.SPIRIT
	else:
		label.modulate = Ink.BONE
	# Counted until it goes, also when the match it is in is left.
	label.tree_exiting.connect(func() -> void: _numbers -= 1)
	parent.add_child(label)
	label.position = pos + Vector3(randf_range(-0.3, 0.3), 0.3, randf_range(-0.3, 0.3))
	var tw := label.create_tween()
	tw.set_parallel(true)
	tw.tween_property(label, "position", label.position + Vector3(0.0, 1.0, 0.0), 0.7)
	tw.tween_property(label, "modulate:a", 0.0, 0.7).set_delay(0.25)
	if crits > 0:
		# Crits pop: start larger and settle.
		label.scale = Vector3.ONE * 1.4
		tw.tween_property(label, "scale", Vector3.ONE, 0.18)
	tw.chain().tween_callback(label.queue_free)


## `shine` here and below: how bright, 0.5 to 1 (EffectLoad.shine).
static func tracer(parent: Node3D, from: Vector3, to: Vector3, shine: float = 1.0) -> void:
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES, Palette.unshaded(EffectLoad.dim(Palette.PLAYER_NEON, shine)))
	mesh.surface_add_vertex(from)
	mesh.surface_add_vertex(to)
	mesh.surface_end()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	parent.get_tree().create_timer(0.05).timeout.connect(mi.queue_free)


static func burst(parent: Node3D, pos: Vector3, kind: String, shine: float = 1.0) -> void:
	var mi := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.35
	sphere.height = 0.7
	mi.mesh = sphere
	mi.material_override = Palette.glow(Color(0.5, 0.7, 1.0) if kind == "shock" else \
		Color(0.25, 0.55, 1.0) if kind == "shield" else Palette.PLAYER_NEON, 4.0 * shine)
	parent.add_child(mi)
	mi.position = pos
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3.ONE * 2.0, 0.15)
	tw.tween_callback(mi.queue_free)


## Jagged lightning from one point to each of the targets, raised so the bodies don't hide it.
static func arcs(parent: Node3D, from: Vector3, targets: Array, shine: float = 1.0) -> void:
	var mesh := ImmediateMesh.new()
	# Its own material: the shared glow materials are cel-shaded ShaderMaterials that cull back faces.
	var color := Color(0.65, 0.8, 1.0)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 4.0 * shine
	material.cull_mode = BaseMaterial3D.CULL_DISABLED  # flat strips, seen from both sides
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, material)
	var lift := Vector3(0.0, 0.45, 0.0)
	for to: Vector3 in targets:
		var last := from + lift
		var steps := 6
		for i in range(1, steps + 1):
			var p := (from + lift).lerp(to + lift, float(i) / steps)
			if i < steps:
				p += Vector3(randf_range(-0.3, 0.3), randf_range(-0.2, 0.4), randf_range(-0.3, 0.3))
			# Two crossed strips, so the bolt has width from any angle.
			var along := (p - last).normalized()
			var side := along.cross(Vector3.UP).normalized() * 0.04
			for w: Vector3 in [side, along.cross(side)]:
				for v: Vector3 in [last - w, last + w, p + w, last - w, p + w, p - w]:
					mesh.surface_add_vertex(v)
			last = p
	mesh.surface_end()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	parent.get_tree().create_timer(0.15).timeout.connect(mi.queue_free)


## A heavy blade meeting a body: a white streak along the cut and sparks thrown on past it. dir: the way the
## blade moves; power 1 is an ordinary blow.
static func impact(parent: Node3D, pos: Vector3, dir: Vector3, power: float, sparks: bool = true,
		shine: float = 1.0) -> void:
	var cut := MeshInstance3D.new()
	var streak := SphereMesh.new()
	streak.radius = 0.5
	streak.height = 1.0
	streak.radial_segments = 8
	streak.rings = 4
	cut.mesh = streak
	cut.material_override = Palette.unshaded(EffectLoad.dim(Color(0.9, 0.98, 1.0), shine))
	cut.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(cut)
	# Its long axis (X) along the cut, tipped a little, never twice the same.
	var along := (dir + Vector3(0.0, randf_range(-0.25, 0.35), 0.0)).normalized()
	var side := along.cross(Vector3.UP).normalized()
	cut.basis = Basis(along, side.cross(along), side) * Basis.from_scale(Vector3(1.9, 0.16, 0.16) * power)
	cut.position = pos
	var tw := cut.create_tween()
	tw.tween_interval(0.04)
	tw.tween_property(cut, "scale", Vector3(2.6 * power, 0.005, 0.005), 0.12).set_ease(Tween.EASE_IN)
	tw.tween_callback(cut.queue_free)
	if not sparks:
		return
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = Graphics.particles(roundi(12 * power))
	p.lifetime = 0.35
	var shard := BoxMesh.new()
	shard.size = Vector3(0.025, 0.22, 0.025)
	shard.material = Palette.unshaded(EffectLoad.dim(Color(0.6, 0.9, 1.0), shine))
	p.mesh = shard
	p.particle_flag_align_y = true
	p.direction = (dir + Vector3(0.0, 0.45, 0.0)).normalized()
	p.spread = 38.0
	p.initial_velocity_min = 5.0 * power
	p.initial_velocity_max = 12.0 * power
	p.damping_min = 12.0
	p.damping_max = 20.0
	p.gravity = Vector3(0.0, -14.0, 0.0)
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 1.0))
	shrink.add_point(Vector2(1.0, 0.0))
	p.scale_amount_curve = shrink
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p)
	p.position = pos
	p.finished.connect(p.queue_free)
	p.emitting = true


## The ground answering a stamp: a low ring running out from pos.
static func shockwave(parent: Node3D, pos: Vector3, radius: float, shine: float = 1.0) -> void:
	var mi := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.94
	ring.outer_radius = 1.0
	mi.mesh = ring
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(0.7, 0.92, 1.0, 0.5 * shine)
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.position = pos + Vector3(0.0, 0.05, 0.0)
	mi.scale = Vector3(0.3, 0.3, 0.3)
	var tw := mi.create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(mi, "scale", Vector3(radius, 0.3, radius), 0.32)
	tw.tween_property(material, "albedo_color:a", 0.0, 0.32)
	tw.chain().tween_callback(mi.queue_free)


## Expanding ring where an ability was used.
static func ability(parent: Node3D, pos: Vector3, color: Color, shine: float = 1.0) -> void:
	var mi := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.55
	ring.outer_radius = 0.7
	mi.mesh = ring
	mi.material_override = Palette.glow(color, 3.0 * shine)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.position = pos
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3.ONE * 2.2, 0.25)
	tw.tween_callback(mi.queue_free)


## A container flying open: a flash that lights the ground, a short beam, and coins (or sparks of its colour)
## thrown up. parent: the container's node.
static func treasure(parent: Node3D, pos: Vector3, color: Color, coins: bool, shine: float = 1.0) -> void:
	var lamp := OmniLight3D.new()
	lamp.light_color = color
	lamp.omni_range = 5.0
	lamp.light_energy = 4.0 * shine
	parent.add_child(lamp)
	lamp.position = pos + Vector3(0.0, 0.6, 0.0)
	var dim := lamp.create_tween()
	dim.tween_property(lamp, "light_energy", 0.0, 0.8).set_ease(Tween.EASE_IN)
	dim.tween_callback(lamp.queue_free)

	var beam := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.bottom_radius = 0.24
	cone.top_radius = 0.6
	cone.height = 1.8
	cone.cap_top = false
	cone.cap_bottom = false
	beam.mesh = cone
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow.cull_mode = BaseMaterial3D.CULL_DISABLED
	glow.albedo_color = Color(color, 0.35 * shine)
	beam.material_override = glow
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(beam)
	beam.position = pos + Vector3(0.0, 0.9, 0.0)
	var tw := beam.create_tween().set_parallel()
	tw.tween_property(beam, "scale", Vector3(1.3, 1.2, 1.3), 0.5).from(Vector3(0.5, 0.2, 0.5)).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(glow, "albedo_color:a", 0.0, 0.5)
	tw.chain().tween_callback(beam.queue_free)

	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 0.85
	p.amount = Graphics.particles(18 if coins else 14)
	p.lifetime = 0.9
	if coins:
		var coin := CylinderMesh.new()
		coin.top_radius = 0.06
		coin.bottom_radius = 0.06
		coin.height = 0.02
		coin.radial_segments = 8
		coin.rings = 1
		p.mesh = coin
	else:
		var spark := BoxMesh.new()
		spark.size = Vector3(0.05, 0.05, 0.05)
		p.mesh = spark
	p.material_override = Palette.glow(EffectLoad.dim(color, shine), 1.6)
	p.particle_flag_rotate_y = true
	p.direction = Vector3.UP
	p.spread = 32.0
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 5.5
	p.angular_velocity_min = -720.0
	p.angular_velocity_max = 720.0
	p.gravity = Vector3(0.0, -11.0, 0.0)
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 1.0))
	shrink.add_point(Vector2(0.7, 1.0))
	shrink.add_point(Vector2(1.0, 0.0))
	p.scale_amount_curve = shrink
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p)
	p.position = pos
	p.finished.connect(p.queue_free)
	p.emitting = true
