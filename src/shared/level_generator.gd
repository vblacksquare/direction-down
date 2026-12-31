class_name LevelGenerator
extends RefCounted
## Lays out a level from the run seed: a square of blocks (the playable map) inside a ring of further
## blocks (the world beyond the border), filled with pieces, and shapes the terrain from them. Pure data,
## no nodes: the server and every client run it and must get the same layout, so it uses one seeded
## RandomNumberGenerator and LevelNoise, and walks only arrays and sorted lists.
##
## 1. the spawn area (the middle of the map) is flat;
## 2. the cannon target, a flat 3x3 site, goes inside the map, off its border and far from the spawn;
## 3. water pieces (ponds, lakes) and structures (towers), a few each, spaced apart;
## 4. pieces with more than one block, the largest first, until `fill_ratio` of the free cells is covered;
## 5. every cell left gets a 1x1 piece.
## Pieces are picked by weight and rotated by a random multiple of 90 degrees; no piece goes next to another
## of the same id. LevelTerrain then turns the pieces into one continuous height field: macro relief, a river,
## explosion craters, and a smooth flat spawn and target (the blocks leave no trace).

## The target site is this many blocks on a side.
const TARGET_BLOCKS := 3
## Placement tries for each size of piece before the generator gives up on it.
const TRIES_PER_TIER := 600
## Tries to place one water piece or structure.
const TRIES_PER_SPECIAL := 300
## Water level value of a sample without water.
const WATER_NONE := -1000.0
## Over a void (Layout.abyss) the height of a place with no ground in it is this far under the void's line.
const VOID_DROP := 100.0
## Layout meta a planet's shape may set: a PackedByteArray, one per terrain sample, not 0 where no grass grows.
const BARE := &"bare_ground"
## A megastructure this large (blocks) is placed at most once in a world.
const GIANT_AREA := 16
## Landmarks whose id starts with one of these words all look alike: only one of them stands in a world.
const ONE_FAMILY: Array[String] = ["pipe", "obelisk"]

## Rules a mod may change in the "level.rules" hook before the level is built.
const DEFAULT_RULES := {
	## The playable map: this many blocks on a side (odd, so a block lies in the middle).
	"map_blocks": 41,
	## Blocks of world around the map; beyond them is the wall. The fog there slows a player down block by block
	## and stops him at the start of the last one (Level.fog_depth).
	"ring_blocks": 10,
	## Share of the cells that larger pieces cover before the 1x1 filler.
	"fill_ratio": 0.5,
	## Blocks kept flat around the middle one (1: the middle 3x3 blocks).
	"spawn_clear_blocks": 1,
	## Least distance from the spawn to the target's centre, metres.
	"target_min_distance": 130.0,
	## Blocks between the target and the border of the map.
	"target_margin_blocks": 1,
	## Water pieces and structures inside the map (the ring gets about half as many more), and the least
	## distance between two of a kind, metres.
	"water_min": 7,
	"water_max": 10,
	"water_spacing": 55.0,
	"structure_min": 3,
	"structure_max": 4,
	"structure_spacing": 90.0,
	## Megastructures (tag "mega"): this many in the map and one more in the ring, `mega_spacing` metres apart
	## and from structures.
	"mega_min": 1,
	"mega_max": 2,
	"mega_spacing": 110.0,
	## Most pieces of 16 blocks or more (the biggest megastructures) in the whole world.
	"biggest_max": 2,
	## Giant forms (monoliths, cliffs, bones, fallen pipes, the big alien tower): pieces whose id starts with one of
	## these are placed like structures, `giant_min`..`giant_max` in the map (about half as many more in the
	## ring) `giant_spacing` metres apart, and never as filler: a few dramatic ones, not a forest.
	"giant_prefixes": ["monolith_", "cliff_", "bones_", "pipe_", "tower_alien_3x3_b"],
	"giant_min": 2,
	"giant_max": 3,
	"giant_spacing": 90.0,
	## Scenes (tag "scene", one block): how many the whole world has at most and how far apart, metres. They take the
	## place of plain ground once everything else stands, so the rest of the world is the same without them. How far
	## they keep from the middle of ponds, structures and giants, metres.
	"scene_count": 140,
	"scene_spacing": 28.0,
	"scene_clear": 20.0,
	## This many of them stand round the arrival, this far from the middle of the world at most, metres: the first
	## thing seen is not an empty field.
	"scene_welcome": 5,
	"scene_welcome_reach": 55.0,
	## Vistas (tag "vista", two blocks by two): big subjects seen from far off, placed like scenes and before them: how
	## many the whole world has at most (the first four round the arrival), how far apart, and how far from the middle
	## of ponds, structures and giants, metres.
	"vista_count": 12,
	"vista_spacing": 75.0,
	"vista_clear": 18.0,
	## Relief that is continuous over the whole world: peak height (m) and wavelength (m) of the first layer.
	"macro_amplitude": 4.0,
	"macro_wavelength": 150.0,
	## Real differences in height, drawn by every run from its seed (LevelRelief); false: none, the level as above.
	## A planet of its own has them only when its rules say "relief": true (planet_rules).
	"relief": true,
	## The share of runs that stay as flat as that. The others multiply the macro relief's peak by `relief_scale` and
	## its wavelength by `relief_stretch` (longer, so that twice the height is not twice as steep), and get raised
	## land of one of `highland_shapes`.
	"relief_flat_chance": 0.2,
	"relief_scale": 2.0,
	"relief_stretch": 1.3,
	## The raised land: the share of the map that is high, and how high above the low land, metres (give or take
	## `highland_height_spread` of it from run to run).
	"highland_share": 0.3,
	"highland_height": 12.0,
	"highland_height_spread": 0.15,
	## The shapes a run draws from, by id: {"weight", "form" (LevelRelief.FORMS), "share" and "height" (a multiplier)
	## for this shape alone, "count" for "spots"}; or "field" instead of "form", a Callable (LevelRelief.field).
	"highland_shapes": {
		"edge": {"weight": 1.0, "form": "side"},
		"two_edges": {"weight": 0.8, "form": "sides"},
		"plateau": {"weight": 1.0, "form": "centre"},
		"hollow": {"weight": 0.8, "form": "rim", "share": 0.55},
		"terrace": {"weight": 0.8, "form": "diagonal", "share": 0.4},
		"mesas": {"weight": 0.8, "form": "spots", "count": 2, "share": 0.2},
	},
	## How far noise moves the border of the high land, metres.
	"highland_wander": 45.0,
	## The hillside runs over this many metres: the shortest is steep, rock showing; the longest a gentle way up.
	## Ramps of `highland_ramp_run`, `highland_ramp_width` wide, stand no further than `highland_ramp_spacing` apart
	## along the border.
	"highland_run_min": 20.0,
	"highland_run_max": 55.0,
	"highland_ramp_run": 62.0,
	"highland_ramp_width": 70.0,
	"highland_ramp_spacing": 100.0,
	## Under structures, ponds, big pieces with props and the boss's site the ground is flat; round them it climbs or
	## falls by no more than this much per metre.
	"relief_pad_slope": 0.4,
	## Test switch (--relief=KIND): a kind the run takes whatever it drew: "flat", a shape id, "raised" (any shape).
	"relief_force": "",
	## Around the spawn and the target the ground blends into flat over this many metres.
	"flatten_distance": 24.0,
	## The rivers: on or off, how many (side by side, edge to edge of the world, `river_spacing` metres apart), half
	## width and depth of a channel (m), and the bank it slopes up over (m).
	"river": true,
	"river_count": 2,
	"river_spacing": 45.0,
	"river_half_width": 3.5,
	"river_depth": 1.0,
	"river_bank": 5.0,
	## Explosion craters inside the map (the ring gets 60% more) and their radii, metres.
	"crater_min": 26,
	"crater_max": 40,
	"crater_radius_min": 3.0,
	"crater_radius_max": 12.0,
}


## The result of generate().
class Layout:
	extends RefCounted
	## Blocks on a side of the whole generated square (map and ring).
	var total := 0
	## Whether building this level may use the worker threads (see LevelPrep.make): a planet's shape honours it.
	var parallel := true
	## Blocks of the playable map and the ring around it.
	var map_blocks := 0
	var ring_blocks := 0
	## Placed pieces in placement order: {"id", "cell" (Vector2i, the corner with the lowest x and z),
	## "rot" (quarter turns), "size" (Vector2i, after the turn), "center" (Vector3, metres), "kind"
	## ("piece", "spawn" or "target"), "lift" (the macro relief under the centre: props are lifted by it), "props" (false when the river or
	## a crater took the piece's props)}.
	var placements: Array[Dictionary] = []
	## Terrain height on a 1 m grid of (total*10+1)^2 samples, row-major, x = -half + i, z = -half + j:
	## pieces + macro relief + river + craters, spawn and target flattened.
	var terrain := PackedFloat32Array()
	## The void (since API 1.35): ground lower than this is no ground at all. -INF: there is none. Only a square of the
	## grid whose corners are all above it is ground, or three of them (the triangle they make): nothing is drawn or
	## collides anywhere else. Whoever drops under this height is swallowed (a player is put back on firm ground at a
	## price, an enemy dies, a boss is put back), nobody on foot walks over the edge by itself, and nothing is put down
	## there.
	var abyss := -INF
	## The vault: a second height field on the same samples, the height of its underside, INF where the sky is open.
	## Empty: no vault at all. Everything at or above it is rock: it collides, stops projectiles and flyers, and nothing
	## appears there. A wall is the ground rising until it meets it. A generator or a planet's `shape` may fill it
	## (`roof`).
	var vault := PackedFloat32Array()
	## What a generator or a planet's `shape` notes about the level it made, for the planet's own code (where a pit lies):
	## plain values, the same on the server and every client.
	var notes: Dictionary = {}
	## Water surface height per sample, WATER_NONE where there is none (a pond's core, the river's corridor).
	## Water shows where the terrain is lower.
	var water := PackedFloat32Array()
	## Of a generator of a mod: how much lighter (to 1) or darker (to -1) the ground is drawn at each sample, on top of
	## what its form gives it (TerrainView): furrows, a beaten track. Empty: nothing.
	var tones := PackedFloat32Array()
	## Solid props in level coordinates, [cx, cy, cz, sx, sy, sz], lifted onto the relief; props in the way
	## of the river or a crater are gone.
	var boxes: Array = []
	## Explosion craters, Vector4(x, z, radius, depth).
	var craters: Array[Vector4] = []
	## What the run drew of the relief: "" without the rules' relief, LevelRelief.KIND_FLAT, or a shape id.
	var relief_kind := ""
	## The raised land, null on a flat run.
	var relief: LevelRelief
	## The lowest and highest ground, metres; both 0 unless there is raised land.
	var lowest := 0.0
	var highest := 0.0
	## The highest ground of the playable map, metres, without what stands on it: what a flight is measured from
	## (PlayerMotor, "flight_over_land"). LevelPrep sets it on every level.
	var land_top := 0.0
	## The first river: its centre line every 2 m, half width and water surface height at each point; empty
	## when there is none.
	var river_points := PackedVector2Array()
	var river_half := PackedFloat32Array()
	var river_y := PackedFloat32Array()
	## Every river, the first one included: {"points": PackedVector2Array, "half": PackedFloat32Array, "y": PackedFloat32Array}.
	var rivers: Array[Dictionary] = []
	## Macro relief parameters (see macro_offset).
	var macro_seed := 0
	var macro_amplitude := 0.0
	var macro_wavelength := 83.0
	## The cannon target site (x, z in metres) and its first cell.
	var target_rect := Rect2()
	var target_cell := Vector2i.ZERO
	## The flat spawn area (x, z in metres).
	var spawn_rect := Rect2()
	## The side of the world (a unit vector in x, z) where the land ends in open sea; zero: land all round (FarGround).
	var sea := Vector2.ZERO
	## How high the low hills beyond the edge of the world may stand, as a share of the usual (FarGround); a generator
	## of a mod lowers it for a land that is flat to the horizon.
	var far_rise := 1.0
	## Ground under this height is washed by a tide (Level sets it): TerrainView draws it wet and bare.
	var wet_below := WATER_NONE
	## Of a generator of a mod: models without collision, {"path", "transform"}, and the boxes drawn as they are,
	## [cx, cy, cz, sx, sy, sz, Color, walkable] (see add_box).
	var models: Array[Dictionary] = []
	var drawn_boxes: Array = []
	## Of a generator of a mod: collision that is not drawn here, each entry triangles, three points each: the rock a
	## generator draws by itself, a lid over a shaft. It stops players, cameras, aim and instant shots; flying
	## projectiles, enemies and the ground go by the height map and do not know it.
	var solids: Array[PackedVector3Array] = []
	## Of a generator of a mod: where nothing of the run is put down (chests, structures, camps: Level.ground_point and
	## open_ground), one byte per terrain sample, not 0 there; empty: everywhere may be used. For ground that stands too
	## high to be reached, or that something else needs free.
	var barred := PackedByteArray()

	## A solid box at `center`, metres: collision, a floor for everybody, and drawn in `color`. With `walkable` false it
	## is overhead (a roof, a lintel): it collides and is drawn, but is not the ground: enemies walk under it and nothing
	## appears on top of it.
	func add_box(center: Vector3, size: Vector3, color: Color = Color(0.36, 0.37, 0.4), walkable: bool = true) -> void:
		var box := [center.x, center.y, center.z, size.x, size.y, size.z]
		if walkable:
			boxes.append(box)
		drawn_boxes.append(box + [color, walkable])

	## Sets the ground: height(x, z) in metres, asked for every metre.
	func shape(height: Callable) -> void:
		var n := samples()
		for j in n:
			for i in n:
				terrain[j * n + i] = float(height.call(i - outer_half(), j - outer_half()))

	## Sets the vault: height(x, z) in metres (INF: open sky), asked for every metre.
	func roof(height: Callable) -> void:
		var n := samples()
		vault.resize(n * n)
		for j in n:
			for i in n:
				vault[j * n + i] = float(height.call(i - outer_half(), j - outer_half()))

	## Whether there is a vault over any of it.
	func has_vault() -> bool:
		return not vault.is_empty()

	## The height of the vault over (x, z): its triangles, cut as the ground's are. INF under open sky, with no vault
	## and outside the square.
	func vault_at(x: float, z: float) -> float:
		var n := samples()
		var gx := x + outer_half()
		var gz := z + outer_half()
		if vault.is_empty() or gx < 0.0 or gz < 0.0 or gx >= n - 1 or gz >= n - 1:
			return INF
		var i := int(gx)
		var j := int(gz)
		var a := vault[j * n + i]
		var b := vault[j * n + i + 1]
		var c := vault[(j + 1) * n + i]
		var d := vault[(j + 1) * n + i + 1]
		return INF if a + b + c + d == INF else LevelGenerator.triangle_height(a, b, c, d, gx - i, gz - j)

	## What is missing for a level to be built of it, "" if nothing.
	func problem() -> String:
		if total <= 0 or map_blocks <= 0 or total != map_blocks + 2 * ring_blocks:
			return "no size (map_blocks + 2 * ring_blocks = total)"
		if terrain.size() != samples() * samples() or water.size() != terrain.size():
			return "a terrain or water of another size"
		if not vault.is_empty() and vault.size() != terrain.size():
			return "a vault of another size"
		return ""

	## Half the side of the whole generated square, metres.
	func outer_half() -> float:
		return total * LevelPieceDef.BLOCK * 0.5

	## Half the side of the playable map, metres.
	func map_half() -> float:
		return map_blocks * LevelPieceDef.BLOCK * 0.5

	## Terrain samples on a side.
	func samples() -> int:
		return total * LevelPieceDef.STEPS + 1

	## The continuous low-frequency relief at (x, z), metres: swells of a few metres, and on a run with raised land
	## that too (0 at the spawn then). Under what is kept flat the ground differs from it (LevelTerrain).
	func macro_offset(x: float, z: float) -> float:
		var swell := macro_amplitude * (LevelNoise.fbm(x, z, macro_wavelength, 2, macro_seed) - 0.5) * 4.0
		return swell + relief.at(x, z) - relief.base if relief else swell

	## Whether there is a void anywhere in it (abyss).
	func has_abyss() -> bool:
		return abyss > -INF

	## Whether (x, z) is over the void: no ground there.
	func is_void(x: float, z: float) -> bool:
		return abyss > -INF and terrain_at(x, z) < abyss

	## Whether (x, z) and everything `margin` metres round it is ground.
	func is_firm(x: float, z: float, margin: float = 0.0) -> bool:
		if abyss == -INF:
			return true
		if terrain_at(x, z) < abyss:
			return false
		if margin > 0.0:
			var across := margin * 0.7071
			for at: Vector2 in [Vector2(margin, 0.0), Vector2(-margin, 0.0), Vector2(0.0, margin), Vector2(0.0, -margin),
					Vector2(across, across), Vector2(-across, across), Vector2(across, -across), Vector2(-across, -across)]:
				if terrain_at(x + at.x, z + at.y) < abyss:
					return false
		return true

	## Terrain height under (x, z): the surface of the triangles the collision and the mesh use
	## (each metre square is cut along its (x0, z0) - (x1, z1) diagonal). 0 outside the square.
	func terrain_at(x: float, z: float) -> float:
		var n := samples()
		var gx := x + outer_half()
		var gz := z + outer_half()
		if gx < 0.0 or gz < 0.0 or gx >= n - 1 or gz >= n - 1:
			return 0.0
		var i := int(gx)
		var j := int(gz)
		var k := j * n + i
		if abyss > -INF:
			return LevelGenerator.firm_height(terrain[k], terrain[k + 1], terrain[k + n], terrain[k + n + 1], gx - i,
				gz - j, abyss)
		return LevelGenerator.triangle_height(terrain[k], terrain[k + 1], terrain[k + n], terrain[k + n + 1], gx - i,
			gz - j)

	## Whether nothing of the run may be put down at (x, z) (see barred).
	func is_barred(x: float, z: float) -> bool:
		var n := samples()
		if barred.size() != n * n:
			return false
		var i := clampi(roundi(x + outer_half()), 0, n - 1)
		var j := clampi(roundi(z + outer_half()), 0, n - 1)
		return barred[j * n + i] != 0

	## Water surface height at the sample nearest to (x, z), WATER_NONE where there is none.
	func water_at(x: float, z: float) -> float:
		var n := samples()
		var i := roundi(x + outer_half())
		var j := roundi(z + outer_half())
		if i < 0 or j < 0 or i >= n or j >= n:
			return LevelGenerator.WATER_NONE
		return water[j * n + i]

	## True where (x, z) is under water: water there, and the ground below its surface.
	func is_water(x: float, z: float, margin: float = 0.0) -> bool:
		var w := water_at(x, z)
		return w > LevelGenerator.WATER_NONE and terrain_at(x, z) < w + margin - 0.03

	## How deep the water is at (x, z), 0 on dry land.
	func water_depth(x: float, z: float) -> float:
		var w := water_at(x, z)
		return maxf(w - terrain_at(x, z), 0.0) if w > LevelGenerator.WATER_NONE else 0.0

## Which halves of a square over a void are ground, its corners h00 (x0, z0), h10, h01 and h11 and the void's line
## `abyss`: 1 the first triangle, 2 the second, with 4 the square is cut along its other diagonal. Usually the first
## is (00, 10, 11) and the second (00, 11, 01); cut the other way they are (00, 10, 01) and (10, 11, 01). A square with
## one corner in the void keeps the triangle of the other three, whichever way that cuts it.
static func ground_halves(h00: float, h10: float, h01: float, h11: float, abyss: float) -> int:
	var void00 := h00 < abyss
	var void10 := h10 < abyss
	var void01 := h01 < abyss
	var void11 := h11 < abyss
	match int(void00) + int(void10) + int(void01) + int(void11):
		0:
			return 3
		1:
			if void00:
				return 6
			if void11:
				return 5
			return 2 if void10 else 1
	return 0


## The height at (fx, fz) of a square over a void (both 0 to 1), by the triangles ground_halves keeps; VOID_DROP under
## `abyss` where it keeps none.
static func firm_height(h00: float, h10: float, h01: float, h11: float, fx: float, fz: float, abyss: float) -> float:
	var halves := ground_halves(h00, h10, h01, h11, abyss)
	if halves == 3:
		return triangle_height(h00, h10, h01, h11, fx, fz)
	if halves == 6 and fx + fz >= 1.0:
		return h11 + (h01 - h11) * (1.0 - fx) + (h10 - h11) * (1.0 - fz)
	if halves == 5 and fx + fz <= 1.0:
		return h00 + (h10 - h00) * fx + (h01 - h00) * fz
	if (halves == 2 and fz >= fx) or (halves == 1 and fx >= fz):
		return triangle_height(h00, h10, h01, h11, fx, fz)
	return abyss - VOID_DROP


## Height inside one metre square from its corner heights (h00 at the lowest x and z, h10 one step along
## x, h01 along z) at fractions fx, fz of the square.
static func triangle_height(h00: float, h10: float, h01: float, h11: float, fx: float, fz: float) -> float:
	if fx >= fz:
		return h00 + fx * (h10 - h00) + fz * (h11 - h10)
	return h00 + fx * (h11 - h01) + fz * (h01 - h00)


## The rules with the defaults filled in for whatever `rules` leaves out.
static func complete_rules(rules: Dictionary) -> Dictionary:
	var out := DEFAULT_RULES.duplicate(true)
	for k: String in rules:
		out[k] = rules[k]
	return out


## Makes the land of these rules rougher for the run modifiers that ask for it (ModifierDef.land). Only a planet with the
## relief of the run has any: the land of another is its own. In place, before the mods' "level.rules".
static func roughen(rules: Dictionary, modifiers: Array) -> Dictionary:
	if not bool(rules.relief):
		return rules
	for id: String in modifiers:
		var def: ModifierDef = Content.modifiers.get(id)
		if def == null or def.land.is_empty():
			continue
		var rise := maxf(float(def.land.get("rise", 1.0)), 0.0)
		var often := maxf(float(def.land.get("often", 1.0)), 0.1)
		rules.relief_flat_chance = clampf(1.0 - (1.0 - float(rules.relief_flat_chance)) * often, 0.0, 1.0)
		rules.macro_amplitude = float(rules.macro_amplitude) * rise
		rules.macro_wavelength = float(rules.macro_wavelength) / often
		rules.highland_height = float(rules.highland_height) * rise
		# The ways up grow with the height, or nobody would walk up them; the rest of a hillside only gets steeper.
		rules.highland_ramp_run = float(rules.highland_ramp_run) * maxf(rise, 1.0)
		var shapes: Dictionary = (rules.highland_shapes as Dictionary).duplicate(true)
		for shape: Dictionary in shapes.values():
			if shape.has("count"):
				shape.count = maxi(roundi(float(shape.count) * often), 1)
		rules.highland_shapes = shapes
	return rules


## The complete rules a planet starts from (null: the first planet). Its relief stays its own unless its rules ask
## for the relief of the run.
static func planet_rules(planet: PlanetDef) -> Dictionary:
	if planet == null:
		return complete_rules({})
	var out := complete_rules(planet.rules)
	if not planet.rules.has("relief"):
		out.relief = false
	return out


## Flat ground of this size with the spawn in the middle and the boss's site near the border: a start for a generator of a
## mod's own.
static func blank(map_blocks: int, ring_blocks: int) -> Layout:
	var out := Layout.new()
	out.map_blocks = map_blocks
	out.ring_blocks = ring_blocks
	out.total = map_blocks + 2 * ring_blocks
	out.terrain.resize(out.samples() * out.samples())
	out.water.resize(out.terrain.size())
	out.water.fill(WATER_NONE)
	var block := float(LevelPieceDef.BLOCK)
	out.spawn_rect = Rect2(-1.5 * block, -1.5 * block, 3.0 * block, 3.0 * block)
	var side := TARGET_BLOCKS * block
	out.target_rect = Rect2(-side * 0.5, -out.map_half() + block, side, side)
	out.target_cell = Vector2i(((out.target_rect.position + Vector2.ONE * out.outer_half()) / block).round())
	return out


## Builds the layout for `run_seed` from `pieces` (any order: they are sorted here) under `rules`. `planned`, if given,
## gets a copy of the placements as soon as every piece has its place, long before the terrain is done. Without
## `parallel` the terrain is made on the calling thread alone (for work done ahead, while the match goes on); the result is
## the same either way.
static func generate(run_seed: int, pieces: Array[LevelPieceDef], rules: Dictionary, planned: Callable = Callable(),
		parallel: bool = true) -> Layout:
	rules = complete_rules(rules)
	var gen := _Run.new()
	gen.planned = planned
	gen.parallel = parallel
	gen.start(run_seed, pieces, rules)
	return gen.layout


## The working state of one generate() call.
class _Run:
	extends RefCounted
	var layout := Layout.new()
	var planned := Callable()
	var parallel := true
	var rng := RandomNumberGenerator.new()
	var rules: Dictionary
	var flat: LevelPieceDef
	## Filler pieces by footprint area, sorted by id; the areas, largest first; water pieces; structures.
	var by_area: Dictionary = {}
	var areas: Array[int] = []
	var waters: Array = []
	var structures: Array = []
	var megas: Array = []
	var giants_list: Array = []
	var scenes: Array = []
	var vistas: Array = []
	var _vista_centers: Array[Vector2] = []
	## Placement index covering each cell, -1 when free.
	var occupant := PackedInt32Array()
	var total := 0
	var pieces_by_id: Dictionary = {}
	## Cells of the spawn area and the target site, for keeping special pieces off them.
	var _reserved: Array[Rect2i] = []
	## Centres (x, z) of what was placed per class, for spacing.
	var _centers := {"water": [], "structure": [], "mega": [], "giant": []}
	## Families of the structures, megastructures and giants placed so far (see _family).
	var _seen := {}
	## Megastructures of 16 blocks or more placed so far (at most one).
	var _biggest := 0

	func start(run_seed: int, pieces: Array[LevelPieceDef], p_rules: Dictionary) -> void:
		rules = p_rules
		rng.seed = run_seed ^ 0x4C564C47
		var map_blocks := int(rules.map_blocks)
		var ring := int(rules.ring_blocks)
		total = map_blocks + 2 * ring
		layout.total = total
		layout.map_blocks = map_blocks
		layout.ring_blocks = ring
		occupant.resize(total * total)
		occupant.fill(-1)
		_sort_pieces(pieces)
		_place_spawn()
		_place_target()
		_place_specials(megas, "mega", int(rules.mega_min), int(rules.mega_max), float(rules.mega_spacing))
		_place_specials(giants_list, "giant", int(rules.giant_min), int(rules.giant_max), float(rules.giant_spacing))
		_place_specials(waters, "water", int(rules.water_min), int(rules.water_max), float(rules.water_spacing))
		_place_specials(structures, "structure", int(rules.structure_min), int(rules.structure_max),
			float(rules.structure_spacing))
		_place_large()
		_fill_small()
		_place_vistas(run_seed)
		_place_scenes(run_seed)
		if planned.is_valid():
			planned.call(layout.placements.duplicate(true))
		layout.macro_seed = (run_seed * 7 + 13) & 0x7FFFFFFF
		layout.macro_amplitude = float(rules.macro_amplitude)
		layout.macro_wavelength = float(rules.macro_wavelength)
		_raise(run_seed)
		LevelTerrain.compose(layout, pieces_by_id, rules, run_seed, parallel)

	## The relief this run draws: more swell, and raised land of one shape.
	func _raise(run_seed: int) -> void:
		layout.relief_kind = LevelRelief.draw(run_seed, rules)
		if layout.relief_kind == "" or layout.relief_kind == LevelRelief.KIND_FLAT:
			return
		layout.macro_amplitude *= float(rules.relief_scale)
		layout.macro_wavelength *= float(rules.relief_stretch)
		var relief := LevelRelief.make(layout, rules, run_seed, layout.relief_kind, parallel)
		relief.base = relief.at(0.0, 0.0) + layout.macro_offset(0.0, 0.0)
		layout.relief = relief

	func _sort_pieces(pieces: Array[LevelPieceDef]) -> void:
		flat = LevelBuiltinPieces.flat()
		var sorted := pieces.duplicate()
		sorted.sort_custom(func(a: LevelPieceDef, b: LevelPieceDef) -> bool: return a.id < b.id)
		for p: LevelPieceDef in sorted:
			pieces_by_id[p.id] = p
			if p.weight <= 0.0:
				continue
			if p.has_tag(LevelPieceDef.TAG_VISTA) and p.size == Vector2i(2, 2):
				vistas.append(p)
			elif p.has_tag(LevelPieceDef.TAG_SCENE) and p.area() == 1:
				scenes.append(p)
			elif p.has_water() or p.has_tag(LevelPieceDef.TAG_WATER):
				waters.append(p)
			elif p.is_mega():
				megas.append(p)
			elif _is_giant(p):
				giants_list.append(p)
			elif p.is_structure():
				structures.append(p)
			elif p.has_tag(LevelPieceDef.TAG_TERRAIN) or p.has_tag(LevelPieceDef.TAG_ROCKS):
				if not by_area.has(p.area()):
					by_area[p.area()] = []
				by_area[p.area()].append(p)
		if pieces_by_id.has("flat"):
			flat = pieces_by_id["flat"]
		else:
			pieces_by_id["flat"] = flat
		for a: int in by_area:
			areas.append(a)
		areas.sort()
		areas.reverse()

	func _is_giant(p: LevelPieceDef) -> bool:
		for prefix: String in rules.giant_prefixes:
			if p.id.begins_with(prefix):
				return true
		return false

	func _cell_is_free(cx: int, cz: int, w: int, d: int) -> bool:
		if cx < 0 or cz < 0 or cx + w > total or cz + d > total:
			return false
		for z in range(cz, cz + d):
			for x in range(cx, cx + w):
				if occupant[z * total + x] >= 0:
					return false
		return true

	func _add(piece: LevelPieceDef, cx: int, cz: int, rot: int, kind: String, size: Vector2i = Vector2i.ZERO) -> void:
		var sz := size if size != Vector2i.ZERO else (Vector2i(piece.size.y, piece.size.x) if rot % 2 == 1 else piece.size)
		var k := layout.placements.size()
		for z in range(cz, cz + sz.y):
			for x in range(cx, cx + sz.x):
				occupant[z * total + x] = k
		var half := total * 0.5
		layout.placements.append({"id": piece.id, "cell": Vector2i(cx, cz), "rot": rot, "size": sz,
			"center": Vector3((cx + sz.x * 0.5 - half) * LevelPieceDef.BLOCK, 0.0,
				(cz + sz.y * 0.5 - half) * LevelPieceDef.BLOCK), "kind": kind, "lift": 0.0, "props": true})
		if kind != "piece":
			_reserved.append(Rect2i(cx, cz, sz.x, sz.y))

	## The middle of the map stays flat: players appear here and the first enemies come to them.
	func _place_spawn() -> void:
		var mid := total / 2
		var r := int(rules.spawn_clear_blocks)
		for z in range(mid - r, mid + r + 1):
			for x in range(mid - r, mid + r + 1):
				_add(flat, x, z, 0, "spawn")
		var half := total * 0.5
		var lo := (mid - r - half) * LevelPieceDef.BLOCK
		layout.spawn_rect = Rect2(lo, lo, (2 * r + 1) * LevelPieceDef.BLOCK, (2 * r + 1) * LevelPieceDef.BLOCK)

	## The cannon target: any 3x3 site inside the map with `target_margin_blocks` to spare, far enough
	## from the spawn. If the map is too small for the distance, the farthest site wins.
	func _place_target() -> void:
		var ring := int(rules.ring_blocks)
		var margin := int(rules.target_margin_blocks)
		var lo := ring + margin
		var hi := ring + int(rules.map_blocks) - margin - LevelGenerator.TARGET_BLOCKS
		var half := total * 0.5
		var candidates: Array[Vector2i] = []
		var best := Vector2i(-1, -1)
		var best_d := -1.0
		for z in range(lo, hi + 1):
			for x in range(lo, hi + 1):
				if not _cell_is_free(x, z, LevelGenerator.TARGET_BLOCKS, LevelGenerator.TARGET_BLOCKS):
					continue
				var c := Vector2((x + LevelGenerator.TARGET_BLOCKS * 0.5 - half) * LevelPieceDef.BLOCK,
					(z + LevelGenerator.TARGET_BLOCKS * 0.5 - half) * LevelPieceDef.BLOCK)
				var dist := c.length()
				if dist >= float(rules.target_min_distance):
					candidates.append(Vector2i(x, z))
				if dist > best_d:
					best_d = dist
					best = Vector2i(x, z)
		var pick := best
		if not candidates.is_empty():
			pick = candidates[rng.randi() % candidates.size()]
		if pick.x < 0:
			return
		_add(flat, pick.x, pick.y, 0, "target", Vector2i(LevelGenerator.TARGET_BLOCKS, LevelGenerator.TARGET_BLOCKS))
		layout.target_cell = pick
		layout.target_rect = Rect2((pick.x - half) * LevelPieceDef.BLOCK, (pick.y - half) * LevelPieceDef.BLOCK,
			LevelGenerator.TARGET_BLOCKS * LevelPieceDef.BLOCK, LevelGenerator.TARGET_BLOCKS * LevelPieceDef.BLOCK)

	## True when a footprint comes within `margin` cells of the spawn area or the target site.
	func _near_reserved(cx: int, cz: int, w: int, d: int, margin: int) -> bool:
		var r := Rect2i(cx - margin, cz - margin, w + 2 * margin, d + 2 * margin)
		for res in _reserved:
			if r.intersects(res):
				return true
		return false

	## Water pieces or structures: between `lo` and `hi` inside the map, and half as many more in the ring,
	## at random cells and rotations, `spacing` metres apart and away from the spawn and the target.
	func _place_specials(list: Array, kind: String, lo: int, hi: int, spacing: float) -> void:
		if list.is_empty():
			return
		var want_map := rng.randi_range(mini(lo, hi), maxi(lo, hi))
		var want_ring := 1 if kind == "mega" else (want_map + 1) / 2
		var margin := 3 if kind == "mega" else 2
		for zone in 2:
			var want := want_map if zone == 0 else want_ring
			var placed := 0
			var tries := 0
			while placed < want and tries < LevelGenerator.TRIES_PER_SPECIAL * maxi(want, 1):
				tries += 1
				var piece := _pick(list if kind == "water" else _fresh(list))
				if piece.area() >= LevelGenerator.GIANT_AREA and _biggest >= int(rules.biggest_max):
					continue
				var rot := rng.randi() % 4
				var sz := Vector2i(piece.size.y, piece.size.x) if rot % 2 == 1 else piece.size
				var cx := rng.randi() % maxi(total - sz.x + 1, 1)
				var cz := rng.randi() % maxi(total - sz.y + 1, 1)
				if not _cell_is_free(cx, cz, sz.x, sz.y) or _near_reserved(cx, cz, sz.x, sz.y, margin):
					continue
				if _in_map(cx, cz, sz) != (zone == 0):
					continue
				var half := total * 0.5
				var c := Vector2((cx + sz.x * 0.5 - half) * LevelPieceDef.BLOCK, (cz + sz.y * 0.5 - half) * LevelPieceDef.BLOCK)
				if _too_close(c, kind, spacing) or _too_close_others(c, kind):
					continue
				if piece.area() >= LevelGenerator.GIANT_AREA:
					_biggest += 1
				_add(piece, cx, cz, rot, "piece")
				_centers[kind].append(c)
				_seen[_family(piece.id)] = true
				placed += 1

	## The pieces whose family is not in the world yet, so nothing is met twice; all of them once every one is.
	func _fresh(list: Array) -> Array:
		var fresh := list.filter(func(p: LevelPieceDef) -> bool: return not _seen.has(_family(p.id)))
		return list if fresh.is_empty() else fresh

	## What an id says before its size ("tower_alien_2x2_b" -> "tower_alien"): variants of one family look alike.
	## All pipes are one family, and so are all obelisks.
	func _family(id: String) -> String:
		var words := id.split("_")
		if words[0] in LevelGenerator.ONE_FAMILY:
			return words[0]
		for i in words.size():
			var sides := words[i].split("x")
			if i > 0 and sides.size() == 2 and sides[0].is_valid_int() and sides[1].is_valid_int():
				return "_".join(words.slice(0, i))
		return id

	## True when a special piece of another kind is near: ponds and structures keep 20 m apart, megastructures 90.
	func _too_close_others(c: Vector2, kind: String) -> bool:
		for other: String in _centers:
			if other == kind:
				continue
			var gap := float(rules.mega_spacing) if (kind == "mega" or other == "mega") else 20.0
			if _too_close(c, other, gap):
				return true
		return false

	func _in_map(cx: int, cz: int, sz: Vector2i) -> bool:
		var ring := int(rules.ring_blocks)
		var m := int(rules.map_blocks)
		return cx >= ring and cz >= ring and cx + sz.x <= ring + m and cz + sz.y <= ring + m

	func _too_close(c: Vector2, kind: String, spacing: float) -> bool:
		for other: Vector2 in _centers[kind]:
			if other.distance_to(c) < spacing:
				return true
		return false

	## True when a cell next to the footprint holds a piece of this id.
	func _same_neighbour(id: String, cx: int, cz: int, w: int, d: int) -> bool:
		for z in range(cz - 1, cz + d + 1):
			for x in range(cx - 1, cx + w + 1):
				if x < 0 or z < 0 or x >= total or z >= total:
					continue
				if x >= cx and x < cx + w and z >= cz and z < cz + d:
					continue
				var k := occupant[z * total + x]
				if k >= 0 and layout.placements[k].id == id:
					return true
		return false

	## Pieces larger than one block, the largest first. Each size gets an equal share of what is left of
	## the budget, and what it does not use passes to the smaller ones.
	func _place_large() -> void:
		var free := 0
		for k in occupant:
			if k < 0:
				free += 1
		var budget := int(float(rules.fill_ratio) * free)
		var tiers: Array = areas.filter(func(a: int) -> bool: return a > 1)
		for t in tiers.size():
			var share := budget / (tiers.size() - t)
			var covered := 0
			var tries := 0
			while covered < share and tries < LevelGenerator.TRIES_PER_TIER:
				tries += 1
				var piece := _pick(by_area[tiers[t]])
				var rot := rng.randi() % 4
				var sz := Vector2i(piece.size.y, piece.size.x) if rot % 2 == 1 else piece.size
				var cx := rng.randi() % maxi(total - sz.x + 1, 1)
				var cz := rng.randi() % maxi(total - sz.y + 1, 1)
				if not _cell_is_free(cx, cz, sz.x, sz.y) or _same_neighbour(piece.id, cx, cz, sz.x, sz.y):
					continue
				if piece.needs_flat_offset() and _near_reserved(cx, cz, sz.x, sz.y, 2):
					continue
				_add(piece, cx, cz, rot, "piece")
				covered += piece.area()
			budget -= covered

	## Every free cell gets a 1x1 piece, in row order, not the same as a neighbour when there is a choice.
	func _fill_small() -> void:
		var small: Array = by_area.get(1, [flat])
		for z in total:
			for x in total:
				if occupant[z * total + x] >= 0:
					continue
				var piece := _pick(small)
				for attempt in 12:
					if _fits_small(piece, x, z):
						break
					piece = _pick(small)
				if not _fits_small(piece, x, z):
					# Nothing random fits: take the first piece that does, else flat ground.
					piece = flat
					for candidate: LevelPieceDef in small:
						if _fits_small(candidate, x, z):
							piece = candidate
							break
				_add(piece, x, z, rng.randi() % 4, "piece")

	## Scenes replace plain filler blocks, with a random stream of their own, so that nothing else in the world moves
	## for them. Every scene is used once before any comes again.
	## Where the first vistas stand (x, z, metres) and how they are turned to face the arrival: one for each way one
	## can look from it, off the middle of that view.
	const VISTA_WELCOME := [[Vector2(-20, -40), 0], [Vector2(40, -20), 1], [Vector2(20, 40), 2], [Vector2(-40, 20), 3]]
	## Tried in turn when a spot is taken.
	const VISTA_SHIFTS: Array[Vector2] = [Vector2.ZERO, Vector2(10, 0), Vector2(-10, 0), Vector2(0, 10),
		Vector2(0, -10), Vector2(10, 10), Vector2(-10, -10), Vector2(10, -10), Vector2(-10, 10), Vector2(20, 0),
		Vector2(-20, 0), Vector2(0, 20), Vector2(0, -20), Vector2(20, 10), Vector2(-20, -10), Vector2(10, 20),
		Vector2(-10, -20), Vector2(20, -10), Vector2(-20, 10), Vector2(10, -20), Vector2(-10, 20)]
	## How high or deep low filler may be and still make way for a vista round the arrival, metres.
	const VISTA_LOW := 1.8

	func _place_vistas(run_seed: int) -> void:
		var count := int(rules.vista_count)
		if vistas.is_empty() or count <= 0:
			return
		var own := RandomNumberGenerator.new()
		own.seed = run_seed ^ 0x56535441
		var gone := {}
		var deck: Array = []
		var deal := func() -> LevelPieceDef:
			if deck.is_empty():
				deck.assign(vistas)
				_shuffle(deck, own)
			return deck.pop_back()
		var half := total * 0.5
		for spot: Array in VISTA_WELCOME:
			if _vista_centers.size() >= count:
				break
			for shift: Vector2 in VISTA_SHIFTS:
				var at: Vector2 = spot[0] + shift
				if _put_vista(roundi(at.x / LevelPieceDef.BLOCK + half - 1.0),
						roundi(at.y / LevelPieceDef.BLOCK + half - 1.0), spot[1], deal, gone, 0.0, true):
					break
		var cells := range(total * total)
		_shuffle(cells, own)
		for i: int in cells:
			if _vista_centers.size() >= count:
				break
			_put_vista(i % total, i / total, own.randi() % 4, deal, gone, float(rules.vista_spacing))
		var kept: Array[Dictionary] = []
		for k in layout.placements.size():
			if not gone.has(k):
				kept.append(layout.placements[k])
		layout.placements = kept

	## A vista on the two by two cells from (cx, cz), if only plain ground lies there: it takes the first placement
	## that lies there, the others go into `gone`. Round the arrival (`welcome`) low filler makes way too, and what
	## of it sticks out is left flat.
	func _put_vista(cx: int, cz: int, rot: int, deal: Callable, gone: Dictionary, spacing: float,
			welcome: bool = false) -> bool:
		if cx < 0 or cz < 0 or cx + 2 > total or cz + 2 > total or _near_reserved(cx, cz, 2, 2, 0):
			return false
		var half := total * 0.5
		var c := Vector2((cx + 1 - half) * LevelPieceDef.BLOCK, (cz + 1 - half) * LevelPieceDef.BLOCK)
		if _vista_centers.any(func(o: Vector2) -> bool: return o.distance_to(c) < spacing):
			return false
		if _centers.keys().any(func(kind: String) -> bool: return _too_close(c, kind, float(rules.vista_clear))):
			return false
		var rect := Rect2i(cx, cz, 2, 2)
		var under := {}
		for z in range(cz, cz + 2):
			for x in range(cx, cx + 2):
				var k := occupant[z * total + x]
				if k < 0 or gone.has(k) or not (_plain_ground(k) or (welcome and _low_filler(k))):
					return false
				if not welcome and not rect.encloses(Rect2i(layout.placements[k].cell, layout.placements[k].size)):
					return false
				under[k] = true
		var taken: Array = under.keys()
		var spare: Array[Vector2i] = []
		for k: int in taken:
			var was := Rect2i(layout.placements[k].cell, layout.placements[k].size)
			for z in range(was.position.y, was.end.y):
				for x in range(was.position.x, was.end.x):
					if not rect.has_point(Vector2i(x, z)):
						spare.append(Vector2i(x, z))
		var pl: Dictionary = layout.placements[taken[0]]
		pl.id = (deal.call() as LevelPieceDef).id
		pl.rot = rot
		pl.cell = rect.position
		pl.size = rect.size
		pl.center = Vector3(c.x, 0.0, c.y)
		for k: int in taken.slice(1):
			gone[k] = true
		_reserved.append(rect)
		_vista_centers.append(c)
		for cell in spare:
			_add(flat, cell.x, cell.y, 0, "piece")
		return true

	## True for a placement of low terrain or loose rocks, however many blocks, that may make way for a vista.
	func _low_filler(k: int) -> bool:
		var pl: Dictionary = layout.placements[k]
		if pl.kind != "piece" or _vista_centers.has(Vector2(pl.center.x, pl.center.z)):
			return false
		var piece: LevelPieceDef = pieces_by_id[pl.id]
		if piece.has_water() or piece.is_structure() or _is_giant(piece):
			return false
		for h in piece.heights:
			if absf(h) > VISTA_LOW:
				return false
		return true

	func _place_scenes(run_seed: int) -> void:
		if scenes.is_empty() or int(rules.scene_count) <= 0:
			return
		var own := RandomNumberGenerator.new()
		own.seed = run_seed ^ 0x5343454E
		var order := range(layout.placements.size()).filter(func(k: int) -> bool: return layout.placements[k].size == Vector2i.ONE and _plain_ground(k))
		_shuffle(order, own)
		var deck: Array = []
		var placed: Array[Vector2] = _vista_centers.duplicate()
		var spacing := float(rules.scene_spacing)
		var clear := float(rules.scene_clear)
		# Round the arrival first, then everywhere (the second time round the same plot is looked at again).
		var welcome := float(rules.scene_welcome_reach)
		var near := order.filter(func(k: int) -> bool:
			var c: Vector3 = layout.placements[k].center
			return Vector2(c.x, c.z).length() <= welcome)
		var first := mini(int(rules.scene_welcome), int(rules.scene_count))
		var all := near + order
		for at in all.size():
			if placed.size() - _vista_centers.size() >= int(rules.scene_count):
				break
			if at < near.size() and placed.size() - _vista_centers.size() >= first:
				continue
			var pl: Dictionary = layout.placements[all[at]]
			var c := Vector2(pl.center.x, pl.center.z)
			if placed.any(func(o: Vector2) -> bool: return o.distance_to(c) < spacing):
				continue
			if _centers.keys().any(func(kind: String) -> bool: return _too_close(c, kind, clear)):
				continue
			if _near_reserved(pl.cell.x, pl.cell.y, 1, 1, 0):
				continue
			if deck.is_empty():
				deck = scenes.duplicate()
				_shuffle(deck, own)
			pl.id = (deck.pop_back() as LevelPieceDef).id
			pl.rot = own.randi() % 4
			placed.append(c)

	## True for a placement of one block of low ground with nothing on it.
	func _plain_ground(k: int) -> bool:
		var pl: Dictionary = layout.placements[k]
		if pl.kind != "piece" or _vista_centers.has(Vector2(pl.center.x, pl.center.z)):
			return false
		var piece: LevelPieceDef = pieces_by_id[pl.id]
		if not piece.boxes.is_empty() or piece.has_water() or piece.is_structure():
			return false
		for h in piece.heights:
			if absf(h) > 0.5:
				return false
		return true

	static func _shuffle(list: Array, own: RandomNumberGenerator) -> void:
		for i in range(list.size() - 1, 0, -1):
			var j := own.randi() % (i + 1)
			var held: Variant = list[i]
			list[i] = list[j]
			list[j] = held

	func _fits_small(piece: LevelPieceDef, x: int, z: int) -> bool:
		if piece.needs_flat_offset() and _near_reserved(x, z, 1, 1, 2):
			return false
		return not _same_neighbour(piece.id, x, z, 1, 1)

	func _pick(list: Array) -> LevelPieceDef:
		var sum := 0.0
		for p: LevelPieceDef in list:
			sum += p.weight
		var roll := rng.randf() * sum
		for p: LevelPieceDef in list:
			roll -= p.weight
			if roll <= 0.0:
				return p
		return list[list.size() - 1]
