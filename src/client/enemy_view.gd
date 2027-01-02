# gdlint: disable=max-file-lines, max-public-methods
class_name EnemyView
extends Node3D
## Client side of EnemyWorld: decodes snapshots and draws every enemy of a type
## with one MultiMesh (one draw call per type), moving smoothly between two snapshots.

const FLASH_TIME := 0.08

## Extrapolate this far past the last update when the next one is late.
const MAX_OVERSHOOT := 1.25
## The same for one whose updates are this many seconds apart or more (_most).
const SPARSE_STEP := 0.12
const SPARSE_OVERSHOOT := 2.0
## How fast a boss comes to a size it is told of: this share of what is left, a second.
const GROWS := 3.0
## Longest time one step is spread over.
const MAX_STEP_TIME := 0.25
## Ground speed (m/s) that starts the walk cycle and the one below which it stops.
const WALK_SPEED := 0.6
const STOP_SPEED := 0.3
## A model with its own run clip runs above this many times the speed its walk was made for.
const RUN_FROM := 1.6
## A flyer climbing or sinking faster than this (m/s) plays fly_up or fly_down.
const FLY_CLIMB_FROM := 0.4
## Positions are quantized, so the measured speed is smoothed over about this long.
const SPEED_SMOOTHING := 0.2
## A reaction (react()) waits this long for the enemy to stand still.
const REACT_WAIT := 3.0
## Cross-fade between two clips of an animated enemy.
const FADE_TIME := 0.15
## ... and for one worn down (EnemyDef.bearings), whose stance is far from where its attacks start and end.
const BEARING_FADE := 0.4
## A blow this heavy (jolt()'s power) makes a model with a "stagger" clip reel, no more often than every STAGGER_REST
## seconds, and only if it is standing within STAGGER_WAIT of it: a walking body would slide.
const STAGGER_FROM := 1.5
const STAGGER_REST := 6.0
const STAGGER_WAIT := 0.5
## Climbers: how high above the ground under them counts as being on a wall, and how fast they turn onto
## it and back (1 / seconds).
const ON_WALL := 0.1
const TILT_RATE := 12.0


## A heavy blow (jolt()): the body freezes and shudders for JOLT_HOLD seconds, then is thrown over away from
## the blow and swings back upright. JOLT_PUSH metres and JOLT_TILT radians at power 1.
const JOLT_HOLD := 0.07
const JOLT_TIME := 0.42
const JOLT_PUSH := 0.3
const JOLT_TILT := 0.5
## A flinch (flinch()) is a jolt without the freeze; a new one as strong waits this long into the last.
const FLINCH_REST := 0.12

## What the camera does not see is neither drawn nor animated: a MultiMesh is culled as one, so every body left in it
## costs its triangles. Kept all the same: whatever stands this near the camera (its shadow may fall in sight), and
## this many metres past the edges of the picture, more for a big body.
const KEEP_NEAR := 9.0
## Metres round the local player whose enemies' backs are gathered (backs()): far more than a body and a back reach.
const BACKS_AROUND := 16.0
const KEEP_MARGIN := 3.0
## ... and a little more the further off it is (metres a metre): the camera may still turn within the frame.
const TURN_MARGIN := 0.12
## Beyond this an animation is stepped every other frame.
const SLOW_FROM := 35.0
## Camera3D.get_frustum(): the planes of its left, top, right and bottom sides.
const SIDE_PLANES: Array[int] = [2, 3, 4, 5]
## EnemyDef.charge: how long the light takes to sink after a blow, and to go out in one that has died, seconds.
const CHARGE_FADE := 0.7
const CHARGE_DIES := 4.0
## More enemies than this (and until there are fewer than HORDE_LEAVE) are a horde: those with nothing going on are drawn
## by EnemyHordeView, whose movement costs no script time, and what asks for the few near a point goes by EnemyCells.
## Up to here every enemy is animated and placed here every frame.
const HORDE_FROM := 600
const HORDE_LEAVE := 450
## Within this of the camera (metres) an enemy of a horde under an effect is drawn here, pulsing and with its flames.
const HORDE_EFFECTS := 25.0
## In a horde, an enemy further than this from the camera and heard of seldom (this long between two words of it,
## seconds) is carried on along its way till the next word of it, at most this long.
const CARRY_FROM := 25.0
const CARRY_AFTER := 0.3
const CARRY_MOST := 3.0
## In a horde, how long (seconds) a struck enemy stays among those worth a bar (notable()), and at most how many do.
const STRUCK_TIME := 3.0
const STRUCK_MOST := 24
## Seconds a boss lies when its death has played, before it burns away: where it fell the ship comes down.
const BOSS_LIES := 1.0


## Playback state of one animated enemy.
class Pose:
	var gen := -1
	var clip: EnemyAnim.Clip
	var time := 0.0
	var attack := 0  # the server's attack counter last seen
	var from := 0.0  # texture frame the cross-fade starts from
	var fade := 1.0
	var fade_time := 0.15
	var bearing := 1  # EnemyDef.bearings
	var stagger_rest := 0.0
	var hurt := false  # hit since the last frame: the hurt clip starts
	var reaction: EnemyAnim.Clip  # the hurt clip being played, plays to its end
	var wanted := ""  # a state to react with when it can
	var wanted_time := 0.0
	var data := Color()  # the instance data last worked out


## slot -> [gen, type, position, yaw, health, from position, from yaw, start time, duration, tick,
## attack counter, speed, elite (EliteDef.table() index + 1, 0 for none), own size, own time]
## Enemies are updated at different rates, so each one moves from where it is drawn now to its
## newest position over the time between its last two updates.
var cur: Dictionary = {}
## Those that lie stretched out (lay), and bosses on their way to another size: slot -> [generation, size].
var _laid: Dictionary[int, LaidBody] = {}
var _grown: Dictionary = {}
## The newest server tick an enemy packet came from, and when it came.
var _newest_tick := 0
var _newest_at := 0.0
var _poses: Dictionary = {}  # slot -> Pose
## Telegraphed attacks being animated, and arriving or dead figures.
var casts := EnemyCasts.new()
## slot -> the last entry of cur the server dropped from it.
var _gone: Dictionary = {}
## slot -> [generation, 1 with the players or 2 a faction, owner's peer id, players' attacks pass over it], of the
## enemies that took a side (World._s_sides).
var sides: Dictionary = {}
## slot -> generation of an enemy known to be dead that the snapshots still carry: not drawn any more.
var _dead: Dictionary = {}
## Per type: the baked animation, null for a static model.
var _anims: Array[EnemyAnim] = []
var _level: Level
## Offset of a part of the alive mask (EnemyCodec) -> the tick of the newest one heard.
var _mask_ticks := {}
var _paused := false
var _visuals := true
var _defs: Array[EnemyDef] = []
## Elite modifiers: a record carries an index in this list + 1.
var _elites: Array[EliteDef] = []
## What the elites in the picture wear (EliteFeatures), and the materials their colours are set on.
var _features: EliteFeatures
var _elite_materials: Array[ShaderMaterial] = []
var _layers: Array[MultiMeshInstance3D] = []
## The same for the dead bodies burning away (EnemyBurn).
var _burn_layers: Array[MultiMeshInstance3D] = []
## Per type: uniform scale fitting the mesh to the definition's height, and how far its origin sits
## above the enemy's feet (models stand on their origin, the fallback prism is centred).
var _scales: PackedFloat32Array = []
var _lifts: PackedFloat32Array = []
## Per type: the colour its instances take when nothing tints them. The type's own colour for models
## drawn in the game's body and neon materials; white for creatures painted in their own colours (stone,
## chitin, fire), which the instance colour would otherwise dye.
var _base_colors: PackedColorArray = []
var _marked: Array = []
## The outline shader's own colour.
const OUTLINE_INK := Color(0.02, 0.012, 0.02)
## Per type: the model has a run of its own. Asked once: EnemyAnim.has_own() goes through all the clips.
var _runs: Array[bool] = []
var _flash: Dictionary = {}  # slot -> seconds left
var _flash_colors: Dictionary = {}  # slot -> what it last flashed with
## Per type: walks up walls (EnemyDef.climbs). Per climbing enemy: its pitch now, radians (+ nose up).
var _climbs: Array[bool] = []
var _tilts: Dictionary = {}  # slot -> float
## Enemies that are ground for climbers (all but flyers) by 1 m cell, Vector2i -> slots; built once a frame,
## when a climber is first found up off the level.
var _bodies: Dictionary = {}
var _bodies_frame := -1
## Backs as a floor for the predicted player, from where the enemies are drawn; built once a frame when
## first asked for (backs()).
var _backs := BackField.new()
var _backs_frame := -1
var _effects: Dictionary = {}  # slot -> [gen, effect index, burns, PackedByteArray of effect index, stacks, ...]
var _full_health: Dictionary = {}  # slot -> [gen, full health]
## The enemies drawn burning in the last frame, for Flames: [transform of the feet, radius, height, slot,
## colour of the flames] each.
var burning: Array = []
## The same of those under an effect with coils, for Coils: ... colour, stacks].
var coiled: Array = []
## Per type: how much of a body is taken for its reach when it is asked whether the camera sees it.
var _reaches: PackedFloat32Array = []
var _giants: PackedFloat32Array = []  # half a giant's width (GiantClearing), 0 for the rest
var _frame := 0
var _jolts: Dictionary = {}  # slot -> [gen, seconds since the blow, direction, power]
## Types whose animation is not loaded yet, type -> EnemyAnim: the bosses of other planets. It is tens of megabytes a
## boss, and most matches never see them; until then their materials hold _no_frames.
var _unloaded: Dictionary = {}
var _no_frames: ImageTexture
## Of those, the ones being unpacked on a worker thread, type -> {"task", "out": [Image]}.
var _loading: Dictionary = {}
var _holds: Dictionary = {}  # slot -> seconds its animation still stands (hit stop)
## A horde (HORDE_FROM): who draws those with nothing going on (null without visuals), whether there is one, the slots
## drawn here all the same, where everyone is, and a bit per slot with an entry in cur.
var _horde: EnemyHordeView
var _crowded := false
var _busy: Dictionary = {}  # slot -> true
var _cells := EnemyCells.new()
var _present := PackedByteArray()
## slot -> the newest position heard of, of one carried on (cur[slot][2] is ahead of it).
var _told: Dictionary = {}
## In a horde: the slots of its elites, and slot -> when it was last struck.
var _elite_slots: Dictionary = {}
var _struck: Dictionary = {}
## Per type: may be drawn by EnemyHordeView; whether it flies; and its run clip, null for none.
var _steadies: Array[bool] = []
var _flies: Array[bool] = []
var _run_clips: Array = []
## The size and time dials the horde was last drawn with.
var _dials := Vector2.ZERO
var _eye := Vector3.ZERO  # the camera's place last frame
var _seeing := false  # there was a camera
## The hero the camera looks at (watch()): his middle, null for none, and how many times an ordinary one he is.
var _watched: Variant = null
var _watched_size := 1.0
## Metres from the camera: an enemy further than this and its own size does not hide him.
var _veil_reach := 0.0
## The enemies coming into the world now (EnemyAppear), and how their bodies are drawn meanwhile.
var appearances := EnemyAppearView.new()
## What bodies wear (World.set_look), null outside a World.
var looks: Looks
## Types with a view of their own (EnemyDef.view), null while there is none; and what looks add beside the instances,
## null until a body wears one.
var _own: EnemyNodes
var _worn: EnemyLooks

static var _shader: Shader
## How far an ally's colour goes towards the players' neon.
const ALLY_TINT := 0.45
## How far behind an elite its contour stands, of the model's width, and up to what share of its height less.
const ELITE_BACK := 0.38
const ELITE_RISE := 0.35


## Settings.graphics_revision the layers were last dressed for.
var _graphics_revision := -1


## Whom the camera looks at from now on: enemies between it and him are drawn see-through (EnemyVeil). middle: a
## Vector3, or null to draw every enemy whole.
func watch(middle: Variant, size := 1.0) -> void:
	_watched = middle
	_watched_size = size


## Not one enemy of the last level is left: the packets to come tell of those of the new one.
func level_changed(level: Level) -> void:
	_level = level
	_set_crowded(false)
	for of_slot: Dictionary in [cur, _gone, _dead, _poses, _effects, _full_health, _flash, _tilts, _jolts, sides]:
		of_slot.clear()
	appearances.reset()
	if _own:
		_own.clear()
	if _worn:
		_worn.clear()
	LookView.forget()
	# Behind the loading screen.
	for type: int in _unloaded.keys():
		if comes_to(_defs[type], PlanetDef.current):
			_load_animation(type)


## Whether an enemy may come on a level of `planet`: anything but a boss that waits on another planet (a mini-boss comes
## like the rest). A planet that names no boss has those no planet names; a boss that names its planets ("planets") comes
## to those alone.
static func comes_to(def: EnemyDef, planet: PlanetDef) -> bool:
	if def.bought():
		return true
	var only: Array = def.boss.get("planets", [])
	if not only.is_empty():
		return planet != null and (planet.id in only or def.id in planet.bosses)
	if planet and not planet.bosses.is_empty():
		return def.id in planet.bosses
	for other: PlanetDef in Content.planets.values():
		if def.id in other.bosses:
			return false
	return true


## The animations not loaded yet that a level of `planet` brings.
func waiting_for(planet: PlanetDef) -> Array[EnemyAnim]:
	var out: Array[EnemyAnim] = []
	for type: int in _unloaded:
		if comes_to(_defs[type], planet):
			out.append(_unloaded[type])
	return out


## Loads the animation of an enemy the level did not expect: a boss called from another planet. It is unpacked on a
## worker thread and put to use a moment later (_process); till then that enemy is not drawn. Its arrival takes longer.
func need(def_id: String) -> void:
	for type: int in _unloaded.keys():
		if _defs[type].id == def_id:
			_load_later(type)


func _load_later(type: int) -> void:
	if _loading.has(type):
		return
	var anim: EnemyAnim = _unloaded[type]
	var out: Array = [null]
	_loading[type] = {"out": out, "task": WorkerThreadPool.add_task(func() -> void: out[0] = Models.vat_image(anim),
		false, "boss animation")}


## What the worker threads have unpacked, made a texture of and put into the materials.
func _take_loaded() -> void:
	for type: int in _loading.keys():
		if WorkerThreadPool.is_task_completed(_loading[type].task):
			_load_animation(type)


## Now, waiting for the thread if one is at it: behind a loading screen.
func _load_animation(type: int) -> void:
	var anim: EnemyAnim = _unloaded[type]
	_unloaded.erase(type)
	if _loading.has(type):
		var work: Dictionary = _loading[type]
		_loading.erase(type)
		WorkerThreadPool.wait_for_task_completion(work.task)
		if work.out[0]:
			Models.prepared_vat[anim.data_path] = ImageTexture.create_from_image(work.out[0])
	var texture := Models.vat_texture(anim)
	if texture == null:
		return
	for layer: MultiMeshInstance3D in [_layers[type], _burn_layers[type]]:
		var materials: Array = [layer.get_meta("ink")]
		for surface in layer.multimesh.mesh.get_surface_count():
			materials.append(layer.multimesh.mesh.surface_get_material(surface))
		for material: Variant in materials:
			if material is ShaderMaterial and (material as ShaderMaterial).get_shader_parameter("vat_texture") == _no_frames:
				(material as ShaderMaterial).set_shader_parameter("vat_texture", texture)


## Left while at work: the threads are waited for.
func _exit_tree() -> void:
	for work: Dictionary in _loading.values():
		WorkerThreadPool.wait_for_task_completion(work.task)
	_loading.clear()


## The shader of the bodies, made once.
static func _body_shader() -> Shader:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = """
shader_type spatial;
#include "res://src/client/toon_light.gdshaderinc"
#include "res://src/client/vat.gdshaderinc"
#include "res://src/client/elite_glow.gdshaderinc"
// Cel lit like the rest of the game, with a rim in the light's colour so the dark bodies keep an edge.
// Kept low on purpose: hundreds of enemies on screen must not wash the picture out with bloom.
// Hit flash passes a colour above 1.0, so it still stands out.
uniform float albedo = 0.25;
uniform float glow = 0.35;
uniform bool use_vat = false;
void vertex() {
	elite_kind = int(INSTANCE_CUSTOM.a + 0.5);
	if (use_vat) {
		vec3 position;
		vec3 normal;
		vec3 outline_normal;
		vec4 frames = INSTANCE_CUSTOM;
		vec4 back = vec4(0.0);
		if (horde) {
			horde_sample(INSTANCE_CUSTOM, frames, back);
		}
		vat_sample(UV.x, frames, position, normal, outline_normal);
		if (horde) {
			position = horde_place(position, back, MODEL_MATRIX);
			normal = horde_turn(normal, back, MODEL_MATRIX);
		}
		VERTEX = position;
		NORMAL = normal;
	}
}
void fragment() {
	ALBEDO = COLOR.rgb * albedo;
	EMISSION = COLOR.rgb * glow;
	if (elite_kind > 0) {
		// An elite glows in its colour, most along the edges.
		float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		EMISSION += elite_colors[elite_kind].rgb * (0.17 + 1.4 * edge * edge);
	}
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
"""
	return _shader


## A body or neon material as the enemies are drawn with, for whoever shows one outside a match (the journal).
static func body_material(albedo: float, glow: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = _body_shader()
	mat.set_shader_parameter("albedo", albedo)
	mat.set_shader_parameter("glow", glow)
	mat.set_shader_parameter("rim_light", 0.35)
	return mat


## `rest`, if given, is awaited between one type's layers and the next's and may let a frame be drawn: then this has
## to be awaited too (a level loading behind the screen).
func setup(with_visuals: bool, level: Level, rest: Callable = Callable()) -> void:
	_level = level
	_visuals = with_visuals
	_defs = EnemyWorld.type_table()
	_elites = EliteDef.table()
	LookView.forget()  # another match may come with other looks
	for def in _defs:
		_climbs.append(def.climbs)
	if not _visuals:
		return
	_body_shader()
	# Models: dark body that only hints at the type colour, and bright "neon" parts.
	var body := _material(0.06, 0.03)
	var neon := _material(0.3, 1.0)
	var plain := _material(0.25, 0.35)
	for def in _defs:
		if rest.is_valid():
			await rest.call()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true  # the animation frames and the elite index
		var mmi := MultiMeshInstance3D.new()
		var model := Models.mesh(def.model, true) if not def.model.is_empty() else null
		var anim := EnemyAnim.of(def.model) if model else null
		var later := anim != null and not comes_to(def, PlanetDef.current) and FileAccess.file_exists(anim.data_path)
		if later and _no_frames == null:
			_no_frames = ImageTexture.create_from_image(Image.create_empty(1, 1, false, Image.FORMAT_RGBAH))
		var texture: ImageTexture = _no_frames if later else (Models.vat_texture(anim) if anim else null)
		if later:
			_unloaded[_layers.size()] = anim
		if texture == null:
			anim = null
		_anims.append(anim)
		_runs.append(anim != null and anim.has_own("run"))
		if model:
			if anim:
				var outline := Palette.animated_outline()
				Models.set_vat(outline, anim, texture)
				_set_elite(outline, model.get_aabb())
				mmi.material_overlay = outline
				var own_body := _material(0.06, 0.03)
				var own_neon := _material(0.3, 1.0)
				own_body.set_shader_parameter("use_vat", true)
				own_neon.set_shader_parameter("use_vat", true)
				_set_elite_colors(own_body)
				_set_elite_colors(own_neon)
				mm.mesh = Models.animated(model, anim, texture, own_body, own_neon)
			else:
				mm.mesh = Models.with_materials(Models.with_outline_normals(model), body, neon)
				mmi.material_overlay = _set_elite(Palette.outline(true).duplicate(), model.get_aabb())
			_scales.append(def.height / maxf(model.get_aabb().end.y, 0.01))
			_lifts.append(0.0)
			_base_colors.append(Color.WHITE if Models.has_own_colors(model) else def.color)
		else:
			mm.mesh = _mesh_for(def)
			mmi.material_override = plain
			mmi.material_overlay = _set_elite(Palette.outline(false).duplicate(), mm.mesh.get_aabb())
			_scales.append(1.0)
			_lifts.append(def.height * 0.5)
			_base_colors.append(def.color)
		mmi.set_meta("ink", mmi.material_overlay)
		mm.instance_count = 64
		mm.visible_instance_count = 0
		mmi.multimesh = mm
		add_child(mmi)
		_layers.append(mmi)
		_reaches.append(maxf(def.radius, def.height))
		var burn := EnemyBurn.layer(mmi, def.height)
		burn.set_meta("ink", burn.material_overlay)
		_giants.append(0.0 if def.view.is_valid() else GiantClearing.half_width(model, def.height))
		if _giants[-1] > 0.0:
			GiantClearing.dress(burn, def, _scales[-1])
		add_child(burn)
		_burn_layers.append(burn)
		var forming := appearances.add_layer(_layers.size() - 1, def, anim, mmi)
		if forming:
			add_child(forming)
		if def.view.is_valid():
			if _own == null:
				_own = EnemyNodes.new()
				add_child(_own)
			_own.add_type(_layers.size() - 1, def)
		_steadies.append(anim != null and def.bearings.is_empty() and def.charge.is_empty() and not def.view.is_valid())
		_flies.append(def.fly_height > 0.0)
		_run_clips.append(anim.clip("run") if anim and anim.has_own("run") else null)
	if rest.is_valid():
		await rest.call()
	_horde = EnemyHordeView.new()
	add_child(_horde)
	_features = EliteFeatures.new(get_parent())
	add_child(_features)


## The ink outline round every enemy, as the graphics settings have it; or, for who needs them told from the
## land (Settings.enemy_outline), a wide line in the danger colour.
func apply_graphics() -> void:
	_graphics_revision = Settings.graphics_revision
	_marked = _mark()
	for mat in _elite_materials:
		_set_elite_colors(mat)
	if _features:
		_features.clear()
	var bright: bool = Settings.values.enemy_outline
	var forming: Array[MultiMeshInstance3D] = []
	forming.assign(appearances.layers.values())
	for layer: MultiMeshInstance3D in _layers + _burn_layers + forming:
		var ink := layer.get_meta("ink") as ShaderMaterial
		if layer in _layers and ink:
			ink.set_shader_parameter("color", Palette.DANGER if bright else OUTLINE_INK)
			ink.set_shader_parameter("width", 5.0 if bright else 3.6)
			ink.set_shader_parameter("far_width", 3.0 if bright else 1.4)
		layer.material_overlay = ink if Settings.values.outlines or bright else null
	if _horde:
		_horde.apply_graphics(Settings.values.outlines or bright)


## What the outlines were last set up for.
func _mark() -> Array:
	return [Settings.values.enemy_outline, Palette.DANGER, Settings.values.colorblind]


func _material(albedo: float, glow: float) -> ShaderMaterial:
	var mat := body_material(albedo, glow)
	_set_elite_colors(mat)
	return mat


## `box`: of the model the outline goes round.
func _set_elite(mat: ShaderMaterial, box: AABB) -> ShaderMaterial:
	mat.set_shader_parameter("use_elite", true)
	mat.set_shader_parameter("elite_back", maxf(box.size.x, box.size.z) * ELITE_BACK)
	mat.set_shader_parameter("elite_rise", box.size.y * ELITE_RISE)
	_set_elite_colors(mat)
	return mat


func _set_elite_colors(mat: ShaderMaterial) -> void:
	var colors := PackedColorArray()
	colors.resize(EliteDef.MAX + 1)
	for k in _elites.size():
		colors[k + 1] = Access.color(_elites[k].color, _elites[k].blind_colors)
	mat.set_shader_parameter("elite_colors", colors)
	if mat not in _elite_materials:
		_elite_materials.append(mat)


func types() -> Array[EnemyDef]:
	return _defs


## How much bigger than its body an enemy with this elite index is drawn: only a modifier without a size range of its
## own is, the others are as big as their record says (_size).
func _elite_scale(elite: int) -> float:
	if elite <= 0 or elite > _elites.size() or _elites[elite - 1].sized():
		return 1.0
	return _elites[elite - 1].scale


## The server tells something of an elite (EnemyWorld.tell_elite).
func elite_told(slot: int, gen: int, what: String, value: Variant) -> void:
	wake(slot)
	if _features:
		_features.told(slot, gen, what, value)


## The node the elite in `slot` wears, null for none.
func elite_feature(slot: int) -> Node3D:
	return _features.worn_by(slot) if _features else null


## The server says that an enemy has fallen and lies stretched out, or that it stands again (EnemyWorld.lay):
## ["laid", slot, generation] and, lying, [from, to, thickness].
func lay(told: Array) -> void:
	if told.size() < 6:
		if _laid.has(told[1]) and _laid[told[1]].gen == int(told[2]):
			_laid.erase(told[1])
		return
	_laid[told[1]] = LaidBody.new(told[2], told[3], told[4], told[5])


## The body of the enemy in a slot while it lies stretched out, null while it stands.
func lying(slot: int) -> LaidBody:
	if _laid.is_empty() or not _laid.has(slot):
		return null
	var c: Variant = cur.get(slot)
	return _laid[slot] if c != null and c[0] == _laid[slot].gen else null


## EnemyBody.along for the enemy in a slot as it is drawn: standing at `feet`, `size` times as big as its type, or lying.
func _along_ray(slot: int, from: Vector3, dir: Vector3, far: float, feet: Vector3, size: float, wide: float = 0.0) -> float:
	var body := lying(slot)
	if body:
		return body.along(from, dir, far, wide)
	var def := _defs[cur[slot][1]]
	return EnemyBody.along(from, dir, far, feet, def.height * size, def.radius * size, wide)


## How many times as big as its type the body of an entry of `cur` is (EnemyWorld.scale_of): what is hit. An elite is
## drawn bigger still (_drawn_scale).
static func _size(c: Array) -> float:
	return (float(c[13]) if c.size() > 13 else 1.0) * Dials.of("enemy_size")


## How fast its time runs next to the match's.
static func _time_rate(c: Array) -> float:
	return (float(c[14]) if c.size() > 14 else 1.0) * Dials.of("enemy_time")


func _drawn_scale(c: Array) -> float:
	return _elite_scale(c[12]) * _size(c)


## The first enemy drawn on the way from `from` to `to`, if it is an elite: {"type", "elite", "slot"}, else {}.
func elite_at(from: Vector3, to: Vector3) -> Dictionary:
	var best := from.distance_to(to)
	var dir := from.direction_to(to)
	var now := Time.get_ticks_msec() / 1000.0
	var out := {}
	var slots: Variant = cur
	if _crowded:
		# Asked every frame: in a horde the bodies on the way are looked at only if an elite of it is there at all.
		var there := false
		for slot: int in _elite_slots:
			var c: Array = cur[slot]
			var size := _drawn_scale(c)
			if c[1] < _defs.size() and EnemyBody.along(from, dir, best, _along(c, _progress(c, now)),
					_defs[c[1]].height * size, _defs[c[1]].radius * size) >= 0.0:
				there = true
				break
		if not there:
			return out
		slots = _cells.along(from, to)
	for slot: int in slots:
		var c: Array = cur[slot]
		if c[1] >= _defs.size() or (not sides.is_empty() and spared(slot)):
			continue
		var def := _defs[c[1]]
		var size := _drawn_scale(c)
		var t := EnemyBody.along(from, dir, best, _along(c, _progress(c, now)), def.height * size,
			def.radius * size)
		if t >= 0.0:
			best = t
			out = {"type": c[1], "elite": c[12], "slot": slot} if c[12] > 0 else {}
	return out


## [slot, generation, side, owner, spared] of enemies that took a side, or gave it up (side 0).
func set_sides(records: Array) -> void:
	for r: Array in records:
		wake(int(r[0]))
		if int(r[2]) == 0:
			sides.erase(int(r[0]))
		else:
			sides[int(r[0])] = [int(r[1]), int(r[2]), int(r[3]), bool(r[4])]


func _side_record(slot: int) -> Variant:
	var s: Variant = sides.get(slot)
	var c: Variant = cur.get(slot)
	return s if s != null and c != null and s[0] == c[0] else null


## The side (EnemySides) of the enemy in `slot`.
func side_of(slot: int) -> int:
	var s: Variant = _side_record(slot) if not sides.is_empty() else null
	return EnemySides.HOSTILE if s == null else int(s[1])


## Whether the enemy in `slot` fights for the players: not for another team than this player's.
func is_ally(slot: int) -> bool:
	var s: Variant = _side_record(slot) if not sides.is_empty() else null
	return s != null and s[1] == EnemySides.PLAYERS and _team_stand(s[2]) >= 0


## Whether the players' attacks, aim and marks pass over it: an ally of one's own team, or any with friendly fire off.
func spared(slot: int) -> bool:
	var s: Variant = _side_record(slot) if not sides.is_empty() else null
	if s == null or s[1] != EnemySides.PLAYERS:
		return false
	var stand := _team_stand(s[2])
	return stand > 0 or (stand == 0 and s[3])


## How the team of an ally's owner stands to this player's: 1 the same, -1 another, 0 no teams to tell.
func _team_stand(owner_id: int) -> int:
	var world := get_parent() as World
	if owner_id == 0 or world == null or not world.teams.active:
		return 0
	var mine := world.teams.team_of(multiplayer.get_unique_id())
	var theirs := world.teams.team_of(owner_id)
	return 0 if mine == "" or theirs == "" else 1 if mine == theirs else -1


## The peer id of the player an ally belongs to, 0 for none.
func owner_peer(slot: int) -> int:
	var s: Variant = _side_record(slot) if not sides.is_empty() else null
	return 0 if s == null else int(s[2])


## Bosses that have been told a new size come to it over about a second.
func _grow(delta: float) -> void:
	for slot: int in _grown.keys():
		var c: Variant = cur.get(slot)
		var goal := float(_grown[slot][1])
		if c == null or c[0] != _grown[slot][0]:
			_grown.erase(slot)
			continue
		wake(slot)
		c[13] = lerpf(c[13], goal, 1.0 - exp(-GROWS * delta))
		if absf(float(c[13]) - goal) < 0.001:
			c[13] = goal
			_grown.erase(slot)


## The enemy of this generation left its slot: so does its side.
func _forget_side(slot: int, gen: int) -> void:
	if sides.has(slot) and sides[slot][0] == gen:
		sides.erase(slot)


## One enemy packet (see EnemyCodec). Packets may arrive late, out of order or not at all.
func push(b: PackedByteArray, tick: int, now: float) -> void:
	var t := Perf.begin()
	var packet := EnemyCodec.decode(_level, b)
	appearances.heard(now)
	if tick > _newest_tick:
		_newest_tick = tick
		_newest_at = now
	var part: int = packet.mask_from
	if packet.has_mask and tick > _mask_ticks.get(part, -1):
		_mask_ticks[part] = tick
		var mask: PackedByteArray = packet.mask
		# The slots this part speaks of; the last one also of every slot past the mask.
		var first := part * 8
		var past: int = (part + mask.size()) * 8 if part + mask.size() < packet.mask_size else 0x7FFFFFFF
		var slots: Array = _missing(part, mask, past == 0x7FFFFFFF) if _crowded else cur.keys()
		for slot: int in slots:
			if slot >= first and slot < past and cur[slot][9] < tick \
					and ((slot >> 3) - part >= mask.size() or not mask[(slot >> 3) - part] & (1 << (slot & 7))):
				_gone[slot] = cur[slot]
				_forget_side(slot, cur[slot][0])
				_left(slot)
				cur.erase(slot)
				_dead.erase(slot)
	for r: Array in packet.records:
		var slot: int = r[0]
		var old: Variant = cur.get(slot)
		if old == null:
			if tick >= _mask_ticks.get((slot >> 3) / EnemyCodec.MASK_CHUNK * EnemyCodec.MASK_CHUNK, -1):
				_tilts.erase(slot)
				cur[slot] = [r[1], r[2], r[3], r[4], r[5], r[3], r[4], now, 1.0 / 30.0, tick, r[6], 0.0, r[7], r[8], r[9]]
				_entered(slot)
				_fresh(r, now)
		elif tick > old[9]:
			if old[0] != r[1]:
				_gone[slot] = old
				_forget_side(slot, old[0])
				_dead.erase(slot)
				_left(slot)
				cur[slot] = [r[1], r[2], r[3], r[4], r[5], r[3], r[4], now, 1.0 / 30.0, tick, r[6], 0.0, r[7], r[8], r[9]]
				_entered(slot)
				_fresh(r, now)
				continue
			if r[6] != old[10] and _visuals:
				_attack_sound(r[2], r[3])
			_go_on(slot, old, [r[1], r[2], r[3], r[4], r[5]], r[6], [r[7], r[8], r[9]], tick, now)
	# Moves: only of what there is a record of; the rest of it stays as that record said.
	for m: Array in packet.moves:
		var slot: int = m[0]
		var old: Variant = cur.get(slot)
		if old != null and old[0] & 7 == m[1] and tick > old[9]:
			_go_on(slot, old, [old[0], old[1], m[2], m[3], old[4]], old[10], [old[12], old[13], old[14]], tick, now)
	Perf.end("enemy_decode", t)


## The enemy in `slot`, drawn so far by `old`, goes on to what is now heard of it: `head` is [generation, type,
## position, yaw, health], `body` [elite, size, time].
func _go_on(slot: int, old: Array, head: Array, attacks: int, body: Array, tick: int, now: float) -> void:
	var a := _progress(old, now)
	var from: Vector3 = _along(old, a)
	var from_yaw := lerp_angle(old[6], old[3], a)
	var elapsed := (tick - int(old[9])) * NetConst.PHYS_DT
	var duration := clampf(elapsed, 1.0 / 30.0, MAX_STEP_TIME)
	var type: int = head[1]
	var heard: Vector3 = head[2]
	var last: Vector3 = old[2]
	var goal := heard
	if _crowded:
		last = _told.get(slot, last)
		_told.erase(slot)
		# Heard of seldom and far off: on it goes, as far again by the next word of it as it came since the last.
		if elapsed > CARRY_AFTER and _eye.distance_squared_to(heard) > CARRY_FROM * CARRY_FROM:
			duration = minf(elapsed, CARRY_MOST)
			goal = heard + Vector3(heard.x - last.x, 0.0, heard.z - last.z) * (duration / elapsed)
			_told[slot] = heard
	# A boss grows before one's eyes, not by steps (_grow).
	if type < _defs.size() and not _defs[type].boss.is_empty() and body[1] != old[13]:
		_grown[slot] = [head[0], body[1]]
		body[1] = old[13]
	var moved := heard - last
	# A climber on a wall walks up and down it.
	var climbs: bool = type < _climbs.size() and _climbs[type]
	var step := moved.length() if climbs else Vector2(moved.x, moved.z).length()
	var speed := lerpf(old[11], step / elapsed, 1.0 - exp(-elapsed / SPEED_SMOOTHING))
	cur[slot] = [head[0], type, goal, head[3], head[4], from, from_yaw, now, duration, tick, attacks, speed, body[0],
		body[1], body[2]]
	if _crowded:
		_moved_in_horde(slot, old, cur[slot], now)


## A record heard of for the first time: if the server says it has only just spawned, it comes into the world here.
func _fresh(r: Array, now: float) -> void:
	var type: int = r[2]
	if not r[10] or not _visuals or type >= _anims.size():
		return
	var at: Vector3 = r[3]
	var parent := get_parent()
	var root: Node3D = (parent as World).fx_root() if parent is World and (parent as World).fx_root() else self
	appearances.begin(r[0], r[1], type, _defs[type], _anims[type], at,
		_elite_scale(r[7]) * r[8] * Dials.of("enemy_size"), root, now,
		_level != null and _level.layout != null and absf(at.y - _level.layout.terrain_at(at.x, at.z)) > 0.25)


## The view tick: the newest server tick heard of, moved on by the time since (0: nothing yet). Sent with
## input; what it means for each enemy is told in LagCompensation.
func view_tick(now: float) -> int:
	if _newest_tick == 0:
		return 0
	return _newest_tick + clampi(roundi((now - _newest_at) / NetConst.PHYS_DT), 0, LagCompensation.MAX_REWIND_TICKS)


## A new attack the server counted: its sound where the enemy is.
func _attack_sound(type: int, at: Vector3) -> void:
	if type < _defs.size() and _defs[type].attack_sound != "":
		Sfx.play_at(_defs[type].attack_sound, at)


func set_paused(value: bool) -> void:
	_paused = value


func _progress(c: Array, now: float) -> float:
	return clampf((now - float(c[7])) / float(c[8]), 0.0, _most(c))


## How far past its newest position an enemy may be drawn, as a share of the way to it: further for one heard of
## seldom (a far one, one of a horde), which would else stand still till the next word of it.
func _most(c: Array) -> float:
	if _paused:
		return 1.0
	# (Longer than MAX_STEP_TIME: one of a horde carried on already, see _go_on.)
	return SPARSE_OVERSHOOT if float(c[8]) >= SPARSE_STEP and float(c[8]) <= MAX_STEP_TIME else MAX_OVERSHOOT


## Where an enemy is drawn at `a` of the way (_progress).
func _along(c: Array, a: float) -> Vector3:
	var p: Vector3 = (c[5] as Vector3).lerp(c[2], a)
	# Past where it was heard to go, a horde goes on over the ground only: up and down it would sail off.
	if a > 1.0 and _crowded:
		p.y = (c[2] as Vector3).y
	return p


## Replaces the effects of the enemies in slots [from, to) (EnemyWorld.effect_events) and of those the records are of
## (EnemyWorld.effect_changes): a record without effects leaves its enemy with none.
func set_effects(b: PackedByteArray, from: int, to: int) -> void:
	var before := {}  # slot -> the effect it showed
	if to > from:
		for slot: int in _effects.keys():
			if slot >= from and slot < to:
				before[slot] = _effects[slot][0]
				_effects.erase(slot)
	var o := 0
	while o + EnemyWorld.EFFECT_HEADER <= b.size():
		var end := o + EnemyWorld.EFFECT_HEADER + b[o + 4] * 2
		var slot := b.decode_u16(o)
		if _effects.has(slot):
			before[slot] = _effects[slot][0]
		if _crowded and before.get(slot, -1) != (b[o + 2] if b[o + 4] > 0 else -1):
			wake(slot)
		if b[o + 4] == 0:
			_effects.erase(slot)
		else:
			_effects[slot] = [b[o + 2], b[o + 3] & ~EnemyWorld.EFFECT_FLAMES, b[o + 3] & EnemyWorld.EFFECT_FLAMES != 0,
				b.slice(o + EnemyWorld.EFFECT_HEADER, end)]
			if _visuals and before.get(slot, -1) != b[o + 2]:
				_effect_sound(slot, b[o + 2])
		o = end
	if _crowded:
		for slot: int in before:
			if not _effects.has(slot):
				wake(slot)


## Records of EnemyWorld.health_events().
func set_full_health(b: PackedByteArray) -> void:
	for o in range(0, b.size() - EnemyWorld.HEALTH_RECORD + 1, EnemyWorld.HEALTH_RECORD):
		_full_health[b.decode_u16(o)] = [b[o + 2], float(b.decode_u32(o + 3))]


## Whether the enemy of this generation is still in its slot and lives.
func lives(slot: int, gen: int) -> bool:
	return cur.has(slot) and cur[slot][0] == gen and _dead.get(slot, -1) != gen


## The living enemies drawn within `reach` of a point, for EnemyBars: slot -> [generation, type, feet, share of
## health left, full health, elite, size next to its type (_size)].
func living(from: Vector3, reach: float, only: Variant = null) -> Dictionary:
	var out := {}
	var now := Time.get_ticks_msec() / 1000.0
	# Once for all: a horde is thousands of these.
	var size_dial := Dials.of("enemy_size")
	var usual := 1.0 if _paused else MAX_OVERSHOOT
	var sparse := 1.0 if _paused else SPARSE_OVERSHOOT
	var within := reach * reach
	var types := _defs.size()
	var slots: Variant = only if only != null else around(from, reach)
	for slot: int in slots:
		var c: Variant = cur.get(slot)
		if c == null or c[1] >= types or _dead.get(slot, -1) == c[0]:
			continue
		var feet := _along(c, clampf((now - float(c[7])) / float(c[8]), 0.0,
			sparse if float(c[8]) >= SPARSE_STEP and float(c[8]) <= MAX_STEP_TIME else usual))  # _progress
		if from.distance_squared_to(feet) <= within:
			out[slot] = [c[0], c[1], feet, c[4], _full_health_of(slot, c), c[12],
				(float(c[13]) if c.size() > 13 else 1.0) * size_dial]  # _size
	return out


## Of a horde, the slots worth a bar over them as seen from `from`: the `count` nearest within `reach` that are in the
## picture (`planes`: the camera's sides, see sides_of; none: all count), its elites, those that took a side, and those
## struck lately.
func notable(from: Vector3, reach: float, count: int, planes: Array[Plane] = []) -> Array:
	var order := PackedInt64Array()
	var radius := 8.0
	while true:
		order.clear()
		for slot: int in _cells.near(from, radius, 0.0):
			var at: Vector3 = cur[slot][2]
			var far := from.distance_squared_to(at)
			# The bar is over its head, a metre or so up.
			if planes.is_empty() or in_sight(planes, at + Vector3.UP, far, 0.0):
				order.append((int(far * 100.0) << 24) | slot)
		if order.size() >= count or radius >= reach:
			break
		radius = minf(radius * 2.0, reach)
	order.sort()
	var out := {}
	for n in mini(count, order.size()):
		out[order[n] & 0xFFFFFF] = true
	for slot: int in _elite_slots:
		out[slot] = true
	for slot: int in sides:
		out[slot] = true
	var now := Time.get_ticks_msec() / 1000.0
	var struck := _struck.keys()
	for n in range(struck.size() - 1, maxi(struck.size() - 1 - STRUCK_MOST, -1), -1):
		if now - float(_struck[struck[n]]) > STRUCK_TIME:
			break
		out[struck[n]] = true
	return out.keys()


## The slots of the enemies that may be within `radius` of a point, to be asked about one by one: all of cur, or in a
## horde only those of the squares around.
func around(point: Vector3, radius: float) -> Variant:
	return _cells.near(point, radius) if _crowded else cur


## Whether there are so many that the view draws and answers for them as a horde (HORDE_FROM).
func crowded() -> bool:
	return _crowded


## The squares of a horde, Vector2i of EnemyCells.CELL metres -> {slot: true}; to be read only.
func squares() -> Dictionary:
	return _cells.squares()


## The square of squares() a slot of a horde is in.
func square_of(slot: int) -> Vector2i:
	return _cells.square_of(slot)


## The full health the server told of; until it has, that of its type.
func _full_health_of(slot: int, c: Array) -> float:
	var told: Variant = _full_health.get(slot)
	if told != null and told[0] == c[0]:
		return told[1]
	var elite: int = c[12]
	return _defs[c[1]].health * (_elites[elite - 1].health_mult if elite > 0 and elite <= _elites.size() else 1.0)


## Whether any effect is on an enemy, a helpful one too: cheap to ask for each of a horde before debuffs_of().
func has_effects(slot: int) -> bool:
	return _effects.has(slot)


## The harmful effects an enemy is under: effect index -> stacks.
func debuffs_of(slot: int) -> Dictionary:
	var out := {}
	var fx: Variant = _effects.get(slot)
	if fx == null or not cur.has(slot) or fx[0] != cur[slot][0]:
		return out
	var list: PackedByteArray = fx[3]
	var effect_defs := Effects.defs()
	for k in range(0, list.size() - 1, 2):
		if list[k] < effect_defs.size() and not effect_defs[list[k]].buff:
			out[list[k]] = list[k + 1]
	return out


## Where the head of an enemy ends above its feet, metres.
func height_of(type: int, elite: int, size: float = 1.0) -> float:
	return _defs[type].height * _elite_scale(elite) * size


func elites() -> Array[EliteDef]:
	return _elites


## Another effect took hold of the enemy in `slot`.
func _effect_sound(slot: int, effect: int) -> void:
	if cur.has(slot) and effect < Effects.defs().size() and Effects.defs()[effect].sound != "":
		Sfx.play_at(Effects.defs()[effect].sound, cur[slot][2])


## The flames' colour of an enemy tinted by the effect `e`: that effect's if it burns, else the first
## burning effect's (the records only tell that one of them burns).
func _flame_color(e: int) -> Color:
	var color: Variant = Flames.color_of([e])
	return color if color != null else Flames.color_of(range(Effects.defs().size()))


func flash(slot: int, color: Color = DamageTypeDef.FLASH) -> void:
	wake(slot)
	_flash[slot] = FLASH_TIME
	_flash_colors[slot] = color
	if _crowded:
		_struck.erase(slot)  # to the end: the latest last
		_struck[slot] = Time.get_ticks_msec() / 1000.0


## A heavy blow landed on an enemy, coming along `dir` (level, length 1): it shows on the whole body.
func jolt(slot: int, dir: Vector3, power: float) -> void:
	if cur.has(slot):
		wake(slot)
		_jolts[slot] = [cur[slot][0], 0.0, dir, power]
		if power >= STAGGER_FROM:
			stagger(slot)


## It was hit hard: its "stagger" clip plays, if its model has one (see STAGGER_FROM).
func stagger(slot: int) -> void:
	var p: Pose = _poses.get(slot)
	if p == null or p.stagger_rest > 0.0 or not cur.has(slot):
		return
	var anim: EnemyAnim = _anims[cur[slot][1]]
	if anim and anim.has_own("stagger"):
		p.wanted = "stagger"
		p.wanted_time = STAGGER_WAIT


## A blow along `dir` (level, length 1) that is felt but no jolt: the body gives way and comes back. power: 1 a jolt.
func flinch(slot: int, dir: Vector3, power: float) -> void:
	if not cur.has(slot):
		return
	var last: Variant = _jolts.get(slot)
	if last != null and last[0] == cur[slot][0] and last[1] < JOLT_HOLD + FLINCH_REST and last[3] >= power:
		return
	wake(slot)
	_jolts[slot] = [cur[slot][0], JOLT_HOLD, dir, power]


## Hit stop: the animation of the enemy in `slot` stands still this long. It moves on as the snapshots have it.
func hold(slot: int, seconds: float) -> void:
	wake(slot)
	_holds[slot] = maxf(float(_holds.get(slot, 0.0)), seconds)


## Its attack was broken off by a blow: the clip is let go of and the flinch of its model plays, if it has one.
func interrupt(slot: int) -> void:
	wake(slot)
	var p: Pose = _poses.get(slot)
	if p == null or not cur.has(slot):
		return
	var t: int = cur[slot][1]
	if t < _anims.size() and _anims[t] and p.clip == _anims[t].attack:
		_play(p, _anims[t].idle, 0.0)
	p.hurt = true


## The enemies drawn in front of a point, like EnemyWorld.in_cone: slot -> where the blow meets its body.
func in_cone(origin: Vector3, forward: Vector3, reach: float, cos_half_angle: float) -> Dictionary:
	var out := {}
	var flat := Vector3(forward.x, 0.0, forward.z).normalized()
	var now := Time.get_ticks_msec() / 1000.0
	for slot: int in around(origin, reach):
		var c: Array = cur[slot]
		if c[1] >= _defs.size() or (not sides.is_empty() and spared(slot)):
			continue
		var def := _defs[c[1]]
		var size := _size(c)
		var body := lying(slot)
		var at := body.core(origin) if body else \
			EnemyBody.core(_along(c, _progress(c, now)), def.height * size, def.radius * size, origin.y)
		var d := at - origin
		if d.length() > reach + def.radius * size:
			continue
		if d.length() < 0.8 or Vector3(d.x, 0.0, d.z).normalized().dot(flat) >= cos_half_angle:
			out[slot] = at
	return out


## The middle of an enemy's body as it is drawn now, or null if there is none in the slot.
func centre_of(slot: int) -> Variant:
	var c: Variant = cur.get(slot)
	if c == null or c[1] >= _defs.size():
		return null
	var body := lying(slot)
	if body:
		return body.middle()
	return _along(c, _progress(c, Time.get_ticks_msec() / 1000.0)) \
			+ Vector3(0.0, _defs[c[1]].height * _size(c) * 0.5, 0.0)


## The enemy in a slot as it is drawn now: {"def_id", "position" (its feet), "yaw", "size" (beside an ordinary one of its
## type), "health" (0 to 1)}; {} if there is none.
func anim_grounded(type: int) -> bool:
	return _anims[type] != null and (_anims[type] as EnemyAnim).grounded >= 0


## The custom data of an instance of a model with a grounded bone, placed with `basis`: the turn about the upright goes
## with its first frame, which is a whole number (vat_sample takes that bone back by it).
static func grounded_data(data: Color, basis: Basis) -> Color:
	data.r += atan2(basis.z.x, basis.z.z) / TAU * 0.98
	return data


func drawn(slot: int) -> Dictionary:
	var c: Variant = cur.get(slot)
	if c == null or c[1] >= _defs.size() or _dead.get(slot, -1) == c[0]:
		return {}
	var a := _progress(c, Time.get_ticks_msec() / 1000.0)
	var out := {"def_id": _defs[c[1]].id, "position": _along(c, a), "yaw": lerp_angle(c[6], c[3], a),
		"size": _size(c), "health": float(c[4])}
	if lying(slot):
		out.lying = lying(slot).middle()
	return out


## What GroundTracks needs of the enemy in a slot, as it is drawn now; {} if there is none.
func walk_of(slot: int) -> Dictionary:
	var c: Variant = cur.get(slot)
	if c == null or c[1] >= _defs.size() or _dead.get(slot, -1) == c[0]:
		return {}
	var fx: Variant = _effects.get(slot)
	return {"gen": c[0], "def": _defs[c[1]], "scale": _drawn_scale(c),
		"position": _along(c, _progress(c, Time.get_ticks_msec() / 1000.0)),
		"effect_mark": Effects.defs()[fx[1]].mark if fx != null and fx[0] == c[0] else ""}


## Where a ray meets the first enemy drawn on it, like EnemyWorld.raycast; `to` if there is none.
func ray_end(from: Vector3, to: Vector3) -> Vector3:
	return ray_hit(from, to)[0]


## The same with who it is: [where, slot], -1 for nobody. wide: as in EnemyWorld.raycast; one hit that way is hit
## where its body is, not beside it.
func ray_hit(from: Vector3, to: Vector3, wide := 0.0) -> Array:
	var direct := _ray_hit(from, to, 0.0)
	return direct if wide <= 0.0 or direct[1] >= 0 else _ray_hit(from, to, wide)


func _ray_hit(from: Vector3, to: Vector3, wide: float) -> Array:
	var met := -1
	var best := from.distance_to(to)
	var dir := from.direction_to(to)
	var middle := Vector3.ZERO
	var now := Time.get_ticks_msec() / 1000.0
	for slot: int in (_cells.along(from, to) if _crowded else cur):
		var c: Array = cur[slot]
		if c[1] >= _defs.size() or (not sides.is_empty() and spared(slot)):
			continue
		var def := _defs[c[1]]
		var size := _size(c)
		var feet := _along(c, _progress(c, now))
		var t := _along_ray(slot, from, dir, best, feet, size, wide)
		if t >= 0.0:
			best = t
			met = slot
			var body := lying(slot)
			middle = body.core(from + dir * t) if body else \
				EnemyBody.core(feet, def.height * size, def.radius * size, from.y + dir.y * t)
	var at := from + dir * best
	return [middle + (at - middle).limit_length(radius_of(met)) if met >= 0 and wide > 0.0 else at, met]


## Half the width of the enemy in a slot, metres.
func radius_of(slot: int) -> float:
	return _defs[cur[slot][1]].radius * _size(cur[slot])


## The enemies drawn within `reach` of a point, for AimAssist: [their middle, their radius] each. ahead: the way the
## camera looks; in a horde only those about that line are given.
func aim_targets(from: Vector3, reach: float, boss_view: BossView = null, ahead := Vector3.ZERO) -> Array:
	var out: Array = []
	var alive := living(from, reach, _cells.along(from, from + ahead * reach) if _crowded and ahead != Vector3.ZERO else null)
	for slot: int in alive:
		if not sides.is_empty() and spared(slot):
			continue
		var entry: Array = alive[slot]
		var def := _defs[entry[1]]
		var middle: Vector3 = entry[2] + Vector3(0.0, def.height * 0.55 * float(entry[6]), 0.0)
		if boss_view:
			var boss := boss_view.aim_at(slot, entry[2])
			if boss != entry[2]:
				middle = boss
		var body := lying(slot)
		if body:
			middle = body.middle()
		out.append([middle, radius_of(slot)])
	return out


## An enemy took a hit: its hurt clip plays, if its model has one (AnimStates.KEEP_IF_MISSING).
func hurt(slot: int) -> void:
	wake(slot)
	var p: Pose = _poses.get(slot)
	if p:
		p.hurt = true
	if _own:
		_own.hurt(slot)


func _process(delta: float) -> void:
	if _graphics_revision != Settings.graphics_revision or _marked != _mark():
		apply_graphics()
	if not _grown.is_empty():
		_grow(delta)
	if not _visuals:
		return
	if not _loading.is_empty():
		_take_loaded()
	var t0 := Perf.begin()
	burning.clear()
	coiled.clear()
	var counts: Array[int] = []
	counts.resize(_layers.size())
	for slot in _flash.keys():
		_flash[slot] -= delta
		if _flash[slot] <= 0.0:
			_flash.erase(slot)
	var now := Time.get_ticks_msec() / 1000.0
	# The same for every enemy of this frame.
	var size_dial := Dials.of("enemy_size")
	var time_dial := Dials.of("enemy_time")
	var effect_defs := Effects.defs()
	var pulse_time := MatchClock.now() * 12.0
	_frame += 1
	if cur.size() > (HORDE_LEAVE if _crowded else HORDE_FROM):
		if not _crowded:
			_set_crowded(true)
	elif _crowded:
		_set_crowded(false)
	appearances.step(0.0 if _paused else delta, cur, time_dial)
	var forming_counts: Dictionary = {}  # type -> bodies on its forming layer
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	var eye := camera.global_position if camera else Vector3.ZERO
	var sides: Array[Plane] = []
	if camera:
		sides = sides_of(camera)
	if _own:
		_own.begin(cur, camera, delta)
	var worn: Dictionary = looks.enemies if looks else {}
	if _worn == null and not worn.is_empty():
		_worn = EnemyLooks.new()
		add_child(_worn)
	if _worn:
		_worn.begin()
	_eye = eye
	_seeing = camera != null
	_veil_reach = eye.distance_to(_watched) + EnemyVeil.REACH if camera and _watched != null else 0.0
	if _horde:
		_horde.eye = eye
	var burnt_counts: Array[int] = []
	burnt_counts.resize(_layers.size())
	# Who is drawn here: everyone, or of a horde those with something going on. Not where the ground moves (_level.movers):
	# the horde's instances would not ride with it.
	var horde := _crowded and _level.movers == null
	var here: Variant = cur
	if _crowded:
		if Vector2(size_dial, time_dial) != _dials or not horde:
			_dials = Vector2(size_dial, time_dial)
			_wake_all()
		for busy: Dictionary in [casts.casts, worn, appearances.active]:
			for slot: int in busy:
				wake(slot)
		if horde and _veil_reach > 0.0:
			var way := (_watched as Vector3) - eye
			for slot: int in _cells.near(eye + way * 0.5, way.length() * 0.5 + EnemyVeil.REACH, EnemyVeil.REACH):
				if _horde.has(slot) and (_shown(cur[slot], now, size_dial) < 1.0 or _giants[cur[slot][1]] > 0.0):
					wake(slot)
		here = _busy.keys()
	for slot: int in here:
		var c: Array = cur[slot]
		var t: int = c[1]
		if t >= _layers.size() or _dead.get(slot, -1) == c[0]:
			continue
		var shown := _shown(c, now, size_dial) if _veil_reach > 0.0 else 1.0
		var open := _giants[t] > 0.0 and _opens(t, c[2], size_dial * _elite_scale(c[12]) * _size(c))
		if horde and not _paused and _steadies[t] and shown >= 1.0 and not open \
				and _settle(slot, c, t, worn, now, size_dial, time_dial):
			continue
		var body := (float(c[13]) if c.size() > 13 else 1.0) * size_dial  # _size(c)
		var a := _progress(c, now)
		var p: Vector3 = _along(c, a)
		if _level.movers:
			p = _level.movers.shown(p)
		var far := eye.distance_squared_to(p) if camera else 0.0
		if far > KEEP_NEAR * KEEP_NEAR and not in_sight(sides, p, far, KEEP_MARGIN + _reaches[t] * body * _elite_scale(c[12])):
			_pass_over(slot, c, t, delta, body)
			if _own:
				_own.hide_slot(slot, c[0])
			continue
		var y := lerp_angle(c[6], c[3], a)
		if _unloaded.has(t):  # a mod brought it where it does not wait
			_load_later(t)
			continue
		var mm := _layers[t].multimesh
		var n := counts[t]
		if n >= mm.instance_count:
			mm.instance_count = mm.instance_count * 2
		var basis := Basis(Vector3.UP, y)
		if _climbs[t]:
			basis = basis * Basis(Vector3.RIGHT, _tilt(slot, t, p, y, delta, body))
		var frozen := false
		if _jolts.has(slot):
			var jolt := _jolted(slot, c[0], t, delta, body)
			frozen = jolt[2]
			p += jolt[0]
			basis = (jolt[1] as Basis) * basis
		if not _holds.is_empty() and _holds.has(slot):
			frozen = true
			_holds[slot] -= delta
			if _holds[slot] <= 0.0:
				_holds.erase(slot)
		var size := _elite_scale(c[12]) * body  # _drawn_scale(c)
		var shape := Vector3.ONE
		var born: EnemyAppearView.Appearance = appearances.of(slot, c[0]) if not appearances.active.is_empty() else null
		if born:
			var moved_off := EnemyAppearView.body(born, slot)
			p += moved_off[0]
			basis = basis * (moved_off[1] as Basis)
			shape = moved_off[2]
		var forms: bool = born != null and born.forming() and appearances.layers.has(t)
		# On a layer that can leave out pixels.
		var holed := forms or shown < 1.0 or open
		if holed:
			mm = (appearances.layers[t] as MultiMeshInstance3D if forms else _burn_layers[t]).multimesh
			n = forming_counts.get(t, 0) if forms else burnt_counts[t]
			if n >= mm.instance_count:
				mm.instance_count = mm.instance_count * 2
		var upright := basis  # before scaling
		var color := _base_colors[t]
		# An ally wears some of the players' neon (its bar says so in words and with a sign).
		if not sides.is_empty() and is_ally(slot):
			color = color.lerp(Palette.PLAYER_NEON, ALLY_TINT)
		var look: LookView.Merged = null
		if not worn.is_empty():
			look = _look_of(slot, c[0])
			if look:
				size *= look.scale
				color *= look.tint
		var fx: Variant = _effects.get(slot)
		if fx != null and fx[0] == c[0]:
			# Brighter than the body so the tint reads through the glow, with a slow pulse.
			color = color.lerp(effect_defs[fx[1]].color * (1.8 + 0.6 * sin(pulse_time + slot)), effect_defs[fx[1]].tint)
			var coil := Coils.of(fx[3]) if shown > 0.5 else []
			if not coil.is_empty():
				coiled.append([Transform3D(upright, p), _defs[t].radius * size, _defs[t].height * size, slot, coil[0], coil[1]])
			if fx[2] and shown > 0.5:
				burning.append([Transform3D(upright, p), _defs[t].radius * size, _defs[t].height * size, slot,
					_flame_color(fx[1])])
		if c[12] > 0 and c[12] <= _elites.size() and shown > 0.5 and not (born and born.forming()):
			_features.show_one(slot, c[0], c[12], _elites[c[12] - 1], Transform3D(upright, p).origin, y,
				_defs[t].radius * size, _defs[t].height * size, c[4], 0.0 if _paused or frozen else delta)
		if _own and _own.takes(t) and _own.draw(get_parent(), slot, c, Transform3D(upright, p), size,
				_elites[c[12] - 1].id if c[12] > 0 and c[12] <= _elites.size() else "", frozen or _paused, delta,
				(float(c[14]) if c.size() > 14 else 1.0) * time_dial, casts,
				fx[3] if fx != null and fx[0] == c[0] else PackedByteArray()):
			if look or _own.node_of(slot).has_meta("look"):
				LookView.dress(_own.node_of(slot), look, get_parent(), {"slot": slot, "enemy": _defs[t].id},
					_defs[t].height)
			_own.fade(slot, shown)
			continue
		var placed := Transform3D(basis.scaled_local(shape * (_scales[t] * size)), p + Vector3(0.0, _lifts[t] * size, 0.0))
		mm.set_instance_transform(n, placed)
		if _flash.has(slot):
			color = _flash_colors[slot]
		var data := Color(0.0, 0.0, 0.0, 0.0)
		if _anims[t]:
			var pose: Pose = _poses.get(slot)
			var slow := far > SLOW_FROM * SLOW_FROM
			if slow and (_frame + slot) & 1 == 1 and pose and pose.gen == c[0]:
				data = pose.data
			else:
				var step := 0.0 if _paused or frozen else delta * (float(c[14]) if c.size() > 14 else 1.0) * time_dial
				data = _animate(slot, c, _anims[t], _scales[t] * size, _flies[t], step * 2.0 if slow else step)
				(_poses[slot] as Pose).data = data
		if not _defs[t].charge.is_empty():
			color.a = _charge(t, _bearing_of(t, c[4]), casts.casts.get(slot), _poses.get(slot), slot)
		if holed:
			color.a = EnemyVeil.alpha(shown, color.a)
		mm.set_instance_color(n, color)
		data.a = c[12]
		if forms:
			data.a = EnemyBurn.data(c[12], EnemyAppearView.missing(born))
			forming_counts[t] = n + 1
		elif holed:
			burnt_counts[t] = n + 1
		else:
			counts[t] = n + 1
		if anim_grounded(t):
			data = grounded_data(data, placed.basis)
		mm.set_instance_custom_data(n, data)
		if look:
			if not (born and born.forming()) and shown > 0.5:
				_worn.glow(t, look, _layers[t], placed, data)
			_worn.hang(get_parent(), slot, c[0], look, Transform3D(upright, p), size, _defs[t])
	casts.step(0.0 if _paused else delta, func(slot: int) -> float:
		return _time_rate(cur[slot]) if cur.has(slot) else Dials.of("enemy_time"))
	_draw_figures(counts, burnt_counts, delta)
	for t in _layers.size():
		_layers[t].multimesh.visible_instance_count = counts[t]
		_burn_layers[t].multimesh.visible_instance_count = burnt_counts[t]
	for t: int in appearances.layers:
		(appearances.layers[t] as MultiMeshInstance3D).multimesh.visible_instance_count = forming_counts.get(t, 0)
	if _own:
		_own.end(_gone, delta)
	if _worn:
		_worn.end()
	if _features:
		_features.end(0.0 if _paused else delta)
	if _horde and not _paused:
		_horde.flush(now)
	Perf.end("enemy_render", t0)


## Whether the giant of type `t` standing at `at`, `size` times as big, is drawn open (GiantClearing).
func _opens(t: int, at: Vector3, size: float) -> bool:
	return _seeing and GiantClearing.near(_eye, _watched, _level.movers.shown(at) if _level.movers else at,
		_giants[t] * size)


## How much of a living enemy shows, 1 but for one that hides the hero (EnemyVeil). c: its entry in cur.
func _shown(c: Array, now: float, size_dial: float) -> float:
	var t: int = c[1]
	if _giants[t] > 0.0:
		return 1.0  # it opens instead (GiantClearing)
	var size := (float(c[13]) if c.size() > 13 else 1.0) * size_dial * _elite_scale(c[12])  # _drawn_scale(c)
	var reach := _veil_reach + _reaches[t] * size
	if _eye.distance_squared_to(c[2]) > reach * reach:
		return 1.0
	var at := _along(c, _progress(c, now))
	if _level.movers:
		at = _level.movers.shown(at)
	return EnemyVeil.shown(_eye, _watched, _watched_size, at, _defs[t].radius * size, _defs[t].height * size)


func _set_crowded(on: bool) -> void:
	if not on:
		_wake_all()
		if _horde:
			_horde.clear()
		_busy.clear()
		_cells.clear()
		_present.clear()
		_told.clear()
		_elite_slots.clear()
		_struck.clear()
	_crowded = on
	if on:
		for slot: int in cur:
			_entered(slot)


## A slot has a new entry in cur.
func _entered(slot: int) -> void:
	if not _crowded:
		return
	_busy[slot] = true
	_place(slot, cur[slot])
	if cur[slot][12] > 0:
		_elite_slots[slot] = true
	var byte := slot >> 3
	if byte >= _present.size():
		_present.resize(byte + 256)
	_present[byte] |= 1 << (slot & 7)


## The entry of a slot in cur goes.
func _left(slot: int) -> void:
	if not _crowded:
		return
	_told.erase(slot)
	_busy.erase(slot)
	_elite_slots.erase(slot)
	_struck.erase(slot)
	if _horde and _horde.has(slot):
		_keep_stride(slot, Time.get_ticks_msec() / 1000.0)  # it may die where it stands
		_horde.remove(slot)
	_cells.remove(slot)
	if slot >> 3 < _present.size():
		_present[slot >> 3] &= ~(1 << (slot & 7)) & 255


func _place(slot: int, c: Array) -> void:
	var t: int = c[1]
	# Half way along: it is drawn somewhere between where it comes from and where it goes.
	_cells.place(slot, (c[5] as Vector3).lerp(c[2], 0.5), _defs[t].radius * _size(c) if t < _defs.size() else 0.0)


## The slots with an entry that a part of the alive mask (from byte `part`; `last`: the end of it) does not have.
func _missing(part: int, mask: PackedByteArray, last: bool) -> Array:
	var out: Array = []
	var past := _present.size() if last else mini(part + mask.size(), _present.size())
	for b in range(part, past):
		var gone := _present[b] & ~(mask[b - part] if b - part < mask.size() else 0)
		if gone:
			for bit in 8:
				if gone & (1 << bit):
					out.append(b * 8 + bit)
	return out


## The enemy in `slot` is drawn here again from this frame on, going on in its stride: something is about to happen to it.
func wake(slot: int) -> void:
	if not _crowded or _horde == null or not _horde.has(slot):
		return
	var now := Time.get_ticks_msec() / 1000.0
	_keep_stride(slot, now)
	_keep_attack(slot, now)
	_horde.remove(slot)
	_busy[slot] = true


func _wake_all() -> void:
	if _horde == null or _horde.size() == 0:
		return
	for slot: int in cur:
		wake(slot)


## Its animation, as the graphics card has been playing it, back into its pose.
func _keep_stride(slot: int, now: float) -> void:
	var p: Pose = _poses.get(slot)
	if p == null:
		return
	var stride := _horde.stride_of(slot)
	p.time = fposmod((now - _horde.base) * float(stride[1]) + float(stride[2]), p.clip.duration())


## The same of an attack it is in the middle of, or fading out of.
func _keep_attack(slot: int, now: float) -> void:
	var p: Pose = _poses.get(slot)
	var c: Variant = cur.get(slot)
	var into := _horde.into_attack(slot, now - _horde.base)
	if p == null or c == null or p.gen != c[0] or into < 0.0:
		return
	var attack := _anims[c[1]].attack
	var after := into - attack.duration()
	if after >= FADE_TIME:
		return
	p.fade_time = FADE_TIME
	if after >= 0.0:
		p.from = attack.start + attack.frames - 1
		p.fade = after / FADE_TIME
		return
	var f := p.clip.frames_at(p.time)
	p.from = f.y if f.z > 0.5 else f.x
	p.fade = minf(into / FADE_TIME, 1.0)
	p.clip = attack
	p.time = into


## Hands an enemy with nothing going on to the horde's view; false while there is something to show of it here.
func _settle(slot: int, c: Array, t: int, worn: Dictionary, now: float, size_dial: float, time_dial: float) -> bool:
	if c[12] > 0 or _flash.has(slot) or _jolts.has(slot) or _holds.has(slot) or casts.casts.has(slot) \
			or (not sides.is_empty() and sides.has(slot)) or (not worn.is_empty() and worn.has(slot)) \
			or (not appearances.active.is_empty() and appearances.of(slot, c[0]) != null) or _unloaded.has(t):
		return false
	var fx: Variant = _effects.get(slot)
	if fx != null and fx[0] == c[0] and _eye.distance_squared_to(c[2]) < HORDE_EFFECTS * HORDE_EFFECTS:
		return false
	var anim := _anims[t]
	var size := _scales[t] * (float(c[13]) if c.size() > 13 else 1.0) * size_dial
	var p: Pose = _poses.get(slot)
	if p == null or p.gen != c[0]:
		p = Pose.new()
		p.gen = c[0]
		p.attack = c[10]
		p.clip = anim.idle
		p.clip = anim.bearing_clip(_moving_state(p, c, anim, size, _flies[t]), 1)
		p.time = _phase(slot, p.clip)
		_poses[slot] = p
	elif p.attack != c[10] or p.hurt or p.fade < 1.0 or (p.wanted != "" and p.wanted_time > 0.0) \
			or anim.bearing_clip(_moving_state(p, c, anim, size, _flies[t]), 1) != p.clip:
		return false
	var index := _horde_clip(t, p.clip)
	if index < 0:
		return false
	_horde.ready_type(t, _layers[t], anim)
	_busy.erase(slot)
	_send_to_horde(slot, c, t, p, index, now, size_dial, time_dial)
	return true


## Which of the clips the horde's view knows this is, -1 for none (one a flyer rises or sinks with).
func _horde_clip(t: int, clip: EnemyAnim.Clip) -> int:
	var anim := _anims[t]
	return 0 if clip == anim.idle else (1 if clip == anim.move else (2 if clip == _run_clips[t] else -1))


## Writes where an enemy of the horde goes and how it strides there.
func _send_to_horde(slot: int, c: Array, t: int, p: Pose, index: int, now: float, size_dial: float,
		time_dial: float) -> void:
	var body := (float(c[13]) if c.size() > 13 else 1.0) * size_dial
	var size := _scales[t] * body
	var rate := 1.0
	if p.clip.loop and p.clip.speed > 0.0:
		rate = clampf(float(c[11]) / (p.clip.speed * size), 0.5, 2.0)
	rate *= (float(c[14]) if c.size() > 14 else 1.0) * time_dial
	var since := now - _horde.base
	var at: Vector3 = c[2]
	var yaw: float = c[3]
	var basis := Basis(Vector3.UP, yaw)
	if _climbs[t]:
		# Off the ground it noses along its way, up a wall or a back and down again.
		var tilt := 0.0
		if at.y > _level.height_at(at.x, at.z) + ON_WALL:
			var way := at - (c[5] as Vector3)
			var flat := Vector2(way.x, way.z).length()
			if absf(way.y) > 0.02 or flat > 0.02:
				tilt = clampf(atan2(way.y, flat), -PI * 0.5, PI * 0.5)
			else:
				tilt = _tilts.get(slot, 0.0)
		_tilts[slot] = tilt
		basis = basis * Basis(Vector3.RIGHT, tilt)
	var color := _base_colors[t]
	var fx: Variant = _effects.get(slot)
	if fx != null and fx[0] == c[0]:
		color = Effects.defs()[fx[1]].color * 1.8
	_horde.put(slot, t, Transform3D(basis.scaled_local(Vector3.ONE * size), at + Vector3(0.0, _lifts[t] * body, 0.0)),
		color, (c[5] as Vector3) - at, wrapf(float(c[6]) - yaw, -PI, PI), float(c[7]) - _horde.base, float(c[8]), index,
		rate, fposmod(p.time - since * rate, p.clip.duration()))


## A horde's enemy was heard of (c: its entry now, old: the one before).
func _moved_in_horde(slot: int, old: Array, c: Array, now: float) -> void:
	_place(slot, c)
	if _horde == null or not _horde.has(slot):
		return
	var t: int = c[1]
	var p: Pose = _poses.get(slot)
	var anim := _anims[t] if t < _anims.size() else null
	if p == null or c[0] != old[0] or t != old[1] or c[12] > 0 or (c[10] != old[10] and anim.attack.loop):
		wake(slot)
		return
	var size_dial := Dials.of("enemy_size")
	var size := _scales[t] * (float(c[13]) if c.size() > 13 else 1.0) * size_dial
	_keep_stride(slot, now)
	var clip := anim.bearing_clip(_moving_state(p, c, anim, size, _flies[t]), 1)
	var fx: Variant = _effects.get(slot)
	# It stops or sets off (the clips fade into each other here), or it comes near while something is on it.
	if clip != p.clip or (fx != null and fx[0] == c[0]
			and _eye.distance_squared_to(c[2]) < HORDE_EFFECTS * HORDE_EFFECTS):
		wake(slot)
		return
	var time_dial := Dials.of("enemy_time")
	if c[10] != old[10]:
		# A plain blow or shot: the graphics card plays it too. (A telegraphed one has a cast, which wakes it.)
		p.attack = c[10]
		_horde.strike(slot, now - _horde.base, (float(c[14]) if c.size() > 14 else 1.0) * time_dial)
	_send_to_horde(slot, c, t, p, _horde_clip(t, clip), now, size_dial, time_dial)


## What the enemy of this generation in a slot wears, null for nothing.
func _look_of(slot: int, gen: int) -> LookView.Merged:
	var entry: Variant = looks.enemies.get(slot) if looks else null
	if entry == null:
		return null
	if entry[0] == gen:
		return LookView.merged(entry[1])
	# Of a body long gone from the slot (a newer one than what is drawn has not arrived yet: that one is kept).
	if posmod(gen - int(entry[0]), 256) < 128:
		looks.enemies.erase(slot)
	return null


## The planes of the camera's four sides, for in_sight().
static func sides_of(camera: Camera3D) -> Array[Plane]:
	var frustum := camera.get_frustum()
	var out: Array[Plane] = []
	for k in SIDE_PLANES:
		out.append(frustum[k])
	return out


## Whether what stands at `p`, `distance_squared` from the camera and `reach` metres round, may be in the picture, also
## after the camera has turned a little more within this frame. Without planes everything is.
static func in_sight(sides: Array[Plane], p: Vector3, distance_squared: float, reach: float) -> bool:
	var margin := reach + sqrt(distance_squared) * TURN_MARGIN
	for side in sides:
		if side.distance_to(p) > margin:
			return false
	return true


## An enemy out of sight: only what must not wait is stepped. Its animation takes up where the server's counters are
## when it comes into sight again, without playing what was missed.
func _pass_over(slot: int, c: Array, type: int, delta: float, size: float) -> void:
	if _jolts.has(slot):
		_jolted(slot, c[0], type, delta, size)
	_tilts.erase(slot)
	var pose: Pose = _poses.get(slot)
	if pose:
		pose.attack = c[10]
		pose.hurt = false
		if _crowded and _steadies[type]:
			# Unseen, it has no fade to finish: it goes straight to what it is doing, and so to the horde's view.
			var anim := _anims[type]
			var clip := anim.bearing_clip(_moving_state(pose, c, anim, _scales[type] * size, _flies[type]), 1)
			if pose.clip != clip:
				pose.clip = clip
				pose.time = _phase(slot, clip)
			pose.fade = 1.0
			pose.wanted = ""


## The arriving and dead figures, drawn with their type's enemies; the ones burning away on a layer of their own.
func _draw_figures(counts: Array[int], burnt_counts: Array[int], delta: float) -> void:
	for figure: EnemyCasts.Figure in casts.figures.duplicate():
		if not figure.corpse and cur.has(figure.slot):
			# Arrived: the enemy goes on with the animation.
			casts.casts[figure.slot] = figure.cast
			casts.figures.erase(figure)
			continue
		var t := figure.type
		if _unloaded.has(t):
			_load_later(t)
			continue
		var data := figure.frames
		var yaw := figure.yaw
		if figure.cast.name != "":
			var anim := _anims[t]
			# (a boss's animation may still be unpacking when the fight's state names it)
			if anim == null or not anim.clips.has(figure.cast.name):
				continue
			var pose := CastAnim.at(anim, figure.cast.name, figure.cast.windup, 0.0, figure.cast.time)
			if figure.prelude != "":
				var first: EnemyAnim.Clip = anim.clips[figure.prelude]
				if figure.cast.time < first.duration():
					pose = [first, figure.cast.time]
				if not is_nan(figure.turn_from):
					# It turns to whoever woke it once it is up off the ground.
					yaw = lerp_angle(figure.turn_from, figure.yaw, smoothstep(first.duration() * 0.8,
						first.duration() * 1.5, figure.cast.time))
			if pose.is_empty():  # over: it holds its last pose
				var clip: EnemyAnim.Clip = anim.clips[figure.cast.name]
				pose = [clip, clip.duration()]
			var f: Vector3 = (pose[0] as EnemyAnim.Clip).frames_at(pose[1])
			data = Color(f.x, f.y, f.z)
		var look := _look_of(figure.slot, figure.gen) if _worn else null
		var size := _elite_scale(figure.elite) * figure.size * (look.scale if look else 1.0)
		var shown := EnemyVeil.shown(_eye, _watched, _watched_size, figure.at, _defs[t].radius * size,
			_defs[t].height * size) if _veil_reach > 0.0 and _giants[t] <= 0.0 and not figure.dormant \
			and figure.prelude == "" else 1.0
		var burnt := figure.burnt()
		# A sleeper is part of the ground, walked on: it does not open.
		var burns := burnt > 0.0 or shown < 1.0 or (_giants[t] > 0.0 and not figure.dormant and _opens(t, figure.at, size))
		data.a = EnemyBurn.data(figure.elite, burnt) if burns else float(figure.elite)
		var mm := (_burn_layers if burns else _layers)[t].multimesh
		var n := burnt_counts[t] if burns else counts[t]
		if n >= mm.instance_count:
			mm.instance_count = mm.instance_count * 2
		var at := figure.at
		var upright := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, figure.tilt)
		if figure.corpse and _jolts.has(figure.slot) and _jolts[figure.slot][0] == figure.gen:
			var jolt := _jolted(figure.slot, figure.gen, t, delta, figure.size)
			at += jolt[0]
			upright = (jolt[1] as Basis) * upright
		var middle := at + Vector3(0.0, _lifts[t] * size, 0.0)
		if figure.flight:
			# Flung: turned about its middle.
			var pose := figure.flight.pose(figure.cast.time)
			var turn: Basis = pose[1]
			middle = (pose[2] as Vector3) + turn * Vector3(0.0, _lifts[t] * size - figure.flight.height * 0.5, 0.0)
			upright = turn * upright
		var placed := Transform3D(upright.scaled(Vector3.ONE * _scales[t] * size), middle)
		mm.set_instance_transform(n, placed)
		var color := _base_colors[t] * (look.tint if look else Color.WHITE)
		# The blow that killed it still flashes.
		color = _flash_colors[figure.slot] if figure.corpse and _flash.has(figure.slot) else color
		if not _defs[t].charge.is_empty():
			color.a = _charge_of_figure(figure)
		if burns:
			color.a = EnemyVeil.alpha(shown, color.a)
		mm.set_instance_color(n, color)
		if anim_grounded(t):
			data = grounded_data(data, placed.basis)
		mm.set_instance_custom_data(n, data)
		if look and not burns:
			_worn.glow(t, look, _layers[t], placed, data)
		if burns:
			burnt_counts[t] = n + 1
		else:
			counts[t] = n + 1


## How bright the "charge*" materials of an enemy are now (EnemyDef.charge): its rest for how worn it is, rising to the
## peak while it winds up a telegraphed attack (and held while the attack lasts) or roars, then sinking again.
func _charge(type: int, bearing: int, cast: EnemyCasts.Cast, pose: Pose, slot: int) -> float:
	var charge := _defs[type].charge
	var rests: Array = charge.get("rest", [1.0])
	var rest := float(rests[clampi(bearing - 1, 0, rests.size() - 1)])
	var up := 0.0
	if cast:
		var after := cast.time - cast.windup - cast.active
		if cast.time < cast.windup:
			up = pow(cast.time / maxf(cast.windup, 0.01), 2.0)
		else:
			up = clampf(1.0 - after / CHARGE_FADE, 0.0, 1.0)
	elif pose and _anims[type] and _anims[type].has_own("roar") and pose.clip == _anims[type].clips.get("roar"):
		up = sin(PI * clampf(pose.time / maxf(pose.clip.duration(), 0.01), 0.0, 1.0))
	var breath := 1.0 + 0.14 * sin(MatchClock.now() * (1.3 + 0.8 * bearing) + slot)
	return lerpf(rest * breath, float(charge.get("peak", rest)), up)


## The same for one arriving (rising with it) or dead (guttering out).
func _charge_of_figure(figure: EnemyCasts.Figure) -> float:
	var def := _defs[figure.type]
	var rests: Array = def.charge.get("rest", [1.0])
	if not figure.corpse:
		return _charge(figure.type, 1, figure.cast, null, 0)
	var left := clampf(1.0 - figure.cast.time / CHARGE_DIES, 0.0, 1.0)
	var flicker := 1.0 if sin(figure.cast.time * 23.0) + sin(figure.cast.time * 9.7) > -0.6 else 0.25
	return float(rests.back()) * left * flicker


## What a blow does to an enemy's body now: [offset, turn, whether its animation stands still].
func _jolted(slot: int, gen: int, type: int, delta: float, size: float) -> Array:
	var j: Array = _jolts[slot]
	j[1] += 0.0 if _paused else delta
	if j[0] != gen or j[1] >= JOLT_TIME:
		_jolts.erase(slot)
		return [Vector3.ZERO, Basis.IDENTITY, false]
	var dir: Vector3 = j[2]
	var power: float = j[3] * minf(1.0, EnemyWorld.KNOCK_RADIUS / maxf(_defs[type].radius * size, 0.1))
	if j[1] < JOLT_HOLD:
		return [dir * (0.06 * power * sin(j[1] * 190.0)), Basis.IDENTITY, true]
	var t: float = (j[1] - JOLT_HOLD) / (JOLT_TIME - JOLT_HOLD)
	# Out at once, back slowly, a little past upright.
	var swing := smoothstep(0.0, 0.12, t) * (1.0 - t) * cos(t * 4.5)
	var axis := Vector3.UP.cross(dir).normalized()
	return [dir * (JOLT_PUSH * power * swing), Basis(axis, JOLT_TILT * power * swing), false]


## Enemies' backs as one floor (BackField) for the predicted player, where they are drawn now: the player
## lands on what he sees. Built once a frame when first asked for, also for the replays after a correction.
## It holds those within BACKS_AROUND of the local player (all of them while there is none): a horde is thousands.
func backs() -> BackField:
	var frame := Engine.get_process_frames()
	if _backs_frame != frame:
		_backs_frame = frame
		_backs.clear()
		var now := Time.get_ticks_msec() / 1000.0
		var parent := get_parent()
		var hero: Player = (parent as World).local_player if parent is World else null
		var at := hero.position if hero else Vector3.ZERO
		var within := BACKS_AROUND * BACKS_AROUND if hero else INF
		for slot: int in (around(at, BACKS_AROUND) if hero else cur):
			var c: Array = cur[slot]
			var t: int = c[1]
			var newest: Vector3 = c[2]
			if (newest.x - at.x) * (newest.x - at.x) + (newest.z - at.z) * (newest.z - at.z) > within:
				continue
			if t < _defs.size() and appearances.of(slot, c[0]) == null:
				var a := _progress(c, now)
				var moving: Vector3 = (c[2] - c[5]) / float(c[8]) if a < _most(c) and not _paused else Vector3.ZERO
				_backs.add(_along(c, a), _defs[t].radius * _size(c), _defs[t].height * _size(c), moving)
	return _backs


## A climber's pitch, eased towards the wall it is on. The server faces a climber to the wall going up and
## away from it going down (EnemyWorld._climb), so heights alone tell which. Up off the level, it may be on
## another enemy: nose up, belly to it, while climbing its side; level on its back. Otherwise a level wall
## ahead higher than the enemy turns it nose up, one behind nose down; with neither it is dropping, level.
func _tilt(slot: int, type: int, p: Vector3, yaw: float, delta: float, size: float) -> float:
	var target := 0.0
	if p.y > _level.height_at(p.x, p.z) + ON_WALL:
		var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
		var body := _on_body(slot, p, fwd, _defs[type].radius * size)
		if body > 0:
			target = PI * 0.5
		elif body < 0:
			var ahead := p + fwd * Level.HCELL
			var behind := p - fwd * Level.HCELL
			if _level.height_at(ahead.x, ahead.z) > p.y:
				target = PI * 0.5
			elif _level.height_at(behind.x, behind.z) > p.y - ON_WALL:
				target = -PI * 0.5
	var tilt: float = _tilts.get(slot, target)
	tilt = lerpf(tilt, target, 1.0 - exp(-delta * TILT_RATE))
	_tilts[slot] = tilt
	return tilt


## Whether a climber at `p` looking along `fwd` is on another enemy (positions as last received):
## 1 climbing the side of one it touches ahead, whose back is above it; 0 standing on a back; -1 neither.
func _on_body(slot: int, p: Vector3, fwd: Vector3, radius: float) -> int:
	var frame := Engine.get_process_frames()
	# In a horde only those of the squares around; gathering all of them each frame would cost more than the rest.
	if _crowded:
		_bodies.clear()
		_bodies_frame = -1
		for s: int in _cells.near(p, radius + 2.0, 0.0):
			_add_body(s)
	elif _bodies_frame != frame:
		_bodies_frame = frame
		_bodies.clear()
		for s: int in cur:
			_add_body(s)
	var found := -1
	var cx := floori(p.x)
	var cz := floori(p.z)
	for z in range(cz - 2, cz + 3):
		for x in range(cx - 2, cx + 3):
			for s: int in _bodies.get(Vector2i(x, z), []):
				if s == slot:
					continue
				var c: Array = cur[s]
				var def := _defs[c[1]]
				var q: Vector3 = c[2]
				var d := Vector3(q.x - p.x, 0.0, q.z - p.z)
				var touch := def.radius * _size(c) + radius
				if d.length_squared() > touch * touch:
					continue
				var top := q.y + def.height * _size(c)
				if top > p.y + 0.15 and q.y < p.y + 0.5 and d.normalized().dot(fwd) > 0.3:
					return 1
				if absf(top - p.y) <= 0.15:
					found = 0
	return found


func _add_body(s: int) -> void:
	var t: int = cur[s][1]
	if t < _defs.size() and _defs[t].fly_height <= 0.0:
		var q: Vector3 = cur[s][2]
		var key := Vector2i(floori(q.x), floori(q.z))
		if _bodies.has(key):
			_bodies[key].append(s)
		else:
			_bodies[key] = [s]


## The enemy in `slot` died (`gen`: its generation, -1 for whichever was there last). It goes as EnemyDef.death
## and death_view say; by default its model's own death clip plays, or without one it burns away (EnemyBurn). blow:
## of the blow that killed it ({"dir", "force", "power", "stop"}, CombatFeel), which throws the body.
func die(slot: int, gen: int = -1, blow: Dictionary = {}) -> void:
	wake(slot)
	var c: Variant = cur.get(slot)
	if c == null or (gen >= 0 and c[0] != gen):
		c = _gone.get(slot)
		_gone.erase(slot)
		if c == null or (gen >= 0 and c[0] != gen):
			return
	elif _dead.get(slot, -1) == c[0]:
		return
	else:
		_dead[slot] = c[0]
	var t: int = c[1]
	if not _visuals or t >= _layers.size():
		return
	var def := _defs[t]
	var a := _progress(c, Time.get_ticks_msec() / 1000.0)
	var figure := EnemyCasts.Figure.new()
	figure.type = t
	figure.at = _along(c, a)
	figure.yaw = lerp_angle(c[6], c[3], a)
	figure.slot = slot
	figure.gen = c[0]
	figure.elite = c[12]
	figure.size = _size(c)
	casts.casts.erase(slot)
	_holds.erase(slot)
	var born := appearances.of(slot, c[0])
	if born:
		appearances.active.erase(slot)
	var told := {}
	if def.death_view.is_valid() or (_own and _own.has(slot)):
		told = {"def_id": def.id, "position": figure.at, "yaw": figure.yaw, "scale": _drawn_scale(c),
			"elite": _elites[figure.elite - 1].id if figure.elite in range(1, _elites.size() + 1) else "",
			"blow": blow.get("dir", Vector3.ZERO), "force": blow.get("force", 0), "lying": lying(slot) != null}
	if def.death_view.is_valid() and def.death_view.call(get_parent(), told):
		if _own:
			_own.drop(slot)
		return
	if def.death == "none":
		if _own:
			_own.drop(slot)
		return
	if _own and _own.die(slot, c[0], told):
		return
	# Killed half way into the world, it burns as it was: no death of its own, nothing thrown.
	var clip := "" if born else _death_clip(def, _anims[t], slot)
	figure.cast = EnemyCasts.make(clip, 0.0)
	figure.burn_time = EnemyBurn.duration(def.height * figure.size)
	if clip != "":
		# A boss lies where the ship is to come down: it goes as soon as it has fallen.
		var lies := 0.0 if not def.boss.is_empty() else EnemyCasts.CORPSE_TIME
		figure.burn_from = maxf(lies, _anims[t].clips[clip].duration() + (0.0 if def.boss.is_empty() else BOSS_LIES))
	else:
		figure.tilt = _tilts.get(slot, 0.0) if _climbs[t] else 0.0
		var p: Pose = _poses.get(slot)
		if _anims[t]:
			figure.frames = _instance_data(p) if p and p.gen == c[0] else _still(_anims[t])
	if born:
		figure.at += EnemyAppearView.body(born, slot)[0]
	var rests := figure.at
	if not born and not blow.is_empty() and def.boss.is_empty() and _may_throw(figure.at):
		figure.flight = BodyThrow.make(_level, figure.at, blow.dir, blow.force, _mass(def, figure.size),
			def.radius * _drawn_scale(c), def.height * _drawn_scale(c), clip == "", blow.get("power", 1.0))
		figure.flight.delay = blow.get("stop", 0.0)
		figure.burn_from = maxf(figure.burn_from, figure.flight.delay + figure.flight.flight() + BodyThrow.REST)
		rests = figure.flight.landing()
	casts.add_corpse(figure)
	var tracks: GroundTracks = (get_parent() as World).tracks if get_parent() is World else null
	if tracks:
		tracks.burnt_down(def, rests, _drawn_scale(c), figure.burn_from)


## Bodies in the air now.
func flying() -> int:
	var n := 0
	for figure in casts.figures:
		if figure.flight and figure.flight.flying(figure.cast.time):
			n += 1
	return n


## Whether one more body may be thrown: the "thrown bodies" setting and a busy fight (EffectLoad) limit them.
func _may_throw(at: Vector3) -> bool:
	var share := float(Settings.values.thrown_bodies)
	return share > 0.0 and EffectLoad.roll([at], share) and flying() < ceili(BodyThrow.MAX_FLYING * EffectLoad.level * share)


## As EnemyShoves.mass_of has it, for the looks.
func _mass(def: EnemyDef, size: float) -> float:
	if def.mass > 0.0:
		return def.mass * size * size
	var wide := def.radius * size / EnemyShoves.UNIT_RADIUS
	return maxf(wide * wide, 1.0)


## The clip an enemy dies with, "" for none: it burns.
func _death_clip(def: EnemyDef, anim: EnemyAnim, slot: int) -> String:
	if anim == null or def.death == "burn":
		return ""
	var state := def.death if def.death != "" else "death"
	# One that dies where it lies has a clip of its own for it.
	if lying(slot) and anim.has_own(state + "_down"):
		state += "_down"
	return AnimStates.pick(state, anim.clips, slot) if anim.has_own(state) else ""


func _still(anim: EnemyAnim) -> Color:
	var f := anim.idle.frames_at(0.0)
	return Color(f.x, f.y, f.z)


## An enemy of type `def_id` is on its way to `at`, there in `windup` seconds: shows it coming, if its model
## has a clip `anim_name` for that. land() hands the animation on to the enemy. `prelude`: a clip it starts with,
## getting up from where it slept (lie), facing `lay` until then; the figure that lay there is the one that gets up.
func arrive(def_id: String, anim_name: String, at: Vector3, yaw: float, windup: float, prelude: String = "",
		lay: float = NAN) -> void:
	for t in _anims.size():
		if _defs[t].id == def_id and _anims[t] and _anims[t].clips.has(anim_name):
			var figure: EnemyCasts.Figure
			for other in casts.figures:
				if other.dormant and other.type == t and other.at.distance_to(at) < 2.0:
					figure = other
			if figure == null:
				figure = EnemyCasts.Figure.new()
				casts.figures.append(figure)
			figure.dormant = false
			figure.type = t
			figure.at = at
			figure.yaw = yaw
			figure.turn_from = lay
			figure.prelude = prelude if _anims[t].clips.has(prelude) else ""
			figure.size = _defs[t].size_scale()
			figure.cast = EnemyCasts.make(anim_name, windup)


## A boss asleep where it will arrive, holding the last frame of its clip `anim_name` (which plays again whenever the
## figure's cast time is set back to 0). Returns the figure, for arrive() to wake; null without such a clip.
func lie(def_id: String, anim_name: String, at: Vector3, yaw: float) -> EnemyCasts.Figure:
	need(def_id)
	# (_anims is filled a type a frame while a match loads: it is asked again on the next one.)
	for t in _anims.size():
		if _defs[t].id != def_id or not _anims[t]:
			continue
		var figure := EnemyCasts.Figure.new()
		figure.type = t
		figure.at = at
		figure.yaw = yaw
		figure.size = _defs[t].size_scale()
		figure.dormant = true
		figure.cast = EnemyCasts.make(anim_name, 1e9, 0.0, 1e6)
		casts.figures.append(figure)
		return figure
	return null


## A body that is no enemy and stays: `anim_name` once from `since` seconds into it, then its end (World.lay_body).
## Null until the type's animation is loaded.
func lay_body(def_id: String, anim_name: String, at: Vector3, yaw: float, since: float,
		size: float) -> EnemyCasts.Figure:
	var figure := lie(def_id, anim_name, at, yaw)
	if figure:
		if size > 0.0:
			figure.size = size
		figure.dormant = false
		figure.corpse = true
		# It neither burns nor makes way for the next dead.
		figure.kept = true
		figure.burn_from = INF
		# With its strike's time for a windup, a clip that has one is played as it is written too.
		var strike := float(_anims[figure.type].socket_of(anim_name).get("time", 0.0))
		figure.cast = EnemyCasts.make(anim_name, strike, 0.0, since)
	return figure


## The arriving figure nearest to `at` (null: every one) is the enemy in `slot`.
func land(slot: int, at: Variant = null) -> void:
	var nearest: EnemyCasts.Figure
	for figure in casts.figures:
		if not figure.corpse:
			if at == null:
				figure.slot = slot
			elif figure.slot < 0 and (nearest == null
					or figure.at.distance_squared_to(at) < nearest.at.distance_squared_to(at)):
				nearest = figure
	if nearest:
		nearest.slot = slot


## A moment worth a reaction (a boss's new phase): plays the clip of `state` when the enemy next stands, if
## its model has one of its own.
func react(slot: int, state: String) -> void:
	wake(slot)
	var p: Pose = _poses.get(slot)
	if p:
		p.wanted = state
		p.wanted_time = REACT_WAIT


## Advances an enemy's animation and returns its instance data: (frame a, frame b, blend). The state goes
## to a clip through EnemyAnim.clip(), so a model without a clip plays its nearest stand-in (AnimStates).
## "attack" plays once per new attack and "hurt" once per hit; otherwise the movement picks the state:
## "idle", "walk" or "run" by the enemy's speed on the ground, and for a flyer "fly_up" or "fly_down" when it
## climbs or sinks, "walk" when it flies along, "hover" when it holds still.
func _animate(slot: int, c: Array, anim: EnemyAnim, size: float, flies: bool, delta: float) -> Color:
	var bearing := _bearing_of(c[1], c[4])
	var p: Pose = _poses.get(slot)
	if p == null or p.gen != c[0]:
		p = Pose.new()
		p.gen = c[0]
		p.attack = c[10]
		p.bearing = bearing
		p.clip = anim.bearing_clip("idle", bearing)
		p.time = _phase(slot, p.clip)
		_poses[slot] = p
	elif bearing != p.bearing:
		if bearing > p.bearing:
			p.wanted = "roar"
			p.wanted_time = REACT_WAIT
		p.bearing = bearing
	var born: EnemyAppearView.Appearance = appearances.of(slot, c[0]) if not appearances.active.is_empty() else null
	if born:
		# Nothing else plays while it comes into the world: its own clip, or it stands.
		p.attack = c[10]
		p.hurt = false
		if born.clip:
			p.clip = born.clip
			p.time = born.clip.duration() * born.share()
			p.fade = 1.0
			return _instance_data(p)
	var speed: float = c[11]
	p.wanted_time -= delta
	p.stagger_rest -= delta
	var cast := casts.pose(slot, c[0], anim) if casts.casts.has(slot) else []
	if not cast.is_empty():
		# The telegraphed attack is the whole show: the server counts it as an attack too.
		p.attack = c[10]
		p.hurt = false
		if p.clip != cast[0]:
			_play(p, cast[0], cast[1])
		p.time = cast[1]
		p.fade = minf(p.fade + delta / p.fade_time, 1.0)
		return _instance_data(p)
	# A one-shot clip (the attack, a hurt) plays to its end before the movement takes over again.
	var one_shot := (p.clip == anim.attack or p.clip == p.reaction) and not p.clip.loop \
			and p.time < p.clip.duration()
	var attacking := one_shot and p.clip == anim.attack
	if attacking:
		p.hurt = false  # the blow goes on through a hit
	if p.attack != c[10]:
		p.attack = c[10]
		p.hurt = false
		_play(p, anim.attack, 0.0)
	elif p.hurt and not attacking:
		p.hurt = false
		var hurt := anim.pick("hurt", slot + p.gen)
		if hurt:
			p.reaction = hurt
			_play(p, hurt, 0.0)
	elif p.wanted != "" and p.wanted_time > 0.0 and not one_shot and speed < WALK_SPEED \
			and anim.has_own(p.wanted):
		p.reaction = anim.pick(p.wanted, slot + p.gen)
		if p.wanted == "stagger":
			p.stagger_rest = STAGGER_REST
		p.wanted = ""
		_play(p, p.reaction, 0.0)
	elif not one_shot:
		var next := anim.bearing_clip(_moving_state(p, c, anim, size, flies), p.bearing)
		if next != p.clip:
			_play(p, next, _phase(slot, next) if next.loop else 0.0)
	# Feet keep pace with the ground: a slowed enemy walks slowly, a big one takes longer strides.
	var rate := 1.0
	if p.clip.loop and p.clip.speed > 0.0:
		rate = clampf(speed / (p.clip.speed * size), 0.5, 2.0)
	p.time += delta * rate
	p.fade = minf(p.fade + delta / p.fade_time, 1.0)
	return _instance_data(p)


## (frame a, frame b, blend) of a pose, cross-fading from the clip before.
func _instance_data(p: Pose) -> Color:
	var f := p.clip.frames_at(p.time)
	if p.fade < 1.0:
		return Color(p.from, f.y if f.z > 0.5 else f.x, p.fade, 0.0)
	return Color(f.x, f.y, f.z, 0.0)


## The movement state of an enemy now (see _animate).
func _moving_state(p: Pose, c: Array, anim: EnemyAnim, size: float, flies: bool) -> String:
	var speed: float = c[11]
	var walking := p.clip == anim.move or p.clip == anim.clip("run") or p.clip.speed > 0.0
	var moving := speed > (STOP_SPEED if walking else WALK_SPEED)
	if flies:
		var climb: float = ((c[2] as Vector3).y - (c[5] as Vector3).y) / maxf(float(c[8]), 0.001)
		# A model with nothing for climbing or sinking but idle keeps flying along with its walk.
		if climb > FLY_CLIMB_FROM and not (moving and anim.clip("fly_up") == anim.idle):
			return "fly_up"
		if climb < -FLY_CLIMB_FROM and not (moving and anim.clip("fly_down") == anim.idle):
			return "fly_down"
		return "walk" if moving else "hover"
	if not moving:
		return "idle"
	# A model with a run of its own runs when it goes much faster than its walk was made for.
	if anim.move.speed > 0.0 and speed > anim.move.speed * size * RUN_FROM and _runs[c[1]]:
		return "run"
	return "walk"


func _play(p: Pose, clip: EnemyAnim.Clip, time: float) -> void:
	if p.fade > 0.5:  # otherwise the drawn pose is still mostly the one faded from
		var f := p.clip.frames_at(p.time)
		p.from = f.y if f.z > 0.5 else f.x
	p.fade = 0.0
	p.fade_time = BEARING_FADE if p.bearing > 1 else FADE_TIME
	p.clip = clip
	p.time = time


## How worn down an enemy of `type` with `health` (share) left looks: 1 whole, 2 under the first of its bearings...
func _bearing_of(type: int, health: float) -> int:
	var out := 1
	for below: float in _defs[type].bearings:
		if health < below:
			out += 1
	return out


## Spreads a looping clip over a crowd, so it doesn't step and breathe as one.
func _phase(slot: int, clip: EnemyAnim.Clip) -> float:
	return fposmod(slot * 0.618, 1.0) * clip.duration()


func _mesh_for(def: EnemyDef) -> Mesh:
	var m := PrismMesh.new()
	m.size = Vector3(def.radius * 1.8, def.height, def.radius * 2.6)
	return m
