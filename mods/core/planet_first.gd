extends RefCounted
## The first planet of the base game, Quiet Plains, has no PlanetDef: what it is dressed in is what every planet, the
## ship and the menu fall back to. Its own lying grass, moss and stone are drawn apart (level/planet1/surfaces,
## tools/textures/planet1.py) and stand in for the common sets only while one of its levels is shown. A set that another
## mod has put in the place of a common one stays that mod's.

const SETS := "planet1_surfaces"  # where the sets are kept: no planet has this id
const COMMON := "level/planet1/textures/"
## How much of the drawing of the ground shows, and of its own hues.
## The paving is grey stone, less blue than the shader's own.
const GROUND := {"detail": 0.7, "colourful": 0.25, "normal_strength": 0.32, "slab_stone": Vector3(0.86, 0.88, 0.9)}
## The ancients' stone is pale and cold here and shows its courses; the rocks show their drawing too.
const STONES := {
	"native_stone": {"tint": Color(1.0, 1.02, 1.05), "detail": 0.85, "normal_strength": 0.5, "colourful": 1.0, "moss": 0.4},
	"rock": {"tint": Color(0.98, 0.99, 1.0), "detail": 0.65, "normal_strength": 0.3, "colourful": 1.0},
	"rock_brown": {"tint": Color(0.9, 0.76, 0.62), "detail": 0.45, "normal_strength": 0.3, "colourful": 1.0},
}

## Layer -> the common set it has put aside.
static var _aside: Dictionary = {}


static func register(api: ModApi, folder: String) -> void:
	api.level_textures(folder, SETS)
	api.on("level.atmosphere", func(ctx: Dictionary) -> void: _stand_in(str(ctx.planet) == ""))
	api.on("level.dressed", func(ctx: Dictionary) -> void:
		if PlanetDef.current != null or LevelTextures.terrain().is_empty():
			return
		var ground: Variant = ctx.materials.terrain
		if ground is ShaderMaterial:
			for parameter: String in GROUND:
				(ground as ShaderMaterial).set_shader_parameter(parameter, GROUND[parameter])
			GroundBlend.look_of(GROUND)
		for name: String in STONES:
			for parameter: String in STONES[name]:
				RelicMaterials.of(name).set_shader_parameter(parameter, STONES[name][parameter]))


## Puts this planet's sets in the place of the common ones, or the common ones back, before the level's textures are
## built.
static func _stand_in(first: bool) -> void:
	var common: Dictionary = Content.level_textures.get("terrain", {})
	var own: Dictionary = Content.planet_dress.get(SETS, {}).get("textures", {}).get("terrain", {})
	var changed := false
	for layer: String in own:
		if not common.has(layer):
			continue
		if first and COMMON in str(common[layer].albedo):
			_aside[layer] = common[layer]
			common[layer] = own[layer]
			changed = true
		elif not first and common[layer] == own[layer] and _aside.has(layer):
			common[layer] = _aside[layer]
			changed = true
	if changed:
		LevelTextures.reset()
