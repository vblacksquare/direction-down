# Measuring the balance with playtest bots

`tools/playtest/` plays the game without anybody at the keyboard: a server with its world, and bots that send the
same input frames a client sends. Many runs, faster than real time, give medians to tune the numbers by.

Everything here runs without a window. Give every Godot process a `HOME` of its own, or a run can overwrite your
`user://` settings and saves (`matrix.py` and `prove.py` do this themselves).

## One run

```bash
HOME=/tmp/playtest-home godot --headless --fixed-fps 60 --path . --script res://tools/playtest/play.gd -- --seed=1 --team=navij --out=/tmp/run.jsonl
```

| Argument | Default | What it does |
|---|---|---|
| `--seed=N` | 1 | The level, the director and the bots' own choices |
| `--team=a,b,...` | navij | One bot per character named |
| `--skill=weak\|middling\|good` or `0`..`1` | middling | Reaction, aim, dodging (`SKILLS` in `bot.gd`); a number is between them: 0 weak, 0.5 middling, 1 good |
| `--reaction=S`, `--aim=DEG` | by skill | The reaction time and the aim error alone |
| `--difficulty=ID` | normal | calm, normal, hard, merciless, suffering, or a mod's |
| `--modifiers=a,b` | none | Run modifiers |
| `--planets=N`, `--minutes=M` | 5, 60 | Where the run is cut off: a journey has no end of its own |
| `--planet-minutes=M` | 25 | One planet longer than this breaks the run off as `stuck` |
| `--give=card:n,...` | none | Cards every hero starts with |
| `--rules=id:value,...`, `--dials=id:value,...` | none | Try other numbers without touching the game |
| `--more=group:count` | none | Another number of a map object group's members (`chest:72`) |
| `--trace` | off | Says every 10 s what each bot goes for and shoots at |

A run ends as `dead` (all fell), `home` (they flew home), `cap` or `time` (cut off), `stuck` (nothing moved or died
for four minutes, one planet took too long, or the flight did not end) or `broken` (a bot is under the ground or past
the fog). The last two are a fault of the game, the bot or the map: the record says why, the log shows where the bots
were in the seconds before.

## Whole journeys

```bash
python3 tools/playtest/journeys.py /tmp/journeys --players 1 2 4 --skills middling good --seeds 1-12 --jobs 2
```

One command for a batch of journeys and one report of it (`report.md` in the folder). The heroes go round with the
seed. A run that prints nothing for two minutes or runs longer than twenty is killed and listed as hung, script errors
are counted, and the exit code is 1 if anything hung, got stuck or erred. Records already there are kept;
`--report` only writes the report again. Arguments after `--` go to every run, so an A/B is the same command into
another folder with `--rules`, `--dials`, `--more` or `--mod-dev=a test mod's folder`.

## Many runs

```bash
python3 tools/playtest/matrix.py /tmp/matrix --jobs 4
```

The experiments are listed in `experiments()` in `matrix.py`: each character alone, weak and good players, the
difficulties, groups of two and four, every modifier. `--set solo_ group_` plays only the experiments whose names
start so, `--seeds N` changes how many seeds each gets, and arguments after `--` go to every run. Records already
there are kept, so a stopped matrix goes on where it left off; delete the folder after changing any number.

While it runs, `matrix.py` keeps an `override.cfg` in the project that gives the engine two worker threads: the
spare ones spin and take cores without doing anything for a server with no window.

## Reading them

```bash
python3 tools/playtest/report.py /tmp/matrix --table runs
python3 tools/playtest/report.py /tmp/matrix --table stages minutes --set solo_ --merge
```

| Table | What is in it |
|---|---|
| `runs` | How runs end, how long they last, planets cleared, what kills |
| `stages` | Per planet: how many pass it, minutes, when the boss is called, how long the fight is, damage taken |
| `minutes` | Minute by minute: difficulty, health, cards, gold held, enemies alive, time to kill, damage |
| `sources` | Damage dealt and taken by source, time to kill by enemy |
| `cards` | Every card: who holds it, how many, its share of the damage; the packs |
| `objects` | Chests, terminal, exchanger, altars and camps used per planet; gold earned and spent |

`--set PREFIX` keeps the experiments that start so; `--merge` puts them into one group.

A record is one line of JSON (`recorder.gd`): `minutes`, `stages`, `deaths`, `dealt` and `taken` by source,
`objects`, `camps`, `heroes` with their cards, `ttk` by enemy, `abilities` used, `revives`.

## Weighing single cards

```bash
python3 tools/playtest/cards.py /tmp/cards --from /tmp/matrix
python3 tools/playtest/cards.py /tmp/cards --table
```

Each card that turns up in the records is played with three copies from the start, on the same seeds as a run
without it: seven minutes of the first planet. The table says how many times the damage, kills, time to kill and
damage taken are of the run without it, and how much damage a second was the card's own, as the end screen credits it.
The ratios wander by a third between two runs of one seed with a card that does nothing (the fight goes another way
from the first shot), so they need many seeds; the card's own damage settles after two. `--cards a,b+c` names cards (or pairs) instead, `--pairs a+b,c+d` adds pairs
to the cards of the records.

In an ordinary run the enemies that come are what limits the damage, so a strong card shows little in it. For a bench
of damage make them tough and soft-handed: `--extra="--dials=enemy_health:4,enemy_damage:0.3"` (`--extra` is added to
every run).

## The same run twice

`--fixed-fps 60` makes each frame one tick of the match and waits for no clock, and the server's load shedding is
switched off for bot runs. Check it after touching anything that could read the wall clock:

```bash
python3 tools/playtest/prove.py /tmp/prove
```

It plays one seed twice sped up and once in real time (five minutes) and compares the records.

## What the bot can and cannot tell you

It only knows what a player sees: enemies as they stood its reaction time ago, aimed at only in view or close by;
the announced attacks and shots it has had time to notice; the chests it has been near; its own HUD. It keeps its
range by weapon, strafes, jumps and dashes out of danger, breaks away when badly hurt, uses its abilities, takes
cards, buys from chests, terminals, exchangers and altars, clears camps, revives, climbs from the tide, calls the
boss after some minutes on a planet, evacuates and flies on. A flying hero holds a height and comes down for what
lies on the ground, Hex leaps out of a tight spot, and in the ship between two planets a bot walks onto the
hatch.

It is not a person:

- It does not learn a map or an enemy, build a plan around its cards, or use height, cover and ledges on purpose.
- It takes what it is offered: it never passes a card by, and picks from a terminal by rarity alone.
- A group of bots follows the lowest peer and does not call out, split targets or cover a reviver.

So trust comparisons (character against character, number before against number after, over many seeds) more than
absolute values such as "the median run lasts N minutes". A person who has learned the game will do better than
`good`. When the bot's rules change, old records no longer compare with new ones.

Players can die both in the game started from the menu and in bot runs: neither runs with `--invulnerable`.

## Camps

What only camps give is their caches and their payout; their guards' kill gold comes on top. A level of the first
planet has two nests and one outpost. Solo at difficulty 1, without the reinforcements the cores call:

| Camp | Guards | Gold: payout, cache, core, guards | Cards from its cache, per hero |
|---|---|---|---|
| Nest | 8 and the clutch | 30 + 10 + 25 + 50 = 115 | 1 (small) |
| Outpost | 6 and the beacon | 70 + 20 + 35 + 78 = 203 | 1 (large) |

| Per level | Guards standing | Gold | Cards per hero |
|---|---|---|---|
| Three nests, two outposts (until December 2026) | 41 | 751 | 5 |
| Two nests, one outpost | 25 | 433 | 3 |

The rewards of one camp were not raised to make up for it: a level gives a hero who clears every camp two cards and
about 320 gold less (at difficulty 1) than it did. The tables of the first pass below were played with five camps.
On the Ashen Coast the nests went from three to two as well. To put it back: `Content.camps["nest"].count`, the
camp's `gold`, or the dial `camp_count_scale`.

## For mods

The bot goes by definitions, so a mod's content is played without changes: weapons by their class
(`DISTANCE` and `_fight` in `bot.gd`), abilities by their fields (`zone`, `hold`, `reach`, `movement`), map objects by
their group, price and choices, difficulties and modifiers by id. A new kind of weapon needs a row in `DISTANCE` and,
if it is not "press when on target", a branch in `_fight`.

The test is `tools/tests/playtest_bot.gd`. The simple bot of the client (`--bot`, `--autoplay` in `player.gd`) is
another thing: tests and benchmarks use it, and it was left as it was.

## First pass, December 2026

Middling bots on the code of `integration/night-december-23` at 19a6609, before its second round (the second boss,
the weight of blows, unlocks). Compare with these after a change; play them again after the merge.

| Solo, normal | Planet 1 passed | 3 planets passed | Runs |
|---|---|---|---|
| Spearman | 68% | 62% | 16 |
| Cyborg | 93% | 87% | 16 |
| Archer | 75% | 37% | 16 |

| Planet | Difficulty at start | Damage taken a minute | Boss fight, s |
|---|---|---|---|
| 1 | 1.00 | 47 | 38 |
| 2 | 2.65 | 39 | 18 |
| 3 | 5.12 | 15 | 11 |
| 4 | 8.09 | 7 | 8 |

| Team (16 runs of each group size, 48 solo) | Planet 1 passed | Planet 2 passed | Cards a hero at minute 4 |
|---|---|---|---|
| Solo | 79% | 62% | 14.0 |
| 2 | 25% | 12% | 8.0 |
| 4 | 12% | 0% | 4.6 |

A group gets fewer cards each because a kill's gold is split, the map has the same 36 chests for any number of
players, and prices follow a difficulty that grows faster with every player.

Tried with dials and rules, 16 runs of each group size (`--dials`, `--rules`, `--more`), planet 1 / planet 2 passed:

| Change for a group | 2 players | 4 players |
|---|---|---|
| `director_rate_per_player` 0.25, `difficulty_per_player` 0.15 | 50% / 37% | 87% / 31% |
| The same two at 0.3 and 0.15, a kill's gold +50% per further player, chests +25% per further player | 68% / 56% | 93% / 81% |

## Eight more cards in every pack, December 2026

`cards.py` on `feature/bigger-packs`, the spearman, one copy, four minutes, two seeds, the enemies hitting at 0.3. Tough:
`enemy_health:4`; ordinary: their own health. The hero without a card deals 24 to 77 a second on the tough bench and 21
to 25 on the ordinary one. In brackets: before it was changed.

| Legendary, new | Tough | Ordinary | Legendary, older | Tough | Ordinary |
|---|---|---|---|---|---|
| Loyal Drone | 45 (60) | 18 (21) | Hungry Moons | 79 | 19 |
| Mother of Rockets | 40 (70) | 13 | Behemoth Barrel | 41 | |
| Slow Star | 38 | 13 | Open Grave | 39 | |
| Point Defense | 22 (36) | 14 | Storm Ring | 33 | |
| Mad Censer | 21 | | Doomsday Clock | 32 | 7 |
| Ferryman's Chain | 20 (8) | 10 | Catalyst | 31 | |
| Orbital Lens | 19 | 3 | Swarm | 29 | |
| Coin Storm | 14 | | Three Knives | 15 | |
| Shared Agony | 13 | 3 | Funeral Bell | 3 | 4 |
| Heart of Winter | 12 (41) | 15 | Storm Heart | 3 | 7 |
| Falling Star | 11 | 3 | | | |
| Afterburner | 7, before +33% | 3 | | | |
| Moon Sickle | 4 | 5 | | | |
| Hungry Skulls | 3 (2) | 7 | | | |

- The last five live by kills, landings, dashes or healing: a bot does little of the last three, and the tough bench has
  few kills. A person will get more out of them.
- The field sentry (green) came down from 14 to 12 damage and the static soles from 60 to 35: with three copies the
  soles alone dealt twice what the hero did.
- Cards with no damage of their own (stats, barriers, vows, the bought traitors) and damage over time do not show here;
  they were set by their numbers next to the older cards of the same rarity.
- `cooldown_pct` stops at -75 now, not -90: Mirror Nerves turns attack speed into recharging, and four times as often is
  plenty.
- A server tick with 300 enemies and four players who hold every card takes 12 to 16 ms where it took 9 to 10 (the same
  machine at the same moment), for half as many cards again.
- Whole journeys (`journeys.py --players 1 2 --skills middling --seeds 1-6 --planets 3 --minutes 25`), 12 on `main` and 12
  with the new cards: 21 planets cleared against 22, six deaths against three, too few runs to call it easier. No script
  error, 60 of the 64 cards turned up, and no new one dealt more than 3% of all the damage.

## Whole journeys, December 2026

`journeys.py`, on `feature/bots-finish-a-run`: 72 journeys, 12 of each group (1, 2 and 4 heroes, `weak` and
`middling`), seeds 1–12, heroes going round with the seed, cut off after 6 planets or 60 minutes, normal difficulty.
None hung and none printed a script error. The faults found on the way (Hex falling through the ground twice
over, bots that could not leave the ship or walked into the fog) are fixed on that branch.

The faster clock does not change a run: `prove.py` played five minutes of three heroes twice sped up and once by the
clock, and the records are the same.

| Group | Planet 1 passed | 3 planets passed | Planets, mean | Minutes, q1 / median / q3 | Deaths a run |
|---|---|---|---|---|---|
| Solo, middling | 83% | 50% | 3.3 | 16 / 34 / 47 | 1.0 |
| Solo, weak | 66% | 41% | 2.5 | 6 / 24 / 58 | 1.0 |
| 2, middling | 83% | 41% | 2.8 | 12 / 15 / 47 | 2.5 |
| 2, weak | 25% | 16% | 0.6 | 4 / 5 / 13 | 2.0 |
| 4, middling | 58% | 16% | 1.2 | 7 / 10 / 17 | 5.0 |
| 4, weak | 0% | 0% | 0.0 | 3 / 4 / 5 | 5.0 |

| Solo, middling, per planet | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|
| Difficulty at the start | 1.0 | 2.1 | 4.1 | 6.2 | 8.8 |
| Minutes, if passed | 7.7 | 7.3 | 7.5 | 7.4 | 7.7 |
| Boss fight, s | 45 | 16 | 32 | 13 | 7 |
| Damage taken a minute | 14 | 5 | 16 | 1 | 0 |

What the runs say:

- The bots kill bosses: solo, 70 of 73 called fights. The old "bots cannot kill a boss" was the simple bot of the
  client.
- A run is decided in its first ten minutes. Past the third planet a hero who lived is hardly hurt, and a boss lasts
  seconds.
- Groups die on the first planet, four weak players in about four minutes. Elites and enemy cards follow the
  difficulty, which grows faster with every player, so wisps and burning come at about the second minute. Burning and
  wisps' fireballs are 44% and 30% of what four weak players take.
- Fire kills most: burning is a quarter of the deaths or more for every group of four and for weak pairs (67% for weak
  fours). Ordinary wisps set 29% of the burning on middling pairs and 59% of it on middling fours.
- Gold piles up: a middling hero holds about 1,600 at minute 10, 9,000 at minute 20 and 38,000 at minute 30, more than
  all they ever spent. The chests of a level run out long before the gold does.
- One card can carry a hero: Hungry Moons dealt 17–49% of the spearman's damage in the groups that lived long enough
  to find it, Salvo Rack 30–34% of Hex's in some.

### Proposals

Nothing below is changed in the game. Each was tried on the same seeds as the journeys above, through `--rules` or a
scratch mod. Runs differ a lot from seed to seed and drift apart after any change, so with a dozen runs a difference of
one or two passes means nothing.

| # | Number | Now | Proposed | What the bots did |
|---|---|---|---|---|
| 1 | `director_rate_per_player` (rule) | 0.5 | 0.25 | 12 pairs of middling runs per size. Two: planet 1 passed 10 → 11, three planets 5 → 8, planets 2.8 → 4.2, median run 15 → 47 min. Four: planet 1 7 → 9, three planets 2 → 0 |
| 2 | `difficulty_per_player` (rule), with 1 | 0.3 | 0.15 | Four middling, 12 pairs, both rules at once: planet 1 7 → 11, three planets 2 → 5, planets 1.2 → 2.2, median run 10 → 24 min. Four weak: planet 1 0 → 1. Alone (8 pairs a size) it moved little: four 5 → 6, two 6 → 5 |
| 3 | A wisp's fireball sets alight (`effect` of the projectile `fireball`) | burn, 1 stack | nothing | Four heroes, 12 pairs a skill. Weak: planet 1 0 → 3, median run 3.9 → 7.6 min. Middling: planet 1 7 → 8, planets 1.2 → 1.5 |
| 4 | A boss's `health_per_difficulty` (all three) | 0.5 | 1.5 | Solo middling, 10 pairs. Boss fights by planet, median s: 45/16/44/11/5/13 → 59/52/57/23/14/23. Planets passed the same (8 of 10, three planets 4 of 10), deaths a run 0.8 → 0.6: longer, not deadlier |

The first three are for groups. All three were not tried at once.

Tried and not proposed:

- Burning on heroes at 2 damage a second a stack instead of 4 (12 weak pairs a size): solo planet 1 8 → 10 but three
  planets 5 → 4; four still 0 → 0. Taking the fire off the wisp's fireball (proposal 3) moved a weak group; halving all
  burning did not.
- `kill_gold_exponent` 0.7 instead of 1 (10 solo pairs): gold held at minute 30 goes from 37,000 to 25,000. The pile is
  still more than a hero ever spends. It needs something to buy late, not a smaller income.

## Waves and four difficulties, 25 December 2026

Every planet now begins with a calm minute and goes on in growing waves (`SpawnWaves`, [the pace of a
level](modding.md#the-pace-of-a-level)), and the chosen difficulty also says how many enemies come. The base income of
the director went from 1.5 + 1.5 to 1.25 + 1.25 (the waves grow to twice the first one, so a planet brings about as many
as before), and `director_rate_per_player` from 0.5 to 0.35 (a wave comes at once, and a group was swamped by it).

| Difficulty | Enemies | Their damage | Their health | Growth of the threat |
|---|---|---|---|---|
| calm | 0.7 | 0.7 | 1 | 0.7 |
| normal | 1 | 1 | 1 | 1 |
| hard | 1.4 (was 1) | 1.4 (was 1.2) | 1.15 | 1.35 |
| merciless | 2 (was 1) | 2 (was 1.5) | 1.3 | 1.7 |

`journeys.py`, seeds 1–9 (groups of four 1–8), cut off after two planets or 20 minutes; planet 1 passed:

| Runs | Before | After |
|---|---|---|
| Solo, normal, middling | 6 of 9 | 6 of 9 |
| Solo, hard, middling | 4 of 9 | 3 of 9 |
| Solo, merciless, middling | 3 of 9 | 0 of 9 |
| Solo, merciless, good | 5 of 9 | 1 of 9 |
| Four, normal, middling | 6 of 8 | 4 of 8 |

"After" is the final numbers but for merciless with middling bots, which was played with the old base income. With so few
runs a difference of one or two means nothing; that merciless is much harder than it was is clear. In the first minute a
solo hero on normal kills 4 enemies instead of 21; in the third there are up to 62 alive on merciless
instead of 42 (good bots).

`matrix.py` still names two heroes that are gone (`cyborg`, `archer`): the spearman is played instead of them. Use
`journeys.py`.

## Levels, 25 December 2026

Kills give experience (as much as the enemy's gold at difficulty 1), a level lets the hero raise one inborn ability, see
[Levels](modding.md#levels). `journeys.py --players 1 2 4 --skills middling --seeds 1-6 --planets 3`, experience one hero
got on average by the end of a minute, and the level that makes with `xp_first` 80 and `xp_growth` 0.35:

| Minute | 1 player | 2 players | 4 players |
|---|---|---|---|
| 3 | 330: level 4 | 350: level 4 | 470: level 4 |
| 5 | 900: level 7 | 850: level 6 | 1030: level 7 |
| 8 | 1980: level 10 | 2000: level 10 | 2170: level 11 |
| 12 | 3260: level 14 | 3020: level 13 | 3320: level 14 |
| 16 | 4700: level 17 | 4830: level 17 | 5480: level 18 |
| 20 | 6560: level 20 | 6800: level 20 | 7810: level 22 |
| 23 | 8570: level 23 | 8670: level 23 | 10850: level 26 |

`xp_split` 0.35 keeps the three alike: in a group more enemies come, and each hero gets a part of every kill. The levels
come about one a minute all along: later enemies are worth more, later levels cost more. The runs themselves were played
with `xp_first` 60, so their heroes stood two or three levels higher; experience does not depend on it much. The
recorder writes `xp` for every minute and `level` and `raised` for every hero.

## Slower levels, 26 December 2026

A level now takes `xp_first × (1 + xp_growth × (level − 1))` times a factor that rises smoothly from 1 at the first
level to `xp_slowdown` (5) at level `xp_slowdown_level` (20) and stays there. The first levels come as before; from
about the sixth minute they come slower and slower, and from level 20 each takes five times what it did.
`xp_slowdown` 1 gives the old curve back.

With the experience one solo hero got by the end of a minute (the table above; past minute 23 it is carried on at the
pace of minutes 20–23, so those columns are an estimate):

| Minute | 3 | 5 | 8 | 12 | 16 | 20 | 23 | 30 | 40 | 60 |
|---|---|---|---|---|---|---|---|---|---|---|
| Level before | 4 | 7 | 10 | 14 | 17 | 20 | 23 | 29 | 36 | 47 |
| Level now | 3 | 6 | 8 | 10 | 11 | 13 | 14 | 16 | 19 | 23 |

| Level to the next | 1 | 3 | 5 | 8 | 10 | 15 | 20 and on |
|---|---|---|---|---|---|---|---|
| Times as dear as before | 1 | 1.1 | 1.5 | 2.2 | 2.8 | 4.3 | 5 |

Why level 20: most journeys end by minute 45, and that is about when a solo hero reaches it, so the full slowdown is
met in a long run and not only on paper. With 15 the levels of the second planet came three times as slow already; with
30 nobody would have seen five.

What a level gives is left as it was. A level of damage adds 20% of the first level's damage to nearly every ability (27% to Ruda's beam),
and the other numbers of one level (radius, time, cooldown) come with it, so one choice is worth as much as before;
there are only fewer of them.

### Five levels a planet

On top of the price, a hero gains `xp_planet_levels` (5) levels on a planet at the full pace; after the fifth only
`xp_over_share` (0.1) of a kill's experience counts until the next planet, so about one more may come. The count is each
hero's own and starts anew on every planet.

Levels of a solo hero by the minute. They are worked out, not played: the experience of the six to twelve solo runs
without levels of the next section, minute by minute, put through each rule (medians; fewer runs reach the later
minutes).

| Minute | 3 | 5 | 8 | 12 | 16 | 20 | 23 |
|---|---|---|---|---|---|---|---|
| Before both changes | 4 | 6 | 9.5 | 13 | 16 | 20 | 22 |
| Slower price only | 4 | 6 | 7.5 | 9 | 11 | 12 | 13.5 |
| With the limit too | 4 | 6 | 6 | 8 | 10 | 12 | 13 |
| Runs still going | 12 | 12 | 10 | 7 | 7 | 7 | 6 |

| Planets passed | 1 | 2 | 3 |
|---|---|---|---|
| Level of a hero, about | 6 | 11 | 16 |

A fight that lasts gives little after the fifth level: the limit is met at about minute 5 of a planet that takes 7 or 8.

## Tougher enemies for the levels, 26 December 2026

`enemy_health_per_difficulty` went from 0.4 to 0.5. Difficulty is 1 at the start of a run, so the start of the first
planet and its calm minute are as they were, and the rise grows as the heroes do:

| Difficulty | about | Health before | Health now | Rise |
|---|---|---|---|---|
| 1 | start of the run | ×1 | ×1 | 0% |
| 2 | second planet's start | ×1.4 | ×1.5 | +7% |
| 4 | third planet's start | ×2.2 | ×2.5 | +14% |
| 6 | | ×3.0 | ×3.5 | +17% |
| 9 | | ×4.2 | ×5.0 | +19% |

Enemy damage is left alone: a level does not make a hero harder to kill, but for a longer dash or grasp. Bosses are
left alone too, with their own `health_per_difficulty`, so their fights get no longer; with levels they get somewhat
shorter. The same rule gives summoned enemies and allies their health.

**The number is a judgement, not a measurement.** Only the side without levels was played: 34 journeys
(`journeys.py --players 1 2 4 --skills middling good --seeds 1-6 --planets 3 --minutes 25`,
`--rules=xp_first:1000000` and a test mod that takes the boss's shard away), on the code with 0.4. The new enemies
against heroes with levels and shards were not played. The rise was chosen from what the levels add: five a planet
spread over six to nine inborn abilities, two or three of them on damage, each 20% of one ability's first damage, with
abilities dealing about 40% of a hero's damage. That is roughly a tenth more damage a planet, and the shard on top.

Without levels, for whoever measures the other side (the same command without the two extra arguments):

| Group | Runs | Planet 1 passed | 3 planets passed | Planets, mean | Deaths a run | Minutes, median |
|---|---|---|---|---|---|---|
| Solo, good | 6 | 50% | 50% | 1.5 | 0.5 | 21 |
| Solo, middling | 6 | 66% | 50% | 1.8 | 0.0 | 24 |
| 2, good | 5 | 60% | 40% | 1.6 | 1.0 | 21 |
| 2, middling | 6 | 50% | 33% | 1.2 | 2.0 | 17 |
| 4, good | 5 | 40% | 0% | 0.4 | 7.0 | 9 |
| 4, middling | 6 | 16% | 0% | 0.3 | 5.5 | 8 |

## The epic rarity, 26 December 2026

**Odds, prices and values superseded on 28 December** by [rarer and stronger cards](rebalance/rarity.md); the table of
every source as it is now is in [the pace of a run](rebalance/pace.md#every-source-of-cards). What follows is as it
was on 26 December.

A rarity `epic` stands between uncommon and legendary. The legendary cards are three times rarer than they were and
much stronger. "Old → new" below; a number with two parts is the first copy and each further one.

### Cards a pack (common / uncommon / epic / legendary)

| Pack | Before | After |
|---|---|---|
| base | 8 / 8 / 0 / 7 | 8 / 6 / 5 / 4 |
| arsenal | 9 / 7 / 0 / 7 | 9 / 5 / 5 / 4 |
| bastion | 9 / 7 / 0 / 7 | 9 / 5 / 5 / 4 |
| brink | 9 / 8 / 0 / 7 | 9 / 6 / 5 / 4 |
| harvest | 9 / 7 / 0 / 7 | 9 / 5 / 5 / 4 |
| relics | 9 / 7 / 0 / 7 | 9 / 5 / 5 / 4 |
| requiem | 9 / 7 / 0 / 7 | 9 / 5 / 5 / 4 |
| vows | 9 / 7 / 0 / 7 | 9 / 5 / 5 / 4 |

A legendary card of any kind drops three times less often; one particular legendary card about 1.7 times less often,
since a pack has four of them instead of seven.

### Odds by source (common / uncommon / epic / legendary, %)

| Source | Before | After |
|---|---|---|
| Common chest, blood altar | 80 / 18 / 0 / 2 | 80 / 14 / 5.3 / 0.7 |
| Large chest | 0 / 80 / 0 / 20 | 0 / 65 / 28.3 / 6.7 |
| Rare chest | 0 / 0 / 0 / 100 | 0 / 0 / 66.7 / 33.3 |
| Altar of chance | 72 / 24 / 0 / 4 | 72 / 18.7 / 8 / 1.3 |
| Altar of challenge | 0 / 80 / 0 / 20 | 0 / 65 / 28.3 / 6.7 |
| Nest cache | 65 / 32 / 0 / 3 | 65 / 24 / 10 / 1 |
| Outpost cache | 0 / 75 / 0 / 25 | 0 / 55 / 36.7 / 8.3 |
| Terminal | 70 / 25 / 0 / 5 | 70 / 18.3 / 10 / 1.7 |
| Key cache | 55 / 38 / 0 / 7 | 55 / 28.7 / 14 / 2.3 |
| Lost parcel | 60 / 35 / 0 / 5 | 60 / 25 / 13.3 / 1.7 |
| Cards enemies carry (rarity weights) | 80 / 18 / 0 / 2 | 80 / 14 / 5.3 / 0.7 |

The terminal asks 100 for an epic card at difficulty 1 (30, 65, 100, 150). The exchanger still gives the same rarity.
Deep Bloom turns a card one rarity up, so uncommon now becomes epic and only an epic one becomes legendary.

### Legendary cards that stay

| Card | Old → new |
|---|---|
| Kinetic Heart | move speed 20 → 30; damage per 1% of speed 0.8% → 1% |
| Heavy Blood | health 100 → 150; damage per 10 health 2% → 2.5% |
| Mirror Nerves | attack speed 20 → 35; recharge per 1% of attack speed 0.6 → 1 |
| Hundred Faces | damage 5 → 10; per different card 1% → 1.5% |
| Behemoth Barrel | share 40% → 70%; radius 3.5 → 4.5 m |
| Mother of Rockets | extra rockets 1 → 2 a copy, at most 6; damage 30 → 45 |
| Orbital Lens | chance 5% → 10% (cap 40 → 60); share 250% → 400%; radius 3.5 → 5 m |
| Loyal Drone | damage 8 → 14; shots before a rocket 8 → 6; rocket 35 → 60 |
| Citadel | barrier 60 → 120; rises below 50 → 60% health; stun 1.5 → 2.5 s; wait 30 → 22 s |
| Last Bastion | most of a blow 25% → 15% of full health; health 60 → 100 |
| Stone Guard | time 20 → 25 s; health 300 → 500; wait 40 → 30 s |
| Point Defense | shots 1 → 2; damage 15 → 35; wait 0.5 → 0.4 s |
| Echo Coil | chance 30% → 55%; at most 3 → 4 times |
| Open Throttle | kills 8 → 6; time 5 s → 7 s a copy; attack speed 30% → 50% |
| Falling Star | damage 100 → 180; radius 6 → 8 m; jump 1.5 → 2.0 |
| Stopped Heart | share held 50% → 70%; over 5 → 7 s; forgiven 15% → 30% |
| Heart of Winter | damage 9 → 18; each burst 1.5 → 2 times; most 10 → 14; freeze 4 → 6 s |
| Moon Sickle | kills 4 → 3; damage 90 → 170 |
| Corpse Flower | heal 3 → 5; damage a second 8 → 20; radius 5 → 7 m |
| Shared Agony | share 35% → 60%; bound 4 → 6 |
| Hungry Moons | moons 1 → 2 a copy, at most 12 (was 8); damage 80 → 120 |
| Traitor's Ring | chance 6% → 10%; time 15 → 25 s; at most 3 → 5 |
| Mad Censer | damage 60 → 110; wait 1.0 → 0.7 s |
| Torn Page | copies a new planet 1 → 2 |
| Death Mask | chance 7% → 12%; time 20 → 30 s; at most 4 → 6 |
| Reprieve | time 10 → 15 s; kills to pay 5 → 4; wait 120 → 80 s |
| Hungry Skulls | healing needed 15 → 10; damage 60 → 110; heal 5 → 8; at most 3 → 4 |
| Ferryman's Chain | chance 20% → 35%; share 80% → 130%; bodies 5 → 7; wait 1.5 → 1.2 s |
| Vow of the Hollow | barrier 130 → 220; calm 3 → 2.5 s |
| Vow of Ecstasy | damage 80% → 140%; speed 40 → 70; time 6 → 7 s |
| Vow of the Arena | damage 70% → 130%; radius 9 → 11 m; the enemies' price stays 35% |
| Vow of Challenge | cards 1 → 2; wait 40 → 30 s |

### Legendary cards that are epic now (weaker)

| Card | Old → new |
|---|---|
| Executioner's Eye | crit chance 10 → 8; crit damage 1.0 → 0.7 |
| Blood Circuit | life stolen 10 → 7 |
| Fate Core | luck 1.0 → 0.7 |
| Doomsday Clock | damage 200 → 140 |
| Swarm Command | damage 30 → 22 |
| Slow Star | 12 → 9 and 160 → 110 |
| Storm Ring | damage 12 → 9 |
| Overflowing Chalice | cap 80 → 55; life stolen 5 → 4 |
| Waxed Cloak | barrier 20 → 14; health 40 → 30; resistance 25 → 15 |
| Berserk Core | damage per 10% missing health 8% → 6% |
| Last Stand | health left 25 → 18 a copy; wait 60 → 80 s |
| Afterburner | 80 → 55 |
| Catalyst | burst 60 → 45 |
| Storm Heart | chance 25% → 18% |
| Funeral Bell | damage 100 → 70 |
| Rust Mite | cap 60 → 40 |
| Deep Bloom | cards a planet 2 → 1 |
| Coin Storm | share 60% → 45% |
| Open Grave | damage 10 → 7 |
| Three Knives | damage 45 → 32 |
| Borrowed Face | time 10 → 8 s; damage a second 12 → 8 |
| Vow of Luck | luck 1.0 → 0.7 |
| Vow of the Last Day | damage 90% → 65%; health lost unchanged |
| Vow of the Storm | damage 80 → 55 |

### Uncommon cards that are epic now (stronger)

| Card | Old → new |
|---|---|
| Clear Head | recharge -12 → -17; mana cost -15 → -20 |
| Reaper Optics | 8 / 3 / 3 → 12 / 4.5 / 4.5 |
| Field Sentry | damage 12 → 17 |
| Shoulder Launcher | damage 200% → 280% |
| Shattering Wall | barrier 15 → 22; damage 50 → 75 |
| Oath Banner | 15 → 22 |
| Blood Price | damage 35 → 52; radius 6 → 7 m |
| Static Soles | damage 35 → 52; at most 4 → 5 |
| Red Harvest | share of health 12% → 18% |
| Leech Vines | damage 8 → 12 |
| Hollow Ring | damage 90 → 135 |
| False Bottom | 15 → 22 |
| Mourner's Lyre | chance 25% → 30%; share 25% → 35% |
| Shroud | time 4 → 6 s; speed 30 → 45 |
| Vow of Stillness | damage 60% → 85% |
| Vow of the Mountain | health 90 → 130 |

Vow of Glass and Vow of Blood stay uncommon: they are part of starting kits.

### Bench of whole builds

`tools/sim_packs.gd`, all eight packs, eight seeds (11–18), each card drawn as a common chest draws it, so both the
odds and the numbers of the cards are in it. Damage a second on `main` → with the epic rarity:

| Cards (minute) | Spearman | Cyborg | Archer |
|---|---|---|---|
| 7 (5) | 215 → 188 | 113 → 102 | 167 → 150 |
| 14 (10) | 300 → 238 | 185 → 153 | 237 → 198 |
| 28 (20) | 451 → 504 | 305 → 412 | 395 → 442 |
| 42 (30) | 758 → 1020 | 638 → 854 | 679 → 907 |

With few cards a run is now 10–20% weaker (a legendary card seldom turns up), with many it is 12–35% stronger (the
ones that do turn up, and the epic ones, hit harder); the mean of the twelve cells is about +4%. With three times as many
cards the two mostly stay within a quarter of each other. Stat cards alone are level or a little up. The bench knows
nothing of healing, barriers, rockets' flight or a player's aim, so it is a direction, not a measure.

A server tick with 300 enemies, four players and every card of `base`, `harvest` and `brink` is what it was (16.3 ms
against 16.8 on `main` at the same moment on a busy machine). With three of every card in hand a hero casts noticeably
more often (Mirror Nerves reaches the cap of the recharge sooner), so the client makes more effects a second: the limits
of `tools/tests/fight_churn.gd` went up from 400 / 110 / 40 nodes, materials and meshes to 520 / 145 / 50.

## Ten levels a planet, one number each, 26 December 2026

**Superseded on 28 December** by [the pace of a run](rebalance/pace.md), "Levels": 5 to 8 levels a planet, a steep start
and a far bend in their price, experience divided by the crowd as gold is, and leftover gold worth a quarter.

The limit is `xp_planet_levels` 10 (15 for a few hours) and a level raises one number of an ability (see
[Levels](modding.md#levels)). The price of a level grows by itself and is not fitted to the limit: `xp_first` 30, `xp_growth` 0.15, `xp_slowdown` 6 at
`xp_slowdown_level` 60. `xp_over_share` stays 0.1.

A solo hero, worked out from the experience table of 25 December (not played; planets of 8 minutes, past minute 23 carried
on at the pace of minutes 20–23):

| Planet | 1 | 2 | 3 | 4 | 5 | 6 |
|---|---|---|---|---|---|---|
| Levels on it | 11 | 10 | 10 | 7 | 5 | 4 |

| Minute | 1 | 2 | 3 | 5 | 8 | 12 | 16 | 20 | 24 | 32 | 40 | 48 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Level | 4 | 6 | 8 | 11 | 12 | 19 | 22 | 27 | 32 | 39 | 44 | 48 |

On the first planet the limit is met at about minute 5, and about one level more comes from the tenth.

| Level to the next | 1 | 5 | 10 | 15 | 20 | 30 | 40 | 60 |
|---|---|---|---|---|---|---|---|---|
| Experience | 30 | 51 | 93 | 159 | 257 | 552 | 959 | 1773 |
| Times `xp_first × (1 + 0.15 × (level − 1))` | 1 | 1.06 | 1.3 | 1.7 | 2.2 | 3.5 | 4.7 | 6 |

### Enemy health

`enemy_health_per_difficulty` stays 0.5. It was chosen for five levels a planet that raise every number. Ten levels that
raise one number each are worth, in damage, as many full levels as follows, with every card equally likely to be taken
(counted as damage: every number with "damage" in its name, `burn`, `magic` and `resist`):

| Hero | Inborn items | 10 single levels add the damage of |
|---|---|---|
| Navij | 9 | 2.9 full levels |
| Ruda | 7 | 3.5 full levels |
| Hex | 8 | 4.3 full levels |

That is less than the five the health was raised for, so enemies are somewhat tougher against these heroes than meant,
most against Navij. Health is left as it is. A player who picks by the card moves the figures up. It is not the same for
each weapon: Hex's guns have damage as their one number, so every card of theirs raises it; Navij's spear, with four
numbers, has its damage raised less often.

## Chests dearer with each one bought, 26 December 2026

**Superseded** by [the pace of a run](rebalance/pace.md), 27 and 28 December: a price rises along a curve with what its
buyer has bought in the run (× (1 + 0.05 n + 0.7 (n / 20)^4)), pay climbs a curve over the planets (× 0.7 on the first,
11.4 times that on the fifth) and neither follows the difficulty. What follows is as it was on 26 December.

A chest's price became `base × difficulty^0.5 × (1 + 0.05 × chests the player has bought in this run)`; before it was
`base × difficulty^1.25`. Bases stayed (25, 50, 100). Terminals, exchangers, altars and what containers pay kept
`difficulty^1.25`. The count is each player's own, so one who buys much makes nothing dearer for the others; free
chests, chests paid in another currency and camp caches neither count nor grow. The count has to carry a part of what
the difficulty did alone: with `difficulty^1.25` still in the price, a few per cent a chest would soon be out of reach.

| Planet, difficulty at its start | Old price, small / large / rare | Which chest of the run | New price, small / large / rare |
|---|---|---|---|
| 1, 1.0 | 25 / 50 / 100 | 1 | 25 / 50 / 100 |
| 1, 1.0 | 25 / 50 / 100 | 5 | 30 / 60 / 120 |
| 1, 1.0 | 25 / 50 / 100 | 10 | 36 / 73 / 145 |
| 2, 2.1 | 63 / 126 / 253 | 25 | 80 / 159 / 319 |
| 2, 2.1 | 63 / 126 / 253 | 31 | 91 / 181 / 362 |
| 2, 2.1 | 63 / 126 / 253 | 40 | 107 / 214 / 427 |
| 3, 4.1 | 146 / 292 / 583 | 55 | 187 / 375 / 749 |
| 3, 4.1 | 146 / 292 / 583 | 61 | 202 / 405 / 810 |
| 3, 4.1 | 146 / 292 / 583 | 70 | 225 / 451 / 901 |
| 4, 6.2 | 245 / 489 / 978 | 85 | 324 / 647 / 1295 |
| 4, 6.2 | 245 / 489 / 978 | 91 | 342 / 685 / 1369 |
| 4, 6.2 | 245 / 489 / 978 | 100 | 370 / 741 / 1482 |

**This is arithmetic, not played.** Income of a middling solo hero from the table of [Levels](#levels-25-december-2026)
(a kill's gold is its experience times the difficulty) plus containers and camps, the chests of a planet bought as soon
as affordable, at most 30 a planet, mean chest 36.5 at difficulty 1, 15% of the income spent elsewhere, the purse
emptied at each planet (leftover gold turns into experience):

| Chests bought by the end of planet | 1 | 2 | 3 | 4 |
|---|---|---|---|---|
| Before | 30 | 60 | 90 | 120 |
| Now | 30 | 60 | 90 | 120 |
| Before, 60% of that income | 27 | 57 | 87 | 117 |
| Now, 60% of that income | 27 | 54 | 83 | 113 |

The first chest of a run costs what it did, the tenth at the same difficulty 1.45 times that, the thirtieth 2.45 times.

## Leftover gold becomes experience, 26 December 2026

**Superseded on 28 December** by [the pace of a run](rebalance/pace.md): the purse is divided by the planet's step of
pay, not by the difficulty, and the rate is 0.5. What follows is as it was on 26 December.

As the party leaves a planet for the next one, each purse is emptied into its owner's experience: `gold ÷ difficulty ×
gold_to_xp (0.3)`, at most `gold_xp_levels` (3) levels. Dividing by the difficulty (`difficulty^kill_gold_exponent`, as
kills are paid) makes it worth the same share of the kills that brought it, early or late.

**Arithmetic, not played.** A middling solo hero who only buys chests and spends 15% elsewhere (income as in the tables
above, the purse emptied at each planet, chests at `difficulty^1.25`), and the level the leftover meets (`xp_first` 80,
`xp_growth` 0.35, slowdown to 5 at level 20):

| Leaving planet | 1 | 2 | 3 | 4 |
|---|---|---|---|---|
| Leftover gold | 2000 | 4700 | 12900 | 27500 |
| Difficulty | 2.1 | 3.9 | 5.9 | 8.4 |
| Experience | 950 | 1200 | 2200 | 3270 |
| Level to the next, about | 370 (6) | 1140 (11) | 2300 (16) | 3060 (20) |
| Levels | about 2 | about 1 | about 1 | about 1 |

With chests that grow dearer with each one bought (`base × difficulty^0.5 × (1 + 0.05 × bought)`) the leftover is about
1500, 2800, 9400 and 22000: 1.5, 0.6, 0.7 and 0.9 of a level. A hero who also spends at altars, the terminal and the
exchanger brings less, so about one level is the usual and three the most.

These two tables were counted at a rate of 1 against the old prices of a level. With the levels of 26 December (`xp_first`
30, `xp_growth` 0.15) a level costs three to seven times less, and the same gold would bring two to five levels, so the
rate is 0.3. With the dearer chests:

| Leaving planet | 1 | 2 | 3 | 4 |
|---|---|---|---|---|
| Experience at 0.3 | 210 | 215 | 480 | 790 |
| Level to the next, about | 150 (12) | 340 (22) | 600 (32) | 850 (39) |
| Levels | 1.4 | 0.6 | 0.8 | 0.9 |

## Stronger and smarter bosses, 26 December 2026

Bosses died in seconds, so their health went up: half as much again to begin with (the Rotten Tree 3000 → 4500), and
`health_per_difficulty` 0.5 → 1.5 with the points of difficulty above 1 taken to the power 1.3
(`health_difficulty_power`), for heroes' damage grows faster than the difficulty. The Rotten Tree for one player:

| Difficulty | 1 | 2 | 3 | 5 | 8 |
|---|---|---|---|---|---|
| Before | 3000 | 4500 | 6000 | 9000 | 13500 |
| Now | 4500 | 11250 | 21120 | 45420 | 89210 |

They also choose their attacks (`BossMind`, see "How a boss chooses" in modding.md). `journeys.py`, middling bots, the same
seeds before and after, the median seconds from the call of the boss to its death (the arrival takes about 3.5 of them):

| Planet | 1 | 2 | 3 | 4 |
|---|---|---|---|---|
| Solo, 6 runs, before | 36 | 10 | 17 | 5 |
| Solo, now | 94 | 37 | 39 | 15 |
| Two heroes, 4 runs, before | 54 | 19 | 29 | |
| Two heroes, now | 162 | 121 | 138 | |

First planet passed: solo 5 of 6 before, 4 of 6 now; two heroes 4 of 4 before, 2 of 4 now. So few runs only show the
direction. The power 1.6 was tried too: solo 100 / 44 / 60 / 27, but two heroes 160 / 159 / 224, too long. Blows that hit a hero in three minutes with each of the nine bosses, all together: running in circles 261 →
351, to and fro 289 → 347, turning at random 336 → 356, standing 441 → 459. Not played by people yet.

## Thinking enemies are the standard, 26 December 2026

What the mod Warband did is the game's own; the modifier `mindless` brings the simple enemies back in a larger crowd
(`MINDLESS_CROWD`). `play.gd`, normal, middling bots, solo, seeds 1-4 with each of the three heroes, 6 minutes at most; the
mean over the 12 runs, with the bosses' new health and mind in all of them:

| Enemies | Damage taken a minute | Kills a minute | Bots that died | Most alive at once |
|---|---|---|---|---|
| Simple, as many as before | 15 | 26 | 1 | 100 |
| Thinking (the standard) | 26 | 25 | 1 | 86 |
| Simple, 3 times as many | 27 | 69 | 2 | 173 |
| **Simple, 4 times as many (`mindless`)** | 41 | 79 | 2 | 300 |
| Simple, 5 times as many | 59 | 95 | 5 | 300 |

300 is the server's own limit, which the modifier leaves alone. By hero, simple / thinking / 4 times as many: Navij 29 / 44 / 65, Hex 6 /
5 / 40, Ruda 10 / 31 / 19. So few runs only show the direction. Not played by people yet.

## The threat in units, 29 December 2026

The growth of enemies' health and blows, the director's income and the four difficulties are fitted to the units of
cards a hero holds by that time: 1.5 of the monsters' on calm, level on normal, two thirds on hard, half on merciless.
(The same day the names moved a step, see the next section.)
Boss health is `base × (1 + 4.4 (d − 1)^1.3)` since the same day, for a lone fight of 60 to 100 seconds on every planet.
It is arithmetic only, nothing was run or played. The model, the numbers and `Threat.power` are in
[rebalance/pace.md](rebalance/pace.md); the tables of difficulties above are of their dates.

## The difficulties moved a step, 29 December 2026

The first planet's boss could be beaten on merciless without a card. What was normal is calm now, hard is normal,
merciless is hard; the old calm is gone. Merciless adds twice what hard adds, and its threat grows twice as fast.

| Difficulty | Enemies | Their damage | Their health | Growth of the threat | The revived rise with |
|---|---|---|---|---|---|
| calm | 1 | 1 | 1 | 1 | 50% |
| normal | 1.2 | 1.15 | 1.1 | 1.3 | 50% |
| hard | 1.5 | 1.3 | 1.15 | 1.5 | 30% |
| merciless | 2 | 1.6 | 1.3 | 3 | 30% |

Arithmetic only, nothing was run or played: [rebalance/pace.md](rebalance/pace.md#five-difficulties).

## Five difficulties, 31 December 2026

Normal was heavy, so the whole ladder moved two steps down in one day and got a fifth at the top. They are written in
the lobby as orders of the Commission. `calm` to `merciless` are each the step below of a ladder that was tried first
the same day (`calm` 0.75 / 0.75 / 0.85 / 0.6 is new); `suffering` keeps the leap from `merciless` that the step above
it had: about half the hero's units.

| Id | Shown as | Enemies | Their damage | Their health | Growth of the threat | The revived rise with | Hero's units against the monsters' |
|---|---|---|---|---|---|---|---|
| calm | Errand | 0.75 | 0.75 | 0.85 | 0.6 | 50% | 2.25 |
| normal (default) | Contract | 0.85 | 0.85 | 0.9 | 0.75 | 50% | 1.5 |
| hard | Rush Contract | 1 | 1 | 1 | 1 | 50% | 1.0 |
| merciless | No Guarantees | 1.2 | 1.15 | 1.1 | 1.3 | 30% | 0.67 |
| suffering | One Way | 1.6 | 1.4 | 1.25 | 2.6 | 30% | 0.33 |

The last column is the aim from the second planet on, against a planet's first wave
([rebalance/pace.md](rebalance/pace.md#five-difficulties)). Arithmetic only, nothing was run or played.

## Bosses 15% lighter, 31 December 2026

Bosses were too thick. Every boss and mini-boss has 0.85 of its health on every difficulty: the rule `boss_health`,
over the definition, the difficulty and the players. Arithmetic only, nothing was run or played:
[rebalance/bosses.md](rebalance/bosses.md#15-less-health-31-december-2026).
