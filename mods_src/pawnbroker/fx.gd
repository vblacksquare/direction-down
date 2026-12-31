# gdlint: disable=max-file-lines
extends RefCounted
## Client: what the Pawnbroker (boss.gd) looks like when she comes, leaps, plots and calls her debts in: promissory notes
## that come off her coat and close in on whoever owes, seals of red wax stamped under their feet, blue petals from her
## bouquet, torn earth where the axe comes down, chalk axes and ink that runs along a graph, the sweep of the axe and her
## coins on the ground. Her attacks call here (EnemyAttackDef.warn_view and strike_view); the effects are VfxDefs, so a
## mod can redraw one (docs/modding.md). Looks only, and nothing here is the danger colour, her wax is dark: red light is
## for what strikes, the telegraphs and the graphs that slide (they are her own to draw).

## This script, so the inner classes reach its constants and static functions.
const Me := preload("fx.gd")
const Graph := preload("graph.gd")
const Coins := preload("coins.gd")

const PAPER := Color(0.80, 0.75, 0.64)
const INK := Color(0.20, 0.17, 0.20)
const WAX := Color(0.27, 0.03, 0.05)
## The light in the percent sign of her axe.
const EMBER := Color(1.0, 0.42, 0.14)
const PETALS: Array[Color] = [Color(0.22, 0.36, 0.78), Color(0.32, 0.46, 0.86), Color(0.44, 0.56, 0.90), Color(0.30, 0.30, 0.66)]
const EARTH := Color(0.13, 0.088, 0.054)
const STONE := Color(0.24, 0.22, 0.195)
const DUST := Color(0.42, 0.37, 0.31, 0.55)
const CHALK := Color(0.80, 0.82, 0.80)
const GOLD := Color(0.66, 0.47, 0.15)
const PALE_DUST := Color(0.57, 0.53, 0.47, 0.42)

## How far away her coming is still felt by the camera, metres.
const FELT := 100.0
## Notes round one debtor when there is one, and the fewest however many there are.
const NOTES_EACH := 26
const NOTES_LEAST := 9

static var _note_mesh: ArrayMesh
static var _seal_mesh: ArrayMesh


## Registers the looks. Called by boss.gd with her coins (coins.gd), whose synced state says which lie where.
static func register(api: ModApi, coins: Coins) -> void:
	for look: Array in [["pawn_notes", _notes], ["pawn_petals", _petals], ["pawn_break", _break]]:
		api.vfx({"id": look[0], "play": look[1]})
	api.vfx({"id": "pawn_paid", "play": _paid, "warmup": false})
	api.vfx({"id": "pawn_debt", "play": _in_debt, "warmup": false})
	api.vfx({"id": "pawn_taken", "play": _taken, "warmup": false})
	api.vfx({"id": "pawn_warm", "play": _warm})
	api.on("boss.changed", _boss_changed)
	api.on("client.tick", func(ctx: Dictionary) -> void: _keep_hoard(ctx.world, coins.state))


# ---------------------------------------------------------------- what the attacks call


## She is on her way down from the sky.
static func falling(world: World, data: Dictionary, node: Node3D) -> void:
	var coming := Descent.new()
	coming.setup(world, data)
	node.add_child(coming)


static func arrival(world: World, data: Dictionary) -> void:
	var at: Vector3 = data.points[0]
	var size := float(data.get("size", 1.0))
	_play(world, "pawn_break", {"position": at, "radius": float(data.radius), "force": 1.4})
	_play(world, "pawn_notes", {"position": at + Vector3(0.0, 2.0, 0.0) * size, "count": 70.0, "radius": 3.0 * size, "force": 1.5})
	_play(world, "pawn_petals", {"position": at + Vector3(0.0, 6.0, 0.0) * size, "count": 46.0, "radius": 2.0 * size, "force": 1.2})
	_shake(world, at, 1.0, FELT)
	Rumble.play("roar")


## She draws the axe back.
static func gather(world: World, data: Dictionary, node: Node3D) -> void:
	var leap := Leap.new()
	leap.setup(world, data)
	node.add_child(leap)


static func lunge(world: World, data: Dictionary) -> void:
	var at: Vector3 = data.points[0]
	var size := float(data.get("size", 1.0))
	_play(world, "pawn_break", {"position": at, "radius": float(data.radius), "force": 1.0})
	_play(world, "pawn_notes", {"position": at + Vector3(0.0, 1.5, 0.0) * size, "count": 22.0, "radius": 2.0, "force": 1.0})
	_play(world, "pawn_petals", {"position": at + Vector3(0.0, 5.0, 0.0) * size, "count": 18.0, "radius": 1.5, "force": 0.9})
	_shake(world, at, 1.0, 36.0)


## One of her coins in flight (ProjectileDef.view), as big as a plate and turning over.
static func coin(_world: World, info: Dictionary) -> Node3D:
	return Coin.new(float(info.radius))


## She begins to plot: axes in chalk, and which function it is going to be.
static func plot(world: World, data: Dictionary, _node: Node3D) -> void:
	Axes.of(world, data).write(data)


## A line of the graph strikes.
static func graph(world: World, data: Dictionary) -> void:
	var wave := InkWave.new()
	wave.setup(world, data)
	world.fx_root().add_child(wave)


## She takes the axe far back to one side.
static func sweep_gather(world: World, data: Dictionary, node: Node3D) -> void:
	var drawn := Drawn.new()
	drawn.world = world
	drawn.data = data
	node.add_child(drawn)


## The axe goes round.
static func sweep(world: World, data: Dictionary) -> void:
	var swoosh := Swoosh.new()
	swoosh.setup(world, data)
	world.fx_root().add_child(swoosh)


## The lines of a graph begin to slide.
static func sliding(world: World, data: Dictionary, node: Node3D) -> void:
	var slide := Slide.new()
	slide.setup(world, data)
	node.add_child(slide)


## She holds her hand out for what lies: gold dust goes from every coin towards her.
static func collect(world: World, data: Dictionary, node: Node3D) -> void:
	var calling := Calling.new()
	calling.world = world
	calling.data = data
	node.add_child(calling)


## The coins fly home.
static func collected(world: World, data: Dictionary) -> void:
	var caster: Array = _caster(world, data)
	var to: Vector3 = (caster[0] as Vector3) + Vector3(0.0, 4.2, 0.0) * float(caster[2])
	for c: Array in data.values.get("coins", []):
		var from := _floor(world, Graph.spot(data, float(c[0]), float(c[1]))) + Vector3(0.0, 0.9, 0.0)
		var fly := Flying.new()
		fly.setup(world, from, to, float(Coins.SIZE[int(c[2])]))
		world.fx_root().add_child(fly)


## Puts a node under fx_root() that draws the coins that lie, when there are any.
static func _keep_hoard(world: World, state: SyncedState) -> void:
	if world == null or state == null or world.fx_root() == null or state.values().is_empty():
		return
	var found := world.fx_root().get_node_or_null("PawnHoard")
	if found == null or found.is_queued_for_deletion():
		var made := Hoard.new()
		made.name = "PawnHoard"
		made.world = world
		made.state = state
		world.fx_root().add_child(made)


## A hero has taken a coin. args: position, level.
static func _taken(parent: Node3D, args: Dictionary) -> Node:
	var at: Vector3 = args.get("position", Vector3.ZERO)
	var level := int(args.get("level", 0))
	var motes := FxMotes.of(parent)
	for i in FxMotes.some(14.0 + 10.0 * level, at):
		var a := randf() * TAU
		motes.spark(at + Vector3(0.0, 0.8, 0.0), Vector3(sin(a) * 2.6, randf_range(2.0, 7.0), cos(a) * 2.6), GOLD.lightened(0.25),
			randf_range(0.3, 0.7), 0.05, 0.07, 9.0, 1.0)
	Sfx.play_at("pawn_coin", at + Vector3.UP, 4.0)
	return null


## She calls the debts in.
static func audit(world: World, data: Dictionary, node: Node3D) -> void:
	var reckoning := Reckoning.new()
	reckoning.setup(world, data)
	node.add_child(reckoning)


## Her death (EnemyDef.death_view): what her clip has, and every note she holds going up into the wind. The body itself is
## drawn as usual (false).
static func dies(world: World, death: Dictionary) -> bool:
	var at: Vector3 = death.position
	var yaw: float = death.yaw
	var size := float(death.get("scale", Dials.of("enemy_size")))
	var later := Later.new()
	world.fx_root().add_child(later)
	var spot := func(right: float, ahead: float) -> Vector3:
		return _floor(world, at + (_way(yaw) * ahead + _way(yaw - PI / 2.0) * right) * size)
	_play(world, "pawn_notes", {"position": at + Vector3(0.0, 3.0, 0.0) * size, "count": 34.0, "radius": 2.0, "force": 0.8})
	# the axe goes down beside her
	later.after(1.55, func() -> void:
		var p: Vector3 = spot.call(5.4, 3.6)
		_play(world, "pawn_break", {"position": p, "radius": 2.2, "force": 0.5})
		Sfx.play_at("pawn_land", p, -4.0)
		_shake(world, p, 0.5, 30.0))
	# her knees
	later.after(2.1, func() -> void:
		_dust(world.fx_root(), world, at, 3.4 * size, 26.0, 0.7)
		Sfx.play_at("pawn_step", at, 4.0)
		_shake(world, at, 0.45, 30.0))
	for i in 7:
		later.after(2.3 + 0.42 * i, func() -> void:
			var notes := Notes.of(world.fx_root())
			for k in FxMotes.some(9.0, at):
				var a := randf() * TAU
				var from := at + Vector3(sin(a), 0.0, cos(a)) * randf_range(1.0, 3.6) * size + Vector3(0.0, randf_range(0.2, 2.0), 0.0)
				notes.rise(from, at, randf_range(3.0, 4.6))
			_play(world, "pawn_petals", {"position": at + Vector3(0.0, 4.6, 0.0) * size, "count": 7.0, "radius": 1.6, "force": 0.35}))
	return false


# ---------------------------------------------------------------- the effects


## Notes thrown up that flutter down and lie a while. args: position, count, radius, force.
static func _notes(parent: Node3D, args: Dictionary) -> Node:
	var notes := Notes.of(parent)
	var at: Vector3 = args.get("position", Vector3.ZERO)
	var radius := float(args.get("radius", 2.0))
	var force := float(args.get("force", 1.0))
	var ground := _floor(args.get("world"), at).y if args.get("world") else at.y - 1.0
	for i in FxMotes.some(float(args.get("count", 12.0)), at):
		var a := randf() * TAU
		var out := Vector3(sin(a), 0.0, cos(a))
		notes.fling(at + out * radius * sqrt(randf()), out * randf_range(2.0, 7.5) * force
			+ Vector3(0.0, randf_range(3.0, 11.0) * force, 0.0), randf_range(5.0, 9.0), ground)
	return notes


## Petals off the bouquet. args: position, count, radius, force.
static func _petals(parent: Node3D, args: Dictionary) -> Node:
	var motes := FxMotes.of(parent)
	var at: Vector3 = args.get("position", Vector3.ZERO)
	var radius := float(args.get("radius", 1.0))
	var force := float(args.get("force", 1.0))
	var ground := _floor(args.get("world"), at).y if args.get("world") else at.y - 3.0
	for i in FxMotes.some(float(args.get("count", 8.0)), at):
		var a := randf() * TAU
		var out := Vector3(sin(a), randf_range(-0.2, 0.9), cos(a))
		motes.bit(at + out * radius * randf(), out * randf_range(0.8, 4.0) * force, Color(PETALS[randi() % PETALS.size()], 0.0),
			Vector3(0.17, 0.018, 0.14) * randf_range(0.8, 1.4), randf_range(2.6, 4.4), ground + 0.03, randf_range(1.6, 3.2),
			randf_range(3.0, 7.0))
	return motes


## The ground broken by the axe: earth and stones, dust, cracks with a glow in them that soon dies.
## args: position, radius, force.
static func _break(parent: Node3D, args: Dictionary) -> Node:
	var at: Vector3 = args.get("position", Vector3.ZERO)
	var radius := float(args.get("radius", 5.0))
	var force := float(args.get("force", 1.0))
	var world: Variant = args.get("world")
	_dust(parent, world, at, radius, 34.0 * force, force)
	var motes := FxMotes.of(parent)
	for i in FxMotes.some(52.0 * force, at):
		var a := randf() * TAU
		var out := Vector3(sin(a), 0.0, cos(a))
		var p := _floor(world, at + out * radius * sqrt(randf()) * 0.75)
		motes.bit(p + Vector3(0.0, 0.2, 0.0), out * randf_range(1.0, 7.0) + Vector3(0.0, randf_range(4.0, 13.0) * sqrt(force), 0.0),
			Color(STONE if i % 3 == 0 else EARTH, 0.0), _chunk(randf_range(0.1, 0.3) * sqrt(force)), randf_range(1.6, 3.0), p.y, 16.0, 9.0)
	Fx.show("treant_cracks", parent, {"position": at, "radius": radius * 1.25, "grow": 0.14, "hold": 0.7, "color": EMBER,
		"world": world})
	for i in FxMotes.some(26.0 * force, at):
		var a := randf() * TAU
		motes.spark(at + Vector3(0.0, 0.4, 0.0), Vector3(sin(a), 0.0, cos(a)) * randf_range(3.0, 11.0)
			+ Vector3(0.0, randf_range(2.0, 9.0), 0.0), EMBER, randf_range(0.35, 0.9), 0.045, 0.05)
	motes.lamp(at + Vector3(0.0, 1.6, 0.0), EMBER, 4.0 * force, 10.0, 0.35)
	if world is World:
		GroundMarks.press(at, radius)
		for i in 4:
			var a := TAU * i / 4.0 + randf()
			(world as World).leave_mark("crater", _floor(world, at + _way(a) * radius * 0.5), Vector2.ONE * radius * 0.8, a)
	return motes


static func _dust(parent: Node3D, world: Variant, at: Vector3, radius: float, count: float, force: float) -> void:
	var motes := FxMotes.of(parent)
	for i in FxMotes.some(count, at):
		var a := randf() * TAU
		var out := Vector3(sin(a), 0.0, cos(a))
		var p := _floor(world, at + out * radius * randf_range(0.2, 0.95))
		motes.puff(p + Vector3(0.0, 0.5, 0.0), out * randf_range(2.0, 7.0) * force + Vector3(0.0, randf_range(0.4, 2.8), 0.0),
			DUST if i % 3 else PALE_DUST, randf_range(1.5, 3.0), 1.3, randf_range(3.2, 5.6) * maxf(force, 0.6), 2.0, 0.45)


## A debtor has answered right: the seal cracks and the notes let go. args: peer, position.
static func _paid(parent: Node3D, args: Dictionary) -> Node:
	var at: Vector3 = args.get("position", Vector3.ZERO)
	var peer := int(args.get("peer", 0))
	Notes.of(parent).let_go(peer)
	var seal := Seal.under(parent, peer)
	if seal:
		seal.crack()
	Sfx.play_at("pawn_notes", at + Vector3.UP)
	return null


## A debtor has answered wrong or not at all: the seal melts and goes into them. args: peer, position.
static func _in_debt(parent: Node3D, args: Dictionary) -> Node:
	var at: Vector3 = args.get("position", Vector3.ZERO)
	var peer := int(args.get("peer", 0))
	Notes.of(parent).close_in(peer)
	var seal := Seal.under(parent, peer)
	if seal:
		seal.melt()
	var motes := FxMotes.of(parent)
	for i in FxMotes.some(30.0, at):
		var a := randf() * TAU
		var from := at + Vector3(sin(a), 0.0, cos(a)) * randf_range(0.7, 1.4) + Vector3(0.0, randf_range(0.0, 0.5), 0.0)
		motes.spark(from, Vector3(cos(a) * 2.2, randf_range(1.6, 4.4), -sin(a) * 2.2), Color(0.85, 0.10, 0.08), randf_range(0.5, 1.1),
			0.05, 0.10, -1.0, 1.6, randf() * 0.3)
	motes.lamp(at + Vector3(0.0, 1.0, 0.0), Color(0.85, 0.10, 0.08), 3.0, 6.0, 0.8)
	return null


## Drawn only by the warm-up of a match: one of everything here, so that the first audit does not wait for the renderer.
static func _warm(parent: Node3D, args: Dictionary) -> Node:
	var root := Node3D.new()
	root.position = args.get("position", Vector3.ZERO)
	parent.add_child(root)
	for mesh: Mesh in [_note(), _wax()]:
		var one := MeshInstance3D.new()
		one.mesh = mesh
		root.add_child(one)
	var shade := MeshInstance3D.new()
	shade.mesh = Descent.shade()
	root.add_child(shade)
	var wall := MeshInstance3D.new()
	wall.mesh = InkWave.wall([Vector3.ZERO, Vector3(1.0, 0.0, 0.0), Vector3(2.0, 0.0, 0.0)])
	(wall.mesh.surface_get_material(0) as ShaderMaterial).set_shader_parameter("time", 0.2)
	root.add_child(wall)
	root.add_child(LyingCoin.new())
	return root


# ---------------------------------------------------------------- helpers


static func _play(world: World, id: String, args: Dictionary) -> void:
	args["world"] = world
	args["important"] = true
	Fx.play(id, world.fx_root(), args)


## The way a body turned by `yaw` faces.
static func _way(yaw: float) -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


static func _floor(world: Variant, p: Vector3) -> Vector3:
	if world is World and (world as World).level:
		p.y = (world as World).level.height_at(p.x, p.z)
	return p


## [where it stands, which way it faces, how large it is] for a telegraph of hers.
static func _caster(world: World, data: Dictionary) -> Array:
	var c := world.drawn_enemy(int(data.get("enemy", -1)))
	if c.is_empty():
		return [data.points[0], float(data.get("yaw", 0.0)), float(data.get("size", Dials.of("enemy_size")))]
	return [c.position, float(c.yaw), float(c.size)]


## The sides of a lump of earth or stone about `size` metres large.
static func _chunk(size: float) -> Vector3:
	return Vector3(randf_range(0.9, 1.4), randf_range(0.65, 1.1), randf_range(0.9, 1.6)) * size


## Shakes the local player's view: `strength` at the place, nothing `reach` metres away.
static func _shake(world: Variant, at: Vector3, strength: float, reach: float) -> void:
	if not world is World or (world as World).local_player == null:
		return
	var p: Player = (world as World).local_player
	p.shake = maxf(p.shake, strength * sqrt(clampf(1.0 - p.position.distance_to(at) / reach, 0.0, 1.0)))


static func _paint(rough := 1.0) -> StandardMaterial3D:
	var look := StandardMaterial3D.new()
	look.vertex_color_use_as_albedo = true
	look.vertex_color_is_srgb = true
	look.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	look.roughness = rough
	look.cull_mode = BaseMaterial3D.CULL_DISABLED
	return look


## A promissory note, 0.5 m by 0.7: bent, written on both sides, a seal at its foot.
static func _note() -> ArrayMesh:
	if _note_mesh:
		return _note_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bend := func(x: float, y: float, lift: float) -> Vector3:
		return Vector3(x, y, 0.16 * sin(y * 3.6) * 0.6 + 0.5 * x * x + lift)
	var patch := func(from: Vector2, to: Vector2, color: Color, lift: float, rows: int) -> void:
		st.set_color(color)
		for r in rows:
			for c in 2:
				var x0 := lerpf(from.x, to.x, c / 2.0)
				var x1 := lerpf(from.x, to.x, (c + 1) / 2.0)
				var y0 := lerpf(from.y, to.y, float(r) / rows)
				var y1 := lerpf(from.y, to.y, float(r + 1) / rows)
				for v: Vector2 in [Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y0), Vector2(x1, y1), Vector2(x0, y1)]:
					st.add_vertex(bend.call(v.x, v.y, lift))
	patch.call(Vector2(-0.25, -0.35), Vector2(0.25, 0.35), PAPER, 0.0, 4)
	for side: float in [0.006, -0.006]:
		patch.call(Vector2(-0.12, 0.23), Vector2(0.12, 0.28), INK, side, 1)
		for i in 4:
			patch.call(Vector2(-0.18, 0.13 - 0.075 * i), Vector2(0.18 - 0.05 * (i % 3), 0.15 - 0.075 * i), INK.lightened(0.25), side, 1)
		st.set_color(WAX.lightened(0.12))
		var middle := Vector2(0.12, -0.24)
		for i in 7:
			for v: Vector2 in [middle, middle + Vector2.from_angle(TAU * i / 7.0) * 0.075, middle + Vector2.from_angle(TAU * (i + 1) / 7.0) * 0.075]:
				st.add_vertex(bend.call(v.x, v.y, side * 1.6))
	st.generate_normals()
	st.set_material(_paint())
	_note_mesh = st.commit()
	return _note_mesh


## The seal that is stamped under a debtor: a cake of wax a metre across its half, run out at the edge, with a rim and a
## percent sign standing up from it.
static func _wax() -> ArrayMesh:
	if _seal_mesh:
		return _seal_mesh
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 22
	var edge: Array[float] = []
	for i in sides:
		edge.append(rng.randf_range(0.94, 1.08) + (rng.randf_range(0.08, 0.2) if i % 5 == 0 else 0.0))
	# [share of the edge, height, shade], from the outside in
	var rings: Array = [[1.0, 0.0, 0.5], [0.97, 0.07, 0.9], [0.84, 0.13, 1.6], [0.78, 0.13, 1.4], [0.74, 0.07, 0.5], [0.0, 0.07, 0.95]]
	var corner := func(ring: int, i: int) -> Vector3:
		var a := TAU * i / sides
		var r: float = (edge[i % sides] if ring < 2 else 1.0) * float(rings[ring][0])
		return Vector3(cos(a) * r, rings[ring][1], sin(a) * r)
	for ring in rings.size() - 1:
		for i in sides:
			var shade: float = (rings[ring][2] + rings[ring + 1][2]) * 0.5
			st.set_color(Color(WAX.r * shade, WAX.g * shade, WAX.b * shade))
			for v: Array in [[ring, i], [ring + 1, i], [ring + 1, i + 1], [ring, i], [ring + 1, i + 1], [ring, i + 1]]:
				st.add_vertex(corner.call(v[0], v[1]))
	st.set_color(Color(WAX.r * 1.9, WAX.g * 1.9, WAX.b * 1.9))
	var raise := func(outline: Array[Vector2]) -> void:
		var middle := Vector2.ZERO
		for p in outline:
			middle += p / outline.size()
		for i in outline.size():
			var a := outline[i]
			var b := outline[(i + 1) % outline.size()]
			for v: Array in [[middle, 0.15], [a, 0.15], [b, 0.15], [a, 0.15], [a, 0.06], [b, 0.06], [a, 0.15], [b, 0.06], [b, 0.15]]:
				st.add_vertex(Vector3((v[0] as Vector2).x, v[1], (v[0] as Vector2).y))
	var slash: Array[Vector2] = []
	for p: Vector2 in [Vector2(-0.07, -0.52), Vector2(0.07, -0.52), Vector2(0.07, 0.52), Vector2(-0.07, 0.52)]:
		slash.append(p.rotated(0.72))
	raise.call(slash)
	for at: Vector2 in [Vector2(-0.33, -0.22), Vector2(0.33, 0.22)]:
		var dot: Array[Vector2] = []
		for i in 9:
			dot.append(at + Vector2.from_angle(TAU * i / 9.0) * 0.16)
		raise.call(dot)
	st.generate_normals()
	_seal_mesh = st.commit()
	return _seal_mesh


# ---------------------------------------------------------------- the things that go on for a while


## While she fights: her steps shake the ground, the axe she drags scores it, and notes and petals keep coming off her.
static func _boss_changed(ctx: Dictionary) -> void:
	var world: World = ctx.world
	if world == null or world.fx_root() == null:
		return
	var fight := int(ctx.get("fight", 0))
	var aura := world.fx_root().get_node_or_null("PawnAura%d" % fight)
	if ctx.stage != "fight" or ctx.def_id != "pawnbroker":
		if aura:
			aura.queue_free()
		return
	if aura == null or aura.is_queued_for_deletion():
		var made := Aura.new()
		made.name = "PawnAura%d" % fight
		made.fight = fight
		made.world = world
		world.fx_root().add_child(made)


class Aura extends Node3D:
	## Metres from one footfall to the next and how far to the side the foot comes down, for one of ordinary size.
	const STRIDE := 2.42
	const WIDE := 1.04
	## Where the head of the axe she drags touches the ground: to her right and behind her.
	const AXE := Vector2(2.9, 1.7)

	var world: World
	## Which boss fight it goes with.
	var fight := 0
	var _last := Vector3.INF
	var _gone := 0.0
	var _dragged := 0.0
	var _scrape := 0.0
	var _side := 1.0
	var _bearing := 1
	var _shed := 1.0

	func _process(delta: float) -> void:
		if world.paused:
			return
		var c := world.drawn_enemy(int(world.boss_state(fight).get("slot", -1)))
		if c.is_empty():
			return
		var size: float = c.size
		var at: Vector3 = c.position
		var yaw: float = c.yaw
		var step := 0.0 if _last == Vector3.INF else Vector2(at.x - _last.x, at.z - _last.z).length()
		_last = at
		if step > 3.0:
			step = 0.0  # a leap
		_gone += step
		if _gone >= STRIDE * size:
			_gone = 0.0
			_side = -_side
			_footfall(Me._floor(world, at + (Me._way(yaw) * 0.8 + Me._way(yaw - PI / 2.0) * WIDE * _side) * size))
		var bearing := 1
		for below: float in (Content.enemies[c.def_id] as EnemyDef).bearings:
			if float(c.health) < below:
				bearing += 1
		if bearing > _bearing:
			_out_of_patience(at, size)
		_bearing = bearing
		if bearing == 1 and step > 0.0:
			_drag(Me._floor(world, at + (Me._way(yaw - PI / 2.0) * AXE.x - Me._way(yaw) * AXE.y) * size), yaw, step, delta)
		_shed -= delta
		if _shed <= 0.0:
			_shed = randf_range(0.5, 1.1) / bearing
			var a := randf() * TAU
			var hem := at + (Vector3(sin(a), 0.0, cos(a)) * 1.9 + Vector3(0.0, randf_range(1.8, 3.4), 0.0)) * size
			Me._play(world, "pawn_notes", {"position": hem, "count": 1.0, "radius": 0.1, "force": 0.12})
			var flowers := at + (Me._way(yaw) * 1.4 - Me._way(yaw - PI / 2.0) * 1.6 + Vector3(0.0, 5.0, 0.0)) * size
			Me._play(world, "pawn_petals", {"position": flowers, "count": 1.5, "radius": 0.6, "force": 0.4})

	func _footfall(at: Vector3) -> void:
		Sfx.play_at("pawn_step", at)
		Me._dust(world.fx_root(), world, at, 0.9, 5.0, 0.35)
		GroundMarks.press(at, 1.1)
		Me._shake(world, at, 0.3, 20.0)

	## The edge of the axe over the ground: a furrow, sparks where it meets a stone.
	func _drag(at: Vector3, yaw: float, step: float, delta: float) -> void:
		_dragged += step
		_scrape -= delta
		if _scrape <= 0.0:
			_scrape = 1.15
			Sfx.play_at("pawn_drag", at)
		if _dragged < 0.55:
			return
		_dragged = 0.0
		world.leave_mark("pawn_drag", at, Vector2(0.34, 0.85), yaw)
		var motes := FxMotes.of(world.fx_root())
		var back := -Me._way(yaw)
		motes.puff(at + Vector3(0.0, 0.2, 0.0), back * 0.6 + Vector3(0.0, 0.5, 0.0), Me.PALE_DUST, 1.1, 0.4, 1.3, 2.0, 0.3)
		for i in FxMotes.some(2.0, at):
			motes.spark(at + Vector3(0.0, 0.1, 0.0), back * randf_range(1.0, 3.5) + Vector3(randf_range(-1.0, 1.0), randf_range(0.8, 3.0),
				randf_range(-1.0, 1.0)), Me.EMBER, randf_range(0.2, 0.45), 0.03, 0.04)

	func _out_of_patience(at: Vector3, size: float) -> void:
		Me._play(world, "pawn_notes", {"position": at + Vector3(0.0, 3.0, 0.0) * size, "count": 54.0, "radius": 2.4, "force": 1.2})
		Me._play(world, "pawn_petals", {"position": at + Vector3(0.0, 5.0, 0.0) * size, "count": 30.0, "radius": 1.2, "force": 1.0})
		Me._shake(world, at, 0.7, 40.0)


## Her arrival, over the windup of the attack it comes with: notes rain out of the sky, her shadow grows on the ground,
## the wind of her fall flattens the grass.
class Descent extends Node3D:
	static var _disc: ArrayMesh

	var world: World
	var data: Dictionary
	var _shadow := MeshInstance3D.new()
	var _look: StandardMaterial3D
	var _time := 0.0
	var _owed := 0.0
	var _gust := 0.0
	var _size := 1.0

	## A disc a metre across its half, dark in the middle and nothing at the rim.
	static func shade() -> ArrayMesh:
		if _disc:
			return _disc
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 32:
			for ring: Array in [[0.0, 0.45, 1.0, 0.85], [0.45, 1.0, 0.85, 0.0]]:
				var a := Vector3(cos(TAU * i / 32.0), 0.0, sin(TAU * i / 32.0))
				var b := Vector3(cos(TAU * (i + 1) / 32.0), 0.0, sin(TAU * (i + 1) / 32.0))
				for v: Array in [[a * ring[0], ring[2]], [a * ring[1], ring[3]], [b * ring[1], ring[3]], [a * ring[0], ring[2]],
						[b * ring[1], ring[3]], [b * ring[0], ring[2]]]:
					st.set_color(Color(0.0, 0.0, 0.0, v[1]))
					st.add_vertex(v[0])
		var look := StandardMaterial3D.new()
		look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		look.vertex_color_use_as_albedo = true
		look.cull_mode = BaseMaterial3D.CULL_DISABLED
		st.set_material(look)
		_disc = st.commit()
		return _disc

	func setup(p_world: World, p_data: Dictionary) -> void:
		world = p_world
		data = p_data
		_size = Me._caster(world, data)[2]
		_shadow.mesh = shade()
		_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_look = (_shadow.mesh.surface_get_material(0) as StandardMaterial3D).duplicate()
		_shadow.material_override = _look
		_shadow.position = (data.points[0] as Vector3) + Vector3(0.0, 0.12, 0.0)
		add_child(_shadow)

	func _process(delta: float) -> void:
		if world.paused:
			return
		_time += delta
		var windup := maxf(float(data.windup), 0.01)
		var k := clampf(_time / windup, 0.0, 1.0)
		var at: Vector3 = data.points[0]
		_shadow.visible = _time < windup
		_shadow.scale = Vector3.ONE * lerpf(1.0, 5.0, k * k) * _size
		_look.albedo_color = Color(1.0, 1.0, 1.0, 0.15 + 0.6 * k * k)
		if _time >= windup:
			return
		_owed += delta * (7.0 + 22.0 * k)
		var notes := Notes.of(world.fx_root())
		while _owed >= 1.0:
			_owed -= 1.0
			for i in FxMotes.some(1.0, at):
				var a := randf() * TAU
				var from := at + Vector3(sin(a), 0.0, cos(a)) * 11.0 * _size * sqrt(randf()) + Vector3(0.0, randf_range(13.0, 22.0), 0.0)
				notes.fling(from, Vector3(randf_range(-1.0, 1.0), randf_range(-9.0, -5.0), randf_range(-1.0, 1.0)), randf_range(6.0, 9.0),
					Me._floor(world, from).y, 4.2)
		var left := windup - _time
		if left < 0.62:
			# she is in sight now, and quick
			_gust += delta * 60.0
			var motes := FxMotes.of(world.fx_root())
			while _gust >= 1.0:
				_gust -= 1.0
				var a := randf() * TAU
				var out := Vector3(sin(a), 0.0, cos(a))
				motes.puff(Me._floor(world, at + out * randf_range(2.0, 6.0) * _size) + Vector3(0.0, 0.3, 0.0), out * randf_range(5.0, 11.0), Me.PALE_DUST,
					0.8, 0.5, 2.2, 2.4, 0.2)
				var high := at + out * randf_range(0.5, 2.8) * _size + Vector3(0.0, 60.0 * left / 0.62 + randf_range(8.0, 16.0), 0.0)
				motes.tracer(high, high - Vector3(0.0, 9.0, 0.0), Color(0.72, 0.77, 0.88, 0.5), 0.05, 90.0, 6.0)
			Me._shake(world, at, 0.15 + 0.35 * (1.0 - left / 0.62), 50.0)


## The build-up of her leap: the notes on her coat stand up, the edge of the axe scrapes, and the ground gives way as
## she throws herself off it.
class Leap extends Node3D:
	## Seconds before the blow at which her feet leave the ground (pawnbroker_anim.py).
	const OFF := 0.2

	var world: World
	var data: Dictionary
	var _time := 0.0
	var _owed := 0.0
	var _off := false

	func setup(p_world: World, p_data: Dictionary) -> void:
		world = p_world
		data = p_data
		Sfx.play_at("pawn_notes", (Me._caster(world, data)[0] as Vector3) + Vector3(0.0, 3.0, 0.0))

	func _process(delta: float) -> void:
		if world.paused:
			return
		_time += delta
		var left := float(data.windup) - _time
		if _off or left < -0.1:
			return
		var caster: Array = Me._caster(world, data)
		var at: Vector3 = caster[0]
		var size: float = caster[2]
		if left <= OFF:
			_off = true
			Me._dust(world.fx_root(), world, at, 3.0 * size, 24.0, 0.9)
			Me._play(world, "pawn_notes", {"position": at + Vector3(0.0, 2.0, 0.0) * size, "count": 14.0, "radius": 1.6, "force": 0.7})
			Me._play(world, "pawn_petals", {"position": at + Vector3(0.0, 5.0, 0.0) * size, "count": 10.0, "radius": 1.0, "force": 0.8})
			(world as World).leave_mark("crater", Me._floor(world, at), Vector2.ONE * 3.4 * size, randf() * TAU)
			Me._shake(world, at, 0.5, 24.0)
			return
		_owed += delta * (4.0 + 14.0 * _time / float(data.windup))
		while _owed >= 1.0:
			_owed -= 1.0
			var a := randf() * TAU
			var out := Vector3(sin(a), 0.0, cos(a))
			FxMotes.of(world.fx_root()).puff(Me._floor(world, at + out * 1.8 * size) + Vector3(0.0, 0.3, 0.0), out * 1.4 + Vector3(0.0, 0.6, 0.0),
				Me.PALE_DUST, 1.0, 0.5, 1.8, 2.0, 0.4)


## The axes she plots in, in chalk on the ground: x along the way to her target with a mark at every pi, y across it at
## her feet, and beside each line what it is. They stay for both lines of a graph and then fade.
class Axes extends Node3D:
	const LIFT := 0.13
	const WIDE := 0.16
	## How far from her the formulas are best read, metres.
	const READ := 13.0
	## Seconds they stay after the last line has struck, the fading included.
	const AFTER := 1.1
	const FADE := 0.7

	var world: World
	var _left := 1.0
	var _look := StandardMaterial3D.new()
	var _labels: Array[Label3D] = []

	## The axes of this caster's graph: those that are there already, or new ones.
	static func of(p_world: World, data: Dictionary) -> Axes:
		var root := p_world.fx_root()
		var called := "PawnAxes%d" % int(data.enemy)
		var found := root.get_node_or_null(called) as Axes
		if found and not found.is_queued_for_deletion():
			if str(data.values.fn) == "cos":
				return found
			found.name = "PawnAxesOld"
		var out := Axes.new()
		out.name = called
		out.world = p_world
		root.add_child(out)
		out._draw_axes(data)
		return out

	## `x` metres to the right of the axis and `ahead` metres along it, on the ground.
	static func spot(p_world: World, data: Dictionary, x: float, ahead: float) -> Vector3:
		var yaw := float(data.yaw)
		var from: Vector3 = data.points[0]
		var at := from + Me._way(yaw - PI / 2.0) * x + Me._way(yaw) * ahead
		at.y = p_world.level.ground_along(from, at.x, at.z)
		return at

	func _draw_axes(data: Dictionary) -> void:
		_look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_look.cull_mode = BaseMaterial3D.CULL_DISABLED
		_look.albedo_color = Color(Me.CHALK, 0.0)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var far := float(data.length) + 2.0
		var high := float(data.values.amplitude)
		var k := maxf(float(data.values.get("k", 0.4)), 0.01)
		_stroke(st, data, Vector2(0.0, 0.0), Vector2(0.0, far))
		_stroke(st, data, Vector2(-0.8, far - 1.3), Vector2(0.0, far))
		_stroke(st, data, Vector2(0.8, far - 1.3), Vector2(0.0, far))
		_stroke(st, data, Vector2(-high - 1.6, 0.0), Vector2(high + 1.6, 0.0))
		for side: float in [-1.0, 1.0]:
			_stroke(st, data, Vector2(side * high, -0.45), Vector2(side * high, 0.45))
			_label(spot(world, data, side * high, 1.3) + Vector3(0.0, 0.6, 0.0), "1" if side < 0.0 else "\u22121", 0.011)
		var n := 1
		while n * PI / k < far - 1.5:
			var ahead := n * PI / k
			_stroke(st, data, Vector2(-0.6, ahead), Vector2(0.6, ahead))
			_label(spot(world, data, 1.3, ahead) + Vector3(0.0, 0.6, 0.0), "\u03c0" if n == 1 else "%d\u03c0" % n, 0.011)
			n += 1
		var drawn := MeshInstance3D.new()
		drawn.mesh = st.commit()
		drawn.material_override = _look
		drawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(drawn)

	## A line of chalk over the ground, from and to in metres to the right and ahead.
	func _stroke(st: SurfaceTool, data: Dictionary, from: Vector2, to: Vector2) -> void:
		var side := (to - from).orthogonal().normalized() * WIDE * 0.5
		var steps := maxi(ceili(from.distance_to(to) / 1.2), 1)
		var up := Vector3(0.0, LIFT, 0.0)
		for i in steps:
			var a := from.lerp(to, float(i) / steps)
			var b := from.lerp(to, float(i + 1) / steps)
			for v: Vector2 in [a - side, a + side, b + side, a - side, b + side, b - side]:
				st.add_vertex(spot(world, data, v.x, v.y) + up)

	func _label(at: Vector3, text: String, size: float) -> void:
		var label := Label3D.new()
		label.text = text
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.pixel_size = size
		label.font = HudStyle.display()
		label.font_size = 72
		label.outline_size = 10
		label.modulate = Color(Me.CHALK, 0.0)
		label.outline_modulate = Color(Ink.INK, 0.0)
		label.position = at
		add_child(label)
		_labels.append(label)

	## Another line in these axes: its formula over a crest of it.
	func write(data: Dictionary) -> void:
		_left = float(data.windup) + AFTER
		var k := maxf(float(data.values.get("k", 0.4)), 0.01)
		var cosine: bool = str(data.values.fn) == "cos"
		# On opposite sides of the axis, so that one does not hide the other: of the sine's crests to her left and the
		# cosine's to her right the one nearest to READ metres.
		var first := PI if cosine else PI * 0.5
		var ahead := (first + TAU * maxf(roundf((READ * k - first) / TAU), 0.0)) / k
		var x := Graph.across(data, ahead)
		var by := spot(world, data, x + signf(x) * 1.6, ahead)
		# No lower than she stands: beyond the brow of a hill nobody could read it.
		by.y = maxf(by.y, (data.points[0] as Vector3).y) + 1.7
		_label(by, "y = cos x" if cosine else "y = sin x", 0.02)
		var at: Vector3 = Me._caster(world, data)[0]
		for i in FxMotes.some(12.0, at):
			var from := spot(world, data, randf_range(-1.0, 1.0), Graph.start_of(data) + randf_range(-0.6, 1.2))
			FxMotes.of(world.fx_root()).puff(from + Vector3(0.0, 0.2, 0.0), Vector3(randf_range(-2.0, 2.0), randf_range(0.6, 2.4),
				randf_range(-2.0, 2.0)), Color(Me.CHALK, 0.4), randf_range(0.6, 1.1), 0.3, 1.5, 2.5, 0.3)

	func _process(delta: float) -> void:
		if world.paused:
			return
		_left -= delta
		if _left <= 0.0:
			queue_free()
			return
		var alpha := move_toward(_look.albedo_color.a, 0.75 * clampf(_left / FADE, 0.0, 1.0), delta * 9.0)
		_look.albedo_color.a = alpha
		for label in _labels:
			label.modulate.a = alpha * 1.25
			label.outline_modulate.a = alpha


## A line of the graph as it strikes: ink bursts out of the ground along it, from her to its end quicker than one can turn
## round, throws earth up and leaves the line written there.
class InkWave extends Node3D:
	## How fast it runs, metres a second along the axis.
	const SPEED := 210.0
	const HIGH := 2.3
	const ENDS := 1.3
	const SHADER := """shader_type spatial;
// A torn wall of ink standing on the line. UV.x: metres along it, UV.y: 0 at the ground, 1 at the top. It rises where the
// front has come to and sinks back; at its foot the ground still glows for a moment.
render_mode unshaded, cull_disabled, shadows_disabled;
uniform vec4 ink : source_color;
uniform vec4 ember : source_color;
uniform float time = 0.0;
uniform float speed = 210.0;
float hash(float n) {
	return fract(sin(n * 91.7) * 4371.3);
}
float rough(float x) {
	float i = floor(x);
	float f = fract(x);
	return mix(hash(i), hash(i + 1.0), f * f * (3.0 - 2.0 * f));
}
void fragment() {
	float age = time - UV.x / speed;
	float up = smoothstep(0.0, 0.07, age) * (1.0 - smoothstep(0.12, 0.62, age));
	float top = up * (0.35 + 0.65 * rough(UV.x * 1.1 + time * 2.0)) - 0.16 * rough(UV.x * 5.0 - time * 6.0);
	if (age < 0.0 || UV.y > top) {
		discard;
	}
	float glow = (1.0 - smoothstep(0.0, 0.3, UV.y / max(top, 0.01))) * (1.0 - smoothstep(0.05, 0.4, age));
	ALBEDO = mix(ink.rgb, ember.rgb, glow);
	ALPHA = 0.92 * smoothstep(0.0, 0.16, top - UV.y);
}
"""
	static var _shader: Shader

	var world: World
	var _data: Dictionary
	var _points: Array[Vector3] = []
	var _wall := MeshInstance3D.new()
	var _time := 0.0
	var _next := 0
	var _marked := 0.0

	## Stands on these points of the ground.
	static func wall(points: Array) -> ArrayMesh:
		if _shader == null:
			_shader = Shader.new()
			_shader.code = SHADER
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var gone := 0.0
		for i in points.size() - 1:
			var a: Vector3 = points[i]
			var b: Vector3 = points[i + 1]
			var on := gone + a.distance_to(b)
			for v: Array in [[a, gone, 0.0], [a, gone, 1.0], [b, on, 1.0], [a, gone, 0.0], [b, on, 1.0], [b, on, 0.0]]:
				st.set_uv(Vector2(v[1], v[2]))
				st.add_vertex((v[0] as Vector3) + Vector3(0.0, (float(v[2]) * 1.12 - 0.12) * HIGH, 0.0))
			gone = on
		var look := ShaderMaterial.new()
		look.shader = _shader
		look.set_shader_parameter("ink", Color(0.055, 0.045, 0.07))
		look.set_shader_parameter("ember", Me.EMBER.darkened(0.25))
		look.set_shader_parameter("speed", SPEED)
		st.set_material(look)
		return st.commit()

	func setup(p_world: World, data: Dictionary) -> void:
		world = p_world
		_data = data
		for v in Graph.line(data, 0.9):
			_points.append(Axes.spot(world, data, v.x, v.y))
		_wall.mesh = wall(_points)
		_wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_wall)
		var ear := world.local_player.position if world.local_player else _points[0]
		var near := _points[0]
		for p in _points:
			if p.distance_squared_to(ear) < near.distance_squared_to(ear):
				near = p
		Sfx.play_at("pawn_graph", near)
		Me._shake(world, near, 0.75, 16.0)

	func _process(delta: float) -> void:
		if world.paused:
			return
		_time += delta
		(_wall.mesh.surface_get_material(0) as ShaderMaterial).set_shader_parameter("time", _time)
		while _next < _points.size() - 1 and _marked <= _time * SPEED:
			var a := _points[_next]
			var b := _points[_next + 1]
			_marked += a.distance_to(b)
			_burst(a, b - a, _next)
			_next += 1
		if _time >= ENDS:
			queue_free()

	func _burst(at: Vector3, way: Vector3, i: int) -> void:
		var motes := FxMotes.of(world.fx_root())
		var side := Vector3(way.z, 0.0, -way.x).normalized()
		if i % 2 == 0:
			world.leave_mark("pawn_line", at + way, Vector2(0.55, way.length() * 2.3), atan2(-way.x, -way.z))
			motes.puff(at + Vector3(0.0, 0.4, 0.0), side * randf_range(-3.0, 3.0) + Vector3(0.0, randf_range(0.8, 2.6), 0.0), Me.DUST,
				randf_range(1.0, 1.9), 0.7, randf_range(2.0, 3.2), 2.2, 0.4)
		for n in FxMotes.some(2.2, at):
			var out := side * randf_range(-4.5, 4.5) + Vector3(0.0, randf_range(3.5, 9.5), 0.0)
			motes.bit(at + way * randf() + Vector3(0.0, 0.15, 0.0), out, Color(Me.STONE if n % 2 else Me.EARTH, 0.0), Me._chunk(randf_range(0.07, 0.2)),
				randf_range(1.0, 1.9), at.y, 18.0, 9.0)
		if i % 3 == 0:
			motes.spark(at + Vector3(0.0, 0.3, 0.0), side * randf_range(-3.0, 3.0) + Vector3(0.0, randf_range(3.0, 8.0), 0.0), Me.EMBER,
				randf_range(0.25, 0.6), 0.04, 0.05)
		if i % 9 == 4:
			Me._play(world, "pawn_notes", {"position": at + Vector3(0.0, 0.6, 0.0), "count": 1.0, "radius": 0.4, "force": 0.8})


## Things to do later, in the world's own time.
class Later extends Node3D:
	var _left: Array = []  # [seconds, Callable]

	func after(seconds: float, what: Callable) -> void:
		_left.append([seconds, what])

	func _process(delta: float) -> void:
		for entry: Array in _left.duplicate():
			entry[0] -= delta
			if entry[0] <= 0.0:
				_left.erase(entry)
				(entry[1] as Callable).call()
		if _left.is_empty():
			queue_free()


## The audit, for as long as it lasts: her notes fly to everybody she asks and close round them, a seal is stamped under
## each, and the axe beats the seconds.
class Reckoning extends Node3D:
	var world: World
	var data: Dictionary
	var _time := 0.0
	var _stamped := false
	var _beat := 0
	var _peers: Array = []
	var _her := ""

	func setup(p_world: World, p_data: Dictionary) -> void:
		world = p_world
		data = p_data
		_peers = data.values.get("peers", [])
		_her = "her%d" % int(data.id)
		var caster: Array = Me._caster(world, data)
		var at: Vector3 = caster[0]
		var size: float = caster[2]
		var notes := Notes.of(world.fx_root())
		var windup := float(data.windup)
		var each := clampi(130 / maxi(_peers.size(), 1), NOTES_LEAST, NOTES_EACH)
		var from := func() -> Vector3:
			var a := randf() * TAU
			return at + (Vector3(sin(a), 0.0, cos(a)) * randf_range(2.2, 3.6) + Vector3(0.0, randf_range(1.4, 3.8), 0.0)) * size
		for peer: int in _peers:
			if not world.players.has(peer):
				continue
			for i in each:
				# The coat stands up at 0.6 s; the last note is there as she closes her hand.
				var wait := windup * randf_range(0.32, 0.62)
				notes.call_to(peer, _middle_of(peer), from.call(), wait, windup - wait, randf_range(0.75, 1.25), randf_range(-0.8, 1.1))
		for i in 26:
			var wait := windup * randf_range(0.3, 0.6)
			notes.call_to(_her, _hers, from.call(), wait, windup * 0.4, randf_range(3.9, 5.2) * size, randf_range(-3.6, 0.8) * size)
		Sfx.play_at("pawn_notes", at + Vector3(0.0, 3.0, 0.0), 3.0)

	## Where a player's middle is now; it stays where they were last once they are gone.
	func _middle_of(peer: int) -> Callable:
		var w := world
		var last := [((w.players[peer] as Player).position) + Vector3.UP]
		return func() -> Vector3:
			if is_instance_valid(w) and w.players.has(peer):
				last[0] = (w.players[peer] as Player).position + Vector3.UP
			return last[0]

	func _hers() -> Vector3:
		var caster: Array = Me._caster(world, data)
		return (caster[0] as Vector3) + Vector3(0.0, 4.4, 0.0) * float(caster[2])

	func _process(delta: float) -> void:
		if world.paused:
			return
		_time += delta
		var past := _time - float(data.windup)
		if past < 0.0:
			return
		if not _stamped:
			_stamp()
		if past >= _beat + 1:
			_beat += 1
			_tap()

	func _stamp() -> void:
		_stamped = true
		for peer: int in _peers:
			if not world.players.has(peer):
				continue
			var at := Me._floor(world, (world.players[peer] as Player).position)
			Seal.stamp(world.fx_root(), peer, at)
			Sfx.play_at("pawn_stamp", at)
			Me._shake(world, at, 0.55, 6.0)
			for i in FxMotes.some(10.0, at):
				var a := randf() * TAU
				var out := Vector3(sin(a), 0.0, cos(a))
				FxMotes.of(world.fx_root()).puff(at + out * 1.1 + Vector3(0.0, 0.2, 0.0), out * randf_range(2.0, 4.0), Me.PALE_DUST, 0.9, 0.4, 1.5, 3.0, 0.2)

	## The axe comes down before her with every second.
	func _tap() -> void:
		var caster: Array = Me._caster(world, data)
		var at := Me._floor(world, (caster[0] as Vector3) + (Me._way(caster[1]) * 1.35 + Me._way(float(caster[1]) - PI / 2.0) * 1.9) * float(caster[2]))
		Sfx.play_at("pawn_tap", at)
		Me._dust(world.fx_root(), world, at, 0.8, 5.0, 0.4)
		for i in FxMotes.some(5.0, at):
			FxMotes.of(world.fx_root()).spark(at + Vector3(0.0, 0.1, 0.0), Vector3(randf_range(-3.0, 3.0), randf_range(1.5, 4.0),
				randf_range(-3.0, 3.0)), Me.EMBER, randf_range(0.2, 0.5), 0.035, 0.04)
		Me._shake(world, at, 0.16, 26.0)

	## The audit is over, or she is dead: whatever still holds somebody lets go.
	func _exit_tree() -> void:
		var root := world.fx_root() if is_instance_valid(world) else null
		if root == null or not root.is_inside_tree():
			return
		var notes := Notes.of(root)
		notes.let_go(_her)
		for peer: int in _peers:
			notes.let_go(peer)
			var seal := Seal.under(root, peer)
			if seal:
				seal.crack()


## Every note in the air or on the ground: one MultiMesh.
class Notes extends MultiMeshInstance3D:
	const NAME := "PawnNotes"
	const ROOM := 420
	## Seconds a note takes to shrink away.
	const FADE := 0.6
	## Nearer to the camera than the second they shrink, down to nothing at the first, metres: a note before the lens would hide
	## the whole fight.
	const LENS := Vector2(1.0, 4.5)
	## How fast notes go round whoever they hold, radians a second.
	const ROUND := 2.3

	enum { LOOSE, CALLED, RISING }

	class Note:
		var kind := LOOSE
		var at := Vector3.ZERO
		var speed := Vector3.ZERO
		var basis := Basis.IDENTITY
		var axis := Vector3.RIGHT
		var spin := 0.0
		var size := 1.0
		var age := 0.0
		var life := 6.0
		var floor_y := -1.0e6
		var sinks := 1.3  # how fast it falls once the air has it, m/s
		var phase := 0.0
		# held: by whom, where they are, from where it flies there and when, and its place round them
		var who: Variant = null
		var middle := Callable()
		var from := Vector3.ZERO
		var wait := 0.0
		var flight := 1.0
		var radius := 1.0
		var high := 0.0
		var way := 1.0
		var closing := false

	var _all: Array[Note] = []

	static func of(parent: Node3D) -> Notes:
		var found := parent.get_node_or_null(NAME) as Notes
		if found and not found.is_queued_for_deletion():
			return found
		var out := Notes.new()
		out.name = NAME
		parent.add_child(out)
		return out

	func _init() -> void:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = Me._note()
		mm.instance_count = ROOM
		mm.visible_instance_count = 0
		multimesh = mm
		custom_aabb = FxMotes.ANYWHERE
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	func _new_note(at: Vector3) -> Note:
		if _all.size() >= ROOM:
			# The oldest that lies about gives way.
			for i in _all.size():
				if _all[i].kind == LOOSE:
					_all.remove_at(i)
					break
			if _all.size() >= ROOM:
				_all.remove_at(0)
		var n := Note.new()
		n.at = at
		n.phase = randf() * TAU
		n.axis = Vector3(randf_range(-1.0, 1.0), randf_range(-0.3, 0.3), randf_range(-1.0, 1.0)).normalized()
		n.basis = Basis(n.axis, randf() * TAU)
		n.spin = randf_range(2.0, 6.0) * (1.0 if randf() < 0.5 else -1.0)
		n.size = randf_range(0.75, 1.2)
		_all.append(n)
		return n

	## Thrown from `at` at `speed`; it sinks at `sinks` m/s once the air has it and lies where it comes to `floor_y`.
	func fling(at: Vector3, speed: Vector3, life: float, floor_y: float, sinks := 1.3) -> void:
		var n := _new_note(at)
		n.speed = speed
		n.life = life
		n.floor_y = floor_y
		n.sinks = sinks * randf_range(0.8, 1.25)

	## Goes up round `middle` and away.
	func rise(at: Vector3, middle: Vector3, life: float) -> void:
		var n := _new_note(at)
		n.kind = RISING
		n.from = middle
		n.life = life
		n.radius = Vector2(at.x - middle.x, at.z - middle.z).length()
		n.phase = atan2(at.x - middle.x, at.z - middle.z)
		n.speed = Vector3(0.0, randf_range(3.0, 6.0), 0.0)

	## Flies from `at` to `who` in `flight` seconds after `wait`, and goes round them `radius` away and `high` over their
	## `middle` (a func() -> Vector3) until it is let go.
	func call_to(who: Variant, middle: Callable, at: Vector3, wait: float, flight: float, radius: float, high: float) -> void:
		var n := _new_note(at)
		n.kind = CALLED
		n.who = who
		n.middle = middle
		n.from = at
		n.wait = wait
		n.flight = maxf(flight, 0.05)
		n.radius = radius
		n.high = high
		n.way = 1.0 if randf() < 0.5 else -1.0

	## Those that hold `who` fall off.
	func let_go(who: Variant) -> void:
		for n in _all:
			if n.kind == CALLED and typeof(n.who) == typeof(who) and n.who == who:
				var middle: Vector3 = n.middle.call() if n.middle.is_valid() else n.at
				var out := (n.at - middle) * Vector3(1.0, 0.0, 1.0)
				_loosen(n, out.normalized() * randf_range(1.5, 4.0) + Vector3(0.0, randf_range(1.0, 4.5), 0.0), middle.y - 1.0)

	## Those that hold `who` go into them.
	func close_in(who: Variant) -> void:
		for n in _all:
			if n.kind == CALLED and typeof(n.who) == typeof(who) and n.who == who:
				n.closing = true
				n.life = n.age + FADE

	func _loosen(n: Note, speed: Vector3, floor_y: float) -> void:
		n.kind = LOOSE
		n.who = null
		n.middle = Callable()
		n.speed = speed
		n.floor_y = floor_y
		n.age = 0.0
		n.life = randf_range(3.0, 6.0)

	func _process(delta: float) -> void:
		if _all.is_empty():
			visible = false
			return
		visible = true
		var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
		var eye := camera.global_position if camera else Vector3.INF
		var i := 0
		while i < _all.size():
			var n := _all[i]
			n.age += delta
			if (n.kind != CALLED or n.closing) and n.age >= n.life:
				_all.remove_at(i)
				continue
			match n.kind:
				LOOSE:
					_drift(n, delta)
				CALLED:
					_hold(n, delta)
				RISING:
					n.phase += delta * 2.4
					n.radius += delta * 0.5
					n.speed.y += delta * 2.2
					n.at = Vector3(n.from.x + sin(n.phase) * n.radius, n.at.y + n.speed.y * delta, n.from.z + cos(n.phase) * n.radius)
					n.basis = Basis(n.axis, n.spin * delta) * n.basis
			var size := n.size
			if n.kind != CALLED or n.closing:
				size *= clampf((n.life - n.age) / FADE, 0.0, 1.0)
			if camera:
				size *= smoothstep(LENS.x, LENS.y, n.at.distance_to(eye))
			multimesh.set_instance_transform(i, Transform3D(n.basis.orthonormalized().scaled(Vector3.ONE * maxf(size, 0.001)), n.at))
			i += 1
		multimesh.visible_instance_count = _all.size()

	func _drift(n: Note, delta: float) -> void:
		if n.at.y <= n.floor_y + 0.05:
			# it lies, more or less flat
			n.at.y = n.floor_y + 0.05
			var flat := Basis(Vector3.RIGHT, -PI / 2.0).rotated(Vector3.UP, n.phase)
			n.basis = n.basis.orthonormalized().slerp(flat, minf(delta * 8.0, 1.0))
			return
		var drag := minf(delta * 1.7, 1.0)
		n.speed.x -= n.speed.x * drag
		n.speed.z -= n.speed.z * drag
		n.speed.y += (-n.sinks - n.speed.y) * minf(delta * 1.9, 1.0)
		var sway := Vector3(sin(n.age * 2.6 + n.phase), 0.0, cos(n.age * 2.1 + n.phase * 2.0)) * 1.1
		n.at += (n.speed + sway) * delta
		n.basis = Basis(n.axis, n.spin * delta * clampf(n.speed.length() * 0.3, 0.35, 1.4)) * n.basis

	func _hold(n: Note, delta: float) -> void:
		var middle: Vector3 = n.middle.call() if n.middle.is_valid() else n.at
		if n.closing:
			n.radius = maxf(n.radius - delta * 2.0, 0.05)
		var a := n.phase + n.age * ROUND * n.way * (1.0 if n.radius < 2.0 else 0.35)
		var out := Vector3(sin(a), 0.0, cos(a))
		var place := middle + out * n.radius + Vector3(0.0, n.high + 0.12 * sin(n.age * 2.0 + n.phase), 0.0)
		var k := clampf((n.age - n.wait) / n.flight, 0.0, 1.0)
		if n.age < n.wait:
			# still on her coat, standing up
			n.at = n.from + Vector3(0.0, 0.7 * n.age / maxf(n.wait, 0.01), 0.0)
			n.basis = Basis(n.axis, delta * n.spin * 0.6) * n.basis
			return
		if k < 1.0:
			var smooth := k * k * (3.0 - 2.0 * k)
			var from := n.from + Vector3(0.0, 0.7, 0.0)
			n.at = from.lerp(place, smooth) + Vector3(0.0, sin(smooth * PI) * minf(from.distance_to(place) * 0.16, 7.0), 0.0)
			n.basis = Basis(n.axis, n.spin * delta) * n.basis
			return
		n.at = place
		var facing := Basis.looking_at(-out, Vector3.UP).rotated(out, 0.35 * sin(n.phase * 3.0))
		n.basis = n.basis.orthonormalized().slerp(facing, minf(delta * 9.0, 1.0))


## The seal under one debtor.
class Seal extends MeshInstance3D:
	const DROP := 0.13
	const WIDE := 1.35

	var _look: StandardMaterial3D
	var _time := 0.0
	var _going := 0.0  # > 0: seconds since it began to melt

	static func _name_for(peer: int) -> String:
		return "PawnSeal_%d" % peer

	static func under(parent: Node3D, peer: int) -> Seal:
		var found := parent.get_node_or_null(_name_for(peer)) as Seal
		return found if found and not found.is_queued_for_deletion() else null

	static func stamp(parent: Node3D, peer: int, at: Vector3) -> void:
		var old := under(parent, peer)
		if old:
			parent.remove_child(old)
			old.queue_free()
		var seal := Seal.new()
		seal.name = _name_for(peer)
		seal.position = at
		seal.rotation.y = randf() * TAU
		parent.add_child(seal)

	func _init() -> void:
		mesh = Me._wax()
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_look = Me._paint(0.35)
		_look.emission_enabled = true
		_look.emission = Color(0.5, 0.07, 0.04)
		material_override = _look
		scale = Vector3.ONE * WIDE * 1.7

	func _process(delta: float) -> void:
		_time += delta
		var k := clampf(_time / DROP, 0.0, 1.0)
		var wide := WIDE * lerpf(1.7, 1.0, k)
		var tall := lerpf(6.0, 1.0, k)
		# Warm for a moment only: bright red on the ground means a blow is coming.
		var hot := 0.4 * exp(-maxf(_time - DROP, 0.0) * 3.5)
		if _going > 0.0:
			_going += delta
			var gone := clampf(_going / 0.7, 0.0, 1.0)
			wide *= 1.0 - gone * gone
			tall *= 1.0 + gone
			hot = 0.4 * (1.0 - gone)
			if gone >= 1.0:
				queue_free()
				return
		scale = Vector3(maxf(wide, 0.01), tall, maxf(wide, 0.01))
		_look.emission_energy_multiplier = hot

	## It breaks to pieces.
	func crack() -> void:
		var parent := get_parent() as Node3D
		if parent == null or _going > 0.0:
			return
		for i in FxMotes.some(20.0, position):
			var a := randf() * TAU
			var out := Vector3(sin(a), 0.0, cos(a))
			FxMotes.of(parent).bit(position + out * WIDE * randf() + Vector3(0.0, 0.1, 0.0), out * randf_range(0.6, 2.6) + Vector3(0.0, randf_range(1.0, 3.6), 0.0),
				Color(Me.WAX * randf_range(0.4, 0.8), 0.0), Vector3(0.3, 0.1, 0.24) * randf_range(0.6, 1.3), randf_range(0.9, 1.6), position.y, 16.0, 9.0)
		queue_free()

	func melt() -> void:
		if _going <= 0.0:
			_going = 0.001


class Coin extends Node3D:
	## Radians a second it turns over.
	const TURNS := 13.0
	## Its thickness, of its radius.
	const THICK := 0.22
	static var _discs: Dictionary = {}
	var _disc := MeshInstance3D.new()

	func _init(radius: float) -> void:
		if not _discs.has(radius):
			var mesh := CylinderMesh.new()
			mesh.top_radius = radius * ProjectileView.DRAW_SCALE
			mesh.bottom_radius = mesh.top_radius
			mesh.height = mesh.top_radius * THICK
			mesh.radial_segments = 14
			mesh.rings = 1
			_discs[radius] = mesh
		_disc.mesh = _discs[radius]
		_disc.material_override = Palette.toon(Me.GOLD, false)
		_disc.material_overlay = Palette.outline(false) if Settings.values.outlines else null
		_disc.rotation.x = randf() * TAU
		add_child(_disc)

	func _process(delta: float) -> void:
		_disc.rotate_x(TURNS * delta)


## The windup of the sweep: sparks off the edge of the axe, which she has taken far back to her right, and dust at her
## heels as she turns into it.
class Drawn extends Node3D:
	var world: World
	var data: Dictionary
	var _time := 0.0
	var _owed := 0.0

	func _process(delta: float) -> void:
		if world.paused:
			return
		_time += delta
		if _time >= float(data.windup):
			return
		var caster: Array = Me._caster(world, data)
		var at: Vector3 = caster[0]
		var yaw: float = caster[1]
		var size: float = caster[2]
		var right := Me._way(yaw - PI / 2.0)
		var edge := at + (right * 3.0 - Me._way(yaw) * 0.6 + Vector3(0.0, 3.0, 0.0)) * size
		var motes := FxMotes.of(world.fx_root())
		_owed += delta * (8.0 + 40.0 * _time / float(data.windup))
		while _owed >= 1.0:
			_owed -= 1.0
			motes.spark(edge + Vector3(randf_range(-0.6, 0.6), randf_range(-0.6, 0.6), randf_range(-0.6, 0.6)),
				Vector3(randf_range(-1.0, 1.0), randf_range(-0.4, 1.6), randf_range(-1.0, 1.0)), Me.EMBER, randf_range(0.2, 0.5), 0.05, 0.06)
			if randf() < 0.3:
				var a := randf() * TAU
				motes.puff(Me._floor(world, at + Vector3(sin(a), 0.0, cos(a)) * 1.8 * size) + Vector3(0.0, 0.3, 0.0),
					Vector3(0.0, 0.7, 0.0), Me.PALE_DUST, 1.1, 0.5, 1.4, 2.0, 0.35)


## The axe going round: a band of torn air and dust drawn across the whole of its reach from her right to her left, and
## the ground it throws up.
class Swoosh extends Node3D:
	## Seconds the edge takes to cross, and to fade after that.
	const CROSS := 0.16
	const FADE := 0.34
	const STEPS := 24

	var world: World
	var _data: Dictionary
	var _from := Vector3.ZERO
	var _yaw := 0.0
	var _reach := 8.0
	var _half := 1.4
	var _time := 0.0
	var _done := 0
	var _mesh := ImmediateMesh.new()
	var _look := StandardMaterial3D.new()

	func setup(p_world: World, data: Dictionary) -> void:
		world = p_world
		_data = data
		_from = data.points[0]
		_yaw = float(data.yaw)
		_reach = float(data.reach)
		_half = deg_to_rad(float(data.angle))
		_look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_look.cull_mode = BaseMaterial3D.CULL_DISABLED
		_look.vertex_color_use_as_albedo = true
		var drawn := MeshInstance3D.new()
		drawn.mesh = _mesh
		drawn.material_override = _look
		drawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(drawn)
		Me._shake(world, _from, 0.7, _reach * 2.5)

	## A point `share` of the way across, `out` metres from her and `high` above the ground.
	func _at(share: float, out: float, high: float) -> Vector3:
		var p := _from + Me._way(_yaw - lerpf(_half, -_half, share)) * out
		p.y = world.level.ground_along(_from, p.x, p.z) + high
		return p

	func _process(delta: float) -> void:
		if world.paused:
			return
		_time += delta
		if _time >= CROSS + FADE:
			queue_free()
			return
		var front := clampf(_time / CROSS, 0.0, 1.0)
		var motes := FxMotes.of(world.fx_root())
		while _done < int(front * STEPS):
			_done += 1
			var share := float(_done) / STEPS
			var out := Me._way(_yaw - lerpf(_half, -_half, share))
			motes.puff(_at(share, _reach * randf_range(0.6, 0.95), 0.4), out * randf_range(2.0, 6.0) + Vector3(0.0, randf_range(0.6, 2.0), 0.0),
				Me.DUST, randf_range(1.2, 2.2), 0.7, randf_range(1.8, 3.0), 2.2, 0.4)
			if _done % 2 == 0:
				var p := _at(share, _reach * randf_range(0.45, 0.9), 0.1)
				motes.bit(p, out * randf_range(2.0, 7.0) + Vector3(0.0, randf_range(3.0, 8.0), 0.0), Color(Me.STONE, 0.0),
					Me._chunk(randf_range(0.08, 0.22)), randf_range(1.0, 1.8), p.y, 17.0, 9.0)
				motes.spark(_at(share, _reach * 0.92, 1.4), out * randf_range(2.0, 8.0), Me.EMBER, randf_range(0.2, 0.5), 0.05, 0.08)
		_mesh.clear_surfaces()
		if _done == 0:
			return
		var alpha := clampf(1.0 - (_time - CROSS) / FADE, 0.0, 1.0)
		_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in _done:
			var a := float(i) / STEPS
			var b := float(i + 1) / STEPS
			# Thin where it began, thick at the edge of the blade.
			var ka := a / maxf(front, 0.01)
			var kb := b / maxf(front, 0.01)
			var quad: Array = [[a, lerpf(0.85, 0.35, ka), ka * 0.3], [a, 1.0, ka], [b, 1.0, kb], [a, lerpf(0.85, 0.35, ka), ka * 0.3],
				[b, 1.0, kb], [b, lerpf(0.85, 0.35, kb), kb * 0.3]]
			for v: Array in quad:
				_mesh.surface_set_color(Color(0.86, 0.82, 0.74, 0.9 * alpha * float(v[2])))
				_mesh.surface_add_vertex(_at(float(v[0]), _reach * float(v[1]), 1.0))
			# And an upright edge, so that it shows from the height of a hero's eyes.
			for v: Array in [[a, 0.35, ka * 0.2], [a, 1.1, ka], [b, 1.1, kb], [a, 0.35, ka * 0.2], [b, 1.1, kb], [b, 0.35, kb * 0.2]]:
				_mesh.surface_set_color(Color(0.93, 0.90, 0.82, 0.85 * alpha * float(v[2])))
				_mesh.surface_add_vertex(_at(float(v[0]), _reach * 0.97, float(v[1])))
		_mesh.surface_end()


## The two lines of a graph sliding along their axis, for as long as they strike: a band of the danger colour where each
## lies now, as wide as it hits, and a low wall of ink on it, no higher than a jump.
class Slide extends Node3D:
	## Metres from one corner to the next.
	const STEP := 1.0
	const LIFT := 0.14
	const WALL := 0.5
	const CREST := 0.08
	## A step of the ground this high within one piece: it is not drawn there, or it would stand up as a red wall.
	const LEDGE := 0.5

	var world: World
	var _data: Dictionary
	var _time := 0.0
	var _owed := 0.0
	var _mesh := ImmediateMesh.new()
	var _look := StandardMaterial3D.new()

	func setup(p_world: World, data: Dictionary) -> void:
		world = p_world
		_data = data
		top_level = true
		_look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_look.cull_mode = BaseMaterial3D.CULL_DISABLED
		_look.vertex_color_use_as_albedo = true
		var drawn := MeshInstance3D.new()
		drawn.mesh = _mesh
		drawn.material_override = _look
		drawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(drawn)

	## Metres the lines have slid by now.
	func slid() -> float:
		var windup := float(_data.windup)
		# One who joins halfway is told only what is left.
		var before := float(_data.values.get("total", _data.active)) - float(_data.active)
		return (before + maxf(_time - windup, 0.0)) * Graph.SPEED

	func _ground(v: Vector2, high: float) -> Vector3:
		var p := Graph.spot(_data, v.x, v.y)
		p.y = world.level.ground_along(_data.points[0], p.x, p.z) + high
		return p

	func _process(delta: float) -> void:
		if world.paused:
			return
		_time += delta
		var on := _time >= float(_data.windup)
		var left := float(_data.windup) + float(_data.active) - _time
		var alpha := clampf(left / 0.3, 0.0, 1.0) * (1.0 if on else 0.45 + 0.25 * sin(_time * 22.0))
		var red := Palette.DANGER
		var ink := Color(0.055, 0.045, 0.07)
		var half := float(_data.width) * 0.5
		_mesh.clear_surfaces()
		_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		var motes := FxMotes.of(world.fx_root())
		_owed += delta * (18.0 if on else 0.0)
		var lines := {}
		for fn: String in ["sin", "cos"]:
			lines[fn] = Graph.line(_data, STEP, slid(), fn)
		# The bands on the ground first and the walls after: the mesh is painted in the order it is built, and a band
		# painted later would cover the wall in front of it.
		for wall: bool in [false, true]:
			for fn: String in lines:
				var points: PackedVector2Array = lines[fn]
				for i in points.size() - 1:
					var a := points[i]
					var b := points[i + 1]
					var sa := Vector2(-(b - a).y, (b - a).x).normalized() * half
					if absf(_ground(a, 0.0).y - _ground(b, 0.0).y) > LEDGE:
						continue
					if wall:
						if on:
							_quad(_ground(a, 0.0), _ground(b, 0.0), _ground(b, WALL), _ground(a, WALL), Color(ink, 0.65 * alpha),
								Color(ink, 0.2 * alpha))
							_quad(_ground(a, WALL), _ground(b, WALL), _ground(b, WALL + CREST), _ground(a, WALL + CREST),
								Color(red, 0.9 * alpha), Color(red, 0.9 * alpha))
						continue
					# The band on the ground: its middle pale, its rims full.
					for side: float in [-1.0, 1.0]:
						if absf(_ground(a, 0.0).y - _ground(a + sa * side, 0.0).y) > LEDGE:
							continue
						_quad(_ground(a, LIFT), _ground(b, LIFT), _ground(b + sa * side, LIFT), _ground(a + sa * side, LIFT),
							Color(red, 0.16 * alpha), Color(red, 0.55 * alpha))
		for fn: String in lines:
			var points: PackedVector2Array = lines[fn]
			while _owed >= 1.0 and fn == "cos":
				_owed -= 1.0
				var p := points[randi() % points.size()]
				motes.puff(_ground(p, 0.3), Vector3(randf_range(-1.0, 1.0), randf_range(0.6, 1.8), randf_range(-1.0, 1.0)), Me.DUST,
					randf_range(0.8, 1.5), 0.6, randf_range(1.6, 2.6), 2.0, 0.4)
		_mesh.surface_end()

	## Two corners of one colour and the two across from them of another.
	func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, near: Color, far: Color) -> void:
		for v: Array in [[a, near], [b, near], [c, far], [a, near], [c, far], [d, far]]:
			_mesh.surface_set_color(v[1])
			_mesh.surface_add_vertex(v[0])


## While she calls her coins in: gold dust drawn off each of them towards her.
class Calling extends Node3D:
	var world: World
	var data: Dictionary
	var _time := 0.0
	var _owed := 0.0

	func _process(delta: float) -> void:
		if world.paused:
			return
		_time += delta
		if _time >= float(data.windup):
			return
		var coins: Array = data.values.get("coins", [])
		var caster: Array = Me._caster(world, data)
		var to: Vector3 = (caster[0] as Vector3) + Vector3(0.0, 3.0, 0.0) * float(caster[2])
		var motes := FxMotes.of(world.fx_root())
		_owed += delta * 9.0 * coins.size()
		while _owed >= 1.0 and not coins.is_empty():
			_owed -= 1.0
			var c: Array = coins[randi() % coins.size()]
			var from := Me._floor(world, Graph.spot(data, float(c[0]), float(c[1]))) + Vector3(0.0, randf_range(0.6, 1.4), 0.0)
			motes.spark(from, (to - from).normalized() * randf_range(6.0, 12.0), Me.GOLD.lightened(0.3), randf_range(0.35, 0.8), 0.06,
				0.09, 0.0, 0.2)


## A coin on its way back to her.
class Flying extends Node3D:
	const TIME := 0.38

	var world: World
	var _from := Vector3.ZERO
	var _to := Vector3.ZERO
	var _time := 0.0

	func setup(p_world: World, from: Vector3, to: Vector3, radius: float) -> void:
		world = p_world
		_from = from
		_to = to
		position = from
		add_child(Coin.new(radius / ProjectileView.DRAW_SCALE))

	func _process(delta: float) -> void:
		if world.paused:
			return
		_time += delta
		var k := _time / TIME
		if k >= 1.0:
			Sfx.play_at("pawn_coin", _to, -2.0)
			queue_free()
			return
		position = _from.lerp(_to, k * k) + Vector3(0.0, sin(k * PI) * 2.5, 0.0)


## The coins that lie, as the synced state has them: id -> [place, level, called].
class Hoard extends Node3D:
	var world: World
	var state: SyncedState

	func _process(delta: float) -> void:
		var lying := state.values()
		for child: Node in get_children():
			if not lying.has(str(child.name)):
				remove_child(child)
				child.queue_free()
		for id: String in lying:
			var coin := get_node_or_null(id) as LyingCoin
			if coin == null:
				coin = LyingCoin.new()
				coin.name = id
				coin.position = lying[id][0]
				add_child(coin)
				Sfx.play_at("pawn_coin", coin.position, -3.0)
			coin.show_as(int(lying[id][1]), bool(lying[id][2]))
			if not world.paused:
				coin.turn(delta)


## One coin lying in wait: stood on its edge, the percent sign struck on both faces, turning slowly over a pile that
## grows with it, and over a grown one what it is worth now. One she is calling in shakes and lifts.
class LyingCoin extends Node3D:
	var _level := -1
	var _called := false
	var _time := 0.0
	var _face := Node3D.new()
	var _disc := MeshInstance3D.new()
	var _pile := Node3D.new()
	var _worth: Label3D

	func _init() -> void:
		var mesh := CylinderMesh.new()
		mesh.top_radius = 1.0
		mesh.bottom_radius = 1.0
		mesh.height = 0.24
		mesh.radial_segments = 16
		mesh.rings = 1
		_disc.mesh = mesh
		_disc.material_override = Palette.toon(Me.GOLD, false)
		_disc.material_overlay = Palette.outline(false) if Settings.values.outlines else null
		_disc.rotation.x = PI / 2.0
		_face.add_child(_disc)
		for side: float in [1.0, -1.0]:
			var mark := _text("%", 0.014)
			mark.billboard = BaseMaterial3D.BILLBOARD_DISABLED
			mark.double_sided = false
			mark.modulate = Color(0.24, 0.13, 0.02)
			mark.outline_size = 0
			mark.position.z = 0.14 * side
			mark.rotation.y = 0.0 if side > 0.0 else PI
			_face.add_child(mark)
		add_child(_face)
		add_child(_pile)
		_worth = _text("", 0.012)
		_worth.modulate = Color(1.0, 0.84, 0.4)
		_worth.outline_modulate = Ink.INK
		add_child(_worth)

	func _text(said: String, size: float) -> Label3D:
		var label := Label3D.new()
		label.text = said
		label.pixel_size = size
		label.font = HudStyle.display()
		label.font_size = 90
		label.outline_size = 16
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		return label

	func show_as(level: int, called: bool) -> void:
		_called = called
		if level == _level:
			return
		_level = level
		var radius := float(Coins.SIZE[level])
		_face.scale = Vector3.ONE * radius
		_worth.text = "" if level == 0 else str(Coins.VALUE[level])
		_worth.position.y = radius * 2.0 + 1.1
		for old: Node in _pile.get_children():
			old.queue_free()
		var flat := CylinderMesh.new()
		flat.top_radius = 0.3
		flat.bottom_radius = 0.3
		flat.height = 0.09
		flat.radial_segments = 10
		flat.rings = 1
		var laid := RandomNumberGenerator.new()
		laid.seed = 7
		for i in [2, 7, 16][level]:
			var one := MeshInstance3D.new()
			one.mesh = flat
			one.material_override = Palette.toon(Me.GOLD.darkened(0.12), false)
			var a := laid.randf() * TAU
			var far := radius * sqrt(laid.randf())
			one.position = Vector3(sin(a) * far, 0.06 + laid.randf() * 0.12 * level, cos(a) * far)
			one.rotation = Vector3(laid.randf_range(-0.35, 0.35), laid.randf() * TAU, laid.randf_range(-0.35, 0.35))
			_pile.add_child(one)

	func turn(delta: float) -> void:
		_time += delta
		var radius := float(Coins.SIZE[maxi(_level, 0)])
		_face.rotation.y += delta * (9.0 if _called else 1.6)
		_face.position = Vector3(0.0, radius + 0.3 + 0.1 * sin(_time * 2.4), 0.0)
		if _called:
			_face.position += Vector3(randf_range(-0.07, 0.07), 0.6 + randf_range(-0.07, 0.07), randf_range(-0.07, 0.07))
