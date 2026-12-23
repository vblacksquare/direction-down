class_name GroundColors
extends RefCounted
## Client: the colours of the ground of the level shown (meadow.gdshaderinc and the bare soil), which a planet may
## change (LevelAtmosphere: meadow_green, meadow_moss, meadow_dry, soil_color, grass_amount). Whoever makes a material
## that draws the ground, or grass on it, calls `apply` on it.

## Shader parameter -> LevelAtmosphere field.
const PARAMS := {"green_color": "meadow_green", "moss_color": "meadow_moss", "dry_color": "meadow_dry", "soil_color": "soil_color"}

static var _colors: Dictionary = {}
## Share of the grass of the first planet that grows here.
static var grass_amount := 1.0


## The level about to be dressed has this air.
static func use(air: Dictionary) -> void:
	var next := {}
	for p: String in PARAMS:
		next[p] = air[PARAMS[p]]
	grass_amount = float(air.grass_amount)
	if next != _colors:
		_colors = next
		RelicMaterials.reset()


static func apply(m: ShaderMaterial) -> void:
	for p: String in _colors:
		m.set_shader_parameter(p, _colors[p])
