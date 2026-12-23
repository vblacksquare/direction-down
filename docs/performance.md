# Performance

Targets: 300 and more enemies, 30 enemy ticks a second, 60 FPS on an i5-8400 with a GTX 1050 Ti or an Apple M1,
144 FPS on mid hardware, 8 to 16 players hosted from a home connection.

All figures below were measured on an Apple M5 Max (18 cores) without a window, with the editor binary (a debug
build) and other work running on the machine. They are CPU and traffic figures. **No frame rate and no GPU time has
been measured**: run `tools/fps.sh` for that.

## How to measure

| Command | What it says |
|---|---|
| `tools/fps.sh [enemies] [seconds]` | the real frame rate: a game window that plays by itself in a crowd (300, 60 s), on your settings and screen; written to `user://fps_report.txt` |
| F3 in a match, or `--stats` | FPS, frame, physics tick, ping, traffic, enemies, draw calls, triangles, video memory (mods add lines: `client.stats`) |
| `tools/tests/bench.sh` | the server's tick with 300 enemies and two bots; fails over its limit (CI) |
| `tools/tests/perf.sh server [enemies] [ticks] [players]` | where an enemy tick goes, bytes to each client, a checksum of the state (`--coast=1`, `--items=N`, `--kinds=1` when run by hand) |
| `tools/tests/perf.sh client [enemies] [frames]` | CPU time of the client's scripts per frame |
| `tools/tests/perf.sh horde [last size] [players]` | the server's tick with a growing pack of spiders (to 10,000) after running players: a CSV row per size, the best of `RUNS=3` runs; `--picture=PATH` draws the pack from above, `--load=3` runs it as an overloaded server does |
| `tools/tests/perf.sh horde_client [enemies] [frames]` | CPU time of the client's scripts per frame with such a pack |
| `tools/tests/perf.sh level [enemies] [stages]` | a change of level: how long each part takes and the longest frame |
| `tools/tests/perf.sh levelhash [seeds]` | checksums of the worlds made of some seeds, to prove a change did not alter them |
| `tools/tests/perf.sh render` | draw calls, triangles, materials and lights in front of a camera on both planets |
| `tools/tests/perf.sh overload [enemies] [ms]` | what gives way when the server falls behind, and whether it returns |
| `tools/tests/wire.sh [players]` | what the host uploads with that many players |
| `tools/tests/run_all.sh loading_gaps` | the longest gaps between frames while the loading screen is up, and the step that made each ([the loading screen](#the-loading-screen)) |

Timings move with what else the machine does (by 10-30%, with rare spikes of 50-180 ms under a heavy load): compare
two versions by several alternating runs.

## Before and after

"Before" is the state these measurements started from, `integration/night-december-23` at 19a6609.

| What | Before | After |
|---|---|---|
| Change of level: the server stops for | 1.4-2.0 s | 20-60 ms |
| Change of level: longest frame of the client | 390-510 ms | 34-49 ms |
| Change of level: the client's build, all of it | 2.6-3.4 s | 1.7 s |
| Making a level (generator) | 0.7-1.8 s on one thread | 0.14-0.39 s on all |
| Client scripts a frame, 300 enemies | 5.7 ms | 3.4 ms |
| Client scripts a frame, 600 enemies | 9.8 ms | 5.4 ms |
| Server tick, 300 enemies, 2 players | 3.4 ms | 3.4 ms |
| Server tick, 300 enemies, 16 players | 13.1 ms | 5.4 ms |
| Server tick, 600 enemies, 16 players | 18.6 ms | 9.1 ms |
| On the wire to each client, 2 bots | 71 KB/s | 35 KB/s |
| On the wire to each client, 8 bots | 70 KB/s (already compressed) | 47 KB/s |
| Enemy animations at the start of a match | 370-420 ms | 190-230 ms, 69 MB less memory |
| Draw calls of a view | 630-980 | 385-570 |

### The server's tick now (30 a second, a fight included)

| Enemies | 2 players | 8 players | 16 players |
|---|---|---|---|
| 300 | 3.4 ms | 3.9 ms | 5.8 ms |
| 600 | 6.0 ms | 7.8 ms | 9.7 ms |

The enemies' own step is 1.7-2.0 ms of it at 300 and 3.7-3.9 ms at 600; the server has 33 ms between enemy ticks and
starts to ease off at an average of 12 ms (`LoadControl`). Camps, auras, the tide and what items set off add about
1 ms together at worst.

## A horde of thousands

Measured on 23 December 2026 with `perf.sh horde`: spiders only, on the first planet, players running in a circle, a
player's projectiles in the air. "Before" is dea90e4 with the profile added (c65cfd4). Other work ran on the machine;
before and after ran side by side and each figure is the best of three runs of the same tick.

HORDE_TABLES

### Where the time went before

10,000 spiders, 2 players, microseconds per enemy and step (the timers themselves add a few percent):

| Part of the step | us | ms a tick |
|---|---|---|
| Looking for bodies to climb (`_scan_bodies`) | 6.2 | 62 |
| Pushing apart (`_separation`) | 2.6 | 26 |
| Walking, climbing, flying | 2.3 | 23 |
| Is the straight way blocked, the path field | 1.2 | 12 |
| Steering, setting back | 1.1 | 11 |
| Tactics | 0.9 | 9 |
| Attack decision | 0.65 | 6 |
| The rest of the step | 2.5 | 25 |
| Snapshots, outside the step | | 16 |

At 1,000 the same parts cost about 1 us each or less: in a dense pack every enemy has many neighbours.

### What a horde does differently

A horde is very many enemies after one player (`enemy_horde_from`, 40). It has no tactics (`EnemyTactics`), and its
plain members (melee walkers and climbers with nothing happening to them) are simulated by their rank in distance:

- the nearest `horde_full` (600, always those within 4 m) take the full step every step;
- those behind them, out to 15 m at most, take the full step every second or third step;
- the rest take a cheap step every second to sixth step (`EnemyWorld._horde_step`): straight on or along the path
  field, over plain ground only, kept off cells that are full, pushed out of two to four neighbours. No climbing, no
  search for bodies. At a wall, a step or a box it takes the full step instead.

The order comes from positions and counts only, so the same seed gives the same horde. Whatever happens to one (a
hit, a push, fire, a hold, a toss) wakes it at once and it takes the full step while that lasts.

Snapshots: a record is encoded only when it is sent; above 1,500 enemies only those near a player are looked at every
snapshot and the rest in turns; a mask too long to share a packet goes on its own every third snapshot. Above about
7,100 enemies the old code filled the packet with the mask and sent no positions at all.

### What is given up, and what is not done

- **No tick under 33 ms at 10,000** without shedding load: the mean is about 50 ms, so the match would run slower than
  real time there. `LoadControl` halves the budgets by itself when the server is over its budget, which brings it
  near 30-40 ms.
- **Bodies overlap more.** At 10,000 the enemies near a player sink into their neighbours about a third of the two
  radii on average (before: a sixth with 10 players, a third with 2), and up to five or so bodies share a square metre.
- **Deep in the crowd it is rough**: an enemy moves in steps of up to 0.2 s and does not climb over another.
- **On a client** a snapshot holds 900 bytes, so a spider at 10,000 is told of about once a second when it is within
  8 m of its player, every 2-3 s at 8-30 m and every 8 s further away (before: never, above 7,100). Clients blend over
  0.25 s at most, so far ones move in jumps.
- **The graphics card** was not measured (no window).

The client's scripts with 10,000 spiders take about 50 ms a frame here: about 20 ms to draw and animate them, 20 ms
for the bars over them (`EnemyBars`). That is far from 60 FPS. Next to try: shorter bar reach in a horde, and moving
the per-enemy part of `EnemyView._process` out of GDScript.

## What was done

- **Changes of level** are prepared on threads and put together over frames on both sides; the next level is made
  while the party evacuates. The same seed makes the same world on one thread and on many (`tools/tests/level_prep.gd`,
  `perf.sh levelhash`).
- **The client** neither draws nor animates enemies the camera cannot see, animates far ones every other frame and
  builds no health bar for what is off screen.
- **Projectiles** look for bodies only round themselves once several are in the air.
- **Traffic**: packets are compressed (both ends must agree: an older build cannot join), enemy effects are sent when
  they change, and of the players a client does not control it gets motor state and abilities 10 times a second.
- **Memory**: the animation of another planet's boss is not loaded until that boss shows up.
- **Ground**: pieces of 40 m instead of 20.

## The loading screen

Nothing may hold the main thread while the loading screen is up, or the plan on it stands still. A client's loading
gets `LoadBudget.work_ms` (6 ms; a mod changes it in `client.loading`) of every frame: the level, the terrain
textures, the models, sounds and icons, and the effect warm-up all ask the same budget. What can run elsewhere does:
files on Godot's loader threads, picture and animation data on worker threads. What the level does not decide is made
while the first level loads (`MatchPrep`). Two cores stay free while the ground is made, so that the main thread
is not left waiting for one.

A new piece of loading work belongs behind the budget, with a `Perf.step("name")` before it: the measurement then
names it. `loading_gaps` plays the game as a player does, headless at 60 frames a second (first start from the menu,
next planet, rejoin), and fails if one step takes 90 ms in a frame. From the other planet:

```bash
godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/loading_gaps.gd --planet=ashen_coast
```

`--steps` lists the longest each step took, `--fps=0` does not pace the frames.

Measured on 23 December 2026 against the code before this, four alternating runs each, medians, with the machine
under a load of 13 to 22 from other work (quieter runs stay near 25-35 ms):

| Loading | Longest gap before | after | All of it before | after | What made the longest gap before |
|---|---|---|---|---|---|
| First start, first planet | 658 ms | 41 ms | 4.5 s | 3.8 s | enemy animations 190 ms, sounds 105, map objects 45, warm-up all in one frame |
| Next planet, to the ashen coast | 211 ms | 40 ms | 3.1 s | 2.6 s | enemy animations of the new planet 165 ms |
| Rejoin, ashen coast | 317 ms | 46 ms | 3.8 s | 3.6 s | enemy animations 210 ms, hero 27 |
| First start, ashen coast | 728 ms | 61 ms | 4.7 s | 4.3 s | enemy animations 245 ms, sounds 100 |
| Next planet, to the first one | 158 ms | 56 ms | 3.5 s | 3.5 s | enemy animations of the planet arrived at, 90 ms |
| Rejoin, first planet | 308 ms | 45 ms | 4.2 s | 4.3 s | enemy animations |

What is still over 33 ms under that load: frames that only wait while worker threads hold every core (the level's
arithmetic, `level_prep.gd`), a row of props or of collision, and the first frame of the views and of the warm-up.

**The graphics card** is not measured: without a window nothing is drawn. The renderer builds a pipeline at the first
frame that draws a new kind of thing, so `EffectWarmup` draws every effect behind the loading screen, at most three
new pieces a frame and one group of effects after the other. Forward+ and Mobile also precompile pipelines as meshes
load and nodes are added (ubershaders, Godot 4.4 and later); Compatibility does not and needs that first draw, so the
warm-up keeps everything in view of its camera.

## What the host uploads

With 300 enemies, bots playing, UDP/IP headers added by hand (about 2 KB/s a client):

| Players (the host's own included) | To each | Upload |
|---|---|---|
| 4 | 34 KB/s | about 1.2 Mbit/s |
| 8 | 47 KB/s | about 3.2 Mbit/s |
| 16 | 80 KB/s | about 10 Mbit/s |

The host's own client is reached over localhost, so a real upload is one client less than the row says.

**Nothing is culled by distance** beyond what enemies already had (far ones are told of less often, within a fixed
budget). The only events that could be dropped for a far client without anything popping in are damage numbers and hit
flashes, 3-8 KB/s before compression, and only while the party is split. Projectiles fly into view from outside it.

## Overload

With 20 ms added to every server tick (`perf.sh overload`) the game **slows to 0.73 of real time** instead of
falling apart; `LoadControl` reaches its last level in 3 s (fewer spawns, far enemies think less often) and is back to
normal 9 s after the load ends. While the server is slow, clients predict their own movement faster than the server
runs it, so they are corrected back (not measured). Shedding does not shrink a crowd that is already there.

On the client, decorative effects thin out when frames run long (`EffectLoad`); damage numbers stop at 60 and voices
at 48. The number of enemies drawn is not reduced.

## The GPU

A view of either planet at the start and at the boss site (16:9, 80 degrees), counted without a window:

| | |
|---|---|
| Draw calls | 385-570, and 40-64 more for shadows |
| Triangles | 1.4-2.3 million: ground about 0.4, grass and scatter the rest |
| Materials | 45-70 |
| Lights | 1 (the sun); muzzle flashes and pickups add a few small ones |
| Enemies | 400-3400 triangles each (bosses 6000-9500), drawn twice for the ink outline; 300 of them add at most 2 million |

By the usual rule of thumb a GTX 1050 Ti takes that at 1080p; geometry is not what will limit it. What this cannot
see is the cost per pixel: overlapping grass, ambient occlusion, the volumetric mist, bloom and 4x MSAA, all on in the
default "high" preset. If `tools/fps.sh` on such a card falls short of 60, try the "medium" preset first.

## What stays slow, and what is unproven

- A match still takes 2.2 s to load, and a change of level 1.7 s behind the loading screen.
- A frame of the client's scripts with 300 enemies is 3.4 ms here. An i5-8400 has perhaps a third of this machine's
  single-thread speed (an estimate): about 10 ms, plus the engine's own work of drawing. 60 FPS there is plausible but
  not proven; 144 FPS with 300 enemies on mid hardware is doubtful.
- 16 players need about 10 Mbit/s of upload.

## Would Rust (gdext) pay for the enemies' step?

Not for up to a couple of thousand. For 10,000 it is the next step, if a tick of 33 ms is wanted there
([a horde of thousands](#a-horde-of-thousands)); no prototype was built.

- The step takes 2 ms at 300 enemies and 3.8 ms at 600, 30 times a second: 6-12% of one core here, perhaps 2-3 times
  that on an i5-8400 (estimate), and the server is a process of its own on another core.
- Compiled code might run it 5-15 times faster (an assumption: nothing was built to try it), saving 2-3 ms per enemy
  tick on this machine. It would save nothing on the client, where the larger cost is.
- It costs a second language, a build for every system and processor the game ships on, and a border that the hooks
  inside the step would have to cross for mods to keep working.

Look again if the server's tick on a real weak host averages near the 12 ms at which it starts to ease off. The overlay
and `--perf` show that.
