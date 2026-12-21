# Level blocks

A level is a square grid of **blocks**. One block is **10 x 10 metres**. The generator fills the grid with
**pieces** of any footprint (1x1, 2x2, 3x3, 1x2, ...), placed at random from the run seed, identically on the
server and every client. A piece may be rotated by 90 degree steps, so a 1x2 piece also covers 2x1.

Beyond the map border the world goes on (more pieces), but there the connection to the ship fades: the fog
thickens, the HUD warns, and a player who stays out too long is recorded as a deserter and dies.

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
- `tags` - `terrain` for ordinary filler; other tags are for special pieces.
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
  They get box collision and go into the height map enemies walk on.

### The .glb model

- One scene per piece; origin on the ground (y = 0) at the centre of the footprint.
- Blender +Z up, as all models here; the glTF export maps Blender `(x, y, z)` to Godot `(x, z, -y)`. The
  heights in `blocks.json` are already in Godot space.
- Its visible surface must match `heights` (and `boxes`) within a few centimetres: collision is built from
  the JSON, not from the mesh.
- Materials are used as exported (planet colours), not replaced by the game.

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
  `rocks`. The generator mixes them by rules (how many water pieces and structures, spacing between them, no two
  identical pieces side by side).
- `water_level` (optional float, below 0): a still water surface over the whole footprint at that height; it
  shows wherever the terrain is lower. The bottom must stay within 1.5 m of the water level everywhere (the hero
  wades, there is no swimming), and the shore must rise above the level well inside the border.
- `boxes` are also the collision of structures: walls, tower floors, stair steps (each step its own box, rise
  at most 0.5 m, so towers can be climbed).

### Scatter models

`mods/core/level/<planet>/scatter/` holds small models the game scatters by noise over the terrain on clients
only (MultiMesh), plus `scatter.json`:

```json
{ "grass": ["grass_a.glb", "..."], "flower": ["..."], "bush": ["..."], "pebble": ["..."], "debris": ["..."] }
```

Each scatter model: one mesh, origin at its base, Y up after export, real size in metres, colours in the vertex
colour `COLOR_0` with a single material (the game replaces the material with its own wind-swaying shader; the
sway grows with the vertex height above the origin). Low triangle count: grass is drawn by the tens of
thousands.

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
- Less cel-shaded look on the world: soft lighting with ambient occlusion; facets may stay (low-poly), but
  colour variation, wear and dirt break up flat surfaces.

### Gigantism

Scale is the main tool. Things far bigger than a player (~1.8 m) everywhere the eye goes:

- **Megastructure pieces** (tag `structure`, `mega`): footprints up to 5x5 blocks, heights of 60-200 m: colossal
  native spires, pylons, arches, a ring gate, a half-buried machine. Only the lower part needs collision (boxes
  up to ~10 m high are walkable/climbable; above that the boxes are solid obstacles or have no collision if out
  of reach). One per map at most for the biggest ones.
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

## Walkability

The hero can jump; the generator relies on every piece being crossable on foot:
slopes no steeper than about 35 degrees, vertical steps no higher than 1 m unless a ramp leads up.

## Special structures

- **Cannon target** (`target`): the 3x3-block site where the players deploy the target marker for the
  ship's incinerating cannon. For now a flat 3x3 square with a placeholder marker, placed by the generator
  inside the map, away from the spawn.

## Game side

### Registering pieces

`ModApi.level_piece({...})` registers one piece (the keys are those of a `blocks.json` entry; pieces that break
the rules, such as a raised border or a wrong number of heights, are reported and left out).
`ModApi.level_blocks("level/planet1")` loads a `blocks.json` and its models from a folder of the mod. The base
mod calls it for `mods/core/level/planet1` (and `ModApi.level_scatter` for `scatter/scatter.json`); when that adds
nothing it registers the built-in procedural pieces (`LevelBuiltinPieces`: flat, mound, rocks, hills, ponds, a
tower) so the game always runs; ponds or the tower are added when blocks.json has no water or structure piece. A mod may add pieces, or
replace one by registering the same id. The generator uses only pieces with a weight above 0,
and a built-in flat 1x1 piece for the spawn area and the target site whatever is registered.

### Generation

`LevelGenerator.generate(seed, pieces, rules)` is pure data (no nodes) and is run by the server and every client:
it must give the same result from the same seed and the same pieces, so it uses one seeded
`RandomNumberGenerator`, `LevelNoise` (integer hashing and `+ - * /` only, no `sin`/`exp`) and sorts the pieces
by id first.

1. The whole generated square is `map_blocks + 2 * ring_blocks` blocks on a side (21 + 2 * 6 = 33, so the map is
   210 m across and the world 330 m), centred on the origin; the middle block lies on the origin.
2. The spawn area (the middle 3x3 blocks, `spawn_clear_blocks`) and the target site are reserved.
3. The target: a 3x3 site anywhere in the map with a block to spare to the border and its centre at least
   `target_min_distance` (55 m) from the origin; one is picked at random among the fitting sites.
4. Megastructures (tag `mega`; `mega_min`..`mega_max` fully inside the map, one more in the ring, `mega_spacing` 90 m
   apart and from structures, 3 cells off the spawn and target; of those with 16 blocks or more at most one in
   the whole world). Then water pieces (`water_min`..`water_max` in the map, half as many more in the ring, `water_spacing` apart) and
   structures (`structure_min`..`structure_max`, `structure_spacing` apart); neither within two cells of the
   spawn or the target, a water piece 20 m off a structure. They are picked by the tags `water` and `structure`
   (or by `water_level`), not by `terrain`. A piece is a megastructure if it has the tag `mega` or its id starts
   with `mega_` (`LevelPieceDef.is_mega`), so a model tagged only `structure` still follows the mega rules.
4b. Giants: pieces whose id starts with one of `giant_prefixes` (`monolith_`, `cliff_`, `tower_alien_3x3_b`) are not
   filler. `giant_min`..`giant_max` (2..4) are placed in the map, about half as many more in the ring, at least
   `giant_spacing` (55 m) apart, off the spawn and the target; the rest of the map gets the low pieces. This keeps
   the tall props (27-57 m) to a handful of dramatic landmarks. Craters keep off every piece of 4 blocks or more,
   so such a piece keeps its props. The built-in water, structure and mega pieces are registered only when
   blocks.json has none of that kind.
5. Pieces tagged `terrain` or `rocks` larger than one block, the largest first, until `fill_ratio` of the free
   cells is covered. Each size gets an equal share of the budget and passes on what it does not use.
6. Every cell left gets a 1x1 piece. No piece is put next to one with the same id (8 re-picks, then the first
   1x1 piece that fits). Every placement is turned by a random multiple of 90 degrees. Weighted by `weight`.

The rules (`LevelGenerator.DEFAULT_RULES`) can be changed by a `both` mod in the `level.rules` hook before the
level is built. A rotation by `k` quarter turns is a turn about Y by `k * 90` degrees, the way the model node is
rotated: the heights grid and the props are turned the same way, so the borders stay 0 and the model matches.

#### One continuous terrain (`LevelTerrain`)

The pieces are only the starting point: their heights are written into one 1 m grid, then

* **Macro relief**: `macro_amplitude` (3.2) times two octaves of value noise, wavelength `macro_wavelength` (107 m,
  not a multiple of the 10 m block): swells of several metres with slopes mostly under 0.25.
  It is added to everything, so block borders vanish. Pieces with water, props or the tag `structure` get one
  constant offset (the macro value at their centre) over the footprint, blended into the relief over 3 m for water
  (the bed is clamped to a wade under the surface), 3 m + 1.5 m per extra block for structures (up to 12 m), 9 m
  for rocks and hills with a boulder: water planes stay level, stair steps stay 0.5 m, props are lifted by
  that offset (`placement.lift`), also in the model.
* **Spawn and target** blend to y = 0 with a smooth falloff over `flatten_distance` (24 m).
* **River** (`river`): a meandering line edge to edge, the best of 300 random lines (lowest ground, away from
  the spawn and target by 20 m, never through a structure, preferably not near a pond). Half width 2.8-4.9 m
  (`river_half_width`), bed at most `river_depth` (1 m) under the surface, banks rising over `river_bank` (5 m),
  the ground in the corridor follows the macro relief only. `Layout.river_points/river_half/river_y`; props in
  the river are removed.
* **Craters**: `crater_min`..`crater_max` in the map (about 60% as many in the ring), radius
  `crater_radius_min`..`max` (3-12 m, small ones more likely), depth 0.28 R (0.9-3.2 m), a raised rim 0.4 of the
  depth; never on the spawn, the target, the river, a pond or a structure; props inside are removed.
  `Layout.craters` holds `Vector4(x, z, radius, depth)`.
* **Water** is data: `Layout.water` is the surface height per sample (`WATER_NONE` where there is none); water
  is shown where the terrain is below it. Ponds fill the core of their footprint (3 m in from the border) at
  `lift + water_level`. `Layout.is_water`, `water_depth`. Wading depth never exceeds 1.5 m.

The result (`LevelGenerator.Layout`) holds the placements, the terrain and water grids, the props in level
coordinates, craters, river, and `target_rect` / `spawn_rect` (x, z in metres), also exposed on `Level`.

### Collision and the height map

The terrain is cut into 20 m chunks, each one trimesh (`ConcavePolygonShape3D`, not a `HeightMapShape3D`: Jolt
wants square height maps and the diagonal of its triangles is not ours), built from the final height field.
Props are `StaticBody3D` boxes on layer 1. `Level.heights` (0.5 m cells) holds, per cell, the terrain at the cell
centre read on the same triangles, and the top of any prop over it; outside the generated square `height_at`
reads as a wall. An invisible wall closes the generated square. Water is visual only (the hero wades);
`Level.is_water` keeps chests and enemy spawns out of it.

### Visuals (clients)

`TerrainView` makes one mesh per 20 m chunk from the same height field, coloured per vertex from noise at
unrelated scales (three grass tones, meadow, dry patches), rock on steep slopes, mud and sand 2.5 m round water,
scorch in craters (nothing follows the block grid), plus the water mesh (`water.gdshader`: shallow colour to
deep, wave normals, fresnel, depth-buffer foam on the shore). `LevelScatter` streams 20 m chunks of MultiMesh
(grass, flowers in clumps, bushes, pebbles, crater debris) within 66 m of the local player, 2 chunks per frame;
grass density comes from the meadow noise, and is zero on steep ground, in water, in craters, on the target and
under props. It uses the models of `scatter.json` (`ModApi.level_scatter`, `Content.level_scatter`) and falls
back to procedural meshes. `grass.gdshader`: sway grows with the vertex height, instances shrink away between
42 and 62 m. Props of a piece's `.glb` are lifted by `lift`; meshes that fall in the river or a crater are freed.

### Look of planet 1 (Version 3)

* **Light and haze** (`Level._environment`): a custom sky shader (`sky.gdshader`: pale overcast, a low cold sun
  behind cloud, and a colossal half-lit world hanging over the horizon; static, no `TIME`, so it renders once and
  gives the ambient light), AgX tonemap, colour grading (saturation 0.8, contrast 0.96, a cool tint ramp), depth
  fog from 30 m growing as distance^0.42 to 90% at 3.5 km (so 300 m is already pale and the vista is a silhouette)
  plus a little low-lying mist, a low sun (pitch -26 degrees) with long shadows, glow for the orange seams.
  SSAO and volumetric haze follow the settings `ssao` (on) and `volumetric_fog` (off); `far_scenery` (on)
  switches the planet and the vista off for weak PCs. They are read when the level is built.
* **Terrain**: muted olive, moss, wet dark soil, cold rock; smooth per-vertex normals (soft light, no flat toy
  facets). Water is a dark murky mirror. Grass vertex colours are linear (glTF) and both faces of a blade are lit
  as the ground under it (up-facing normal), so tufts no longer come out black.
* **Vista** (`LevelVista`): the models of `vista/vista.json` (`ModApi.level_vista`, `Content.level_vista`), placed
  by the run seed at their `min_distance`..`max_distance` round the world, no collision, no shadows. Without
  models a procedural mountain range, spires and a ring stand in. The player camera sees 6 km (`Level.CAMERA_FAR`).
  A model that is kilometres wide is pushed outward until its bounding boxes are 250 m (`CLEARANCE`) off the
  world, so a mountain range never swallows the playable map.
* **Props follow their boxes**: a piece's props are one model, so when the river or a crater covers any of its
  boxes the whole piece loses its boxes and its placement gets `props = false`; the client then leaves the
  `*_props` node out (the `*_decor` node stays).
* **Ground enemies** are stopped at the water's edge (`Level.is_wet`, as a wall for the step logic) unless they
  are in it already.

### Beyond the border

Outside the playable map the connection to the ship fades. The client closes the haze in (fog end 3.5 km down to 55 m, darker) with the distance past
the border and the HUD shows "connection to the ship lost" with the seconds left and a signal bar. The server
counts, per living player, `out_time` (reset on going back inside, on death, revive and a new run; sent in the
snapshot): after `desertion_time` (10 s) outside, or at `desertion_distance` (50 m) past the border, the player
dies with the cause `desertion` through the normal death path (`player.died` has `cause`). `--invulnerable`
switches this off. Enemy spawns, chests and `Level.clamp_inside` stay inside the map; enemies and projectiles may
enter the ring.
