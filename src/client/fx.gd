class_name Fx
## Small client-side visual effects: damage numbers, tracers, chests, bursts.

const MAX_NUMBERS := 60
## How fast a hand bolt flies, m/s (only the look: the server hits at once).
const BOLT_SPEED := 70.0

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
	label.font = HudStyle.font(700)
	label.font_size = 40 if crits == 0 else 56
	label.outline_size = 7
	label.outline_modulate = Color(0.01, 0.02, 0.06, 0.85)
	if on_player:
		label.modulate = HudStyle.HP
	elif crits > 0:
		label.modulate = HudStyle.GOLD
	elif dtype == "magical":
		label.modulate = Color(0.55, 0.7, 1.0)
	else:
		label.modulate = Color.WHITE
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
	tw.chain().tween_callback(func() -> void:
		_numbers -= 1
		label.queue_free())


static func tracer(parent: Node3D, from: Vector3, to: Vector3) -> void:
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES, Palette.unshaded(Palette.PLAYER_NEON))
	mesh.surface_add_vertex(from)
	mesh.surface_add_vertex(to)
	mesh.surface_end()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	parent.get_tree().create_timer(0.05).timeout.connect(mi.queue_free)


static func burst(parent: Node3D, pos: Vector3, kind: String) -> void:
	var mi := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.35
	sphere.height = 0.7
	mi.mesh = sphere
	mi.material_override = Palette.glow(Color(0.5, 0.7, 1.0) if kind == "shock" else Palette.PLAYER_NEON, 4.0)
	parent.add_child(mi)
	mi.position = pos
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3.ONE * 2.0, 0.15)
	tw.tween_callback(mi.queue_free)


static func make_chest(tier: String) -> Node3D:
	var root := Node3D.new()
	var rarity := {"small": "white", "large": "green", "rare": "red"}.get(tier, "white") as String
	var size := 1.25 if tier != "small" else 1.0
	var neon := Palette.glow(Content.rarity_color(rarity), 3.0)
	var top := 0.0
	var model := Models.instance(Models.CHEST, Palette.solid(Palette.CHEST), neon)
	if model:
		model.name = "Model"
		model.scale = Vector3.ONE * size
		root.add_child(model)
		top = model.mesh.get_aabb().end.y * size
	else:
		var body := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(1.2, 0.7, 0.8) * size
		body.mesh = box
		body.position.y = box.size.y * 0.5
		body.material_override = Palette.solid(Palette.CHEST)
		root.add_child(body)
		var strip := MeshInstance3D.new()
		var strip_mesh := BoxMesh.new()
		strip_mesh.size = Vector3(box.size.x + 0.04, 0.08, box.size.z + 0.04)
		strip.mesh = strip_mesh
		strip.position.y = box.size.y * 0.75
		strip.material_override = neon
		strip.name = "Strip"
		root.add_child(strip)
		top = box.size.y
	var label := Label3D.new()
	label.name = "Cost"
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = 0.006
	label.font = HudStyle.font(700)
	label.font_size = 48
	label.outline_size = 7
	label.outline_modulate = Color(0.01, 0.02, 0.06, 0.85)
	label.modulate = HudStyle.GOLD
	label.position.y = top + 0.5
	root.add_child(label)
	root.set_meta("tier", tier)
	root.set_meta("neon", neon)
	return root


## An opened chest goes dark: its neon parts take the body colour.
static func set_chest_opened(node: Node3D, opened: bool) -> void:
	var model := node.get_node_or_null("Model") as MeshInstance3D
	if model:
		var neon: Material = Palette.solid(Palette.CHEST.lightened(0.15)) if opened else node.get_meta("neon")
		Models.set_materials(model, Palette.solid(Palette.CHEST), neon)
	else:
		node.get_node("Strip").visible = not opened
	node.get_node("Cost").visible = not opened


static func update_chest_cost(node: Node3D, cost: int) -> void:
	var label: Label3D = node.get_node("Cost")
	if label.visible:
		label.text = "$%d" % cost


## Jagged lightning from one point to each of the targets, raised so the bodies don't hide it.
static func arcs(parent: Node3D, from: Vector3, targets: Array) -> void:
	var mesh := ImmediateMesh.new()
	# Its own material: the shared glow materials are cel-shaded ShaderMaterials that cull back faces.
	var color := Color(0.65, 0.8, 1.0)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 4.0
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
static func impact(parent: Node3D, pos: Vector3, dir: Vector3, power: float, sparks: bool = true) -> void:
	var cut := MeshInstance3D.new()
	var streak := SphereMesh.new()
	streak.radius = 0.5
	streak.height = 1.0
	streak.radial_segments = 8
	streak.rings = 4
	cut.mesh = streak
	cut.material_override = Palette.unshaded(Color(0.9, 0.98, 1.0))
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
	p.amount = roundi(12 * power)
	p.lifetime = 0.35
	var shard := BoxMesh.new()
	shard.size = Vector3(0.025, 0.22, 0.025)
	shard.material = Palette.unshaded(Color(0.6, 0.9, 1.0))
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
static func shockwave(parent: Node3D, pos: Vector3, radius: float) -> void:
	var mi := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.94
	ring.outer_radius = 1.0
	mi.mesh = ring
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(0.7, 0.92, 1.0, 0.5)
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
static func ability(parent: Node3D, pos: Vector3, color: Color) -> void:
	var mi := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.55
	ring.outer_radius = 0.7
	mi.mesh = ring
	mi.material_override = Palette.glow(color, 3.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.position = pos
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3.ONE * 2.2, 0.25)
	tw.tween_callback(mi.queue_free)


## A bolt of ghost light thrown from a hand: a glowing streak flies from `from` to `to`, then flares.
static func bolt(parent: Node3D, from: Vector3, to: Vector3) -> void:
	var length := from.distance_to(to)
	if length < 0.05:
		return
	var mi := MeshInstance3D.new()
	var streak := CapsuleMesh.new()
	streak.radius = 0.07
	streak.height = 0.9
	mi.mesh = streak
	mi.material_override = Palette.glow(Palette.PLAYER_NEON, 6.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	# The capsule's long axis (Y) along the flight.
	var dir := (to - from) / length
	var side := dir.cross(Vector3.UP) if absf(dir.y) < 0.99 else dir.cross(Vector3.RIGHT)
	mi.global_transform = Transform3D(Basis(side.normalized(), dir, side.cross(dir).normalized()), from)
	var tw := mi.create_tween()
	tw.tween_property(mi, "global_position", to, length / BOLT_SPEED)
	tw.tween_callback(func() -> void:
		burst(parent, to, "bolt")
		mi.queue_free())
