extends Node
## The Salt Waste's stone, measured on the models themselves and not on the boxes: wherever a piece's model stands in
## a walker's way, the height grid enemies walk on has it; over many seeds no chest is put inside it, and the channels
## from the plates to the seal go round it. Exits with
## code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/salt_stone.gd

const TIME_LIMIT := 900.0

const View := preload("res://mods/core/salt_seal_view.gd")
const Seal := preload("res://mods/core/salt_seal.gd")

const ID := "salt_waste"
const SEEDS := 24
const SPOTS := 600
## The height over the ground a point is taken at to be in a walker's way.
const AT := 1.0

var _frames := 0
var _failed := 0
var _channels := 0
var _turned := 0
var _buried: Array[String] = []
var _hang := 0.0
var _sunk := 0.0
var _meshes := {}  # piece id -> [faces, Dictionary metre cell -> first vertex of each face over it]


func _ready() -> void:
	Mods.load_all("client")
	Hooks.on("level.choose", func(ctx: Dictionary) -> void:
		ctx.planet = ID)
	PlanetDef.current = Content.planets[ID]


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 2:
		return
	_check_pieces()
	_check_chests()
	_check_search()
	print("[test] salt_stone: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## Every solid piece of the planet: the cells where its model is stone at walking height are in its grid.
func _check_pieces() -> void:
	var level := Level.new()
	var checked := 0
	var bad: Array[String] = []
	for id: String in Content.level_pieces:
		var piece: LevelPieceDef = Content.level_pieces[id]
		if not piece.glb.contains("/%s/" % ID) or piece.boxes.is_empty():
			continue
		var solid := PieceSolid.of(piece, level._scene_of(piece))
		if solid == null:
			continue
		checked += 1
		var mesh := _mesh(piece, level)
		var cols := piece.size.x * LevelPieceDef.STEPS + 1
		var missing := 0
		for j in solid.rows:
			for i in solid.columns:
				var at := solid.cell_middle(i, j)
				var sample_x := clampi(roundi(at.x + piece.size.x * 5.0), 0, cols - 1)
				var sample_z := clampi(roundi(at.y + piece.size.y * 5.0), 0, piece.size.y * LevelPieceDef.STEPS)
				var ground: float = piece.heights[sample_z * cols + sample_x]
				var top := solid.tops[j * solid.columns + i]
				if (top == PieceSolid.NO_TOP or top < ground + AT - 0.1) and _inside(mesh, Vector3(at.x, ground + AT, at.y)):
					missing += 1
		# A cell is a quarter of a square metre.
		if missing > 4:
			bad.append("%s %.0f m2" % [id, missing * 0.25])
	level.free()
	_check("the planet's solid pieces are measured (%d)" % checked, checked > 30, true)
	_check("enemies know of the stone that stands in their way", bad, [] as Array[String])


## Over many seeds, where chests may lie.
func _check_chests() -> void:
	var total := 0
	var worst := 0
	var where := {}
	for k in SEEDS:
		var s := k * 7919 + 3
		var level := Level.new()
		add_child(level)
		level.build(s, false, {"planet": ID})
		var stones: Array = []  # [the piece's place turned about, its mesh, id]
		for pl: Dictionary in level.layout.placements:
			if pl.kind != "piece" or not pl.props:
				continue
			var piece: LevelPieceDef = Content.level_pieces.get(pl.id)
			if piece == null or piece.boxes.is_empty():
				continue
			var place := Transform3D(Basis(Vector3.UP, int(pl.rot) * LevelPieceDef.QUARTER),
					pl.center + Vector3(0.0, pl.lift, 0.0))
			stones.append([place.affine_inverse(), _mesh(piece, level), pl.id])
		var rng := RandomNumberGenerator.new()
		rng.seed = s
		var inside := 0
		for i in SPOTS:
			var p := level.chest_point(rng)
			var point := Vector3(p.x, maxf(p.y, level.layout.terrain_at(p.x, p.z)) + 0.5, p.z)
			for stone: Array in stones:
				if _inside(stone[1], (stone[0] as Transform3D) * point):
					inside += 1
					where[stone[2]] = int(where.get(stone[2], 0)) + 1
					break
		total += inside
		worst = maxi(worst, inside)
		_walk_channels(level, stones, s)
		level.free()
	_check("no channel of the seal goes into stone (%d walked, %d turn)" % [_channels, _turned], _buried,
			[] as Array[String])
	_check("... and no stone of one hangs over the ground (%.2f m at most)" % _hang, _hang <= 0.12, true)
	_check("... or goes under a rise of it (%.2f m at most)" % _sunk, _sunk <= 0.12, true)
	print("      in stone by piece: %s" % str(where))
	_check("no seed has more than 2 of %d chest spots inside stone (worst %d)" % [SPOTS, worst], worst <= 2, true)
	_check("... and a seed has under one on average (%d over %d seeds)" % [total, SEEDS], total < SEEDS, true)


## The seal's view as a client has it: the search for its channels is never made in a frame, and only once a level.
func _check_search() -> void:
	var level := Level.new()
	add_child(level)
	level.build(21, false, {"planet": ID})
	var courts := Seal.sites(level.layout, Seal.COURT_TAG)
	var plates := Seal.sites(level.layout, Seal.PLATE_TAG)
	var world := World.new()
	world.level = level
	world.entities = Entities.new(world)
	var id := 1
	for plate: Vector3 in [plates[0], plates[1]]:
		world.entities.list[id] = {"id": id, "def": Seal.PLATE, "position": plate,
				"state": {"held": false, "until": 0.0, "linger": 10.0, "open": false}}
		id += 1
	world.entities.list[id] = {"id": id, "def": Seal.SEAL, "position": courts[0], "state": {"at": 0.0}}
	var searches: int = View.searches
	var in_frame: int = View.searches_in_frame
	var stones: Array[int] = []
	# Shut first, then the one that takes its place as the seal opens.
	for open: bool in [false, true]:
		var work := View.Work.new()
		work.entity_id = id
		work.open = open
		work.position = courts[0]
		add_child(work)
		work.set_process(false)
		work._world = world
		var had := work.get_child_count()
		work._process(0.016)
		# One channel a frame.
		work._process(0.016)
		var at_once: bool = work._plates.all(func(p: Dictionary) -> bool: return p.laid)
		var until := Time.get_ticks_msec() + 60000
		while not work._plates.all(func(p: Dictionary) -> bool: return p.laid) and Time.get_ticks_msec() < until:
			OS.delay_msec(10)
			work._process(0.016)
		stones.append(work.get_child_count() - had)
		if open:
			_check("the seal that opens has its channels within two frames", at_once, true)
		work.free()
	_check("both channels are laid, the same ones when it opens (%s)" % str(stones),
			stones[0] > 20 and stones[0] == stones[1], true)
	_check("... searched for once a level", View.searches - searches, 2)
	_check("... and never in a frame", View.searches_in_frame - in_frame, 0)
	world.entities.free()
	world.free()
	level.free()


## Both channels of a level, every half metre of their middle and their two edges, against the models.
func _walk_channels(level: Level, stones: Array, s: int) -> void:
	var courts := Seal.sites(level.layout, Seal.COURT_TAG)
	var plates := Seal.sites(level.layout, Seal.PLATE_TAG)
	if courts.is_empty() or plates.size() < 2:
		_buried.append("seed %d has no court or no two plates" % s)
		return
	for plate: Vector3 in [plates[0], plates[1]]:
		var line := View.route(View.Ground.new(level), plate, courts[0])
		_channels += 1
		_turned += 1 if line.size() > 2 else 0
		var lost := 0
		for ends: Array in View.stones_of(level, line):
			var a: Vector3 = ends[0]
			var b: Vector3 = ends[1]
			var side := Vector3(b.z - a.z, 0.0, a.x - b.x).normalized() * 0.4
			for i in 9:
				var p := a.lerp(b, i / 8.0)
				var under := p.y - View.floor_of(level, Vector2(p.x, p.z))
				_hang = maxf(_hang, under)
				_sunk = maxf(_sunk, -under)
				for off: Vector3 in [Vector3.ZERO, side, -side]:
					var point := p + off + Vector3(0.0, 0.35, 0.0)
					for stone: Array in stones:
						if _inside(stone[1], (stone[0] as Transform3D) * point):
							lost += 1
							break
		# A sample or two at a corner of a stone's foot is not the channel lost.
		if lost > 7:
			_buried.append("seed %d: %d samples" % [s, lost])


func _mesh(piece: LevelPieceDef, level: Level) -> Array:
	if not _meshes.has(piece.id):
		var scene: PackedScene = level._scene_of(piece)
		var faces := PackedVector3Array() if scene == null else PieceSolid._faces(scene)
		var cells := {}
		for f in range(0, faces.size(), 3):
			var a := faces[f]
			var b := faces[f + 1]
			var c := faces[f + 2]
			for x in range(floori(minf(a.x, minf(b.x, c.x))), floori(maxf(a.x, maxf(b.x, c.x))) + 1):
				for z in range(floori(minf(a.z, minf(b.z, c.z))), floori(maxf(a.z, maxf(b.z, c.z))) + 1):
					cells.get_or_add(Vector2i(x, z), []).append(f)
		_meshes[piece.id] = [faces, cells]
	return _meshes[piece.id]


## Whether a point, in a piece's own space, is in the stone of its model: more of the faces over it are turned up
## than down.
func _inside(mesh: Array, p: Vector3) -> bool:
	var faces: PackedVector3Array = mesh[0]
	# Off the round numbers, so that the line up from the point does not run along an edge.
	var x := p.x + 0.00137
	var z := p.z + 0.00071
	var turned := 0.0
	for f: int in (mesh[1] as Dictionary).get(Vector2i(floori(x), floori(z)), []):
		var a := faces[f]
		var b := faces[f + 1]
		var c := faces[f + 2]
		var area := (b.x - a.x) * (c.z - a.z) - (c.x - a.x) * (b.z - a.z)
		if absf(area) < 0.000001:
			continue
		var u := ((x - a.x) * (c.z - a.z) - (c.x - a.x) * (z - a.z)) / area
		var v := ((b.x - a.x) * (z - a.z) - (x - a.x) * (b.z - a.z)) / area
		if u < 0.0 or v < 0.0 or u + v > 1.0:
			continue
		if a.y + u * (b.y - a.y) + v * (c.y - a.y) > p.y:
			turned += signf(area)
	return turned > 0.0


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
