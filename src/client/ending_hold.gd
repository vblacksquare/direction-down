class_name EndingHold
extends Node3D
## Client, looks only: those who stayed to hold (EndingScreen). At the edge of the station they stand in a row, the
## chains in their hands, seen from behind against what pulls; the camera draws back and rises, very slowly; the colour
## goes out of them until they are stone like those who held before, and dust settles on them. Where they stand, which
## way they face and what grows quiet as they turn to stone is the planet's to say (hook "ending.hold").

const STONE := "res://src/client/ending_hold.gdshader"
const CHAIN := "res://src/client/ending_hold_chain.gdshader"
const MOST := 12
## Metres between those in the row, and how far its ends are drawn back, by the square of the metres from its middle.
const APART := 2.3
const BOW := 0.012
## The camera: metres back from the row and over its floor, and what it looks at (metres ahead and over); at the start
## and where it comes to rest, and the seconds that takes. It creeps on after.
const BACK := Vector2(8.5, 19.0)
const HIGH := Vector2(2.7, 7.0)
const AHEAD := Vector2(20.0, 30.0)
const LOOK_HIGH := Vector2(5.6, 6.4)
const TRAVEL := 27.0
const CREEP := 0.1
const FOV := 60.0
## Seconds after which the stone begins to take them, how long it takes each, and between one and the next.
const STONE_FROM := 4.5
const STONE_TIME := 11.0
const STONE_NEXT := 0.45
## ... and after which what pulls grows quiet, and over how long.
const QUIET_FROM := 6.0
const QUIET_TIME := 16.0
## The share of the picture's colour that is left.
const COLOUR_LEFT := 0.7
## The links of the chains, metres: half the width of one, the thickness of its iron, how long to how wide, and from the
## middle of one to the middle of the next. Far out they are made larger, so that they still read as links.
const LINK_WIDE := 0.12
const LINK_IRON := 0.046
const LINK_LONG := 1.7
const LINK_STEP := 0.29
const LINK_NEAR := 18.0
## The chains run this far out, metres, and hang this much in the middle of their first reach of SAG_SPAN metres.
const CHAIN_LONG := 700.0
## Metres the far end of a chain stands aside for every metre its holder does: they go into the dark apart.
const FAN := 7.0
const SAG := 0.3
const SAG_SPAN := 34.0
## Radians those with hands stand turned from the pull, the right side drawn back: the chain passes them in full view.
const TURNED := -0.6
## On their feet, side on and leaning back against the pull, the left hand forward on the chain and the right drawn back.
const HOLD := {"height": 0.89, "bones": {
	"spine": Vector3(0.0, 0.98, 0.18), "chest": Vector3(0.0, 0.96, 0.27), "neck": Vector3(-0.08, 0.98, -0.16),
	"head": Vector3(-0.12, 0.98, -0.14),
	"thigh.L": Vector3(-0.2, -0.86, -0.47), "shin.L": Vector3(-0.04, -0.99, 0.1),
	"thigh.R": Vector3(0.2, -0.94, 0.28), "shin.R": Vector3(0.05, -0.92, 0.39),
	"upper_arm.L": Vector3(-0.05, -0.6, -0.8), "forearm.L": Vector3(0.12, 0.12, -0.99), "hand.L": Vector3(0.0, 0.1, -1.0),
	"upper_arm.R": Vector3(0.62, -0.66, 0.42), "forearm.R": Vector3(-0.2, 0.12, -0.97), "hand.R": Vector3(-0.35, 0.1, -0.93)},
	"weapon": {"at": Vector3(-0.66, 0.04, 0.1), "yaw": 0.15}}
## The mage holds hanging a little over the floor, as she does everything.
const HOLD_RUDA := {"height": 1.12, "clip": "hover", "bones": {
	"spine": Vector3(0.0, 0.98, 0.14), "chest": Vector3(0.0, 0.97, 0.2), "neck": Vector3(-0.08, 0.98, -0.16),
	"head": Vector3(-0.12, 0.98, -0.14),
	"upper_arm.L": Vector3(-0.08, -0.62, -0.78), "forearm.L": Vector3(0.12, 0.12, -0.99), "hand.L": Vector3(0.0, 0.1, -1.0),
	"upper_arm.R": Vector3(0.6, -0.68, 0.42), "forearm.R": Vector3(-0.2, 0.1, -0.97), "hand.R": Vector3(-0.35, 0.1, -0.93),
	"thigh.L": Vector3(-0.05, -0.97, -0.22), "shin.L": Vector3(0.0, -0.96, 0.28),
	"thigh.R": Vector3(0.05, -0.93, 0.36), "shin.R": Vector3(0.0, -0.8, 0.6)},
	"float": 0.02}


## A hero sitting out a way home, stood up and given the chain instead.
class Holding extends HeroRest:
	func _init(p_model: Node3D, rig: Dictionary, turn: int) -> void:
		super(p_model, rig, turn)
		if _rig:
			_rig.rest = 0.3
		elif not _pose.is_empty():
			_pose = HOLD_RUDA if _skeleton.find_bone("cloak_in_0.L") >= 0 else HOLD
			if _player and _player.has_animation(str(_pose.get("clip", ""))):
				_player.play(str(_pose.clip))
				_player.seek(CLIP_AT, true)
				_player.pause()
			_bend(_pose)

	func has_hands() -> bool:
		return _skeleton != null and _skeleton.find_bone("hand.L") >= 0 and _skeleton.find_bone("hand.R") >= 0 \
				and _skeleton.find_bone("forearm.L") >= 0 and _skeleton.find_bone("forearm.R") >= 0

	## Where the palms are (two points), or one at the front of a body without any.
	func grip() -> PackedVector3Array:
		var out := PackedVector3Array()
		if has_hands():
			for side: String in ["L", "R"]:
				var wrist := _skeleton.get_bone_global_pose(_skeleton.find_bone("hand." + side)).origin
				var elbow := _skeleton.get_bone_global_pose(_skeleton.find_bone("forearm." + side)).origin
				out.append(_skeleton.global_transform * (wrist + (wrist - elbow).normalized() * 0.07))
			return out
		var place := (model.get_parent() as Node3D).global_transform
		out.append(place.origin - place.basis.z * 0.9 + Vector3.UP * 0.7)
		return out


var camera: Camera3D
## Without "menu motion" the camera stands where it would end up.
var calm := false
## Seconds into it.
var time := 0.0
## The models of those in it, in the order of `party`.
var heroes: Array[Node3D] = []
## [{"peer", "character", "skin": SkinDef or null, "items": {}}], as RunEnding.party_of gives it.
var party: Array = []
var _level: Level
## The middle of the row on the floor, the way it faces (flat), metres from it to the drop.
var _at := Vector3.ZERO
var _toward := Vector3.FORWARD
## The way the chains run: the way they face, rising to what pulls.
var _pull := Vector3.FORWARD
var _edge := 4.0
## func(quiet: float): 0 as it starts, 1 once all is quiet, below 0 once the picture is gone.
var _settle := Callable()
var _rests: Array[Holding] = []
var _stones: Array[ShaderMaterial] = []
var _chains: Array[ShaderMaterial] = []
## Those whose fires and lights have been put out, by their place in `heroes`.
var _stilled: Dictionary = {}
var _dust: CPUParticles3D
var _hidden: Array[Node3D] = []
var _saturation := 1.0
var _built := false


func _init(level: Level, p_party: Array) -> void:
	name = "EndingHold"
	_level = level
	party = p_party.slice(0, MOST)
	# Said by nobody else: over the middle of the map, facing up it.
	var ctx := {"level": level, "at": Vector3.ZERO, "toward": Vector3.FORWARD, "edge": _edge, "settle": Callable()}
	if Hooks.has_handlers("ending.hold"):
		ctx = Hooks.emit("ending.hold", ctx)
	_at = ctx.at
	var flat: Vector3 = ctx.toward
	flat.y = 0.0
	_toward = flat.normalized() if flat.length_squared() > 0.001 else Vector3.FORWARD
	_pull = (ctx.toward as Vector3).normalized() if flat.length_squared() > 0.001 else _toward
	_edge = float(ctx.edge)
	_settle = ctx.settle


## Looked at from now on.
func open() -> void:
	_build()
	_hide_living()
	camera.make_current()
	advance(0.0, 0.0)
	_take_air()


## Every frame once it is open.
func advance(delta: float, _ending_time: float) -> void:
	time += delta
	var x := 1.0 if calm else clampf(time / TRAVEL, 0.0, 1.0)
	var along := lerpf(x, smoothstep(0.0, 1.0, x), 0.8)
	var more := 0.0 if calm else maxf(time - TRAVEL, 0.0) * CREEP
	var eye := _at - _toward * (lerpf(BACK.x, BACK.y, along) + more) + Vector3.UP * lerpf(HIGH.x, HIGH.y, along)
	var look := _at + _toward * lerpf(AHEAD.x, AHEAD.y, along) + Vector3.UP * lerpf(LOOK_HIGH.x, LOOK_HIGH.y, along)
	camera.global_transform = Transform3D(Basis.looking_at(look - eye), eye)
	var breathing := 1.0
	for i in _stones.size():
		var taken := clampf((time - STONE_FROM - i * STONE_NEXT) / STONE_TIME, 0.0, 1.0)
		_stones[i].set_shader_parameter("stone", taken)
		_stones[i].set_shader_parameter("dust", smoothstep(0.5, 1.0, (time - STONE_FROM - STONE_TIME) / STONE_TIME + taken * 0.5))
	for i in _rests.size():
		var taken := clampf((time - STONE_FROM - i * STONE_NEXT) / STONE_TIME, 0.0, 1.0)
		# Stone does not breathe.
		breathing = 1.0 - smoothstep(0.3, 0.9, taken)
		_rests[i].advance(time * breathing + i, delta * breathing)
		_chains[i].set_shader_parameter("stone", taken)
		_chains[i].set_shader_parameter("tremble", 1.0 - smoothstep(0.2, 0.8, taken))
		_chains[i].set_shader_parameter("beat", time)
		if taken > 0.6 and not _stilled.has(i):
			_stilled[i] = true
			_still(heroes[i])
	var quiet := smoothstep(0.0, 1.0, (time - QUIET_FROM) / QUIET_TIME)
	if _settle.is_valid():
		_settle.call(quiet)
	if _dust:
		_dust.emitting = time > STONE_FROM
	if camera.environment:
		camera.environment.adjustment_saturation = lerpf(_saturation, _saturation * COLOUR_LEFT, quiet)


func _build() -> void:
	if _built:
		return
	_built = true
	camera = Camera3D.new()
	camera.fov = FOV
	camera.near = 0.2
	camera.far = 9000.0
	add_child(camera)
	var right := _toward.cross(Vector3.UP).normalized()
	var turn := atan2(-_toward.x, -_toward.z)
	# The first of the party (this computer's player) stands nearest the middle.
	var mid := (party.size() - 1) * 0.5
	var places: Array = range(party.size())
	places.sort_custom(func(a: int, b: int) -> bool:
		return a < b if is_equal_approx(absf(a - mid), absf(b - mid)) else absf(a - mid) < absf(b - mid))
	for i in party.size():
		var aside: float = (places[i] - mid) * APART
		var spot := _at + right * aside - _toward * aside * aside * BOW
		_put_hero(i, _floor(spot), turn)
	_put_dust(right)


## The level's air for the camera, to drain of colour. Taken once the planet has been told that the watch holds (the
## first advance): before that it may still be the air of a station the finale had swallowed.
func _take_air() -> void:
	var env := _level.surroundings() if _level else null
	if env == null or camera.environment != null:
		return
	camera.environment = env.duplicate()
	camera.environment.adjustment_enabled = true
	_saturation = camera.environment.adjustment_saturation


func _put_hero(i: int, at: Vector3, turn: float) -> void:
	var who: Dictionary = party[i]
	var id := str(who.get("character", ""))
	var path := Models.path_of(id)
	var skin: SkinDef = who.get("skin")
	var model := Models.player(Palette.solid(Palette.PLAYER_BODY), Skins.neon(skin), path)
	if model == null:
		return
	Skins.paint(model, skin)
	var place := Node3D.new()
	add_child(place)
	place.position = at
	place.rotation.y = turn
	place.add_child(model)
	Models.set_ghost_presence(model, 1.0)
	Models.set_ghost_hand(model, 0.0)
	Accessories.dress(model, path).show_items(who.get("items", {}))
	heroes.append(model)
	var def: CharacterDef = Content.characters.get(id)
	if def and def.size != 1.0 and def.rig.is_empty():
		model.scale = Vector3.ONE * def.size
	var rest := Holding.new(model, def.rig if def else {}, i)
	_rests.append(rest)
	if rest.has_hands():
		place.rotation.y = turn + TURNED
	var stone := ShaderMaterial.new()
	stone.shader = load(STONE)
	# Over what glows of them as well.
	stone.render_priority = 8
	stone.set_shader_parameter("floor_y", at.y)
	_stones.append(stone)
	for mesh: Node in model.find_children("*", "GeometryInstance3D", true, false):
		if not mesh is GPUParticles3D and not mesh is CPUParticles3D:
			(mesh as GeometryInstance3D).material_overlay = stone
	_put_chain(rest.grip(), at)


## Out of what is stone, nothing burns or steams any more.
func _still(model: Node3D) -> void:
	for node: Node in model.find_children("*", "Node3D", true, false):
		if node is GPUParticles3D or node is CPUParticles3D or node is Light3D:
			(node as Node3D).visible = false


## A chain out of a pair of hands, drawn tight to what pulls; what is left of it behind the rear hand lies on the floor.
func _put_chain(grip: PackedVector3Array, feet: Vector3) -> void:
	var front := grip[0]
	var rear := grip[grip.size() - 1]
	if rear.dot(_toward) > front.dot(_toward):
		front = grip[grip.size() - 1]
		rear = grip[0]
	var right := _toward.cross(Vector3.UP).normalized()
	var links: Array[Transform3D] = []
	var data: Array[Color] = []
	# The tail: down from the rear hand and back along the floor.
	if grip.size() > 1:
		var down := Vector3(rear.x, feet.y + 0.05, rear.z) - _toward * 0.3 + right * 0.12
		var tail := Curve3D.new()
		tail.add_point(rear, Vector3.ZERO, -_pull * 0.3)
		tail.add_point(down, Vector3.UP * 0.55, -_toward * 0.3)
		tail.add_point(down - _toward * 1.3 + right * 0.45, _toward * 0.5 - right * 0.1)
		var length := tail.get_baked_length()
		for k in range(1, int(length / LINK_STEP)):
			_link(links, data, tail.sample_baked(k * LINK_STEP, true), tail.sample_baked((k + 1) * LINK_STEP, true),
					0.0, 1.0)
	# The taut length: from the rear hand through the front one and on, straight but for its own weight.
	var held := rear.distance_to(front)
	var way := (_pull * CHAIN_LONG + right * (rear - _at).dot(right) * FAN).normalized()
	var out := 0.0
	while out < CHAIN_LONG:
		var size := maxf(pow((out + 14.0) / LINK_NEAR, 0.85), 1.0)
		var next := out + LINK_STEP * size
		var from := _taut(rear, front, held, way, out)
		_link(links, data, from, _taut(rear, front, held, way, next), maxf(out - held, 0.0), size)
		out = next
	var link := TorusMesh.new()
	link.outer_radius = LINK_WIDE
	link.inner_radius = LINK_WIDE - LINK_IRON
	link.rings = 8
	link.ring_segments = 5
	var iron := ShaderMaterial.new()
	iron.shader = load(CHAIN)
	iron.set_shader_parameter("side", right)
	iron.set_shader_parameter("phase", _chains.size() * 2.3)
	link.material = iron
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = link
	many.instance_count = links.size()
	for k in links.size():
		many.set_instance_transform(k, links[k])
		many.set_instance_custom_data(k, data[k])
	var chain := MultiMeshInstance3D.new()
	chain.multimesh = many
	add_child(chain)
	_chains.append(iron)


## The point of a taut chain `out` metres along it from the rear hand, the front one `held` metres along, going `way`
## past it.
func _taut(rear: Vector3, front: Vector3, held: float, way: Vector3, out: float) -> Vector3:
	if out < held:
		return rear.lerp(front, out / held)
	var past := out - held
	return front + way * past + Vector3.DOWN * SAG * sin(PI * clampf(past / SAG_SPAN, 0.0, 1.0))


## One link between two points of a chain, `along` metres from the hands, `size` times the one in the hand. Each
## stands across the one before it.
func _link(links: Array[Transform3D], data: Array[Color], from: Vector3, to: Vector3, along: float, size: float) -> void:
	var ahead := (to - from).normalized()
	if ahead.length_squared() < 0.5:
		return
	var flat := ahead.cross(Vector3.UP).normalized()
	if flat.length_squared() < 0.5:
		flat = _toward.cross(Vector3.UP).normalized()
	# The torus lies in its own x-z: z runs along the chain.
	var across := flat if links.size() % 2 == 0 else flat.cross(ahead)
	var basis := Basis(across * size, ahead.cross(across) * size, ahead * LINK_LONG * size)
	links.append(Transform3D(basis, from))
	data.append(Color(along, size, 0.0, 0.0))


## Dust that sifts down over the row once they begin to turn.
func _put_dust(right: Vector3) -> void:
	var mote := QuadMesh.new()
	mote.size = Vector2(0.035, 0.035)
	var pale := StandardMaterial3D.new()
	pale.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pale.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pale.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	pale.albedo_color = Color(0.62, 0.57, 0.5, 0.45)
	mote.material = pale
	_dust = CPUParticles3D.new()
	_dust.mesh = mote
	_dust.amount = Graphics.particles(320)
	_dust.lifetime = 11.0
	_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_dust.emission_box_extents = Vector3(party.size() * APART * 0.5 + 3.0, 2.0, 3.5)
	_dust.direction = Vector3.DOWN
	_dust.spread = 35.0
	_dust.initial_velocity_min = 0.05
	_dust.initial_velocity_max = 0.22
	_dust.gravity = Vector3(0.0, -0.012, 0.0)
	_dust.scale_amount_min = 0.4
	_dust.scale_amount_max = 1.4
	_dust.emitting = false
	add_child(_dust)
	_dust.global_transform = Transform3D(Basis(right, Vector3.UP, right.cross(Vector3.UP)), _at + Vector3.UP * 2.8)


## The floor under a spot of the row.
func _floor(spot: Vector3) -> Vector3:
	var from := spot + Vector3.UP * 12.0
	var down := PhysicsRayQueryParameters3D.create(from, spot + Vector3.DOWN * 30.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(down) if is_inside_tree() else {}
	if not hit.is_empty():
		return hit.position
	return Vector3(spot.x, _level.height_at(spot.x, spot.z) if _level else spot.y, spot.z)


## Those who played are not seen beside those who are shown, nor is anything that hunted them.
func _hide_living() -> void:
	var world := _level.get_parent() as World if _level else null
	if world == null:
		return
	var out: Array[Node3D] = []
	for p: Player in world.players.values():
		if p.visual:
			out.append(p.visual)
	if world.enemy_view:
		out.append(world.enemy_view)
	for node in out:
		if node.visible:
			node.visible = false
			_hidden.append(node)


func _exit_tree() -> void:
	if _built and _settle.is_valid():
		_settle.call(-1.0)
	for node in _hidden:
		if is_instance_valid(node):
			node.visible = true
	_hidden.clear()
