# The pace of a run

The part of the [rebalance](README.md) that covers the growth of enemies, gold and what gold buys. **Everything here is
arithmetic: nothing was played, run or tested.** Numbers are for a solo hero of middling skill on normal unless said.
Cards of the higher rarities became rarer and stronger on 28 December ([rarity.md](rarity.md)); what follows is the
state after that.

## What changed

| What | Before | After |
|---|---|---|
| Enemy health, times the definition's (`d` = difficulty) | 1 + 0.5 (d − 1) | 1 + (d − 1)^1.5 |
| Enemy blows | did not grow | 1 + 0.035 (d − 1)^2 |
| `difficulty_per_player`, `director_rate_per_player` | 0.3, 0.35 | 0.1, 0.25 |
| Hard: growth of the threat, enemy damage | 1.35, 1.4 | 1.2, 1.25 |
| Merciless: growth of the threat, enemy damage | 1.7, 2.0 | 1.35, 1.5 |
| Power of the difficulty in prices and container gold | 1.25 (chests 0.5) | 1, as kill gold |
| A chest's price per chest the player has bought | +5% | +4.5% |
| Terminal: price of the legendary card | 150 | 575 |
| Chests: weights of small / large / rare, prices of large and rare | 70 / 22 / 8, 50, 100 | 85 / 11 / 4, 90, 200 |
| Terminal and altar of chance | did not follow the purchases | +2% per chest bought |
| Altar of chance: first try, and each next one | 17, ×1.4 | 12, ×1.2 |
| Lifesteal of a hero or an ally | no end | 2% of full health a second (`lifesteal_cap`) |
| Experience for the first level (`xp_first`; every further level is a share of it) | 30 | 21 |
| Guards of the altar of challenge, the storm clutches' brood | 1 + 0.4 (d − 1) health | as any enemy |

Both growth curves are rules (`enemy_health_per_difficulty`, `enemy_health_difficulty_power`,
`enemy_damage_per_difficulty`, `enemy_damage_difficulty_power`) behind `Dials.enemy_health_growth` and
`Dials.enemy_damage_growth`. What the damage growth touches: blows, shots and casts of enemies at players and their
allies, **bosses included**, and also the bursts that dead elites and enemies leave and the city watch's shells: they
are enemies' and hurt the heroes' side only. Not: damage over time (burning, poison), what an item deals by itself,
hazards of the level that hurt everybody, anything a hero or an ally does. The health of bosses is theirs (`health_per_difficulty`), counted in [bosses.md](bosses.md).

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

A blow of a spider / wisp fireball / golem boulder (6 / 7 / 16, before the hero's defences; the fireball's burning is not
counted), in per cent of health. The worst ordinary blow is the hollow maul's, 30.

| Planet | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|
| Unarmoured hero of 100 | 6 / 7 / 16 | 6.3 / 7.3 / 17 | 8 / 9 / 21 | 12 / 14 / 31 | 19 / 22 / 50 |
| Hero with the toughness above | 6 / 7 / 16 | 2.8 / 3.3 / 7.5 | 2.0 / 2.4 / 5.4 | 1.9 / 2.2 / 5.0 | 2.1 / 2.5 / 5.6 |
| Hollow maul on the unarmoured | 30 | 31 | 40 | 58 | 94 |

The maul takes 31% at difficulty 2 and 39% at difficulty 4, inside a third and a half. It kills a hero of 100 who took
nothing for defence only from difficulty 9.2.

## Planets 1 and 2 by the minute

A single point of difficulty means most on the first planet, where the hero has few cards: kill speed still rises all the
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

Ranged and flying enemies now cost the director three times as much, so fewer of them come and a planet pays about 0.7 of
the gold and experience that the first count took from the table of [balance.md](../balance.md). One knob answers it for
gold, a chest's growth for each one bought, and one for experience (`xp_first`, below). The first chest costs 25, a
large one 90 and a rare one 200.

A chest costs 39.2 gold on average (36.5 before 28 December) and holds 2.09 units (1.91). The growth for each one bought
went from +4% to **+4.5%** then. At +4% the free sources, which now give more, put a planet's units 7 to 10% over what
they were (11 to 14% on a planet with a sure legendary card). At +4.5% the chests of every planet give what they gave
before, within 1%.

| Chests a solo hero pays for, of 36, on planet | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|
| Planets of 8 minutes, before 28 December | 23 | 19 | 22 | 21 | 18 |
| Planets of 8 minutes, now | 21 | 17 | 20 | 19 | 16 |
| Second count, planets of 6 minutes, before | 20 | 18 | 16 | 19 | 17 |
| Second count, planets of 6 minutes, now | 19 | 17 | 15 | 17 | 16 |
| Second count, planets of 8 minutes, before | 26 | 21 | 24 | 22 | 18 |
| Second count, planets of 8 minutes, now | 24 | 19 | 22 | 20 | 16 |

The two counts differ in how they take the income; 15% of it goes elsewhere than chests. The new rows are the old ones
with the new mean price and growth, the income the same. They take it that chests are bought in the shares of the map;
a unit costs about the same in all three, so the mix matters little.

A small chest (large: 3.6 times, rare: eight times), at the planet's starting difficulty, when the player has bought 21
on every planet before:

| Planet: which chests of the run | 1: 1st–21st | 2: 22nd–42nd | 3: 43rd–63rd | 4: 64th–84th | 5: 85th–105th |
|---|---|---|---|---|---|
| 0.6.0 | 25–50 | 74–110 | 160–210 | 260–320 | 390–460 |
| 27 December | 25–45 | 97–140 | 270–360 | 550–670 | 960–1140 |
| Now | 25–48 | 102–149 | 296–388 | 594–734 | 1050–1250 |

**The first two minutes.** The first chest still costs 25 and the second 26. 85 chests of 100 are small ones now (70),
and each holds 1.38 units (1.30). A large chest asks 90 and a rare one 200, so the first minutes buy small ones only.
A map of 36 chests has 4 large and 1.4 rare ones on average; about one map in four has no rare chest at all. Nothing
needs one.

## What a unit of value costs

In gold at difficulty 1, by the [ruler](../balance-units.md). `n` is the chests bought.

| Source | Gold a unit | Against a chest |
|---|---|---|
| Chest | 19 (18–20) × (1 + 0.045 n) | |
| Terminal (one of three, chosen) | 30–32 × (1 + 0.02 n) | +70% at n = 0, +41% at 10, +11% at 37, −2% at 73 |
| Altar of chance, first try | 17 × (1 + 0.02 n) | −9% at n = 0, −25% at 10, −48% at 73 |
| Altar of chance, both cards, on average | 29 × (1 + 0.02 n) | +56% at n = 0, +29% at 10, −11% at 73 |
| Exchanger | swaps a card for one of its rarity: no new units | unchanged |
| Altar of blood, altar of challenge, camp caches | health or a fight | unchanged |

The terminal asks 30 / 95 / 190 / 575 gold (30 / 65 / 100 / 290 before 28 December): 30 to 32 a unit for every rarity.
The altar's price grows 1.2 times with every try, the missed ones too, so its two cards cost 91 gold on average. The
count of 27 December said 22 a unit over both wins; by the same arithmetic it was 31 then.

Prices of cards that act on gold (`MapObjects.price`: the relics pack, the vows pack, gold given by items) grow with the
difficulty itself now, not its 1.25th power.

## Levels

One knob: the first level takes 21 experience, was 30, and every further level follows it. With experience at 0.7 of the
first count a solo hero gained about 10 / 8 / 6 / 5 / 5 levels on planets 1–5; now about 10 / 10 / 10 / 7 / 5 on planets
of 8 minutes and 10 / 10 / 6 / 7 / 5 on planets of 6 (at most ten a planet).

## Lifesteal

Lifesteal takes its share of the whole hit, overkill included, and hits grow 16 to 80 times over planets 3 to 5, health 2
to 3 times. `lifesteal_cap` (2% of full health a second, 0: no end) holds what returns to a hero or an ally; both kinds
together, with no more than a second's worth saved up.

| Planet | 1 | 3 | 5 |
|---|---|---|---|
| Full health of the hero counted | 100 | 200 | 300 |
| One Leech Filter, no cap, health a minute | 120 | about 1900 | about 10000 |
| With the cap, on a target all the time | 120 | 240 | 360 |
| With the cap, on a target 60% of the time | 72 | 144 | 216 |
| Lost a minute before healing (6 to 8 minute planets) | 32 | 60–68 | 220–290 |

So on planet 5 one green card about matches what is taken or falls short of it; on planet 3 it still gives twice as much.

A first Leech Filter (8% of 1500 damage a minute, 2 health a second) is whole only if the damage flows evenly: a hero who
is on a target 60% of the time deals it at 3.3 health a second of lifesteal and gets 72 of the 120.

**What this does to the other cards, for a hero of 100 health** (none of them was changed): anything above 8% gives the
same as 8% at base numbers. Blood Circuit (`blood_circuit`, epic, 12%) is then worth the 2 units of a green card, not the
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
| Chests, before 28 December | 44.0 | 36.4 | 42.1 | 40.2 | 34.5 |
| Chests, now | 44.2 | 36.2 | 41.9 | 39.9 | 34.2 |
| Camps, challenge and blood, before → now | 10.7 → 13.5 | the same | the same | the same | the same |
| Altars of chance, before → now | 5.8 → 6.2 | the same | the same | the same | the same |
| All, before | 60.5 | 52.9 | 58.6 | 56.7 | 51.0 |
| All, now | 64.0 | 56.0 | 61.6 | 59.6 | 53.9 |
| Change | +6% | +6% | +5% | +5% | +6% |

The second count gives +5 to +7%. A planet's own sources add to it: with a sure legendary card (the Hollow, the Great
Roots, the Storm Roost, the Frozen Reach) the planet is 8 to 11% over what it gave, the Salt Waste 6 to 8%, the Warm
Mire and the Barren Fields 5 to 7%. Over the ten planets the mean is 7 to 8%.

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
5. One growth per chest cannot fit every planet: 24 chests on planet 1 and 15 on planet 3 are possible by the second
   count. **The target of 18 to 24 chests is missed low** on some planets (15 to 17): a chest is dearer and fuller now,
   so the units are there.
6. The terminal is 70% dearer a unit than a chest at the start of a run, beyond the 30% asked for until about the
   sixteenth chest: call it the price of choosing, or lower it.
7. Lifesteal: see its section. Blood Circuit and Blood Debt are under their price while health is low.
8. A mod's own health rule of 0.5 now means 0.5 (d − 1)^1.5, not 0.5 (d − 1): set the power to 1 for the old line.
9. The mod API is 1.32 now, for `price_follows` and the four new rules.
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
