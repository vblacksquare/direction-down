# Upgrades by level: three to five for every ability

Proposed on 28 December 2026 and now in the code: only counted, nothing run, not played. The author asked for at least
three to five upgrades of every active and passive ability, and for what each of them gives. Prices are those of
[balance-units.md](../balance-units.md): 1 is a white card, 150 damage a minute. Everything is arithmetic.

The aim: **one upgrade is worth about one white card**, whichever of them comes up. In brackets is the number an ability
begins with; "new" is an upgrade it did not have before. Several values are those of the first, second, third level: a
mana cost or a cooldown is worth more each time, a radius less, so these end soon.

## Rarities

The system the upgrades go into. "A level" in the tables is worth about one
card, 1; in the code it is two points, and a point is one copy of the item.

| Card | Worth | Points | Odds |
|---|---|---|---|
| Common (white) | 0.5 | 1 | 75% |
| Uncommon (green) | 1 | 2 | 20% |
| Epic | 2 | 4 | 4% |
| Legendary (red) | 5 | 10 | 1% |

Each of the three cards rolls its own, and one card is taken: the better of three is worth 1.02 on average, so a level
is still worth about one card. So a step in a hero file is **half** of "A level" here and "Ends at" stays as it is. No
inborn item of the three has a limit of copies: what has to stop has an end of its own. Odds and points are the rules
`upgrade_<rarity>_weight` and `upgrade_<rarity>_points`. An upgrade is offered in a rarity only if all its points
count: none past its end, and a whole number moves (a step of half a jump is never a common card from an odd level).

## Navij

9 abilities, 36 upgrades, 20 of them new. Ten levels are worth 9.3 on average.

| Ability | Upgrade | A level | Ends at | Worth | How it is counted |
|---|---|---|---|---|---|
| Spear | damage | +6 (60) | none | 1.04 | 6/60 of the spear 6.8 and of its throw through the fist 3.6 |
| Spear | reload | -0.25 s (3) | 2 s | 1.00 | 14 throws a minute become 14.9: +6.2% of 6.8 + 4.7 + 4.7 |
| Spear | charge time, new | -0.25 s (1.2) | 0.45 s | 1.00 | the same cycle, the same +6.2% |
| Spear | lightning of the charge | +10 (40) | none | 0.93 | a quarter of 3.73, the first hit only |
| Spear | mana for a hit, new | +1.25 (6) | none | 0.98 | a fifth of the 4.7 that mana brings |
| Lightning | damage | +6 (40) | none | 1.00 | first hits: 25 casts a minute on average |
| Lightning | chain damage | +8 (20) | none | 0.98 | crowd only, so half |
| Lightning | jumps, new | +2 (3) | 9 | 0.83, 0.61, 0.48 | enemies 5 and 6 of the chain are there in 1 case of 5 and of 6 |
| Lightning | mana cost, new | -0.8 (8) | 4.8 | 1.01 | 11% more casts of all lightning, 4.4 + 4.7 |
| Ghost grasp | radius | +5 m (14) | 24 m | 0.92, 0.68 | the hold 2 and the spear through the fist, by the circle |
| Ghost grasp | time | +0.6 s (5) | 8 s | 1.01 | its share of the hold 8.4 |
| Ghost grasp | cooldown | -1.5 s (20) | 12.5 s | 0.96, 1.14, 1.35, 1.65, 2.04 | more casts of the whole 11.9 |
| Ghost grasp | mana cost, new | -8 (20) | 4 | 1.02 | 24 mana a minute, 3 more lightnings |
| Ghost grasp | crush, new | +12 damage (0) | none | 1.00 | 3 casts, everybody in 14 m |
| Ghost tide | speed at full mana | +20% (25) | none | 0.41 | 29% of it on average; 1.4 at full mana |
| Ghost tide | attack speed at full mana | +15% (25) | none | 0.43 | the same; 1.5 at full mana |
| Ghost tide | crit at full mana | +15% (30) | none | 0.43 | the same; 1.5 at full mana |
| Ghost tide | mana it needs, new | -15% (30%) | 0% | 0.92, 0.64 | 7.3 x (50% - n) / (100% - n) |
| Ghost tide | full mana, new | +20 (50) | none | 1.00 | mana_cell |
| Ghostliness | physical resistance | +3% a stack (10) | 19% | 0.90 | 3 stacks, 9% damage |
| Ghostliness | stacks, new | +1 (3) | 5 | 1.00 | 10% damage |
| Ghostliness | magic resistance, new | +3% a stack (0) | 12% | 0.90 | 3 stacks, 9% damage |
| Ghostliness | slow, new | +4% a stack (0) | 16% | 0.86 | 3 stacks, 12% speed |
| Dash | distance | +3 m (5.4) | 11.4 m | 0.79 | 11 dashes a minute, 0.55 m/s |
| Dash | mana cost, new | -2 (10) | 4 | 0.93 | 22 mana a minute |
| Dash | shield, new | +10 for 3 s (0) | none | 0.92 | 110 health a minute, half of it used |
| Dash | speed after it, new | +35% for 2 s (0) | +175% | 0.92 | 22 s of the minute |
| Sprint | speed | +10% (50) | 100% | 1.07 | 0.75 m/s |
| Sprint | armor on the run, new | +6 (0) | none | 0.90 | running 60% of the time |
| Sprint | mana on the run, new | +0.8/s (0) | none | 0.96 | running 60% of the time |
| Jump | height | +1.2 m (1.5) | 6.3 m | 1.00 | 1.2 m is a card |
| Jump | jump in the air, new | +1 (0) | 2 | 1.25 | 1.5 m once more |
| Jump | speed in the air, new | +35% (0) | 105% | 1.00 | in the air 40% of the time |
| Slide | duration | +70% (0) | +350% | 0.91 | as before, 0.52 for 40% |
| Slide | speed, new | +1.5 m/s (9) | 16.5 m/s | 0.89 | 1.2 s of every 2.9 s |
| Slide | armor in it, new | +10 (0) | none | 1.03 | 1.2 s of every 2.9 s |

## Ruda

7 abilities, 25 upgrades, 13 of them new. Ten levels are worth 9.5 on average.

| Ability | Upgrade | A level | Ends at | Worth | How it is counted |
|---|---|---|---|---|---|
| Fire | damage | +2.5 (8) | none | 1.02 | 16 fires a minute, 10 m |
| Fire | burning | +4% (20) | none | 0.98 | 2.4 more damage a fire |
| Fire | radius | +5 m (10) | 20 m | 0.92, 0.63 | 2.13 on one enemy, by the circle |
| Fire | cooldown | -0.4 s (3.75) | 2.95 s | 0.98, 1.24 | more fires; below 3 s the burning would overlap |
| Beam | damage | +6 a second (60) | none | 0.97 | 24 s a minute |
| Beam | mana cost, new | -1 a second (12) | 8 | 0.88, 1.06, 1.29, 1.62 | longer by as much |
| Beam | share of full mana, new | +10% (20) | none | 0.81 | 5 a second with 50 mana; it grows with the hoard |
| Defilement | magic resistance | +2% a stack (10) | 18% | 0.93 | 4.67 stacks on average |
| Defilement | slow, new | +3% a stack (12) | 18% | 1.00 | the same |
| Defilement | attack speed, new | +2% a stack (0) | 8% | 0.93 | the enemy hits that much more seldom |
| Defilement | enemy damage, new | -2% a stack (0) | 8% | 0.93 | the enemy hits that much weaker |
| Hoarded mana | mana for a kill, new | +0.25 (1; 1.5 until 29 December 2026) | none | 0.80 | 16 kills a minute, the mean of a planet of 8 minutes: 16 mana |
| Hoarded mana | health for a kill, new | +4 (0) | none | 1.07 | 64 health a minute |
| Hoarded mana | mana back for a kill, new | +2 (0) | none | 1.07 | 32 mana a minute, 2.7 s of the beam |
| Field | radius | +1 m (9) | 15 m | 1.00 | a ninth of 9 |
| Field | slow of the shots, new | +5% (50) | 75% | 0.90 | a tenth of 9 |
| Field | damage of the shots, new | -30% (0) | 60% | 0.71, 1.01 | half of the damage comes from shots; as health |
| Flight | mana regeneration | +0.5/s (3) | none | 1.00 | 30 mana, 2.5 s of the beam |
| Flight | speed | +0.7 m/s (6) | 13 m/s | 1.00 | a card |
| Flight | armor, new | +4 (0) | none | 1.00 | a card |
| Flight | full mana, new | +12 (50) | none | 0.99 | 0.6 as mana, 0.4 in the beam |
| Sea of blood | burning | +8% (80) | none | 1.01 | 1.26 for 10%, as before |
| Sea of blood | time | +2 s (15) | 25 s | 1.01 | 0.76 for 1.5 s, as before |
| Sea of blood | cooldown | -5 s (45) | 30 s | 1.00, 1.29, 1.71 | more seas |
| Sea of blood | slow in it, new | +10% (0) | 40% | 1.06 | 15 s of every 45, 18 m |

## Hex

8 abilities, 31 upgrades, 15 of them new. Ten levels are worth 10.0 on average.

| Ability | Upgrade | A level | Ends at | Worth | How it is counted |
|---|---|---|---|---|---|
| Jump | height | +1.2 m (1.5) | 6.3 m | 1.00 | 1.2 m is a card |
| Jump | jump in the air, new | +1 (0) | 2 | 1.25 | 1.5 m once more |
| Jump | speed in the air, new | +35% (0) | 105% | 1.00 | in the air 40% of the time |
| Guns | damage | +0.4 (5) | none | 0.96 | 360 shots |
| Guns | mana for a hit | +0.05 (0.4) | none | 0.92 | 18 mana a minute, 1.8 rails |
| Guns | shot through, new | +15% to those behind (0) | 60% | 0.96 | 1.07 more enemies on the line, crowd only |
| Rail | damage | +9 (50) | none | 1.02 | 11 rails |
| Rail | mana cost, new | -1.5 (10) | 5.5 | 1.00, 1.42, 2.20 | more rails |
| Rail | for each enemy gone through, new | +35% (0) | none | 0.84 | 1.4 such steps on average in a crowd |
| Rail | mark, new | +8% damage taken, 4 s (0) | none | 0.90 | 44 s of the minute |
| Mortar | damage | +7 (30) | none | 1.01 | 7 shells, 5 m |
| Mortar | radius | +2.5 m (5) | 10 m | 1.01, 0.66 | 2.22 on one enemy |
| Mortar | slow time | +0.5 s (1.2) | 4.2 s | 1.05 | 0.82 for 1.2 s |
| Mortar | mana cost, new | -2 (15) | 9 | 1.05, 1.43, 2.06 | more shells |
| Leap | distance | +3.6 m (14.4) | 25.2 m | 0.94 | 11 leaps a minute, 0.66 m/s |
| Leap | mana cost, new | -2 (10) | 4 | 1.13 | 22 mana a minute |
| Leap | shield, new | +10 for 3 s (0) | none | 0.92 | as Navij's dash |
| Leap | blow on landing, new | +6 in 3 m (0) | none | 1.09 | 11 landings |
| Ultimate | slam damage | +25 (30) | none | 1.03 | 2 slams |
| Ultimate | slam radius | +2 m (5) | 9 m | 0.94, 0.59 | 2.4 on one enemy |
| Ultimate | stun time | +0.25 s (1.5) | 3 s | 1.03 | a sixth of the stun |
| Ultimate | round damage | +0.8 (2) | none | 0.96 | as before |
| Ultimate | cooldown | -3 s (30) | 18 s | 1.03, 1.29, 1.66, 2.21 | more casts |
| Walls | damage up there | +10% (5) | none | 1.00 | a card, if it is always up there |
| Walls | speed | +14% (20) | 160% | 1.00 | a card |
| Walls | armor up there, new | +4 (0) | none | 1.00 | a card, if it is always up there |
| Walls | mana up there, new | +0.4/s (0) | none | 1.23 | 24 mana a minute |
| Overdrive | time | +1.1 s (2) | 3.1 s | 0.99 | 18 heavy shots a minute, 3 cards |
| Overdrive | attack speed, new | +15% (30) | none | 0.90 | 36 s of the minute |
| Overdrive | speed, new | +22% (0) | none | 0.94 | 36 s of the minute |
| Overdrive | mana for a heavy shot, new | +1 (0) | 3, half the shot's cost | 0.92 | 18 mana a minute |

## Assumptions

- Mana is priced by what it buys: 1 mana is 0.042 for Navij (lightning), 0.051 for Hex (the rail), 0.033 for Ruda (the beam).
- Navij runs 60% of the time and is in the air 40% of it; half of a shield is used up by hits; half of the damage a
  hero takes comes from shots. Hex is always on a wall. These were chosen, not measured.
- Dash and leap are used as often as the mana lets them, 11 times a minute.
- Ghost tide's first three are worth 0.4 on average and 1.4 to 1.5 at full mana. A Navij who throws only spears has full
  mana nearly always, so they are not raised further.
- Hoarded mana is counted as the mean over a planet of 8 minutes. It goes on growing after that.
- The levels of today are worth 0.7 to 0.8 on average, so ten levels give a hero about 2 cards more than now.
