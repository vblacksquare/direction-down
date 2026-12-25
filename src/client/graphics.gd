class_name Graphics
## Client: the graphics quality settings: the presets, what they change, and the renderer choice.
## The values live in Settings; the level, the menu stage and the enemy view watch Settings.graphics_revision
## and re-apply themselves, so a change shows without a restart. Only the renderer needs one.

## The settings a preset sets. "high" is the look the game always had, and the default.
const PRESET_KEYS: Array[String] = ["grass_density", "scatter_density", "detail_distance", "far_scenery",
	"shadows", "ssao", "volumetric_fog", "bloom", "render_scale", "antialiasing",
	"outlines", "particle_amount", "ambient_life", "thrown_bodies",
	"cloud_shadows", "ground_clumps", "dynamic_resolution"]
## Preset settings that are no part of the look: changing them alone does not make the preset "custom", so a file
## saved before they existed still shows its preset.
const BESIDE_THE_LOOK: Array[String] = ["dynamic_resolution"]
const PRESET_ORDER: Array[String] = ["low", "medium", "high"]
const PRESETS := {
	"low": {"grass_density": 0.3, "scatter_density": 0.35, "detail_distance": 0.5, "far_scenery": false,
		"shadows": 0, "ssao": false, "volumetric_fog": false, "bloom": false, "render_scale": 0.7, "antialiasing": 0,
		"outlines": true, "particle_amount": 0.35, "ambient_life": false, "thrown_bodies": 0.0, "cloud_shadows": false,
		"ground_clumps": false, "dynamic_resolution": true},
	"medium": {"grass_density": 0.6, "scatter_density": 0.7, "detail_distance": 0.75, "far_scenery": true,
		"shadows": 1, "ssao": false, "volumetric_fog": false, "bloom": true, "render_scale": 0.85, "antialiasing": 1,
		"outlines": true, "particle_amount": 0.7, "ambient_life": true, "thrown_bodies": 0.5,
		"dynamic_resolution": true},
	"high": {},  # the defaults of Settings.SCHEMA
}
const CUSTOM := "custom"
## Values of the "shadows" setting.
const SHADOWS_OFF := 0
const SHADOWS_LOW := 1
## What the values of the "antialiasing" setting mean. Thin blades of grass crawl without it.
const MSAA: Array[Viewport.MSAA] = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X]
## Values of the "renderer" setting, as Godot names the rendering methods. The Compatibility (OpenGL)
## renderer is not offered: the game's shaders have never been compiled by it.
const RENDERERS: Array[String] = ["forward_plus", "mobile"]
## The project setting the renderer is chosen by, and the file Godot reads it from at start
## (application/config/project_settings_override in project.godot; this works in exported builds too).
const RENDERER_SETTING := "renderer/rendering_method"
const DEFAULT_OVERRIDE := "user://override.cfg"

## Tests write another file, so that they never touch the player's.
static var override_path := DEFAULT_OVERRIDE
## Tests set this to see the effects a headless run has no renderer for.
static var force_renderer := false
## The most of the window's resolution the 3D picture is drawn at now (DynamicResolution); 1: as the setting says.
static var held_scale := 1.0
static var _refresh_rate := -1.0  # below 0: not asked yet


static func preset_values(id: String) -> Dictionary:
	var out := {}
	for name in PRESET_KEYS:
		out[name] = PRESETS[id].get(name, Settings.SCHEMA[name][1])
	return out


## The preset that `values` match, or CUSTOM.
static func preset_of(values: Dictionary) -> String:
	for id in PRESET_ORDER:
		var preset := preset_values(id)
		if PRESET_KEYS.all(func(name: String) -> bool:
				return name in BESIDE_THE_LOOK or is_equal_approx(float(values[name]), float(preset[name]))):
			return id
	return CUSTOM


static func has_renderer() -> bool:
	return force_renderer or DisplayServer.get_name() != "headless"


## Ambient occlusion and volumetric fog exist in the Forward+ renderer only.
static func full_renderer() -> bool:
	return RenderingServer.get_current_rendering_method() not in ["mobile", "gl_compatibility"]


## A particle count scaled by the "particle amount" setting.
static func particles(count: int) -> int:
	return maxi(1, roundi(count * float(Settings.values.particle_amount)))


## Render scale, antialiasing and the size of the sun's shadow map: what belongs to the window, not to a scene.
static func apply_global() -> void:
	GroundColors.shade()
	var tree := Engine.get_main_loop() as SceneTree
	if tree and tree.root:
		apply_scale(tree.root)
		tree.root.msaa_3d = MSAA[int(Settings.values.antialiasing)]
	var size: int = ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/size", 4096)
	if int(Settings.values.shadows) == SHADOWS_LOW:
		size /= 2
	RenderingServer.directional_shadow_atlas_set_size(size, true)


## The resolution of the 3D picture: the setting's, or less while DynamicResolution holds it down. The interface is
## always drawn at the window's own.
static func apply_scale(viewport: Viewport) -> void:
	var scale := minf(float(Settings.values.render_scale), held_scale)
	viewport.scaling_3d_mode = upscaler(scale)
	viewport.scaling_3d_scale = scale


## How many pictures a second the screen shows, 0 when it does not tell. Asked of the system once and kept: on macOS
## the question goes to another process, and in a busy frame the answer took one to forty milliseconds.
static func refresh_rate() -> float:
	if _refresh_rate < 0.0:
		_refresh_rate = maxf(DisplayServer.screen_get_refresh_rate(), 0.0) if DisplayServer.get_name() != "headless" else 0.0
	return _refresh_rate


## The window may be on another screen now, or the screen in another mode: it is asked again.
static func forget_screen() -> void:
	_refresh_rate = -1.0


## What brings a smaller 3D picture up to the window's size: the sharpest upscaler that costs little, MetalFX where the
## card has it, else FSR 1. The Compatibility renderer has neither.
static func upscaler(scale: float) -> Viewport.Scaling3DMode:
	if scale > 0.99 or not has_renderer() or RenderingServer.get_current_rendering_method() == "gl_compatibility":
		return Viewport.SCALING_3D_MODE_BILINEAR
	var device := RenderingServer.get_rendering_device()
	if device != null and device.has_feature(RenderingDevice.SUPPORTS_METALFX_SPATIAL):
		return Viewport.SCALING_3D_MODE_METALFX_SPATIAL
	return Viewport.SCALING_3D_MODE_FSR


## The "shadows" setting on a sun whose full-quality shadows reach `distance` metres with `mode`.
static func apply_sun(sun: DirectionalLight3D, distance: float, mode: DirectionalLight3D.ShadowMode) -> void:
	var quality := int(Settings.values.shadows)
	sun.shadow_enabled = quality != SHADOWS_OFF
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if quality == SHADOWS_LOW else mode
	sun.directional_shadow_max_distance = distance * (0.45 if quality == SHADOWS_LOW else 1.0)


## Writes the chosen renderer where Godot reads it at the next start. Other lines of that file are kept.
static func write_renderer(choice: int) -> void:
	var cfg := ConfigFile.new()
	var existed := cfg.load(override_path) == OK
	if choice > 0 and choice < RENDERERS.size():
		cfg.set_value("rendering", RENDERER_SETTING, RENDERERS[choice])
	elif existed and cfg.has_section_key("rendering", RENDERER_SETTING):
		cfg.erase_section_key("rendering", RENDERER_SETTING)
	else:
		return
	if cfg.get_sections().is_empty():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(override_path))
		return
	var err := cfg.save(override_path)
	if err != OK:
		push_warning("cannot save the renderer choice to %s: %s" % [override_path, error_string(err)])


## True when the chosen renderer is not the one running: it starts with the next launch.
static func renderer_pending() -> bool:
	var current := RenderingServer.get_current_rendering_method()
	return current in RENDERERS and current != RENDERERS[int(Settings.values.renderer)]
