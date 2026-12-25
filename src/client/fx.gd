class_name Fx
## Client-side visual effects, looked up by id. A mod changes one of the game's, or adds its own, with ModApi.vfx
## (VfxDef, Content.vfx); Fx.play draws any of them by id. The functions named after an effect below draw it
## through the same lookup, so a mod's change reaches them too.

## The effects of the game a mod may draw over or recolour.
const BUILTIN := ["damage_number", "tracer", "burst", "arcs", "impact", "shockwave", "ability", "treasure",
	"ghost_lightning", "ghost_splash", "ghost_grasp", "projectile_impact", "dash_trail", "slide_ward", "slide_slick",
	"slide_cut", "blade_trail", "gain", "enemy_rise", "enemy_condense", "water_splash"]

const MAX_NUMBERS := 60
const TREASURE_BEAM: Shader = preload("res://src/client/treasure_beam.gdshader")
## How bright the light out of an opened container stands at its root.
const TREASURE_STRENGTH := 1.0
const RING: Shader = preload("res://src/client/splash_ring.gdshader")
## Seconds a shockwave and the front of an ability last.
const WAVE_TIME := 0.5
const FRONT_TIME := 0.42
## How far an ability's front runs, metres, for size 1.
const FRONT_RADIUS := 1.9

static var _numbers := 0


## Draws the effect `id` under `parent` (the world's fx_root(), or any node): one a mod registered, or one of the
## game's. args: "position" and what that effect takes (docs/modding.md). Thinned out as the game's own effects are
## by the "effects intensity" setting and a busy fight, unless args.important. Returns the node drawn, or null.
static func play(id: String, parent: Node3D, args: Dictionary = {}) -> Node:
	if not args.get("important", false):
		var points: Array = [args.get("position", Vector3.ZERO)]
		if not EffectLoad.roll(points, float(Settings.values.effects_intensity)):
			return null
		if not args.has("shine"):
			args = args.merged({"shine": EffectLoad.shine(points)})
	return show(id, parent, args)


## The same without the thinning: for callers that have rolled already, and for what must be seen.
static func show(id: String, parent: Node3D, args: Dictionary = {}) -> Node:
	if Hooks.has_handlers("vfx.play"):
		var ctx := Hooks.emit("vfx.play", {"id": id, "parent": parent, "args": args.duplicate(), "cancel": false})
		if ctx.cancel:
			return null
		id = ctx.id
		args = ctx.args
	if not Content.vfx.has(id):
		id = FormerIds.today(id)
	var def: VfxDef = Content.vfx.get(id)
	var drawn := id
	var a := args.duplicate()
	if def:
		if def.color != null:
			a.color = def.color
		a.size = float(a.get("size", 1.0)) * def.size
		a.duration = float(a.get("duration", 1.0)) * def.duration
		if def.base != "":
			drawn = def.base
	a.get_or_add("position", Vector3.ZERO)
	a.get_or_add("size", 1.0)
	a.get_or_add("duration", 1.0)
	a.get_or_add("shine", 1.0)
	if def and def.play.is_valid():
		a.get_or_add("color", Color.WHITE)
		return def.play.call(parent, a) as Node
	return draw_builtin(drawn, parent, a)


## The colour a mod gave an effect, or `normal`: for effects that stay on a model and are coloured once.
static func color_of(id: String, normal: Color) -> Color:
	var def: VfxDef = Content.vfx.get(id)
	return def.color if def and def.color != null else normal


## The game's own drawing of `id`, whatever a mod registered under it: for a mod's `play` that only adds to it.
static func draw_builtin(id: String, parent: Node3D, args: Dictionary) -> Node:
	var at: Vector3 = args.get("position", Vector3.ZERO)
	var size := float(args.get("size", 1.0))
	var time := float(args.get("duration", 1.0))
	var shine := float(args.get("shine", 1.0))
	var color: Variant = args.get("color")
	match id:
		"damage_number":
			return _damage_number(parent, at, float(args.get("amount", 0.0)), int(args.get("crits", 0)),
				bool(args.get("on_player", false)), str(args.get("type", "physical")), color, size, time, str(args.get("text", "")))
		"tracer":
			return _tracer(parent, args.get("from", at), args.get("to", at), _or(color, Palette.PLAYER_NEON), time, shine)
		"burst":
			var kind := str(args.get("kind", ""))
			var normal := Color(0.5, 0.7, 1.0) if kind == "shock" else \
				Color(0.25, 0.55, 1.0) if kind == "shield" else Palette.PLAYER_NEON
			return _burst(parent, at, _or(color, normal), size, time, shine, kind == "shield")
		"arcs":
			return _arcs(parent, args.get("from", at), args.get("targets", []), _or(color, Color(0.65, 0.8, 1.0)), size,
				time, shine)
		"impact":
			return _impact(parent, at, args.get("dir", Vector3.FORWARD), float(args.get("power", 1.0)) * size,
				bool(args.get("sparks", true)), color, time, shine)
		"shockwave":
			return _shockwave(parent, at, float(args.get("radius", 1.0)) * size, _or(color, Color(0.7, 0.92, 1.0)), time,
				shine)
		"ability":
			return _ability(parent, at, _or(color, Color.WHITE), size, time, shine)
		"treasure":
			return _treasure(parent, at, _or(color, Color.WHITE), size, time, shine)
		"ghost_lightning":
			var bolt := GhostLightning.strike(parent, args.get("from", at), args.get("to", at), args.get("hand", Callable()),
				float(args.get("skin", 0.0)), float(args.get("power", 1.0)) * size)
			if bolt and color != null:
				bolt.tint(color)
			return bolt
		"ghost_splash":
			var splash := GhostSplash.burst(parent, at, args.get("dir", Vector3.FORWARD), float(args.get("power", 1.0)) * size)
			if color != null:
				splash.tint(color)
			return splash
		"water_splash":
			return WaterSplash.burst(parent, at, float(args.get("power", 1.0)) * size, _or(color, WaterSplash.COLOR), time)
		"ghost_grasp":
			return GhostGrasp.fall(parent, at, float(args.get("radius", 1.0)), float(args.get("seconds", 1.0)),
				args.get("viewer"), args.get("middle", Vector3.INF), _or(color, GhostGrasp.COLOR))
		"projectile_impact":
			return ProjectileView.draw_impact(parent, at, _or(color, Color.WHITE), float(args.get("radius", 0.0)), size,
				time, shine, args.get("normal", Vector3.UP))
		"gain":
			var paid := str(args.get("currency", ""))
			var def_of_paid: CurrencyDef = Content.currencies.get(paid)
			return GoldBurst.pay(parent, at, float(args.get("amount", 1.0)), paid,
				_or(color, def_of_paid.color if def_of_paid else HudStyle.GOLD), args.get("player") as Node3D, size, time,
				shine, bool(args.get("warmup", false)))
		"dash_trail":
			var player := args.get("player") as Player
			if player:
				player.arm_dash_trail(_or(color, GroundRibbon.COLOR), size, time)
			return null
		"enemy_rise":
			return EnemyAppearFx.rise(parent, args)
		"enemy_condense":
			return EnemyAppearFx.condense(parent, args)
		"slide_ward", "slide_slick", "slide_cut", "blade_trail":
			return null  # they stay on the hero: only their colour is a mod's (color_of)
	push_warning("[fx] no effect \"%s\"" % id)
	return null  # gdlint: ignore=max-returns


static func _or(color: Variant, normal: Color) -> Color:
	return color if color != null else normal


static func damage_number(parent: Node3D, pos: Vector3, amount: float, crits: int, on_player: bool, dtype: String) -> void:
	show("damage_number", parent, {"position": pos, "amount": amount, "crits": crits, "on_player": on_player,
		"type": dtype})


## `shine` here and below: how bright, 0.5 to 1 (EffectLoad.shine).
static func tracer(parent: Node3D, from: Vector3, to: Vector3, shine: float = 1.0, id: String = "tracer") -> void:
	show(id, parent, {"position": to, "from": from, "to": to, "shine": shine})


static func burst(parent: Node3D, pos: Vector3, kind: String, shine: float = 1.0) -> void:
	# A mod's "burst_<kind>" stands for that kind alone.
	var id := "burst_" + kind if Content.vfx.has("burst_" + kind) else "burst"
	show(id, parent, {"position": pos, "kind": kind, "shine": shine})


## Jagged lightning from one point to each of the targets, raised so the bodies don't hide it.
static func arcs(parent: Node3D, from: Vector3, targets: Array, shine: float = 1.0) -> void:
	show("arcs", parent, {"position": from, "from": from, "targets": targets, "shine": shine})


## A heavy blade meeting a body: a white streak along the cut and sparks thrown on past it. dir: the way the
## blade moves; power 1 is an ordinary blow.
static func impact(parent: Node3D, pos: Vector3, dir: Vector3, power: float, sparks: bool = true,
		shine: float = 1.0, id: String = "impact") -> void:
	show(id, parent, {"position": pos, "dir": dir, "power": power, "sparks": sparks, "shine": shine})


## The ground answering a stamp: a low ring running out from pos.
static func shockwave(parent: Node3D, pos: Vector3, radius: float, shine: float = 1.0, id: String = "shockwave") -> void:
	show(id, parent, {"position": pos, "radius": radius, "shine": shine})


## Expanding ring where an ability was used.
static func ability(parent: Node3D, pos: Vector3, color: Color, shine: float = 1.0) -> void:
	show("ability", parent, {"position": pos, "color": color, "shine": shine})


## A container falling open: a flash that lights the ground, a short beam, and splinters of light of its colour
## thrown up. parent: the container's node.
static func treasure(parent: Node3D, pos: Vector3, color: Color, shine: float = 1.0) -> void:
	show("treasure", parent, {"position": pos, "color": color, "shine": shine})


static func _damage_number(parent: Node3D, pos: Vector3, amount: float, crits: int, on_player: bool, dtype: String,
		color: Variant, size: float, time: float, text: String = "") -> Node:
	if _numbers >= MAX_NUMBERS or amount < 0.5 and text == "":
		return null
	_numbers += 1
	var label := Label3D.new()
	label.text = text if text != "" else str(roundi(amount)) + ("!" if crits > 1 else "")
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.fixed_size = true
	label.pixel_size = 0.0012 * size
	label.font = HudStyle.display()
	# Small hits of a swarm are quieter than real blows; what hurts the player is the loudest of the plain ones.
	label.font_size = 66 if crits > 0 else (54 if on_player else (40 if amount < 8.0 and text == "" else 48))
	label.outline_size = 12
	label.outline_modulate = Color(Ink.INK, 0.9)
	if color != null:
		label.modulate = color
	elif on_player:
		label.modulate = Ink.BLOOD
	elif crits > 0:
		label.modulate = HudStyle.GOLD
	elif Content.damage_types.has(dtype):
		label.modulate = (Content.damage_types[dtype] as DamageTypeDef).color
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
	tw.tween_property(label, "position", label.position + Vector3(0.0, 1.0, 0.0), 0.7 * time)
	tw.tween_property(label, "modulate:a", 0.0, 0.7 * time).set_delay(0.25 * time)
	# Crits pop: start larger and settle. So does a blow taken, unless the player wants less motion.
	if crits > 0 or on_player and Settings.values.menu_motion:
		label.scale = Vector3.ONE * 1.4
		tw.tween_property(label, "scale", Vector3.ONE, 0.18 * time)
	tw.chain().tween_callback(label.queue_free)
	return label


static func _tracer(parent: Node3D, from: Vector3, to: Vector3, color: Color, time: float, shine: float) -> Node:
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES, Palette.unshaded(EffectLoad.dim(color, shine)))
	mesh.surface_add_vertex(from)
	mesh.surface_add_vertex(to)
	mesh.surface_end()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	parent.get_tree().create_timer(0.05 * time).timeout.connect(mi.queue_free)
	return mi


## A flash and sparks flung from a point; a shield's go out level, in a ring. All in FxMotes: many go off at once.
static func _burst(parent: Node3D, pos: Vector3, color: Color, size: float, time: float, shine: float,
		ring: bool) -> Node:
	var motes := FxMotes.of(parent)
	motes.star(pos, Color(color, 0.8 * shine * Access.flash()), 1.45 * size, 0.14 * time)
	var count := FxMotes.some(16.0 if ring else 11.0, pos)
	var turn := randf() * TAU
	for i in count:
		var way: Vector3
		if ring:
			way = Vector3(cos(turn + TAU * i / count), 0.0, sin(turn + TAU * i / count)) * 8.0
		else:
			way = Vector3(randf_range(-1.0, 1.0), randf_range(-0.6, 1.0), randf_range(-1.0, 1.0)).normalized() \
				* randf_range(3.0, 7.0)
		motes.spark(pos + way * 0.04 * size, way * size, Color(color, shine), 0.3 * time,
			(0.05 if ring else 0.028) * size, 0.075 if ring else 0.04, 0.0 if ring else 8.0, 5.0)
	return motes


static func _arcs(parent: Node3D, from: Vector3, targets: Array, color: Color, size: float, time: float,
		shine: float) -> Node:
	if targets.is_empty():
		return null
	var mesh := ImmediateMesh.new()
	# Its own material: the shared glow materials are cel-shaded ShaderMaterials that cull back faces.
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
			var side := along.cross(Vector3.UP).normalized() * 0.04 * size
			for w: Vector3 in [side, along.cross(side)]:
				for v: Vector3 in [last - w, last + w, p + w, last - w, p + w, p - w]:
					mesh.surface_add_vertex(v)
			last = p
	mesh.surface_end()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	parent.get_tree().create_timer(0.15 * time).timeout.connect(mi.queue_free)
	return mi


static func _impact(parent: Node3D, pos: Vector3, dir: Vector3, power: float, sparks: bool, color: Variant,
		time: float, shine: float) -> Node:
	var cut := MeshInstance3D.new()
	var streak := SphereMesh.new()
	streak.radius = 0.5
	streak.height = 1.0
	streak.radial_segments = 8
	streak.rings = 4
	cut.mesh = streak
	cut.material_override = Palette.unshaded(EffectLoad.dim(_or(color, Color(0.9, 0.98, 1.0)), shine))
	cut.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(cut)
	# Its long axis (X) along the cut, tipped a little, never twice the same.
	var along := (dir + Vector3(0.0, randf_range(-0.25, 0.35), 0.0)).normalized()
	var side := along.cross(Vector3.UP).normalized()
	cut.basis = Basis(along, side.cross(along), side) * Basis.from_scale(Vector3(1.9, 0.16, 0.16) * power)
	cut.position = pos
	var tw := cut.create_tween()
	tw.tween_interval(0.04 * time)
	tw.tween_property(cut, "scale", Vector3(2.6 * power, 0.005, 0.005), 0.12 * time).set_ease(Tween.EASE_IN)
	tw.tween_callback(cut.queue_free)
	if not sparks:
		return cut
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = Graphics.particles(roundi(12 * power))
	p.lifetime = 0.35 * time
	var shard := BoxMesh.new()
	shard.size = Vector3(0.025, 0.22, 0.025)
	shard.material = Palette.unshaded(EffectLoad.dim(_or(color, Color(0.6, 0.9, 1.0)), shine))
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
	return cut


## A shock over the ground: a thin torn front of dust with a lip of packed air, and low dust thrown along it.
static func _shockwave(parent: Node3D, pos: Vector3, radius: float, color: Color, time: float, shine: float) -> Node:
	var lies := _on_ground(parent, pos, 0.0, radius)
	var dust := color.lerp(Color(0.5, 0.5, 0.52), 0.3)
	var motes := FxMotes.of(parent)
	var mi := _wave(parent, lies, radius, Color(color, shine), WAVE_TIME * time,
		{"dusty": 1.0, "width": minf(0.2, 0.9 / maxf(radius, 0.1)), "streaked": 0.07, "lined": 0.3, "lip": 0.22})
	var at: Vector3 = lies[0]
	for i in FxMotes.some(clampf(radius * 2.5, 4.0, 10.0), at):
		var out := mi.quaternion * Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU)
		motes.puff(at + out * radius * randf_range(0.35, 0.7) + Vector3.UP * 0.12,
			out * radius * randf_range(0.8, 1.7) + Vector3.UP * randf_range(0.2, 0.7), Color(dust * randf_range(0.5, 0.75), 0.3),
			randf_range(0.35, 0.65) * time, 0.14, minf(0.22 * radius, 0.8) * randf_range(0.8, 1.2), 4.0, 0.3)
	return mi


## Where an ability was used (`pos`: about the user's waist): a thin torn front of light running over the ground.
static func _ability(parent: Node3D, pos: Vector3, color: Color, size: float, time: float, shine: float) -> Node:
	var radius := FRONT_RADIUS * size
	var lies := _on_ground(parent, pos, 0.9, radius)
	return _wave(parent, lies, radius, Color(color, shine * lerpf(0.5, 1.0, Access.flash())), FRONT_TIME * time,
		{"light": 1.0, "width": 0.2, "streaked": 0.0, "lined": 0.0, "lip": 0.35, "ragged": 0.6})


## The ground under `pos`, which is `above` metres over the feet of what the effect is about: [the point, the way
## the ground faces there]. With no ground near (a flyer, a menu), level at the feet.
static func _on_ground(parent: Node3D, pos: Vector3, above: float, radius: float) -> Array:
	var feet := pos - Vector3(0.0, above, 0.0)
	var node: Node = parent
	while node and not node is World:
		node = node.get_parent()
	var world := node as World
	if world and world.level:
		var level := world.level
		var floor_y := level.height_at(feet.x, feet.z)
		if floor_y > feet.y - 2.5 and floor_y < feet.y + 0.4:
			var reach := radius * 0.7
			var x := level.height_at(feet.x - reach, feet.z) - level.height_at(feet.x + reach, feet.z)
			var z := level.height_at(feet.x, feet.z - reach) - level.height_at(feet.x, feet.z + reach)
			# A cliff beside it is not a slope under it.
			var up := Vector3(clampf(x, -reach, reach), 2.0 * reach, clampf(z, -reach, reach)).normalized()
			return [Vector3(feet.x, maxf(floor_y, feet.y - 0.05) if above > 0.0 else floor_y, feet.z), up]
	return [feet, Vector3.UP]


## The wave of splash_ring.gdshader, run once over `seconds`; `look` holds its uniforms.
static func _wave(parent: Node3D, lies: Array, radius: float, color: Color, seconds: float, look: Dictionary) -> MeshInstance3D:
	var normal: Vector3 = lies[1]
	var mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * radius * 2.0
	mi.mesh = plane
	var mat := ShaderMaterial.new()
	mat.shader = RING
	mat.set_shader_parameter("color", color)
	mat.set_shader_parameter("radius", radius)
	mat.set_shader_parameter("seed", randf() * 100.0)
	for key: String in look:
		mat.set_shader_parameter(key, look[key])
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.position = lies[0] + normal * 0.08
	mi.quaternion = Quaternion(Vector3.UP, normal)
	var tw := mi.create_tween()
	tw.tween_method(func(age: float) -> void: mat.set_shader_parameter("age", age), 0.0, 1.0, seconds)
	tw.tween_callback(mi.queue_free)
	return mi


static func _treasure(parent: Node3D, pos: Vector3, color: Color, size: float, time: float, shine: float) -> Node:
	var lamp := OmniLight3D.new()
	lamp.light_color = color
	lamp.omni_range = 5.0 * size
	lamp.light_energy = 4.0 * shine * Access.flash()
	parent.add_child(lamp)
	lamp.position = pos + Vector3(0.0, 0.6, 0.0)
	var dim := lamp.create_tween()
	dim.tween_property(lamp, "light_energy", 0.0, 0.8 * time).set_ease(Tween.EASE_IN)
	dim.tween_callback(lamp.queue_free)

	var beam := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.bottom_radius = 0.24 * size
	cone.top_radius = 0.6 * size
	cone.height = 1.8 * size
	cone.cap_top = false
	cone.cap_bottom = false
	beam.mesh = cone
	var glow := ShaderMaterial.new()
	glow.shader = TREASURE_BEAM
	glow.set_shader_parameter("color", color)
	glow.set_shader_parameter("strength", TREASURE_STRENGTH * shine)
	glow.set_shader_parameter("height", cone.height)
	beam.material_override = glow
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(beam)
	beam.position = pos + Vector3(0.0, 0.9 * size, 0.0)
	var tw := beam.create_tween().set_parallel()
	tw.tween_property(beam, "scale", Vector3(1.3, 1.2, 1.3), 0.5 * time).from(Vector3(0.5, 0.2, 0.5)).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(glow, "shader_parameter/strength", 0.0, 0.5 * time)
	tw.chain().tween_callback(beam.queue_free)

	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 0.85
	p.amount = Graphics.particles(16)
	p.lifetime = 0.9 * time
	var splinter := BoxMesh.new()
	splinter.size = Vector3(0.025, 0.12, 0.025) * size
	p.mesh = splinter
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
	return p
