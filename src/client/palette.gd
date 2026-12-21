class_name Palette
## Colours by meaning (spec section 11) and cached materials.

const SKY := Color(0.02, 0.025, 0.06)
const AMBIENT := Color(0.25, 0.2, 0.45)
const FOG := Color(0.06, 0.07, 0.16)
const GROUND := Color(0.09, 0.13, 0.17)
const ROCK := Color(0.2, 0.16, 0.32)
const ROCK_DARK := Color(0.1, 0.2, 0.22)
## Players and their technology: cold neon.
const PLAYER_BODY := Color(0.07, 0.075, 0.09)
const PLAYER_NEON := Color(0.2, 0.95, 1.0)
## Fauna: bioluminescence.
const FAUNA := Color(0.45, 1.0, 0.2)
const FAUNA_ALT := Color(0.95, 0.9, 0.2)
## Native army: warm neon.
const NATIVE := Color(1.0, 0.5, 0.15)
## Danger only.
const DANGER := Color(1.0, 0.12, 0.12)
const CHEST := Color(0.16, 0.16, 0.2)

static var _cache: Dictionary = {}


static func solid(color: Color) -> StandardMaterial3D:
	var key := "s" + color.to_html()
	if not _cache.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = 0.9
		_cache[key] = m
	return _cache[key]


static func glow(color: Color, energy: float = 2.0) -> StandardMaterial3D:
	var key := "g%s%.2f" % [color.to_html(), energy]
	if not _cache.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = energy
		_cache[key] = m
	return _cache[key]


static func unshaded(color: Color) -> StandardMaterial3D:
	var key := "u" + color.to_html()
	if not _cache.has(key):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = color
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if color.a < 1.0 else BaseMaterial3D.TRANSPARENCY_DISABLED
		_cache[key] = m
	return _cache[key]
