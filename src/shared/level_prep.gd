class_name LevelPrep
extends RefCounted
## The part of a level that is arithmetic alone: the layout, the height of the ground and the triangles of its collision.
## It can be made on a thread of its own, so that neither the server nor the loading screen stands still meanwhile, and
## before it is needed (`expect`: the next planet of a journey, while the ship is being boarded). What comes out is the
## same bit for bit however it was made: Level.build only puts it together.

var run_seed := 0
var planet_id := ""
## The complete rules of the level, after "level.rules" (Level.rules_of).
var rules: Dictionary = {}
var layout: LevelGenerator.Layout
## The ground alone, without what stands on it (Level.heights before the props).
var heights := PackedFloat32Array()
## The terrain's collision, chunk by chunk: [gx0, gz0, faces].
var chunks: Array = []
## The vault's height per cell of the height map and the triangles of its collision; both empty without one.
var vault := PackedFloat32Array()
var vault_chunks: Array = []
## Under a vault or over a void, what a player on foot walks (Level.walked); empty without either.
var walked: Array = []
## The layout is whole and nothing changes it any more; the heights and the collision may still be at work.
var laid := false
var _thread: Thread

## Made ahead for a level that may come next, and work nobody wants any more that has not ended yet.
static var _expected: LevelPrep
static var _left: Array[LevelPrep] = []
## Every one whose thread has not been joined yet, whoever holds it: none may outlive the match.
static var _started: Array[LevelPrep] = []


func _init(p_seed: int, p_planet: String, p_rules: Dictionary) -> void:
	run_seed = p_seed
	planet_id = p_planet
	rules = p_rules


## Here and now. `own`: the layout a mod's generator has already made; a threaded one (PlanetDef.generator_threaded)
## runs here.
func make(pieces: Array[LevelPieceDef], shape: Callable, parallel: bool, planned: Callable = Callable(),
		own: LevelGenerator.Layout = null) -> void:
	layout = own
	var planet: PlanetDef = Content.planets.get(planet_id)
	if layout == null and planet and planet.generator_threaded:
		var asked := rules.duplicate()
		asked["parallel"] = parallel
		layout = Level.own_layout(planet, run_seed, pieces, asked)
	if layout == null:
		layout = LevelGenerator.generate(run_seed, pieces, rules, planned, parallel)
	layout.parallel = parallel
	if shape.is_valid():
		shape.call(layout, pieces, rules, run_seed)
	# Under a vault there is no land to fly over: the ceiling goes by what is under the flyer, or one would rise through
	# a hole of the vault and out over it.
	layout.land_top = -INF if layout.has_vault() else _land_top(layout)
	laid = true
	heights = Level.terrain_heights(layout, parallel)
	chunks = Level.terrain_chunks(layout, parallel)
	if layout.has_vault():
		vault = Level.vault_heights(layout, parallel)
		vault_chunks = Level.vault_collision(layout, parallel)
	if layout.has_vault() or layout.has_abyss():
		walked = Level.walked(layout)


static func _land_top(of: LevelGenerator.Layout) -> float:
	var n := of.samples()
	var from := int(of.outer_half() - of.map_half())
	var top := -INF
	for j in range(from, n - from):
		var row := of.terrain.slice(j * n + from, (j + 1) * n - from)
		row.sort()
		top = maxf(top, row[row.size() - 1])
	return top


## On a thread of its own: wait until `done`, then `finish`.
func start(pieces: Array[LevelPieceDef], shape: Callable, parallel: bool, planned: Callable = Callable(),
		own: LevelGenerator.Layout = null) -> void:
	_thread = Thread.new()
	_started.append(self)
	_thread.start(make.bind(pieces, shape, parallel, planned, own), Thread.PRIORITY_NORMAL if parallel else Thread.PRIORITY_LOW)


func done() -> bool:
	return _thread == null or not _thread.is_alive()


func finish() -> void:
	if _thread:
		_thread.wait_to_finish()
		_thread = null
		_started.erase(self)


## The level a server or a client is about to build: what was made ahead if it fits, else begun now. Call it with the
## level named (Stages.info); build with it once `done`.
static func of_level(info: Dictionary) -> LevelPrep:
	var run_seed := int(info.get("seed", 0))
	var rules := Level.rules_of(run_seed, info)
	var planet: PlanetDef = PlanetDef.current
	var prep := taken(run_seed, str(info.get("planet", "")), rules)
	if prep:
		return prep
	prep = LevelPrep.new(run_seed, str(info.get("planet", "")), rules)
	var pieces := PlanetDef.pieces_of(planet)
	var own: LevelGenerator.Layout = null
	if planet == null or not planet.generator_threaded:
		own = Level.own_layout(planet, run_seed, pieces, rules)
	prep.start(pieces, planet.shape if planet else Callable(), true, Callable(), own)
	return prep


## Begins the level that will probably come next, on one thread, low in priority: the match goes on. If another one
## comes after all, it is thrown away. A planet with a generator of its own is made ahead only if that is threaded:
## any other runs on the main thread.
static func expect(info: Dictionary) -> void:
	var planet: PlanetDef = Content.planets.get(info.get("planet", ""))
	if planet and planet.generator.is_valid() and not planet.generator_threaded:
		return
	var run_seed := int(info.get("seed", 0))
	var rules := LevelGenerator.roughen(LevelGenerator.planet_rules(planet), RunOptions.modifiers)
	if _expected and _expected.fits(run_seed, str(info.get("planet", "")), rules):
		return
	give_up(_expected)
	_expected = LevelPrep.new(run_seed, str(info.get("planet", "")), rules)
	_expected.start(PlanetDef.pieces_of(planet), planet.shape if planet else Callable(), false)


## What was made ahead for exactly this level, or null; anything else made ahead is given up.
static func taken(p_seed: int, p_planet: String, p_rules: Dictionary) -> LevelPrep:
	var prep := _expected
	_expected = null
	if prep and prep.fits(p_seed, p_planet, p_rules):
		return prep
	give_up(prep)
	return null


## The layout of what is being made ahead for this level, once it is laid; null until then, or if something else is
## made ahead. It stays there to be taken (the chart table of the ship, ChartTable).
static func expected_layout(p_seed: int, p_planet: String) -> LevelGenerator.Layout:
	if _expected == null or _expected.run_seed != p_seed or _expected.planet_id != p_planet or not _expected.laid:
		return null
	return _expected.layout


func fits(p_seed: int, p_planet: String, p_rules: Dictionary) -> bool:
	return run_seed == p_seed and planet_id == p_planet and rules == p_rules


## Nobody wants it: it is joined once it has ended.
static func give_up(prep: LevelPrep) -> void:
	if prep:
		_left.append(prep)
	for i in range(_left.size() - 1, -1, -1):
		if _left[i].done():
			_left[i].finish()
			_left.remove_at(i)


## Waits for every thread still at work (seconds at most: a level's arithmetic): the match ends. Whatever they call
## is still there while the world leaves the tree, and not later.
static func drop_all() -> void:
	for prep: LevelPrep in _started.duplicate():
		prep.finish()
	_expected = null
	_left.clear()
