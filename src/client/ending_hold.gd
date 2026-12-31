class_name EndingHold
extends Node3D
## Client, looks only: those who stayed to hold (EndingScreen). At the edge of the station they stand in a row, the
## chains in their hands, seen from behind against what pulls; the camera draws back and rises, very slowly; the colour
## goes out of them until they are stone like those who held before, and dust settles on them. Where they stand, which
## way they face and what grows quiet as they turn to stone is the planet's to say (hook "ending.hold").

const STONE := "res://src/client/ending_hold.gdshader"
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
## middle of one to the middle of the next.
const LINK_WIDE := 0.12
const LINK_IRON := 0.046
const LINK_LONG := 1.7
const LINK_STEP := 0.29
## On their feet, leaning back against the pull, the head up, both hands before them on the chain.
const HOLD := {"height": 0.9, "bones": {
	"spine": Vector3(0.0, 0.99, 0.1), "chest": Vector3(0.0, 0.98, 0.18), "neck": Vector3(0.0, 0.97, -0.22),
	"head": Vector3(0.0, 0.98, -0.2),
	"thigh.L": Vector3(-0.11, -0.9, -0.42), "shin.L": Vector3(-0.03, -0.99, 0.12),
	"thigh.R": Vector3(0.13, -0.96, 0.24), "shin.R": Vector3(0.02, -0.94, 0.34),
	"upper_arm.L": Vector3(-0.1, -0.82, -0.56), "forearm.L": Vector3(0.3, -0.2, -0.93), "hand.L": Vector3(0.2, -0.3, -0.93),
	"upper_arm.R": Vector3(0.18, -0.9, -0.38), "forearm.R": Vector3(-0.28, -0.25, -0.93), "hand.R": Vector3(-0.2, -0.3, -0.93)},
	"weapon": {"at": Vector3(-0.66, 0.04, 0.1), "yaw": 0.15}}
## The mage holds hanging a little over the floor, as she does everything.
const HOLD_RUDA := {"height": 1.12, "clip": "hover", "bones": {
	"neck": Vector3(0.0, 0.98, -0.18), "head": Vector3(0.0, 0.98, -0.18),
	"upper_arm.L": Vector3(-0.2, -0.82, -0.53), "forearm.L": Vector3(0.3, -0.2, -0.93), "hand.L": Vector3(0.2, -0.3, -0.93),
	"upper_arm.R": Vector3(0.2, -0.82, -0.53), "forearm.R": Vector3(-0.3, -0.2, -0.93), "hand.R": Vector3(-0.2, -0.3, -0.93),
	"thigh.L": Vector3(-0.03, -0.99, -0.12), "shin.L": Vector3(0.0, -0.96, 0.28),
	"thigh.R": Vector3(0.03, -0.93, -0.36), "shin.R": Vector3(0.0, -0.85, 0.53)},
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

	## Where the hands are, or the front of a body without any.
	func grip() -> Vector3:
		if _skeleton:
			var left := _skeleton.find_bone("hand.L")
			var right := _skeleton.find_bone("hand.R")
			if left >= 0 and right >= 0:
				var at := _skeleton.get_bone_global_pose(left).origin.lerp(_skeleton.get_bone_global_pose(right).origin, 0.5)
				return _skeleton.global_transform * at
		var place := (model.get_parent() as Node3D).global_transform
		return place.origin - place.basis.z * 0.9 + Vector3.UP * 0.7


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
var _edge := 4.0
## func(quiet: float): 0 as it starts, 1 once all is quiet, below 0 once the picture is gone.
var _settle := Callable()
var _rests: Array[Holding] = []
var _stones: Array[ShaderMaterial] = []
var _chains: Array[MultiMeshInstance3D] = []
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
	_edge = float(ctx.edge)
	_settle = ctx.settle


## Looked at from now on.
func open() -> void:
	_build()
	_hide_living()
	camera.make_current()
	advance(0.0, 0.0)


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
		if taken > 0.6:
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
	var env := _level.surroundings() if _level else null
	if env:
		camera.environment = env.duplicate()
		camera.environment.adjustment_enabled = true
		_saturation = camera.environment.adjustment_saturation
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
	var stone := ShaderMaterial.new()
	stone.shader = load(STONE)
	# Over what glows of them as well.
	stone.render_priority = 8
	stone.set_shader_parameter("floor_y", at.y)
	_stones.append(stone)
	for mesh: Node in model.find_children("*", "GeometryInstance3D", true, false):
		if not mesh is GPUParticles3D and not mesh is CPUParticles3D:
			(mesh as GeometryInstance3D).material_overlay = stone
	_put_chain(rest.grip(), at, stone)


## Out of what is stone, nothing burns or steams any more.
func _still(model: Node3D) -> void:
	for node: Node in model.find_children("*", "Node3D", true, false):
		if node is GPUParticles3D or node is CPUParticles3D or node is Light3D:
			(node as Node3D).visible = false


## A chain from a pair of hands to the edge and over it, taut, out towards what pulls: the chains fan apart as they go.
func _put_chain(grip: Vector3, feet: Vector3, stone: ShaderMaterial) -> void:
	var right := _toward.cross(Vector3.UP).normalized()
	var off := right * (grip - _at).dot(right)
	var brink := feet + right * (grip - feet).dot(right) + _toward * _edge + Vector3.UP * 0.28
	var way := Curve3D.new()
	way.add_point(grip, Vector3.ZERO, _toward * 0.8 + Vector3.DOWN * 0.35)
	way.add_point(brink, -_toward * 1.0 + Vector3.UP * 0.16, _toward * 1.6 + Vector3.DOWN * 0.12)
	way.add_point(brink + _toward * 16.0 + off * 0.9 + Vector3.DOWN * 0.9, -_toward * 6.0 + Vector3.UP * 0.1, _toward * 14.0 + Vector3.DOWN * 0.2)
	# Further out what pulls has lifted them: they run up and away to it.
	way.add_point(brink + _toward * 70.0 + off * 3.4 + Vector3.UP * 1.5, -_toward * 18.0 + Vector3.DOWN * 2.0,
		_toward * 40.0 + Vector3.UP * 5.0)
	way.add_point(brink + _toward * 210.0 + off * 7.0 + Vector3.UP * 34.0, -_toward * 45.0 + Vector3.DOWN * 10.0)
	var link := TorusMesh.new()
	link.outer_radius = LINK_WIDE
	link.inner_radius = LINK_WIDE - LINK_IRON
	link.rings = 8
	link.ring_segments = 5
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.24, 0.23, 0.22)
	iron.metallic = 0.6
	iron.roughness = 0.4
	link.material = iron
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = link
	var length := way.get_baked_length()
	many.instance_count = int(length / LINK_STEP)
	for k in many.instance_count:
		var from := way.sample_baked(k * LINK_STEP, true)
		var to := way.sample_baked(minf((k + 1) * LINK_STEP, length), true)
		var ahead := (to - from).normalized()
		var flat := ahead.cross(Vector3.UP).normalized()
		if flat.length_squared() < 0.5:
			flat = right
		var up := flat.cross(ahead)
		# Each link stands across the one before it. The torus lies in its own x-z: z runs along the chain.
		var across := flat if k % 2 == 0 else up
		var basis := Basis(across, ahead.cross(across), ahead * LINK_LONG)
		many.set_instance_transform(k, Transform3D(basis, from))
	var chain := MultiMeshInstance3D.new()
	chain.multimesh = many
	chain.material_overlay = stone
	add_child(chain)
	_chains.append(chain)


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
