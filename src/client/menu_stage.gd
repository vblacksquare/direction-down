class_name MenuStage
extends Node3D
## The 3D scene behind the main menu: the hero on a lit pedestal under the planet's sky at dusk. The hero
## can be turned (turn(), with inertia after release()) and looked at closer (zoom()), and shows its
## attacks (preview()). It lives in the main viewport, so it is only there while no match runs.

## Turned a little away from the camera: the model faces -Z and the camera stands at +Z.
const REST_YAW := PI - 0.45
## Radians per pixel dragged.
const TURN_SPEED := 0.009
const MAX_SPIN := 12.0
const DISTANCE := 5.6
const MIN_DISTANCE := 2.6
const MAX_DISTANCE := 6.4
const FOV := 30.0
const PEDESTAL_HEIGHT := 0.16
## How far the camera looks down: by itself, and on a whole party.
const TILT := 0.18
const PARTY_TILT := 0.44
## How far the camera wanders by itself and after the mouse, metres.
const BREATH := 0.035
const LOOK_AFTER := 0.09

## Seconds a thrown polearm is gone when the throw is shown off.
const THROW_AWAY := 0.4
## Seconds a ghost hand takes to bring it back.
const BRING_BACK := 1.1

var _thrown: Tween
var _throws := false
var _spear: Node3D  # on its way back
var _return: GhostReturn
var hero: Node3D
var _base: MeshInstance3D
var _offset := Vector2.ZERO
var _target_offset := Vector2.ZERO
var _high := 0.0
var _target_high := 0.0
var _ready_stance := false
var _brace := 0.0
## The colours the hero wears.
var skin: SkinDef
var _model_path := ""
var _character := ""  # whose model it is: its own animations play
var animator: PlayerAnimator
var rig: WalkerRig
var _rig_spec: Dictionary = {}  # CharacterDef.rig of the one that stands there
var _size := 1.0  # ... and its CharacterDef.size
var camera: Camera3D
var _pivot: Node3D
var _ring: MeshInstance3D
var _accent_light: OmniLight3D
var _sun: DirectionalLight3D
var _env: Environment
var _environment: WorldEnvironment
## A mod's camera for its own scene (menu.stage), else null.
var _camera_at: Variant = null
## Settings.graphics_revision the stage was last dressed for.
var _graphics_revision := -1
var _yaw := REST_YAW
var _spin := 0.0  # radians a second, left over from the last drag
var _held := false
## While true the hero turns itself back to face the camera and can't be turned.
var _facing := false
var _distance := DISTANCE
var _target_distance := DISTANCE
## How far to the right of the screen's centre the hero stands, metres.
var _shift := 0.0
var _target_shift := 0.0
## What is only scenery, far behind and in the air: a mod's own scene takes its place.
var _decor: Node3D
var _clock := 0.0
var _lean := Vector2.ZERO


func _ready() -> void:
	_build_world()
	_build_pedestal()
	_build_decor()
	_pivot = Node3D.new()
	_pivot.position.y = PEDESTAL_HEIGHT
	add_child(_pivot)
	# Every stage starts with the player's own choice: the menu's, and the lobby's.
	show_character(Net.arg("character"))
	camera = Camera3D.new()
	camera.fov = FOV
	camera.far = 400.0
	add_child(camera)
	camera.make_current()
	_place()


## The hero of this character (Content.character: "" or an unknown one is the first) on the pedestal: its model, its
## accent, the colours the player dressed it in and what it throws.
func show_character(id: String) -> void:
	var def := Content.character(id)
	if def == null:
		show_model(Models.PLAYER)
		return
	set_accent(def.color)
	show_model(Models.path_of(def.id), def.rig, def.id, def.size)
	dress(Achievements.skin_of(def.id))
	set_thrower(Abilities.owned(def.items).keys().any(func(ability: String) -> bool:
		var weapon := (Content.abilities[ability] as AbilityDef).weapon
		return weapon != null and weapon.kind == "throwing"))


## The hero in other colours, null for the usual ones.
func dress(wear: SkinDef) -> void:
	if wear == skin:
		return
	skin = wear
	var path := _model_path
	_model_path = ""
	if path != "":
		show_model(path, _rig_spec, _character, _size)


## Puts the character with this model (Models.path_of) on the pedestal. p_rig, p_size: its CharacterDef.rig and .size;
## character: its id.
func show_model(path: String, p_rig: Dictionary = {}, character: String = "", p_size: float = 1.0) -> void:
	if path == _model_path and character == _character:
		return
	_model_path = path
	_character = character
	_rig_spec = p_rig
	_size = p_size
	if _thrown:
		_thrown.kill()
	_drop_spear()
	if is_instance_valid(_return):
		_return.queue_free()
	if hero:
		hero.queue_free()
	animator = null
	rig = null
	var made := make_hero(path, p_rig, character, _size, skin)
	if made.is_empty():
		hero = null
		return
	hero = made.node
	animator = made.animator
	rig = made.rig
	_pivot.add_child(hero)
	Models.set_ghost_presence(hero, 1.0)
	if rig:
		rig.idles = true
		rig.probe = _pedestal_under
		rig.arrive()


## A hero's body dressed as a stage shows it, not yet in the tree: {"node", "animator": PlayerAnimator or null,
## "rig": WalkerRig or null}, {} without a model.
static func make_hero(path: String, p_rig: Dictionary, character: String, p_size: float, wear: SkinDef) -> Dictionary:
	var node := Models.player(Palette.solid(Palette.PLAYER_BODY), Skins.neon(wear), path)
	if node == null:
		return {}
	Skins.paint(node, wear)
	if Accessories.showing_all():
		var skeletons := node.find_children("*", "Skeleton3D", true, false)
		if not skeletons.is_empty():
			Accessories.attach(skeletons[0], path)
	var anim := Models.animation_player(node)
	var moves := PlayerAnimator.new(anim, character) if anim else null
	var walks := WalkerRig.make(node, p_rig)
	if walks == null:  # a rig draws itself as big as it is
		node.scale *= p_size
	return {"node": node, "animator": moves, "rig": walks}


func _process(delta: float) -> void:
	if _graphics_revision != Settings.graphics_revision:
		_apply_graphics()
	if _facing:
		_yaw = lerp_angle(_yaw, REST_YAW, 1.0 - exp(-delta * 7.0))
	elif _held:
		_spin *= exp(-delta * 12.0)  # a pause before letting go leaves no spin
	else:
		_yaw += _spin * delta
		_spin *= exp(-delta * 3.5)
	# With motion in menus off, the camera is where it goes at once and nothing spins on.
	var ease_by := 1.0 - exp(-delta * 6.0) if Settings.values.menu_motion else 1.0
	if not Settings.values.menu_motion:
		_spin = 0.0
	_distance = lerpf(_distance, _target_distance, ease_by)
	_shift = lerpf(_shift, _target_shift, ease_by)
	var party_ease := 1.0 - exp(-delta * 3.0) if Settings.values.menu_motion else 1.0
	_offset = _offset.lerp(_target_offset, party_ease)
	_high = lerpf(_high, _target_high, party_ease)
	_brace = lerpf(_brace, 1.0 if _ready_stance else 0.0, ease_by)
	_breathe(delta)
	_place()
	if animator:
		animator.update(delta, _pivot.global_position, -_pivot.global_basis.z, true)
	if rig:
		var up := _pivot.global_basis.y
		rig.braced = _brace
		rig.update(delta, _pivot.global_position + up * SurfaceWalk.RIDE * _size, up, -_pivot.global_basis.z, true, _size)
	if is_instance_valid(_return) and not _return.is_queued_for_deletion() and _return.advance(delta):
		_return.queue_free()


## Drags the hero round by this many pixels in `delta` seconds.
func turn(pixels: float, delta: float = 0.016) -> void:
	if _facing:
		return
	_held = true
	var by := pixels * TURN_SPEED
	_yaw += by
	_spin = clampf(lerpf(_spin, by / maxf(delta, 0.004), 0.5), -MAX_SPIN, MAX_SPIN)


## The drag is over. `keep_spin`: the hero turns on for a moment.
func release(keep_spin: bool = true) -> void:
	_held = false
	if not keep_spin:
		_spin = 0.0


## Closer (positive steps) or farther.
func zoom(steps: float) -> void:
	_target_distance = clampf(_target_distance - steps * 0.45, MIN_DISTANCE, MAX_DISTANCE)


func reset_view() -> void:
	_target_distance = DISTANCE
	_spin = 0.0
	_yaw = REST_YAW


## Turns the hero to the camera and keeps it there (true), or lets it be turned again.
func face_camera(on: bool) -> void:
	_facing = on
	_held = false
	_spin = 0.0
	if on:
		_target_distance = DISTANCE


## Where the camera of the lobby's framing stands and how it is turned (from DISTANCE on, before the offset).
static func view_eye(distance: float, high: float) -> Vector3:
	var look := Vector3(0.0, 1.02 + PEDESTAL_HEIGHT * 0.5, 0.0)
	return look + Vector3(0.0, lerpf(TILT, PARTY_TILT, high), 1.0).normalized() * distance


static func view_basis(high: float) -> Basis:
	return Basis.looking_at(-Vector3(0.0, lerpf(TILT, PARTY_TILT, high), 1.0))


## The lobby's framing: the camera so far off, the picture moved by `offset` metres (right and up are negative and
## positive), `high` 0..1 how much it looks down. All of it is eased; with motion in menus off it is there at once.
func frame_party(distance: float, offset: Vector2, high: float) -> void:
	_target_distance = distance
	_target_offset = offset
	_target_high = high


func unframe() -> void:
	frame_party(DISTANCE, Vector2.ZERO, 0.0)


## Ready for the run: the hero takes its fighting stance (CharacterDef.stance), a walker braces low.
func stance(on: bool) -> void:
	_ready_stance = on
	hold_stance(animator, _character, on)


## Whether the hero was last told to stand ready.
func stands_ready() -> bool:
	return _ready_stance


static func hold_stance(moves: PlayerAnimator, character: String, on: bool) -> void:
	if moves == null:
		return
	var def: CharacterDef = Content.characters.get(character)
	var how: Dictionary = def.stance if def else {}
	moves.hold_pose(str(how.get("clip", "crouch")) if on else "", float(how.get("at", -1.0)), str(how.get("then", "")))


## The pedestal's ring: 0 barely there, 1 lit as usual, more for a flare.
func light_ring(lit: float) -> void:
	var glow := _ring.material_override as ShaderMaterial
	if glow:
		light_glow(glow, _accent_light.light_color, lit)


## A ring of this colour lit this much: below 1 it goes dark, not only dull.
static func light_glow(glow: ShaderMaterial, color: Color, lit: float) -> void:
	glow.set_shader_parameter("albedo", color.darkened(0.8 * (1.0 - clampf(lit, 0.0, 1.0))))
	glow.set_shader_parameter("emission_energy", 2.5 * lit)


## The pedestal as broad as it is alone (1), or drawn in to make room beside it.
func pedestal_width(share: float) -> void:
	_ring.scale = Vector3(share, 1.0, share)
	_base.scale = Vector3(share, 1.0, share)


func pedestal_share() -> float:
	return _ring.scale.x


## Over the head of the hero that stands there, in global space.
func hero_top() -> Vector3:
	var tall := 1.45 if rig else 1.9
	return global_position + Vector3.UP * (PEDESTAL_HEIGHT + tall * _size)


func yaw() -> float:
	return _yaw


## Moves the hero this many metres to the right of the screen's centre.
func set_shift(metres: float, at_once: bool = false) -> void:
	_target_shift = metres
	if at_once:
		_shift = metres


## What a rig's feet feel here: the flat of the pedestal.
func _pedestal_under(from: Vector3, to: Vector3) -> Dictionary:
	var top := _pivot.global_position.y
	if from.y < top or to.y > top or is_equal_approx(from.y, to.y):
		return {}
	return {"position": from.lerp(to, (from.y - top) / (from.y - to.y)), "normal": Vector3.UP}


## Plays an attack: "attack", "heavy", "throw" or "cast" (AbilityDef.preview). ability: the one shown off, for a character
## with a rig and for an ability with an animation of its own.
func preview(what: String, ability: String = "") -> void:
	if rig:
		if what == "heavy":
			rig.slam(ability)
			rig.spin_for = 1.4 if ability != "" else 0.0
		else:
			rig.fire(ability, 1.6 if what == "cast" else 1.0, WalkerRig.SWAP_TIME)
		return
	if animator == null:
		return
	var def: AbilityDef = Content.abilities.get(ability)
	if def and def.animation != "" and animator.play_action(def.animation):
		return
	match what:
		"attack":
			animator.attack(false)
		"heavy":
			animator.attack(true)
		"throw":
			_throw_and_draw()
		"cast":
			animator.cast()


## The character throws things: a bundle hangs at the waist, empty while the only one is in the hand.
func set_thrower(on: bool) -> void:
	_throws = on
	if animator:
		animator.set_stock(0 if on else -1)


## The polearm goes off out of the picture, a ghost hand brings it back to the waist and the hero takes it out again.
func _throw_and_draw() -> void:
	if _thrown and _thrown.is_running() or not animator.throw_weapon():
		return
	_thrown = create_tween()
	_thrown.tween_interval(ThrowLayer.RELEASE)
	_thrown.tween_callback(animator.set_empty.bind(true))
	_thrown.tween_interval(THROW_AWAY)
	_thrown.tween_callback(_bring_back)
	_thrown.tween_interval(BRING_BACK)
	_thrown.tween_callback(func() -> void:
		_drop_spear()
		animator.set_stock(1)
		animator.draw_weapon(ThrowLayer.DRAW_TIME))
	_thrown.tween_interval(ThrowLayer.DRAW_TIME)
	_thrown.tween_callback(func() -> void:
		animator.set_empty(false)
		set_thrower(_throws))


func _bring_back() -> void:
	_spear = Models.polearm(hero)
	if _spear == null:
		return
	add_child(_spear)
	var ahead := -_pivot.global_basis.z
	_spear.global_transform = Transform3D(ThrownView.facing(ahead), _pivot.global_position + ahead * 9.0 + Vector3.UP * 1.5)
	_return = GhostReturn.new(hero, _spear, BRING_BACK, func() -> Transform3D: return _pivot.global_transform,
		animator.shoulder_height, animator.stow_pose)
	add_child(_return)


func _drop_spear() -> void:
	if is_instance_valid(_spear):
		_spear.queue_free()
	_spear = null


## The pedestal's ring and the light behind the hero take the character's colour.
func set_accent(color: Color) -> void:
	_ring.material_override = Palette.glow(color, 2.5).duplicate()
	_accent_light.light_color = color


func _place() -> void:
	_pivot.rotation.y = _yaw
	if _camera_at != null:
		camera.transform = _camera_at
		return
	# From afar the whole figure is in the frame; up close the camera rises to the chest and the face.
	var near := inverse_lerp(DISTANCE, MIN_DISTANCE, minf(_distance, DISTANCE))
	var look := Vector3(0.0, lerpf(1.02, 1.42, near) + PEDESTAL_HEIGHT * 0.5, 0.0)
	# A party is looked down on a little, so that its back rows show over the front one.
	var tilt := lerpf(TILT, PARTY_TILT, _high)
	camera.position = look + Vector3(0.0, tilt, 1.0).normalized() * _distance + Vector3(_lean.x, _lean.y, 0.0)
	camera.look_at(look)
	# Shifts the picture without turning the camera; closer up the same share of the screen.
	camera.h_offset = -_shift * _distance / DISTANCE + _offset.x
	camera.v_offset = _offset.y


func _build_world() -> void:
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(0.8, 0.88, 1.0)
	sun.light_energy = 1.5
	sun.rotation = Vector3(deg_to_rad(-38.0), deg_to_rad(38.0), 0.0)
	_sun = sun
	add_child(sun)
	# From behind, so the silhouette gets an edge in the character's colour.
	_accent_light = OmniLight3D.new()
	_accent_light.position = Vector3(-1.6, 2.3, -1.8)
	_accent_light.omni_range = 6.0
	_accent_light.light_energy = 3.0
	add_child(_accent_light)

	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = preload("res://src/client/sky.gdshader")
	sky_mat.set_shader_parameter("zenith_color", Color(0.035, 0.05, 0.12))
	sky_mat.set_shader_parameter("horizon_color", Color(0.13, 0.17, 0.3))
	sky_mat.set_shader_parameter("ground_color", Color(0.03, 0.04, 0.08))
	sky_mat.set_shader_parameter("cloud_color", Color(0.12, 0.15, 0.26))
	sky_mat.set_shader_parameter("sun_dir", Vector3(0.85, 0.35, -0.25).normalized())
	sky_mat.set_shader_parameter("planet_dir", Vector3(0.12, 0.13, -1.0).normalized())
	sky_mat.set_shader_parameter("planet_radius", 0.2)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.5, 0.72)
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	_env = env
	env.glow_intensity = 0.7
	env.glow_hdr_threshold = 1.1
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.1, 0.13, 0.24)
	env.fog_density = 1.0
	env.fog_depth_begin = 9.0
	env.fog_depth_end = 60.0
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	_environment = we
	add_child(we)


## A mod's background (hook "menu.stage"): `scene` stands in place of the game's sky, lights and ground; `hero`: whether
## the hero stays in it, without the pedestal; `camera`: where it is seen from, null for the usual place.
func replace_scene(scene: Node3D, hero_stays: bool, camera_at: Variant = null) -> void:
	for child in get_children():
		if child is MeshInstance3D or child is Light3D:
			(child as Node3D).visible = false
	if _environment:
		remove_child(_environment)
		_environment.queue_free()
		_environment = null
		_env = null
	_pivot.visible = hero_stays
	_decor.visible = false
	_camera_at = camera_at if camera_at is Transform3D else null
	add_child(scene)
	_place()


## The camera is never quite still: it sways a little by itself and leans after the mouse.
func _breathe(delta: float) -> void:
	var to := Vector2.ZERO
	if UiMotion.enabled():
		_clock += delta
		var view := get_viewport().get_visible_rect().size
		var mouse := Vector2.ZERO
		if view.x > 0.0 and view.y > 0.0:
			mouse = (get_viewport().get_mouse_position() / view - Vector2(0.5, 0.5)).clamp(-Vector2(0.5, 0.5),
				Vector2(0.5, 0.5))
		to = Vector2(sin(_clock * 0.21), sin(_clock * 0.33)) * BREATH + Vector2(mouse.x, -mouse.y * 0.5) * LOOK_AFTER * 2.0
	_lean = _lean.lerp(to, 1.0 - exp(-delta * 2.5))
	if _decor:
		var motes := _decor.get_node("Motes") as CPUParticles3D
		motes.speed_scale = 1.0 if Settings.values.menu_motion else 0.0


## Far ruins standing in the haze, and pale motes drifting up past the pedestal.
func _build_decor() -> void:
	_decor = Node3D.new()
	_decor.name = "Decor"
	add_child(_decor)
	var stone := Palette.level(Color(0.028, 0.036, 0.07))
	var rng := RandomNumberGenerator.new()
	rng.seed = 2512
	# A broken ring, half sunk, off behind the hero's shoulder.
	var ring := TorusMesh.new()
	ring.inner_radius = 6.2
	ring.outer_radius = 7.0
	ring.rings = 48
	ring.ring_segments = 8
	var arch := _scenery(ring, stone, Vector3(9.0, -1.2, -34.0))
	arch.rotation = Vector3(deg_to_rad(90.0), deg_to_rad(-24.0), deg_to_rad(9.0))
	# Leaning stones at several depths, none behind the hero itself.
	for i in 26:
		var side := 1.0 if i % 2 == 0 else -1.0
		var far := rng.randf_range(22.0, 50.0)
		var height := rng.randf_range(0.6, 2.6) * (1.7 if i % 9 == 0 and far > 34.0 else 1.0)
		var block := BoxMesh.new()
		block.size = Vector3(rng.randf_range(0.35, 1.1), height, rng.randf_range(0.3, 0.9))
		var at := Vector3(side * rng.randf_range(3.5, 5.0 + far * 0.55), height * 0.38, -far)
		var rock := _scenery(block, stone, at)
		rock.rotation = Vector3(rng.randf_range(-0.14, 0.14), rng.randf_range(0.0, TAU), rng.randf_range(-0.28, 0.28))
	_decor.add_child(_motes())


func _scenery(mesh: Mesh, material: Material, at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_decor.add_child(mi)
	return mi


func _motes() -> CPUParticles3D:
	var dot := GradientTexture2D.new()
	dot.width = 32
	dot.height = 32
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(1.0, 0.5)
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	dot.gradient = fade
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	glow.vertex_color_use_as_albedo = true
	glow.albedo_texture = dot
	var quad := QuadMesh.new()
	quad.size = Vector2(0.05, 0.05)
	quad.material = glow
	var motes := CPUParticles3D.new()
	motes.name = "Motes"
	motes.mesh = quad
	motes.amount = 110
	motes.lifetime = 14.0
	motes.preprocess = 14.0  # the air is full from the first frame
	motes.fixed_fps = 30
	motes.position = Vector3(0.0, 1.6, -4.0)
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	motes.emission_box_extents = Vector3(9.0, 2.2, 6.0)
	motes.direction = Vector3(0.3, 1.0, 0.0)
	motes.spread = 35.0
	motes.gravity = Vector3.ZERO
	motes.initial_velocity_min = 0.03
	motes.initial_velocity_max = 0.14
	motes.scale_amount_min = 0.35
	motes.scale_amount_max = 1.3
	motes.color = Color(0.55, 0.82, 1.0, 0.55)
	var life := Gradient.new()
	life.offsets = PackedFloat32Array([0.0, 0.2, 0.75, 1.0])
	life.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0)])
	motes.color_ramp = life
	return motes


func _apply_graphics() -> void:
	_graphics_revision = Settings.graphics_revision
	if _env == null:
		return
	_env.glow_enabled = bool(Settings.values.bloom)
	Graphics.apply_sun(_sun, 20.0, DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS)


func _build_pedestal() -> void:
	var ground := PlaneMesh.new()
	ground.size = Vector2(400.0, 400.0)
	_mesh(ground, Palette.level(Color(0.07, 0.09, 0.14)), 0.0)
	var base := CylinderMesh.new()
	base.top_radius = 0.95
	base.bottom_radius = 1.08
	base.height = PEDESTAL_HEIGHT
	base.radial_segments = 64
	_base = _mesh(base, Palette.level(Color(0.13, 0.15, 0.21)), PEDESTAL_HEIGHT * 0.5)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.9
	ring.outer_radius = 0.93
	ring.rings = 64
	_ring = _mesh(ring, Palette.glow(Palette.PLAYER_NEON, 2.5), PEDESTAL_HEIGHT)


func _mesh(mesh: Mesh, material: Material, y: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position.y = y
	add_child(mi)
	return mi
