extends Node3D
## Client, looks only: the Holder's chain past the end its model carries. From the deck behind it, over the edge of the
## station and away into the black hole. It follows the Holder (asleep, getting up, fighting), runs out when it lets go
## and comes back when it takes hold again.

const Site := preload("threshold_site.gd")
const TreantFx := preload("treant_fx.gd")

const NAME := "HolderChain"
## Where the model's own chain lies on the deck behind it (tools/blender/threshold_holder.py, TAIL), in its metres.
const TAIL := Vector3(-6.6, 0.3, 7.0)
## The model is this high; the game makes it as high as its definition says, times its size.
const MODEL_TOP := 12.94
## How far behind its point the "wait" clip stands it, in the model's metres.
const STOOD := 7.0 / 1.5
## Metres of one link to the next near the Holder, and how much longer they grow far out, where only the line reads.
const PITCH := 1.5
const FAR_GROWTH := 1.4
const OUT := 230.0
const DUST := Color(0.42, 0.43, 0.48, 0.55)
const IRON := Color(0.34, 0.33, 0.36)
const MOST := 220

static var _mesh: ArrayMesh

var world: World
## How much of it has run out from the near end, metres, and where that goes.
var _gone := 0.0
var _goal := 0.0
var _speed := 200.0
## Seconds into being dragged out for good (drag), -1 when it is not, and how long that takes.
var _dragged := -1.0
var _drag_long := 1.0
## Seconds since it began to get up, or -1.
var _waking := -1.0
var _woke_at := Vector3.ZERO
var _fallen: Array = []
## The level it was last drawn on, and the marks of the Holders seen alive: the newest of them, and all of them.
var _level_n := 0
var _mark := -1
var _marks: Dictionary = {}
var _links: MultiMeshInstance3D
var _path := PackedVector3Array()
var _ran := PackedFloat32Array()
var _edge_at := 0.0
var _drawn_for := []
var _grit := 0.0


## The chain of this world, made if there is none.
static func of(p_world: World) -> Node3D:
	var found := p_world.fx_root().get_node_or_null(NAME)
	if found and not found.is_queued_for_deletion():
		return found
	var chain: Node3D = (load("res://mods/core/threshold_holder_chain.gd") as Script).new()
	chain.name = NAME
	chain.world = p_world
	chain._level_n = int(p_world.level_info().get("n", 0))
	p_world.fx_root().add_child(chain)
	return chain


func _ready() -> void:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = _link()
	many.instance_count = MOST
	many.visible_instance_count = 0
	_links = MultiMeshInstance3D.new()
	_links.multimesh = many
	_links.material_override = Palette.toon(IRON)
	# It lies from the deck to the sky: never culled by where the node is.
	_links.custom_aabb = AABB(Vector3(-600.0, -100.0, -600.0), Vector3(1200.0, 400.0, 1200.0))
	add_child(_links)


## A Holder is alive (the mark `id` of it): a new one's chain is whole, whatever became of the last.
func marked(id: int) -> void:
	if _mark >= 0 and id != _mark:
		_reset()
	_mark = id
	_marks[id] = true


## Whether that one was seen alive here.
func knows(id: int) -> bool:
	return _marks.has(id)


## The chain of nobody: what was left of the last Holder's is gone.
func _reset() -> void:
	_fallen = []
	_waking = -1.0
	_gone = 0.0
	_goal = 0.0
	_dragged = -1.0
	_drawn_for = []


## It lets go: the whole of it runs out over the edge.
func run_out(seconds: float = 1.2) -> void:
	_dragged = -1.0
	_goal = OUT + 60.0
	_speed = maxf(_goal - _gone, 1.0) / maxf(seconds, 0.05)


## Nothing holds it any more: the hole drags the whole of it away, slowly at first and whipping off at the end.
func drag(seconds: float) -> void:
	_dragged = 0.0
	_drag_long = maxf(seconds, 0.05)
	_goal = OUT + 60.0


## It takes hold again: the chain comes home.
func take(seconds: float = 0.5) -> void:
	_dragged = -1.0
	_goal = 0.0
	_speed = maxf(_gone, 1.0) / maxf(seconds, 0.05)


## Dead, the chain is still on its hand while it is taken to where it kneels: its feet, yaw and size (times its
## model), told every frame.
func fallen(at: Vector3, yaw: float, size: float) -> void:
	_fallen = [at, yaw, size]


## It has begun to get up from where it stood at `at`.
func wake(at: Vector3) -> void:
	_woke_at = at
	_waking = 0.0


## The boss point of the level, on its ground.
static func point(p_world: World) -> Vector3:
	var at := p_world.level.target_center()
	at.y = p_world.level.height_at(at.x, at.z)
	return at


## As a sleeper is laid: facing the middle of the map.
static func _lair_yaw(at: Vector3) -> float:
	return atan2(at.x, at.z)


## [position of its feet, yaw, model scale], or [] when there is no Holder to hang from.
func _holder(delta: float) -> Array:
	var def: EnemyDef = Content.enemies.get(Site.BOSS)
	if def == null:
		return []
	var k := def.height / MODEL_TOP * def.size_scale()
	var state := world.boss_state()
	var stage: String = state.get("stage", "")
	if stage == "fight" and str(state.def_id) == Site.BOSS:
		var drawn := world.drawn_enemy(int(state.slot))
		if not drawn.is_empty():
			_waking = -1.0
			# (Its drawn size holds the size of its definition already.)
			return [drawn.position, drawn.yaw, def.height / MODEL_TOP * float(drawn.size)]
	if not _fallen.is_empty():
		return [_fallen[0], _fallen[1], def.height / MODEL_TOP * float(_fallen[2])]
	if _waking >= 0.0:
		_waking += delta
		# The way the "wake" clip turns it and brings it back onto its point.
		var turned := clampf((_waking - 1.6) / 1.4, 0.0, 1.0)
		var yaw := _lair_yaw(_woke_at)
		var back := Basis(Vector3.UP, yaw) * Vector3(0.0, 0.0, STOOD * (1.0 - turned) * k)
		return [_woke_at + back, yaw + PI * (1.0 - turned), k]
	if stage == "idle" and world.solids:
		for solid: Dictionary in world.solids.list.values():
			if str(solid.data.get("sleeper", "")) == Site.BOSS:
				var at: Vector3 = solid.data.at
				var yaw := _lair_yaw(at)
				_gone = 0.0
				_goal = 0.0
				_dragged = -1.0
				return [at + Basis(Vector3.UP, yaw) * Vector3(0.0, 0.0, STOOD * k), yaw + PI, k]
	return []


func _process(delta: float) -> void:
	if world == null or world.level == null or _links == null:
		return
	var n := int(world.level_info().get("n", 0))
	if n != _level_n:
		_level_n = n
		_reset()
	var holder := _holder(delta)
	var moving := not is_equal_approx(_gone, _goal)
	if not world.paused:
		if _dragged >= 0.0:
			_dragged += delta
			_gone = maxf(_gone, _goal * pow(minf(_dragged / _drag_long, 1.0), 2.4))
		else:
			_gone = move_toward(_gone, _goal, _speed * delta)
	visible = not holder.is_empty() and _gone < OUT
	if not visible:
		_drawn_for = []
		return
	if moving:
		_scrape(delta)
	var at: Vector3 = holder[0]
	var same := not _drawn_for.is_empty() and at.distance_squared_to(_drawn_for[0]) < 0.004 \
		and absf(angle_difference(holder[1], _drawn_for[1])) < 0.008 and is_equal_approx(_gone, _drawn_for[2])
	if same:
		return
	_drawn_for = [at, holder[1], _gone]
	_lay(at, float(holder[1]), float(holder[2]))
	_hang()


## The line it lies along: the deck behind the Holder, the edge, the sky.
func _lay(at: Vector3, yaw: float, k: float) -> void:
	var turn := Basis(Vector3.UP, yaw)
	var tail := at + turn * (TAIL * k)
	var home := point(world)
	var edge := Vector3(home.x - 4.0, home.y, home.z - Site.ANCHOR_RADIUS)
	var control: Array[Vector3] = [tail]
	# Turned away from the hole, its chain goes round it and not through it.
	var round := smoothstep(-5.0, 5.0, tail.z - at.z)
	if round > 0.0:
		var side := at + turn * Vector3(-12.0 * k, 0.0, 2.0 * k)
		control.append(_on_deck(tail.lerp(side, round)))
	var middle := tail.lerp(edge, 0.55)
	middle.x += 3.0
	control.append(_on_deck(middle))
	control.append(edge + Vector3(0.0, 0.5, 0.0))
	var over := edge + Vector3(0.0, -0.4, -7.0)
	control.append(over)
	var dir := Site.HOLE_DIR.normalized()
	control.append(over + dir * 60.0 + Vector3(0.0, -7.0, 0.0))
	control.append(over + dir * 140.0 + Vector3(0.0, -8.0, 0.0))
	control.append(over + dir * 230.0)
	_path = PackedVector3Array()
	_ran = PackedFloat32Array()
	var length := 0.0
	for i in control.size() - 1:
		var a := control[maxi(i - 1, 0)]
		var b := control[i]
		var c := control[i + 1]
		var d := control[mini(i + 2, control.size() - 1)]
		if b.is_equal_approx(edge + Vector3(0.0, 0.5, 0.0)):
			_edge_at = length
		for s in 12:
			var p := b.cubic_interpolate(c, a, d, s / 12.0)
			if not _path.is_empty():
				length += p.distance_to(_path[-1])
			_path.append(p)
			_ran.append(length)
	length += control[-1].distance_to(_path[-1])
	_path.append(control[-1])
	_ran.append(length)


func _on_deck(p: Vector3) -> Vector3:
	return Vector3(p.x, world.level.height_at(p.x, p.z) + 0.35, p.z)


func _hang() -> void:
	var many := _links.multimesh
	var total: float = _ran[-1]
	var s := _gone
	var n := 0
	var from := 0
	while s < total - PITCH and n < MOST:
		var grown := 1.0 + FAR_GROWTH * clampf((s - _edge_at) / 130.0, 0.0, 1.0)
		var here := _along(s, from)
		var there := _along(s + PITCH * grown * 0.6, from)
		from = int(here[1])
		var way: Vector3 = (there[0] as Vector3) - (here[0] as Vector3)
		if way.length_squared() > 0.0001:
			var z := way.normalized()
			var x := z.cross(Vector3.UP if absf(z.y) < 0.95 else Vector3.RIGHT).normalized()
			var y := x.cross(z).normalized()
			# Each link stands across the one before it, the first lies flat on the deck with a little lean.
			var basis := Basis(x, y, z) * Basis(Vector3(0.0, 0.0, 1.0), 0.25 if n % 2 == 0 else PI * 0.5 + 0.25)
			many.set_instance_transform(n, Transform3D(basis.scaled_local(Vector3.ONE * grown), here[0]))
			n += 1
		s += PITCH * grown
	many.visible_instance_count = n


## [the point `s` metres along the line, the piece it is in]; `from` is a piece not after it.
func _along(s: float, from: int) -> Array:
	var i := from
	while i < _ran.size() - 2 and _ran[i + 1] < s:
		i += 1
	var span := _ran[i + 1] - _ran[i]
	var share := clampf((s - _ran[i]) / span, 0.0, 1.0) if span > 0.001 else 0.0
	return [_path[i].lerp(_path[i + 1], share), i]


## Running over the edge it screams: dust and grit where it scrapes.
func _scrape(delta: float) -> void:
	_grit -= delta
	if _grit > 0.0 or _path.is_empty() or _gone >= _edge_at:
		return
	_grit = 0.05
	var motes := FxMotes.of(world.fx_root())
	for p: Vector3 in [_along(_edge_at, 0)[0], _along(_gone, 0)[0]]:
		motes.puff(p + Vector3(randf_range(-1.0, 1.0), 0.2, randf_range(-1.0, 1.0)),
			Vector3(randf_range(-2.0, 2.0), randf_range(0.5, 3.0), randf_range(-8.0, -2.0)), DUST, 1.4, 1.0, 3.0, 0.7, 0.5)


## One link: a flattened loop of iron, long along Z.
static func _link() -> ArrayMesh:
	if _mesh:
		return _mesh
	var long := 1.96
	var wide := 1.23
	var wire := 0.28
	var around := 14
	var across := 6
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array = []
	var reach := (long - wide) * 0.5
	for i in around:
		var a := TAU * (i + 0.5) / around
		var ahead := cos(a)
		var at := Vector3(wide * 0.5 * sin(a), 0.0, (reach if ahead > 0.0 else -reach) + wide * 0.5 * ahead)
		var out := Vector3(sin(a), 0.0, cos(a))
		var ring: Array = []
		for j in across:
			var c := TAU * j / across
			var normal := out * cos(c) + Vector3.UP * sin(c)
			ring.append([at + normal * wire, normal])
		rings.append(ring)
	for i in around:
		for j in across:
			var quad := [rings[i][j], rings[(i + 1) % around][j], rings[(i + 1) % around][(j + 1) % across],
				rings[i][(j + 1) % across]]
			for k: int in [0, 2, 1, 0, 3, 2]:
				tool.set_normal(quad[k][1])
				tool.add_vertex(quad[k][0])
	_mesh = tool.commit()
	return _mesh
