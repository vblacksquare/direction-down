class_name GroundTracks
extends Node3D
## Client: the marks on the ground (GroundMarkDef): the prints of players and enemies, what fire scorched, what blows
## broke. Worked out here alone from what this client draws anyway; nothing is sent, and two players' marks may differ.
## Each kind is one MultiMesh, a ring of patches the graphics card bends over the terrain and lets fade by itself, so a
## mark costs something only at the moment it is laid. They lie on the terrain only, not on rocks and ruins.

## Prints of enemies are laid this far round the camera, metres, and so many enemies looked at a frame.
const STEP_VIEW := 38.0
const LOOKS := 32
const PLAYER_STEP := "footprint"
## An explosion (ProjectileWorld.explode) has no definition to name its mark.
const BURST := "scorch"
## Something this far above the ground still marks it, metres; the higher the fainter.
const NEAR_GROUND := 1.3
## A foot must rise so far above where it stood to come down again, and its body move so far, metres.
const LIFTED := 0.05
const LEAST_STEP := 0.3
## Shots and bursts that hit one place again and again leave one mark there, not a pile: the ground is parted into
## squares of this share of the mark's size, and a square holds one of them.
const SPOT := 0.35
## Hit again, it glows anew once this share of its glow is over; one that does not glow lasts anew after this share of
## its life.
const REKINDLE := 0.3
## Seconds in which a mark comes (ground_mark.gdshader).
const FADE_IN := 0.12
## More places than this remembered at once: those whose marks are gone are forgotten.
const MOST_SPOTS := 512
## Seconds in which a burning body starts to leave its ashes.
const BURN_DOWN := 0.8

var world: World
var _layers: Dictionary = {}  # mark id -> Layer
var _feet: Dictionary = {}  # peer id -> Walker
var _queue: Array = []  # slots of enemies to look at
var _walks: Dictionary = {}  # slot -> [gen, last print, left foot, last singe]
var _beam_ends: Dictionary = {}  # peer id -> where its beam last left a mark
var _spots: Dictionary = {}  # [mark id, square x, square z, size in centimetres] -> Spot
var _left: Spot  # the mark laid last
var _last := -1.0


class Layer:
	var def: GroundMarkDef
	var node: MultiMeshInstance3D
	var look: ShaderMaterial
	## Seconds, faster in the rain by def.wash: what the ages are counted in.
	var clock := 0.0
	var next := 0
	var last_end := 0.0
	var laid := 0

	## How many it holds at once.
	func room() -> int:
		return maxi(1, roundi(node.multimesh.instance_count * float(Settings.values.particle_amount)))


## A mark that lies on the ground.
class Spot:
	var layer: Layer
	var index := 0
	var number := 0  # which of the layer's it was: once the ring has come round, another lies in its place
	var laid := 0.0  # on the layer's clock
	var dice := 0.0

	func lies() -> bool:
		return layer.laid - number < layer.room() and layer.clock < laid + layer.def.life


## A foot or two of a player: comes down, stays, is lifted again.
class Walker:
	var model := 0
	var bones: Array[int] = []
	var low: Array[float] = [INF, INF]
	var top: Array[float] = [-INF, -INF]
	var up: Array[bool] = [false, false]
	var before: Array[float] = [INF, INF]
	var printed: Array[Vector3] = [Vector3.INF, Vector3.INF]
	var singed := Vector3.INF


	## Whether foot `i`, now `height` above the body's own floor, has just come down.
	func lands(i: int, height: float) -> bool:
		top[i] = maxf(top[i], height)
		# Below half of its way up, and no longer sinking.
		var down := up[i] and height >= before[i] - 0.002 and height < (low[i] + top[i]) * 0.5
		if down:
			up[i] = false
			low[i] = height
			top[i] = height
		elif not up[i]:
			low[i] = minf(low[i], height)
			up[i] = height > low[i] + LIFTED
		before[i] = height
		return down


func setup(p_world: World) -> void:
	world = p_world
	for def: GroundMarkDef in Content.ground_marks.values():
		_layers[def.id] = _layer(def)


## Another level: its ground is untouched.
func clear() -> void:
	for l: Layer in _layers.values():
		l.next = 0
		l.last_end = 0.0
		l.node.multimesh.visible_instance_count = 0
	_feet.clear()
	_walks.clear()
	_queue.clear()
	_beam_ends.clear()
	_spots.clear()
	GroundMarks.unburn()


## How many marks of a kind have been laid and not been replaced (for tests).
func count(id: String) -> int:
	var l: Layer = _layers.get(id)
	return l.node.multimesh.visible_instance_count if l else 0


## Leaves the mark `id` at `at`. size: metres, zero for the mark's own; yaw: the way it points; delay: seconds until it
## shows; source: what left it, for the hook. False if there is none.
func leave(id: String, at: Vector3, size := Vector2.ZERO, yaw := 0.0, source := "", delay := 0.0, mirror := false) -> bool:
	if id == "" or world == null:
		return false
	if Hooks.has_handlers("ground.mark"):
		var ctx := {"world": world, "mark": id, "position": at, "size": size, "yaw": yaw, "source": source, "cancel": false}
		if Hooks.emit("ground.mark", ctx).cancel:
			return false
		id = ctx.mark
		at = ctx.position
		size = ctx.size
		yaw = ctx.yaw
	var l: Layer = _layers.get(id)
	if l == null:
		return false
	var above := _above_ground(at)
	if above > NEAR_GROUND or above < -NEAR_GROUND:
		return false
	if size == Vector2.ZERO:
		size = l.def.size
	var strength := 1.0 - 0.6 * clampf(above / NEAR_GROUND, 0.0, 1.0)
	var mm := l.node.multimesh
	var i := l.next % l.room()
	l.next = i + 1
	mm.visible_instance_count = maxi(mm.visible_instance_count, i + 1)
	var basis := Basis(Vector3.UP, yaw).scaled_local(Vector3(size.x * (-0.5 if mirror else 0.5), 1.0, size.y * 0.5))
	mm.set_instance_transform(i, Transform3D(basis, at))
	_left = Spot.new()
	_left.layer = l
	_left.index = i
	_left.number = l.laid
	_left.laid = l.clock + delay
	_left.dice = randf()
	l.laid += 1
	mm.set_instance_custom_data(i, Color(_left.laid, strength, _left.dice, 0.0))
	l.last_end = maxf(l.last_end, l.clock + delay + l.def.life)
	l.node.visible = true
	if l.def.press:
		GroundMarks.press(at, maxf(size.x, size.y) * 0.5)
	if l.def.burn:
		GroundMarks.burn(at, maxf(size.x, size.y) * 0.38)
	return true


## Metres above the bare terrain; far off it over water.
func _above_ground(at: Vector3) -> float:
	var layout := world.level.layout
	if layout == null or layout.is_water(at.x, at.z):
		return INF
	return at.y - layout.terrain_at(at.x, at.z)


func _process(_delta: float) -> void:
	if world == null or world.level == null:
		return
	var t := MatchClock.now()
	var delta := clampf(t - _last, 0.0, 0.25) if _last >= 0.0 else 0.0
	_last = t
	var rain := world.level.rain()
	for l: Layer in _layers.values():
		if not l.node.visible:
			continue
		l.clock += delta * (1.0 + l.def.wash * rain)
		l.look.set_shader_parameter("now", l.clock)
		l.node.visible = l.clock < l.last_end
	if delta <= 0.0:
		return
	for id: int in world.players:
		_follow_player(world.players[id])
	for id: int in _feet.keys():
		if not world.players.has(id):
			_feet.erase(id)
	var camera := get_viewport().get_camera_3d()
	if camera:
		_follow_enemies(camera.global_position)


func _follow_player(p: Player) -> void:
	if p.visual == null:
		return
	var w: Walker = _feet.get(p.peer_id)
	# Another character has another model (World.set_character).
	if w == null or w.model != p.visual.get_instance_id():
		w = Walker.new()
		w.model = p.visual.get_instance_id()
		var skeleton := p.skeleton()
		for bone: String in ["foot.L", "foot.R"]:
			if skeleton and skeleton.find_bone(bone) >= 0:
				w.bones.append(skeleton.find_bone(bone))
		_feet[p.peer_id] = w
	if not p.alive or not p.visual.visible:
		return
	var at := p.visual.global_position
	for e: int in p.effects:
		var mark := Effects.defs()[e].mark
		if mark != "" and w.singed.distance_to(at) > 1.0:
			w.singed = at
			leave(mark, at, Vector2.ZERO, randf() * TAU, "effect")
	if absf(_above_ground(at)) > 0.25:
		return
	var sk := p.skeleton()
	for i in w.bones.size():
		var foot := sk.global_transform * sk.get_bone_global_pose(w.bones[i]).origin
		if w.lands(i, foot.y - at.y) and _flat(w.printed[i], foot) > LEAST_STEP:
			w.printed[i] = foot
			foot.y = at.y
			leave(PLAYER_STEP, foot, Vector2.ZERO, p.visual.global_rotation.y, "step", 0.0, i == 0)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## A few enemies a frame, each in its turn: whoever has gone a stride since its last print leaves the next.
func _follow_enemies(eye: Vector3) -> void:
	var view := world.enemy_view
	if view == null:
		return
	if _queue.is_empty():
		_queue = view.cur.keys()
		for slot: int in _walks.keys():
			if not view.cur.has(slot):
				_walks.erase(slot)
	for n in mini(LOOKS, _queue.size()):
		var slot: int = _queue.pop_back()
		var seen := view.walk_of(slot)
		if seen.is_empty() or (seen.position as Vector3).distance_squared_to(eye) > STEP_VIEW * STEP_VIEW:
			continue
		_follow_enemy(slot, seen)


func _follow_enemy(slot: int, seen: Dictionary) -> void:
	var at: Vector3 = seen.position
	var walk: Array = _walks.get(slot, [])
	if walk.is_empty() or walk[0] != seen.gen:
		_walks[slot] = [seen.gen, at, false, at]
		return
	if seen.effect_mark != "" and _flat(walk[3], at) > 1.2:
		walk[3] = at
		leave(seen.effect_mark, at, Vector2.ZERO, randf() * TAU, "effect")
	var def: GroundMarkDef = Content.ground_marks.get((seen.def as EnemyDef).tracks)
	if def == null or _flat(walk[1], at) < def.stride * float(seen.scale) or absf(_above_ground(at)) > 0.25:
		return
	var way := at - (walk[1] as Vector3)
	var yaw := atan2(-way.x, -way.z)
	walk[1] = at
	walk[2] = not walk[2]
	var aside := Vector3(cos(yaw), 0.0, -sin(yaw)) * def.side * float(seen.scale) * (-1.0 if walk[2] else 1.0)
	leave(def.id, at + aside, def.size * float(seen.scale), yaw, "step", 0.0, walk[2])


## A shot ended at `at`; splash: the radius it hurt.
func shot_hit(def: ProjectileDef, at: Vector3, splash: float) -> void:
	_leave_once(def.mark, at, Vector2.ONE * splash * 2.0, "projectile")


func burst(at: Vector3, radius: float) -> void:
	_leave_once(BURST, at, Vector2.ONE * radius * 1.6, "burst")


## Leaves a mark, unless one like it lies there already: that one glows anew. A crowd that shoots at one place would
## lay hundreds over each other, and every one of them costs the graphics card its whole size.
func _leave_once(id: String, at: Vector3, size: Vector2, source: String) -> void:
	var def: GroundMarkDef = Content.ground_marks.get(id)
	if def == null:
		return
	var across := maxf(size.x, size.y) if size != Vector2.ZERO else maxf(def.size.x, def.size.y)
	var square := maxf(across * SPOT, 0.05)
	var key := [id, floori(at.x / square), floori(at.z / square), roundi(across * 100.0)]
	var spot: Spot = _spots.get(key)
	if spot == null or not spot.lies():
		if leave(id, at, size, randf() * TAU, source):
			if _spots.size() >= MOST_SPOTS:
				_forget_spots()
			_spots[key] = _left
		return
	var l := spot.layer
	if l.clock - spot.laid < (l.def.glow_time if l.def.glow_time > 0.0 else l.def.life) * REKINDLE \
			or absf(_above_ground(at)) > NEAR_GROUND:
		return
	spot.laid = l.clock - FADE_IN
	l.node.multimesh.set_instance_custom_data(spot.index, Color(spot.laid, 1.0, spot.dice, 0.0))
	l.last_end = maxf(l.last_end, spot.laid + l.def.life)
	if l.def.burn:
		GroundMarks.burn(at, across * 0.38)


func _forget_spots() -> void:
	for key: Array in _spots.keys():
		if not (_spots[key] as Spot).lies():
			_spots.erase(key)


## A body burns away at `at`.
func burnt_down(def: EnemyDef, at: Vector3, scale_by: float, after: float) -> void:
	leave(def.remains, at, Vector2.ONE * def.radius * 3.0 * scale_by, randf() * TAU, "remains", after + BURN_DOWN)


## A telegraphed blow landed (`data`: its telegraph).
func blow(def: EnemyAttackDef, data: Dictionary) -> void:
	if def.mark == "":
		return
	var yaw: float = data.yaw
	if data.shape == "cone":
		var reach: float = data.reach
		leave(def.mark, data.points[0] + Vector3(-sin(yaw), 0.0, -cos(yaw)) * reach * 0.5, Vector2.ONE * reach, yaw, "attack")
		return
	for p: Vector3 in data.points:
		leave(def.mark, p, Vector2.ONE * float(data.radius) * 2.0, randf() * TAU, "attack")


## The end of a player's beam moves over the ground.
func beam(peer: int, mark: String, end: Vector3) -> void:
	if mark != "" and (_beam_ends.get(peer, Vector3.INF) as Vector3).distance_to(end) > 0.3:
		_beam_ends[peer] = end
		leave(mark, end, Vector2.ZERO, randf() * TAU, "beam")


## A layer with one mark that shows, for EffectWarmup.
static func sample(def: GroundMarkDef) -> Node3D:
	var l := _make(def, false)
	l.node.multimesh.visible_instance_count = 1
	l.node.multimesh.set_instance_transform(0, Transform3D.IDENTITY)
	l.node.multimesh.set_instance_custom_data(0, Color(-0.2, 1.0, 0.5, 0.0))
	return l.node


func _layer(def: GroundMarkDef) -> Layer:
	var l := _make(def, true)
	l.node.name = "Marks_" + def.id.validate_node_name()
	l.node.visible = false
	add_child(l.node)
	return l


static func _make(def: GroundMarkDef, on_terrain: bool) -> Layer:
	var l := Layer.new()
	l.def = def
	l.look = ShaderMaterial.new()
	l.look.shader = preload("res://src/client/ground_mark.gdshader")
	l.look.render_priority = Level.WATER_PRIORITY - 1  # under everything else that is see-through
	l.look.set_shader_parameter("shape", maxi(GroundMarkDef.SHAPES.find(def.shape), 0))
	for key: String in ["color", "glow", "glow_time", "life", "fade"]:
		l.look.set_shader_parameter(key, def.get(key))
	l.look.set_shader_parameter("dry_share", def.dry)
	if def.shape == "picture":
		l.look.set_shader_parameter("picture", ModFiles.texture(def.texture))
	if on_terrain:
		GroundBlend.register(l.look)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _patch(1 if maxf(def.size.x, def.size.y) < 0.7 else 10)
	mm.instance_count = def.count
	mm.visible_instance_count = 0
	l.node = MultiMeshInstance3D.new()
	l.node.multimesh = mm
	l.node.material_override = l.look
	l.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# They lie all over the level, and at a height only the shader knows.
	l.node.custom_aabb = AABB(Vector3(-2000.0, -500.0, -2000.0), Vector3(4000.0, 1000.0, 4000.0))
	return l


static func _patch(cells: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in cells + 1:
		for i in cells + 1:
			var at := Vector2(i, j) / cells * 2.0 - Vector2.ONE
			st.set_uv(at)
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(at.x, 0.0, at.y))
	for j in cells:
		for i in cells:
			var a := j * (cells + 1) + i
			for k: int in [a, a + 1, a + cells + 2, a, a + cells + 2, a + cells + 1]:
				st.add_index(k)
	return st.commit()
