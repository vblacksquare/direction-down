class_name Settings
## The player's settings: controls, screen, sound and hit feedback, plus key bindings. Client only.
## Saved to user://settings.cfg, a ConfigFile (readable text) with a version number for migrations.
## SettingsMenu edits them; the game reads `values` where it needs them (mouse, camera, effects).
##
## Test switch: --settings=PATH reads and writes another file. Bots and --write-movie recordings
## without it use the defaults and save nothing, so tests don't depend on the user's settings.

const VERSION := 4
const DEFAULT_PATH := "user://settings.cfg"
## name -> [section, default, min, max, step]; min, max and step only for numbers.
## The order is the order of the settings menu. The "graphics" ones are what Graphics presets set (the
## renderer aside); their defaults are the "high" preset.
const SCHEMA := {
	# A locale of Mods.languages(), "": the system's.
	"language": ["screen", ""],
	# Accessibility (Access). Sizes of the interface and of the texts.
	"ui_scale": ["access", 1.0, 0.8, 1.5, 0.05],
	"text_scale": ["access", 1.0, 0.8, 1.5, 0.05],
	# Turns off what CALMED names; their own values are kept for when it is off again.
	"calm": ["access", false],
	"flashes": ["access", true],
	"distortions": ["access", true],
	"menu_motion": ["access", true],
	# Access.NONE, PROTAN, DEUTAN, TRITAN.
	"colorblind": ["access", 0, 0, 3, 1],
	# 0: the game's own, then Access.DANGER_CHOICES.
	"danger_color": ["access", 0, 0, 5, 1],
	"color_marks": ["access", true],
	"subtitles": ["access", false],
	"crosshair_size": ["access", 1.0, 0.5, 3.0, 0.1],
	# 0: the interface's, then Access.CROSSHAIR_CHOICES.
	"crosshair_color": ["access", 0, 0, 5, 1],
	"crosshair_outline": ["access", 1.0, 0.0, 3.0, 0.5],
	"enemy_outline": ["access", false],
	"pickup_outline": ["access", false],
	# Keys that are pressed once to start and again to stop, instead of held.
	"toggle_sprint": ["controls", false],
	"toggle_crouch": ["controls", false],
	"toggle_aim": ["controls", false],
	"toggle_sheet": ["controls", true],
	"toggle_wheel": ["controls", false],
	"mouse_sensitivity": ["controls", 1.0, 0.1, 5.0, 0.05],
	"invert_y": ["controls", false],
	# FirstHints: what to press, shown the first time it is needed.
	"hints": ["controls", true],
	"pad_sens_x": ["gamepad", 1.0, 0.2, 3.0, 0.05],
	"pad_sens_y": ["gamepad", 1.0, 0.2, 3.0, 0.05],
	"pad_invert_x": ["gamepad", false],
	"pad_invert_y": ["gamepad", false],
	# The response of the camera stick: 1 linear, higher is finer near the middle.
	"pad_curve": ["gamepad", 1.8, 1.0, 3.0, 0.1],
	"pad_deadzone_left": ["gamepad", 0.2, 0.05, 0.5, 0.01],
	"pad_deadzone_right": ["gamepad", 0.15, 0.05, 0.5, 0.01],
	# The camera on the left stick, walking on the right one.
	"pad_swap_sticks": ["gamepad", false],
	# 0: off. Only with a gamepad; the client turns the camera, the server checks hits as ever.
	"pad_aim_assist": ["gamepad", 0.5, 0.0, 1.0, 0.05],
	# A click of the stick keeps running until the stick is let go.
	"pad_sprint_toggle": ["gamepad", true],
	"pad_rumble": ["gamepad", true],
	"pad_rumble_strength": ["gamepad", 1.0, 0.0, 1.0, 0.05],
	# PadGlyphs: by the pad's name, Xbox, PlayStation.
	"pad_glyphs": ["gamepad", 0, 0, 2, 1],
	"fov": ["screen", 80.0, 60.0, 110.0, 1.0],
	"fullscreen": ["screen", false],
	# The opening before the first run (IntroScreen).
	"intro": ["screen", true],
	"vsync": ["screen", true],
	# 0: no limit.
	"max_fps": ["screen", 0, 0, 300, 10],
	"grass_density": ["graphics", 1.0, 0.0, 1.0, 0.05],
	"scatter_density": ["graphics", 1.0, 0.0, 1.0, 0.05],
	"detail_distance": ["graphics", 1.0, 0.4, 1.0, 0.05],
	# The far scenery (planet, vista), ambient occlusion and the ground mist (volumetric fog).
	"far_scenery": ["graphics", true],
	# Graphics.SHADOWS_*: off, low, full.
	"shadows": ["graphics", 2, 0, 2, 1],
	"ssao": ["graphics", true],
	# Broad shadows of passing clouds over the land (the world shaders).
	"cloud_shadows": ["graphics", true],
	# Tussocks, moss, bare earth, stones and drifts of flowers in the near ground.
	"ground_clumps": ["graphics", true],
	"volumetric_fog": ["graphics", true],
	"bloom": ["graphics", true],
	"render_scale": ["graphics", 1.0, 0.5, 1.0, 0.05],
	# DynamicResolution: the 3D scale goes down from render_scale while the card cannot hold target_fps.
	"dynamic_resolution": ["graphics", false],
	"target_fps": ["graphics", 60, 30, 240, 6],
	# Graphics.MSAA: off, 2x, 4x.
	"antialiasing": ["graphics", 2, 0, 2, 1],
	"outlines": ["graphics", true],
	"particle_amount": ["graphics", 1.0, 0.25, 1.0, 0.05],
	"ambient_life": ["graphics", true],
	# The share of BodyThrow's limit: dead bodies flung by the last blow; 0: they drop where they stood.
	"thrown_bodies": ["graphics", 1.0, 0.0, 1.0, 0.25],
	# Graphics.RENDERERS; read by Godot at start.
	"renderer": ["graphics", 0, 0, 1, 1],
	"master_volume": ["sound", 1.0, 0.0, 1.0, 0.05],
	"music_volume": ["sound", 1.0, 0.0, 1.0, 0.05],
	"sfx_volume": ["sound", 1.0, 0.0, 1.0, 0.05],
	"ambience_volume": ["sound", 1.0, 0.0, 1.0, 0.05],
	"mono": ["sound", false],
	"damage_numbers": ["effects", true],
	"enemy_bars": ["effects", true],
	# The chat and its quick phrases.
	"chat": ["effects", true],
	"hit_marker": ["effects", true],
	"hit_flash": ["effects", true],
	"camera_shake": ["effects", true],
	# How strong the camera's recoil and hit stop are (CombatFeel); 0: off.
	"camera_kick": ["effects", 1.0, 0.0, 1.0, 0.1],
	"hit_stop": ["effects", 1.0, 0.0, 1.0, 0.1],
	"effects_intensity": ["effects", 1.0, 0.0, 1.0, 0.05],
	# EffectLoad: fewer and dimmer decorative effects when a fight gets too busy.
	"auto_effects": ["effects", true],
}
## What "calm" turns off: setting -> its value then. Names that are no setting here are skipped.
const CALMED := {"flashes": false, "distortions": false, "menu_motion": false, "camera_shake": false,
	"hit_flash": false, "camera_kick": 0.0, "hit_stop": 0.0}
## Numbers shown as a list to choose from: name -> translation keys, one per value from 0.
const CHOICES := {
	"shadows": ["SETTING_SHADOWS_OFF", "SETTING_SHADOWS_LOW", "SETTING_SHADOWS_HIGH"],
	"antialiasing": ["SETTING_ANTIALIASING_OFF", "SETTING_ANTIALIASING_2X", "SETTING_ANTIALIASING_4X"],
	"renderer": ["SETTING_RENDERER_FORWARD", "SETTING_RENDERER_MOBILE"],
	"pad_glyphs": ["SETTING_PAD_GLYPHS_AUTO", "SETTING_PAD_GLYPHS_XBOX", "SETTING_PAD_GLYPHS_PS"],
	"colorblind": ["SETTING_COLORBLIND_OFF", "SETTING_COLORBLIND_PROTAN", "SETTING_COLORBLIND_DEUTAN",
		"SETTING_COLORBLIND_TRITAN"],
	"danger_color": ["SETTING_DANGER_COLOR_GAME", "COLOR_ORANGE", "COLOR_YELLOW", "COLOR_MAGENTA", "COLOR_CYAN",
		"COLOR_WHITE"],
	"crosshair_color": ["SETTING_DANGER_COLOR_GAME", "COLOR_WHITE", "COLOR_GREEN", "COLOR_YELLOW", "COLOR_CYAN",
		"COLOR_MAGENTA"],
}
## Settings that take effect with the next start of the game.
const RESTART: Array[String] = ["renderer"]
## Where version 1 kept settings that have moved since: name -> its section then.
const MOVED_FROM_V1 := {"ssao": "screen", "volumetric_fog": "screen", "far_scenery": "screen"}
## Abilities that have changed places since a version: [version, one, its key then, its gamepad button, the other, ...]. An
## ability's key is saved as soon as it is met (AbilityBinds.ensure), so the new defaults alone would reach nobody who has
## played the hero.
const SWAPPED := [[4, "ability_ignition", "mouse:1", "axis:5:1", "ability_artery", "mouse:2", "axis:4:1"]]
## Sound buses the volumes control; sounds should play on "Music" or "SFX".
const BUSES := {"master_volume": "Master", "music_volume": "Music", "sfx_volume": "SFX",
	"ambience_volume": "Ambience"}

## name -> current value.
static var values: Dictionary = defaults()
## Input action -> saved binding (Binds.encode text, "" for none). Abilities are "ability_<id>".
static var bindings: Dictionary = {}
## The same for the gamepad ("joy:0", "axis:5:1").
static var pad_bindings: Dictionary = {}
## Mods' own settings, "mod.id" -> value as saved (ModSettings cleans them). Those of a mod that is off are kept.
static var mods: Dictionary = {}
static var path := DEFAULT_PATH
static var read_only := false
## Grows with every change of a graphics setting; whoever draws by them compares it to the last one seen.
static var graphics_revision := 0
## The player offered the accessibility presets already (at the first start); kept in the file's "meta".
static var offered := false
## While "calm" is on: what the player chose for the settings it turns off.
static var _chosen: Dictionary = {}


static func defaults() -> Dictionary:
	var out := {}
	for name: String in SCHEMA:
		out[name] = SCHEMA[name][1]
	return out


## Reads the settings file (`p`, or the default one); missing or broken values get their defaults.
static func load_file(p: String = "") -> void:
	read_only = p == "" and not Net.has_arg("settings") and (Net.has_arg("bot") or OS.has_feature("movie"))
	path = p if p != "" else Net.arg("settings", DEFAULT_PATH)
	values = defaults()
	bindings = {}
	pad_bindings = {}
	mods = {}
	_chosen = {}
	offered = false
	graphics_revision += 1
	if read_only:
		return
	var cfg := ConfigFile.new()
	if not FileAccess.file_exists(path):
		_start_for_machine()
	if cfg.load(path) != OK:
		return
	# Version 2 added the graphics settings; what a version 1 file lacks keeps its default, today's look.
	var version := int(cfg.get_value("meta", "version", 1))
	for name: String in SCHEMA:
		var section: String = SCHEMA[name][0]
		if version < 2:
			section = MOVED_FROM_V1.get(name, section)
		if cfg.has_section_key(section, name):
			values[name] = clean(name, cfg.get_value(section, name))
	if cfg.has_section("keys"):
		for action in cfg.get_section_keys("keys"):
			bindings[action] = str(cfg.get_value("keys", action))
	if cfg.has_section("mods"):
		for key in cfg.get_section_keys("mods"):
			mods[key] = cfg.get_value("mods", key)
	if cfg.has_section("pad_keys"):
		for action in cfg.get_section_keys("pad_keys"):
			pad_bindings[action] = str(cfg.get_value("pad_keys", action))
	# Before version 3 the game spoke Russian only: whoever has played it so is not switched to the system's language.
	if version < 3 and values.language == "":
		values.language = Mods.MAIN_LANGUAGE
	for swap: Array in SWAPPED:
		if version < int(swap[0]):
			_swap(bindings, swap[1], swap[2], swap[4], swap[5])
			_swap(pad_bindings, swap[1], swap[3], swap[4], swap[6])
	offered = bool(cfg.get_value("meta", "access_offered", false))
	_apply_calm()


## Two actions trade their saved keys, if both still have the ones the game gave them: a player's own choice stays.
static func _swap(saved: Dictionary, one: String, one_had: String, other: String, other_had: String) -> void:
	if saved.get(one) == one_had and saved.get(other) == other_had:
		saved[one] = other_had
		saved[other] = one_had


## With no settings saved yet the graphics start with the preset that suits the machine (MachinePreset). Nothing a
## player has chosen is ever changed: a file that is there, whatever it holds, is taken as it is.
static func _start_for_machine() -> void:
	# Recordings keep the default look on every machine.
	if not Graphics.has_renderer() or Net.has_arg("autoplay"):
		return
	var id := MachinePreset.detect()
	var preset := Graphics.preset_values(id)
	for name: String in preset:
		values[name] = preset[name]
	print("[client] first start: the %s graphics preset for %s" % [id, RenderingServer.get_video_adapter_name()])


static func save() -> void:
	if read_only:
		return
	var cfg := ConfigFile.new()
	cfg.set_value("meta", "version", VERSION)
	cfg.set_value("meta", "access_offered", offered)
	for name: String in SCHEMA:
		cfg.set_value(SCHEMA[name][0], name, _chosen.get(name, values[name]))
	for action: String in bindings:
		cfg.set_value("keys", action, bindings[action])
	for action: String in pad_bindings:
		cfg.set_value("pad_keys", action, pad_bindings[action])
	for key: String in mods:
		cfg.set_value("mods", key, mods[key])
	var err := cfg.save(path)
	if err != OK:
		push_warning("cannot save settings to %s: %s" % [path, error_string(err)])


## A value of the right type and within its limits; the default if it can't be one.
static func clean(name: String, v: Variant) -> Variant:
	var spec: Array = SCHEMA[name]
	var def: Variant = spec[1]
	match typeof(def):
		TYPE_STRING:
			return v if typeof(v) == TYPE_STRING else def
		TYPE_BOOL:
			return v if typeof(v) == TYPE_BOOL else def
		TYPE_INT:
			if typeof(v) != TYPE_INT and typeof(v) != TYPE_FLOAT:
				return def
			return clampi(int(v), spec[2], spec[3])
		TYPE_FLOAT:
			if (typeof(v) != TYPE_INT and typeof(v) != TYPE_FLOAT) or not is_finite(float(v)):
				return def
			return clampf(float(v), spec[2], spec[3])
	return def


static func _apply_calm() -> void:
	if values.calm:
		for name: String in CALMED:
			if SCHEMA.has(name):
				if not _chosen.has(name):
					_chosen[name] = values[name]
				values[name] = CALMED[name]
	else:
		for name: String in _chosen:
			values[name] = _chosen[name]
		_chosen.clear()


## Forgets every choice (the settings page's "Defaults").
static func reset_values() -> void:
	values = defaults()
	_chosen.clear()


static func set_value(name: String, v: Variant) -> void:
	values[name] = clean(name, v)
	if values.calm and CALMED.has(name):
		_chosen[name] = values[name]
	if name == "calm" or CALMED.has(name):
		_apply_calm()
	_apply_values()
	if name == "renderer":
		_sync_renderer()
	elif SCHEMA[name][0] == "graphics":
		graphics_revision += 1
		Graphics.apply_global()
	# Only its own switch changes the window mode. The player can also make the window fullscreen
	# with the system's button, and any other setting (a slider being dragged) must not undo that.
	match name:
		"language":
			# A choice made in the game is stronger than the launch switch.
			Net.args.erase("lang")
			Mods.apply_language()
		"fullscreen":
			_apply_window_mode()
		"vsync":
			_apply_vsync()
		"pad_deadzone_left":
			InputSetup.apply_dead_zones()
		"pad_swap_sticks":
			InputSetup.apply_sticks()
		"pad_glyphs":
			Gamepad.revision += 1
		"text_scale":
			TextScale.refresh()
		"colorblind", "danger_color":
			Access.apply_colors()


## Sets every setting of a graphics preset (Graphics.PRESETS).
static func set_preset(id: String) -> void:
	var preset := Graphics.preset_values(id)
	for name: String in preset:
		values[name] = preset[name]
	graphics_revision += 1
	Graphics.apply_global()


## The renderer goes to the file Godot reads at start; a test's settings file leaves the player's alone.
static func _sync_renderer() -> void:
	if not read_only and (path == DEFAULT_PATH or Graphics.override_path != Graphics.DEFAULT_OVERRIDE):
		Graphics.write_renderer(int(values.renderer))


## Screen and sound. Bindings are applied by InputSetup and AbilityBinds.
static func apply() -> void:
	graphics_revision += 1
	Graphics.apply_global()
	_sync_renderer()
	_apply_values()
	_apply_window_mode()
	_apply_vsync()
	TextScale.refresh()
	Access.apply_colors()


static func _apply_values() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree and tree.root:
		tree.root.content_scale_factor = float(values.ui_scale)
	_apply_mono()
	for name: String in BUSES:
		_set_bus(BUSES[name], float(values[name]))
	_mix()
	Engine.max_fps = int(values.max_fps)


## No window to change in headless runs, and recordings keep the size they were asked for.
static func _has_window() -> bool:
	return DisplayServer.get_name() != "headless" and not OS.has_feature("movie")


static func _apply_window_mode() -> void:
	if not _has_window():
		return
	var fullscreen := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	if bool(values.fullscreen) != fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if values.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)


static func _apply_vsync() -> void:
	if not _has_window():
		return
	# --perf measures frame times, so it keeps vsync off.
	var vsync := bool(values.vsync) and not Perf.enabled
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)


## One ear hears everything: the stereo of the whole mix is folded together at the end of the Master bus.
static func _apply_mono() -> void:
	var master := 0
	var at := -1
	for i in AudioServer.get_bus_effect_count(master):
		if AudioServer.get_bus_effect(master, i) is AudioEffectStereoEnhance:
			at = i
	if at < 0:
		if not values.mono:
			return
		var effect := AudioEffectStereoEnhance.new()
		effect.pan_pullout = 0.0
		AudioServer.add_bus_effect(master, effect)
		at = AudioServer.get_bus_effect_count(master) - 1
	AudioServer.set_bus_effect_enabled(master, at, values.mono)


## What keeps a horde's worth of sounds together, once: the effects press each other down a little instead of
## piling up, the music steps back under the loud ones, and nothing clips at the end.
static func _mix() -> void:
	for i in AudioServer.get_bus_effect_count(0):
		if AudioServer.get_bus_effect(0, i) is AudioEffectHardLimiter:
			return
	var glue := AudioEffectCompressor.new()
	glue.threshold = -14.0
	glue.ratio = 3.0
	glue.attack_us = 8000.0  # lets the click of a blow through
	glue.release_ms = 140.0
	AudioServer.add_bus_effect(AudioServer.get_bus_index("SFX"), glue)
	var duck := AudioEffectCompressor.new()
	duck.sidechain = "SFX"
	duck.threshold = -16.0  # only for what is really loud, and not far: the music is still heard in a fight
	duck.ratio = 2.0
	duck.attack_us = 3000.0
	duck.release_ms = 260.0
	AudioServer.add_bus_effect(AudioServer.get_bus_index("Music"), duck)
	var limit := AudioEffectHardLimiter.new()
	limit.ceiling_db = -0.5
	AudioServer.add_bus_effect(0, limit)


static func _set_bus(bus: String, volume: float) -> void:
	var i := AudioServer.get_bus_index(bus)
	if i < 0:
		AudioServer.add_bus()
		i = AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, bus)
		AudioServer.set_bus_send(i, "Master")
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(volume, 0.0001)))
	AudioServer.set_bus_mute(i, volume <= 0.0)
