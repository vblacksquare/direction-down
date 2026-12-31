extends RefCounted
## What is seen of the Holder's attacks (threshold_holder.gd): its chains, the stumps that shelter from the pull, the
## points of darkness, the wave of the lash, the blocks that fly by, the dust drawn north. Looks only.

const TreantFx := preload("treant_fx.gd")
const Hole := preload("threshold_hole.gd")
const Chain := preload("threshold_holder_chain.gd")
const Site := preload("threshold_site.gd")

const STUMPS_MODEL := "res://mods/core/models/threshold_holder_stumps.glb"
## The box the stumps of that file fill.
const STUMP_MADE := Vector3(4.0, 4.6, 3.0)
const STONE := Color(0.27, 0.27, 0.29)
const DUST := Color(0.36, 0.35, 0.38, 0.55)
const AMBER := Color(1.0, 0.6, 0.2)
## How far north of its point it stands before the fight, metres: the point itself stays free.
const STANDS_OFF := 7.0
## Dead, it kneels this far north of its point. Stone as it is, it reaches 6 m south of where it kneels: the 6 m round
## the point, where one takes over, and a camera 6 m behind that hero, on any side, stay out of it.
const RESTS_OFF := 20.0
## ... of which this much is its own reach south; a bigger one (a mutation, a mod) kneels as much farther, up to twice.
const RESTS_BODY := 5.9
const RESTS_GROWN := Vector2(0.5, 2.0)
## Who dies farther from the point than this (called by a mod, sent off by the console) stays where it fell.
const RESTS_NEAR := 30.0
## Where it may kneel, from the first spot, is searched this far aside and farther north, in these steps.
const RESTS_ASIDE := 18.0
const RESTS_FARTHER := 12.0
const RESTS_STEP := 3.0
## The pieces of cover the station has on the Holder's deck by itself (threshold_land_dress.gd).
const LAND_STUMP := "th_anchor_stump"
## The clips it shows in place of others while it has let go: both arms free, no chain on them.
const FREED := ["idle", "walk", "sweep", "palm", "stones", "stones_loop", "stones_end"]


static var _stumps: Array[Mesh] = []


static func draw_solid(ctx: Dictionary, _dir: String) -> void:
	var data: Dictionary = ctx.solid.data
	var world: World = ctx.get("world")
	if data.has("holder_stump"):
		ctx.cancel = true
		(ctx.node as Node3D).add_child(stump(ctx.solid.size, int(data.get("n", 0))))
	elif str(data.get("sleeper", "")) == Site.BOSS:
		ctx.cancel = true
	elif data.has("holder_remnant"):
		ctx.cancel = true
		if world and world.fx_root():
			Remnant.seen(world, int(ctx.solid.id), data)
		return
	elif data.has("holder_here"):
		ctx.cancel = true
		if world and world.fx_root():
			Chain.of(world).marked(int(ctx.solid.id))
		return
	else:
		return
	# Its chain hangs over the edge before anything has woken.
	if world and world.fx_root():
		Chain.of(world)


## The stumps the station has on its deck, as boxes [centre, size, yaw].
static func land_stumps(level: Level) -> Array:
	var layout := level.layout
	var out: Array = []
	for piece: Dictionary in layout.placements:
		if not str(piece.id).begins_with(LAND_STUMP):
			continue
		for b: Array in layout.boxes:
			if absf(float(b[0]) - piece.center.x) < 0.5 and absf(float(b[2]) - piece.center.z) < 0.5:
				out.append([Vector3(b[0], b[1], b[2]), Vector3(b[3], b[4], b[5]), 0.0])
				break
	return out


## Where it comes to rest when it dies at `at`, its point being `point`, among `stones` (boxes [centre, size, yaw]).
## The server and the clients come to the same spot. `grown`: how big it died, times its own size.
static func rest_spot(point: Vector3, at: Vector3, stones: Array, grown: float = 1.0) -> Vector3:
	if Vector2(at.x - point.x, at.z - point.z).length() > RESTS_NEAR:
		return at
	var big := clampf(grown, RESTS_GROWN.x, RESTS_GROWN.y)
	var off := RESTS_OFF + RESTS_BODY * (big - 1.0)
	var first := Vector3(clampf(at.x, point.x - 6.0, point.x + 6.0), at.y, point.z - off)
	var best := first
	var score := INF
	var north := 0.0
	while north <= RESTS_FARTHER:
		var aside := -RESTS_ASIDE
		while aside <= RESTS_ASIDE:
			var spot := first + Vector3(aside, 0.0, -north)
			# The nearest of those with the fewest stones in them.
			var in_it := stones.filter(func(s: Array) -> bool: return kneels_into(spot, s, big)).size()
			var this := in_it * 1000.0 + Vector2(aside, north).length()
			if this < score:
				best = spot
				score = this
			aside += RESTS_STEP
		north += RESTS_STEP
	return best


## Whether the stone kneeling at `spot` would be into a stone of the deck (its body: 6.5 m to each side, 9 m north of
## where it kneels and 6 m south of it).
static func kneels_into(spot: Vector3, stone: Array, grown: float = 1.0) -> bool:
	var rel: Vector3 = (stone[0] as Vector3) - spot
	var half: Vector3 = (stone[1] as Vector3) * 0.5
	return absf(rel.x) < 6.5 * grown + half.x and rel.z > -9.0 * grown - half.z and rel.z < 6.0 * grown + half.z


## A stump of a broken pier (tools/blender/threshold_holder_stumps.py), as big as the box that stops bodies. Three of
## them, by `which`.
static func stump(size: Vector3, which: int) -> MeshInstance3D:
	if _stumps.is_empty():
		var scene: Node = (load(STUMPS_MODEL) as PackedScene).instantiate()
		for i in 3:
			var made := scene.find_child("stump%d*" % i, true, false) as MeshInstance3D
			var mesh: Mesh = made.mesh.duplicate()
			for k in mesh.get_surface_count():
				var from := mesh.surface_get_material(k) as BaseMaterial3D
				mesh.surface_set_material(k, Palette.toon(from.albedo_color if from else STONE, true))
			_stumps.append(mesh)
		scene.free()
	var mi := MeshInstance3D.new()
	mi.mesh = _stumps[posmod(which, 3)]
	mi.scale = size / STUMP_MADE
	return mi


static func waking(world: World, data: Dictionary, node: Node3D) -> void:
	var at: Vector3 = data.points[0]
	Chain.of(world).wake(at)
	var later := _later(node)
	for i in 10:
		later.after(0.4 * i, func() -> void:
			_dust(world, at + Vector3(0.0, 0.0, -STANDS_OFF * (1.0 - i / 10.0)), 3.0 + i * 0.5, 8)
			TreantFx._shake(world, at, 0.2 + i * 0.05, 80.0))


static func arrived(world: World, data: Dictionary) -> void:
	var at: Vector3 = data.points[0]
	_burst(world, at, float(data.radius), 36)
	TreantFx._shake(world, at, 1.0, TreantFx.FELT)


static func swept(world: World, data: Dictionary) -> void:
	var at: Vector3 = data.points[0]
	var reach: float = data.reach
	var half := deg_to_rad(float(data.angle))
	for i in 9:
		var a := float(data.yaw) + lerpf(-half, half, i / 8.0)
		var p := at + Vector3(-sin(a), 0.0, -cos(a)) * reach * 0.7
		_dust(world, p, 3.0, 6)
	TreantFx._shake(world, at, 0.8, 45.0)


static func palmed(world: World, data: Dictionary) -> void:
	var at: Vector3 = data.points[0]
	_burst(world, at, float(data.radius), 24)
	Sfx.play_at("holder_stone", at)
	TreantFx._shake(world, at, 1.0, 45.0)


static func lash_marks(_telegraph: Dictionary, _node: Node3D) -> void:
	pass


static func lashing(world: World, data: Dictionary, node: Node3D) -> void:
	# The slack of it is thrown out along the lane first, and lifts where it is about to be jerked.
	var slack := Lash.new()
	slack.setup(world, data, float(data.windup))
	node.add_child(slack)
	Sfx.play_at("holder_chain", data.points[0])
	TreantFx._shake(world, data.points[0], 0.3, 50.0)


static func lashed(world: World, data: Dictionary) -> void:
	var wave := Lash.new()
	wave.setup(world, data, 0.0)
	world.fx_root().add_child(wave)


## Before the stones are thrown: a ring of the face's light closes on it from far out, which reads from the deck.
static func gathering(world: World, data: Dictionary, node: Node3D) -> void:
	var state := world.boss_state()
	if state.get("stage", "") != "fight":
		return
	var drawn := world.drawn_enemy(int(state.slot))
	if drawn.is_empty():
		return
	var def: EnemyDef = Content.enemies[Site.BOSS]
	var k := def.height / Chain.MODEL_TOP * float(drawn.size)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.45
	torus.outer_radius = 1.66
	ring.mesh = torus
	var amber := StandardMaterial3D.new()
	amber.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	amber.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	amber.albedo_color = Color(AMBER, 0.0)
	ring.material_override = amber
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var face := Vector3(0.0, 10.45, -2.75) * k
	ring.position = drawn.position + Basis(Vector3.UP, drawn.yaw) * face
	# Stood up, facing where it faces.
	ring.basis = Basis(Vector3.UP, drawn.yaw) * Basis(Vector3.RIGHT, PI * 0.5)
	node.add_child(ring)
	ring.scale = Vector3.ONE * 3.4 * k
	var windup := float(data.windup)
	var closing := ring.create_tween().set_parallel()
	closing.tween_property(ring, "scale", Vector3.ONE * k, windup).set_ease(Tween.EASE_IN) \
		.set_trans(Tween.TRANS_QUAD)
	closing.tween_property(amber, "albedo_color:a", 0.95, windup)
	closing.chain().tween_callback(ring.queue_free)


static func pressing(world: World, data: Dictionary, node: Node3D) -> void:
	var at: Vector3 = data.points[0]
	var orb := _orb(0.4)
	orb.position = at + Vector3(0.0, 3.2, 0.0)
	node.add_child(orb)
	orb.scale = Vector3.ONE * 0.1
	orb.create_tween().tween_property(orb, "scale", Vector3.ONE, float(data.windup))
	_dust(world, at, 1.5, 6)


static func well(world: World, data: Dictionary, node: Node3D) -> void:
	var at: Vector3 = data.points[0]
	var dark := Well.new()
	dark.setup(world, at, float(data.windup), _orb(0.45))
	node.add_child(dark)
	Sfx.play_at("holder_dark", at)


static func well_falls(world: World, data: Dictionary) -> void:
	var at: Vector3 = data.points[0]
	_burst(world, at, float(data.radius), 24)
	Sfx.play_at("holder_stone", at)
	TreantFx._shake(world, at, 0.9, 40.0)


static func hauling(world: World, data: Dictionary, node: Node3D) -> void:
	Sfx.play_at("holder_chain", data.points[0])
	var rings := Countdown.new()
	rings.setup(world, float(data.windup))
	node.add_child(rings)


static func hauled(world: World, data: Dictionary) -> void:
	Sfx.play_at("holder_chain", data.points[0])
	Sfx.play_at("holder_stone", data.points[0])
	var p: Player = world.local_player
	if p:
		TreantFx._shake(world, p.position, 1.0, 10.0)
		_stream(world, p.position, 60)


static func letting_go(world: World, data: Dictionary, node: Node3D) -> void:
	var at: Vector3 = data.points[0]
	var later := _later(node)
	var chain := Chain.of(world)
	# The hand is open when the blow of this falls.
	later.after(float(data.windup), func() -> void: chain.run_out(1.3))
	for i in 6:
		later.after(0.33 * i, func() -> void:
			Sfx.play_at("holder_chain", at)
			TreantFx._shake(world, at, 0.3 + i * 0.1, 80.0))


## One step of the pull: the deck streams north, thicker the harder it pulls, and behind each stone it shows where the
## air is still.
static func pulling(world: World, data: Dictionary, node: Node3D) -> void:
	var current: Array = data.get("current", [2.0, 0.0])
	var strength := float(current[0])
	Hole.pull(1.0, float(data.windup) + 0.5)
	node.add_child(Freed.new())
	Chain.of(world).run_out(1.3)
	var gale := Gale.new()
	gale.setup(world, strength)
	node.add_child(gale)
	for box: Array in data.get("lee", []):
		node.add_child(_still(world, box))


## Behind a thrown stone: grit, and the amber of the face it circled.
static func shard_trail(on: Node, params: Dictionary) -> void:
	var at: Vector3 = params.position
	var motes := FxMotes.of(on)
	motes.puff(at, Vector3(0.0, 0.3, 0.0), DUST, 0.7, 0.6, 1.8, 0.5, 0.2)
	motes.puff(at, Vector3.ZERO, Color(AMBER, 0.75), 0.45, 0.9, 0.2, 0.22, 0.0)


## The still air behind a stone: pale on the deck, fading out where the pull takes hold again.
static func _still(world: World, box: Array) -> MeshInstance3D:
	var middle: Vector3 = box[0]
	var size: Vector3 = box[1]
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var near := size.z * 0.5
	var steps := 8
	for i in steps:
		var z0 := near + EnemyAttacks.LEE_REACH * i / steps
		var z1 := near + EnemyAttacks.LEE_REACH * (i + 1) / steps
		var a0 := 0.34 * (1.0 - float(i) / steps)
		var a1 := 0.34 * (1.0 - float(i + 1) / steps)
		for corner: Array in [[-1.0, z0, a0], [1.0, z0, a0], [1.0, z1, a1], [-1.0, z0, a0], [1.0, z1, a1], [-1.0, z1, a1]]:
			var p := middle + Vector3(float(corner[0]) * size.x * 0.5, 0.0, float(corner[1]))
			p.y = world.level.height_at(p.x, p.z) + 0.12
			tool.set_color(Color(0.62, 0.8, 1.0, float(corner[2])))
			tool.add_vertex(p)
	var mi := MeshInstance3D.new()
	mi.mesh = tool.commit()
	var pale := StandardMaterial3D.new()
	pale.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pale.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pale.vertex_color_use_as_albedo = true
	pale.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = pale
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func block(world: World, data: Dictionary, node: Node3D) -> void:
	var flying := Block.new()
	flying.setup(data.points[0], float(data.length), float(data.windup),
		stump(Vector3(3.4, 1.5, 2.6), int(data.points[0].x * 7.0)))
	node.add_child(flying)


static func blocked(world: World, data: Dictionary) -> void:
	var from: Vector3 = data.points[0]
	for i in 8:
		_dust(world, from + Vector3(0.0, 0.0, -float(data.length) * (i + 0.5) / 8.0), 2.2, 5)
	Sfx.play_at("holder_stone", from + Vector3(0.0, 0.0, -float(data.length) * 0.5))


static func caught(world: World, data: Dictionary, _node: Node3D) -> void:
	var at: Vector3 = data.points[0]
	Chain.of(world).take(float(data.windup))
	Sfx.play_at("holder_chain", at, 4.0)
	_burst(world, at, 6.0, 24)
	TreantFx._shake(world, at, 1.0, 60.0)


static func hauling_back(world: World, data: Dictionary, node: Node3D) -> void:
	var chain := Chain.of(world)
	_later(node).after(0.6, func() -> void: chain.take(0.45))
	Sfx.play_at("holder_chain", data.points[0], 3.0)
	TreantFx._shake(world, data.points[0], 0.5, 60.0)


static func hauled_back(world: World, data: Dictionary) -> void:
	var at: Vector3 = data.points[0]
	_burst(world, at, float(data.radius), 36)
	TreantFx._shake(world, at, 1.0, TreantFx.FELT)


static func dies(world: World, death: Dictionary) -> bool:
	if world.fx_root() == null:
		return false
	var at: Vector3 = death.position
	var def: EnemyDef = Content.enemies[Site.BOSS]
	var size := float(death.get("scale", def.size_scale()))
	var rest := rest_spot(Chain.point(world), at, land_stumps(world.level), size / def.size_scale())
	return Remnant.killed(world, at, float(death.yaw), rest, size)


# --- Helpers ------------------------------------------------------------------

static func _later(node: Node3D) -> TreantFx.Later:
	var later := TreantFx.Later.new()
	node.add_child(later)
	return later


static func _dust(world: World, at: Vector3, radius: float, count: int) -> void:
	var motes := FxMotes.of(world.fx_root())
	for k in FxMotes.some(float(count), at):
		var a := randf() * TAU
		var p := at + Vector3(cos(a), 0.0, sin(a)) * randf_range(0.2, radius)
		motes.puff(p + Vector3(0.0, 0.3, 0.0), Vector3(cos(a), randf_range(0.3, 1.2), sin(a)) * 1.6, DUST,
			randf_range(0.8, 1.6), randf_range(0.5, 1.2), 2.4)


static func _burst(world: World, at: Vector3, radius: float, count: int) -> void:
	_dust(world, at, radius * 0.8, count)
	world.leave_mark("crater", at, Vector2.ONE * radius)


## Grit and dust running north past a point.
static func _stream(world: World, around: Vector3, count: int) -> void:
	var motes := FxMotes.of(world.fx_root())
	for k in FxMotes.some(float(count), around):
		var from := around + Vector3(randf_range(-14.0, 14.0), randf_range(0.1, 3.5), randf_range(-4.0, 16.0))
		motes.spark(from, Vector3(0.0, randf_range(-0.2, 0.4), -randf_range(9.0, 18.0)), Color(0.7, 0.66, 0.62, 0.7),
			0.7, 0.05, 0.03, 0.0, 0.0)


## A sphere of perfect black with a thin ring of amber light round it.
static func _orb(radius: float) -> Node3D:
	var root := Node3D.new()
	var ball := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	ball.mesh = sphere
	var black := StandardMaterial3D.new()
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	black.albedo_color = Color.BLACK
	ball.material_override = black
	root.add_child(ball)
	var rim := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = radius * 1.18
	torus.outer_radius = radius * 1.32
	rim.mesh = torus
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = AMBER
	rim.material_override = glow
	rim.rotation = Vector3(1.25, 0.0, 0.25)
	root.add_child(rim)
	return root


## A point of darkness that stands, grows heavier and falls in on itself.
class Well extends Node3D:
	const WELL_HIGH := 3.2
	const RINGS := 4

	var _rings: Array[MeshInstance3D] = []
	var _world: World
	var _time := 0.0
	var _lasts := 8.0
	var _orb: Node3D
	var _dusted := 0.0

	func setup(world: World, at: Vector3, lasts: float, orb: Node3D) -> void:
		_world = world
		_lasts = lasts
		position = at + Vector3(0.0, WELL_HIGH, 0.0)
		_orb = orb
		add_child(_orb)
		# A second ring across the first.
		var other := _orb.get_child(1).duplicate() as MeshInstance3D
		other.rotation = Vector3(-0.5, 1.1, -0.9)
		other.scale = Vector3.ONE * 1.25
		_orb.add_child(other)
		# What it draws: dark rings closing on the spot under it, from as far as its current reaches.
		for i in RINGS:
			var ring := MeshInstance3D.new()
			var torus := TorusMesh.new()
			torus.inner_radius = 0.985
			torus.outer_radius = 1.0
			torus.rings = 48
			torus.ring_segments = 3
			ring.mesh = torus
			var dim := StandardMaterial3D.new()
			dim.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			dim.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			dim.albedo_color = Color(0.62, 0.5, 0.72, 0.0)
			ring.material_override = dim
			ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(ring)
			_rings.append(ring)

	func _process(delta: float) -> void:
		_time += delta
		var left := _lasts - _time
		var swell := minf(_time * 3.0, 1.0) * (1.0 + 0.3 * clampf(1.0 - left / 1.5, 0.0, 1.0))
		if left < 0.25:
			swell *= maxf(left / 0.25, 0.05)
		_orb.scale = Vector3.ONE * swell
		_orb.rotate_y(delta * 2.5)
		for i in _rings.size():
			var k := fposmod(_time * 0.6 + float(i) / RINGS, 1.0)
			var wide := lerpf(12.0, 0.8, k * k)
			_rings[i].position.y = 0.2 - WELL_HIGH
			_rings[i].scale = Vector3(wide, 0.4, wide)
			(_rings[i].material_override as StandardMaterial3D).albedo_color.a = 0.7 * sin(k * PI) * minf(_time, 1.0)
		_dusted -= delta
		if _dusted <= 0.0:
			_dusted = 0.08
			var motes := FxMotes.of(_world.fx_root())
			for k in FxMotes.some(4.0, position):
				var a := randf() * TAU
				var far := randf_range(3.0, 13.0)
				var from := position + Vector3(cos(a) * far, randf_range(-1.4, 1.0), sin(a) * far)
				motes.spark(from, (position - from) * 1.4, Color(0.75, 0.55, 0.35, 0.8), 0.7, 0.07, 0.03, 0.0, 0.0)


## The lash: a run of chain along its lane. Before the blow it lies there and lifts at the near end; with it a hump runs
## out along it to the far end.
class Lash extends Node3D:
	const SPEED := 34.0
	const LINK := 1.75
	const HUMP := 2.6

	var _world: World
	var _from: Vector3
	var _ahead: Vector3
	var _length := 45.0
	var _width := 6.0
	var _front := 3.0
	var _windup := 0.0
	var _time := 0.0
	var _dusted := 0.0
	var _links: MultiMesh

	func setup(world: World, data: Dictionary, windup: float) -> void:
		_world = world
		_from = data.points[0]
		var yaw: float = data.yaw
		_ahead = Vector3(-sin(yaw), 0.0, -cos(yaw))
		_length = data.length
		_width = data.width
		_windup = windup
		_links = MultiMesh.new()
		_links.transform_format = MultiMesh.TRANSFORM_3D
		_links.mesh = Chain._link()
		_links.instance_count = int(_length / LINK) + 1
		var many := MultiMeshInstance3D.new()
		many.multimesh = _links
		# Lighter and thinner than on the arm: it lies at the watcher's feet, between them and the camera.
		many.material_override = Palette.toon(Chain.IRON.lightened(0.2))
		add_child(many)
		_lay()

	func _process(delta: float) -> void:
		if _world.paused:
			return
		_time += delta
		if _windup <= 0.0:
			_front += SPEED * delta
			if _front > _length:
				queue_free()
				return
			_dust(delta)
		_lay()

	func _lay() -> void:
		var side := Vector3(-_ahead.z, 0.0, _ahead.x)
		var ready := clampf(_time / maxf(_windup, 0.1), 0.0, 1.0)
		var n := 0
		for i in _links.instance_count:
			var s := 3.0 + i * LINK
			# Thrown out in the first moments of the windup.
			if _windup > 0.0 and s > _length * minf(_time * 3.0, 1.0):
				break
			var here := _at(s, ready, side)
			var way := _at(s + 0.6, ready, side) - here
			var z := way.normalized()
			var x := z.cross(Vector3.UP).normalized()
			var basis := Basis(x, x.cross(z).normalized(), z) * Basis(Vector3(0.0, 0.0, 1.0),
				0.25 if i % 2 == 0 else PI * 0.5 + 0.25)
			_links.set_instance_transform(n, Transform3D(basis.scaled_local(Vector3.ONE * 0.68), here))
			n += 1
		_links.visible_instance_count = n

	func _at(s: float, ready: float, side: Vector3) -> Vector3:
		var high := 0.0
		var swing := sin(s * 0.33) * 0.9
		if _windup > 0.0:
			high = HUMP * 1.4 * ready * ready * exp(-pow((s - 4.0) / 4.0, 2.0))
		else:
			var d := s - _front
			high = HUMP * exp(-d * d / 7.0) + 0.6 * exp(-pow(d + 6.0, 2.0) / 9.0)
			swing *= clampf((s - _front) / 6.0, 0.0, 1.0)
		var at := _from + _ahead * s + side * swing
		at.y = _world.level.height_at(at.x, at.z) + 0.22 + high
		return at

	func _dust(delta: float) -> void:
		_dusted -= delta
		if _dusted > 0.0:
			return
		_dusted = 0.03
		var at := _from + _ahead * _front
		at.y = _world.level.height_at(at.x, at.z)
		var side := Vector3(-_ahead.z, 0.0, _ahead.x)
		var motes := FxMotes.of(_world.fx_root())
		for k in FxMotes.some(6.0, at):
			motes.puff(at + side * randf_range(-_width, _width) * 0.5, Vector3(0.0, randf_range(1.0, 4.0), 0.0),
				Color(0.36, 0.35, 0.38, 0.55), 1.0, 0.5, 2.4)


## Rings under every hero as the chain goes taut: when they close, the deck jolts.
class Countdown extends Node3D:
	var _world: World
	var _time := 0.0
	var _lasts := 1.8
	var _rings: Array[MeshInstance3D] = []

	func setup(world: World, lasts: float) -> void:
		_world = world
		_lasts = lasts

	func _process(delta: float) -> void:
		_time += delta
		var p: Player = _world.local_player
		if p == null:
			return
		if _rings.is_empty():
			for i in 2:
				var ring := MeshInstance3D.new()
				var torus := TorusMesh.new()
				torus.inner_radius = 0.92
				torus.outer_radius = 1.0
				ring.mesh = torus
				var mat := StandardMaterial3D.new()
				mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				mat.albedo_color = Palette.DANGER
				ring.material_override = mat
				add_child(ring)
				_rings.append(ring)
		var at := p.position
		at.y = _world.level.height_at(at.x, at.z) + 0.15
		var k := clampf(_time / _lasts, 0.0, 1.0)
		_rings[0].position = at
		_rings[0].scale = Vector3.ONE * lerpf(4.0, 1.0, k)
		_rings[1].position = at


## A block of the station torn loose, tumbling north low over the deck along its lane.
class Block extends Node3D:
	var _from: Vector3
	var _length := 44.0
	var _lasts := 1.6
	var _time := 0.0
	var _block: MeshInstance3D

	func setup(from: Vector3, length: float, windup: float, body: MeshInstance3D) -> void:
		_from = from
		_length = length
		_lasts = windup
		_block = body
		_block.visible = false
		add_child(_block)

	func _process(delta: float) -> void:
		_time += delta
		# It is over the middle of the lane as the blow lands, and gone north soon after.
		var k := (_time - (_lasts - 0.45)) / 0.9
		_block.visible = k >= 0.0 and k <= 1.6
		if not _block.visible:
			return
		_block.position = _from + Vector3(0.0, 1.2 + 0.25 * sin(k * 9.0), -_length * k)
		_block.rotation = Vector3(-k * 5.0, k * 1.4, k * 0.7)


## What the pull tears off the deck and carries north past whoever watches: splinters of stone and the lines of the air.
class Gale extends Node3D:
	const STONES := 46
	const LINES := 70
	const WIDE := 18.0

	var _world: World
	var _strength := 2.0
	var _stones: MultiMesh
	var _lines: MultiMesh
	## Of each stone and line: [where from the eye, how fast next to the others].
	var _at: Array = []

	func setup(world: World, strength: float) -> void:
		_world = world
		_strength = strength
		var chip := SphereMesh.new()
		chip.radius = 0.16
		chip.height = 0.22
		chip.radial_segments = 5
		chip.rings = 2
		_stones = _many(chip, STONES, Palette.toon(Color(0.3, 0.29, 0.31)))
		var line := BoxMesh.new()
		line.size = Vector3(0.025, 0.025, 1.0)
		var pale := StandardMaterial3D.new()
		pale.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		pale.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		pale.albedo_color = Color(0.82, 0.84, 0.92, 0.05 + 0.06 * strength)
		_lines = _many(line, LINES, pale)
		for i in STONES + LINES:
			_at.append([Vector3(randf_range(-WIDE, WIDE), randf_range(0.1, 5.0) if i >= STONES else
				randf_range(0.1, 1.6), randf_range(-WIDE, WIDE)), randf_range(0.7, 1.3)])
		_lay(0.0)

	func _many(mesh: Mesh, count: int, material: Material) -> MultiMesh:
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = mesh
		many.instance_count = count
		var node := MultiMeshInstance3D.new()
		node.multimesh = many
		node.material_override = material
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.custom_aabb = AABB(Vector3(-400.0, -50.0, -400.0), Vector3(800.0, 200.0, 800.0))
		add_child(node)
		return many

	func _process(delta: float) -> void:
		if not _world.paused:
			_lay(delta)

	func _lay(delta: float) -> void:
		var me: Player = _world.local_player
		if me == null:
			return
		var eye := me.position
		for i in _at.size():
			var one: Array = _at[i]
			var from: Vector3 = one[0]
			var speed := (5.0 + _strength * 4.0) * float(one[1])
			from.z -= speed * delta
			if from.z < -WIDE:
				from.z += WIDE * 2.0
				from.x = randf_range(-WIDE, WIDE)
			one[0] = from
			var at := eye + Vector3(from.x, 0.0, from.z)
			at.y = _world.level.height_at(at.x, at.z) + from.y
			if i < STONES:
				var spin := Basis.from_euler(Vector3(from.z * 1.3, from.x, from.z * 0.7))
				_stones.set_instance_transform(i, Transform3D(spin.scaled_local(Vector3.ONE * float(one[1])), at))
			else:
				_lines.set_instance_transform(i - STONES, Transform3D(Basis().scaled_local(Vector3(1.0, 1.0,
					speed * 0.14)), at))


## Its two arms are free while one of these is in the tree: the clips of the enemy are swapped for those without the
## chain, for every Holder drawn (there is one).
class Freed extends Node:
	static var _count := 0
	static var _held: Dictionary = {}

	func _enter_tree() -> void:
		var anim := _anim()
		if anim == null:
			return
		_count += 1
		if _count == 1:
			for clip: String in FREED:
				var other := clip + "@3"
				if anim.clips.has(clip) and anim.clips.has(other):
					_held[clip] = anim.clips[clip]
					anim.clips[clip] = anim.clips[other]

	func _exit_tree() -> void:
		var anim := _anim()
		if anim == null or _count == 0:
			return
		_count -= 1
		if _count == 0:
			for clip: String in _held:
				anim.clips[clip] = _held[clip]
			_held.clear()

	static func _anim() -> EnemyAnim:
		var def: EnemyDef = Content.enemies.get(Site.BOSS)
		return EnemyAnim.of(def.model) if def else null


## What is left of it: the body that goes down on its knees towards the hole, reaches, and lets its fingers open.
## It is drawn as a figure of the enemies' own, so it looks as the living one did, and it stops nobody.
class Remnant extends Node3D:
	const NAME := "HolderRemnant"
	## Seconds of the death clip: when its chain runs, when its knees come down, when the light of its face is out.
	const CHAIN_AT := 2.15
	const KNEES_AT := 2.0
	## How high the chain takes it off the deck to set it down: over the head and the camera of whoever stands there.
	const LIFT := 9.0
	const FINGERS := [4.2, 4.6, 5.0, 5.4]
	## Where the hand it has left is as its fingers come away, from its feet in the model's metres, facing north.
	const HAND := Vector3(-5.2, 10.4, -5.0)
	const LONG := 6.6

	var world: World
	var _figure: EnemyCasts.Figure
	var _from := Vector3.ZERO
	var _to := Vector3.ZERO
	var _yaw := 0.0
	var _size := 0.0  # times its model, as it died
	var _time := 0.0
	var _done := 0
	## The id of the mark it left, -1 while word of that has not come. One body to each Holder.
	var _solid := -1

	## The blow that killed it: what the game calls its death view with, more than once for one death. It and the mark
	## come in either order, and either may be all there is.
	static func killed(p_world: World, at: Vector3, yaw: float, to: Vector3, size: float) -> bool:
		if _near(p_world, at, func(r: Remnant) -> bool: return r._time < LONG):
			return true  # it is dying already
		return _new(p_world).dies(at, yaw, to, size)

	## The mark it left (threshold_holder.gd, _on_death), `id` of it: told again whenever the level's solids are. Who
	## saw it alive sees it die, who comes later finds it as it was left.
	static func seen(p_world: World, id: int, data: Dictionary) -> void:
		var from: Vector3 = data.from
		var size := float(data.get("size", 0.0))
		for node: Node in p_world.fx_root().get_children():
			if node is Remnant and not node.is_queued_for_deletion() and (node as Remnant)._solid == id:
				return
		var end := _near(p_world, from, func(r: Remnant) -> bool: return r._solid < 0)
		if end:  # the blow came first
			end._solid = id
			end._to = data.stays
			return
		end = _new(p_world)
		end._solid = id
		if Chain.of(p_world).knows(int(data.get("mark", -1))):
			end.dies(from, float(data.yaw), data.stays, size)
		else:
			end.stays(data.stays, size)

	static func _new(p_world: World) -> Remnant:
		var end := Remnant.new()
		end.name = NAME
		end.world = p_world
		p_world.fx_root().add_child(end, true)
		return end

	## One that fell about `at` and that `open` accepts, or null.
	static func _near(p_world: World, at: Vector3, open: Callable) -> Remnant:
		for node: Node in p_world.fx_root().get_children():
			var end := node as Remnant
			if end and not end.is_queued_for_deletion() and open.call(end) \
					and Vector2(end._from.x - at.x, end._from.z - at.z).length() < 6.0:
				return end
		return null

	## It dies here and now. False when it cannot be drawn: the game's own death is shown then.
	func dies(at: Vector3, yaw: float, to: Vector3, size: float) -> bool:
		_size = size
		_from = at
		_yaw = yaw
		_to = to
		_time = 0.0
		if not _lay(0.0):
			return false
		Sfx.play_at("holder_call", at + Vector3(0.0, 10.0, 0.0), 3.0)
		return true

	## Who comes later finds it as it was left.
	func stays(at: Vector3, size: float) -> void:
		if _figure == null and _time == 0.0:
			_size = size
			_from = at
			_to = at
			_yaw = 0.0
			_time = 100.0
			_done = 100

	func _lay(time: float) -> bool:
		if _figure and world.body_lies(_figure):
			return true
		_figure = world.lay_body(Site.BOSS, "death", _from, _yaw, time, _size)
		return _figure != null

	func _process(delta: float) -> void:
		if world.paused:
			return
		if _figure and not world.body_lies(_figure):
			queue_free()  # the level it lay on is gone
			return
		if _figure == null and not _lay(minf(_time, LONG)):
			return
		_time += delta
		# The chain takes it a last time: off its feet, over to where it kneels, and down. Never through anybody.
		var far := Vector2(_to.x - _from.x, _to.z - _from.z).length()
		var way := carried(_time, far)
		_figure.at = _from.lerp(_to, way.x)
		_figure.at.y = world.level.height_at(_figure.at.x, _figure.at.z) + way.y
		_figure.yaw = lerp_angle(_yaw, 0.0, way.x)
		if _time < CHAIN_AT + 3.0:
			Chain.of(world).fallen(_figure.at, _figure.yaw, _size)
		_beats()

	## How much of the way to where it kneels is behind it (x) and how high it is over the deck (y), `time` seconds
	## after its death, when the way is `far` metres: up first, then across, then down.
	static func carried(time: float, far: float) -> Vector2:
		var up := smoothstep(0.05, 0.55, time) * (1.0 - smoothstep(1.55, 2.05, time))
		return Vector2(smoothstep(0.45, 1.85, time), LIFT * clampf(far / 6.0, 0.0, 1.0) * up)

	func _beats() -> void:
		var at := _figure.at
		var chain := Chain.of(world)
		if _done == 0 and _time >= KNEES_AT:
			_done = 1
			var motes := FxMotes.of(world.fx_root())
			for i in 40:
				var a := TAU * i / 40.0
				var out := Vector3(cos(a), 0.0, sin(a))
				motes.puff(at + out * randf_range(3.0, 8.0) + Vector3(0.0, 0.5, 0.0), out * randf_range(2.0, 6.0),
					DUST, randf_range(1.6, 3.0), 1.0, 4.0, 1.6, 0.6)
			Sfx.play_at("holder_stone", at, 5.0)
			TreantFx._shake(world, at, 1.0, TreantFx.FELT)
		if _done == 1 and _time >= CHAIN_AT:
			_done = 2
			chain.drag(3.0)
			Sfx.play_at("holder_chain", at, 5.0)
		while _done >= 2 and _done < 2 + FINGERS.size() and _time >= FINGERS[_done - 2]:
			_done += 1
			# A finger comes away from what it held: a last spark of the chain, and grit falling from the hand.
			var def: EnemyDef = Content.enemies[Site.BOSS]
			var k := def.height / Chain.MODEL_TOP * _size
			var hand := at + Basis(Vector3.UP, _figure.yaw) * (HAND * k)
			var motes := FxMotes.of(world.fx_root())
			for i in 7:
				var out := Vector3(randf_range(-1.0, 1.0), randf_range(-0.6, 1.0), randf_range(-1.0, 1.0))
				motes.spark(hand + out * 0.6, out * randf_range(4.0, 9.0), AMBER, 0.8, 0.16, 0.14, 6.0, 1.0)
				motes.puff(hand + out * 1.2, Vector3(0.0, randf_range(-5.0, -2.0), 0.0), DUST, 0.7, 1.0, 2.6, 1.4, 0.4)
			Sfx.play_at("holder_stone", hand, 1.0)
		if _done < 100 and _time >= LONG:
			_done = 100
			chain.run_out(0.1)
