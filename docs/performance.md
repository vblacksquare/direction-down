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
| `tools/tests/perf.sh spikes [enemies] [players]` | the long ticks of a full match: 8 players with 60 cards each, a wave, a mass death, chests, cards, the boss ([long ticks](#long-ticks)) |
| `tools/tests/wire.sh [players]` | what the host uploads with that many players (`CARDS=60` gives the bots full hands, `ENEMIES=500`) |
| `python3 tools/playtest/soak.py OUT [--minutes 180]` | hours of real runs on a dedicated server with bots, its errors, memory and tick times ([a soak of hours](#a-soak-of-hours)) |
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

## Long ticks

A player feels the single long tick, not the average. `perf.sh spikes` ticks a full match by hand: 8 players with 60
cards each and 500 enemies (a smaller match: `perf.sh spikes 300 4`), then a wave of 250, the death of everything near at
once, chests, ten more cards each, and the arrival of the boss. The same seed does the same work, so
`spikes_best.py` takes the fastest of several `--out` files tick by tick: what is above that is the machine.

What made a tick long, and what was done (the same rules and hooks):

- A burst of spawns on top of an enemy step: the director and the camps now run on the physics tick between two enemy
  ticks, which had nothing to do. A spawn reaches the clients up to one snapshot later.
- Each spawn and each chest asked every card whether it was locked, each time through every achievement. The locked ids
  are gathered once per list: choosing the cards of a spawned enemy takes a fifth of what it did.
- Smaller loops lost some overhead: the stats that follow the mana, summed every input frame (`Player._follow_mana`),
  the nearest-enemy sort (`EnemyWorld.nearest`) and the per-client packet loop (`EnemyReplicator`).

Server tick, ms, before (6e616333) and after, the fastest of 3 runs tick by tick, on the M5 Max while other work kept it
at a load of 35-50 on 18 cores. A tick has 16.7 ms.

| | 4 players, 300 enemies | | 8 players, 500 enemies | |
|---|---|---|---|---|
| | before | after | before | after |
| Fight: mean | 5.0 | 3.7 | 8.8 | 7.5 |
| Fight: 99th percentile | 15.2 | 9.5 | 27.2 | 17.9 |
| Fight: worst | 36 | 11 | 45 | 29 |
| Wave of 250 arrives: worst | 13 | 8 | 61 | 21 |
| Chests opened: worst | 11 | 5 | 28 | 11 |
| Ten more cards each: worst | 14 | 6 | 26 | 14 |
| Boss arrives: worst | 8 | 6 | 15 | 14 |
| Everything near dies in one tick: that tick | 65 | 64 | 126 | 124 |

- The target of a 12 ms 99th percentile is met with 4 players and 300 enemies, not with 8 full hands and 500.
- The last row is the harness killing several hundred enemies with one call, hooks and on-kill cards included (about
  0.25 ms a kill). Nothing in the game does that in one tick; a large chain of blasts is spread by `World.after`.
- A single run on a busy machine is far worse than the table: the fastest of three takes the preemption out.

## A horde of thousands

Measured on 23 December 2026 with `perf.sh horde`: spiders only, on the first planet, players running in a circle, a
player's projectiles in the air. "Before" is the game without the horde work (4ccc648) with the profile added. Other work ran on the machine;
before and after ran side by side and each figure is the best of three runs of the same tick.

A server tick, ms, before → after:

| Spiders | 1 player | 2 players | 5 players | 10 players |
|---:|---:|---:|---:|---:|
| 100 | 0.7 → 0.7 | 0.8 → 0.9 | 1.1 → 1.1 | 1.4 → 1.4 |
| 200 | 1.4 → 1.4 | 1.6 → 1.6 | 2.0 → 2.2 | 2.5 → 2.6 |
| 300 | 2.1 → 2.1 | 2.4 → 2.3 | 2.9 → 2.9 | 3.3 → 3.5 |
| 500 | 2.6 → 2.6 | 3.1 → 3.1 | 3.9 → 3.8 | 4.6 → 4.8 |
| 1,000 | 5.6 → 4.5 | 6.5 → 5.4 | 7.9 → 7.1 | 9.4 → 9.3 |
| 1,500 | 9.7 → 6.7 | 11.2 → 8.9 | 12.8 → 11.3 | 14.7 → 13.8 |
| 2,000 | 14.2 → 7.7 | 17.2 → 11.5 | 18.5 → 14.0 | 20.8 → 17.6 |
| 2,500 | 20.1 → 11.3 | 23.0 → 14.6 | 25.0 → 18.6 | 27.5 → 22.9 |
| 3,000 | 27.6 → 14.8 | 29.8 → 17.1 | 30.8 → 22.4 | 34.1 → 27.2 |
| 3,500 | 35.9 → 17.7 | 36.5 → 19.7 | 38.1 → 25.6 | 42.5 → 29.0 |
| 4,000 | 43.7 → 19.7 | 45.5 → 25.6 | 47.3 → 27.9 | 50.5 → 33.3 |
| 4,500 | 52.6 → 21.4 | 55.1 → 29.7 | 55.9 → 29.9 | 59.2 → 36.0 |
| 5,000 | 61.6 → 23.1 | 65.2 → 30.3 | 62.5 → 33.2 | 65.5 → 38.5 |
| 5,500 | 70.7 → 25.2 | 75.1 → 32.4 | 72.6 → 36.9 | 75.8 → 40.5 |
| 6,000 | 79.8 → 27.6 | 83.9 → 36.0 | 83.6 → 40.0 | 84.7 → 44.9 |
| 6,500 | 88.8 → 29.6 | 91.5 → 35.7 | 95.4 → 40.5 | 91.4 → 45.1 |
| 7,000 | 97.6 → 32.3 | 99.1 → 34.0 | 104.5 → 43.0 | 106.5 → 51.5 |
| 7,500 | 105.8 → 31.9 | 106.8 → 34.8 | 109.8 → 42.5 | 117.3 → 52.5 |
| 8,000 | 114.0 → 35.7 | 115.8 → 38.5 | 119.1 → 43.0 | 124.5 → 49.0 |
| 8,500 | 121.0 → 37.0 | 124.1 → 41.5 | 127.1 → 46.1 | 132.2 → 50.0 |
| 9,000 | 128.1 → 39.5 | 132.8 → 43.4 | 136.8 → 47.5 | 139.7 → 53.1 |
| 9,500 | 137.2 → 41.1 | 142.1 → 45.7 | 146.7 → 47.0 | 146.8 → 54.0 |
| 10,000 | 148.7 → 39.9 | 151.0 → 46.6 | 152.7 → 50.3 | 153.2 → 55.7 |

At 10,000, before → after (contact: spiders within reach of a player; heap: most in one square metre; sunk: how
deep bodies near a player are in each other, as a share of their width):

| Players | Step, ms | Snapshots, ms | KB/s to a client | Bites a second on a player | Contact | Heap | Sunk |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 1 | 131.0 → 34.8 | 11.6 → 1.6 | 102.9 → 124.3 | 35.0 → 57.5 | 33 → 43 | 6 → 16 | 0.54 → 0.65 |
| 2 | 134.5 → 39.6 | 13.3 → 2.5 | 106.8 → 128.0 | 26.2 → 39.4 | 60 → 74 | 6 → 11 | 0.44 → 0.58 |
| 5 | 129.2 → 40.5 | 18.1 → 4.8 | 118.0 → 137.6 | 26.5 → 22.8 | 143 → 127 | 5 → 7 | 0.31 → 0.45 |
| 10 | 123.1 → 42.6 | 25.7 → 8.7 | 125.8 → 147.5 | 11.4 → 12.0 | 136 → 139 | 5 → 6 | 0.18 → 0.29 |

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

A horde is very many enemies after one player (`enemy_horde_from`, 40). It has no tactics (`EnemyTactics`), and with
more than `horde_live` (600) enemies alive its plain members (melee walkers and climbers
with nothing happening to them) are simulated by their rank in distance:

- the nearest `horde_full` (600, always those within 4 m) take the full step every step;
- those behind them, out to 15 m at most, take the full step every second or third step;
- the rest take a cheap step every up to sixth step (`EnemyWorld._horde_step`): straight on or along the path field,
  over plain ground only, kept off cells that are full (one or two bodies a square metre), pushed out of the few
  neighbours it looks at. No climbing, no search for bodies. At a wall, a step or a box it takes the full step instead.

The order comes from positions and counts only, so the same seed gives the same horde. Whatever happens to one (a
hit, a push, fire, a hold, a toss) wakes it at once and it takes the full step while that lasts.

Snapshots, above 1,500 enemies:

- a record is encoded only when it is sent; only those near a player are looked at every snapshot, the rest in turns;
- the budget grows with the crowd to twice itself (1,800 bytes), and most of it goes to what is within 15 m;
- an enemy of which only its place and facing changed is told in a **move** of 6 bytes (8 off the level) instead of a
  record of 10 or 12;
- the alive mask is sent in parts that each fit a packet, every sixth snapshot, apart from the budget (before, above
  about 7,100 enemies the mask filled the whole budget and no positions were sent at all);
- a client draws an enemy it hears of seldom further on before it stands still.

This changed the enemy packet format: a server and a client of different builds do not understand each other.

### The client with a horde

The client's scripts a frame, ms, spiders after the player (`perf.sh horde_client`, best of three or four runs):

| Spiders | 300 | 1,000 | 2,500 | 3,000 | 10,000 |
|---|---:|---:|---:|---:|---:|
| Before | 2.6 | 3.8 | 7.5 | 9.1 | 29.3 |
| After | 2.7 | 2.6 | 3.4 | 3.7 | 6.1 |

At 10,000 the drawing and animating went from 15.7 to 2.2 ms, the health bars from 9.1 to 0.6, decoding snapshots from
0.3 to 0.9 (an enemy drawn by the graphics card costs its script time there).

Above 600 enemies (until fewer than 450, `EnemyView.HORDE_FROM`):

- an enemy with nothing going on is drawn by `EnemyHordeView`: the graphics card moves it between two words of the
  server and plays its stride, by the same sum as the script path, so it looks the same. Whatever happens to it (a
  hit, a shove, an attack, an effect close by, an appearance, a mod's look, a place between the camera and the hero)
  brings it back to the script path for as long as it shows. Elites, flyers, chargers, types drawn by a mod's scene
  and allies stay there, as do all of them while the ground moves under them (a level with movers);
- what asks for the enemies near a point goes by a grid (`EnemyCells`);
- only those within 30 m of the camera cast shadows: all of them in every shadow cascade cost the graphics card several
  times what drawing them does;
- health bars are of the 200 nearest in the picture, the elites, the allies, the one aimed at and those just struck are
  looked at; the bar of a crowd counts the others about it as well, its health and signs taken to be like theirs;
- beyond 25 m an enemy under an effect keeps its tint but neither pulses nor has flames;
- the minimap counts a square of 4 m with a dozen or more as one point;
- a far enemy heard of seldom is carried on along its last way till the next word of it, so the crowd flows; one that
  turned meanwhile swings over to where it is.

### What is given up, and what is not done

- **A tick of 33 ms is not reached at 10,000**, and 50 ms only about: 5 players take 50 ms and 10 take 56. `LoadControl`
  halves the budgets by itself when the server is over its budget, which makes it cheaper and coarser.
- **From about 8,000 the crowd at a player is denser than a fully simulated one** of the same tactics, when the horde
  has grown step by step: with one player at 10,000, 46 bites a second against 31, 46 spiders within reach against 32
  and up to 19 bodies in a square metre against 6. Up to 6,000 the two are alike.
- **Deep in the crowd it is rough**: beyond 15 m an enemy moves in steps of up to 0.2 s, does not climb over another
  and overlaps its neighbours more than before.
- **The graphics card** is now what limits a client at 10,000 (measured windowless on an Apple GPU). Drawing a horde
  by squares of ground costs it somewhat more than the script path, which left out every body not in sight: on one and
  the same scene about 25 ms against 21.
- **A real network** was not measured: the figures are bytes before compression.

## What was done

- **Changes of level** are prepared on threads and put together over frames on both sides; the next level is made
  while the party evacuates. The same seed makes the same world on one thread and on many (`tools/tests/level_prep.gd`,
  `perf.sh levelhash`).
- **The client** neither draws nor animates enemies the camera cannot see, animates far ones every other frame and
  builds no health bar for what is off screen.
- **Projectiles** look for bodies only round themselves once several are in the air.
- **Traffic**: packets are compressed (both ends must agree: an older build cannot join), enemy effects are sent when
  they change, and of the players a client does not control it gets motor state and abilities 10 times a second.
- **Memory**: the animation of another planet's boss is not loaded until that boss shows up; it is then unpacked on a
  worker thread ([first times](#first-times)).
- **Ground**: pieces of 40 m instead of 20.

## The loading screen

Nothing may hold the main thread while the loading screen is up, or the plan on it stands still. A client's loading
gets `LoadBudget.work_ms` (6 ms; a mod changes it in `client.loading`) of every frame: the level, the terrain
textures, the models, sounds and icons, and the effect warm-up all ask the same budget. What can run elsewhere does:
files on Godot's loader threads, picture and animation data on worker threads. What the level does not decide is made
while the first level loads (`MatchPrep`).

- **Cores.** A client and its local server build the same level at once. Each takes `LoadBudget.workers()` threads,
  half the cores but one (a dedicated server takes all). GDScript on many threads mostly waits for its own locks, so
  half as many are no slower.
- **One call that is too long** is cut where the data is cut: the hero's mesh goes a surface at a time (`MatchPrep`
  calls a job again that returns `false`), the enemy view a type at a time.
- **The plan** is drawn once, in bands of 48 pieces, and only while pieces arrive; the ripple over it is a shader.
  Drawn whole every frame it cost 3 to 5 ms.
- **Pipelines** of the first level come while it is built: a camera turns over it behind the screen
  (`RunEntrance.Eye`).
- **The warm-up** is cut the same way: a hero's body and what the rig puts on it are two steps, the heroes become whole
  one a frame, the damage numbers' letters and the mods' drawings come a few a group, and the stage is taken down over
  several frames (at once it cost 200 ms).
- **Freeing** a material waits for the pipelines still being built for it. `EffectWarmup` therefore keeps what it has
  drawn, and the lobby's screen goes with the match, not as it starts (with an empty shader cache: 500 ms).
- **An empty shader cache** (the first start, a new Godot, a changed shader) makes some single frames of 0.5 to 1.5 s:
  the renderer turns a shader into a Metal library in the call that first needs it, and nothing in a script can cut
  that. The cache is kept in `user://shader_cache`, so it is paid once. Not tried: Godot's shader baker
  (`shader_baker/enabled` in `export_presets.cfg`) puts compiled shaders into the exported game.

A new piece of loading work belongs behind the budget, with a `Perf.step("name")` before it: the measurements then
name it.

### Measuring it

```bash
tools/tests/perf.sh loading        # a calm machine
tools/tests/perf.sh loading 18     # with 18 busy loops beside it
```

It draws the client without a window (the real renderer, 1920x1080) beside a local server and writes down every frame
of five loadings: the first start, the next planet at once and through the ship, a return to the run, and a saved run
continued. `--only=ship` takes one, `--csv=FILE` keeps every frame, `--shots=DIR` takes pictures (they slow the frames
down), `COLD=1` empties the shader cache first, `SETTINGS="[section]\nkey=value"` tries an engine setting. Each long
frame is told apart: physics, taking in what the server sent, scripts, deferred calls, the draw.

`loading_gaps` is the check that runs with the tests: headless, it plays as a player does and fails if one step takes
90 ms in a frame. It sees nothing of the renderer. A step that asks the graphics card for something back
(`surface_get_arrays` of a mesh that is already uploaded) costs next to nothing headless and milliseconds for real.

@@NUMBERS@@
**Pipelines.** The renderer builds one at the first frame that draws a new kind of thing, so `EffectWarmup` draws every
effect behind the loading screen, at most three new pieces a frame and one group of effects after the other. Forward+
and Mobile also precompile pipelines as meshes load and nodes are added (ubershaders, Godot 4.4 and later);
Compatibility does not and needs that first draw, so the warm-up keeps everything in view of its camera.

## First times

What a match shows for the first time must not stop the picture: nothing read from disk on the main thread, no
pipeline built by the renderer, no heap of nodes made in one frame. So it is made ready before:

- `MatchPrep` reads, while the loading screen is up, the icons of everything a player may meet (abilities, effects,
  packs, items), what a character's rig puts on the body (the walker's turrets) and the ship's compartment.
- `EffectWarmup` also draws every hero's body with its turrets and its dash trail (`DashTrail.sample`; the first
  dash of a match cost half a second without it), the pieces a telegraph is made of
  (`BossView.sample`), the ship's compartment (`ShipBayView.sample`) and each mod effect, and keeps their materials for
  the match: a built-in material's shader and pipelines go with the last material that uses them.
- The animation of an enemy that comes up mid-match (another planet's boss) is unpacked on a worker thread
  (`EnemyView`); the boss is drawn once it is there.

`tools/tests/first_times.sh` measures it: a match with a real renderer (without a window, `--embedded`) against its own
server, with a shader cache that has seen nothing, through every first in turn, and a table of the longest frame of
each, what was read on the main thread and how many pipelines were built (`--again` does things twice, so that what a
thing costs anyway is told from what its first time costs; `--long-ticks=MS` makes the server name its long ticks).
`tools/tests/boss_no_reads.gd` fails if a boss brings a read from disk on the main thread, on any of the three
planets.

What it gave (M5 Max under other work, load 20 to 100; the longest frame, milliseconds):

| First time | without the above | with it |
|---|---:|---:|
| the mage appears | 2248 | 17 |
| the drowned keeper lands on his planet | 951 | 24 |
| his blows at 30 % and 62 % of health | 766, 625 | 70, 38 |
| aboard the ship after the escape | 562 | 44 |

The third planet (`--only=city`: its watchtowers, its windows, the Guardian with every attack cast twice) builds no
pipeline and reads nothing on the main thread. Frames of 33 to 90 ms turn up in it under such load, in a second cast as
often as in a first.

- A built-in material's shader is written as the material is assigned, not only as it is drawn: an emitter that makes
  its `ParticleProcessMaterial` anew each time pays some milliseconds unless one of the same settings is held
  (`GhostGas`). The server's ticks for the Guardian stay under 3 ms of work (each tick's best of several runs,
so that a process put aside by the system is not counted).

## What a fight makes

A node, a material or a mesh made anew for every hit adds up in chaos, and the counts of them do not depend on how
busy the machine is. `tools/tests/fight_churn.gd` fails if a fight with every card in hand makes more per second than
it did when this was written; `tools/tests/perf/card_churn.gd` lists what each pack and each card (`--cards`) makes.

Per second of the run with every card, three stacks of each: about 170 nodes (half of them coins), 50 materials and
20 meshes (62 before the splashes, drops, coins and gas took their meshes from one place). Each bolt and splash still
makes its own node and material: 0.03 to 0.12 ms apiece, so they are not pooled.

## What the host uploads

With 300 enemies, bots playing, UDP/IP headers added by hand (about 2 KB/s a client):

| Players (the host's own included) | To each | Upload |
|---|---|---|
| 4 | 34 KB/s | about 1.2 Mbit/s |
| 8 | 47 KB/s | about 3.2 Mbit/s |
| 16 | 80 KB/s | about 10 Mbit/s |

The host's own client is reached over localhost, so a real upload is one client less than the row says.

The rows above are with bots that hold few cards. **With full hands** (`CARDS=60 tools/tests/wire.sh`) the player records
were the largest part, more than half; they now go as packed bytes (`PlayerFeed.pack_both`, protocol 17), every value as
it was:

| 60 cards each, KB/s to each client | before | after |
|---|---|---|
| 4 players, 300 enemies | 31 | 26 |
| 8 players, 500 enemies | 58 | 45 |

It costs the server about 0.4 ms a snapshot with 8 players, and a client about as much to unpack on average (measured on
a loaded machine).

**Nothing is culled by distance** beyond what enemies already had (far ones are told of less often, within a fixed
budget). The only events that could be dropped for a far client without anything popping in are damage numbers and hit
flashes, 3-8 KB/s before compression, and only while the party is split. Projectiles fly into view from outside it.

With 16 players and 500 enemies the events are about 45 KB/s a client before compression (effects 15, damage 13, kills
5), nearly all from within 100 m, and the whole map is in view (the fog ends 1.5-1.7 km out). Culling by distance
would change what players see, so it is not built: how far a player should see is the owner's call.

## A soak of hours

`tools/playtest/soak.py OUT --minutes 180` starts a dedicated server and up to eight bot clients over the network and
keeps runs going one after another. The server has a director beside it (`soak_director.gd`) that hands the bots keys
and pushes the run on when they are stuck: both planets, both bosses, the way off and the ship, all three heroes, the
packs, difficulties and modifiers, 1, 4 and 8 players, players who join, leave and are lost mid-run, and once a
restart of the server on a saved run. `OUT/summary.md` has the script errors, the director's findings (a run stuck on
a stage), memory and object counts over time, and the tick's mean, 99th percentile and worst with what the worst did.
The exit code is 1 on any script error or finding. Run it from a copy of the project if the sources may change under it.

The bots are weak: the director kills what they cannot and moves them on, so it says nothing about balance.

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
