class_name LevelTextures
extends RefCounted
## Client: the tileable terrain and water textures of the level (Content.level_textures, from the mods'
## textures.json), packed for the shaders. The seven terrain sets go into three Texture2DArrays (albedo, normal,
## ORM) so the terrain shader needs three samplers however many sets there are. Built once and kept.
## Everything here is optional: without textures the terrain keeps its vertex colours and the water its
## procedural waves.

## Terrain sets in the order of the array layers (and of the terrain shader's weights): a set missing from the
## mod takes the one named in FALLBACK, and when that is missing too, the grass.
const LAYERS: Array[String] = ["grass", "moss", "straw", "mud", "sand", "rock", "ash"]
const ALIASES := {"straw": ["dry", "dry_grass"], "ash": ["scorch"], "mud": ["soil", "wet_soil"]}
const FALLBACK := {"moss": "grass", "straw": "grass", "mud": "grass", "sand": "mud", "rock": "grass", "ash": "rock"}
## Side of the array layers, pixels (the sets are 1024 square; larger ones are scaled down, smaller up).
const SIZE := 1024

static var _terrain: Dictionary = {}
static var _water: Dictionary = {}
static var _tried := false
static var _tried_water := false


## {"albedo", "normal", "orm": Texture2DArray, "tiles_a", "tiles_b": Vector4 (metres per tile of the first and the
## last three layers), "flip_green": bool}; empty when the mods bring no usable terrain textures.
static func terrain() -> Dictionary:
	if not _tried:
		_tried = true
		_terrain = _build_terrain()
	return _terrain


## {"normal_large", "normal_small", "foam": Texture2D, "tile_large", "tile_small", "tile_foam": float}; the keys
## of the textures the mods did not bring are missing.
static func water() -> Dictionary:
	if not _tried_water:
		_tried_water = true
		_water = _build_water()
	return _water


## Forgets what was built (tests, and a mod list that changed).
static func reset() -> void:
	_terrain = {}
	_water = {}
	_tried = false
	_tried_water = false


static func _build_terrain() -> Dictionary:
	var sets: Dictionary = Content.level_textures.get("terrain", {})
	if sets.is_empty():
		return {}
	var albedo: Array[Image] = []
	var normal: Array[Image] = []
	var orm: Array[Image] = []
	var tiles: Array[float] = []
	var cache := {}
	for id: String in LAYERS:
		var entry := _entry_for(id, sets)
		if entry.is_empty():
			return {}
		var key: String = entry.albedo
		if not cache.has(key):
			var a := _load_image(entry.albedo)
			if a == null:
				push_warning("[level] no terrain texture %s, the terrain keeps its vertex colours" % entry.albedo)
				return {}
			var n := _load_image(entry.normal) if entry.normal != "" else null
			var o := _load_image(entry.orm) if entry.orm != "" else null
			cache[key] = [_prepare(a, Image.FORMAT_RGBA8), _flat_normal() if n == null else _prepare(n, Image.FORMAT_RG8),
				_default_orm() if o == null else _prepare(o, Image.FORMAT_RG8)]
		var made: Array = cache[key]
		albedo.append(made[0])
		normal.append(made[1])
		orm.append(made[2])
		tiles.append(float(entry.tile))
	var out := {"flip_green": bool(Content.level_textures.get("flip_green", false))}
	out["albedo"] = _array(albedo)
	out["normal"] = _array(normal)
	out["orm"] = _array(orm)
	if out.albedo == null or out.normal == null or out.orm == null:
		return {}
	out["tiles_a"] = Vector4(tiles[0], tiles[1], tiles[2], tiles[3])
	out["tiles_b"] = Vector4(tiles[4], tiles[5], tiles[6], 1.0)
	return out


## The registered set for a layer, or the one it falls back to; {} when nothing fits.
static func _entry_for(id: String, sets: Dictionary) -> Dictionary:
	var names: Array = [id]
	names.append_array(ALIASES.get(id, []))
	for n: String in names:
		if sets.has(n):
			return sets[n]
	var next: String = FALLBACK.get(id, "")
	if next != "":
		return _entry_for(next, sets)
	return {}


static func _build_water() -> Dictionary:
	var waters: Dictionary = Content.level_textures.get("water", {})
	var out := {}
	for pair: Array in [["normal_large", "tile_large"], ["normal_small", "tile_small"], ["foam", "tile_foam"]]:
		if not waters.has(pair[0]):
			continue
		var tex := _load_texture(waters[pair[0]].file)
		if tex:
			out[pair[0]] = tex
			out[pair[1]] = float(waters[pair[0]].tile)
	return out


static func _load_texture(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	var img := _load_image(path)
	return ImageTexture.create_from_image(img) if img else null


## The pixels of an imported picture or a plain image file; null when there is neither.
static func _load_image(path: String) -> Image:
	if ResourceLoader.exists(path):
		var tex := load(path) as Texture2D
		if tex:
			var img := tex.get_image()
			if img and img.is_compressed():
				img.decompress()
			return img
	if FileAccess.file_exists(path):
		return Image.load_from_file(path)
	return null


## A copy at the layer size in `format`, with mipmaps.
static func _prepare(src: Image, format: Image.Format) -> Image:
	var img := src.duplicate() as Image
	if img.is_compressed():
		img.decompress()
	if img.get_format() != format:
		img.convert(format)
	if img.get_width() != SIZE or img.get_height() != SIZE:
		img.resize(SIZE, SIZE, Image.INTERPOLATE_LANCZOS)
	img.generate_mipmaps()
	return img


static func _flat_normal() -> Image:
	var img := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RG8)
	img.fill(Color(0.5, 0.5, 0.0))
	img.generate_mipmaps()
	return img


static func _default_orm() -> Image:
	var img := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RG8)
	img.fill(Color(1.0, 0.9, 0.0))
	img.generate_mipmaps()
	return img


static func _array(images: Array[Image]) -> Texture2DArray:
	var tex := Texture2DArray.new()
	if tex.create_from_images(images) != OK:
		push_warning("[level] could not pack the terrain textures into an array")
		return null
	return tex
