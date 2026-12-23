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
| `tools/tests/perf.sh level [enemies] [stages]` | a change of level: how long each part takes and the longest frame |
| `tools/tests/perf.sh levelhash [seeds]` | checksums of the worlds made of some seeds, to prove a change did not alter them |
| `tools/tests/perf.sh render` | draw calls, triangles, materials and lights in front of a camera on both planets |
| `tools/tests/perf.sh overload [enemies] [ms]` | what gives way when the server falls behind, and whether it returns |
| `tools/tests/wire.sh [players]` | what the host uploads with that many players |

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

Not now.

- The step takes 2 ms at 300 enemies and 3.8 ms at 600, 30 times a second: 6-12% of one core here, perhaps 2-3 times
  that on an i5-8400 (estimate), and the server is a process of its own on another core.
- Compiled code might run it 5-15 times faster (an assumption: nothing was built to try it), saving 2-3 ms per enemy
  tick on this machine. It would save nothing on the client, where the larger cost is.
- It costs a second language, a build for every system and processor the game ships on, and a border that the hooks
  inside the step would have to cross for mods to keep working.

Look again if the target grows to 1000 enemies or more, or if the server's tick on a real weak host averages near the
12 ms at which it starts to ease off. The overlay and `--perf` show that.
