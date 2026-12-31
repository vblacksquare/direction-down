extends Node3D
## Client: the picture of the Threshold's sky, made by threshold_hole.gd as the level is dressed: the black hole on a
## quad behind everything, and the light of the land as the hole gives it. It keeps its own clock, so that a pause holds
## it, and eases to what it was last told.

## It is leaving the tree.
signal gone(view: Node)

const Site := preload("threshold_site.gd")
const Table := preload("threshold_hole_table.gd")
const Vista := preload("threshold_hole_vista.gd")
const Debris := preload("threshold_debris.gd")
const HOLE := "res://mods/core/threshold_hole.gdshader"
const SKY := "res://mods/core/threshold_hole_sky.gdshader"
## Every shader the view and what hangs round it draw with (threshold_hole.gd warms them up); the sky's own lights the
## land and is made with the level.
const SHADERS := [HOLE, Debris.DEBRIS, Debris.DUST, Vista.SHADER]
## Seconds a pull takes to set in, and to let go.
const RISE := 0.45
const FALL := 1.6
## Metres from the camera the hole's light throws shadows: the station is long.
const SHADOW_REACH := 430.0
## How fast what is shown follows what was said, a second; a view younger than FRESH seconds, or told of a jump of more
## than LEAP, is there at once (a late joiner).
const FOLLOW := 2.2
const FRESH := 1.5
const LEAP := 0.2
## What the light turns to at the end: the key to an ember, the shade to ash (a blue shade under a red key is purple).
const EMBER := Color(0.93, 0.47, 0.16)
const ASH := Color(0.47, 0.47, 0.47)

## The match is paused: nothing moves.
var held := false
## 0 to 1: the hole gone quiet (the watch relieved). Set by the picture of that ending.
var calm := 0.0
## Below 0: nothing. Else the share shown whatever is told: the station is held (keep).
var kept := -1.0

## Its own seconds, for what drifts; faster while the hole pulls.
var clock := 0.0
var _age := 0.0
var _want := 0.0
var _shown := 0.0
var _pull_to := 0.0
var _pull_left := 0.0
var _pulling := 0.0

var _level: Level
var _env: Environment
var _sun: DirectionalLight3D
var _hole: ShaderMaterial
var _lit_as_told := true
var _vista: Vista
var _debris: Debris


func setup(ctx: Dictionary) -> void:
	_level = ctx.level
	_env = ctx.environment
	_sun = ctx.sun
	var sky := ShaderMaterial.new()
	sky.shader = load(SKY)
	ctx.materials.sky = sky
	# The sky still lights the land, but is not drawn: the quad is all that is seen of it.
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color.BLACK
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	# The haze is warm only towards the hole, and does not pool under the decks as a meadow's does.
	_env.fog_sun_scatter = 0.1
	_env.fog_height_density = 0.0
	_make_hole()
	_vista = Vista.new()
	add_child(_vista)
	_debris = Debris.new()
	add_child(_debris)
	_update()
	_clear_far_land()


func pull(amount: float, seconds: float) -> void:
	_pull_to = maxf(amount, _pull_to if _pull_left > 0.0 else 0.0)
	_pull_left = maxf(seconds, _pull_left)


func swallow(share: float) -> void:
	var leap := absf(share - _want) > LEAP
	_want = share
	if kept < 0.0 and (leap or _age < FRESH):
		_shown = share
		_update()


## The station is shown swallowed this far and no further than that, at once, while the finale's clock may go on saying
## otherwise; below 0 lets it follow what is told again.
func keep(share: float) -> void:
	if share == kept:
		return
	kept = share
	_shown = share if share >= 0.0 else _want
	_update()


## The share of the station swallowed that is on screen now.
func shown() -> float:
	return _shown


## No far land: nothing is out there but the drop. (The graphics settings show it again as they are applied.)
func _clear_far_land() -> void:
	for named: String in ["Vista", "FarGround"]:
		var land := _level.get_node_or_null(named) as Node3D
		if land:
			land.visible = false


## The station seen from its far end has its long shadows too: without them it is one flat colour, every top of it
## lit. (The graphics settings put the game's own reach back as they are applied.)
func _reach_shadows() -> void:
	if int(Settings.values.shadows) <= Graphics.SHADOWS_LOW or _sun.directional_shadow_max_distance == SHADOW_REACH:
		return
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	_sun.directional_shadow_max_distance = SHADOW_REACH
	# Near the camera the splits stay as fine as the game's own reach makes them.
	_sun.directional_shadow_split_1 = 14.0 / SHADOW_REACH
	_sun.directional_shadow_split_2 = 40.0 / SHADOW_REACH
	_sun.directional_shadow_split_3 = 130.0 / SHADOW_REACH


func _process(delta: float) -> void:
	_clear_far_land()
	_reach_shadows()
	# No mist in this air (threshold_air.gd), so none is worked out; the graphics settings turn it back on as applied.
	_env.volumetric_fog_enabled = false
	if not held:
		advance(delta)


## How hard it pulls on screen now, 0 to 1.
func pulling() -> float:
	return _pulling


## Moves the picture on by `delta` seconds (also for tools and tests).
func advance(delta: float) -> void:
	_age += delta
	_pull_left = maxf(_pull_left - delta, 0.0)
	var target := _pull_to if _pull_left > 0.0 else 0.0
	_pulling = move_toward(_pulling, target, delta / (RISE if target > _pulling else FALL))
	# Everything runs harder as it pulls and as it swallows, and settles when the watch is relieved.
	clock += delta * (1.0 + 6.0 * _pulling + 2.5 * _shown) * (1.0 - 0.8 * calm)
	var want := kept if kept >= 0.0 else _want
	_shown = lerpf(_shown, want, 1.0 - exp(-FOLLOW * delta))
	if absf(_shown - want) < 0.001:
		_shown = want
	_update()


func _update() -> void:
	if _hole == null:
		return
	_hole.set_shader_parameter("clock", clock)
	_hole.set_shader_parameter("boost", _pulling)
	_hole.set_shader_parameter("dusk", _shown)
	_hole.set_shader_parameter("calm", calm)
	_hole.set_shader_parameter("plain", not bool(Settings.values.far_scenery))
	_vista.show_state(clock, _shown, _pulling, calm)
	_debris.show_state(clock, _shown, _pulling, calm)
	_light()


## The light of the land as the hole has it now: a swell as it pulls, from gold to ember and out as it swallows. The
## game's own numbers are left alone until there is something to say (the weather writes them too).
func _light() -> void:
	var still := _pulling <= 0.0 and _shown <= 0.0 and calm <= 0.0
	if still and _lit_as_told:
		return
	_lit_as_told = still
	var air := _level.air
	# The decks stay readable while the fight goes on: the light only goes out with the last of the station.
	var out := smoothstep(0.72, 1.0, _shown)
	var spent := smoothstep(0.1, 0.75, _shown)
	var warm := 1.0 + 0.7 * _pulling - 0.35 * calm
	_sun.light_energy = air.sun_energy * warm * lerpf(1.0, 0.12, out)
	_sun.light_color = (air.sun_color as Color).lerp(EMBER, spent)
	_env.ambient_light_color = ASH
	_env.ambient_light_sky_contribution = 1.0 - 0.7 * spent
	_env.ambient_light_energy = air.ambient_energy * lerpf(1.0, 0.1, out) * (1.0 - 0.15 * calm)
	var fill := _level.get_node_or_null("Fill") as DirectionalLight3D
	if fill:
		fill.light_color = (air.fill_color as Color).lerp(ASH, spent)
		fill.light_energy = air.fill_energy * lerpf(1.0, 0.1, out)


func _make_hole() -> void:
	_hole = ShaderMaterial.new()
	_hole.shader = load(HOLE)
	_hole.set_shader_parameter("lens", Table.lens())
	_hole.set_shader_parameter("streaks", Table.streaks())
	_hole.set_shader_parameter("cloud", Table.cloud())
	_hole.set_shader_parameter("hole_dir", Site.HOLE_DIR.normalized())
	_hole.set_shader_parameter("radius", Site.HOLE_RADIUS)
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	var sheet := MeshInstance3D.new()
	sheet.name = "Sky"
	sheet.mesh = quad
	sheet.material_override = _hole
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The shader puts it over the whole view: always drawn.
	sheet.custom_aabb = AABB(Vector3.ONE * -8000.0, Vector3.ONE * 16000.0)
	add_child(sheet)


func _exit_tree() -> void:
	gone.emit(self)
