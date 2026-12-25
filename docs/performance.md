# Performance

Targets: 300 and more enemies, 30 enemy ticks a second, 60 FPS on an i5-8400 with a GTX 1050 Ti or an Apple M1,
144 FPS on mid hardware, 8 to 16 players hosted from a home connection.

All figures below were measured on an Apple M5 Max (18 cores) without a window, with the editor binary (a debug
build) and other work running on the machine. **No frame rate has been measured**, and the graphics card's time only
on that machine ([the graphics card's frame](#the-graphics-cards-frame)): run `tools/fps.sh` on the hardware asked
about.

## How to measure

| Command | What it says |
|---|---|
| `tools/fps.sh [enemies] [seconds]` | the real frame rate: a game window that plays by itself in a crowd (300, 60 s), on your settings and screen; written to `user://fps_report.txt` |
| F3 in a match, or `--stats` | FPS, frame, physics tick, ping, traffic, enemies, draw calls, triangles, video memory (mods add lines: `client.stats`) |
| `tools/tests/bench.sh` | the server's tick with 300 enemies and two bots; fails over its limit (CI) |
| `tools/tests/perf.sh server [enemies] [ticks] [players]` | where an enemy tick goes, bytes to each client, a checksum of the state (`--coast=1`, `--items=N`, `--kinds=1` when run by hand; `--cores=N` after the players: on so many cores) |
| `tools/tests/perf.sh client [enemies] [frames]` | CPU time of the client's scripts per frame |
| `tools/tests/perf.sh horde [last size] [players]` | the server's tick with a growing pack of spiders (to 10,000) after running players: a CSV row per size, the best of `RUNS=3` runs; `--picture=PATH` draws the pack from above, `--load=3` runs it as an overloaded server does |
| `tools/tests/perf.sh horde_client [enemies] [frames]` | CPU time of the client's scripts per frame with such a pack |
| `tools/tests/perf.sh shots [enemies] [options]` | a fight with a crowd that shoots (1,000 wisps), on a client that draws with no window and its own server: the frame, the graphics card, each view's own time, each part of the picture taken out by turns; `WIDTH`, `HEIGHT`, `PROJECT=dir` for an older copy ([a crowd that shoots](#a-crowd-that-shoots)) |
| `tools/tests/perf.sh level [enemies] [stages]` | a change of level: how long each part takes and the longest frame |
| `tools/tests/perf.sh levelhash [seeds]` | checksums of the worlds made of some seeds, to prove a change did not alter them |
| `tools/tests/perf.sh render` | draw calls, triangles, materials and lights in front of a camera on both planets |
| `tools/views/cost.sh --mode=scan\|parts\|presets\|steps` | the graphics card's ms, draw calls and triangles of the fixed views, drawn with no window; `parts` takes one thing at a time out of the frame |
| `tools/views/match.sh [enemies] [frames]` | what each script of a real match costs the processor, and the frame with and without the interface |
| `tools/views/cost_ab.sh 1080\|1440\|match\|steps\|counts [ref]` | the game now against an older copy of it, by turns |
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

## More cores

The server plays a match on one core. Once its ticks grow longer than 4 ms on average it takes more by itself
(`ServerCores`), as many as help on that machine, up to 8 and all but one of what there is; it gives them back when the
ticks are short again. `"cores"` in `server.cfg` or `--cores=N` limits that, 1 keeps it on one. Its log says each change:
`[server] the tick's work is on 4 of 18 cores`.

They are threads of the same process. A process more would be the whole game in memory once more (some 360 MB) and would
need the match sent to it every tick.

Shared among them is work that reads the match and does sums:

- the enemies' movement (`EnemyMover`), the greater part of their step: out of each other, along walls and up them, over
  backs, through the air;
- what the enemies decide (`EnemyThinker`): whom to go for, which way, whether the straight way there is open, whether to
  strike or shoot, what the swarm's mind says, and the cheap step of a horde;
- which square of the neighbour grid each stands in (`EnemyPlacer`);
- the enemies' records and the packets of every client (`EnemyReplicator`), and the players' records;
- the ways of the projectiles (`ProjectileAhead`): most of them meet nothing in a tick. Those that may meet something fly
  the usual way, one after another.

**The enemies think first and act after that.** A step has two passes. In the first all think at once, each on what the
match was when the step began: an enemy reads the others and writes only what is its own, and notes what it wants to do to
others (`EnemyThinker.Thoughts.todo`). In the second the server's main thread goes through those notes in the order of the
enemies and does what they say (`EnemyWorld._act`): blows and shots, telegraphed attacks and abilities, effects that do
damage or run out, behaviours that may do anything, new moods and targets. Every hook runs there and every die is thrown
there, in one order, so nothing of it depends on the number of cores. An enemy that another has killed in the meantime
does nothing any more; whatever else others do in a step it takes into account in the next, 1/30 s later.

What stays on one core is that second pass and the behaviours that do not keep to themselves: those of bosses, of the
stronghold's guardians, and of mods that do not say `behavior_apart` ([modding.md](modding.md#enemy-behaviour)). The
behaviours of the natives' army and of the coast's fauna are asked in the first pass, but for the one that throws dice.

Enemies that move at the same time cannot go by where the others have just got to, as they did when they moved one by one.
All at once, a crowd sinks into itself: two step into the same gap. So a share moves in four turns (`EnemyMover.TURNS`),
each by where the turns before got to, and within a turn each goes by where the others are heading. Of the touching pairs
in a mixed crowd pressing on a player so many are too deep in each other (over twice the "enemy_overlap" rule):

| Enemies | One by one, before | Four turns | All at once |
|---:|---:|---:|---:|
| 36 | 5.4% | 6.6% | 9.1% |
| 120 | 31.4% | 32.1% | 37.6% |

They attack as often. A horde of 2,000 spiders is as before (contact, heap, sunk), one of 10,000 has about a tenth more of
them within 8 m of its player. It is done in this way on one core as well, or the match would depend on how many
there are.

A server tick, ms (`perf.sh server`, the median tick, the best of two or three runs by turns, M5 Max, 25 December 2026).
"Before" is the version that did everything for one enemy after another, on one core; "movement only" shared out how they
move, not what they decide, on four:

| Enemies | Players | Before | Movement only, 4 cores | Now, 1 core | Now, 4 cores | Now, 8 cores | The enemies' step, before → 4 cores |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 300 | 2 | 3.7 | 3.2 | 3.9 | 2.8 | | 2.6 → 2.0 |
| 600 | 8 | 8.1 | 5.6 | 7.9 | 4.6 | | 4.9 → 2.8 |
| 1,000 | 16 | 16.8 | 9.2 | 15.7 | 7.7 | 7.9 | 8.5 → 4.1 |
| 2,500 | 10 | 45.0 | 20.5 | 38.6 | 15.8 | 15.7 | 30.7 → 9.7 |

A horde after one player, the same way (`perf.sh horde`, one run each):

| Enemies | Movement only, 4 cores | Now, 1 core | Now, 4 cores |
|---:|---:|---:|---:|
| 2,000 | 5.1 | 5.4 | 3.9 |
| 5,000 | 9.1 | 11.6 | 6.0 |
| 10,000 | 18.5 | 25.4 | 11.8 |

So a big match takes well under half the time on four cores, and 8 are no quicker than 4: the threads wait for each other
(below), and the second pass, the path fields and sending take as long as ever.

The state of the match and every packet are the same bytes on any number of cores (the profile's checksum,
`tools/tests/server_cores.gd`).

- **Whether more cores help is tried, not assumed**: for a second, ticks with and without them take turns on the running
  match, and they stay if the shared work gets done at least 10% quicker. First all it may take, then half of them, and so
  on. A machine busy with something else, or a container that shows 16 cores and allows the time of one, so stays on one,
  and it is tried again after 30 seconds. A live server with four bots and 900 enemies went to 8 cores, found 4 as good
  and stayed there. `LoadControl` takes nothing from the match while a trial runs.
- **GDScript threads wait for each other** at every call of the same function and every array read through another object
  (`e.pos[i]`), and at every array put into a variable. The shared code keeps the arrays in members of an object that each
  thread has for itself, and the hottest loops are written out without calls; before that, four cores were hardly quicker
  than one.
- **A copy of an array is made at the next write** (`duplicate()` only shares it), so two threads that write first to an
  array of which somebody keeps a copy lose each other's writes, or crash. `ServerCores.detach` makes that write before
  they start.
- A mod's code runs on these threads only where it asks for that (`behavior_apart`). With one of the shared methods
  patched (`ServerCores.SHARED`) the server stays on one core.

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
- The enemy step, the bulk of a server's tick, took one physics tick in two, with the players' packets on top. The
  enemies now step in two shares by slot, a tick apart (`EnemyWorld.step(dt, share)`): each still gets its 30 steps a
  second of the same length, and no tick steps them all. **The table below does not have this**: the machine was too
  loaded to time it (`perf.sh spikes` on a quiet one will).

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
  0.25 ms a kill); a mod or a wide enough blow can do the same. Most of such a tick is the items' hooks on each hit and
  kill (hits that set off more hits, such as shrapnel, the most): they decide who else dies, so they are not put off.
  What a kill sets off already waits its turn (12 kills a tick, `ItemTriggers.KILLS_PER_TICK`).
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
- the rest take a cheap step every up to sixth step (`EnemyThinker.creep`): straight on or along the path field,
  over plain ground only, kept off cells that are full (one or two bodies a square metre), pushed out of the few
  neighbours it looks at. No climbing, no search for bodies. At a wall, a step or a box it takes the full step instead.

The order comes from positions and counts only, so the same seed gives the same horde. Whatever happens to one (a
hit, a push, fire, a hold, a toss) wakes it at once and it takes the full step while that lasts.

Below `horde_live` the same cheap step is taken by the members of a swarm with one mind, see [Swarm minds](#swarm-minds).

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
  server and plays its stride and its plain attacks, by the same sum as the script path, so it looks the same. Whatever
  else happens to it (a hit, a shove, a telegraphed attack, an effect close by, an appearance, a mod's look, a place
  between the camera and the hero) brings it back to the script path for as long as it shows, in the middle of an
  attack too. Elites, chargers, types drawn by a mod's scene and allies stay there, as do all of them while the ground moves under them (a level with movers);
- what asks for the enemies near a point goes by a grid (`EnemyCells`);
- only those within 30 m of the camera cast shadows: all of them in every shadow cascade cost the graphics card several
  times what drawing them does;
- health bars are of the 200 nearest in the picture, the elites, the allies, the one aimed at and those just struck are
  looked at; the bar of a crowd counts the others about it as well, its health and signs taken to be like theirs;
- beyond 25 m an enemy under an effect keeps its tint but neither pulses nor has flames;
- the minimap counts a square of 4 m with a dozen or more as one point;
- a far enemy heard of seldom is carried on along its last way till the next word of it, so the crowd flows; one that
  turned meanwhile swings over to where it is.

### A crowd that shoots

A thousand wisps launch and land about 450 fireballs a second, all at one player. `perf.sh shots 1000`, 25 December
2026, M5 Max, 3456x2160, 380 of them in the picture, the server on the same machine; three runs of each version by
turns while other work went on, so the two pairs that ran under a like load are given:

| ms, middle of the frames | Before | After | Before, busier | After, busier |
|---|---:|---:|---:|---:|
| Frame | 16.9 | 12.2 | 24.9 | 16.7 |
| Graphics card | 16.6 | 12.0 | 13.7 | 12.2 |
| Enemy view | 3.9 | 0.8 | 7.2 | 1.4 |
| Projectile view | 0.88 | 0.07 | 1.69 | 0.15 |
| Interface | 1.4 | 1.3 | 2.6 | 2.2 |

Single long frames still come on a busy machine (48 and 141 ms at worst in two of the three runs, 18 in the third). What
was done, besides letting the horde's view draw flyers and attacks:

- `ShotFlights`: a shot of light (a ball that glows, with no trail and no view of its own) is written once, when it is
  launched, and flown by the graphics card by the same sum as the server's (`shot_flight.gdshader`). The script looks at
  each about ten times a second: whether it ran into something or is over. Solid shots, those on their way back and
  those with a trail or a view are moved by hand every frame, and so are all of them while a mod handles
  `projectile.draw`.
- A shot fades within 3 m of the camera and is gone at 1.2 m. Those that come from behind the player fly through it, and
  each covered the whole screen with a layer to blend.
- Hits and bursts in one place leave one mark on the ground, which glows anew (`GroundTracks.SPOT`). They lay in a pile
  before, up to 192 over each other under the player's feet: the dearest thing on the screen after the ground itself.
- Of the hits on the player himself ten at once and 24 a second are drawn (`EffectLoad.roll_hit`, only while "reduce
  effects in chaos" is on). The rest could not be told apart, and hid him.
- The screen's refresh rate is asked once and again when the window moves (`Graphics.refresh_rate`), not twice a frame:
  on macOS the system answers from another process, mostly in 40 us and now and then in 40 ms.
- The prices over the objects of the map are looked at every frame within 40 m, further off by turns.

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

## Swarm minds

Eight or more of a swarming kind near each other have one mind (`SwarmMind`, [modding](modding.md#swarm-minds)): one
prey, one question of the path field and one decision for all of them. A member beyond 4 m of its player takes the cheap
step of a horde instead of the full one (no body physics against its neighbours, one step in two beyond 9 m) and thinks
of its way five times a second. `LoadControl`'s first level now only widens this: plain melee kinds join, the cheap step
starts nearer and comes less often; spawns are cut from the second level on, as before.

Before and after (`perf.sh server`, 2 players, 1800 ticks, three alternating runs each, medians, M-series Mac with other
work running). The tick in ms: mean / median / 99th percentile.

| Enemies | Before | After |
|---|---|---|
| 300, the usual mix | 3.74 / 3.72 / 4.69 | 3.83 / 3.82 / 4.47 |
| 500, the usual mix | 6.50 / 6.52 / 7.57 | 6.33 / 6.31 / 7.52 |
| 500, the first cut of spawns under load | 7.33 / 7.27 / 9.17 | 6.88 / 6.85 / 8.36 |
| 500, the hardest level of load | 7.19 / 7.20 / 8.83 | 6.68 / 6.64 / 8.47 |
| 300, spiders only (the same code, `enemy_flock_from` 0 and 8, 900 ticks) | 4.72 / 4.75 / 6.02 | 3.89 / 3.89 / 5.60 |

The live server with two bots (`bench.sh`, median of the sampled ticks, `ENEMIES=300` six alternating runs, 500 three):
300: 4.32 ms before, 4.13 after (single runs 2.9-4.9, no difference to speak of); 500: 5.75 before, 4.49 after.

A horde (`RUNS=3 perf.sh horde 2000 1`) is as before or a little cheaper: 2.95 and 2.55 ms at 500 spiders, 8.09 and 7.96
at 2,000. Above `horde_live` alive the horde's own ranks are in charge and no swarm minds are made of its members.

- At 300 of the usual mix there is nothing to gain (0.1 ms dearer): only the pack animals swarm, and most of the mix is
  not them. The gain is where they are many.
- The rows under load and of spiders only were taken on a busier machine, before the last two changes to how members
  steer and bite; compare them within the row.
- To each client: snapshots 26,850 B/s either way; events 17,991 and 18,357 B/s at 300, 25,432 and 25,343 at 500. Nothing
  new is sent.

In the bot's runs (`tools/playtest`, one spearman, one planet of 8 minutes, the same 80 seeds before and after) a swarm
is no harder than a crowd of singles: blows taken 45.4 and 44.3 a minute (standard error of the difference 2.5), spider
strikes 11.9 and 13.8 (1.5), seconds to kill an enemy 6.8 and 6.8, kills 26.4 and 26.3 a minute, runs ended by death
68% and 55% (8). A flock keeps up with whoever runs from it, so members give way between bites, and bite less often in
a wave after a player on the move (`enemy_flock_bite`) than an enemy on its own; without both, spider strikes were up by
40%. Against one who stands they bite as singles do.

**Bodies are not merged** (one tougher body in place of several) even under the heaviest load. A far member already
costs little more than half of what a single enemy costs (6.6 against 11 µs a step); what merging would save besides is
paid for by enemies vanishing and others growing tougher before the player's eyes, and by drops and kill counts that no
longer match what was seen. Cutting spawns stays the last resort.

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

- **One worker thread stays free.** A file read on a loader thread brings materials, and that thread stands still
  until other worker threads have compiled their shaders. With a file on every thread nobody is left to do it: the
  game hung while joining, every time on two threads and every second time on four. Files are asked for through
  `FileLoads`, never of `ResourceLoader` directly; `tools/tests/join_threads.sh` joins with few threads.
- **Cores.** A client and its local server build the same level at once. Each takes `LoadBudget.workers()` threads,
  half the cores but one (a dedicated server takes all). GDScript on many threads mostly waits for its own locks, so
  half as many are no slower.
- **One call that is too long** is cut where the data is cut: the hero's mesh goes a surface at a time (`MatchPrep`
  calls a job again that returns `false`), the enemy view a type at a time, the scatter a mesh at a time and its
  grass map some rows at a time.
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
  that. The cache is kept in `user://shader_cache`, so it is paid once. Godot's shader baker takes a part of it
  away in an exported game ([building.md](building.md#shader-baker)). What is left is said, not hidden: until a
  loading has been seen through by this version with this renderer and card (`user://first_loadings.txt`), the line
  under the plan says that this is the first start.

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

What the work of 24 December gave (M5 Max under other work, load 28 to 44, two busy loops beside it; drawn, 1920x1080;
the longest frame, milliseconds):

| Loading | before | after |
|---|---:|---:|
| the first start, empty shader cache | 635 | 516 |
| the first start | 646 | 151 |
| the next planet | 263 | 99 |
| through the ship | 260 | 172 |
| back to the run | 236 | 65 |
| a saved run continued | 326 | 49 |

The aim of 33 ms a frame (60 ms on a full machine) is not reached: single long frames stay.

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

**Events** (hits, kills, effects) go as packed bytes too (`EventPack`, protocol 18): every value and type comes out as
it went in, so `client.event` hears no difference. In a recorded fight of 8 players with full hands and 500 enemies they
take 20.5 → 16.9 KB/s to each client on the wire (41.9 → 26.7 before compression).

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

## The graphics card's frame

The part costs below were measured on 24 December 2026 (M5 Max, 1920x1080, "high", clear weather, the game as it was
before the changes of this section) with `cost.sh --mode=parts`: each part is taken out and put back three times. The
machine was rendering other things too, so **a figure is good to about ±1.5 ms**, and one that shows in one column only
is noise. "~0": the three turns did not agree that taking it out saves time. "Dearest" and "quiet" are the views a
scan found so; "fight" is the dearest with 300 enemies and four heroes.

| Taken out, ms saved | P1 quiet | P1 dearest | P1 fight | Coast quiet | Coast dearest | Coast fight |
|---|---:|---:|---:|---:|---:|---:|
| whole frame | 5.0 | 7.2 | 6.8 | 5.0 | 5.9 | 6.6 |
| the terrain's textures (flat colour instead) | 1.0 | 4.6 | 1.1 | ~0 | 2.9 | 2.8 |
| the terrain | 0.6 | 2.4 | 1.6 | 1.1 | 2.3 | 2.0 |
| ambient occlusion | ~0 | 2.6 | 0.7 | 0.7 | 1.5 | 1.3 |
| 4x MSAA (off) | 1.1 | 2.5 | 1.7 | ~0 | 1.1 | 0.9 |
| grass | ~0 | 1.2 | 1.9 | 0.4 | ~0 | 2.4 |
| the grass shader (flat colour instead) | ~0 | 2.5 | 0.7 | ~0 | 2.3 | 1.4 |
| anisotropic filtering 4x instead of 8x | ~0 | 0.5 | ~0 | ~0 | 0.6 | 1.6 |
| volumetric mist | 2.6 | ~0 | 0.2 | ~0 | 0.3 | ~0 |
| sun shadows | ~0 | ~0 | 0.8 | ~0 | 0.4 | ~0 |
| water | ~0 | ~0 | 0.9 | ~0 | ~0 | 0.5 |
| outlines | 0.7 | ~0 | 0.7 | ~0 | ~0 | ~0 |

The sky's shader, scatter, far scenery, the border fog, bloom, the colour grade, rain, the enemies and the heroes
saved under 0.7 ms wherever anything showed; structures 1.7 ms in one column only.

In short: the ground under the grass is the dearest thing on screen, then what is done for every pixel (occlusion,
antialiasing) and the grass. 300 enemies cost the processor far more than the graphics card.

### What was made cheaper

| Change | Picture | What it saves |
|---|---|---|
| The near grass is cut into 10 m tiles, shown only while their blades can be in reach (16 m) | the same, pixel for pixel | triangles of a view -12% on average and up to -28% (1.84 to 1.62 M); 25 more draw calls |
| The border fog reads no noise for steps that are clear anyway | the same | two texture reads a step, over most of the sky inside the map |
| Low and medium end the ground's second texture sample at 13 and 34 m instead of 55 | low and medium only | half of the ground's texture reads further out |
| Low and medium: dynamic resolution (below) | | holds the frame rate on a weak card |
| A smaller 3D picture is brought up by MetalFX or FSR 1 instead of bilinear | sharper | costs a little, not measured |
| The low preset keeps the ink outlines | enemies and shots read | draw calls only (about +15, +34 in a fight) |

"The same" was checked on the 30 fixed views of the two planets (`tools/views/shoot.sh`): before and after differ
no more than two runs of the old game do (mean difference under 0.03 of 255). The sky at half resolution was tried and
taken back: Godot lays the fog on both passes, and the sky came out washed out.

Counts of the "high" preset (no window needed, `cost_ab.sh counts`), mean of the 30 views, before the merge with the
new ground of the plains:

| | before | after |
|---|---:|---:|
| Draw calls | 411 | 436 |
| Shadow draws | 119 | 119 |
| Triangles | 1.84 M | 1.62 M |
| Shadow triangles | 0.16 M | 0.16 M |
| Scene tree nodes | 4490 | 5010 |

On the processor, telling the layers of grass in range takes 0.44 ms once per half a metre the player moves (before:
0.12 ms every frame): about the same on average, nothing while standing.

**Not measured**: the gain of these changes in milliseconds. The machine was too busy for a comparison of old and new
(load over 200 on 18 cores); `tools/views/cost_ab.sh 1080`, `1440`, `match` and `steps` do it on a quiet one. The
aim of a "high" preset 30% cheaper with no visible difference is very unlikely to be met by these: the dear parts are
the ground's textures, occlusion and antialiasing, and each shows if turned down. Whether "low" is a third of "high"
is not proven either.

### Dynamic resolution

"Adjust resolution to hold the frame rate" (graphics; on in low and medium, off in high) and "Frame rate to hold"
(60). Half a second of frames is judged at a time: two that miss with a busy card step the 3D scale down (0.86, 0.75,
0.67, 0.6, never lower), four seconds with time to spare step it back, and a step up that did not fit is not tried
again for two minutes. The interface is always drawn at the window's size. `src/client/dynamic_resolution.gd`,
`tools/tests/dynamic_resolution.gd`. With MetalFX, over 24 steps on a loaded machine (`cost_ab.sh steps`) the
middle longest frame after a step was 19 ms against 18.5 ms with no step: no sign of a hitch, to be confirmed on a
quiet machine and with FSR.

### The preset at the first start

A machine with no settings file starts on the preset that suits its graphics adapter (`src/client/machine_preset.gd`):
a processor's own or virtual adapter and the Compatibility renderer "low", a known fast card "high", known weak ones
"low", Apple chips "high" from Pro up and "medium" below, an unknown integrated one "low" and anything else "medium".
Nothing is timed at the start; dynamic resolution does that in play. A settings file is never changed by this.

## What stays slow, and what is unproven

- A match still takes 2.2 s to load, and a change of level 1.7 s behind the loading screen.
- In a real match with 300 enemies (`match.sh`, a loaded machine) the scripts took 15 ms a frame: the enemy view 6.4,
  the interface 3.2, the players 1.5, the world 2.2, the minimap 0.4.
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
