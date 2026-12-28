# The pace of a run

The part of the [rebalance](README.md) that covers the growth of enemies, gold and what gold buys. **Everything here is
arithmetic: nothing was played, run or tested.** Numbers are for a solo hero of middling skill on normal unless said.
Cards of the higher rarities became rarer and stronger on 28 December ([rarity.md](rarity.md)), and gold was remade
the same day; what follows is the state after both.

## What changed

| What | Before | After |
|---|---|---|
| Enemy health, times the definition's (`d` = difficulty) | 1 + 0.5 (d − 1) | 1 + (d − 1)^1.5 |
| Enemy blows | did not grow | 1 + 0.035 (d − 1)^2 |
| `difficulty_per_player`, `director_rate_per_player` | 0.3, 0.35 | 0.1, 0.25 |
| Hard: growth of the threat, enemy damage | 1.35, 1.4 | 1.2, 1.25 |
| Merciless: growth of the threat, enemy damage | 1.7, 2.0 | 1.35, 1.5 |
| Power of the difficulty in prices and in the gold paid | 1.25 (chests 0.5), kills 1 | none |
| Prices of each planet of the run | grew with the difficulty | set on landing: +35% a planet, faster after planet 5 |
| A chest's price per chest the player has bought | +5%, counted over the run | +12%, counted on the planet |
| Gold for a kill | enemy's × difficulty | enemy's ÷ crowd for what the waves send, plain for the rest |
| Gold a card pays, keeps or asks for | grew with the difficulty | the planet's step |
| Leftover gold into experience | ÷ difficulty × 0.3 | ÷ the planet's step × 0.5 |
| Chests for each player after the first | none | +60% of 36 |
| Terminal: price of the legendary card | 150 | 575 |
| Chests: weights of small / large / rare, prices of large and rare | 70 / 22 / 8, 50, 100 | 85 / 11 / 4, 90, 200 |
| Terminal and altar of chance | did not follow the purchases | +4.4% per chest bought |
| Altar of chance: first try, and each next one | 17, ×1.4 | 12, ×1.2 |
| Lifesteal of a hero or an ally | no end | 2% of full health a second (`lifesteal_cap`) |
| Experience for the first level (`xp_first`; every further level is a share of it) | 30 | 21 |
| Guards of the altar of challenge, the storm clutches' brood | 1 + 0.4 (d − 1) health | as any enemy |

Both growth curves are rules (`enemy_health_per_difficulty`, `enemy_health_difficulty_power`,
`enemy_damage_per_difficulty`, `enemy_damage_difficulty_power`) behind `Dials.enemy_health_growth` and
`Dials.enemy_damage_growth`. What the damage growth touches: blows, shots and casts of enemies at players and their
allies, **bosses included**, and also the bursts that dead elites and enemies leave and the city watch's shells: they
are enemies' and hurt the heroes' side only. Not: damage over time (burning, poison), what an item deals by itself,
hazards of the level that hurt everybody, anything a hero or an ally does. The health of bosses is theirs
(`health_per_difficulty`), counted in [bosses.md](bosses.md).

## By planet

At the start of each planet, with the difficulties of the README (planets of 5 to 8 minutes; with 8 minutes planets 2–5
start at 2.6 / 4.8 / 7.4 / 10.4). Hero damage on a lone enemy and toughness are counted from the real packs of cards,
about 65% of the units on damage, 10% on health and armor and 9.5% on healing. **The first count here took the README's
model of the time (toughness 1, 7.4, 20, 38, 62), which was wrong, and grew blows twice as fast.**

| Planet | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|
| Difficulty | 1.0 | 2.1 | 4.1 | 6.2 | 8.8 |
| Hero damage, lone enemy | 1 | 5.3 | 16 | 40 | 84 |
| Toughness | 1 | 2.2 | 4.0 | 6.2 | 8.9 |
| Enemy health, before | 1 | 1.55 | 2.55 | 3.6 | 4.9 |
| Enemy health, after | 1 | 2.15 | 6.46 | 12.9 | 22.8 |
| Kill speed against the start, before | 1 | 3.4 | 6.4 | 11 | 17 |
| Kill speed, after | 1 | 2.5 | 2.5 | 3.1 | 3.7 |
| Kill speed, after, planets of 8 minutes | 1 | 1.7 | 2.0 | 2.3 | 2.8 |
| Enemy blows | 1 | 1.04 | 1.34 | 1.95 | 3.13 |
| Enemy blows, planets of 8 minutes | 1 | 1.09 | 1.49 | 2.42 | 4.12 |

Share of full health a lone hero loses a minute, before healing, at the start of each planet. It is 32% on planet 1;
later blows come 1.6, 2.8, 4.5 and 6.5 times as often (more enemies, elites and enemy cards), grow as above and meet the
toughness above.

| Planet | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|
| Planets of 6 minutes | 32 | 24 | 30 | 45 | 73 |
| Planets of 8 minutes | 32 | 25 | 34 | 57 | 96 |

A blow of a spider / wisp fireball / golem boulder (6 / 7 / 16, before the hero's defences; the fireball's burning is
not
counted), in per cent of health. The worst ordinary blow is the hollow maul's, 30.

| Planet | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|
| Unarmoured hero of 100 | 6 / 7 / 16 | 6.3 / 7.3 / 17 | 8 / 9 / 21 | 12 / 14 / 31 | 19 / 22 / 50 |
| Hero with the toughness above | 6 / 7 / 16 | 2.8 / 3.3 / 7.5 | 2.0 / 2.4 / 5.4 | 1.9 / 2.2 / 5.0 | 2.1 / 2.5 / 5.6 |
| Hollow maul on the unarmoured | 30 | 31 | 40 | 58 | 94 |

The maul takes 31% at difficulty 2 and 39% at difficulty 4, inside a third and a half. It kills a hero of 100 who took
nothing for defence only from difficulty 9.2.

## Planets 1 and 2 by the minute

A single point of difficulty means most on the first planet, where the hero has few cards: kill speed still rises all
the
way, so there is no wall. Planets of 8 minutes.

| Planet, minute | 1: 2 | 1: 4 | 1: 6 | 1: 8 | 2: 2 | 2: 4 | 2: 6 | 2: 8 |
|---|---|---|---|---|---|---|---|---|
| Difficulty | 1.3 | 1.6 | 1.9 | 2.2 | 3.0 | 3.36 | 3.72 | 4.08 |
| Enemy health, before | 1.15 | 1.30 | 1.45 | 1.60 | 2.00 | 2.18 | 2.36 | 2.54 |
| Enemy health, after | 1.16 | 1.46 | 1.85 | 2.31 | 3.83 | 4.63 | 5.49 | 6.41 |
| Enemy blows, after | 1.00 | 1.01 | 1.03 | 1.05 | 1.14 | 1.19 | 1.26 | 1.33 |
| Hero damage, lone enemy | 1.65 | 2.55 | 3.74 | 5.28 | 7.25 | 9.71 | 12.7 | 16.4 |
| Kill speed, before | 1.44 | 1.96 | 2.58 | 3.30 | 3.62 | 4.45 | 5.40 | 6.47 |
| Kill speed, after | 1.42 | 1.74 | 2.02 | 2.28 | 1.89 | 2.10 | 2.32 | 2.57 |

## Gold

### Why it lost its value

In the middle of a planet a hero could suddenly open everything. Three things multiplied each other:

- a kill paid the enemy's gold **times the difficulty of that moment**, and the director's income grows with the
  difficulty too, so gold a minute grew about as its square;
- the waves double the crowd by the seventh or eighth minute, and every body paid in full;
- camps and containers paid more with the difficulty, on top.

Elites and the boss are large but rare; they were not the cause.

### The rule

- **A price is set for a planet.** `price = base × step × (1 + 0.12 × chests this player bought on this planet)`, where
  `step` is `1 + 0.35 (planet − 1)` on planets 1 to 5 and from planet 6 that times `1 + 0.0875 (planet − 5)` (a quarter
  of the rule a planet: 3.0 on planet 6, 6.0 on planet 10, 17.7 on planet 20). The terminal and the altar of chance take
  the same step and 4.4% a chest. It does not follow the difficulty. The count starts again on every planet.
- **No gold follows the difficulty.** Kills, containers, camps, cards and altars pay the same on every planet.
- **Gold follows the threat, not the number of bodies.** A kill of an enemy the waves or an alarm sent pays the enemy's
  gold ÷ crowd. The crowd is the size of the waves now × the square root of the dial `spawn_rate` × (1 + 0.25 (n − 1))
  ÷ n for n living heroes: 1 for a lone hero on normal in a planet's first wave. Such a kill pays at most 3 times and
  at least a quarter of the plain gold. The square root is there because not all of a bigger crowd falls.
- **Everything else pays its plain gold:** bosses and mini-bosses, camp cores and guards, altar guards, and whatever a
  boss or an event brings. What a split elite leaves pays as the elite did.
- The game adds no multiplier of its own (the dial `gold` stays for modifiers and mods). An earlier version paid
  everything 1.1 times; with bosses and camps in full that is not needed.
- How many enemies come and how strong they are has not changed.

A mode without a journey has no planet step, whatever its levels count. A mod can ask for the old growth again
(`price_difficulty`, `kill_gold_exponent`, `price_per_planet`, `kill_gold_crowd_power`).

### Gold a minute

A solo hero who kills what comes, the mean of the ten planets' fauna, camps in minutes 3, 5 and the third from the end.
"Morning" is the branch before gold was remade. Boss not included.

| Planet, length | Minute: | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 |
|---|---|---|---|---|---|---|---|---|---|
| 1, 8 minutes | 0.6.0 | 87 | 209 | 482 | 303 | 636 | 994 | 544 | 617 |
| 1, 8 minutes | morning | 86 | 207 | 474 | 298 | 619 | 957 | 531 | 602 |
| 1, 8 minutes | now | 80 | 164 | 318 | 156 | 307 | 438 | 166 | 166 |
| 3, 8 minutes | 0.6.0 | 631 | 1608 | 2810 | 2297 | 3659 | 5049 | 3640 | 4056 |
| 3, 8 minutes | morning | 516 | 1490 | 2576 | 2164 | 3395 | 4604 | 3486 | 3895 |
| 3, 8 minutes | now | 106 | 284 | 437 | 300 | 453 | 585 | 324 | 332 |
| 1, 6 minutes | 0.6.0 | 105 | 230 | 506 | 756 | 668 | 511 | | |
| 1, 6 minutes | morning | 104 | 227 | 496 | 734 | 647 | 496 | | |
| 1, 6 minutes | now | 96 | 181 | 335 | 441 | 324 | 185 | | |
| 3, 6 minutes | 0.6.0 | 570 | 1286 | 2272 | 3287 | 2971 | 2540 | | |
| 3, 6 minutes | morning | 460 | 1170 | 2066 | 2955 | 2732 | 2385 | | |
| 3, 6 minutes | now | 114 | 268 | 421 | 553 | 437 | 300 | | |

The richest ordinary minute now brings 1.4 to 1.8 of what minutes 2 and 3 bring on average (before 1.6 to 2.9); it is
the minute of the outpost. The largest single lumps are the outpost (about 270 with its guards and core, 70 of it for
clearing), the boss's 220 at the end, a nest (about 145) and the storm mother (90).

### Chests

A chest costs 39 gold on average on the first planet and holds 2.09 units; the first costs 25, a large one 90 and a
rare one 200. 15% of the income goes elsewhere.

| Chests a solo hero can pay for, on planet | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|
| By the middle, 8 minutes: 0.6.0 | 15 | 13 | 15 | 17 | 20 |
| By the middle, 8 minutes: morning | 14 | 8 | 8 | 8 | 9 |
| By the middle, 8 minutes: now | 10 | 9 | 9 | 10 | 10 |
| By the end, 8 minutes: 0.6.0 | 36 | 36 | 36 | 36 | 36 |
| By the end, 8 minutes: morning | 34 | 25 | 24 | 25 | 26 |
| By the end, 8 minutes: now | 20 | 18 | 18 | 19 | 19 |
| By the middle, 6 minutes: now | 8 | 7 | 7 | 7 | 7 |
| By the end, 6 minutes: 0.6.0 | 32 | 29 | 31 | 34 | 36 |
| By the end, 6 minutes: morning | 29 | 20 | 19 | 18 | 19 |
| By the end, 6 minutes: now | 18 | 16 | 15 | 15 | 15 |

The minute that brings most opens three or four chests after eight, and so does a windfall of a quarter of a planet's
gold. An earlier version of this file said one to three: the count was wrong. Three times the usual gold opens 35 or 36
of the 36 on planets of 8 minutes and 30 to 35 on planets of 6. A hero who spends does not hold more than about one
chest's price. On the first planet the fifth chest comes at 2:05 of 8 minutes and at 1:58 of 6; this morning it came at
1:56 and 1:45.

**Endless rounds.** With the faster step from planet 6 the chests by the end stay at 19 or 20 up to planet 30 on planets
of 8 minutes (13 to 15 on 6; four heroes 19 to 21, and 13 or 14). With the old straight step they would have been 24 on
planet 10 and 33 on planet 20.

A small chest (large: 3.6 times, rare: eight times), planets of 8 minutes: the 1st, 10th and 19th of the planet, for a
hero who bought 19 on each planet before. 0.6.0 and the morning at the planet's starting difficulty.

| Planet | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|
| 0.6.0 | 25 / 36 / 48 | 79 / 97 / 116 | 158 / 183 / 207 | 261 / 292 / 322 | 388 / 424 / 460 |
| Morning | 25 / 34 / 43 | 116 / 140 / 164 | 300 / 343 / 386 | 604 / 670 / 736 | 1054 / 1148 / 1242 |
| Now | 25 / 52 / 79 | 34 / 70 / 107 | 42 / 88 / 134 | 51 / 107 / 162 | 60 / 125 / 190 |

**What 100 saved gold is worth.** Within a planet a price moves only with what the hero buys. Landing on the second
planet, 100 gold paid for 1.3 first chests in 0.6.0, 0.9 in the morning, and would pay for 2.9 now. It does not get the
chance: the purse is emptied into experience on leaving.

**Leftover gold.** 100 gold is 50 experience leaving the first planet and 21 leaving the fifth. A purse of the boss's
pay is about two levels after the first planet and well under half a level later, because later levels cost much more.
At most three levels.

**The first two minutes.** The first chest still costs 25, the second 28. 85 chests of 100 are small ones (70 in
0.6.0), and each holds 1.38 units. A map of 36 chests has 4 large and 1.4 rare ones on average; about one map in four
has no rare chest at all. Nothing needs one.

### Groups and difficulties

Gold is split, so each hero of a group needs chests of their own: the map has 36 and about 22 more for every hero after
the first (58 for two, 101 for four). Chests affordable by each hero by the end, planets of 8 minutes (of 6 in
brackets):

| Planet | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|
| Solo, normal | 20 (18) | 18 (16) | 18 (15) | 19 (15) | 19 (15) |
| 2 heroes | 16 (14) | 16 (13) | 16 (13) | 17 (13) | 19 (14) |
| 4 heroes | 13 (11) | 14 (11) | 15 (11) | 17 (12) | 18 (13) |

The difficulties and the two modifiers that change `spawn_rate`, solo. "All": the hero kills all that comes. "As on
normal": the hero kills no more bodies than on normal.

| Planet | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|
| Calm, all | 19 (18) | 16 (15) | 16 (14) | 16 (13) | 16 (13) |
| Calm, as on normal | 21 (19) | 19 (17) | 20 (16) | 20 (16) | 21 (16) |
| Hard, all | 21 (19) | 20 (17) | 21 (17) | 22 (17) | 23 (17) |
| Hard, as on normal | 19 (18) | 17 (15) | 17 (14) | 17 (14) | 18 (14) |
| Merciless, all | 22 (20) | 22 (18) | 23 (19) | 25 (19) | 26 (20) |
| Merciless, as on normal | 18 (17) | 16 (15) | 16 (14) | 16 (13) | 16 (13) |
| Swarm, all | 21 (19) | 20 (17) | 20 (17) | 21 (17) | 22 (17) |
| Swarm, as on normal | 18 (17) | 17 (15) | 16 (14) | 17 (14) | 17 (14) |
| Mindless, all | 25 (22) | 24 (20) | 25 (20) | 26 (20) | 28 (21) |
| Mindless, as on normal | 17 (16) | 15 (14) | 14 (12) | 14 (12) | 14 (12) |

**The map of a group.** The first 36 chests, the other objects and the camps are placed the same for any number of
heroes. The extra chests come last, each hero's from a generator seeded by the level and the hero's ordinal, so any
order of joining gives the same places. One that finds no free place is left out.

### Cards that act on gold

Grave Coin, Beggar's Crown, Price of Blood (Ruda's shard), Coin Storm and the vow of poverty name sums of the first
planet. Each sum is times the planet's step, the same from landing to leaving (`MapObjects.card_gold`): 2 gold is 2.7,
3.4, 4.1 and 4.8 on planets 2 to 5, the 40 of the vow 54, 68, 82 and 96. Their texts show the sum of the planet in hand.
So each card is worth on every planet what [cards-2.md](cards-2.md) gives it (past planet 5 they follow the faster step
too). Before this, a sum that did not grow was worth 2.4 times less on the fifth planet. A mod's card that pays through
`pay` follows the step too.

### Saved runs

The count of bought chests in an old save is dropped: a run is saved on arriving at a planet, where nothing is bought
yet. The purse was emptied before that save, so no large one comes over. For the same reason a chest opened after the
arrival, an extra one too, is closed again when the save is gone on with. The save holds how many heroes the chests were
placed for (`party`; 1 in an old save), so the map comes back with the same chests before anyone joins.

## What a unit of value costs

In gold on the first planet, by the [ruler](../balance-units.md). `n` is the chests bought on the planet. Every row
takes the planet's step the same way.

| Source | Gold a unit | Against a chest, at n = 0 / 10 / 18 |
|---|---|---|
| Chest | 19 (18–20) × (1 + 0.12 n) | |
| Terminal (one of three, chosen) | 30–32 × (1 + 0.044 n) | +65% / +8% / −6% |
| Altar of chance, first try | 17 × (1 + 0.044 n) | −10% / −41% / −49% |
| Altar of chance, both cards, on average | 29 × (1 + 0.044 n) | +54% / +1% / −13% |
| Exchanger | swaps a card for one of its rarity: no new units | unchanged |
| Altar of blood, altar of challenge, camp caches | health or a fight | unchanged |

The terminal asks 30 / 95 / 190 / 575 gold on the first planet (30 / 65 / 100 / 290 before 28 December): 30 to 32 a
unit for every rarity. The altar's price grows 1.2 times with every try, the missed ones too, so its two cards cost 91
gold on average there.

## Levels

One knob: the first level takes 21 experience, was 30, and every further level follows it. With experience at 0.7 of the
first count a solo hero gained about 10 / 8 / 6 / 5 / 5 levels on planets 1–5; now about 10 / 10 / 10 / 7 / 5 on planets
of 8 minutes and 10 / 10 / 6 / 7 / 5 on planets of 6 (at most ten a planet).

## Lifesteal

Lifesteal takes its share of the whole hit, overkill included, and hits grow 16 to 80 times over planets 3 to 5, health
2
to 3 times. `lifesteal_cap` (2% of full health a second, 0: no end) holds what returns to a hero or an ally; both kinds
together, with no more than a second's worth saved up.

| Planet | 1 | 3 | 5 |
|---|---|---|---|
| Full health of the hero counted | 100 | 200 | 300 |
| One Leech Filter, no cap, health a minute | 120 | about 1900 | about 10000 |
| With the cap, on a target all the time | 120 | 240 | 360 |
| With the cap, on a target 60% of the time | 72 | 144 | 216 |
| Lost a minute before healing (6 to 8 minute planets) | 32 | 60–68 | 220–290 |

So on planet 5 one green card about matches what is taken or falls short of it; on planet 3 it still gives twice as
much.

A first Leech Filter (8% of 1500 damage a minute, 2 health a second) is whole only if the damage flows evenly: a hero
who
is on a target 60% of the time deals it at 3.3 health a second of lifesteal and gets 72 of the 120.

**What this does to the other cards, for a hero of 100 health** (none of them was changed): anything above 8% gives the
same as 8% at base numbers. Blood Circuit (`blood_circuit`, epic, 12%) is then worth the 2 units of a green card, not
the
3 it was priced at, below the epic's 2.4–3.8, until the hero has 150 health (about planet 2), where it is whole again.
Blood Debt (`vow_blood`, green, 12% and −30 health) has a cap of 1.4 health a second at first: about 0.2 units, not 1.8.
A second lifesteal card adds nothing until health grows.

## The four difficulties

Enemy health, blows and director income against normal at the same minute.

| Planet, minute | Calm | Hard | Merciless | Merciless before |
|---|---|---|---|---|
| 1, 4th: health / blows / numbers | 0.87 / 0.70 / 0.65 | 1.26 / 1.26 / 1.46 | 1.53 / 1.52 / 2.16 | 1.51 / 2.0 / 2.3 |
| 3, 4th | 0.67 / 0.59 / 0.57 | 1.44 / 1.42 / 1.57 | 1.88 / 1.88 / 2.42 | 1.84 / 2.0 / 2.8 |
| 5, 4th | 0.63 / 0.46 / 0.54 | 1.47 / 1.61 / 1.61 | 1.94 / 2.31 / 2.52 | 1.98 / 2.0 / 3.0 |

Merciless with its old numbers on the new curves would have had 2.7 times the health and 4.5 times the blows on the
fifth planet.

## Groups

Health the party has to kill a second, per hero (planet 1, minute 0, solo is 1).

| Planet, minute | 1 hero, before → after | 2 heroes | 4 heroes |
|---|---|---|---|
| 1, 2nd | 1.3 → 1.3 | 0.96 → 0.87 | 0.85 → 0.65 |
| 1, 4th | 1.7 → 1.9 | 1.3 → 1.3 | 1.3 → 1.0 |
| 1, 6th | 2.1 → 2.7 | 1.7 → 1.9 | 1.8 → 1.6 |
| 1, 8th | 2.6 → 3.7 | 2.1 → 2.6 | 2.4 → 2.3 |
| 3, 4th | 8.8 → 26 | 8.3 → 19 | 11 → 19 |
| 5, 4th | 30 → 150 | 30 → 114 | 42 → 114 |

Each hero of a group, against a solo hero at the same minute:

| Planet, minute | Damage taken a minute, 2 heroes, before → after | 4 heroes | One blow, 2 / 4 heroes, after |
|---|---|---|---|
| 1, 8th | 0.75 → 0.65 | 0.69 → 0.50 | 1.01 / 1.03 |
| 3, 4th | 0.80 → 0.71 | 0.79 → 0.63 | 1.07 / 1.22 |
| 5, 4th | 0.83 → 0.77 | 0.86 → 0.78 | 1.14 / 1.46 |

Against a solo hero groups are better off than before everywhere, and their enemies stay much tougher than they were.
In a group single blows are still harder, because its difficulty runs ahead, but fewer come at each hero.

## Boss health

Counted in [bosses.md](bosses.md).

## Every source of cards

Odds are white / green / epic / legendary in per cent, units are what one card is worth on average. Before: a green card
is 2 units, an epic 3, a legendary 9. After: 3, 6, 18.

| Source | Odds before | Odds after | Units before | Units after |
|---|---|---|---|---|
| Small chest | 80 / 14 / 5.3 / 0.7 | 87.7 / 9.3 / 2.7 / 0.3 | 1.30 | 1.38 |
| Large chest | 0 / 65 / 28.3 / 6.7 | 0 / 68 / 26 / 6 | 2.75 | 4.68 |
| Rare chest | 0 / 0 / 66.7 / 33.3 | the same | 5.00 | 10.00 |
| Cards enemies carry | 80 / 14 / 5.3 / 0.7 | 87.7 / 9.3 / 2.7 / 0.3 | 1.30 | 1.38 |
| Altar of blood | 80 / 14 / 5.3 / 0.7 | 87.7 / 9.3 / 2.7 / 0.3 | 1.30 | 1.38 |
| Altar of chance | 72 / 18.7 / 8 / 1.3 | 82.9 / 12.4 / 4 / 0.7 | 1.45 | 1.56 |
| Altar of challenge | 0 / 65 / 28.3 / 6.7 | 0 / 82.5 / 14.2 / 3.3 | 2.75 | 3.93 |
| Nest cache | 65 / 24 / 10 / 1 | 78.5 / 16 / 5 / 0.5 | 1.52 | 1.66 |
| Outpost cache | 0 / 55 / 36.7 / 8.3 | 0 / 77.5 / 18.3 / 4.2 | 2.95 | 4.18 |
| Terminal (odds of an offer) | 70 / 18.3 / 10 / 1.7 | 81.9 / 12.2 / 5 / 0.8 | 1.52 | 1.64 |
| Cache in the mire (3 a planet) | 52 / 40 / 0 / 8 | 69.3 / 26.7 / 0 / 4 | 2.04 | 2.21 |
| Settlers' store, Barren Fields (4) | 25 / 60 / 0 / 15 | 52.5 / 40 / 0 / 7.5 | 2.80 | 3.08 |
| Sealed hoard, Salt Waste | 0 / 70 / 0 / 30 | 0 / 85 / 0 / 15 | 4.10 | 5.25 |
| Well, root hoard, storm mother, great chest | 0 / 0 / 0 / 100 | 0 / 0 / 50 / 50 | 9.00 | 12.00 |
| Card from the director mod's task | 80 / 20 / 0 / 0 | 86.7 / 13.3 / 0 / 0 | 1.20 | 1.27 |
| Key's cache (relics pack) | 80 / 14 / 3.7 / 2.3 | 87.7 / 9.3 / 1.8 / 1.2 | 1.40 | 1.48 |
| Lost parcel (relics pack) | 60 / 25 / 13.3 / 1.7 | 75.8 / 16.7 / 6.7 / 0.8 | 1.65 | 1.81 |

The last two are set in `relics_pack.gd` together with the cards; the numbers here are what the rules of
[rarity.md](rarity.md) give. The exchanger gives the same rarity, so its odds do not change.

## Units a planet

A solo hero who buys the chests of the table above, clears both nests and the outpost, wins the altar of challenge,
takes every use of both altars of blood and buys all four cards of the altars of chance. Planets of 8 minutes.

| Planet | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|
| Chests, now | 41.7 | 37.6 | 37.6 | 39.7 | 39.7 |
| Camps, challenge, blood and chance, now | 19.7 | 19.7 | 19.7 | 19.7 | 19.7 |
| All, before 28 December | 60.5 | 52.9 | 58.6 | 56.7 | 51.0 |
| All, rarer cards (morning) | 64.0 | 56.0 | 61.6 | 59.6 | 53.9 |
| All, now | 61.4 | 57.3 | 57.3 | 59.4 | 59.4 |
| Change against before 28 December | +2% | +8% | −2% | +5% | +16% |

Planets 2 and 5 give more than before because the price starts again on each planet: late planets no longer pay for
every chest of the run. On planets of 6 minutes all five give 51 to 57. A planet with a sure legendary card adds 12.

## Assumptions

- About 40 units a planet from chests in the shares of the real packs, and heroes who kill what comes.
- Elites add to the damage taken through how often blows come; they are not in the blow tables.

## For the author

1. **Planet 2 is safer than the first one** (24–25% of health a minute against 32%), planet 3 about as hard
   (30–34%), planets 4 and 5 harder. Faster blows would raise the last planets further, so planet 2 is left as it is.
2. A hero with no defence can be killed by one blow: by the hardest ordinary one on the fifth planet, by a boss's on the
   fourth of 8-minute planets.
3. **The first planet's end is heavier:** a solo hero has 45% more health to get through a second at minute 8 than
   before. If that is too much, `1 + max(0.5 (d − 1), (d − 1)^1.5 − 0.4)` for enemy health gives +19% there: the old
   line up to about difficulty 1.9, then close to the new curve (6.1 against 6.5 at 4.1, 22.4 against 22.8 at 8.8).
   It takes a change of `Dials.enemy_health_growth`, not only of the rules.
4. Kill speed on planet 5 is 3.7 times the start on planets of 6 minutes (2.8 on 8), a little past the 3 asked for.
5. **The fifth planet of 8 minutes gives 16% more units than before 28 December.** `price_per_planet` 0.45 instead of
   0.35 would give 18 chests there instead of 19 (+12%) and 14 instead of 15 on planets of 6 minutes.
6. The terminal is 65% dearer a unit than a chest at a planet's start, even with it at about the 12th chest and cheaper
   after: its price grows 4.4% a chest, the chest's 12%. `price_growth` 0.053 of the terminal and the altar of chance
   would keep the old relation.
7. Lifesteal: see its section. Blood Circuit and Blood Debt are under their price while health is low.
8. A mod's own health rule of 0.5 now means 0.5 (d − 1)^1.5, not 0.5 (d − 1): set the power to 1 for the old line.
9. The mod API is 1.32 now, for `price_follows`, `per_player` of a group of objects and the new rules. Defaults that
   changed with it: `kill_gold_exponent` 0, `gold_to_xp` 0.5, the price of an object no longer follows the difficulty.
10. Extra sources (free and paid) bring 20 units a planet beyond the chests (16.5 before 28 December), and a planet's
    own ones up to 12 more. If heroes grow too fast, look there.
11. **Sources without white cards rose more than 25%.** [rarity.md](rarity.md) halves their legendary and epic odds and
    gives the rest to green, and says each stays within 25% of its old units. The rule does not do that: the altar of
    challenge gives +43%, the outpost cache +42%, the salt hoard +28%. The odds here follow the rule. To keep within
    25% the altar of challenge would need about 94 / 4 / 2 (green / epic / legendary), 3.4 units.
12. A sure legendary card gives 12 units, +33%, and is as often an epic one. The chests that hold it keep the colour
    of a legendary card.
13. Cards on enemies are worth 6% more on average, and the rare ones among them hit twice as hard as before.
14. A map without a rare chest is now common (one in four), and one with no large chest rare (one in seventy).
15. Four heroes now see about 100 chests on a map. `per_player` of the group `chest` (0.6) sets how many are added.
16. Clearing out all 36 is out of reach for a solo hero, so there is now always something left to choose.
17. Bosses and camps pay plain gold while the waves' kills pay by the crowd, so late in a planet they are the big lumps.
    The richest minute opens three or four chests. If that is too much, lower the outpost's and the boss's `gold`.
18. A kill pays at most 3 times its gold, which leaves a group its whole share (four heroes 2.3, eight 2.9). The table of
    groups was counted with a limit of 1.5: without it four heroes afford about one chest more each on planets 1 and 2.
19. A hero who kills all of a mindless crowd affords up to 28 of 36 chests on planet 5 of 8 minutes.
20. Planets of 6 minutes give a solo hero 15 chests from the third planet on, and 13 in endless rounds from planet 10.
