class_name RelicMaterials
extends RefCounted
## Client: the textured materials of what stands on the terrain. The models of the pieces carry only named flat
## materials with vertex colours (docs/level-blocks.md); each known name is drawn with relic.gdshader and the
## layer of the level's textures given here. Unknown names, and everything when the mods bring no textures, keep
## the exported look.

## Material name -> [texture layer (LevelTextures.LAYERS), tint, metallic, moss on top, glow of the engraving, share of
## the drawing]. What the ancients built is drawn by its form: hardly any texture, and light only in the slots.
const LOOKS := {
	"native_stone": ["hull", Color(1.32, 1.35, 1.4), 0.0, 0.55, 0.0, 0.14],
	"native_metal": ["alloy", Color(1.3, 1.34, 1.38), 0.75, 0.25, 0.0, 0.14],
	"rock": ["rock", Color(0.93, 0.94, 0.95), 0.0, 0.8, 0.0, 0.3],
	"rock_brown": ["rock", Color(0.95, 0.86, 0.77), 0.0, 0.8, 0.0, 0.3],
	"bone": ["bone", Color(1.0, 1.0, 1.0), 0.0, 0.45, 0.0, 0.4],
	# The inside of the ship (ShipBayView): dark castings and gunmetal plates, clean and hardly blue, or the light of the
	# fire turns them the colour of wine.
	"ship_stone": ["alloy", Color(1.0, 1.0, 1.02), 0.4, 0.0, 0.0, 0.12],
	"ship_metal": ["alloy", Color(1.32, 1.31, 1.3), 0.75, 0.0, 0.0, 0.14],
}
## What no weather reaches.
const INDOORS: PackedStringArray = ["ship_stone", "ship_metal"]
## The dying light of the ancients, for the engraving and the seams.
const GLOW := Color(1.0, 0.42, 0.1)
const GLOW_ENERGY := 2.4

static var _made: Dictionary = {}
## The looks the mods brought for materials of their own models.
static var _added: Dictionary = {}


## Gives every mesh under `root` its textured materials.
static func dress(root: Node) -> void:
	if LevelTextures.terrain().is_empty():
		return
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i)
			var made := _material(src.resource_name if src else "")
			if made:
				mi.set_surface_override_material(i, made)


## The material a known name is drawn with on the level shown, for a planet that wants it otherwise (it is made anew for
## the next planet); null for an unknown name.
static func of(name: String) -> ShaderMaterial:
	return null if LevelTextures.terrain().is_empty() else _material(name) as ShaderMaterial


## Teaches the level the name of one more material, for the models of a mod; `look` as in LOOKS.
static func add(name: String, look: Array) -> void:
	_added[name] = look
	_made.erase(name)


## Forgets the materials (tests, and a mod list that changed).
static func reset() -> void:
	_made.clear()


static func _material(name: String) -> Material:
	if not _made.has(name):
		var look: Array = LOOKS.get(name, _added.get(name, []))
		_made[name] = _seam() if name == "native_glow" else _textured(look) if not look.is_empty() else null
		if name in INDOORS:
			(_made[name] as ShaderMaterial).set_shader_parameter("indoors", 1.0)
	return _made[name]


static func _textured(look: Array) -> ShaderMaterial:
	var tex := LevelTextures.terrain()
	var layer := LevelTextures.LAYERS.find(look[0])
	var m := ShaderMaterial.new()
	m.shader = preload("res://src/client/relic.gdshader")
	GroundBlend.register(m)
	m.set_shader_parameter("albedo_tex", tex.albedo)
	m.set_shader_parameter("normal_tex", tex.normal)
	m.set_shader_parameter("orm_tex", tex.orm)
	m.set_shader_parameter("layer", float(layer))
	m.set_shader_parameter("tile", tex.tiles[layer])
	m.set_shader_parameter("flip_green", 1.0 if tex.flip_green else -1.0)
	m.set_shader_parameter("tint", look[1])
	m.set_shader_parameter("metallic", look[2])
	m.set_shader_parameter("moss", look[3])
	m.set_shader_parameter("detail", look[5])
	m.set_shader_parameter("normal_strength", look[5])
	m.set_shader_parameter("glow_color", GLOW)
	m.set_shader_parameter("glow_energy", GLOW_ENERGY * float(look[4]) if tex.glow else 0.0)
	GroundColors.apply(m)
	return m


## The glowing seams built into the models: dimmer than neon, uneven, breathing slowly.
static func _seam() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://src/client/relic_seam.gdshader")
	m.set_shader_parameter("glow_color", GLOW)
	m.set_shader_parameter("glow_energy", GLOW_ENERGY)
	return m
