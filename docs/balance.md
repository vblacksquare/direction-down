# Measuring the balance with playtest bots

`tools/playtest/` plays the game without anybody at the keyboard: a server with its world, and bots that send the
same input frames a client sends. Many runs, faster than real time, give medians to tune the numbers by.

Everything here runs without a window. Give every Godot process a `HOME` of its own, or a run can overwrite your
`user://` settings and saves (`matrix.py` and `prove.py` do this themselves).

## One run

```bash
HOME=/tmp/playtest-home godot --headless --fixed-fps 60 --path . --script res://tools/playtest/play.gd -- --seed=1 --team=spearman --out=/tmp/run.jsonl
```

| Argument | Default | What it does |
|---|---|---|
| `--seed=N` | 1 | The level, the director and the bots' own choices |
| `--team=a,b,...` | spearman | One bot per character named |
| `--skill=weak\|middling\|good` | middling | Reaction, aim, dodging (`SKILLS` in `bot.gd`) |
| `--difficulty=ID` | normal | calm, normal, hard, merciless, or a mod's |
| `--modifiers=a,b` | none | Run modifiers |
| `--planets=N`, `--minutes=M` | 5, 60 | Where the run is cut off: a journey has no end of its own |
| `--give=card:n,...` | none | Cards every hero starts with |
| `--rules=id:value,...`, `--dials=id:value,...` | none | Try other numbers without touching the game |
| `--more=group:count` | none | Another number of a map object group's members (`chest:72`) |
| `--trace` | off | Says every 10 s what each bot goes for and shoots at |

A run ends as `dead` (all fell), `home` (they flew home), `cap` or `time` (cut off), or `stuck` (nothing moved or
died for four minutes: a fault of the bot or the map, worth a `--trace`).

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
damage taken are of the run without it. `--cards a,b+c` names cards (or pairs) instead, `--pairs a+b,c+d` adds pairs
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
boss after some minutes on a planet, evacuates and flies on.

It is not a person:

- It does not learn a map or an enemy, build a plan around its cards, or use height, cover and ledges on purpose.
- It takes what it is offered: it never passes a card by, and picks from a terminal by rarity alone.
- A group of bots follows the lowest peer and does not call out, split targets or cover a reviver.

So trust comparisons (character against character, number before against number after, over many seeds) more than
absolute values such as "the median run lasts N minutes". A person who has learned the game will do better than
`good`. When the bot's rules change, old records no longer compare with new ones.

The game started from the menu runs with `--invulnerable` by choice; bot runs do not.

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

The test is `tools/tests/playtest_bot.gd`.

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
