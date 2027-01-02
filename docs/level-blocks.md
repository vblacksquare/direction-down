# Level blocks

A level is a square grid of **blocks**. One block is **10 x 10 metres**. The generator fills the grid with
**pieces** of any footprint (1x1, 2x2, 3x3, 1x2, ...), placed at random from the run seed, identically on the
server and every client. A piece may be rotated by 90 degree steps, so a 1x2 piece also covers 2x1.

Beyond the map border the world goes on (more pieces), but there the fog thickens and slows players down to a stop.

## Piece files

Pieces of a planet live in `mods/core/level/<planet>/` (the first planet: `planet1`):

- `blocks.json` - the list of pieces (below);
- `<id>.glb` - the visual model of a piece (optional: without it the game builds a mesh from the heights).

Pieces are built by `tools/blender/level_blocks.py` (headless Blender), which writes both the `.glb` files and
`blocks.json`.

### blocks.json

```json
{
  "block_size": 10.0,
  "sample_step": 1.0,
  "pieces": [
    {
      "id": "hill_2x2_a",
      "size": [2, 2],
      "weight": 1.0,
      "tags": ["terrain"],
      "glb": "hill_2x2_a.glb",
      "heights": [0.0, 0.0, "..."],
      "boxes": [[0.0, 1.0, 0.0, 2.0, 2.0, 2.0]]
    }
  ]
}
```

- `size` - footprint in blocks, `[w, d]`: `w` along Godot X, `d` along Godot Z.
- `weight` - relative chance of the piece being picked among pieces that fit.
- `tags` - `terrain` for ordinary filler; other tags are for special pieces. `drape` marks loose
  small things that stop nobody (grass, gravel, worn flags): the client lays the model over the ground it stands on,
  vertex by vertex, so a cluster metres across is nowhere under an uneven floor. Give such a piece no boxes: a piece
  without boxes collides with nothing.
- `heights` - the terrain surface, all coordinates in **Godot space** (Y up), metres. A grid of
  `(w*10+1) * (d*10+1)` samples, row-major: sample `(i, j)` is at index `j*(w*10+1) + i`, at
  `x = -w*5 + i`, `z = -d*5 + j`, relative to the piece origin. The value is the surface height above y = 0.
  **Every sample on the border of the footprint is exactly 0.0**, so any two pieces meet without seams.
  No overhangs: the surface is a height field.
  Heights may be **negative** (hollows, valleys, basins go down to about -1.3 m); the game does not assume the
  ground is at or above 0 anywhere.
  **Triangulation:** each 1 m cell is cut along the diagonal from sample `(i, j)` to `(i+1, j+1)` (Godot x/z):
  triangles `(i,j) (i,j+1) (i+1,j+1)` and `(i,j) (i+1,j+1) (i+1,j)`. The collision, the fallback mesh and the
  enemies' height map all use exactly this, so they agree with each other and with the Blender models.
- `boxes` - optional solid props standing on the terrain (rocks, slabs), each
  `[cx, cy, cz, sx, sy, sz]`: centre and size in Godot space relative to the piece origin, axis-aligned.
  They get box collision and go into the height map enemies walk on. A seventh element `false` (since API 1.18) makes
  one overhead, a roof or the top of a cave: it collides and is drawn but is not the ground (see
  [modding.md](modding.md#roofs)).

### The .glb model

- One scene per piece; origin on the ground (y = 0) at the centre of the footprint.
- Blender +Z up, as all models here; the glTF export maps Blender `(x, y, z)` to Godot `(x, z, -y)`. The
  heights in `blocks.json` are already in Godot space.
- Its visible surface must match `heights` (and `boxes`) within a few centimetres: collision is built from
  the JSON, not from the mesh.
- Materials with the known names (`native_stone`, `native_metal`, `native_glow`, `rock`, `rock_brown`, `bone`) are drawn
  with the level's textures (see Structures below); any other material is used as exported.

## Version 2: no visible grid, water, structures, lush grass

The map must show **no pattern**: nothing may reveal the 10 m grid or repeat in a visible rhythm. Version 2
changes the split of work so that the terrain is continuous across blocks:

### The game builds the terrain

- The game builds the terrain mesh itself (in chunks, from the combined height field) and colours it
  (grass tones from noise, rock on steep slopes, mud near water, scorch in craters). A piece `.glb` therefore
  holds **only what stands on the terrain**: rocks, structures, debris. A node named `terrain` in a `.glb`, if
  any, is ignored.
- **Macro relief:** the game adds a seeded, low-frequency height offset (a few metres, continuous over the
  whole world) on top of the piece heights. Props and boxes of a piece are lifted by the offset at their own
  centre. Piece heights stay relative to that offset.
- **Craters and the river** are stamped by the game at free positions (not on the block grid), see below.

### New keys in blocks.json

- `tags` may combine: `terrain` (ordinary filler), `water` (has a pond or lake), `structure` (a tower, ruins),
  `rocks`, `paved` (the ancients' paving is laid round the piece, as round a structure, with nothing else of one:
  for a landing). The generator mixes them by rules (how many water pieces and structures, spacing between them, no two
  identical pieces side by side).
- `water_level` (optional float, below 0): a still water surface over the whole footprint at that height; it
  shows wherever the terrain is lower. The bottom must stay within 1.5 m of the water level everywhere (the hero
  wades, there is no swimming), and the shore must rise above the level well inside the border.
- `boxes` outline structures (a piece without a model collides with them, one with a model with its mesh): walls, tower floors, stair steps (each step its own box, rise
  at most 0.5 m, so towers can be climbed).

### Scatter models

`mods/core/level/<planet>/scatter/` holds small models the game scatters by noise over the terrain on clients
only (MultiMesh), plus `scatter.json`:

```json
{ "flower": ["..."], "bush": ["..."], "pebble": ["..."], "debris": ["..."] }
```

Each scatter model: one mesh, origin at its base, Y up after export, real size in metres, colours in the vertex
colour `COLOR_0` with a single material (the game replaces the material with its own wind-swaying shader; the
sway grows with the vertex height above the origin). Low triangle count. Grass has no
models: the game builds it itself (see Grass below).

### What the game stamps itself

- **Explosion craters:** round pits of different sizes at random positions (not grid-aligned), with a raised
  rim, scorched colour and debris; never on the spawn or the target site.
- **River:** a meandering shallow channel across the map (wading depth), with a water surface; it avoids the
  spawn and the target site, and props in its path are removed.

## Version 3: art direction - gigantism, sci-fi, a depressing mood

The v2 look was judged too cartoonish (saturated toy greens, bright sky, small blocky towers). The planet must
feel **colossal, alien and oppressive**: the players are invaders on a beautiful world they are destroying, and
the world dwarfs them.

### Mood and colour

- Muted, desaturated palette: olive, grey-green and moss greens, wet dark soil, cold grey stone, bleached
  bone. No pure saturated greens, no toy-bright flowers (a few pale, sickly flower colours at most).
- Sky: still blue, but pale, washed-out and hazy, overcast; a low cold sun. Heavy aerial perspective: distant
  things fade into a blue-grey haze, so scale reads through depth.
- Water: dark, murky, reflective, not a bright swimming-pool blue.
- Native technology: dark weathered stone and dull metal, huge and old; warm orange light only in thin, sparse
  seams (spec: the natives use warm neon). It must read as ancient alien engineering, not as toy blocks.
- One painted look for everything: the world is lit in the same flat bands as the characters
  (`painted_light.gdshaderinc`, `toon_light.gdshaderinc`), so the picture holds as one. Large calm shapes in three
  groups of tone (pale sky, dim withered ground, dark ruins and rocks); little surface detail; bright colour only
  for what matters: enemies, the heroes, the orange seams. Muted and cold, so it stays melancholic, not a cartoon.

### Gigantism

Scale is the main tool. Things far bigger than a player (~1.8 m) everywhere the eye goes:

- **Megastructure pieces** (tag `structure`, `mega`): footprints up to 5x5 blocks, heights of 60-200 m: colossal
  native spires, pylons, arches, a ring gate, a half-buried machine. Only the lower part needs boxes
  (up to ~10 m); the model is solid to its top anyway. One per map at most for the biggest ones.
- **Giant natural forms** (tag `terrain` or `rocks`): monolith rocks and cliffs 15-40 m tall, giant bones/ribs of
  colossal fauna arching over the ground, huge fallen cables or pipes snaking across blocks.
- **Vista** (no collision, never reached): `mods/core/level/<planet>/vista/` plus `vista.json`, models the
  game places far beyond the world edge (500-4000 m away) and in the sky: kilometre-tall spires, a mountain
  range silhouette, a ring structure, giant cables hanging across the sky, a crashed colossal hull. Each model:
  origin at its base, real size in metres (they really are that big), low triangle count (silhouettes, they are
  seen through haze), one or two materials.

```json
{ "models": [ { "file": "spire_a.glb", "min_distance": 800, "max_distance": 3000, "count": [2, 4] } ] }
```

The game also adds a huge planet or moon in the sky (a sky element, not a model).

## The Ashen Coast, the second planet

Its pieces (`ac_` prefix) come from `tools/blender/coast_blocks.py`, which uses the builders of `level_blocks.py`, and
its ground and stone textures from `tools/textures/ashen_coast.py`; both write into `mods/core/level/ashen_coast/`. A
piece of it is registered for that planet only, and the planet takes no common pieces (`common_pieces` false).

```bash
/Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python tools/blender/coast_blocks.py
```

The shore is made by the planet's `shape` (`mods/core/planet_ashen_coast.gd`), not by the pieces: flats and channels are
worn into the level ground and one side of the world drops into the sea, never deeper than a hero can wade and never
under a piece, the spawn or the boss's site.

Keep the cost at the first planet's: the rocks among the flats are drawn by the hundred, so they have one material (one
draw call each) and as few triangles as their silhouette allows. `tools/dump_level.gd` (`--planet=ashen_coast`,
`--tide=HEIGHT`) and `tools/blender/preview_level.py` show a level with its air and its sea without opening the game.

## The last city, the third planet

Its pieces (`nc_` prefix) come from `tools/blender/city_blocks.py` into `mods/core/level/native_city/`, and
`mods/core/city_plan.gd` lays them out as streets, blocks of houses, canals, terraces and one great square, picking
pieces by tag (`city_house`, `city_yard`, `city_watch`, ...), so a mod's piece with the same tag and planet is built in
too.

```bash
/Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python tools/blender/city_blocks.py -- --out mods/core/level/native_city
```

Five material names mean something here (`mods/core/city_lights.gd`), in pieces and in the far scenery alike:

- `nc_window`: a pane or a lamp's glass. The red of its vertex colour is its place in the queue to go dark: the city's
  windows go out one after another as the run goes on. At 0.35 and under it is one of the last.
- `nc_glow`: a soft card of the light a window or a lamp throws on the wall, the ground and the air round it, added
  over the picture (no real light). Red as its window's, so both go out together; green is its brightness, 1 in the
  middle and 0 at the rim. It goes into the piece's `_decor` mesh, without collision.
- `nc_goods`: everything somebody left behind (washing, jugs, baskets, carts, market goods), all with one material.
  Red of the vertex colour picks a colour of the shader's palette (index / 16), green shades it, blue is how much it
  sways. It thins away just in front of the camera, so a washing line is never a wall before the eyes.
- `nc_smoke`: cards of smoke over a roof; the smoke ends as the windows go dark.
- `nc_puddle`: a wet patch on the paving holding the sky and, green of its vertex colour, a window's light.

The small things are modelled in `tools/blender/city_life.py`, the tall landmarks in `city_marks.py`; none of the
small things collide. A landmark is one of a kind (`city_belfry`, `city_temple`, `city_granary`, `city_gate`, one per
quarter) and `city_aqueduct` crosses the map along one street. Street pieces carry `city_line` (washing across),
`city_kerb` (things along a side), `city_paving`, `city_way` (the carved lines to the great square) and
`city_landing`.

The planet asks for `merge_pieces`: after the pieces are placed, the client joins their meshes into one per material
and 80 m square (`src/client/level_merge.gd`), which holds the draw calls down. A shader that needs to know which
house a vertex came from reads the piece's origin from `CUSTOM0` (`house_of` in `city_turn.gdshaderinc`). Joined
meshes have no coarser copies for the distance, so keep the small things low-poly.

A piece's `<id>_near_decor` mesh holds its small things (litter, jugs, flat stones, seams, carts): it is joined in
20 m squares of its own, casts no shadow and is not drawn beyond 35 m and the square's own radius, so nothing of it
nearer than 35 m is ever hidden. In `city_life.py` a function marked `@near` puts what it builds there.

The city asks for no grass (`grass_amount` 0): the carpet is drawn blade by blade whether a blade grows or not.

## Walkability

The hero can jump; the generator relies on every piece being crossable on foot:
slopes no steeper than about 35 degrees, vertical steps no higher than 1 m unless a ramp leads up.

## Special structures

- **Cannon target** (`target`): the flat 3x3-block site the ship's incinerating cannon aims at, placed by the generator
  inside the map, away from the spawn. `OrbitalSight` draws the mark on it.

## Game side

### Registering pieces

`ModApi.level_piece({...})` registers one piece (the keys are those of a `blocks.json` entry; pieces that break
the rules, such as a raised border or a wrong number of heights, are reported and left out).
`ModApi.level_blocks("level/planet1")` loads a `blocks.json` and its models from a folder of the mod. The base
mod calls it for `mods/core/level/planet1` (and `ModApi.level_scatter` for `scatter/scatter.json`, `ModApi.level_vista` for `vista/vista.json`, `ModApi.level_textures` for `textures/textures.json`); when that adds
nothing it registers the built-in procedural pieces (`LevelBuiltinPieces`: flat, mound, rocks, hills, ponds, a
tower) so the game always runs; ponds or the tower are added when blocks.json has no water or structure piece. A mod may add pieces, or
replace one by registering the same id. The generator uses only pieces with a weight above 0,
and a built-in flat 1x1 piece for the spawn area and the target site whatever is registered.

### Generation

`LevelGenerator.generate(seed, pieces, rules)` is pure data (no nodes) and is run by the server and every client:
it must give the same result from the same seed and the same pieces, so it uses one seeded
`RandomNumberGenerator`, `LevelNoise` (integer hashing and `+ - * /` only, no `sin`/`exp`) and sorts the pieces
by id first.

1. The whole generated square is `map_blocks + 2 * ring_blocks` blocks on a side (41 + 2 * 10 = 61, so the map is
   410 m across and the world 610 m, about a Risk of Rain 2 stage; the rules below were scaled for that), centred on the origin; the middle block lies on the origin.
2. The spawn area (the middle 3x3 blocks, `spawn_clear_blocks`) and the target site are reserved.
3. The target: a 3x3 site anywhere in the map with a block to spare to the border and its centre at least
   `target_min_distance` (130 m) from the origin; one is picked at random among the fitting sites.
4. Megastructures (tag `mega`; `mega_min`..`mega_max` fully inside the map, one more in the ring, `mega_spacing` 110 m
   apart and from structures, 3 cells off the spawn and target; 1-2 in the map; of those with 16 blocks or more at
   most `biggest_max` (2) in the whole world). Then water pieces (`water_min`..`water_max` in the map, half as many more in the ring, `water_spacing` apart) and
   structures (`structure_min`..`structure_max`, `structure_spacing` apart); neither within two cells of the
   spawn or the target, a water piece 20 m off a structure. They are picked by the tags `water` and `structure`
   (or by `water_level`), not by `terrain`. A piece is a megastructure if it has the tag `mega` or its id starts
   with `mega_` (`LevelPieceDef.is_mega`), so a model tagged only `structure` still follows the mega rules.
4b. Giants: pieces whose id starts with one of `giant_prefixes` (`monolith_`, `cliff_`, `bones_`, `pipe_`, `tower_alien_3x3_b`) are not
   filler. `giant_min`..`giant_max` (2..3) are placed in the map, about half as many more in the ring, at least
   `giant_spacing` (90 m) apart, off the spawn and the target; the rest of the map gets the low pieces. This keeps
   the tall props (27-57 m) to a handful of dramatic landmarks. Craters keep off every piece of 4 blocks or more,
   so such a piece keeps its props. The built-in water, structure and mega pieces are registered only when
   blocks.json has none of that kind.
4c. Few and never twice: structures, megastructures and giants are landmarks, about ten in the whole world. Variants
   of one family (the id before its size: `tower_alien_2x2_a`, `tower_alien_3x3_b`) look alike, so a family is used
   once (all pipes are one family, all obelisks another: `ONE_FAMILY`); only when every family of a list is in the world do they start over.
5. Pieces tagged `terrain` or `rocks` larger than one block, the largest first, until `fill_ratio` of the free
   cells is covered. Each size gets an equal share of the budget and passes on what it does not use.
6. Every cell left gets a 1x1 piece. No piece is put next to one with the same id (8 re-picks, then the first
   1x1 piece that fits). Every placement is turned by a random multiple of 90 degrees. Weighted by `weight`.
7. Vistas (tag `vista`, two blocks by two): one big subject each, seen from far off (a dead grove, a broken gate
   with its arch, a ridge of rock, great ribs). After all the above they take plain ground, so the rest of the world
   is the same without them: four round the arrival first, one for each way one can look from it, then up to
   `vista_count` (12) in all, `vista_spacing` (75 m) apart and `vista_clear` (18 m) from the middle of ponds,
   structures, megastructures and giants. Their long side faces the arrival when their subject lies along x.
8. Scenes (tag `scene`, one block): compositions that fill the middle distance (standing stones, a fallen column, an
   outcrop, a dead tree; `tools/blender/scene_blocks.py` builds the base game's into `level/<planet>/scenes`). They
   never take part in the steps above. Afterwards they replace low, empty 1x1 pieces, with a random stream of their
   own, so the rest of the world is the same with or without them: at most `scene_count` (140) in the whole world,
   `scene_spacing` (28 m) apart, `scene_clear` (20 m) from the middle of ponds, structures, megastructures and giants,
   and `scene_welcome` (5) of them first within `scene_welcome_reach` (55 m) of the arrival. Every variant is used
   once before any comes again; `weight` only says whether it is used at all (0: never). A mod adds scenes of its
   own by registering 1x1 pieces with the tag, or changes the numbers in `level.rules`. As with other small pieces,
   a river or a crater that reaches a scene takes its props.

The rules (`LevelGenerator.DEFAULT_RULES`) can be changed by a `both` mod in the `level.rules` hook before the
level is built. A rotation by `k` quarter turns is a turn about Y by `k * 90` degrees, the way the model node is
rotated: the heights grid and the props are turned the same way, so the borders stay 0 and the model matches.

#### One continuous terrain (`LevelTerrain`)

The pieces are only the starting point: their heights are written into one 1 m grid, then

* **Macro relief**: `macro_amplitude` (4.0) times two octaves of value noise, wavelength `macro_wavelength` (150 m,
  not a multiple of the 10 m block): swells of several metres with slopes mostly under 0.25.
  It is added to everything, so block borders vanish. Pieces with water, props or the tag `structure` get one
  constant offset (the macro value at their centre) over the footprint, blended into the relief over 3 m for water
  (the bed is clamped to a wade under the surface), 3 m + 1.5 m per extra block for structures (up to 12 m), 9 m
  for rocks and hills with a boulder: water planes stay level, stair steps stay 0.5 m, props are lifted by
  that offset (`placement.lift`), also in the model.
* **Relief** (see below): raised land added on top, on a run that draws it.
* **Spawn and target** blend to y = 0 with a smooth falloff over `flatten_distance` (24 m). On a run with relief the
  spawn still lies at y = 0 and the target site is level at whatever height it has (its pad).
* **Rivers** (`river`, `river_count` 2): meandering lines edge to edge, each the best of 1200 random lines (the
  second runs the same way and at least `river_spacing` 45 m from the first; it is dropped when
  nothing fits, so a map may have one) over the lowest ground, away from the spawn and target by 20 m, never
  through a structure, preferably not near a pond. The meander grows with the map. Half width 2.8-4.9 m
  (`river_half_width`), bed at most `river_depth` (1 m) under the surface, banks rising over `river_bank` (5 m),
  the ground in the corridor follows the macro relief only. `Layout.rivers` (every river: points, half, y; `river_points/river_half/river_y` is the first); props in
  the river are removed.
* **Craters**: `crater_min`..`crater_max` (26..40) in the map (about 60% as many in the ring), radius
  `crater_radius_min`..`max` (3-12 m, small ones more likely), depth 0.28 R (0.9-3.2 m), a raised rim 0.4 of the
  depth; never on the spawn, the target, the river, a pond or a structure; props inside are removed.
  `Layout.craters` holds `Vector4(x, z, radius, depth)`.
* **Water** is data: `Layout.water` is the surface height per sample (`WATER_NONE` where there is none); water
  is shown where the terrain is below it. Ponds fill the core of their footprint (3 m in from the border) at
  `lift + water_level`. `Layout.is_water`, `water_depth`. Wading depth never exceeds 1.5 m.

#### Relief (`LevelRelief`)

Each run of the first planet draws from its seed what kind of ground it gets. `relief_flat_chance` (0.2) of the runs
are flat: the levels are the same as with `relief` off, bit for bit. The others get twice the swell
(`relief_scale` 2.0 times `macro_amplitude`, over a `relief_stretch` 1.3 times longer wavelength) and raised land of
one shape: `highland_share` (0.3) of the map is higher than the rest by `highland_height` (12 m, give or take
`highland_height_spread`). `Layout.relief_kind` says which (`""`: the planet has no relief rules, `"flat"`, or a shape
id), `Layout.relief` holds the shape (`at(x, z)`), `Layout.lowest`/`highest` the range of the ground.

The shapes are data (`highland_shapes`, by id: `weight`, `form`, and for this shape only `share`, `height` as a
multiplier, `count`):

| id | form | what it looks like |
|---|---|---|
| `edge` | `side` | one edge of the map is high |
| `two_edges` | `sides` | two opposite edges are high, a valley between them |
| `plateau` | `centre` | the middle is a plateau |
| `hollow` | `rim` | the middle is a hollow, the land round it high (`share` 0.55) |
| `terrace` | `diagonal` | a diagonal terrace (`share` 0.4) |
| `mesas` | `spots` | one or two separate mesas (`share` 0.2) |

A shape of a mod's own has a `field` instead of a `form`: `func(p: Vector2, map_half: float, seed: int) -> float`,
how far into the high land the point (x, z in metres) lies, in any units of length and with any origin. It must be
pure and deterministic (`LevelNoise`, `+ - * /`, `sqrt`; it is run by the server and every client, on any thread). The
generator takes the threshold so that `highland_share` of the map comes out high.

```gdscript
Hooks.connect("level.rules", func(ctx: Dictionary) -> void:
	ctx.rules.highland_shapes = {"ridge": {"weight": 1.0, "field": func(p: Vector2, _half: float, _seed: int) -> float:
		return -absf(p.x)}})
```

* The border wanders with noise (`highland_wander`, 45 m), and the hillside runs over `highland_run_min` (20 m: steep,
  rock showing) to `highland_run_max` (55 m: gentle) metres, changing along the border. A ramp `highland_ramp_run`
  (62 m) long and `highland_ramp_width` (70 m) wide stands at least every `highland_ramp_spacing` (100 m), so there is
  never a wall all round: ground enemies (`EnemyWorld.STEP_UP`) and heroes walk up from several sides.
* The height is shifted so that the spawn lies at y = 0 (a plateau round the spawn means the low land is below 0).
* **Pads**: structures, ponds, giants (`giant_prefixes`) and the target site stand on level ground; round them the
  relief climbs or falls by no more than `relief_pad_slope` (0.4 per metre). Smaller pieces with props keep level
  only round their props, and lose the props if the ground changes by more than 2.5 m across them.
* **Rivers** keep to level ground: a line that climbs a slope is not taken (lines that run slanted are tried too), so a
  run with relief may have one river or none. **Craters** are only made where the ground is level enough.
* The border wall, the far ground (`FarGround` runs back to level over 150-520 m), the mist and `height_at` outside
  the square follow `lowest` and `highest`.

Everything is a rule of `LevelGenerator.DEFAULT_RULES`, so a planet, a game mode, the hook `level.rules` or a mod can
change it. A planet of its own (a `PlanetDef`) has no relief unless its `rules` contain `"relief": true`; the Ashen
Coast has none, its sea depends on the heights. `--relief=KIND` on the server (and `tools/dump_level.gd`) forces a kind
for looking at it: `flat`, a shape id, or `raised` (any shape). The run modifier `rough_land` («Сложный рельеф») makes
swells and raised land 2.5 times as high and has them 60% more often (`ModifierDef.land`, `LevelGenerator.roughen`):
swells of a shorter wavelength, no flat runs, up to three mesas; ramps get longer with the height.

The result (`LevelGenerator.Layout`) holds the placements, the terrain and water grids, the props in level
coordinates, craters, river, and `target_rect` / `spawn_rect` (x, z in metres), also exposed on `Level`.

### Collision and the height map

The terrain is cut into 20 m chunks, each one trimesh (`ConcavePolygonShape3D`, not a `HeightMapShape3D`: Jolt
wants square height maps and the diagonal of its triangles is not ours), built from the final height field.
Props are `StaticBody3D`s on layer 1: the mesh of the piece's model as it is seen, to its very top (`PieceSolid`;
`*_decor` and `*_leaves` nodes are not solid), or its `boxes` when it has no model. A file `<model>.solid.res` next
to the model (an `ArrayMesh` in the piece's own space) is solid instead of the model, which is then only drawn: the
trees of the game were remade over the solid they had before. `tools/old_solids.sh` writes those files, and
`tools/blender/solids/<model>.npz` with the same faces, from the commit before the trees were remade. A Blender builder
that finds the `.npz` of a piece fits the drawn wood to it at every height (`tree_kit.conform`): wood that stands far
outside it is cut away, and what of it the new model leaves bare is drawn in bark, so that nothing is walked on, climbed,
shot or hidden behind that cannot be seen (`tools/tests/tree_solid.gd`). Rebuilding a model does not rewrite these
files; delete both to make the model itself solid again.

The builders leave every stone with sharp edges. `tools/soften.sh <folders or files>`, run over what they wrote, takes
them off (`tools/blender/soft_edges.py`):

* a stone that bulges everywhere is made anew as if a ball had rolled over it, of up to 55 cm on what was cut and up to
  90 on natural rock, never more than about a third of its thinnest side; stones built in one piece are first split at
  their joints, and toward the next stone, also one that is a part of its own and only lies against it, each is rounded only a little, so
  that no gap opens;
* every other shape has a bevel along each hard edge, as wide as its faces leave room;
* boulders, loose lumps, the roots and the loose stone of the Hollow are rounded whole, and the foot of a boulder goes up to
  40 cm down into the ground, or it would touch it in one place and seem to float;
* rock the salt has eaten, a dense grid of small faces, is drawn smooth, and stays within about half a metre of what it was;
* snow is laid anew on the rounded stones that had it, and icicles move to the stone they hang from, or go where there is
  none near.

What the hero stands on stays drawn close under their feet: a part whose top would sink more than 25 cm over more than a
fifth of it is rounded less, and the top of a boulder stays within 16 cm of the old one. Firewood, pots and crates thinner than 30 cm only get the soft light.

The light turns softly over all of it (`SOFT_LIGHT` in `painted_light.gdshaderinc` also widens the steps between lit and
shaded on stone). The script first writes `<model>.sharp.res`, the model as it was: that stays solid, so the bevels are only drawn and a level
of a given seed plays as before. A model that a mod puts in the place of the game's (`overrides/`) is solid as the mod
drew it, or as the `.sharp.res` beside it in the mod says. After rebuilding a model run it again over that file. Creatures are left alone,
the Storm Mother too: the UVs of their models are the numbers of their vertices.

`Level.heights` (0.5 m cells) holds, per cell, the terrain at the cell
centre read on the same triangles, and the top of any prop over it: of the mesh within the boxes and of what goes on up
from there without a break (a spire, a tower, the tip of a rock), so climbers follow a player to its top. What only hangs
over the boxes (an arch, a lintel, the slab of a tier over open air) is not in it, and enemies pass under. Flyers go by
the boxes alone (`Level.hover_at`). Outside the generated square `height_at` reads as a wall. An invisible wall closes the generated square. Water is visual only (the hero wades);
`Level.is_water` keeps chests and enemy spawns out of it.

### Visuals (clients)

Where anything meets the ground the line is hidden, all of it drawn only. Stone, bark, rock and containers include
`ground_blend.gdshaderinc` (`stand_on_ground`): up to about 30 cm the ground lies against their foot with its own colour,
its own drawing and its own light at that spot, and its dust fades out above. `GroundBlend` gives every such material the
height, the weights and the texture sets of the terrain; `GroundBlend.look` is for a planet that draws its ground otherwise
(`PlanetLook` passes its `detail` and `colourful` on). A material of a mod takes part by including the file and being
given to `GroundBlend.register`. The cave stone of the Hollow does the same by itself (`hollow_cave.gdshader`, `stands`).

Along the line lies a skirt, a low ragged bank of earth, moss or drifted snow with grass, reeds or straw growing out of it
(`mods/core/tree_ground.gd`, one instance per 1.5 m of line, thinned by the setting `grass_density`, at most `MOST` on a
level). It finds the line in the model of every piece at the height of the real ground, and along the great roots: of its
wood (`tree_bark`, `tree_dead`, `tree_end`, `bark`, `deadwood`, or the bark shader) and of whatever else stands there
(every material but those of `LOOSE`, and not in `*_decor` nodes), lower and sparser at stone, and hardly any on paving.
Where the foot of wood hangs over its ground or the bed of the water, roots of its own bark reach down to it. A planet's
look is `TreeGround.styles[id]`; `"stones": false` there leaves stone and walls without skirts.

`TerrainView` makes one indexed mesh per 20 m chunk (shared vertices, smooth normals) from the same height field.
Per sample it computes a colour from noise at unrelated scales (three grass tones, meadow, dry patches), rock on
steep slopes, mud and sand 2.5 m round water, scorch in craters (nothing follows the block grid), and the
**texture weights** for the terrain shader (below). `LevelScatter` streams 20 m chunks of MultiMesh round the
local player (see Grass below). Props of a piece's `.glb` are lifted by `lift`; meshes that fall in the river or
a crater are freed.

#### Terrain textures (`terrain.gdshader`, `LevelTextures`)

The core mod's `textures/textures.json` (`ModApi.level_textures`, `Content.level_textures`) lists eleven tileable
sets, each `albedo` (sRGB), `normal` (tangent space, OpenGL: green up the image, which is Godot's convention; a
`convention.normal` that says "DirectX" flips it), `orm` (linear: R occlusion, G roughness) and `tile_m` (metres
per tile): `grass`, `moss`, `straw` (alias `dry`), `mud`, `sand`, `rock`, `ash` (alias `scorch`), `relic` (paving of the ancients)
and, for what stands on the ground, `hull`, `alloy` and `bone`; a missing set
falls back to a similar one (moss, straw, mud to grass; sand to mud; ash to rock). The sets are read at level
build, scaled to 1024 px, given mipmaps and packed into three `Texture2DArray`s (albedo RGBA8, normal RG8, ORM
RG8, about 123 MB of video memory), so the shader has three samplers however many sets there are. Needs no import
setting beyond the default lossless one (the pictures are read back as pixels). The alpha of an albedo is the height
of the surface (the higher set wins where two blend, so grass grows out of the joints of the paving); in `hull` and
`alloy` it is the glow of the engraving. The sets are built by `tools/blender/level_textures.py`.

The shader maps everything from world coordinates (the chunks leave no seams) and blends by

* a **splat map**, two RGBA8 textures one pixel per metre (`TerrainView.splat_a/splat_b`: grass, moss, straw,
  mud / sand, ash, relic) built from the same noise layers as the vertex colours: patches of moss and straw, mud in
  hollows and at the water, sand on the beaches, ash in craters, paving round
  the structures and along the causeways between them; edges between sets are broken up by noise;
* the **slope**: rock where the surface is steeper than about 35 degrees, projected from three sides with the
  strata horizontal on walls; the rest of the sets are scaled by what the rock leaves;
* **anti-tiling**: within 55 m each set is sampled twice, at two scales and 34 degrees apart, mixed by slow noise;
  beyond that one sample (and the normal maps fade out between 40 and 120 m), which also saves the fill rate;
* **calm surfaces**: a set gives its mean colour and only a share (28%, slabs 50%) of what is drawn on it, and 40% of
  its relief. Grass, moss and straw take the colour of the meadow instead (`meadow_color` in `meadow.gdshaderinc`:
  broad withered patches with painted edges), the same the blades on them have; between the islands of grass lie a
  few bare spots of soil. Rock has a sample 5.3 times larger as light and shade, against visible repeats;
* only damp stretches of bare ground and the wet strip by the water have a faint sheen, nothing else shines;
* the vertex colour is a near-neutral tone variation (x1.5) giving the large-scale patchiness.

Per fragment: at most the sets that have weight (usually 2-3) at 6 fetches each close up, 3 far away; rock
adds 10. Without textures (no mod brings them, or the shader fails to compile in a real renderer) the same meshes
carry the old vertex colours in a plain material.

#### Water (`water.gdshader`)

One material for every pond, the river and the sea of a planet with a tide. The mesh does not decide where the water
ends: `TerrainView` carries the server's water three samples further under the banks (`BANK_REACH`; over a dip the
server has dry it goes under the ground, so nothing shows wet that is not) and writes a **shore map**, one texel per
metre: the height of the ground, its slope and the height of the water. The shader takes the depth under every pixel
from it, so what is wet or deep for the game is exactly what it was.

* **The edge**: thin and clear, the ground seen through it and darkening in three calm tones (to about 0.2 m, 0.45 m
  and beyond), their borders broken by noise. The waterline wobbles by a few centimetres and laps up the bank and back:
  the sea the most (the mesh is drawn 8 cm over the water for that), a river a little, a pond hardly.
* **Foam**: soft lines that run towards the bank and fade out, of no even width (strong on the sea, faint on a river and
  a pond), froth at the lapping edge, and a ring round whatever stands in the water, found from the depth buffer (little
  water between it and the eye where the bed is well below).
* **Current**: per vertex, the flow (`TerrainView.flow`, along the river towards its low end, turning smoothly round
  the bends, a quarter of the speed at the water's edge) and where the sample lies along and across the course
  (the mesh's UV). Two normal maps (`normal_large` 24 m, `normal_small` 5 m; sine waves without
  them) are carried by the flow in two half-cycle phases, shifted from place to place so the river never pulses as one,
  and pale streaks are drawn in the course's own coordinates, so they follow the bends and never slide over the bank.
* **The sea** (vertex alpha 0, the sheet of `TideView`) has slow swells coming in from its open side. The ground the
  tide leaves stays dark and wet, drying at 3 cm of height a second.
* **The surface**: the sky at a low angle, sparse glints of the sun, calmer and rougher with distance against moire,
  rain rings, a rougher face in the wind.
* **The wet strip**: the terrain reads the same shore map (`shore_wet.gdshaderinc`) and is dark and faintly glossy just
  over the water.

The bed is read from the screen texture and bent by the waves (never to something standing in front of the water): one
screen and two depth reads a pixel, as before, and it is the same on every graphics preset. No SSR (too costly for the
target hardware); the sky radiance gives the reflection.

Seen from below the surface is a rippling mirror of the murk, with the world above showing through the steeper one
looks up. `UnderwaterView` (child of the player's camera) draws the rest once the lens touches the water: two passes over
the screen take the red out and add the murk by the metres each view ray runs through water (`underwater_dim`,
`underwater_haze`), so the waterline crosses the picture as the eye goes under; the bed gets a moving net of light; and
`underwater_lens` makes the finished picture sway under the HUD (held still when camera shake is off in the settings).
The colour and the clarity are `water_color` and `water_clarity` of `LevelAtmosphere`; the surface takes its tones from
`water_color` too, and `water_waves`, `water_foam` and `water_flow` say how much it moves, how much foam it throws and how
fast a river is seen to run: a planet, a weather or a mod's `level.atmosphere` can change them.

A player who falls into water, not one who wades in, throws up a splash (`WaterEntry`, the effect and the sound
`water_splash`), and `WaterMuffle` dulls the whole mix a little under the surface (docs/sounds.md, Mix).

#### Structures (`relic.gdshader`, `RelicMaterials`)

`RelicMaterials.dress` swaps the flat materials of the piece models, by name, for the textured ones: stone (`hull`),
machine metal (`alloy`), `rock` and `bone`, projected from three sides in world space (the models have no UVs), with
a much larger second sample that hides the repeat, the colour of the meadow on what faces up (it ties the stones to
the ground), and calm surfaces: 30% of the drawing on rocks, 14% on what the ancients built, which is drawn by its
form alone. The glow of the engraving is off (`LOOKS`); light sits only in the slots of the models. `native_glow` gets `relic_seam.gdshader`: uneven, slowly breathing seams.
A mod gives a material of its own models a look with `RelicMaterials.add(name, look)`, `look` as in `RelicMaterials.LOOKS`.

The models (`level_blocks.py`) follow one language of form: few, heavy, simple masses with a silhouette that reads from
afar, never piles of small blocks. Three tones in the vertex colours draw them: a dark body (`TONE_DARK`), calm
surfaces (`TONE_MID`) and pale bevelled edges (`TONE_EDGE`).

- `box_part`: a low box is a bevelled slab; a taller one has a wide foot, a narrower dark shaft and a thick pale cap,
  or, `worn`, no cap and a slanted break.
- `ribbed_box`: plinth, cornice, corner posts, dark recessed walls with one slot of light on two sides.
- `crown`: four broken horns closing over the lookout of a tower round a glowing splinter.
- `shards`: great slabs round a dark core, swelling a little and leaning in, bound by collars, broken at their own height.
- `segmented`: an arch or a ring is one thick beam with collars; a ring has lost one piece.

The containers (`build_map_objects.py`, `chest` in `build_models.py`) speak the same language: a dark body in the
colour of the map object, pale metal feet, clamps and shoulders (`plate`), light in one seam or slot.
Looks have their own random streams (`look_rng`, `spend`), so changing them never moves a collision box.

`tools/dump_level.gd` and `tools/blender/preview_level.py` render a generated level through headless Blender with
imitations of the game's shaders: a close look, not the game's own renderer.

#### Grass (`LevelScatter`)

Islands of tall grass with open glades between them (`meadow_islands` in `meadow.gdshaderinc`, times the grass density
texture). Each 20 m chunk is filled with 1.25 m patches in three layers: 16, 44 and 90 blades per square metre, ending
at 82, 40 and 16 m. `grass.gdshader` decides per blade whether it grows, how tall it is and its colour; blades shrink
away with the distance, so nothing pops. A blade has the colour of the ground it stands on (a little darker at the
root, lighter at the tip) and is lit with the normal of that ground, so grass grows out of it. Blades stand in tufts
(nine to a patch, on the same spots in every layer) that share a tone and a height and lean out of their middle.
Thin blades crawl without antialiasing: the `antialiasing` setting is MSAA 4x on the high preset.
Flowers, bushes, pebbles and debris are models (`scatter.json`, `plant.gdshader`). Chunks are computed on worker
threads; scatter never touches the layout. The graphics settings scale the blades per square metre
(`grass_density`, fewer blades drawn wider), the share of the other things (`scatter_density`) and every range
(`detail_distance`); `LevelScatter.configure` rebuilds the chunks when they change.

### Look of planet 1 (Version 3)

* **Light and haze** (`Level._environment`; the numbers are `LevelAtmosphere.DEFAULTS`, and a mod's planet has its own): a custom sky shader (`sky.gdshader`: pale overcast, a low cold sun
  behind cloud, and a colossal half-lit world hanging over the horizon; static, no `TIME`, so it renders once and
  gives the ambient light), AgX tonemap, colour grading (saturation 0.9, contrast 1.04, a cool tint ramp), depth
  fog growing to 85% at 2.5 km (under 10% at 50 m, 20% at 200 m, 60% at 1 km: the playable map stays clear and the
  vista is a silhouette) plus a light low-lying mist that fades out evenly upward, a low sun (pitch -26 degrees)
  with long shadows, glow for the orange seams.
  SSAO, volumetric haze, bloom, the sun's shadows and the far scenery (planet and vista) follow the graphics
  settings; `Level.apply_graphics` applies them when the level is built and again whenever they change.
* **Terrain**: muted olive, moss, wet dark soil, cold rock; smooth per-vertex normals (soft light, no flat toy
  facets). Water is a dark murky mirror. Both faces of a grass blade are lit as the ground
  under it (up-facing normal).
* **Vista** (`LevelVista`): the models of `vista/vista.json` (`ModApi.level_vista`, `Content.level_vista`), placed
  by the run seed at their `min_distance`..`max_distance` round the world, no collision, no shadows. Without
  models a procedural mountain range, spires and a ring stand in. The player camera sees 6 km (`Level.CAMERA_FAR`).
  A model that is kilometres wide is pushed outward until its bounding boxes are 250 m (`CLEARANCE`) off the
  world, so a mountain range never swallows the playable map.
* **Props follow their boxes**: a piece's props are one model, so when the river or a crater covers any of its
  boxes the whole piece loses its boxes and its placement gets `props = false`; the client then leaves the
  `*_props` and `*_leaves` nodes out (the `*_decor` node stays).
* **Rocks stand on the ground** (`LevelTerrain._settle`, server and clients alike): where the relief, a river bank or a
  crater took the ground from under the rocks of a piece, they sink with their boxes (at most `SETTLE_MAX`, 0.7 m);
  beyond that the piece loses its props. Structures and ponds are left alone. `level_test.gd` checks that no rock hangs.
* **The ground climbs what stands on it** (`ground_blend.gdshaderinc`, `GroundBlend`): the height and the texture weights
  of the terrain are textures, so relics, rocks and containers take the colour of the ground at their foot, with a
  ragged edge, and are grimy just above it. A new material for something that stands on the ground includes the file
  and calls `GroundBlend.register`. On the other side `TerrainView._feet` heaps earth and grass against the walls.
* **Land beyond the edge** (`FarGround`): rings of low hills from the edge of the terrain to the horizon, without
  collision, so the vista stands on something.
* **Undersides**: `loft` in `level_blocks.py` closes the bottom of every solid that hangs over the ground.
* **Ground enemies** wade through rivers and ponds as the hero does (never deeper than `MAX_WADE`); they only do not
  spawn in the water.

### Beyond the border

Outside the playable map the client closes the haze in (fog end 2.5 km down to 55 m, darker) with the distance past
the border. There is no warning, time limit or death for leaving. Enemy spawns, chests and `Level.clamp_inside`
stay inside the map; enemies and projectiles may enter the ring.

The fog also slows players down (`PlayerMotor.fog_share`, run by the server and the predicting client alike): the
speed falls evenly with the distance past the border, about 11% of it per block, to 0 at `Level.fog_depth()`, one
block short of the edge of the world (90 m with the 10-block ring), so nobody reaches the edge. Dashes, slides and
jumps are slowed too. Heading straight back a player keeps at least 40% (`FOG_RETURN`), so nobody gets stuck.

The border itself has no edge to see: the fog past it (`Level._border_fog`, `border_fog.gdshader`) begins 20 m inside
the map as next to nothing and thickens until 70 m past the border, pushed in and out by slow billows and thinning
upward over 80 m. It is one quad over the screen whose pixels walk through the fog up to the scene behind them, drawn
over the water but under everything else see-through, and it darkens together with the haze. From 10 m past the border
`BorderWords` shows a few words ("this place does not remember you") until the player heads back; a planet or the
client hook `border.words` changes them. Everything is placed from `map_half`, so it follows the map
size; the ground mist volume spans the whole generated square. `tools/tests/level_visuals.gd` builds the client side
headless and checks the border fog exists (scripts started with `--script` directly cannot name the game's
classes and never quit: tests go through `tools/tests/run.gd`).
