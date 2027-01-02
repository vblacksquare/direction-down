class_name GroundColors
extends RefCounted
## Client: the colours of the ground of the level shown (meadow.gdshaderinc and the bare soil), which a planet may
## change (LevelAtmosphere: meadow_green, meadow_moss, meadow_dry, soil_color, grass_amount). Whoever makes a material
## that draws the ground, or grass on it, calls `apply` on it.

## Shader parameter -> LevelAtmosphere field.
const PARAMS := {"green_color": "meadow_green", "moss_color": "meadow_moss", "dry_color": "meadow_dry", "soil_color": "soil_color",
	"slab_stone": "paving_stone", "slab_ground": "paving_dust", "slab_detail": "paving_joints",
	"slab_grey": "paving_grey", "slab_reach": "paving_reach"}

static var _colors: Dictionary = {}
## Share of the grass of the first planet that grows here.
static var grass_amount := 1.0
## How deep the cloud shadows are on the level shown.
static var cloud_depth := 1.0
## How much the near ground of the level shown stands in clumps.
static var clump_depth := 1.0
static var bare_growth := 0.0
## How hard it rains (0 to 1): a closed sky throws no passing shadows.
static var _rain := 0.0


## The level about to be dressed has this air.
static func use(air: Dictionary) -> void:
	var next := {}
	for p: String in PARAMS:
		next[p] = air[PARAMS[p]]
	# A plain vec3 in the shaders, as it may be brighter than white. Given a Color, a copy of the material would lose it.
	var stone: Color = next.slab_stone
	next.slab_stone = Vector3(stone.r, stone.g, stone.b)
	grass_amount = float(air.grass_amount)
	cloud_depth = float(air.cloud_depth)
	clump_depth = float(air.clump_depth)
	bare_growth = float(air.bare_growth)
	shade()
	if next != _colors:
		_colors = next
		RelicMaterials.reset()


## The cloud shadows of the world shaders: as deep as the land has them, or none with the setting off.
static func shade() -> void:
	var depth := cloud_depth * (1.0 - 0.7 * _rain)
	RenderingServer.global_shader_parameter_set("cloud_shade", depth if Settings.values.cloud_shadows else 0.0)
	RenderingServer.global_shader_parameter_set("ground_clumps", clumps())


## The mist lying low, as the air of the moment has it (the weather darkens it with the rest).
static func mist(air: Dictionary) -> void:
	var color: Color = air.low_mist_color
	color.a = air.low_mist
	RenderingServer.global_shader_parameter_set("low_mist", color)
	RenderingServer.global_shader_parameter_set("low_mist_top", float(air.low_mist_top))


static func rain(amount: float) -> void:
	if amount != _rain:
		_rain = amount
		shade()


## The depth of the clumps of the near ground, 0 with the setting off.
static func clumps() -> float:
	return clump_depth if Settings.values.ground_clumps else 0.0


## Shader parameter -> value, on the level shown.
static func all() -> Dictionary:
	return _colors


static func apply(m: ShaderMaterial) -> void:
	for p: String in _colors:
		m.set_shader_parameter(p, _colors[p])
