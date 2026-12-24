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
## Danger only. The player may choose another colour (Access.apply_colors).
const DANGER_NORMAL := Color(1.0, 0.12, 0.12)
static var DANGER := DANGER_NORMAL  # gdlint: ignore=class-variable-name
const CHEST := Color(0.16, 0.16, 0.2)

static var _cache: Dictionary = {}


const TOON := preload("res://src/client/toon.gdshader")
const TOON_FORMING := preload("res://src/client/toon_forming.gdshader")
const TOON_TEXTURED := preload("res://src/client/toon_textured.gdshader")
const GHOST := preload("res://src/client/ghost.gdshader")
const VESSEL := preload("res://src/client/vessel.gdshader")
const STILL_WATER := preload("res://src/client/still_water.gdshader")
const BLADE := preload("res://src/client/blade.gdshader")
const OUTLINE := preload("res://src/client/outline.gdshader")
const HAIR := preload("res://src/client/hair.gdshader")
const FACE_SPACE := preload("res://src/client/face_space.gdshader")
const NECK_SPACE := preload("res://src/client/neck_space.gdshader")
const HERO_SKIN := preload("res://src/client/hero_skin.gdshader")
const STEAM := preload("res://src/client/steam.gdshader")
const GHOST_GAS := preload("res://src/client/ghost_gas.gdshader")


## A cel-shaded material (see toon.gdshader) of a flat colour; vertex_color multiplies it by the mesh's
## vertex colours (baked occlusion, dirt).
static func toon(color: Color, vertex_color: bool = false) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = TOON
	m.set_shader_parameter("albedo", color)
	m.set_shader_parameter("use_vertex_color", vertex_color)
	return m


## The same shading with the pictures of the material a model came with (see toon_textured.gdshader); look: its uniforms
## (CharacterDef.surfaces).
static func toon_textured(from: BaseMaterial3D, look: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = TOON_TEXTURED
	m.resource_name = from.resource_name
	m.set_shader_parameter("albedo", from.albedo_color)
	m.set_shader_parameter("albedo_texture", from.albedo_texture)
	m.set_shader_parameter("normal_texture", from.normal_texture)
	m.set_shader_parameter("orm_texture", from.orm_texture if from is ORMMaterial3D else from.metallic_texture)
	m.set_shader_parameter("glow_texture", from.emission_texture)
	for key: String in look:
		m.set_shader_parameter(key, look[key])
	return m


## A ghostly body part: a see-through window into space (see ghost.gdshader). anchor: its middle, rest pose.
static func ghost(anchor: Vector3) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = GHOST
	m.set_shader_parameter("anchor", anchor)
	return m


## The hero's hair: near-black with star dust, its tips ghost cyan (see hair.gdshader).
static func hair() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = HAIR
	return m


## The window into space that the hero has for a face (see face_space.gdshader).
static func face_space() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = FACE_SPACE
	return m


## The hero's skin, which turns into the space of his head at the neck (see hero_skin.gdshader).
static func hero_skin(color: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = HERO_SKIN
	m.set_shader_parameter("albedo", color)
	m.next_pass = ShaderMaterial.new()
	(m.next_pass as ShaderMaterial).shader = NECK_SPACE
	return m


## The gas his ghostly parts are made of (see ghost_gas.gdshader).
static func ghost_gas() -> Material:
	if not _cache.has("ghost_gas"):
		var m := ShaderMaterial.new()
		m.shader = GHOST_GAS
		_cache["ghost_gas"] = m
	return _cache["ghost_gas"]


## The self-lit energy metal of the hero's blade (see blade.gdshader), tinted by color.
static func blade(color: Color) -> Material:
	var key := "b" + color.to_html()
	if not _cache.has(key):
		var m := ShaderMaterial.new()
		m.shader = BLADE
		m.set_shader_parameter("color", color)
		_cache[key] = m
	return _cache[key]


## The dark ink outline drawn round a model (see outline.gdshader), set as its material overlay.
## smooth_normals: the mesh carries normals smoothed across hard edges (Models.with_outline_normals).
static func outline(smooth_normals: bool) -> Material:
	var key := "o%s" % smooth_normals
	if not _cache.has(key):
		var m := ShaderMaterial.new()
		m.shader = OUTLINE
		m.set_shader_parameter("use_custom_normals", smooth_normals)
		_cache[key] = m
	return _cache[key]


## The outline of a model playing a vertex animation texture: a new material, as each model has its own
## texture (Models.set_vat).
static func animated_outline() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = OUTLINE
	m.set_shader_parameter("use_vat", true)
	return m


## The stone of the containers of the ancients (see vessel.gdshader). height: of the model, metres; moss: 0 for a part
## that lies hidden, or moves.
static func vessel(color: Color, height: float, moss: float = 1.0) -> Material:
	var key := "q%s%.2f%.1f" % [color.to_html(), height, moss]
	if not _cache.has(key):
		var m := ShaderMaterial.new()
		m.shader = VESSEL
		GroundBlend.register(m)
		m.set_shader_parameter("albedo", color)
		m.set_shader_parameter("height", height)
		m.set_shader_parameter("moss", moss)
		_cache[key] = m
	return _cache[key]


## Water standing in an object (see still_water.gdshader). color: its alpha is how thick it is, 0 is none left.
static func still(color: Color) -> Material:
	var key := "t" + color.to_html()
	if not _cache.has(key):
		var m := ShaderMaterial.new()
		m.shader = STILL_WATER
		m.set_shader_parameter("albedo", color)
		_cache[key] = m
	return _cache[key]


## The grass round the foot of a container, in the colour of the ground it grows on.
static func weeds() -> Material:
	if not _cache.has("weeds"):
		var m := vessel(Color(0.27, 0.29, 0.185), 0.3).duplicate() as ShaderMaterial
		m.set_shader_parameter("reach", 1.4)
		m.set_shader_parameter("blades", 1.0)
		GroundBlend.register(m)
		_cache["weeds"] = m
	return _cache["weeds"]


static func solid(color: Color) -> Material:
	var key := "s" + color.to_html()
	if not _cache.has(key):
		_cache[key] = toon(color)
	return _cache[key]


## Level geometry: cel shading without the silhouette rim. On a big flat surface the rim would light
## everything seen at a grazing angle, i.e. all the floor past a fixed distance, leaving a dark circle
## round the camera.
static func level(color: Color) -> Material:
	var key := "l" + color.to_html()
	if not _cache.has(key):
		var m := toon(color)
		m.set_shader_parameter("rim_strength", 0.0)
		_cache[key] = m
	return _cache[key]


static func glow(color: Color, energy: float = 2.0) -> Material:
	var key := "g%s%.2f" % [color.to_html(), energy]
	if not _cache.has(key):
		var m := toon(color)
		m.set_shader_parameter("emission", color)
		m.set_shader_parameter("emission_energy", energy)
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
