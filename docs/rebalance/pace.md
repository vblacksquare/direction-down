# The pace of a run

The part of the [rebalance](README.md) that covers the growth of enemies, gold and what gold buys. **Everything here is
arithmetic: nothing was played, run or tested.** Numbers are for a solo hero of middling skill on normal unless said.
Cards of the higher rarities became rarer and stronger on 28 December ([rarity.md](rarity.md)), and gold was remade
the same day: prices and pay now climb curves. On 29 December the growth of enemies and the four difficulties were
fitted to the units a hero holds ("The threat in units"). What follows is the state after all of it.

## The names moved a step

Later on 29 December the difficulties moved a step, and merciless became new. **The rest of this file, its tables
included, keeps the names of before**:

| In this file | In the game now | Enemies / damage / health / growth of the threat |
|---|---|---|
| Calm | gone | |
| Normal | `calm` | 1 / 1 / 1 / 1 |
| Hard | `normal` | 1.2 / 1.15 / 1.1 / 1.3 |
| Merciless | `hard` | 1.5 / 1.3 / 1.15 / 1.5 |
| | `merciless` | 2 / 1.6 / 1.3 / 3 |

E is 50 on it at minute 0. The new merciless, one hero, counted as below, with the hero's units of the other difficulties:

| Planet | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|
| Difficulty at the end, 8 minutes | 4.6 | 9.8 | 16.5 | 24.6 | 34.2 |
| E at the end, 8 minutes | 193 | 327 | 479 | 661 | 892 |
| H / E, middle / end, 8 minutes | 0.18 / 0.26 | 0.25 / 0.27 | 0.25 / 0.26 | 0.24 / 0.25 | 0.23 / 0.23 |
| H / E, middle / end, 6 minutes | 0.19 / 0.28 | 0.27 / 0.30 | 0.29 / 0.31 | 0.29 / 0.29 | 0.27 / 0.27 |
| Boss of 1450 at the end, 8 minutes, seconds | 389 | 454 | 468 | 425 | 380 |
| Its hardest blow (32), no armor | 87 | 124 | 166 | 212 | 262 |

From the second planet on a hero with 100 health and no defence dies of a boss's hardest blow. The first boss on
merciless, by the minute it is called (health of 1450, solo; before is the old merciless, `hard` now):

| Minute | 1 | 2 | 4 | 6 | 8 |
|---|---|---|---|---|---|
| Before | 2.7k | 4.3k | 8.1k | 12.5k | 17.4k |
| After | 4.8k | 9.1k | 19.7k | 32.1k | 45.7k |

A boss called at once is still close to its health at difficulty 1, whatever the growth. Kills the waves send pay by the
difficulty (`Dials.director_scarcity`), so on merciless a kill also brings more gold and experience: 1.3 times at the end
of the first planet. That is not in the hero's units above.

## What changed

| What | Before | After |
|---|---|---|
| Enemy health, times the definition's (`d` = difficulty) | 1 + 0.5 (d − 1) | 1 + 1.8 (d − 1)^1.15 |
| Enemy blows | did not grow | 1 + 0.25 (d − 1)^0.8 |
| Director's income a second (lone hero) | 1.25 + 1.25 d | 1.25 + 1.25 (1 + (d − 1)^0.45) |
| `difficulty_per_player`, `director_rate_per_player` | 0.3, 0.35 | 0.1, 0.25 |
| Calm: enemies / damage / health / growth of the threat | 0.7 / 0.7 / 1 / 0.7 | 0.85 / 0.85 / 0.9 / 0.75 |
| Hard: the same four | 1.4 / 1.4 / 1.15 / 1.35 | 1.2 / 1.15 / 1.1 / 1.3 |
| Merciless: the same four | 2 / 2 / 1.3 / 1.7 | 1.5 / 1.3 / 1.15 / 1.5 |
| Power of the difficulty in prices and in the gold paid | 1.25 (chests 0.5), kills 1 | none |
| A chest's price with `n` chests bought in the run | × (1 + 0.05 n) | × (1 + 0.05 n + 0.7 (n / 20)^4) |
| Gold paid on planet `p` of the run | grew with the difficulty | × 0.7 (1 + 0.2 (p − 1) + 0.3 (p − 1)^2.5) |
| Gold for a kill | enemy's × difficulty | enemy's ÷ crowd × scarcity for what the waves send, plain for the rest |
| Gold a card pays, keeps or asks for | grew with the difficulty | the planet's pay step |
| Leftover gold into experience | ÷ difficulty × 0.3, three levels at most | ÷ the pay step × 0.125, one at most |
| Chests for each player after the first | none | +60% of 36 |
| Terminal: price of the legendary card | 150 | 575 |
| Chests: weights of small / large / rare, prices of large and rare | 70 / 22 / 8, 50, 100 | 85 / 11 / 4, 90, 200 |
| Terminal, altar of chance, exchanger | did not follow the purchases | the chest's curve, by chests bought |
| Altar of chance: first try, and each next one | 17, ×1.4 | 12, ×1.2 |
| Lifesteal of a hero or an ally | no end | 2% of full health a second (`lifesteal_cap`) |
| Price of level `L` | 30 (1 + 0.15 (L − 1)), up to ×6 by level 60 | 25, ×8 by level 4, × (1 + ((L − 1) / 20)^2) |
| Experience for a kill the waves or an alarm sent | the enemy's, whatever the crowd | ÷ crowd, as its gold |
| Experience in a group (`xp_split`) | each gets worth ÷ (1 + 0.35 (n − 1)) | shared out evenly |
| Levels one kill can bring; levels a planet at the full pace | any; 10 | one; 12 |
| Guards of the altar of challenge, the storm clutches' brood | 1 + 0.4 (d − 1) health | as any enemy |

The curves are rules (`enemy_health_per_difficulty`, `enemy_health_difficulty_power`, `enemy_damage_per_difficulty`,
`enemy_damage_difficulty_power`, `director_rate_base`, `director_rate_per_difficulty`, `director_rate_difficulty_power`)
behind `Dials.enemy_health_growth`, `Dials.enemy_damage_growth` and `Dials.director_rate`. What the damage growth
touches: blows, shots and casts of enemies at players and their allies, **bosses included**, and also the bursts that
dead elites and enemies leave and the city watch's shells: they are enemies' and hurt the heroes' side only. Not: damage
over time (burning, poison), what an item deals by itself, hazards of the level that hurt everybody, anything a hero or
an ally does. The health of bosses is theirs (`health_per_difficulty`), counted in [bosses.md](bosses.md).

## The threat in units

The threat grows with time and is counted in the unit of the cards ([balance-units.md](../balance-units.md)), so that it
stands next to what a hero collects.

**The hero's units, H.** What a planet offers (the chests a solo hero can pay for and every other source, "Units a
planet"), of which the hero takes 70% by value, spread evenly over the planet's time, plus the levels, 1 unit each.
On planets of 8 minutes he ends the five planets with 50, 89, 126, 164 and 201 units; on planets of 6 minutes with 47,
84, 120, 155 and 190.

**The monsters' units, E** (`Threat.power(difficulty, players)`): how many units a hero would need to stand against
what comes now as the hero of the start, with none, stands against the first planet.

    bodies = income(d) / income(1) × spawn_rate × (1 + 0.25 (n − 1)) / n
    k      = cards an enemy carries on average
    health = enemy health(d) × bodies × (1 + 0.017 k)        (health that comes a second)
    harm   = enemy blows(d) × bodies × (1 + 0.036 k) (1 + 0.006 k) (1 + 0.026 k)        (health taken a minute)
    E = (D⁻¹(health) + T⁻¹(harm)) / 2

`D(units)` is what a hero with so many units deals to a lone enemy and `T(units)` what he bears, next to none: the
model of the real packs used all through this file. A sixth of the units are levels (+4% damage a unit of level), the
rest cards `c`:

    D = (1 + 0.0136 c) (1 + 0.04 levels) ((1 + 0.00373 c)^3 (1 + 0.0056 c) + 0.0169 c (1 + 0.00373 c))
    T = (1 + 0.0126 c) (1 + 0.0121 c)

Mods' hooks and cards are left out. The threat tip in the HUD says E: "Enemy power: 85".

### What an enemy's card gives

An enemy rolls a rarity (white, green and epic are all it can get: 88, 9 and 3 in 100), a pack among those with such a
card, and a card of it. Those it may carry are the standard stat cards of the base pack that do something for it and
the cards of the Harvest and Brink packs that do not say otherwise. What one card gives on average:

| Share of one card | What it is made of | A card |
|---|---|---|
| Damage | +10% damage cards 0.6%; +40% under half health 1.5% and +25% against a hurt hero 0.4%, both taken at a quarter of the blows; damage over time about 1% | 3.6% |
| Crits | +10% crit chance, a crit doubles a blow | 0.6% |
| Haste | attack speed cards 1.1%; +40% under half health, a quarter of the time, 1.5% | 2.6% |
| Health | 0.44 armor, 2.6% more health against steel; counted against the two heroes of three who strike with it | 1.7% |

An enemy carries no card at difficulty 1, 1.8 on average at 4 and 9.6 at 12.6 (the end of the fifth planet of 8
minutes), when its cards add 78% to its harm and 16% to its health.

### The targets

H / E from the middle of the first planet to the end of the fifth: 1.5 on calm, 1.0 on normal, 0.67 on hard, 0.5 on
merciless, within about 15% from the second planet on. The first planet is a ramp: at minute 0 the hero has nothing
and E is already 12 on hard, 26 on merciless, 16 with the modifier `swarm` and 67 with `mindless` (0 on calm and
normal), and calm is over its target to the end of that planet.

| H / E, at the middle and the end of each planet | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|
| Calm, 8 minutes | 2.63 / 2.33 | 1.69 / 1.73 | 1.49 / 1.51 | 1.35 / 1.39 | 1.28 / 1.34 |
| Normal, 8 minutes | 0.92 / 1.14 | 1.00 / 1.06 | 0.96 / 0.98 | 0.91 / 0.94 | 0.89 / 0.92 |
| Hard, 8 minutes | 0.52 / 0.71 | 0.66 / 0.73 | 0.66 / 0.69 | 0.65 / 0.67 | 0.63 / 0.65 |
| Merciless, 8 minutes | 0.35 / 0.50 | 0.49 / 0.53 | 0.50 / 0.53 | 0.50 / 0.51 | 0.48 / 0.49 |
| Calm, 6 minutes | 3.92 / 2.99 | 1.98 / 2.05 | 1.74 / 1.77 | 1.58 / 1.63 | 1.47 / 1.54 |
| Normal, 6 minutes | 1.06 / 1.32 | 1.14 / 1.22 | 1.10 / 1.13 | 1.04 / 1.07 | 1.01 / 1.05 |
| Hard, 6 minutes | 0.56 / 0.78 | 0.74 / 0.80 | 0.75 / 0.77 | 0.73 / 0.76 | 0.72 / 0.74 |
| Merciless, 6 minutes | 0.37 / 0.55 | 0.55 / 0.60 | 0.55 / 0.58 | 0.56 / 0.58 | 0.56 / 0.57 |

E at the end of each planet of 8 minutes: calm 21, 52, 84, 118, 150; normal 43, 84, 129, 173, 220; hard 70, 123, 182,
243, 309; merciless 98, 167, 238, 320, 409.

### The waves

E and H / E are of **the first wave of a planet**, not of its average minute. A planet's waves grow from the first
wave's size at its start to about 1.5 times it in the middle and twice at its end (`SpawnWaves`). Every planet has the
same ones, so they are not in the number, and "level" means level with a wave of the first one's size. Over the whole
planet a hero on normal stands at about 0.55 on the first planet and 0.75 on the later ones, on hard at about 0.53 and
on merciless at about 0.4. H / E with the waves counted in as more bodies (× 1.5 in the middle, × 2 at the end):

| H / E in a wave, at the middle and the end of each planet of 8 minutes | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|
| Calm | 0.93 / 0.88 | 1.10 / 0.94 | 1.08 / 0.92 | 1.03 / 0.90 | 1.01 / 0.90 |
| Normal | 0.52 / 0.58 | 0.72 / 0.65 | 0.73 / 0.64 | 0.72 / 0.64 | 0.71 / 0.64 |
| Hard | 0.34 / 0.41 | 0.50 / 0.47 | 0.52 / 0.47 | 0.52 / 0.47 | 0.51 / 0.46 |
| Merciless | 0.25 / 0.31 | 0.38 / 0.36 | 0.40 / 0.37 | 0.41 / 0.36 | 0.40 / 0.35 |

### Lingering costs

The threat follows the time and a planet's chests hardly do. On normal, with the chests and levels the longer time
buys (22, 14, 13, 13 and 14 chests a planet of 12 minutes, against 19, 13, 11, 12 and 12 of 8):

| Normal, H / E at the end of planet | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|
| Planets of 6 minutes | 1.32 | 1.22 | 1.13 | 1.07 | 1.05 |
| Planets of 8 minutes | 1.14 | 1.06 | 0.98 | 0.94 | 0.92 |
| Planets of 12 minutes | 0.98 | 0.90 | 0.86 | 0.80 | 0.76 |

Planets of 6 minutes leave a hero 5 to 32% ahead of level, planets of 12 minutes 2 to 24% behind it, 12 to 17% behind
where a hero of 8-minute planets stands.

Before 29 December the same count gave on normal 1.5 on the first planet and 0.42 on the fifth, and on merciless 0.43
falling to 0.17: enemies' numbers grew seven times over the run, their health ever faster, and their blows hardly at
all early and five times late.

## By planet

At the start and the end of each planet of 8 minutes, solo, normal. Health and blows are what the difficulty does,
before the enemy's own cards; kill speed and health lost count the cards.

| Planet | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|
| Difficulty | 1 → 2.2 | 2.6 → 4.1 | 4.8 → 6.4 | 7.4 → 9.3 | 10.4 → 12.6 |
| Hero's units | 0 → 50 | 50 → 89 | 89 → 126 | 126 → 164 | 164 → 201 |
| Enemy health | 1 → 3.2 | 4.2 → 7.6 | 9.3 → 14 | 16 → 21 | 25 → 31 |
| Enemy blows | 1 → 1.29 | 1.37 → 1.61 | 1.72 → 1.97 | 2.10 → 2.36 | 2.51 → 2.78 |
| Numbers | 1 → 1.54 | 1.62 → 1.83 | 1.91 → 2.07 | 2.15 → 2.29 | 2.37 → 2.51 |
| Hero damage, lone enemy | 1 → 5.6 | 5.6 → 15 | 15 → 30 | 30 → 57 | 57 → 99 |
| Toughness | 1 → 2.3 | 2.3 → 3.7 | 3.7 → 5.2 | 5.2 → 7.2 | 7.2 → 9.4 |
| Kill speed against the start | 1 → 1.7 | 1.3 → 1.9 | 1.5 → 2.1 | 1.7 → 2.4 | 2.0 → 2.7 |
| Health lost a minute, % of full | 32 → 28 | 32 → 29 | 33 → 34 | 39 → 38 | 43 → 42 |

The same for planets of 6 minutes: difficulty 1, 2.3, 3.9, 5.9 and 8.3 on landing; health lost 32, 30, 28, 31 and 34%
on landing; kill speed 2.0 to 3.2 at the end of each planet.

A blow of a spider / wisp fireball / golem boulder (6 / 7 / 16, before the hero's defences and the enemy's cards; the
fireball's burning is not counted), in per cent of health, at the start of each planet of 6 minutes. The worst ordinary
blow is the hollow maul's, 30.

| Planet | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|
| Unarmoured hero of 100 | 6 / 7 / 16 | 7.8 / 9.1 / 21 | 9.5 / 11 / 25 | 11 / 13 / 30 | 13 / 16 / 36 |
| Hero with the toughness above | 6 / 7 / 16 | 3.5 / 4.1 / 9.4 | 2.7 / 3.1 / 7.2 | 2.2 / 2.6 / 6.0 | 1.9 / 2.3 / 5.2 |
| Hollow maul on the unarmoured | 30 | 39 | 48 | 57 | 67 |

No ordinary blow kills a middling hero. The maul kills a hero of 100 who took nothing for defence only from difficulty
17.3 on normal (never in five planets), 13.6 on hard (the end of the fifth planet of 8 minutes) and 10.9 on merciless
(the fourth). An enemy with a Targeting Module can crit, which doubles these: rare, and it takes the maul late in a
run to kill with it.

## Planets 1 and 2 by the minute

Planets of 8 minutes, solo, normal.

| Planet, minute | 1: 2 | 1: 4 | 1: 6 | 1: 8 | 2: 2 | 2: 4 | 2: 6 | 2: 8 |
|---|---|---|---|---|---|---|---|---|
| Difficulty | 1.3 | 1.6 | 1.9 | 2.2 | 3.0 | 3.36 | 3.72 | 4.08 |
| Hero's units | 12 | 25 | 37 | 50 | 60 | 69 | 79 | 89 |
| Monsters' units | 17 | 27 | 35 | 43 | 62 | 69 | 76 | 84 |
| Enemy health | 1.45 | 2.0 | 2.6 | 3.2 | 5.0 | 5.8 | 6.7 | 7.6 |
| Enemy blows | 1.10 | 1.17 | 1.23 | 1.29 | 1.44 | 1.50 | 1.56 | 1.61 |
| Kill speed | 1.2 | 1.3 | 1.5 | 1.7 | 1.4 | 1.6 | 1.7 | 1.9 |
| Health lost a minute, % | 36 | 33 | 31 | 28 | 31 | 30 | 29 | 29 |

## Gold

### Why it lost its value

In the middle of a planet a hero could suddenly open everything. Three things multiplied each other:

- a kill paid the enemy's gold **times the difficulty of that moment**, and the director's income grows with the
  difficulty too, so gold a minute grew about as its square;
- the waves double the crowd by the seventh or eighth minute, and every body paid in full;
- camps and containers paid more with the difficulty, on top.

Elites and the boss are large but rare; they were not the cause.

### The rule

- **A price rises with what its buyer has bought in the run.**
  `price = first price × (1 + 0.05 n + 0.7 (n / 20)^4)`, `n` chests bought: a straight part, then a bend that takes
  over at about the 20th chest. The count is never reset. The terminal, the altar of chance and the exchanger follow the
  same curve by the same count, so they keep their distance to a chest all run. Rules `price_step`, `price_bend`,
  `price_bend_at`, `price_bend_power`; an object takes the curve with `price_curve: true`.
- **Pay climbs by planet.** What kills, containers, camps and altars pay is the plain sum × 0.7 ×
  `(1 + 0.2 b + 0.3 b^2.5)` with `b` planets left behind: 1, 1.5, 3.1, 6.3 and 11.4 times the first planet's pay. It is
  fixed for a planet. Rules `gold_pay_start`, `gold_pay_step`, `gold_pay_bend`, `gold_pay_bend_power`.
- **Prices always grow faster than pay.** At the start of planets 1 to 5 a small chest asks 25, 63, 180, 453 and 1095
  (planets of 8 minutes; 2313 at the end of the fifth): ×2.5, 2.9, 2.5, 2.4 a planet against the pay's ×1.5, 2.1,
  2.0, 1.8. It holds between any two planets up to the thirtieth.
- **No gold follows the difficulty.**
- **Gold follows the threat, not the number of bodies.** A kill of an enemy the waves or an alarm sent pays the enemy's
  gold ÷ crowd. The crowd is the size of the waves now × the square root of the dial `spawn_rate` × (1 + 0.25 (n − 1))
  ÷ n for n living heroes: 1 for a lone hero on normal in a planet's first wave. Such a kill pays at most 3 times and
  at least a quarter of the plain gold. The square root is there because not all of a bigger crowd falls.
- **Fewer bodies than a straight line are paid for.** The director's income bends with the difficulty, but gold and
  experience are counted as if it grew in a straight line: such a kill pays `(1.25 + 1.25 d) / (1.25 + 1.25 (1 +
  (d − 1)^0.45))` times more on top, 1 at the start and 2.7 at difficulty 12.6 (`Dials.director_scarcity`). So on normal
  gold and experience a minute, and every table of them here, are what they were; only fewer bodies bring them. On the
  other difficulties they moved with their dials: kill pay is 11 to 16% more on calm, 1 to 6% less on hard and 6 to 12%
  less on merciless than before 29 December. The chests and levels by difficulty here are of the present dials.
- **Everything else pays its plain gold:** bosses and mini-bosses, camp cores and guards, altar guards, and whatever a
  boss or an event brings. What a split elite leaves pays as the elite did.
- The dial `gold` stays for modifiers and mods.
A mode without a journey has no pay step, whatever its levels count. A mod can ask for the old growth again
(`price_difficulty`, `kill_gold_exponent`, `kill_gold_crowd_power`) or bend the two curves with the rules above.

### Gold a minute

A solo hero who kills what comes, the mean of the ten planets' fauna, camps in minutes 3, 5 and the third from the end.
"Morning" is the branch before gold was remade. Boss not included.

| Planet, length | Minute: | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 |
|---|---|---|---|---|---|---|---|---|---|
| 1, 8 minutes | 0.6.0 | 87 | 209 | 482 | 303 | 636 | 994 | 544 | 617 |
| 1, 8 minutes | morning | 86 | 207 | 474 | 298 | 619 | 957 | 531 | 602 |
| 1, 8 minutes | now | 56 | 115 | 223 | 109 | 215 | 306 | 116 | 117 |
| 3, 8 minutes | 0.6.0 | 631 | 1608 | 2810 | 2297 | 3659 | 5049 | 3640 | 4056 |
| 3, 8 minutes | morning | 516 | 1490 | 2576 | 2164 | 3395 | 4604 | 3486 | 3895 |
| 3, 8 minutes | now | 230 | 615 | 947 | 650 | 982 | 1268 | 703 | 720 |
| 1, 6 minutes | 0.6.0 | 105 | 230 | 506 | 756 | 668 | 511 | | |
| 1, 6 minutes | morning | 104 | 227 | 496 | 734 | 647 | 496 | | |
| 1, 6 minutes | now | 67 | 127 | 234 | 309 | 227 | 130 | | |
| 3, 6 minutes | 0.6.0 | 570 | 1286 | 2272 | 3287 | 2971 | 2540 | | |
| 3, 6 minutes | morning | 460 | 1170 | 2066 | 2955 | 2732 | 2385 | | |
| 3, 6 minutes | now | 248 | 580 | 912 | 1199 | 947 | 651 | | |

The richest ordinary minute now brings 1.6 to 1.8 of what minutes 2 and 3 bring on average (before 1.6 to 2.9); it is
the minute of the outpost. The largest single lumps of the first planet are the outpost (about 190 with its guards and
core) and the boss's 154 at the end.

### Chests

A chest costs 39 gold on average at first and holds 2.09 units; the first costs 25, a large one 90 and a rare one 200.
15% of the income goes elsewhere.

| Chests a solo hero can pay for, on planet | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|
| By the middle, 8 minutes: 0.6.0 | 15 | 13 | 15 | 17 | 20 |
| By the middle, 8 minutes: morning | 14 | 8 | 8 | 8 | 9 |
| By the middle, 8 minutes: now | 9 | 6 | 5 | 6 | 6 |
| By the end, 8 minutes: 0.6.0 | 36 | 36 | 36 | 36 | 36 |
| By the end, 8 minutes: morning | 34 | 25 | 24 | 25 | 26 |
| By the end, 8 minutes: now | 19 | 13 | 11 | 12 | 12 |
| By the middle, 6 minutes: now | 7 | 5 | 5 | 5 | 5 |
| By the end, 6 minutes: 0.6.0 | 32 | 29 | 31 | 34 | 36 |
| By the end, 6 minutes: morning | 29 | 20 | 19 | 18 | 19 |
| By the end, 6 minutes: now | 18 | 12 | 11 | 11 | 11 |

The minute that brings most opens three chests on the first planet of 8 minutes (four of 6) and two later; a windfall
of a quarter of a planet's gold opens no more than four. With twice the usual gold the planets give 28, 12, 12, 13 and
13 chests, with three times 33, 12, 12, 14 and 14: the curve takes the surplus back after the first planet. On the first
planet the fifth chest comes at 2:22 of 8 minutes and at 2:15 of 6.

**The price of a small chest** (large: 3.6 times, rare: eight times), by which chest of the run it is:

| Chest of the run | 1st | 10th | 20th | 40th | 60th | 73rd | 80th | 100th |
|---|---|---|---|---|---|---|---|---|
| Price | 25 | 37 | 63 | 327 | 1424 | 3054 | 4384 | 10655 |

The 1st, 10th and 19th chest of each planet, for a hero who bought all he could before, planets of 8 minutes. 0.6.0 and
the morning are at the planet's starting difficulty with 19 chests bought on each planet before.

| Planet | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|
| 0.6.0 | 25 / 36 / 48 | 79 / 97 / 116 | 158 / 183 / 207 | 261 / 292 / 322 | 388 / 424 / 460 |
| Morning | 25 / 34 / 43 | 116 / 140 / 164 | 300 / 343 / 386 | 604 / 670 / 736 | 1054 / 1148 / 1242 |
| Now | 25 / 37 / 59 | 63 / 127 / 276 | 180 / 385 / 771 | 453 / 890 / 1616 | 1095 / 1940 / 3222 |

**Endless rounds.** From planet 6 to 30 a solo hero pays for 12 to 14 chests a planet of 8 minutes (10 to 12 of 6) with
the same two formulas. The sums get large: a small chest asks about 20 000 on planet 10, 400 000 on planet 20 and 2.4
million on planet 30, where a rare one reaches 22 million. They are written as whole numbers without separators; no
label of them has a fixed width, and they are far inside what the numbers and saved runs hold.

**A hero who held his gold.** Prices follow what was bought and pay follows the planet, so whoever bought little meets
low prices with late pay. With 8 chests on each of planets 1 to 3 a solo hero buys 27 on planet 4 (23 with 6 minutes,
26 and 21 in a party of four). **A player who joins on planet 4 with nothing bought opens all 36**, or his whole share
of a party's chests. See "For the author".

**What 100 saved gold is worth.** Landing on the second planet, 100 gold paid for 1.3 first chests in 0.6.0, 0.9 in the
morning, and would pay for 1.6 chests of the price then. It does not get the chance: the purse is emptied into
experience on leaving.

**Leftover gold** is worth a quarter of what it was: 100 gold is 12.5 experience leaving the first planet and 1.1
leaving the fifth, the same share of a planet's income. What a hero who buys as they go has left (0 to 1900 gold) is 0
to 0.06 of a level. A purse with a whole planet's gold saved is 156 to 411 experience: three quarters of a level after
the first planet, half of one after the fifth. At most one level.

**The first two minutes.** The first chest still costs 25, the second 26. 85 chests of 100 are small ones (70 in 0.6.0),
and each holds 1.38 units. A map of 36 chests has 4 large and 1.4 rare ones on average; about one map in four has no
rare chest at all. Nothing needs one.

### Groups and difficulties

Gold is split and every hero has a count and prices of his own, so each needs chests of his own: the map has 36 and
about 22 more for every hero after the first (58 for two, 101 for four). Chests affordable by each hero by the end,
planets of 8 minutes (of 6 in brackets):

| Planet | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|
| Solo, normal | 19 (18) | 13 (12) | 11 (11) | 12 (11) | 12 (11) |
| 2 heroes | 15 (13) | 13 (12) | 13 (12) | 12 (12) | 13 (11) |
| 4 heroes | 13 (11) | 14 (12) | 13 (13) | 13 (12) | 13 (12) |

In a party the fifth chest of the first planet comes later: at 2:43 for two and 3:04 for four (planets of 8 minutes).

The difficulties and the two modifiers that change `spawn_rate`, solo. "All": the hero kills all that comes. "As on
normal": the hero kills no more bodies than on normal.

| Planet | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|
| Calm, all | 19 (17) | 12 (12) | 11 (11) | 11 (10) | 11 (10) |
| Calm, as on normal | 19 (18) | 13 (12) | 12 (11) | 12 (11) | 12 (11) |
| Hard, all | 20 (18) | 13 (12) | 12 (12) | 13 (11) | 13 (12) |
| Hard, as on normal | 19 (17) | 12 (12) | 12 (11) | 12 (11) | 11 (11) |
| Merciless, all | 20 (18) | 14 (13) | 13 (12) | 13 (12) | 13 (12) |
| Merciless, as on normal | 18 (17) | 12 (12) | 12 (11) | 12 (10) | 11 (11) |
| Swarm, all | 20 (19) | 13 (12) | 12 (11) | 12 (11) | 13 (11) |
| Swarm, as on normal | 18 (17) | 12 (11) | 12 (11) | 11 (11) | 11 (10) |
| Mindless, all | 23 (21) | 13 (12) | 13 (12) | 13 (12) | 13 (12) |
| Mindless, as on normal | 16 (15) | 12 (12) | 11 (11) | 11 (10) | 11 (10) |

**The map of a group.** The first 36 chests, the other objects and the camps are placed the same for any number of
heroes. The extra chests come last, each hero's from a generator seeded by the level and the hero's ordinal, so any
order of joining gives the same places. One that finds no free place is left out.

### Cards that act on gold

Dead Coin, Beggar's Crown, Price of Blood (Ruda's shard), Coin Storm and the vow of poverty name sums of the first
planet. Each sum is times the planet's pay step, the same from landing to leaving (`MapObjects.card_gold`): 2 gold is 3,
6.2, 12.6 and 22.8 on planets 2 to 5, the 40 of the vow 60, 124, 251 and 456. Their texts show the sum of the planet in
hand. So each card keeps its share of the planet's income. It does not keep its share of the prices, which grow faster:
see "For the author". Coin Storm also never spends the price of the holder's next small chest. A mod's card that pays
through `pay` follows the step too.

### Saved runs

The count of chests a player has bought in the run is saved with them and comes back with them; a player who joins is
told everyone's. A save from 0.6.0 holds the count of the whole run, so it goes on at the right prices. A save made by
this branch before the count became the run's holds an empty one: its prices start again from the first chest while the
pay keeps the planet's step. The purse was emptied before a save, so no large one comes over. A chest opened after the
arrival, an extra one too, is closed again when the save is gone on with. The save holds how many heroes the chests were
placed for (`party`; 1 in an old save), so the map comes back with the same chests before anyone joins.

## What a unit of value costs

In gold at first prices, by the [ruler](../balance-units.md). `f` is the curve of prices at the chests bought: every
row takes it the same way, so the rows keep their distance all run.

| Source | Gold a unit | Against a chest |
|---|---|---|
| Chest | 19 (18–20) × f | |
| Terminal (one of three, chosen) | 30–32 × f | +65% |
| Altar of chance, first try | 17 × f | −10% |
| Altar of chance, both cards, on average | 29 × f | +54% |
| Exchanger | swaps a card for one of its rarity: no new units | unchanged |
| Altar of blood, altar of challenge, camp caches | health or a fight | unchanged |

The terminal asks 30 / 95 / 190 / 575 gold at first (30 / 65 / 100 / 290 before 28 December): 30 to 32 a unit for every
rarity. The altar's price grows 1.2 times with every try, the missed ones too, so its two cards cost 91 gold on average.

## Levels

A level is worth 1.0 unit on average with the upgrades by rarity (about 0.75 before). Experience for a kill is the
enemy's plain gold, divided by the crowd exactly as its gold is (`Director.wave_pay`); it does not follow the
difficulty. A group shares it out evenly. One kill brings at most one level.

**The price of level `L`** is `25 × ramp × (1 + ((L − 1) / 20)^2)`: the ramp rises from 1 at the first level to 8 at
the fourth (rules `xp_first`, `xp_slowdown`, `xp_slowdown_level`, `xp_bend_at`, `xp_bend_power`; `xp_growth` is 0 now).

| Level | 1 | 2 | 3 | 4 | 10 | 15 | 20 | 25 | 30 | 35 | 40 | 60 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Price | 25 | 71 | 156 | 204 | 241 | 298 | 380 | 488 | 620 | 778 | 960 | 1940 |

The first five levels take 664 experience together and the first ten 1792 (before: 140 and 401). The first planet
alone brings over 1200.

| A solo hero's levels on planet | 1 | 2 | 3 | 4 | 5 | A run |
|---|---|---|---|---|---|---|
| Planets of 8 minutes | 8 | 7 | 7 | 6 | 6 | 34 |
| Planets of 6 minutes | 7 | 6 | 5 | 5 | 5 | 28 |
| Before, planets of 8 / of 6 | 10 / 10 | 10 / 10 | 10 / 6 | 7 / 7 | 5 / 5 | 42 / 38 |

The first level comes at about 50 seconds, then about one a minute. A wave or a camp brings at most one level; on the
first planet of 6 minutes the outpost together with a wave can bring two. From planet 6 to 20 a planet brings 5 or 6
levels (4 or 5 with 6 minutes).

| Planets of 8 minutes | 1 | 2 | 3 | 4 | 5 | A run |
|---|---|---|---|---|---|---|
| 2 heroes, each | 7 | 6 | 7 | 7 | 6 | 33 |
| 4 heroes, each | 6 | 7 | 7 | 7 | 7 | 34 |
| Calm | 8 | 6 | 6 | 6 | 5 | 31 |
| Hard | 9 | 7 | 8 | 7 | 7 | 38 |
| Merciless | 9 | 9 | 8 | 8 | 7 | 41 |
| Merciless, no more kills than on normal | 7 | 7 | 6 | 6 | 6 | 32 |
| Twice the kills | 12 | 10 | 9 | 8 | 7 | 46 |
| Half the kills | 5 | 4 | 5 | 4 | 5 | 23 |

`xp_planet_levels` 12 (was 10) is a safety net: only a hero with twice the kills meets it, on the first planet.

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
| Lost a minute before healing (6 to 8 minute planets) | 32 | 56–66 | 100–130 |

So one green card covers what is taken two to four times over on every planet: lifesteal is stronger against the
threat than the cap meant it to be.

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

Enemy health, blows and numbers against normal at the same minute.

| Planet, minute | Calm | Hard | Merciless |
|---|---|---|---|
| 1, 4th: health / blows / numbers | 0.77 / 0.83 / 0.82 | 1.29 / 1.19 / 1.24 | 1.49 / 1.37 / 1.59 |
| 3, 4th | 0.69 / 0.78 / 0.80 | 1.42 / 1.26 / 1.27 | 1.72 / 1.51 / 1.64 |
| 5, 4th | 0.67 / 0.75 / 0.79 | 1.44 / 1.30 / 1.28 | 1.76 / 1.59 / 1.67 |

Health lost a minute at the start of each planet, before healing, solo, with the units of normal (planets of 6 minutes,
of 8 in brackets):

| Planet | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|
| Calm | 23 (23) | 20 (21) | 18 (20) | 18 (21) | 19 (24) |
| Normal | 32 (32) | 30 (32) | 28 (33) | 31 (39) | 34 (43) |
| Hard | 44 (44) | 45 (50) | 47 (57) | 55 (70) | 61 (82) |
| Merciless | 62 (62) | 67 (76) | 75 (94) | 89 (114) | 99 (134) |

A hero of hard or merciless gets about as many units as on normal, so what the targets ask of him is more care, more of
the other sources and faster planets.

## Groups

Health the party has to kill a second, per hero, and the monsters' units each hero meets, against a solo hero at the
same minute (planets of 8 minutes, normal).

| Planet, minute | 1 hero: health, units | 2 heroes | 4 heroes |
|---|---|---|---|
| 1, 8th | 5.0, 43 | 3.4, 24 | 2.8, 13 |
| 3, 4th | 23, 113 | 16, 87 | 14, 74 |
| 5, 4th | 68, 205 | 48, 167 | 42, 154 |

| Planet, minute | Health lost a minute against solo, 2 / 4 heroes | One blow, 2 / 4 heroes |
|---|---|---|
| 1, 8th | 0.65 / 0.48 | 1.02 / 1.05 |
| 3, 4th | 0.70 / 0.55 | 1.03 / 1.10 |
| 5, 4th | 0.70 / 0.60 | 1.05 / 1.13 |

Health lost a minute at the start of each planet (planets of 6 minutes, of 8 in brackets):

| Planet | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|
| 2 heroes | 20 (20) | 19 (21) | 19 (23) | 22 (26) | 23 (30) |
| 4 heroes | 14 (14) | 14 (16) | 15 (18) | 17 (22) | 19 (26) |

Each hero of a group is better off than a solo hero at every minute. In a group single blows are a little harder,
because its difficulty runs ahead, but fewer come at each hero.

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
| Chests, now | 39.7 | 27.2 | 23.0 | 25.1 | 25.1 |
| Camps, challenge, blood and chance, now | 19.7 | 19.7 | 19.7 | 19.7 | 19.7 |
| All, before 28 December | 60.5 | 52.9 | 58.6 | 56.7 | 51.0 |
| All, rarer cards (morning) | 64.0 | 56.0 | 61.6 | 59.6 | 53.9 |
| All, now | 59.4 | 46.9 | 42.7 | 44.8 | 44.8 |
| Change against before 28 December | −2% | −11% | −27% | −21% | −12% |

The first planet gives about what it did; later ones give fewer cards, each of them dearer. On planets of 6 minutes all
five give 57, 45, 43, 43 and 43. A planet with a sure legendary card adds 12.

## Assumptions

- The hero takes 70% of the value of what a planet offers, in the shares of the real packs, and kills what comes. The
  tables of "Gold", "Levels" and "Units a planet" are of a hero who takes what they name.
- Elites add to the damage taken through how often blows come; they are not in the blow tables.

## For the author

1. **A player who joins late opens everything.** With nothing bought and a late planet's pay the first chests are cheap:
   36 of 36 on planet 4. The simplest limit: count a player as having bought at least 10 chests for each planet left
   behind. It gives such a player 21 on planet 4 (18 with 6 minutes), the hoarder of "Chests" 21 (18), and changes
   nothing for a hero who buys as he goes. Not added.
2. **Gold on a card loses against the prices.** It follows the pay, so against the price of a chest it is worth 1, 0.6,
   0.43, 0.35 and 0.26 on planets 1 to 5. The vow of poverty's 456 gold on planet 5 is under half of a small chest's
   1095: the bonus holds only while the purse is nearly empty. To keep them by the prices, let their sums follow the
   holder's next small chest, as Coin Storm's kept sum already does.
3. **What the targets changed for the player.** Against the branch before 29 December the first planet is heavier
   (health at its end 3.2 times the start, was 2.3; blows +29%, were +4%) and the late ones much lighter: enemies come
   2.5 times as often on planet 5, not 7 times, and hit 2.8 times as hard, not 5. Merciless asked for two to six times
   the hero's units by this count and now asks for twice; its first minutes are also softer than they were.
4. A hero with no defence can be killed by one blow only late on hard and merciless (see "By planet"), or by a boss.
5. **A new planet is a step:** the difficulty jumps by a fifth on landing while the hero's units do not, so kill speed
   drops (1.7 at the end of the first planet of 8 minutes, 1.3 as the second begins, under the 1.5 asked for).
6. Kill speed on planets of 8 minutes is 1.3 to 2.7 times the start from the second planet on, on planets of 6 minutes
   1.5 to 3.2 (over the 3 asked for only late on the fifth). Late planets
   bring about half as many bodies as before, so what counts kills (Ruda's hoard, Hungry Skulls, the thirst modifier)
   gets fewer of them.
7. **Boss health** was fitted again to the present hero, 1 + 4.4 (d − 1)^1.3 (was 3.5 and 1.5), for a fight of 61 to 98 s
   on every planet ([bosses.md](bosses.md)).
8. Parties buy fewer chests on the first planet than a solo hero (15 for two, 13 for four).
9. Lifesteal: see its section. Blood Circuit and Blood Debt are under their price while health is low.
10. A mod's own health rule of 0.5 now means 0.5 (d − 1)^1.15, not 0.5 (d − 1): set the power to 1 for the old line.
11. The mod API is 1.32 now, for `price_follows`, `price_curve`, `per_player` of a group of objects and the new rules.
    Defaults that changed with it: `kill_gold_exponent` 0, `gold_to_xp` 0.5, the price of an object no longer follows
    the difficulty.
12. Extra sources (free and paid) bring 20 units a planet beyond the chests (16.5 before 28 December), and a planet's
    own ones up to 12 more. From the second planet on they are now nearly half of what a hero gets.
13. **Sources without white cards rose more than 25%.** [rarity.md](rarity.md) halves their legendary and epic odds and
    gives the rest to green, and says each stays within 25% of its old units. The rule does not do that: the altar of
    challenge gives +43%, the outpost cache +42%, the salt hoard +28%. The odds here follow the rule. To keep within
    25% the altar of challenge would need about 94 / 4 / 2 (green / epic / legendary), 3.4 units.
14. A sure legendary card gives 12 units, +33%, and is as often an epic one. The chests that hold it keep the colour
    of a legendary card.
15. Cards on enemies are worth 6% more on average, and the rare ones among them hit twice as hard as before.
16. A map without a rare chest is now common (one in four), and one with no large chest rare (one in seventy).
17. A party of four now sees about 100 chests on a map. `per_player` of the group `chest` (0.6) sets how many are added.
18. A kill pays at most 3 times its plain gold, which leaves a group its whole share (four heroes 2.3, eight 2.9).

