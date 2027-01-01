# Enemy animations: textures of vertices (VAT) or of bones

Enemies are drawn with one MultiMesh per type, so they have no skeletons or AnimationPlayers in the game.
Instead every pose is baked in Blender and the vertex shader picks a frame per instance. There are two ways to bake
one, and the game reads both by the version in `<model>.anim.json`:

| | vertices (version 1, `vat.bake_vat`) | bones (version 2, `vat.bake_bones`) |
| --- | --- | --- |
| What a frame holds | every vertex: position and normals | every bone: a 3x4 matrix |
| What may move the model | anything that keeps the topology | the armature alone, one or two bones a vertex |
| Cost in the shader | 4 texels a vertex | 9 to 15 texels a vertex |
| Fits | small enemies, mods, anything moved by shape keys or by hand | a big model: the Guardian is 3 MB instead of 42, 12 MB of video memory instead of 108, at 30 to 60 frames a second |

## Adding an animation to a model

1. Create `tools/blender/<model>_anim.py` (`<model>` is its key in `MODELS` of `build_models.py`) with:

   ```python
   from mathutils import Matrix, Vector

   import vat  # tools/blender/vat.py


   def animate(obj, out_dir):
       """obj: the assembled static mesh in its rest pose (the same object build_models would export)."""
       weights = [...]                      # per vertex: a bone name or {bone: weight}
       armature = vat.rig(obj, weights)     # armature of unparented bones + Armature modifier

       def idle(t):                         # pose the model at t seconds into the clip
           vat.set_bone(armature, "body", Matrix.Translation((0, 0, 0.03)))

       vat.bake_vat(obj, [
           vat.Clip("idle", 3.0, idle),
           vat.Clip("move", 1.2, move, speed=1.4),
           vat.Clip("attack", 1.5, attack, loop=False),
       ], out_dir, sockets=[
           vat.Socket("throw", "attack", 0.9, lambda: Vector((0, 1.0, 2.0))),
       ])
   ```

2. Build (from the project root), then let Godot import the new .glb:

   ```bash
   /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
       --python tools/blender/build_models.py -- --only golem --out mods/core/models
   /Applications/Godot.app/Contents/MacOS/Godot --headless --path . --import
   ```

`golem_anim.py` is a complete example; `treant_anim.py` is a large one, with attack clips, bearings, pieces that break
off in death and poses written straight into the vertices. The game needs no code for a new animated model: it finds
`<model>.anim.json` next to the `.glb` named in the enemy definition.

## Looking at it

`preview_vat.py` renders a built model as the game draws it (the frames of its `.vat`, cel shading, the ink outline,
the first planet's cold light): turntable and silhouettes, views from a player's height at 5, 15 and 40 m, close-ups,
every clip as a strip of frames, or all of them as an .mp4.

```bash
/Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
    --python tools/blender/preview_vat.py -- --model mods/core/models/treant --out /tmp/treant
```

`--what turn,views,close,strips,video`; strips take `--clips idle,walk`, `--frames`, `--side`, `--elev` (78 looks from
above, to check the reach of a swing) and `--times`. The options are at the top of the script.

## `vat.py`

| Call | What it does |
| --- | --- |
| `bake_vat(obj, clips, out_dir, name=None, sockets=(), fps=30)` | Writes `<name>.glb`, `<name>.vat`, `<name>.anim.json` (name defaults to `obj.name`) |
| `Clip(name, seconds, pose, loop=True, speed=0.0, fps=0.0)` | `pose(t)` sets the whole pose for time `t`; a looping clip must have `pose(seconds) == pose(0)`; `fps` 0 takes `bake_vat`'s |
| `Socket(name, clip, time, point)` | `point()` returns a position in the mesh's Blender space, called after `pose(time)` |
| `bake_vat(..., drop_bits=(positions, normals))` | Rounds low bits of the half floats away, so a big model's file compresses better |
| `rig(obj, weights)` | Optional: armature with one unparented bone per name used in `weights` |
| `set_bone(armature, bone, deform)` | `deform`: 4x4 Matrix in mesh space, rest pose -> posed (no shear) |
| `bake_bones(obj, armature, clips, out_dir, name=None, sockets=(), fps=30, quick=(0.15, 60))` | The same three files with a texture of bones; see below |
| `islands(mesh)` | Connected parts as lists of vertex indices (to weight rigid chunks) |

`pose` may do anything that keeps the topology: bones, shape keys, or writing `obj.data.vertices` directly
(the rest `.glb` is exported before the first call; call `obj.data.update()` after moving vertices). Don't use modifiers that add or remove geometry.

## Baking by bones

Godot may compress a small surface of the model on import and then its vertex numbers (the UV) are off by one, which hangs
vertices on the wrong bones: set `meshes/force_disable_compression=true` in the `.glb.import` of a model `t/boss_bones`
complains about.

`bake_bones` takes the armature of `rig` (or one like it: unparented bones, vertex groups of the same names). A model
that poses itself passes a skin instead (the fields are in `bake_bones`'s own comment): the Rotten Tree does
(`treant_anim.py`), with two bones for every strand of moss, one turning it about where it hangs from and one beside it
moved by what it trails and sways, so that a vertex's share of the second says how far down it hangs. It ignores a
clip's `fps` below its own 30: the data is so small that nothing has to be saved. A clip whose blend of two neighbouring
frames strays more than `quick[0]` metres from the pose half way between them (a quick blow) is baked at `quick[1]`.

`"grounded": <bone index>` in `<model>.anim.json` (written after baking) names a bone that does not turn with its
enemy: what is all on it stays as if the enemy had no turn about its upright (the Rotten Tree's roots in the earth).

It checks itself and prints, per clip and at worst: the greatest distance between a vertex as Blender has it and as the
baked bones give it, on every frame (more than 1 cm is an error: something besides the bones moves the model), and half
way between two frames. A number of the second kind that does not fall with a higher rate is a jump in the animation
itself (a chain that snaps, a bone that is hidden). The blend is of matrices, so a bone that turns far between two
frames shrinks on the way: keep a solver from flipping a part half a turn (`_solve` in `guardian_anim.py`), and let a
wheel turn whole turns in a looping clip.

## Clips

Every character in the game, enemy or hero, is expected to be able to do the same things. A model provides
the clips it has; for a missing one the game plays the nearest look-alike the model has, and `idle` when it
has none. `src/shared/anim_states.gd` (`AnimStates.FALLBACKS`) holds the table:

| State | What it is | Stand-ins, nearest first (then `idle`) |
| --- | --- | --- |
| `idle` | standing still (loop) | — required, the only clip `bake_vat` insists on |
| `walk` | walking (loop) | `move`, `run` |
| `run` | running (loop) | `move`, `walk` |
| `move` | the older name of an enemy's walk (loop) | `walk`, `run` |
| `crouch` | crouching (loop) | — |
| `slide` | sliding (loop) | `crouch` |
| `jump` | leaving the ground (once) | `takeoff`, `fly_up` |
| `air_jump` | a jump off nothing, in the air (once; players) | `jump`, `takeoff`, `fly_up` |
| `fall` | falling (loop) | `fly_down` |
| `land` | landing (once) | nothing: the clip playing goes on |
| `takeoff` | starting to fly (once) | `jump`, `fly_up`, `hover` |
| `fly_up` | flying and climbing (loop) | `takeoff`, `hover`, `jump` |
| `fly_down` | flying and losing height (loop) | `fall`, `hover` |
| `hover` | holding still in the air, soaring (loop) | `fly_up`, `fly_down` |
| `fly` | flying along at a run's speed (loop) | `hover`, `fly_up`, `fly_down` |
| `attack` | the basic attack (once) | — |
| `hurt` | taking a hit (once) | nothing: the clip playing goes on |
| `stagger` | reeling from a heavy blow (once; enemies, when they stand) | nothing |
| `roar` | a new phase of a boss, or a worse bearing (once) | nothing |
| `death` | dying (once, holds its last pose); the hero's ghostly parts leave him in it as gas (`PlayerAnimator.LAST_BREATH` has the times, in the clip's own seconds). In the game's own one his ghost arm chokes him in the air and he comes apart there, from the throat outwards, the arm last (`ARM_WAKES`, `DISSOLVES`); the polearm must be at rest on the ground by then, it is what stays | — |
| `revive` | getting up after it (once; players) | nothing |
| `appear` | coming into the world (once). Players, as a run begins: the hero hangs curled up while he forms out of a cloud of gas and is flung open when it bursts, `PlayerAnimator.FORMS` has the times. Enemies, as they spawn: the clip's length is how long it takes; it starts with nothing to see (below the origin is under the ground) and ends in idle's first pose, see [Coming into the world](../../docs/modding.md#coming-into-the-world) | nothing |
| `weak_idle` | standing, nearly dead (loop; players) | — |
| `weak_walk`, `weak_run` | the same, moving (loop; players) | `walk` / `run`, then as those |
| `stunned` | stunned (loop; players) | — |

- Variants: several clips for one state are named `<state>`, `<state>_2`, `<state>_3`... (`death_2`); one of
  them is picked each time the state begins. A model with only `death_2` still has a death.
- The hero's `hurt`, `hurt_2`, `hurt_3` are not played as they are: the game takes how far the spine, chest, neck and
  head go from the first frame and lays that over whatever he is doing (`FlinchLayer`). His `weak_walk` and
  `weak_run` must cover the ground as fast as `walk` and `run`, and `air_jump` must end in the last pose of `jump`.
- The hero's `slide_in` (once, optional) leads into his `slide` and must end on its first frame: the blade is
  driven into the ground behind him. `slide_left` and `slide_right` (optional, as long as `slide`) are the same
  cycle leaning into a turn; the game blends them in (`SlideLean`). In all three the blade's point stays just
  under the ground: the game draws the cut where it is (`BladeCut`). The feet stand still in all of them: a layer of
  ghostly liquid is drawn under the shoes (`GhostSlick.FRONT_SHOE`, `REAR_SHOE`; move them with the feet).
- The hero's `dash` is timed to the dash of `mods/core/main.gd`: 0.12 s of push-off, 0.18 s of flight, the left foot
  down at `PlayerAnimator.DASH_LANDS`, then half a cycle of `run`, which the game goes on with from its middle.
- One clip of the hero is rebuilt without the base mesh by `tools/blender/hero_clips.py` (`--only dash`): it changes that
  clip in `player.glb` and leaves the rest of the file as it is (`--drop <clip>` takes one out of it).
- The mage's clips are written in `tools/blender/ruda_clips.py` and put on her model by `ruda.py`. `cast`, `cast_2`, `call`,
  `channel` (held with her beam, it repeats) and `hurt` are laid over her flight from the waist up (`AnimationDef.upper`), so their legs are not seen. A spell
  leaves at `RELEASE`, `CALL_AT` or `BURST_AT`, the same numbers in the clips and in `mods/core/ruda.gd`. What a clip does
  with the cloak is only what the springs pull it back to. `render_ruda.py --only strip` shows a clip as it is;
  `tools/tests/ruda_motion.gd --dump=<json>` records what the game makes of it, with the lean, the layers and the swinging
  cloak: `--only motion` draws the record as strips, `--only film` as the frames of a film.
- Toll's clips are written in `tools/blender/toll_clips.py` and put on his model by `toll.py`: the poses say where
  the right fist and the blade are, the arms follow; the robe is laid over the legs in the clip and the springs only let it lag.
- Telegraphed attacks (`EnemyAttackDef.anim`, `src/shared/cast_anim.gd`): clip `<anim>` holds windup and
  recovery, its first socket marks the strike and is lined up with the telegraph's end (a changed windup
  stretches the clip before it). While an attack stays active, `<anim>_loop` repeats, then `<anim>_end` plays
  once. These names are the mod's own, not states of the table.
- An enemy with a `death` clip stays lying for a while when killed, then burns away. A boss also plays `roar`
  on a new phase (once it stands still); its arrival attack's clip is shown during the telegraph, before it is there.
- Bearings (`EnemyDef.bearings`, shares of health): `idle@2`, `walk@3` and the like are a state's clip for a body worn
  down to that bearing (1, the plain clip, is a whole body). A missing one falls back to the lower bearing. A walk of a
  bearing needs its `speed` like any walk. Make `death` begin in the pose of the worst bearing.
- What enemies play today: `idle`, `walk` (or `move`), `run` when the model has its own run and the enemy goes
  well over its walk's `speed`, `attack`, `hurt` on every hit, and for flyers (`fly_height` > 0) `fly_up`,
  `fly_down`, `hover`, and `walk` while flying along (also while climbing or sinking when the model has
  nothing for that but `idle`). An enemy with a `death` clip
  plays it when it dies; one without burns away in the pose it was in (`EnemyDef.death` changes that).
- The game cross-fades between clips (0.15 s), so clips needn't match exactly; still, start and end
  `attack` near the idle pose.
- `speed` of `walk` / `move` / `run`: ground speed in m/s (model units) at which the feet don't slide. The game scales it
  with the enemy and plays the cycle between 0.5x and 2x to match the real speed.
- `attack` starts the moment the server starts the attack. It strikes at the `time` of the first socket on
  `attack`: a melee hit lands then (if the target is still within reach), a ranged attack releases its
  projectile from the socket then. Without a socket it strikes at once, from the enemy's centre.
- Interpolated in the shader. All clips of a model: at most 2048 frames of vertices, 4096 of bones.
- The rest pose decides the model's size in the game (its top is scaled to the definition's `height`) and
  its origin is the enemy's feet.

## File format, version 1: vertices

Three files side by side, e.g. in `mods/core/models/`:

**`<model>.glb`** — the static rest pose. `UV.x` holds the vertex id (an integer stored as float; glTF and
Godot may split and reorder vertices, each copy keeps its id). One id per (Blender vertex, normal), so hard
edges stay hard. Materials and vertex colours as for any model.

**`<model>.vat`** — gzip of raw little-endian RGBA half floats (`Image.FORMAT_RGBAH`), row by row.
Size: `ids_per_row * 2` wide, `frames * rows_per_frame` high. Vertex `id` at frame `f` is the pair of texels
at `x = (id % ids_per_row) * 2`, `y = f * rows_per_frame + id / ids_per_row`:

| Texel | R, G, B, A |
| --- | --- |
| `x` | position x, y, z (Godot mesh space: Blender `(x, y, z)` -> `(x, z, -y)`), 1 |
| `x + 1` | normal, octahedral (2 values); outline normal (smooth across hard edges), octahedral (2 values) |

**`<model>.anim.json`**:

```json
{
  "version": 1,
  "vertices": 1534, "ids_per_row": 1534, "rows_per_frame": 1, "frames": 205,
  "data": "golem.vat",
  "bounds": {"position": [-2.03, -0.1, -2.32], "size": [4.07, 4.01, 3.88]},
  "height": 2.4988,
  "clips": {
    "idle":   {"start": 0,  "frames": 96, "fps": 30.0, "loop": true,  "speed": 0.0},
    "attack": {"start": 138, "frames": 67, "fps": 30.0, "loop": false, "speed": 0.0}
  },
  "sockets": {"throw": {"clip": "attack", "time": 1.3, "position": [0.0, 3.0, -1.3]}}
}
```

- `clips.<name>.start` is the clip's first frame in the texture. A looping clip lasts `frames / fps`
  seconds and wraps; a one-shot clip lasts `(frames - 1) / fps` and includes its last pose.
- `bounds` covers every vertex at every frame (the game uses it for culling).
- `height` is the top of the rest pose: the game scales the model by the definition's `height / height`,
  sockets included.
- Socket positions are in Godot mesh space, before the enemy's scale.

## File format, version 2: bones

The same three files. **`<model>.glb`** as above. **`<model>.vat`** is gzip of raw little-endian RGBA 32 bit floats
(`Image.FORMAT_RGBAF`), `ids_per_row * 3` wide and `table_rows + frames` high:

- the first `table_rows` rows, the table of the vertices: id `i` has three texels at `x = (i % ids_per_row) * 3`,
  `y = i / ids_per_row`: (rest position, first bone), (second bone, its share, depth, hangs), (normal and outline
  normal of the rest pose, octahedral). A vertex that hangs (`hangs` 1) lies on the ground: the shader keeps it no lower
  than 3 cm, or than where it hangs from, `depth` above it at rest. `hangs` below 0 is what the vertex lacks of the ink
  outline (`ink` of `bake_bones`): a face and fine parts take little of it, or the line fills them with black from afar;
- every row after them, a frame: bone `b` has three texels at `x = b * 3`, the rows of the matrix that takes its
  vertices from the rest pose to the posed one, in Godot mesh space. A bone scaled to nothing is hidden.

**`<model>.anim.json`** as above, with `"version": 2`, `"bones"` and `"table_rows"` in place of `rows_per_frame`.
The shader is told by the same two uniforms: `vat_ids_per_row`, and `vat_rows_per_frame` as `-table_rows`.

## In the game

- `src/shared/enemy_anim.gd` reads the metadata (clips, sockets) on server and client.
- `src/client/vat.gdshaderinc` samples the texture, of either version; the enemy shaders and the outline include it and
  do not know which it is.
  `INSTANCE_CUSTOM` of each instance is `(frame a, frame b, blend, 0)`, set by `src/client/enemy_view.gd`.
- Mods: `pack_mod.gd` packs `.vat` and `.anim.json` with everything else. An exported game build must list
  `*.vat, *.anim.json` in the preset's non-resource include filter.
