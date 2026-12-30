extends Node3D
## What the mage leaves in the air behind her: embers torn from the smouldering hem, two ribbons of heat behind the tips of
## her cloak when she is fast, the thin shell of the field that slows shots down, and a sigil that bursts under her as she leaves the ground. It stays with her figure
## (CharacterDef.aura). Clients only.

const RudaFx := preload("ruda_fx.gd")
const RudaFarewell := preload("ruda_farewell.gd")
const TRAIL := preload("ruda_trail.gdshader")
const SPARKS := preload("ruda_sparks.gdshader")
const FIELD := preload("ruda_field.gdshader")

## The last bones of her cloak, and how far beyond their joint it ends, metres. A ribbon starts from each.
const HEM: Array[String] = ["cloak_out_3.R", "cloak_out_3.L", "cloak_in_3.R", "cloak_in_3.L"]
const TIP := Vector3(0.0, 0.16, 0.0)
## Points of a ribbon and seconds between them.
const POINTS := 12
const STEP := 0.020
## Embers in the air at once, how many a second she loses hanging still and at full speed, and how many as she lifts off.
const MOST := 90
const STILL := 5.0
const FLYING := 52.0
const LIFT := 26
## m/s: from the first on the ribbons show, at the second they are whole.
const SLOW := 3.0
const FAST := 6.0
## ... and they go out as she drops, at this m/s whole and at that gone: behind a falling body they stand up past her head.
const SINKS := Vector2(2.0, 6.0)
## She takes off when she climbs this fast, m/s, after so many seconds on the ground or this close to it, metres; and
## seconds until that is shown again.
const CLIMBS := 2.0
const LOW := 0.5
const STOOD := 0.25
const LIFT_EVERY := 1.0

var _player: Player
var _hem: Array[Node3D] = []
var _past: Array = []  # of each ribbon: [time, place] of every frame, the oldest first
var _time := 0.0
var _at := Vector3.INF
var _speed := Vector3.ZERO
var _shows := 0.0
var _owed := 0.0
var _next := 0
var _stood := 0.0
var _lifted := -INF
var _ribbons: MeshInstance3D
var _look: ShaderMaterial
var _sparks: MultiMesh
var _sparks_look: ShaderMaterial
var _field: MeshInstance3D
var _field_look: ShaderMaterial
var _wide := 0.0


static func play(parent: Node3D, args: Dictionary) -> Node:
	var wake := new()
	wake._player = args.get("player")
	parent.add_child(wake)
	if args.has("warmup"):
		# Nobody to follow: the ribbons, the embers and the field are only drawn, so that the renderer makes ready for them.
		wake._ribbons.visible = true
		wake._field.top_level = false
		wake._field.position = Vector3.ZERO
		wake._field.visible = true
		for embers: Node3D in wake.find_children("*", "MultiMeshInstance3D", false, false):
			embers.top_level = false  # drawn where the warm-up looks
			embers.position = Vector3.ZERO
		wake.set_process(false)
	elif wake._player:
		var farewell := RudaFarewell.new()
		farewell.name = "RudaFarewell"
		farewell.player = wake._player
		parent.add_child(farewell)
	return wake


func _ready() -> void:
	var skeletons := get_parent().find_children("*", "Skeleton3D", true, false)
	for bone in HEM:
		if not skeletons.is_empty() and (skeletons[0] as Skeleton3D).find_bone(bone) >= 0:
			var at := BoneAttachment3D.new()
			at.bone_name = bone
			skeletons[0].add_child(at)
			_hem.append(at)
	_look = ShaderMaterial.new()
	_look.shader = TRAIL
	_look.set_shader_parameter("noise", RudaFx.NOISE)
	_look.set_shader_parameter("count", POINTS)
	_look.set_shader_parameter("ribbons", float(HEM.size()))
	_look.set_shader_parameter("wide", 0.017)
	_ribbons = RudaFx.part(self, RudaFx.strips_mesh(HEM.size(), 24), _look)
	_ribbons.custom_aabb = AABB(-Vector3.ONE * 6.0, Vector3.ONE * 12.0)
	_ribbons.visible = false
	for bone in HEM:
		_past.append([])
	_sparks = MultiMesh.new()
	_sparks.transform_format = MultiMesh.TRANSFORM_3D
	_sparks.use_custom_data = true
	_sparks.mesh = RudaFx.card_mesh()
	_sparks.instance_count = MOST
	for i in MOST:
		_sparks.set_instance_custom_data(i, Color(-1000.0, 0.0, 0.0, 0.0))
	_sparks_look = ShaderMaterial.new()
	_sparks_look.shader = SPARKS
	_sparks_look.set_shader_parameter("noise", RudaFx.NOISE)
	var drawn := MultiMeshInstance3D.new()
	drawn.multimesh = _sparks
	drawn.material_override = _sparks_look
	drawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	drawn.top_level = true  # they stay where they came off
	drawn.custom_aabb = AABB(-Vector3.ONE * 4000.0, Vector3.ONE * 8000.0)
	add_child(drawn)
	_field_look = ShaderMaterial.new()
	_field_look.shader = FIELD
	_field_look.set_shader_parameter("noise", RudaFx.NOISE)
	GroundBlend.register(_field_look)
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	_field = RudaFx.part(self, ball, _field_look)
	_field.top_level = true  # neither turned nor made bigger by her figure
	_field.visible = false


func _process(delta: float) -> void:
	if not is_instance_valid(_player) or _hem.size() < HEM.size() or delta <= 0.0:
		return
	if _player.world and _player.world.paused:
		return
	_time += delta
	var at := global_position
	if _at == Vector3.INF or at.distance_to(_at) > 6.0:
		_at = at  # she has just come, or was put somewhere else
		_past = _past.map(func(_old: Array) -> Array: return [])
	_speed = _speed.lerp((at - _at) / delta, 1.0 - exp(-delta * 14.0))
	_at = at
	var here := _player.alive and is_visible_in_tree()
	_shed(delta, here)
	_draw_ribbons(delta, here)
	_lift_off(delta, here)
	_draw_field(delta, here)
	_look.set_shader_parameter("time", _time)
	_sparks_look.set_shader_parameter("time", _time)


## Embers come off the hem, more of them the faster she is.
func _shed(delta: float, here: bool) -> void:
	var share := float(Settings.values.effects_intensity) * EffectLoad.level * Graphics.particles(100) / 100.0
	var speed := clampf(_speed.length() / FAST, 0.0, 1.0)
	_owed = minf(_owed + delta * lerpf(STILL, FLYING, speed * speed) * share, 6.0) if here else 0.0
	while _owed >= 1.0:
		_owed -= 1.0
		var bone: Node3D = _hem[randi() % _hem.size()]
		spark(bone.global_transform * (TIP * randf_range(0.2, 1.0)),
			_speed * randf_range(0.1, 0.45) + Vector3(randf_range(-0.5, 0.5), randf_range(-0.4, 0.5), randf_range(-0.5, 0.5)))


## One ember from this point, flying at this speed (world).
func spark(at: Vector3, speed: Vector3) -> void:
	_sparks.set_instance_transform(_next, Transform3D(speed, Vector3.UP, Vector3.BACK, at))
	_sparks.set_instance_custom_data(_next, Color(_time, randf(), randf(), randf()))
	_next = (_next + 1) % MOST


## The ribbons run through where the tips of the cloak have been.
func _draw_ribbons(delta: float, here: bool) -> void:
	var goal := smoothstep(SLOW, FAST, _speed.length()) if here and not bool(_player.motor["grounded"]) else 0.0
	goal *= 1.0 - smoothstep(SINKS.x, SINKS.y, -_speed.y)
	_shows = move_toward(_shows, goal, delta * (4.0 if goal > _shows else 2.5))
	_ribbons.visible = _shows > 0.01
	var points := PackedVector3Array()
	for i in HEM.size():
		var past: Array = _past[i]
		past.append([_time, _hem[i].global_transform * TIP])
		while past.size() > 2 and float(past[1][0]) < _time - STEP * POINTS:
			past.pop_front()
		if not _ribbons.visible:
			continue
		var k := past.size() - 1
		var ribbon := PackedVector3Array()
		for n in POINTS:
			var when := _time - STEP * n
			while k > 0 and float(past[k - 1][0]) > when:
				k -= 1
			var newer: Array = past[k]
			var older: Array = past[maxi(k - 1, 0)]
			var gap := float(newer[0]) - float(older[0])
			ribbon.append((older[1] as Vector3).lerp(newer[1], clampf((when - float(older[0])) / gap, 0.0, 1.0) if gap > 0.0 else 1.0))
		ribbon.reverse()
		points.append_array(ribbon)
	if _ribbons.visible:
		_look.set_shader_parameter("points", points)
		_look.set_shader_parameter("strength", _shows * float(Settings.values.effects_intensity))


## The field as wide as the server counts it; it opens and closes softly.
func _draw_field(delta: float, here: bool) -> void:
	var goal := float(_player.stats.get(ProjectileWorld.FIELD, 0.0)) if here else 0.0
	_wide = lerpf(_wide, goal, 1.0 - exp(-delta * 4.0))
	_field.visible = _wide > 0.1
	if _field.visible:
		var up := _player.middle() - _player.position
		_field.global_transform = Transform3D(Basis().scaled(Vector3.ONE * _wide), global_position + up)
		_field_look.set_shader_parameter("time", _time)
		_field_look.set_shader_parameter("strength", float(Settings.values.effects_intensity))


## A sigil bursts under her as she leaves the ground, and throws up sparks. She may only have hung close above it.
func _lift_off(delta: float, here: bool) -> void:
	if _player.world == null or _player.world.fx_root() == null:
		return
	var ground := _player.world.level.height_at(global_position.x, global_position.z) if _player.world.level else -INF
	if _speed.y < CLIMBS:
		_stood = _stood + delta if bool(_player.motor["grounded"]) or absf(global_position.y - ground) < LOW else 0.0
		return
	var stood := _stood
	_stood = 0.0
	if not here or stood < STOOD or _time - _lifted < LIFT_EVERY:
		return
	_lifted = _time
	var from := global_position
	if absf(from.y - ground) < LOW * 3.0:
		from.y = ground
	Fx.play("ruda_lift", _player.world.fx_root(), {"position": from})
	var share := float(Settings.values.effects_intensity) * Graphics.particles(100) / 100.0
	for i in roundi(LIFT * share):
		var turn := randf() * TAU
		var way := Vector3(cos(turn), 0.0, sin(turn))
		spark(from + way * randf_range(0.15, 0.7) + Vector3.UP * 0.1, way * randf_range(0.6, 3.4) + Vector3.UP * randf_range(1.5, 6.5))


## The sigil she pushes herself off from.
static func lift(parent: Node3D, args: Dictionary) -> Node:
	var root := Node3D.new()
	parent.add_child(root)
	root.position = args.position
	var sigil := RudaFx.sigil(root, 1.0, Color(0.95, 0.10, 0.0), Color(2.6, 0.85, 0.05))
	var look := sigil.material_override as ShaderMaterial
	var lamp := RudaFx.lamp(root, Color(1.0, 0.45, 0.14), 4.5)
	lamp.position.y = 0.4
	var tw := root.create_tween()
	tw.tween_method(func(k: float) -> void:
		var out := 1.0 - pow(1.0 - k, 3.0)
		sigil.transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5).scaled(Vector3.ONE * lerpf(0.7, 2.0, out)), Vector3.UP * lerpf(0.1, 0.55, out))
		look.set_shader_parameter("drawn", minf(0.4 + k * 3.0, 1.0))
		look.set_shader_parameter("turn", 1.6 * out)
		look.set_shader_parameter("strength", 1.9 * (1.0 - smoothstep(0.2, 1.0, k)))
		lamp.light_energy = 2.6 * (1.0 - k) * Access.flash(), 0.0, 1.0, 0.55)
	tw.tween_callback(root.queue_free)
	return root
