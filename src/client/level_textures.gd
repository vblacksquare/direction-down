class_name LevelTextures
extends RefCounted
## Client: the tileable terrain and water textures of the level (Content.level_textures, from the mods'
## textures.json), packed for the shaders. The terrain sets and the ones of the props (hull, alloy, bone) go into
## three Texture2DArrays (albedo, normal, ORM) shared by terrain.gdshader and relic.gdshader, so each needs three
## samplers however many sets there are. The alpha of an albedo is the height of the surface (which decides what
## lies on top where two sets meet); in hull and alloy it is the glow of the engraving. Built once and kept.
## Everything here is optional: without textures the terrain keeps its vertex colours and the water its
## procedural waves.

## Terrain sets in the order of the array layers (and of the terrain shader's weights): a set missing from the
## mod takes the one named in FALLBACK, and when that is missing too, the grass.
const LAYERS: Array[String] = ["grass", "moss", "straw", "mud", "sand", "rock", "ash", "relic", "hull", "alloy", "bone"]
const ALIASES := {"straw": ["dry", "dry_grass"], "ash": ["scorch"], "mud": ["soil", "wet_soil"]}
const FALLBACK := {"moss": "grass", "straw": "grass", "mud": "grass", "sand": "mud", "rock": "grass", "ash": "rock",
	"relic": "rock", "hull": "rock", "alloy": "hull", "bone": "sand"}
## Side of the array layers, pixels (the sets are 1024 square; larger ones are scaled down, smaller up).
const SIZE := 1024

static var _terrain: Dictionary = {}
static var _water: Dictionary = {}
static var _tried := false
static var _groups: Array[int] = []  # build_ahead's tasks under way
static var _tried_water := false
## The planet they were built for.
static var _planet := ""


## {"albedo", "normal", "orm": Texture2DArray, "tiles": PackedFloat32Array (metres per tile
## of every layer), "flip_green": bool, "glow": bool (the mods bring the engraved sets)}; empty when the mods bring no usable terrain textures.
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


## The files of the current planet's textures that Godot loads itself (a mod's pack carries its own as they are), for a
## loader that fetches them aside before terrain() and water() ask.
static func files() -> PackedStringArray:
	var out := PackedStringArray()
	if _tried and _tried_water:
		return out
	var dress: Dictionary = PlanetDef.dress("textures")
	var paths: Array = []
	for entry: Dictionary in (dress.get("terrain", {}) as Dictionary).values():
		paths.append_array([entry.albedo, entry.get("normal", ""), entry.get("orm", "")])
	for entry: Dictionary in (dress.get("water", {}) as Dictionary).values():
		paths.append(entry.file)
	for path: String in paths:
		if path != "" and not out.has(path) and ModFiles.is_imported(path):
			out.append(path)
	return out


## The level lies on PlanetDef.current: textures of another planet are of no use to it.
static func follow_planet() -> void:
	var id := PlanetDef.current.id if PlanetDef.current else ""
	if id == _planet:
		return
	var other := [id, _planet].any(func(p: String) -> bool: return Content.planet_dress.get(p, {}).has("textures"))
	_planet = id
	if other:
		reset()


## Forgets what was built (tests, and a mod list that changed).
static func reset() -> void:
	_terrain = {}
	_water = {}
	_tried = false
	_tried_water = false
	RelicMaterials.reset()


## Waits for the pictures still being sized on the worker threads: the match ends.
static func finish_ahead() -> void:
	for group: int in _groups:
		WorkerThreadPool.wait_for_group_task_completion(group)
	_groups.clear()


## The same as terrain(), made over frames: the pictures are read a set at a time (`rest` is awaited between them) and
## brought to size on the worker threads. terrain() answers at once afterwards.
static func build_ahead(rest: Callable) -> void:
	if _tried:
		return
	var planet := _planet
	var entries := _layer_entries()
	var sources: Array[Array] = []
	for entry: Dictionary in _distinct(entries):
		sources.append(_load_entry(entry))
		if rest.is_valid():
			await rest.call()
	var made: Array = []
	made.resize(sources.size())
	var group := WorkerThreadPool.add_group_task(func(i: int) -> void: made[i] = _made_of(sources[i]), sources.size(), -1,
		false, "terrain textures")
	_groups.append(group)
	while group in _groups and not WorkerThreadPool.is_group_task_completed(group):
		await (Engine.get_main_loop() as SceneTree).process_frame
	if group not in _groups:
		return  # the match was left meanwhile (finish_ahead)
	_groups.erase(group)
	WorkerThreadPool.wait_for_group_task_completion(group)
	# Somebody asked meanwhile, or another planet's are wanted now.
	if _tried or planet != _planet:
		return
	_tried = true
	_terrain = _pack(entries, made)


static func _build_terrain() -> Dictionary:
	var entries := _layer_entries()
	var made: Array = []
	for entry: Dictionary in _distinct(entries):
		made.append(_made_of(_load_entry(entry)))
	return _pack(entries, made)


## The set of every layer in order; empty when the mods bring no usable terrain textures.
static func _layer_entries() -> Array[Dictionary]:
	var sets: Dictionary = PlanetDef.dress("textures").get("terrain", {})
	var out: Array[Dictionary] = []
	for id: String in LAYERS:
		var entry := _entry_for(id, sets) if not sets.is_empty() else {}
		if entry.is_empty():
			return [] as Array[Dictionary]
		out.append(entry)
	return out


## One entry for every albedo: layers that fall back to the same set share what is made of it.
static func _distinct(entries: Array[Dictionary]) -> Array[Dictionary]:
	var seen := {}
	var out: Array[Dictionary] = []
	for entry in entries:
		if not seen.has(entry.albedo):
			seen[entry.albedo] = true
			out.append(entry)
	return out


## The pictures of a set as they lie on disk: [path, albedo, normal or null, ORM or null].
static func _load_entry(entry: Dictionary) -> Array:
	var albedo := ModFiles.image(entry.albedo)
	if albedo == null:
		push_warning("[level] no terrain texture %s, the terrain keeps its vertex colours" % entry.albedo)
		return [entry.albedo, null, null, null]
	return [entry.albedo, albedo, _optional(entry.normal), _optional(entry.orm)]


## [path, the three layers made of them]. Arithmetic alone: on any thread.
static func _made_of(source: Array) -> Array:
	var albedo: Image = source[1]
	if not is_instance_valid(albedo):
		return [source[0]]
	var normal: Image = source[2]
	var orm: Image = source[3]
	return [source[0], _prepare(albedo, Image.FORMAT_RGBA8),
		_prepare(normal, Image.FORMAT_RG8) if is_instance_valid(normal) else _flat_normal(),
		_prepare(orm, Image.FORMAT_RG8) if is_instance_valid(orm) else _default_orm()]


static func _pack(entries: Array[Dictionary], made: Array) -> Dictionary:
	if entries.is_empty():
		return {}
	var sets: Dictionary = PlanetDef.dress("textures").get("terrain", {})
	var by_path := {}
	for m: Array in made:
		if m.size() < 4:
			return {}
		by_path[m[0]] = m
	var albedo: Array[Image] = []
	var normal: Array[Image] = []
	var orm: Array[Image] = []
	var tiles: Array[float] = []
	for entry in entries:
		var layer: Array = by_path[entry.albedo]
		albedo.append(layer[1])
		normal.append(layer[2])
		orm.append(layer[3])
		tiles.append(float(entry.tile))
	var out := {"flip_green": bool(PlanetDef.dress("textures").get("flip_green", false))}
	out["albedo"] = _array(albedo)
	out["normal"] = _array(normal)
	out["orm"] = _array(orm)
	if out.albedo == null or out.normal == null or out.orm == null:
		return {}
	out["tiles"] = PackedFloat32Array(tiles)
	out["glow"] = sets.has("hull") and sets.has("alloy")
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
	var waters: Dictionary = PlanetDef.dress("textures").get("water", {})
	var out := {}
	for pair: Array in [["normal_large", "tile_large"], ["normal_small", "tile_small"], ["foam", "tile_foam"]]:
		if not waters.has(pair[0]):
			continue
		var file: String = waters[pair[0]].file
		var tex := ModFiles.texture(file)
		if tex == null:
			push_warning("[level] no water texture %s" % file)
			continue
		out[pair[0]] = tex
		out[pair[1]] = float(waters[pair[0]].tile)
	return out


## A set's normal or ORM picture, null when the set names none or it cannot be loaded.
static func _optional(path: String) -> Image:
	if path == "":
		return null
	var img := ModFiles.image(path)
	if img == null:
		push_warning("[level] no terrain texture %s" % path)
	return img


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
