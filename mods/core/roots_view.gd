extends RefCounted
## Client: draws the roots of the Great Roots from the plan of the level (roots_plan.gd) once it is built: the roots
## and pillars, the mound of the mother root with what winds over it, the veins in the ground that lead from its door
## to the three knots, and shafts of cold light over the clearings. Only drawing: what is solid is the generator's
## (the height field, the boxes overhead).

const RootsPlan := preload("res://mods/core/roots_plan.gd")
const RootsFloor := preload("res://mods/core/roots_floor.gd")
const TreeView := preload("res://mods/core/tree_view.gd")
const TreeGround := preload("res://mods/core/tree_ground.gd")
## A root's skin is drawn a little inside of what is walked on (RootsPlan.SOLID), so feet stand on it, not in it.
const SKIN := 0.93
## Side of the squares the roots are gathered into, one mesh each, metres.
const CHUNK := 64.0
## Metres of bark a tile covers, round a root and along it.
const TILE := Vector2(4.6, 9.2)
## The tree that wears the generated bark and leaves of tools/textures/great_roots_trees.py, as a sample for the others.
const SAMPLE := "res://mods/core/level/great_roots/gr_tree_2x2_a.glb"
const OWN := "res://mods/core/level/great_roots/trees/"

var planet := ""
## The height of what is solid at (x, z), for the skin of the roots.
var _solid := Callable()
var _bark: ShaderMaterial
var _vein: ShaderMaterial
var _shaft: ShaderMaterial
var _wood: ShaderMaterial
var _dead: ShaderMaterial
var _crown: ShaderMaterial
var _sprig: ShaderMaterial
## The materials of the tree kit's models, and the leaves of the crowns grown here.
var _kit: Dictionary = {}
var _sample: Dictionary = {}
## [spine, radii] of the thin roots drawn last.
var _runners: Array = []


static func register(api: ModApi, planet_id: String) -> void:
	var view: RefCounted = (load("res://mods/core/roots_view.gd") as GDScript).new()
	view.planet = planet_id
	# A lambda, not the method itself: a method's callable would not keep the object alive.
	api.on("level.dressed", func(ctx: Dictionary) -> void: view.take(ctx))


func take(ctx: Dictionary) -> void:
	var level: Level = ctx.level
	if level.layout == null or not level.layout.has_meta(RootsPlan.META):
		return
	_materials()
	_bark_pieces(level)
	var plan: Dictionary = level.layout.get_meta(RootsPlan.META)
	var root := Node3D.new()
	root.name = "Roots"
	level.add_child(root)
	_solid = level.layout.terrain_at
	var grown := _grow_roots(plan)
	var wood: _Skins = grown[0]
	var leaves: Dictionary = grown[1]
	_draw_heart(wood, level.layout, plan)
	_clear_hollow(wood, plan)
	wood.commit(root, _bark, true)
	_draw_cliffs(root, level.layout, plan)
	(leaves.crown as _Skins).commit(root, _kit[TreeView.LEAF], true)
	var veins := _Skins.new()
	_draw_veins(veins, level.layout, plan)
	veins.commit(root, _vein, false)
	_draw_shafts(root, level.layout, plan)
	_light_hollow(root, level.layout, plan)
	RootsFloor.draw(root, level.layout, plan)
	_draw_runners(root, level.layout, plan)
	_cover_feet(level, plan)


## Where the ground under a root stands higher than its skin reaches down (under the belly, where an arch lifts off),
## it shows as a cliff: it is skinned as the wood it stands for. Inside a root the skin is not seen.
func _draw_cliffs(parent: Node3D, layout: LevelGenerator.Layout, plan: Dictionary) -> void:
	var into := _Skins.new()
	var n := layout.samples()
	var half := layout.outer_half()
	var floor_h: PackedFloat32Array = plan.floor
	var heart: Vector2 = plan.heart
	var made := {}
	var k := layout.barred.find(1)
	while k >= 0:
		# The four squares round a sample that stands high.
		if layout.terrain[k] - floor_h[k] > 1.2:
			for square: int in [k, k - 1, k - n, k - n - 1]:
				var i := square % n
				var j := square / n
				if square < 0 or i >= n - 1 or j >= n - 1 or made.has(square) \
						or Vector2(i - half, j - half).distance_to(heart) < RootsPlan.HEART_RADIUS * 1.4:
					continue
				made[square] = true
				# Only a face: the flat top of a root's ground lies inside the root itself.
				var a := layout.terrain[square]
				var b := layout.terrain[square + 1]
				var c := layout.terrain[square + n]
				var d := layout.terrain[square + n + 1]
				# Steep and wide enough to be a wall: on a slope or round one high sample a skin stands out as loose chips.
				var high := int(a - floor_h[square] > 1.2) + int(b - floor_h[square + 1] > 1.2) \
					+ int(c - floor_h[square + n] > 1.2) + int(d - floor_h[square + n + 1] > 1.2)
				if high >= 2 and maxf(maxf(a, b), maxf(c, d)) - minf(minf(a, b), minf(c, d)) > 1.5:
					_cliff_square(into, layout, floor_h, square, Vector2(i - half, j - half))
		k = layout.barred.find(1, k + 1)
	into.commit(parent, _wood, false)


func _cliff_square(into: _Skins, layout: LevelGenerator.Layout, floor_h: PackedFloat32Array, square: int,
		at: Vector2) -> void:
	var n := layout.samples()
	var mesh := into.at(Vector3(at.x, 0.0, at.y))
	var base := mesh.verts.size()
	for corner: int in [0, 1, n + 1, n]:
		var s := square + corner
		var h := layout.terrain[s]
		var p := Vector3(at.x + float(corner == 1 or corner == n + 1), h + 0.05, at.y + float(corner >= n))
		# The face of a wall, whatever its slope: tilted up, moss would take it in green spikes.
		var normal := Vector3(layout.terrain[s - 1] - layout.terrain[s + 1], 0.3,
			layout.terrain[s - n] - layout.terrain[s + n]).normalized() if s > n and s < n * (n - 1) - 1 else Vector3.UP
		# The colour is a tint here (the bark is laid on from three sides): darker down at the ground.
		var tint := lerpf(0.5, 0.74, LevelNoise.smooth(0.0, 2.6, h - floor_h[s]))
		mesh.add(p, normal, Vector3.RIGHT.slide(normal).normalized(), 1.0, Vector2.ZERO, Color(tint, tint, tint))
	# Split as the ground itself is.
	mesh.quad(base, base + 1, base + 2, base + 3, mesh.verts[base] - Vector3.UP * 1000.0)


## Nothing of the wood is left in the air of the mother root's hollow: the great roots start under her and the trunk
## stands behind, and both would cross it. Behind what is taken away stand the walls of the mound.
func _clear_hollow(wood: _Skins, plan: Dictionary) -> void:
	var door: Vector2 = plan.door
	var facing: Vector2 = plan.facing
	var floor_h: float = plan.heart_floor
	var inside := func(p: Vector3) -> bool:
		var off := Vector2(p.x, p.z) - door
		var back := -off.dot(facing)
		return back > 0.6 and back < RootsPlan.HOLLOW_DEPTH - 0.2 \
			and absf(off.dot(facing.orthogonal())) < RootsPlan.HOLLOW_HALF - 0.05 \
			and p.y > floor_h - 0.5 and p.y < floor_h + RootsPlan.DOOR_HEIGHT - 1.15
	wood.clear(door - facing * RootsPlan.HOLLOW_DEPTH * 0.5, RootsPlan.HOLLOW_DEPTH + 24.0, inside)


## Every root's meshes, worked out on all the cores (a root shares nothing with another), then put together:
## [the wood, {"crown"}].
func _grow_roots(plan: Dictionary) -> Array:
	var parts: Array = []
	for k in clampi(OS.get_processor_count() - 2, 1, 8):
		parts.append([_Skins.new(), {"crown": _Skins.new()}])
	var roots: Array = plan.roots
	var job := func(k: int) -> void:
		for i in range(k, roots.size(), parts.size()):
			_draw_root(parts[k][0], parts[k][1], plan, roots[i])
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(job, parts.size(), -1, true))
	var first: Array = parts[0]
	for k in range(1, parts.size()):
		(first[0] as _Skins).take_in(parts[k][0])
		for kind: String in first[1]:
			(first[1][kind] as _Skins).take_in(parts[k][1][kind])
	return first


func _materials() -> void:
	if _bark:
		return
	_kit = TreeView.materials()
	_sample = TreeView.materials({
		"bark": {"bark_albedo": load(OWN + "bark_albedo.png"), "bark_normal": load(OWN + "bark_normal.png"),
				"tint": Vector3(1.5, 1.4, 1.24)},
		"leaf": {"atlas": load(OWN + "leaves.png")},
	})
	_bark = TreeView.bark_material({"of_roots": true})
	_vein = ShaderMaterial.new()
	_vein.shader = load("res://mods/core/root_vein.gdshader")
	_vein.set_shader_parameter("bark_albedo", load(TreeView.DIR + "bark_albedo.png"))
	_shaft = ShaderMaterial.new()
	_shaft.shader = load("res://mods/core/root_shaft.gdshader")
	# What has no UVs: the cliffs of the roots' ground, and the "bark" of the models of mods.
	_wood = TreeView.bark_material({"triplanar": true})
	# The dead: the same bark gone pale, and no moss on it.
	_dead = TreeView.bark_material(TreeView.DEAD_LOOK.merged({"triplanar": true}))
	_crown = ShaderMaterial.new()
	_crown.shader = load("res://mods/core/root_crown.gdshader")
	_sprig = _crown.duplicate()
	_sprig.set_shader_parameter("sprigs", true)


## The wood and leaves of the pieces are drawn with the bark and the leaves of the trees: the tree kit's materials, and
## "bark", "deadwood", "crown" and "sprig" of models built without it.
func _bark_pieces(level: Level) -> void:
	var drawn := {"bark": _wood, "deadwood": _dead, "crown": _crown, "sprig": _sprig}
	drawn.merge(_kit)
	TreeView.dress(level, _sample, SAMPLE)
	TreeView.dress(level, drawn)


## Grass and moss where the grown roots go into the ground (tree_ground.gd).
func _cover_feet(level: Level, plan: Dictionary) -> void:
	var ground: Node3D = TreeGround.of(level)
	for root: Dictionary in plan.roots:
		var pts: PackedVector2Array = root.pts
		var spine := PackedVector3Array()
		var radii := PackedFloat32Array()
		for i in pts.size():
			var p := pts[0] if root.pillar else pts[i]
			spine.append(Vector3(pts[i].x, RootsPlan.floor_at(plan, p.x, p.y) + float(root.y[i]), pts[i].y))
			radii.append(float(root.r[i]) * SKIN)
		if pts.size() > 1:
			ground.cover_tube(spine, radii)
	for runner: Array in _runners:
		ground.cover_tube(runner[0], runner[1])


## Thin roots that surface and dive again round the landing and here and there beside the ways.
func _draw_runners(root: Node3D, layout: LevelGenerator.Layout, plan: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(plan.seed) ^ 0x52554E52
	var into := _Skins.new()
	_runners.clear()
	var spots: Array = []
	for i in 11:
		var a := TAU * i / 11.0 + rng.randf_range(-0.25, 0.25)
		spots.append([Vector2.from_angle(a) * rng.randf_range(13.0, 24.0), a + rng.randf_range(-1.3, 1.3)])
	for lane: PackedVector2Array in plan.lanes:
		for i in range(4, lane.size() - 4, 9):
			var along := (lane[i + 1] - lane[i - 1]).angle()
			var side := 1.0 if rng.randf() < 0.5 else -1.0
			var at := lane[i] + Vector2.from_angle(along + side * PI * 0.5) * rng.randf_range(4.0, 9.0)
			spots.append([at, along - side * rng.randf_range(0.5, 1.4)])
	var low := func(_at: Vector3) -> float: return -100.0
	for n in spots.size():
		var at: Vector2 = spots[n][0]
		if maxf(absf(at.x), absf(at.y)) > layout.map_half():
			continue
		var heading: float = spots[n][1]
		var thick := rng.randf_range(0.16, 0.34)
		var spine := PackedVector3Array()
		var radii := PackedFloat32Array()
		var p := at
		for i in 12:
			var t := i / 11.0
			# It comes up out of the earth, lies along it and goes back.
			var up := sin(t * PI) * thick * 0.9 - thick * 0.55 + sin(t * 9.0 + n) * thick * 0.35
			spine.append(Vector3(p.x, layout.terrain_at(p.x, p.y) + up, p.y))
			radii.append(thick * (0.35 + 0.65 * sin(PI * (0.08 + 0.84 * t))))
			heading += rng.randf_range(-0.34, 0.34)
			p += Vector2.from_angle(heading) * 0.85
		_tube(into, spine, radii, 7, n * 37 + 11, 0.0, low, 0.0)
		_runners.append([spine, radii])
	into.commit(root, _bark, false)


## Under the living wood no sky reaches: a cold light of the ancients' work, or nothing in the hollow could be seen.
func _light_hollow(root: Node3D, layout: LevelGenerator.Layout, plan: Dictionary) -> void:
	var at: Vector2 = (plan.door as Vector2) - (plan.facing as Vector2) * 7.5
	var light := OmniLight3D.new()
	light.light_color = Color(0.45, 0.75, 1.0)
	light.light_energy = 4.5
	light.omni_range = 13.0
	light.omni_attenuation = 0.7
	light.position = Vector3(at.x, float(plan.heart_floor) + 4.8, at.y)
	root.add_child(light)
	# The sap in the walls gives light of its own: veins of it up both sides, and a second lamp deep in.
	var deep := light.duplicate() as OmniLight3D
	var back: Vector2 = (plan.door as Vector2) - (plan.facing as Vector2) * 11.0
	deep.position = Vector3(back.x, float(plan.heart_floor) + 2.6, back.y)
	deep.light_energy = 2.5
	root.add_child(deep)
	var sap := StandardMaterial3D.new()
	sap.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sap.albedo_color = Color(0.3, 0.56, 0.7)
	var facing: Vector2 = plan.facing
	var side := facing.orthogonal()
	var into := _Skins.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(plan.seed) ^ 0x534150
	var low := func(_at: Vector3) -> float: return -100.0
	var floor_h := float(plan.heart_floor)
	for s: float in [-1.0, 1.0]:
		# A point of a vein, on the face of the wall, which leans and steps with the ground: at one width all the way it
		# would be mostly buried, and its ends would show as pale slivers.
		var on_wall := func(mid: Vector2, y: float) -> Vector3:
			var u := 2.0
			while u < RootsPlan.HOLLOW_HALF + 1.5:
				var next := mid + side * s * (u + 0.05)
				if layout.terrain_at(next.x, next.y) >= maxf(y, floor_h + 0.3):
					break
				u += 0.05
			var on := mid + side * s * u
			return Vector3(on.x, y, on.y)
		for n in 5:
			var from: Vector2 = (plan.door as Vector2) - facing * (1.5 + n * 2.2)
			var tall := rng.randf_range(2.6, 5.6)
			# The vein, and a fork off its middle.
			for fork: int in [0, 1]:
				var spine := PackedVector3Array()
				var radii := PackedFloat32Array()
				var steps := 14 if fork == 0 else 7
				for i in steps + 1:
					var t := float(i) / steps
					var high := t if fork == 0 else 0.43 + t * 0.34
					var along := sin(high * 4.0 + n) * 0.5 + sin(high * 17.0 + n * 2.0) * 0.14
					if fork == 1:
						along += t * (0.8 if n % 2 == 0 else -0.8)
					spine.append(on_wall.call(from + facing * along, floor_h - 0.2 + tall * high))
					radii.append(lerpf(0.05, 0.012, t) if fork == 0 else lerpf(0.028, 0.008, t))
				_tube(into, spine, radii, 5, n * 7 + int(s) + fork * 101, 0.0, low, 0.0)
	into.commit(root, sap, false)


# --- The device -----------------------------------------------------------------------------------------------

## A knot of the root: strands that wind up round a swollen heart, cold light in every crack, and a faint glow about it.
func knot() -> Node3D:
	_materials()
	var node := Node3D.new()
	var into := _Skins.new()
	var low := func(_at: Vector3) -> float: return 0.0
	for k in 6:
		var spine := PackedVector3Array()
		var radii := PackedFloat32Array()
		for i in 11:
			var t := i / 10.0
			var a := TAU * k / 6.0 + t * 2.6
			var out := 2.6 * (1.0 - t) * (1.0 - t) + sin(t * PI) * 1.25 + 0.15
			spine.append(Vector3(cos(a) * out, -0.35 + t * 3.1, sin(a) * out))
			radii.append(lerpf(0.42, 0.06, t))
		_tube(into, spine, radii, 9, 700 + k * 13, 1.0, low, 0.0)
	into.commit(node, _bark, true)
	# The heart between the strands: what is seen from across a clearing.
	var heart := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.72
	ball.height = 2.0
	ball.radial_segments = 9
	ball.rings = 6
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(0.04, 0.09, 0.11)
	glow.emission_enabled = true
	glow.emission = Color(0.3, 0.68, 1.0)
	# The grain of the bark in the light, or it is a lamp and not something alive.
	glow.emission_texture = load(TreeView.DIR + "bark_albedo.png")
	glow.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	glow.uv1_scale = Vector3(2.0, 1.0, 1.0)
	glow.emission_energy_multiplier = 1.6
	ball.material = glow
	heart.mesh = ball
	heart.position = Vector3(0.0, 1.15, 0.0)
	heart.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(heart)
	var breath := heart.create_tween().set_loops()
	breath.tween_property(glow, "emission_energy_multiplier", 2.6, 1.8).set_trans(Tween.TRANS_SINE)
	breath.tween_property(glow, "emission_energy_multiplier", 1.3, 2.2).set_trans(Tween.TRANS_SINE)
	var light := OmniLight3D.new()
	light.light_color = Color(0.45, 0.8, 1.0)
	light.light_energy = 2.0
	light.omni_range = 11.0
	light.position = Vector3(0.0, 1.8, 0.0)
	node.add_child(light)
	return node


## What is left of a knot: stumps of its strands, dark. Breaking is heard if it happened just now.
func broken_knot(entity: Dictionary) -> Node3D:
	_materials()
	var node := Node3D.new()
	var into := _Skins.new()
	var low := func(_at: Vector3) -> float: return 0.0
	for k in 7:
		var a := TAU * k / 7.0 + 0.3
		var dir := Vector3(cos(a), 0.0, sin(a))
		var tall := 0.5 + 0.9 * float(k * 5 % 7) / 7.0
		_tube(into, PackedVector3Array([dir * 1.9 + Vector3(0, -0.3, 0), dir * 1.15 + Vector3(0, tall * 0.55, 0),
			dir * (0.9 + 0.5 * tall) + Vector3(0, tall, 0)]), PackedFloat32Array([0.48, 0.3, 0.06]), 8, 900 + k, 0.0, low, 0.0)
	into.commit(node, _bark, true)
	var state: Dictionary = entity.get("state", {})
	var at := float(state.get("at", -1000.0))
	node.ready.connect(func() -> void:
		var world := _world_of(node)
		if world and world.run_time - at < 3.0:
			Sfx.play_at("knot_break", node.global_position + Vector3.UP)
			Sfx.play_at("root_groan", node.global_position + Vector3.UP * 3.0))
	return node


static func _world_of(node: Node) -> World:
	var up := node.get_parent()
	while up and not up is World:
		up = up.get_parent()
	return up as World


## A third of the living wood across the hollow's door, for a solid `size` large (the origin is its middle).
func door(part: int, size: Vector3) -> Node3D:
	_materials()
	var node := Node3D.new()
	var into := _Skins.new()
	var low := func(_at: Vector3) -> float: return -100.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 9100 + part
	var half := size.x * 0.5 + 0.5
	# Thick strands that cross the opening, then thinner ones wound over them.
	for k in 7:
		var thick := rng.randf_range(0.5, 0.72) if k < 4 else rng.randf_range(0.14, 0.3)
		var from := size.y * (rng.randf_range(-0.36, 0.36) if k >= 4 else (k - 1.5) * 0.25)
		var to := size.y * rng.randf_range(-0.38, 0.38)
		var deep := rng.randf_range(-0.25, 0.25) if k < 4 else 0.62 * (1.0 if k % 2 == 0 else -1.0)
		var phase := rng.randf() * TAU
		var spine := PackedVector3Array()
		var radii := PackedFloat32Array()
		for i in 9:
			var t := i / 8.0
			spine.append(Vector3(lerpf(-half, half, t), lerpf(from, to, t) + sin(t * 7.0 + phase) * 0.28,
				deep + sin(t * 5.0 + phase) * 0.22))
			radii.append(thick * (1.0 + 0.3 * sin(t * 9.0 + phase)))
		_tube(into, spine, radii, 9, 9100 + part * 31 + k, 1.0 if k >= 4 else 0.55, low, 0.0)
	into.commit(node, _bark, true)
	return node


# --- Roots ----------------------------------------------------------------------------------------------------

## A root of the plan: its line rounded off, lifted onto the floor and given a skin.
func _draw_root(into: _Skins, leaves: Dictionary, plan: Dictionary, root: Dictionary) -> void:
	var pts: PackedVector2Array = root.pts
	var ys: PackedFloat32Array = root.y
	var rs: PackedFloat32Array = root.r
	var count := pts.size()
	if count < 2:
		return
	var pillar: bool = root.pillar
	var spine := PackedVector3Array()
	for i in count:
		var p := pts[i]
		var ground := RootsPlan.floor_at(plan, pts[0].x, pts[0].y) if pillar else RootsPlan.floor_at(plan, p.x, p.y)
		spine.append(Vector3(p.x, ground + ys[i], p.y))
	var radii := PackedFloat32Array(rs)
	if pillar:
		_swell_foot(spine, radii)
		count = spine.size()
	var thick := 0.0
	for r in radii:
		thick = maxf(thick, r)
	if thick > 2.4:
		var fine := PackedVector3Array()
		var fine_r := PackedFloat32Array()
		for i in count - 1:
			fine.append(spine[i])
			fine_r.append(radii[i])
			fine.append(spine[i].cubic_interpolate(spine[i + 1], spine[maxi(i - 1, 0)], spine[mini(i + 2, count - 1)], 0.5))
			fine_r.append((radii[i] + radii[i + 1]) * 0.5)
		fine.append(spine[count - 1])
		fine_r.append(radii[count - 1])
		spine = fine
		radii = fine_r
	for i in radii.size():
		radii[i] *= SKIN
	var salt := absi(hash([pts[0], pts[pts.size() - 1]]))
	# The great ones carry the light in their cracks.
	var glow := 0.75 if thick > 4.5 else (0.3 if thick > 2.4 else 0.0)
	var sides := clampi(int(thick * 2.6) + 6, 8, 24 if pillar else 18)
	var floor_of := func(at: Vector3) -> float:
		return RootsPlan.floor_at(plan, pts[0].x, pts[0].y) if pillar else RootsPlan.floor_at(plan, at.x, at.z)
	_tube(into, spine, radii, sides, salt, glow, floor_of, 0.0, Callable() if pillar else _solid)

	if pillar:
		_draw_limbs(into, leaves, spine, radii, salt, floor_of)
		_draw_crown(leaves, spine[spine.size() - 1], radii[0], salt)


## The head at the very top of a pillar: clouds of leaves round one another.
func _draw_crown(leaves: Dictionary, top: Vector3, thick: float, salt: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = salt ^ 0x43524F57
	var spread := thick * 2.6
	for c in rng.randi_range(12, 16):
		var up := rng.randf_range(-0.45, 0.4)
		var where := top + Vector3(rng.randf_range(-spread, spread), up * spread, rng.randf_range(-spread, spread))
		_pad(leaves, where, rng.randf_range(5.4, 9.0), rng.randi(), 0.72 + (up + 0.45) * 0.36)


## One cloud of leaves, as tree_kit.pad makes it: a dark heart, and cards of leaves laid in layers over its face.
func _pad(leaves: Dictionary, middle: Vector3, radius: float, salt: int, light: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = salt
	var mesh := (leaves.crown as _Skins).at(middle)
	var wide := Vector3(radius, radius * 0.5, radius)
	var hue := rng.randf()
	# The dark leaves within: a few clusters that cross.
	var turned := rng.randf() * TAU
	for k in 4:
		var face := (Vector3(0.15, 1.0, 0.1) if k == 0
				else Vector3(cos(turned + k * 2.1), 0.35, sin(turned + k * 2.1))).normalized()
		var across := face.cross(Vector3.UP if k > 0 else Vector3.RIGHT).normalized()
		var down := face.cross(across)
		var w := radius * 0.8
		var h := radius * (0.55 if k == 0 else 0.42)
		_leaf_card(mesh, middle, middle, across * w, down * h, Color(light * 0.3, 0.0, hue), 0)
	var count := clampi(roundi(7.0 + radius * 4.4), 12, 34)
	var size := radius * clampf(remap(radius, 2.0, 5.0, 0.98, 0.76), 0.74, 1.0)
	var spin := rng.randf() * TAU
	for i in count:
		var y := 1.0 - 1.45 * (i + 0.5) / count
		var r := sqrt(maxf(1.0 - y * y, 0.0))
		var a := spin + i * 2.39996
		var d := Vector3(cos(a) * r, y, sin(a) * r)
		var p := middle + d * wide * (rng.randf_range(0.68, 1.02) + (0.16 if i % 5 == 0 else 0.0))
		var face := (d * Vector3(0.7, 1.0, 0.7) + Vector3(rng.randf_range(-0.55, 0.55), 0.75 + rng.randf_range(-0.4, 0.4),
				rng.randf_range(-0.55, 0.55))).normalized()
		var across := face.cross(Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0),
				rng.randf_range(-1.0, 1.0))).normalized()
		var down := face.cross(across)
		var s := size * rng.randf_range(0.8, 1.2) * 0.5
		var lit := light * clampf(0.62 + 0.42 * y + rng.randf_range(-0.1, 0.1), 0.12, 1.0)
		_leaf_card(mesh, p, middle, across * s, down * s, Color(lit, 0.12, hue), rng.randi() % 4)


## One card of the leaf atlas's cluster, lit as a part of the cloud round `middle`.
func _leaf_card(mesh: _Skin, p: Vector3, middle: Vector3, half_u: Vector3, half_v: Vector3, color: Color, turn: int) -> void:
	var first := mesh.verts.size()
	for k in 4:
		var corner: Vector2 = [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)][k]
		var at := p + half_u * corner.x + half_v * corner.y
		var uv: Vector2 = [Vector2(0.0, 1.0), Vector2(0.665, 1.0), Vector2(0.665, 0.0), Vector2(0.0, 0.0)][(k + turn) % 4]
		var out := (at - middle).normalized()
		mesh.add(at, (out + Vector3(0.0, 0.5, 0.0)).normalized(), half_u.normalized(), 1.0, uv, color)
	mesh.indices.append_array([first, first + 1, first + 2, first, first + 2, first + 3])


## Limbs that leave a pillar high up and reach out and upward, with strands hanging from them: the roof of the forest.
func _draw_limbs(into: _Skins, leaves: Dictionary, trunk: PackedVector3Array, radii: PackedFloat32Array, salt: int,
		floor_of: Callable) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = salt
	var count := rng.randi_range(2, 4)
	for k in count:
		var i := clampi(int(trunk.size() * rng.randf_range(0.38, 0.86)), 1, trunk.size() - 2)
		var from := trunk[i]
		var thick := radii[i] * rng.randf_range(0.38, 0.6)
		var out := Vector2.from_angle(TAU * k / count + rng.randf_range(-0.7, 0.7))
		var long := radii[0] * rng.randf_range(4.0, 8.0)
		var rise := long * rng.randf_range(0.15, 0.75)
		var spine := PackedVector3Array()
		var limb_radii := PackedFloat32Array()
		var steps := 10
		for s in steps + 1:
			var t := float(s) / steps
			var bend := out.rotated(sin(t * 3.0 + k) * 0.35)
			spine.append(from + Vector3(bend.x * long * t, rise * t * t + sin(t * PI) * long * 0.12, bend.y * long * t))
			limb_radii.append(thick * (lerpf(1.1, 0.18, t) + 0.75 * maxf(1.0 - t * 4.0, 0.0)))
		_tube(into, spine, limb_radii, 11, salt + k * 71 + 3, 0.0, floor_of, 0.0)
		for f in 2:
			var from_i := 4 + f * 3
			var turn := out.rotated(rng.randf_range(0.5, 1.2) * (1.0 if f == 0 else -1.0))
			var fork := PackedVector3Array()
			var fork_radii := PackedFloat32Array()
			var reach := long * rng.randf_range(0.28, 0.45)
			var climb := reach * rng.randf_range(0.2, 0.7)
			for s in 6:
				var t := s / 5.0
				fork.append(spine[from_i] + Vector3(turn.x * reach * t, climb * t + sin(t * PI) * reach * 0.16,
						turn.y * reach * t))
				fork_radii.append(limb_radii[from_i] * lerpf(0.85, 0.12, t))
			_tube(into, fork, fork_radii, 7, salt + k * 71 + f + 11, 0.0, floor_of, 0.0)
			_pad(leaves, fork[5], rng.randf_range(2.0, 3.6), rng.randi(), 0.86)
		# The leaves it lifts into the light, in masses round its outer half, and moss that hangs below them.
		for c in rng.randi_range(7, 10):
			var at := rng.randi_range(steps / 2 - 1, steps)
			var spread := long * 0.2 + 2.5
			var up := rng.randf_range(-0.15, 0.6)
			var where := spine[at] + Vector3(rng.randf_range(-spread, spread), spread * up,
				rng.randf_range(-spread, spread))
			_pad(leaves, where, rng.randf_range(3.6, 6.2), rng.randi(), 0.72 + (up + 0.15) * 0.34)
		for c in rng.randi_range(3, 6):
			var at := rng.randi_range(3, steps)
			_beard(leaves, spine[at] - Vector3.UP * (limb_radii[at] * 0.6), rng.randf_range(4.0, 11.0),
				rng.randf_range(2.0, 4.2), rng.randf() * TAU, rng.randf())
		for h in rng.randi_range(0, 3):
			var at := rng.randi_range(2, steps - 1)
			var top := spine[at]
			var drop := rng.randf_range(5.0, 17.0)
			var strand := PackedVector3Array()
			var strand_radii := PackedFloat32Array()
			var low: float = floor_of.call(top)
			drop = minf(drop, top.y - low - 9.0)
			if drop < 3.0:
				continue
			for s in 7:
				var t := s / 6.0
				strand.append(top + Vector3(sin(t * 4.0 + h) * 0.35, -drop * t, cos(t * 3.0 + h) * 0.35))
				strand_radii.append(lerpf(0.28, 0.05, t))
			_tube(into, strand, strand_radii, 5, salt + h, 0.0, floor_of, 0.0)


## A beard of hanging moss, as tree_kit.hang makes it: two strips of the leaf atlas that cross.
func _beard(leaves: Dictionary, top: Vector3, length: float, width: float, yaw: float, hue: float) -> void:
	var mesh := (leaves.crown as _Skins).at(top)
	for k in 2:
		var side := Vector3(cos(yaw + k * PI * 0.5), 0.0, sin(yaw + k * PI * 0.5))
		var out := Vector3(-side.z, 0.7, side.x).normalized()
		var base := mesh.verts.size()
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
			mesh.add(top + side * (corner.x - 0.5) * width - Vector3.UP * corner.y * length, out, side, 1.0,
				Vector2(lerpf(0.668, 0.998, corner.x), corner.y), Color(0.75 - 0.2 * corner.y, corner.y, hue))
		mesh.indices.append_array([base, base + 1, base + 2, base, base + 2, base + 3])


## A tube along `spine`, ridged and knotted, closed at both ends. `flare` widens its foot into buttresses.
func _tube(into: _Skins, spine: PackedVector3Array, radii: PackedFloat32Array, sides: int, salt: int, glow: float,
		floor_of: Callable, flare: float, solid: Callable = Callable()) -> void:
	var rings := spine.size()
	var phase := float(salt % 1000) * 0.0101
	var tone := float(salt % 101) / 100.0
	var thick := 0.0
	for r in radii:
		thick = maxf(thick, r)
	# The grain of a thick one slants no more than that of a thin one, or the bark is drawn out in smears.
	var twist := minf(0.06 + 0.05 * float(salt % 7) / 7.0, 0.3 / maxf(thick, 0.1)) * (1.0 if salt % 2 == 0 else -1.0)
	var tiles := maxf(roundf(TAU * thick * 0.85 / TILE.x), 1.0)
	# Strands of the grain that stand round it, as on the kit's trunks.
	var lobes := 3 if sides < 10 else (4 if sides < 16 else 6)
	var deep := clampf(0.1 + thick * 0.015, 0.12, 0.17)
	var grid: Array[PackedVector3Array] = []
	var shades: Array[PackedFloat32Array] = []
	var lengths := PackedFloat32Array()
	var side := Vector3.ZERO
	var s := 0.0
	for i in rings:
		var along := (spine[mini(i + 1, rings - 1)] - spine[maxi(i - 1, 0)]).normalized()
		if i > 0:
			s += spine[i].distance_to(spine[i - 1])
		lengths.append(s)
		# The frame is carried along the root, so the ridges do not wind round it at a bend.
		if side == Vector3.ZERO:
			side = along.cross(Vector3.RIGHT if absf(along.y) > 0.9 else Vector3.UP)
		side = (side - along * side.dot(along)).normalized()
		var up := side.cross(along).normalized()
		var ring := PackedVector3Array()
		var lit := PackedFloat32Array()
		var low: float = floor_of.call(spine[i])
		for j in sides:
			var a := TAU * j / sides
			var turned := a + s * twist + phase
			var wave := absf(sin(turned * lobes * 0.5 + 0.7 * sin(turned + phase)))
			var k := 1.0 + deep * 1.3 * (pow(wave, 0.55) - 0.68) + 0.025 * sin(turned * 7.0 + 1.9 - s * 0.11) \
				+ (LevelNoise.value(s * 0.23, j * 0.77 + phase, 41) - 0.5) * 0.14 \
				+ (LevelNoise.value(s * 0.09, phase, 43) - 0.5) * 0.12
			var dir := side * cos(a) + up * sin(a)
			if dir.y >= 0.35:
				# Never inside what is walked on along its back.
				k = maxf(k, 0.985)
			elif dir.y < -0.5 and spine[i].y - radii[i] - low > 0.8:
				# The belly of an arch hangs no lower than it is solid.
				k = minf(k, 1.0)
			var p := spine[i] + dir * radii[i] * k
			if flare > 0.0:
				var foot := 1.0 - LevelNoise.smooth(0.0, 13.0, p.y - low)
				var root_at := spine[i] + dir * radii[i] * flare * foot * maxf(sin(a * 5.0 + phase), 0.0) * 1.6
				p += root_at - spine[i]
			if solid.is_valid() and dir.y < 0.35:
				p = _to_solid(p, Vector2(dir.x, dir.z), Vector2(along.x, along.z), low, radii[i], solid)
			ring.append(p)
			lit.append(1.0 - minf(deep * 2.6, 0.5) * (1.0 - pow(wave, 0.55)))
		grid.append(ring)
		shades.append(lit)
	var chunk := 8
	for from in range(0, rings - 1, chunk):
		var to := mini(from + chunk, rings - 1)
		var mesh := into.at(spine[(from + to) / 2])
		var base := mesh.verts.size()
		for i in range(from, to + 1):
			var low: float = floor_of.call(spine[i])
			for j in sides + 1:
				var w := j % sides
				var p := grid[i][w]
				var round_ := grid[i][(w + 1) % sides] - grid[i][(w + sides - 1) % sides]
				var forth := grid[mini(i + 1, rings - 1)][w] - grid[maxi(i - 1, 0)][w]
				var normal := round_.cross(forth).normalized()
				if normal.dot(p - spine[i]) < 0.0:
					normal = -normal
				var tangent := round_.normalized()
				var hand := -1.0 if normal.cross(tangent).dot(forth) > 0.0 else 1.0
				mesh.add(p, normal, tangent, hand,
					Vector2(tiles * (float(j) / sides + twist * lengths[i] / TAU), lengths[i] / TILE.y),
					Color(1.0 - LevelNoise.smooth(0.0, 2.6, p.y - low), glow, tone, shades[i][w]))
		for i in to - from:
			for j in sides:
				var a := base + i * (sides + 1) + j
				var b := a + sides + 1
				mesh.quad(a, a + 1, b + 1, b, spine[from + i])
	_cap(into, grid[0], spine[0], spine[0] - spine[1], glow, tone)
	_cap(into, grid[rings - 1], spine[rings - 1], spine[rings - 1] - spine[rings - 2], glow, tone)


## A pillar stands on a wall of ground 8 m high and as wide as its foot (RootsPlan): the trunk is drawn that wide all the
## way up it, and draws in above.
func _swell_foot(spine: PackedVector3Array, radii: PackedFloat32Array) -> void:
	var ground := spine[0].y + 1.0
	var wide := (radii[0] * RootsPlan.SOLID + 0.05) / SKIN
	var foot := PackedVector3Array()
	var foot_radii := PackedFloat32Array()
	var next := 1
	for height: float in [-1.0, 1.0, 3.5, 6.0, 8.6, 10.8, 13.5]:
		while next < spine.size() - 1 and spine[next].y - ground < height:
			next += 1
		var t := clampf(inverse_lerp(spine[next - 1].y, spine[next].y, ground + height), 0.0, 1.0)
		var trunk := spine[next - 1].lerp(spine[next], t)
		var own := lerpf(radii[next - 1], radii[next], t)
		var free := LevelNoise.smooth(8.6, 13.5, height)
		foot.append(Vector3(lerpf(spine[0].x, trunk.x, free), ground + height, lerpf(spine[0].z, trunk.z, free)))
		foot_radii.append(lerpf(wide * (1.0 + 0.04 * sin(height * 0.9)), own, free))
	for i in range(1, spine.size()):
		if spine[i].y - ground > 16.0:
			foot.append(spine[i])
			foot_radii.append(radii[i])
	spine.clear()
	spine.append_array(foot)
	radii.clear()
	radii.append_array(foot_radii)


## Where a root stands on the ground its skin is put where the solid ends at that height, so that what is seen is what is
## walked into, and no step of the ground stands out of the wood. `outward` and `along` are flat directions.
func _to_solid(p: Vector3, outward: Vector2, along: Vector2, low: float, radius: float, solid: Callable) -> Vector3:
	var height := p.y - low
	if height < 0.2 or height > 4.5 or outward.length_squared() < 0.12:
		return p
	var out := outward.normalized()
	var want := p.y - 0.12
	var reach := -INF
	var ahead := along.normalized() * 0.5
	var at := Vector2(p.x, p.z)
	var most := 1.4
	var least := -minf(radius * 0.7, 3.0)
	for shift: Vector2 in [Vector2.ZERO, ahead, -ahead]:
		var t := 0.0
		if float(solid.call(at.x + shift.x, at.y + shift.y)) >= want:
			while t + 0.3 <= most \
					and float(solid.call(at.x + shift.x + out.x * (t + 0.3), at.y + shift.y + out.y * (t + 0.3))) >= want:
				t += 0.3
		else:
			t = -0.3
			while t >= least and float(solid.call(at.x + shift.x + out.x * t, at.y + shift.y + out.y * t)) < want:
				t -= 0.3
			if t < least:
				continue
		reach = maxf(reach, t)
	if reach == -INF:
		return p
	return p + Vector3(out.x, 0.0, out.y) * (reach + 0.15)


## The blunt end of a root: a cone from its last ring.
func _cap(into: _Skins, ring: PackedVector3Array, middle: Vector3, out: Vector3, glow: float, tone: float) -> void:
	var mesh := into.at(middle)
	var sides := ring.size()
	var along := out.normalized()
	var radius := ring[0].distance_to(middle)
	var tip := middle + along * radius * 0.9
	for j in sides:
		var a := ring[j]
		var b := ring[(j + 1) % sides]
		var normal := (b - a).cross(tip - a).normalized()
		if normal.dot((a + b) * 0.5 - middle + along) < 0.0:
			normal = -normal
		var base := mesh.verts.size()
		var tangent := (b - a).normalized()
		for p: Vector3 in [a, b, tip]:
			mesh.add(p, normal, tangent, 1.0, Vector2(float(j + int(p == b)) / sides, p.distance_to(a) / TILE.y),
				Color(0.0, glow, tone))
		mesh.tri(base, base + 1, base + 2, middle)


# --- The mother root ------------------------------------------------------------------------------------------

## Her mound (the skin of the height field), the roots that wind down over it, the posts of the door and the arch of
## living wood that roofs the hollow.
func _draw_heart(into: _Skins, layout: LevelGenerator.Layout, plan: Dictionary) -> void:
	var heart: Vector2 = plan.heart
	var facing: Vector2 = plan.facing
	var side := facing.orthogonal()
	var floor_h: float = plan.heart_floor
	var reach := int(RootsPlan.HEART_RADIUS * 1.4) + 1
	var mesh := into.at(Vector3(heart.x, floor_h, heart.y))
	var base := mesh.verts.size()
	var origin := Vector2(roundf(heart.x), roundf(heart.y))
	var wide := reach * 2 + 1
	for j in wide:
		for i in wide:
			var at := origin + Vector2(i - reach, j - reach)
			var h := layout.terrain_at(at.x, at.y)
			var normal := Vector3(layout.terrain_at(at.x - 1.0, at.y) - layout.terrain_at(at.x + 1.0, at.y), 2.0,
				layout.terrain_at(at.x, at.y - 1.0) - layout.terrain_at(at.x, at.y + 1.0)).normalized()
			var tangent := Vector3.RIGHT.slide(normal).normalized()
			mesh.add(Vector3(at.x, h + 0.08, at.y), normal, tangent, 1.0, Vector2(at.x / TILE.x, (at.y + h) / TILE.y),
				Color(1.0 - LevelNoise.smooth(0.0, 2.6, h - floor_h), 0.3, 0.45))
	for j in wide - 1:
		for i in wide - 1:
			var a := base + j * wide + i
			var tall := 0.0
			for k: int in [a, a + 1, a + wide, a + wide + 1]:
				tall = maxf(tall, mesh.verts[k].y - floor_h)
			if tall > 0.6:
				# Wound to face up: a point far below says so on the steepest side of the mound too.
				mesh.quad(a, a + 1, a + wide + 1, a + wide, mesh.verts[a] - Vector3.UP * 1000.0)
	var flat := func(_at: Vector3) -> float: return floor_h
	var rng := RandomNumberGenerator.new()
	rng.seed = int(plan.seed) ^ 0x4D4F5448
	# Roots that pour off the top of the mound, all round but the way the door looks.
	var count := 28
	for k in count:
		var angle := facing.angle() + 0.55 + (TAU - 1.1) * (k + rng.randf_range(0.15, 0.85)) / count
		var thick := rng.randf_range(0.7, 2.1)
		var spine := PackedVector3Array()
		var radii := PackedFloat32Array()
		var turn := rng.randf_range(-0.6, 0.6)
		var long := RootsPlan.HEART_RADIUS * rng.randf_range(1.15, 1.6)
		var steps := 14
		for i in steps + 1:
			var t := float(i) / steps
			var at := heart + Vector2.from_angle(angle + turn * t * t) * lerpf(1.5, long, t)
			var h := maxf(layout.terrain_at(at.x, at.y), floor_h)
			var round_it := thick * lerpf(1.25, 0.35, t)
			# Off the mound nothing of it is solid, so there it goes down into the floor.
			var on_it := LevelNoise.smooth(0.0, 1.2, h - floor_h)
			spine.append(Vector3(at.x, h + lerpf(-0.75 * round_it, thick * lerpf(0.35, -0.5, t * t), on_it), at.y))
			radii.append(round_it)
		_tube(into, spine, radii, 9, k * 131 + 7, 0.35 if k % 4 == 0 else 0.0, flat, 0.0)
	# The door's posts.
	for s: float in [-1.0, 1.0]:
		var spine := PackedVector3Array()
		var radii := PackedFloat32Array()
		var at := heart + facing * (RootsPlan.DOOR_AT - 0.2) + side * s * (RootsPlan.HOLLOW_HALF + 1.9)
		for i in 9:
			var t := i / 8.0
			var p := at - side * s * t * t * 2.4 - facing * t * 1.0
			spine.append(Vector3(p.x, floor_h - 1.0 + t * (RootsPlan.DOOR_HEIGHT + 4.2), p.y))
			radii.append(lerpf(2.5, 1.5, t))
		_tube(into, spine, radii, 14, 9001 + int(s), 0.8, flat, 0.2)
	# The living wood over the hollow: thick strands from jamb to jamb, the whole depth of it.
	var v := RootsPlan.HEART_RADIUS - RootsPlan.HOLLOW_DEPTH + 1.0
	var strand := 0
	while v <= RootsPlan.DOOR_AT + 0.6:
		var spine := PackedVector3Array()
		var radii := PackedFloat32Array()
		for i in 13:
			var u := lerpf(-1.0, 1.0, i / 12.0)
			var p := heart + facing * (v + sin(u * 2.3 + strand) * 0.5) + side * u * (RootsPlan.HOLLOW_HALF + 3.6)
			var sag := pow(absf(u), 4.0) * 4.4
			spine.append(Vector3(p.x, floor_h + RootsPlan.DOOR_HEIGHT + 1.55 + rng.randf_range(-0.2, 0.3) - sag, p.y))
			radii.append(2.25)
		_tube(into, spine, radii, 12, 7000 + strand * 17, 0.6, flat, 0.0)
		strand += 1
		v += 2.6


# --- Veins and light ------------------------------------------------------------------------------------------

## The veins in the ground: low ridged ribbons draped over the floor, broader and lit from within on the way from the
## mother root's door to each knot.
func _draw_veins(into: _Skins, layout: LevelGenerator.Layout, plan: Dictionary) -> void:
	for vein: Dictionary in plan.veins:
		var pts: PackedVector2Array = vein.pts
		# Only the glowing ones, which lead to the mother root: a dead runner that thin reads as a cable or a rail.
		if pts.size() < 2 or not vein.glow:
			continue
		var run := 0.0
		var base := -1
		var mesh: _Skin = null
		for i in pts.size():
			var along := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
			var across := along.orthogonal()
			# A root, not a cable: kinked, now thick and now thin.
			var p := pts[i] + across * (LevelNoise.value(i * 0.71, float(pts.size()), 51) - 0.5) * 1.5
			var t := float(i) / (pts.size() - 1)
			# Thin away to nothing under the landing: it is the ship's, and nothing lies across it.
			var half: float = lerpf(float(vein.w0), float(vein.w1), t) * 0.4 * smoothstep(9.0, 26.0, p.length()) \
			* (0.4 + 1.2 * LevelNoise.value(i * 0.37, float(pts.size()), 47))
			if i > 0:
				run += p.distance_to(pts[i - 1])
			if mesh == null or i % 12 == 0:
				var last := mesh
				var old := base
				mesh = into.at(Vector3(p.x, 0.0, p.y))
				base = mesh.verts.size()
				if last != null:
					# The ring before, again, so the pieces join.
					for k in 3:
						mesh.add(last.verts[old + k], last.normals[old + k], Vector3.RIGHT, 1.0, last.uvs[old + k],
							last.colors[old + k])
			var at := mesh.verts.size()
			for k in 3:
				var q := p + across * (k - 1) * half
				var h := layout.terrain_at(q.x, q.y)
				var raised := 0.02 + (minf(half * 0.25, 0.14) if k == 1 else 0.0)
				# Where a root lies over it, the vein goes under it.
				var sunk: bool = h - RootsPlan.floor_at(plan, q.x, q.y) > 0.8
				var lift := -1.0 if sunk or half < 0.02 else raised
				mesh.add(Vector3(q.x, h + lift, q.y), (Vector3.UP + Vector3(across.x, 0.0, across.y) * (k - 1) * 0.7).normalized(),
					Vector3.RIGHT, 1.0, Vector2(k * 0.5, run), Color(1.0, 0.0, 0.0))
			if i > 0:
				for k in 2:
					mesh.quad(at - 3 + k, at - 3 + k + 1, at + k + 1, at + k, mesh.verts[at + k] - Vector3.UP * 1000.0)
			base = at


## Shafts of cold light that stand in the gaps of the roof of the forest.
func _draw_shafts(root: Node3D, layout: LevelGenerator.Layout, plan: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(plan.seed) ^ 0x53484654
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.center_offset = Vector3(0.0, 0.5, 0.0)
	# Also where the sun comes down on the way to the mother root.
	var stand: PackedVector2Array = PackedVector2Array(plan.shafts)
	for i in range(1, plan.light.size(), 3):
		stand.append(plan.light[i])
	for at: Vector2 in stand:
		var foot := Vector3(at.x, layout.terrain_at(at.x, at.y) - 0.5, at.y)
		for i in rng.randi_range(1, 2):
			var shaft := MeshInstance3D.new()
			shaft.mesh = quad
			shaft.material_override = _shaft
			shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var off := Vector3(rng.randf_range(-5.0, 5.0), 0.0, rng.randf_range(-5.0, 5.0))
			shaft.position = foot + off
			shaft.scale = Vector3(rng.randf_range(2.2, 5.5), rng.randf_range(38.0, 60.0), 1.0)
			shaft.set_instance_shader_parameter("seed", rng.randf())
			shaft.visibility_range_end = 320.0
			root.add_child(shaft)


# --- Meshes ---------------------------------------------------------------------------------------------------

## One mesh in the making.
class _Skin:
	extends RefCounted
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()

	func add(p: Vector3, normal: Vector3, tangent: Vector3, hand: float, uv: Vector2, color: Color) -> void:
		verts.append(p)
		normals.append(normal)
		tangents.append_array([tangent.x, tangent.y, tangent.z, hand])
		uvs.append(uv)
		colors.append(color)

	## A triangle wound to face away from `inside`.
	func tri(a: int, b: int, c: int, inside: Vector3) -> void:
		var face := (verts[c] - verts[a]).cross(verts[b] - verts[a])
		if face.dot((verts[a] + verts[b] + verts[c]) / 3.0 - inside) < 0.0:
			indices.append_array([a, c, b])
		else:
			indices.append_array([a, b, c])

	func quad(a: int, b: int, c: int, d: int, inside: Vector3) -> void:
		tri(a, b, c, inside)
		tri(a, c, d, inside)


## Meshes gathered by the square of the map they lie in.
class _Skins:
	extends RefCounted
	const CELL := 64.0
	var cells: Dictionary = {}

	func at(p: Vector3) -> _Skin:
		var key := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
		if not cells.has(key):
			cells[key] = _Skin.new()
		return cells[key]

	## Take out every triangle that reaches into the space `inside` says yes to, looking only within `reach` of `near`.
	func clear(near: Vector2, reach: float, inside: Callable) -> void:
		for key: Vector2i in cells:
			var middle := (Vector2(key) + Vector2.ONE * 0.5) * CELL
			if middle.distance_to(near) > reach + CELL:
				continue
			var mesh: _Skin = cells[key]
			var kept := PackedInt32Array()
			for t in range(0, mesh.indices.size(), 3):
				var a := mesh.verts[mesh.indices[t]]
				var b := mesh.verts[mesh.indices[t + 1]]
				var c := mesh.verts[mesh.indices[t + 2]]
				if Vector2(a.x, a.z).distance_to(near) < reach \
						and [a, b, c, (a + b) * 0.5, (b + c) * 0.5, (c + a) * 0.5, (a + b + c) / 3.0].any(inside):
					continue
				kept.append_array([mesh.indices[t], mesh.indices[t + 1], mesh.indices[t + 2]])
			mesh.indices = kept

	## Add what `other` has gathered to these, square by square.
	func take_in(other: _Skins) -> void:
		for key: Vector2i in other.cells:
			if not cells.has(key):
				cells[key] = other.cells[key]
				continue
			var to: _Skin = cells[key]
			var from: _Skin = other.cells[key]
			var base := to.verts.size()
			to.verts.append_array(from.verts)
			to.normals.append_array(from.normals)
			to.tangents.append_array(from.tangents)
			to.uvs.append_array(from.uvs)
			to.colors.append_array(from.colors)
			var at := to.indices.size()
			to.indices.resize(at + from.indices.size())
			for i in from.indices.size():
				to.indices[at + i] = from.indices[i] + base

	func commit(root: Node3D, material: Material, shadows: bool) -> void:
		for key: Vector2i in cells:
			var skin: _Skin = cells[key]
			if skin.indices.is_empty():
				continue
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = skin.verts
			arrays[Mesh.ARRAY_NORMAL] = skin.normals
			arrays[Mesh.ARRAY_TANGENT] = skin.tangents
			arrays[Mesh.ARRAY_TEX_UV] = skin.uvs
			arrays[Mesh.ARRAY_COLOR] = skin.colors
			arrays[Mesh.ARRAY_INDEX] = skin.indices
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			var node := MeshInstance3D.new()
			node.mesh = mesh
			node.material_override = material
			if not shadows:
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(node)
