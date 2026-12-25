class_name MatchPrep
extends Node
## Client: what a match needs that the level does not decide, made ready while the first level loads, so that making the
## views afterwards takes no long frame. Imported files are read on Godot's loader threads and the enemies' animations
## are unpacked on worker threads; what has to be made on the main thread is made a few things a frame (LoadBudget).
## `done` says when all of it is there. A new level asks again (for_level): its planet may bring other models and
## another boss.

## Frames in which the others may take the whole budget before a job runs anyway.
const PATIENCE := 3

var done := false
## Imported files asked of the loader threads: path -> the resource once it is here (null until then). Held, so that
## whoever loads one of them later finds it there.
var _files: Dictionary = {}
## Of those: not asked for yet, and asked for and not here yet.
var _to_ask: Array[String] = []
var _asked: Array[String] = []
## Waiting for a file or a thread: [paths, Callable that says whether it can run now, Callable to run].
var _jobs: Array[Array] = []
## Frames since the last one in which a job ran.
var _held := 0
## The hero built for the sake of what it leaves with its model.
var _spare: Node3D
## What is being made on worker threads (animation textures among them): key -> {"task", "out": [result]}.
var _unpacking: Dictionary = {}


func _init() -> void:
	name = "MatchPrep"


## The first level: everything a match loads once. `info`: Stages.info of the level, `character`: the local player's.
func for_match(info: Dictionary, character: String) -> void:
	var planet: PlanetDef = Content.planets.get(info.get("planet", ""))
	_level_files(planet)
	_sounds()
	for type: EnemyDef in EnemyWorld.type_table():
		_enemy(type, planet)
	for def: MapObjectDef in Content.map_objects.values():
		if def.model != "" and not def.look.is_valid():
			_job([def.model], Models.mesh.bind(def.model))
			# A step each: the body and two parts cut out of it do not fit one frame together.
			for part in Models.PARTS:
				_job([def.model], Models.part.bind(def.model, part))
	# The small life round the players, which comes and goes with the weather.
	for def: LifeDef in Content.ambient_life.values():
		_want(def.model)
	# What heroes wear of their cards: the files are taken apart here, not at the first card.
	var worn := {}
	for def: ItemDef in Content.items.values():
		for path: String in def.worn_files:
			worn[path] = true
	for path: String in worn:
		if path.get_extension() in ["glb", "gltf"]:
			_job([path], Models.parts.bind(path))
		else:
			_want(path)
	# The inside of the ship, put up as the flight begins.
	for path: String in [ShipBayView.LOOK.model, ShipBayView.LOOK.window]:
		_want(path)
	_on_thread("soil", MapObjectView.soil_image, MapObjectView.soil_texture)
	_icons()
	for def: CharacterDef in Content.characters.values():
		if def.model != "":
			_want(def.model)
		# What a rig puts on the body when its hero comes, such as the walker's turrets.
		for path: String in _models_of(def.rig):
			_want(path)
	# Once, so that what a hero's model needs made of its mesh is there when the hero is (Models.player, polearm): a
	# step a frame.
	var path := Models.path_of(character)
	for step: Callable in Models.player_steps(path):
		_job([path], step)
	_job([Models.PLAYER, path], _hero.bind(path))


## A later level of the same match: its models, and the animation of a boss the match has not loaded yet.
func for_level(info: Dictionary, enemies: EnemyView) -> void:
	var planet: PlanetDef = Content.planets.get(info.get("planet", ""))
	_level_files(planet)
	if enemies:
		for anim: EnemyAnim in enemies.waiting_for(planet):
			_animation(anim)
	done = false


## What only takes reading, for the level to find: its pieces, its scatter and what stands far off.
func _level_files(planet: PlanetDef) -> void:
	for piece in PlanetDef.pieces_of(planet):
		if piece.glb != "":
			_want(piece.glb)
	var dress: Dictionary = Content.planet_dress.get(planet.id if planet else "", {})
	var scatter: Dictionary = dress.get("scatter", Content.level_scatter)
	for kind: String in scatter:
		for path: String in scatter[kind]:
			_want(path)
	for entry: Dictionary in dress.get("vista", Content.level_vista):
		_want(str(entry.path))


## Every icon the HUD may show in a match: of items and abilities, of effects ("effect_<id>") and of packs
## ("pack_<id>"). Each is read and drawn here, not at the frame that first shows it.
func _icons() -> void:
	var wanted: Array[Array] = []
	for def: ItemDef in Content.items.values():
		wanted.append([def.mod_id, def.id])
	for def: AbilityDef in Content.abilities.values():
		wanted.append([def.mod_id, def.id])
	for def: EffectDef in Content.effects.values():
		wanted.append([def.mod_id, "effect_" + def.id])
	for def: PackDef in Content.packs.values():
		wanted.append([def.mod_id, "pack_" + def.id])
	for icon: Array in wanted:
		_job([], HudStyle.icon.bind(icon[0], icon[1]))


static func _models_of(value: Variant) -> Array[String]:
	var out: Array[String] = []
	if value is String and ((value as String).ends_with(".glb") or (value as String).ends_with(".gltf")):
		out.append(value)
	elif value is Dictionary or value is Array:
		for part: Variant in (value.values() if value is Dictionary else value):
			out.append_array(_models_of(part))
	return out


func _sounds() -> void:
	if not Sfx.enabled:
		return
	for def: SoundDef in Content.sounds.values():
		_job(def.files, Sfx.prepare.bind([def.id] as Array[String]))


func _enemy(def: EnemyDef, planet: PlanetDef) -> void:
	if def.model == "":
		return
	var anim := EnemyAnim.of(def.model)
	if anim and EnemyView.comes_to(def, planet):
		_animation(anim)
	_job([def.model], _enemy_model.bind(def.model, anim == null))


func _enemy_model(path: String, still: bool) -> void:
	var model := Models.mesh(path, true)
	# A still model gets its outline's normals here, where there is time for it: in a step of their own.
	if model and still:
		_job([], _outline.bind(model))


func _outline(model: Mesh) -> void:
	Models.with_outline_normals(model)


func _hero(path: String) -> void:
	_spare = Models.player(Palette.solid(Palette.PLAYER_BODY), Palette.glow(Palette.PLAYER_NEON, 2.5), path)
	if _spare:
		_job([], _weapon)


## The weapon on its own, as the warm-up and a throw take it, and the hero without it, as with another weapon in hand:
## then the hero that was built for this goes. A surface a call: false while there is more.
func _weapon() -> bool:
	if not Models.polearm_step(_spare) or not Models.unarmed_step(_spare):
		return false
	var weapon := Models.polearm(_spare)
	if weapon:
		weapon.free()
	_spare.free()
	_spare = null
	return true


## Unpacked and made a texture of on a worker thread (Models.prepared_vat): the upload of one of these takes more
## than a frame. The renderer takes textures from any thread (on one that does not, this one waits for the main thread).
func _animation(anim: EnemyAnim) -> void:
	var path := anim.data_path
	if _unpacking.has(path) or Models.prepared_vat.has(path):
		return
	var make := func() -> ImageTexture:
		var image := Models.vat_image(anim)
		return ImageTexture.create_from_image(image) if image else null
	_on_thread(path, make, func(texture: ImageTexture) -> void:
		if texture:
			Models.prepared_vat[path] = texture)


## `make` runs on a worker thread; `then` gets what it returns on the main thread.
func _on_thread(key: String, make: Callable, then: Callable) -> void:
	var out: Array = [null]
	var task := WorkerThreadPool.add_task(func() -> void: out[0] = make.call(), false, "match prep")
	_unpacking[key] = {"out": out, "task": task}
	_jobs.append([PackedStringArray(), func() -> bool: return WorkerThreadPool.is_task_completed(task),
		_hand_over.bind(key, then)])
	done = false


func _hand_over(key: String, then: Callable) -> void:
	var work: Dictionary = _unpacking[key]
	_unpacking.erase(key)
	WorkerThreadPool.wait_for_task_completion(work.task)
	then.call(work.out[0])


## Asks the loader threads for a file that Godot loads itself; a mod's own file is read where it is used.
func _want(path: String) -> void:
	if path == "" or _files.has(path) or not ModFiles.is_imported(path):
		return
	_files[path] = null
	_to_ask.append(path)
	done = false


## Runs `then` on the main thread once these files are here.
func _job(paths: Array, then: Callable) -> void:
	for path: String in paths:
		_want(path)
	_jobs.append([PackedStringArray(paths), Callable(), then])
	done = false


func _process(_delta: float) -> void:
	if done:
		return
	Perf.step("match prep: files")
	while not _to_ask.is_empty():
		var path: String = _to_ask.pop_back()
		FileLoads.ask(path)
		_asked.append(path)
		if LoadBudget.spent():
			break
	for i in range(_asked.size() - 1, -1, -1):
		var path := _asked[i]
		if not FileLoads.busy(path):
			var got := FileLoads.take(path)
			_files[path] = got if got else false
			_asked.remove_at(i)
	var at := 0
	var ran := false
	while at < _jobs.size() and (not LoadBudget.spent() or (not ran and _held >= PATIENCE)):
		var job := _jobs[at]
		if not _ready_to_run(job):
			at += 1
			continue
		_jobs.remove_at(at)
		Perf.step("match prep: %s" % (job[2] as Callable).get_method())
		var got: Variant = (job[2] as Callable).call()
		if got is bool and not got:  # it has more to do: again, in this frame if there is time left
			_jobs.insert(at, job)
		ran = true
	_held = 0 if ran else _held + 1
	Perf.step()
	done = _jobs.is_empty() and _to_ask.is_empty() and _asked.is_empty()


func _ready_to_run(job: Array) -> bool:
	for path: String in job[0]:
		if _files.has(path) and _files[path] == null:
			return false
	var check: Callable = job[1]
	return not check.is_valid() or check.call()


## Left while at work: the threads are waited for.
func _exit_tree() -> void:
	for work: Dictionary in _unpacking.values():
		WorkerThreadPool.wait_for_task_completion(work.task)
	_unpacking.clear()
	for path in _asked:
		FileLoads.drop(path)
	_asked.clear()
	if _spare:
		_spare.free()
		_spare = null
