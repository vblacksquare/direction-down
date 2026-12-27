# The pace of a run

The part of the [rebalance](README.md) that covers the growth of enemies, gold and what gold buys. **Everything here is
arithmetic: nothing was played, run or tested.** Numbers are for a solo hero of middling skill on normal unless said.

## What changed

| What | Before | After |
|---|---|---|
| Enemy health, times the definition's (`d` = difficulty) | 1 + 0.5 (d − 1) | 1 + (d − 1)^1.5 |
| Enemy blows | did not grow | 1 + 0.07 (d − 1)^2 |
| `difficulty_per_player`, `director_rate_per_player` | 0.3, 0.35 | 0.1, 0.25 |
| Hard: growth of the threat, enemy damage | 1.35, 1.4 | 1.2, 1.25 |
| Merciless: growth of the threat, enemy damage | 1.7, 2.0 | 1.35, 1.5 |
| Power of the difficulty in prices and container gold | 1.25 (chests 0.5) | 1, as kill gold |
| A chest's price per chest the player has bought | +5% | +6% |
| Terminal: price of the legendary card | 150 | 290 |
| Terminal and altar of chance | did not follow the purchases | +3% per chest bought |
| Altar of chance: first try, and each next one | 17, ×1.4 | 12, ×1.2 |
| Guards of the altar of challenge, the storm clutches' brood | 1 + 0.4 (d − 1) health | as any enemy |

Both growth curves are rules (`enemy_health_per_difficulty`, `enemy_health_difficulty_power`,
`enemy_damage_per_difficulty`, `enemy_damage_difficulty_power`) behind `Dials.enemy_health_growth` and
`Dials.enemy_damage_growth`. What the damage growth touches: blows, shots and casts of enemies at players and their
allies, **bosses included**, and also the bursts that dead elites and enemies leave and the city watch's shells: they
are enemies' and hurt the heroes' side only. Not: damage over time (burning, poison), what an item deals by itself,
hazards of the level that hurt everybody, anything a hero or an ally does. The health of bosses is theirs (`health_per_difficulty`), counted in [bosses.md](bosses.md).

## By planet

At the start of each planet. Hero damage and toughness are the model's of the README, and so are the difficulties,
which answer to planets of 5 to 8 minutes. With planets of 8 minutes planets 2–5 start at 2.6 / 4.8 / 7.4 / 10.4:
enemy health 3.1 / 8.3 / 17 / 30, kill speed 1.5 / 1.7 / 1.9 / 2.3, blows 1.2 / 2.0 / 3.8 / 7.2.

| Planet | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|
| Difficulty | 1.0 | 2.1 | 4.1 | 6.2 | 8.8 |
| Enemy health, before | 1 | 1.55 | 2.55 | 3.6 | 4.9 |
| Enemy health, after | 1 | 2.15 | 6.46 | 12.9 | 22.8 |
| Kill speed against the start, before | 1 | 3.0 | 5.5 | 9.2 | 13.9 |
| Kill speed against the start, after | 1 | 2.2 | 2.2 | 2.6 | 3.0 |
| Enemy blows | 1 | 1.08 | 1.67 | 2.89 | 5.26 |
| Health lost a minute, share against planet 1, before | 1 | 0.21 | 0.14 | 0.12 | 0.10 |
| Health lost a minute, share against planet 1, after | 1 | 0.23 | 0.23 | 0.34 | 0.55 |

A blow of a spider / wisp fireball / golem boulder (6 / 7 / 16, before the hero's defences; the fireball's burning is not
counted), in per cent of health. The worst ordinary blow is the hollow maul's, 30.

| Planet | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|
| Unarmoured hero of 100, before | 6 / 7 / 16 | the same | the same | the same | the same |
| Unarmoured hero of 100, after | 6 / 7 / 16 | 6.5 / 7.6 / 17 | 10 / 12 / 27 | 17 / 20 / 46 | 32 / 37 / 84 |
| Hero of the model, before | 6 / 7 / 16 | 0.8 / 0.9 / 2.2 | 0.3 / 0.4 / 0.8 | 0.2 / 0.2 / 0.4 | 0.1 / 0.1 / 0.3 |
| Hero of the model, after | 6 / 7 / 16 | 0.9 / 1.0 / 2.3 | 0.5 / 0.6 / 1.3 | 0.5 / 0.5 / 1.2 | 0.5 / 0.6 / 1.4 |
| Hollow maul on the unarmoured, after | 30 | 33 | 50 | 87 | 158 |

The maul takes 32% at difficulty 2 and 49% at difficulty 4, inside a third and a half. From difficulty 6.8 (the fourth
planet) it kills a hero of 100 who took nothing for defence.

## Planets 1 and 2 by the minute

A single point of difficulty means most on the first planet, where the hero has few cards: kill speed still rises all the
way, so there is no wall, but the end of the planet is tougher than it was. Planet 1 is taken to last 8 minutes.

| Planet, minute | 1: 2 | 1: 4 | 1: 6 | 1: 8 | 2: 2 | 2: 4 | 2: 6 | 2: 8 |
|---|---|---|---|---|---|---|---|---|
| Difficulty | 1.3 | 1.6 | 1.9 | 2.2 | 3.0 | 3.36 | 3.72 | 4.08 |
| Enemy health, before | 1.15 | 1.30 | 1.45 | 1.60 | 2.00 | 2.18 | 2.36 | 2.54 |
| Enemy health, after | 1.16 | 1.46 | 1.85 | 2.31 | 3.83 | 4.63 | 5.49 | 6.41 |
| Enemy blows, after | 1.01 | 1.03 | 1.06 | 1.10 | 1.28 | 1.39 | 1.52 | 1.66 |
| Hero damage (model) | 1.45 | 2.29 | 3.37 | 4.69 | 6.09 | 8.40 | 11.1 | 14.1 |
| Kill speed, before | 1.26 | 1.76 | 2.32 | 2.93 | 3.04 | 3.85 | 4.70 | 5.56 |
| Kill speed, after | 1.24 | 1.56 | 1.82 | 2.02 | 1.59 | 1.82 | 2.02 | 2.20 |

## Gold

Income: kill gold from the experience table of [balance.md](../balance.md) times the difficulty, plus about 200 gold of
containers and 170 of camps a planet at difficulty 1; 85% of it goes into chests (36.5 gold on average at first), planets
take 7.5 minutes, the purse is emptied at the end of each.

| Planet | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|
| Income, before | 3700 | 8400 | 22100 | 40000 | 55700 |
| Income, after | 3600 | 8100 | 21200 | 38300 | 52900 |
| Chests of 36, before | 35 | 32 | 36 | 36 | 36 |
| Chests of 36, after | 27 | 20 | 22 | 21 | 18 |
| Left in the purse, before | 70 | 260 | 3600 | 9700 | 11400 |
| Left in the purse, after | 150 | 400 | 150 | 1300 | 220 |

| Share of income not spent on chests | Chests a planet, after |
|---|---|
| 15% | 27 / 20 / 22 / 21 / 18 |
| 25% | 25 / 19 / 20 / 20 / 16 |
| 40% | 21 / 17 / 18 / 18 / 15 |
| 15%, and 30% more income | 33 / 23 / 25 / 24 / 20 |

A small chest (large: twice, rare: four times), at the planet's starting difficulty, when the player has bought 21 on
every planet before:

| Planet: which chests of the run | 1: 1st–21st | 2: 22nd–42nd | 3: 43rd–63rd | 4: 64th–84th | 5: 85th–105th |
|---|---|---|---|---|---|
| Before | 25–50 | 74–110 | 160–210 | 260–320 | 390–460 |
| After | 25–55 | 120–180 | 360–480 | 740–920 | 1330–1600 |

## What a unit of value costs

In gold at difficulty 1, by the [ruler](../balance-units.md). `n` is the chests bought.

| Source | Gold a unit | Against a chest |
|---|---|---|
| Chest | 19 (18–20) × (1 + 0.06 n) | |
| Terminal (one of three, chosen) | 30–33 × (1 + 0.03 n) | +60% at n = 0, +30% at 10, +5% at 37, −5% at 73 |
| Altar of chance | 18 on the first try, about 22 over both wins, × (1 + 0.03 n) | +15% at n = 0, −8 to −23% at 10, down to −40% at 73 |
| Exchanger | swaps a card for one of its rarity: no new units | unchanged |
| Altar of blood, altar of challenge, camp caches | health or a fight | unchanged |

The terminal's legendary card was 16.7 a unit, about half of any other card; it is 32 now.

Prices of cards that act on gold (`MapObjects.price`: the relics pack, the vows pack, gold given by items) grow with the
difficulty itself now, not its 1.25th power.

## Levels

No rule of experience changes. By the experience table a solo hero still gains about 10 / 10 / 9 / 7 / 5 levels on
planets 1–5 (at most ten), and leftover gold adds under a quarter of a level a planet (up to half before).

## The four difficulties

Enemy health, blows and director income against normal at the same minute.

| Planet, minute | Calm | Hard | Merciless | Merciless before |
|---|---|---|---|---|
| 1, 4th: health / blows / numbers | 0.87 / 0.69 / 0.65 | 1.26 / 1.26 / 1.46 | 1.53 / 1.53 / 2.16 | 1.51 / 2.0 / 2.3 |
| 3, 4th | 0.67 / 0.53 / 0.58 | 1.44 / 1.50 / 1.57 | 1.88 / 2.07 / 2.42 | 1.84 / 2.0 / 2.8 |
| 5, 4th | 0.63 / 0.42 / 0.54 | 1.47 / 1.67 / 1.61 | 1.94 / 2.44 / 2.52 | 1.98 / 2.0 / 3.0 |

Merciless with its old numbers on the new curves would have had 2.7 times the health and 4.9 times the blows on the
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
| 1, 8th | 0.75 → 0.66 | 0.69 → 0.52 | 1.02 / 1.06 |
| 3, 4th | 0.80 → 0.73 | 0.79 → 0.68 | 1.10 / 1.32 |
| 5, 4th | 0.83 → 0.78 | 0.86 → 0.82 | 1.16 / 1.53 |

Against a solo hero groups are better off than before everywhere, and their enemies stay much tougher than they were.
In a group single blows are still harder, because its difficulty runs ahead, but fewer come at each hero.

## Boss health wanted (for the bosses' wave)

For a fight of 60–100 s: a lone hero's 35 damage a second (14 units) times the model's damage at the end of the planet,
60% of the time on target.

| Planet | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|
| Difficulty at the boss | 2.1 | 3.45 | 5.7 | 8.0 | 10.8 |
| 60–100 s | 6–10k | 18–29k | 42–69k | 86–143k | 155–258k |
| 1200 × (1 + 4.5 (d − 1)^1.5) | 7.6k | 22k | 56k | 101k | 167k |
| Rotten Tree now | 12k | | 55k | | 136k |

So: a base near 1200, `health_per_difficulty` 4.5, `health_difficulty_power` 1.5. A boss's hardest blow (46) becomes
about 50 / 65 / 115 / 200 / 350: 3–7% of the model hero's health, but death for one with no defence from the third planet.
With planets of 8 minutes the bosses stand at difficulty 2.2 / 4.1 / 6.4 / 9.3 / 12.6 and the formula gives 8k / 30k /
70k / 130k / 215k, within or just over the range.

## Assumptions

- The model's damage and toughness (40 units a planet, 35% of them on toughness), and heroes who kill what comes, so the
  experience and kill gold measured with the old health still hold.
- Elites add about 10% to the damage taken from difficulty 3.4; they are not in the tables.

## For the author

1. **Late planets are still safer than the first one.** Health lost a minute, as a share, is 0.23 of planet 1's on
   planets 2–3 and 0.55 on planet 5 (before: 0.10–0.21). Closing the gap by damage alone needs blows 5, 7, 9 and 10 times
   planet 1's on planets 2–5 (they are 1.1, 1.7, 2.9 and 5.3 now), which kills in one hit. What is left has to come from
   more enemies (the director's income) or from less toughness in the cards.
2. Without any defence a hero can be killed by one blow: by the hardest ordinary ones from the fourth planet, by a
   boss's from the third.
3. **The first planet's end is heavier:** a solo hero has 45% more health to get through a second at minute 8 than
   before. If that is too much, `1 + max(0.5 (d − 1), (d − 1)^1.5 − 0.4)` for enemy health gives +19% there: the old
   line up to about difficulty 1.9, then close to the new curve (6.1 against 6.5 at 4.1, 22.4 against 22.8 at 8.8).
   It takes a change of `Dials.enemy_health_growth`, not only of the rules.
4. Planet 1 gives 25–27 chests (target 18–24) and planet 5 16–18: one growth per chest cannot fit both exactly.
5. The terminal is about 60% dearer a unit than a chest at the start of a run, beyond the 30% asked for until about the
   tenth chest: call it the price of choosing, or lower it.
6. Extra sources (free and paid) bring some 15 units a planet beyond the model's 40; if heroes grow too fast, look there.
7. A mod's own health rule of 0.5 now means 0.5 (d − 1)^1.5, not 0.5 (d − 1): set the power to 1 for the old line.
8. The mod API is 1.32 now, for `price_follows` and the three new rules.
