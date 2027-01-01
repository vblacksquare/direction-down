# The heroes, rebalance of 27 December 2026

Prices are those of [balance-units.md](../balance-units.md): 1 unit is 1 white card, 150 damage a minute. Targets are in
[README.md](README.md). Everything here is arithmetic. Nothing was played, run or tested; the tests that pin these numbers
were edited by reading and have not been run.

Sources: `mods/core/hex.gd`, `ruda.gd`, `innate_pack.gd`, `main.gd` (spear, lightning, grasp, dash), and for the pile of
stacks `src/server/effects.gd`, `enemy_world.gd`, `src/game/player.gd`, `entities.gd`. Cards, enemies, dials and the star
variations were not touched.

## Result

| | Navij | Ruda | Hex |
|---|---|---|---|
| Whole, before | 64.9 | 66.8 | 102.4 |
| Whole, after | 64.9 | 66.6 | 68.9 |
| Damage, before | 24.2 | 25.0 | 47.6 |
| Damage, after | 24.2 | 25.8 | 23.6 |
| Lone enemy, before | 13.6 | 10.6 | 37.0 |
| Lone enemy, after | 13.6 | 11.8 | 17.9 |

Hex is still the best on a lone enemy. In a crowd (twice the average less the lone enemy) Ruda has 39.8, Navij 34.8, Hex
29.3. Hex's 68.9 and 17.9 are near the
upper end of their tolerances (70 and 18).

## Hex: a new kit (1 January 2027)

The tables below are Hex as the rebalance of 27 December left it. Since then its rail and mortar have gone into the
ultimate, which changes the guns for one of three turrets for 10 s; the blow of its legs, once part of the ultimate, is an
ability of its own; the overdrive is gone.

| Row | 27 December | Now | Calculation now |
|---|---|---|---|
| Guns | 12.0 | 12.0 | unchanged |
| Stomp | | 12.5 | (30 x 8 / 150 + 2) x 3.47 |
| Ultimate | 9.3 | 6.2 | the mean of 10.1, 10.3 and 10.3, less the guns' 12.0 x 20 s of 60 |
| Rail, mortar, overdrive | 14.2 | | in the ultimate or gone |
| Walls, leap, body | 33.3 | 33.3 | unchanged |
| **All** | **68.9** | **64.0** | |

Hits x `proc` a minute: guns 360 x 0.125, stomp 8 x 1, and in the 20 s of a turret the rail's 20 x 0.75 or the rotary's
360 x 0.125 / 3 in the place of 120 of the guns'. None of it was played: the cooldowns and the stomp's reach are only
counted.

## Hex: numbers

| Number | Before | After |
|---|---|---|
| Gun damage | 9 | 5 |
| Gun `proc` | 1 (rotary 1/3) | 0.125 (rotary 0.125/3) |
| Rail damage | 70 | 50 |
| Mortar damage | 60 | 30 |
| Mortar slow time, s | 3.0 | 1.2 |
| Overdrive time, s | 3.0 | 2.0 |
| Slam damage | 60 | 30 |
| Slam radius, m | 7 | 5 |
| Rotary time, s | 7 | 5 |
| Rotary damage a round | 7 | 2 |
| Damage from a wall or ceiling, % | 25 | 5 |
| Speed over the reference 5 m/s, % | 40 (7 m/s) | 20 (6 m/s) |

Unchanged: rates, mana, cooldowns, the leap, the stun, three rounds a shot, the slow's two stacks.

## Hex: value

| Row | Before | After | Calculation after |
|---|---|---|---|
| Guns | 21.6 | 12.0 | 5 x 360 a minute / 150 |
| Ultimate | 18.3 | 9.3 | (0.4 + 2) x 3.08 = 7.4; rotary 0.4 over the guns; armor 1.5 |
| Mortar | 14.9 | 6.8 | (1.4 damage + 0.82 slow) x 3.08 |
| Walls | 11.5 | 9.5 | 9 + 0.5 |
| Leap | 9 | 9 | no such card |
| Rail | 7.9 | 5.6 | 50 x 11 / 150 = 3.67, x 1.54 |
| Overdrive | 3 | 1.8 | 3 cards, 18 shots x 2 s = 36 s of 60 |
| Body | 16.2 | 14.8 | health 4, speed 8.6, regeneration 1, jump 1.25 |
| **All** | **102.4** | **68.9** | |

## Ruda: numbers

| Number | Before | After |
|---|---|---|
| Fire damage | 15 | 8 |
| Burn stacks a fire | 2 | 5 (the cap) |
| Burn strength of the fire, % | 100 | 20 |
| Beam damage a second | 30 | 50 |
| Defilement slow a stack, % | 15 | 12 |
| Sea burn stacks a fire | 1 | 5 |
| Sea burn strength, % | 100 | 80 |
| Field, m more per further copy | 0.25 | 0.5 |
| Field, most copies | 25 | 9 (13 m; hoarded mana takes it on to the cap of 15) |

## Ruda: value

| Row | Before | After | Calculation after |
|---|---|---|---|
| Fire | 16.0 | 8.2 | (8 + 5 stacks x 0.8 x 3 s = 12) x 16 / 150 = 2.13, x 3.83 |
| Defilement | 9.7 | 8.7 | magic 4.7 + speed 4.0 (56% over 14) |
| Flight | 9 | 9 | no such card |
| Field | 9 | 9 | a legendary card |
| Beam | 6.4 | 9.7 | 24 s x 60 a second = 1450 DPM |
| Sea of blood | 2.5 | 8.0 | 8 fires, a crowd only, so half: see below |
| Hoarded mana | 0.6 | 0.6 | 1.5 mana a kill; 1 and 0.4 units since 29 December 2026 |
| Body | 13.5 | 13.5 | |
| **All** | **66.8** | **66.6** | |

The sea's burning takes the place of the fire's, it does not come on top. A fire in the sea burns 48 (5 stacks x 3.2 x
3 s). Of the 7.88 enemies the sea reaches, 6.66 stood in the fire and had 12 from it already, so the sea adds
6.66 x 36 + 1.22 x 48 = 298 a fire, x 8 = 2390 DPM, half of that 8.0.

### Burning stacks past the cap (a change of rule)

Before, at the cap a stronger application raised every stack to its own strength, and every application refreshed the
timer. With the fire's weak burning on an enemy, one white `ember_round` raised all five stacks to its strength, and a
fire under 3 s apart kept them up for good: 240 to 1800 DPM from one card.

Now (`Effects.piled`, `Effects.lasts`), for damage over time only (`EffectDef.hurts`: burn, poison, bleed, void
poison), on enemies, players and entities:

- past the cap an application takes the place of only as many stacks as it brings, adding what it has over their mean;
- one that adds no stack and is weaker than that mean does not refresh the timer;
- equal strengths behave as before.

Below the cap nothing raises the stacks already there either; before, a stronger application did. Every other effect
(ghostliness, defilement, slow, stun, freeze, armor break, corrosion) works as before: the strongest application raises
the whole pile and every one refreshes the timer.

The fire on a lone enemy, by cooldown cards (-8% each):

| Cards | 0 | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|---|
| Cooldown, s | 3.75 | 3.45 | 3.15 | 2.85 | 2.55 | 2.25 |
| DPM | 320 | 348 | 381 | 408 | 428 | 453 |

What a burning card adds to it, DPM, counted as `proc` hits of the beam and the fire far enough apart not to meet (10.2 a
minute for `ember_round` at 15%, 6.8 for `wildfire` at 10% and 4 damage a second). It does not depend on the cooldown
cards:

| Card | On the fire | With no fire at all | On the sea's burning |
|---|---|---|---|
| ember_round, 1 copy | +159 | 184 | +86 |
| 2 copies | +343 | 367 | +269 |
| 3 copies | +526 | 551 | +453 |
| wildfire | +65 | 82 | |

A card never adds more on the fire than alone, so no card jumps. After a sea its burning ends 3 s after its last
application and the fire's weak one comes back.

Two things this does not settle:

- A weaker fire that finds a boosted pile still burning is lost, up to 12 damage of it.
- Burning still piles up without end when hits bring it closer together than 3 s. While the beam is held `ember_round`
  procs every 2.7 s on average, just inside that: had the procs come evenly, one copy would still fill 5 strong stacks,
  about 650 DPM in one 24 s beam, fire or no fire. They come by chance, a third of the gaps are longer than 3 s and the
  pile goes out, so it is about 260 on average. That is the card against a beam, not the fire.

What grew weaker besides Ruda's fire: burning, poison and bleeding of different strengths (two players, cards of a
different number of copies) reach the stronger value one stack per application, and a weaker one, as after a chain of
kills, no longer holds a stronger pile up. Void poison, which also takes healing, is applied at one strength only.

## Navij

No number of the first level changed: 64.9 is inside the tolerance. Only levels changed, below.

## Cards that work by chance on a hit

`proc` multiplies an item's chance (`ItemTriggers._fill_hit`), not the crit chance. Hits x `proc` a minute, target 60:

| Hero | Count | Total |
|---|---|---|
| Navij | 14 spear throws x 2.0, their lightning, 13 hand lightnings | about 56 |
| Ruda | beam 240 pulses x 0.25, fire 16 x 0.5 | 68 |
| Hex before | 360 shots x 1, rail, mortar | about 378 |
| Hex after | 360 shots x 0.125 = 45, rail 11, mortar 7 | 63 |

## Levels

One level of one number, in units added at the first levels. A level whose worth came out near nothing was taken out
(step 0, or no entry), so it is no longer offered.

| Hero | Level | Before | After | Worth now |
|---|---|---|---|---|
| Hex | gun damage | +1.8 | +0.4 | 0.96 |
| Hex | rail damage | +14 | +10 | 1.13 |
| Hex | rail cooldown | -0.04 s | none | 0 (mana) |
| Hex | mortar damage | +12 | +8 | 1.15 |
| Hex | mortar radius | +0.5 m to 10 | +2 m to 11 | 0.87, then 0.55 |
| Hex | mortar slow time | +0.3 s to 6 | +0.3 s to 4.2 | 0.63 |
| Hex | mortar cooldown | -0.2 s | none | 0 (mana) |
| Hex | leap distance | +1.2 m | +2.4 m | 0.63 |
| Hex | leap cooldown | -0.25 s | none | 0 (mana) |
| Hex | ultimate damage | +12 | +15 | 0.62 |
| Hex | ultimate radius | +0.7 m to 14 | +2 m to 11 | 0.94, then 0.6 |
| Hex | stun time | +0.15 s | +0.15 s | 0.62 |
| Hex | rotary time | +1 s to 14 | +2 s to 13 | about 0.5 |
| Hex | rotary round damage | +1.4 | +0.8 | 0.96 |
| Hex | ultimate cooldown | -2 s | -2 s | 0.66 to 1.0 |
| Hex | wall damage | +5% | +5% | 0.5 |
| Hex | overdrive time | +0.2 s to 5 | +0.6 s to 3.2 | 0.54 |
| Hex | speed of a further grip | 4% | 8% | 0.57 |
| Ruda | beam damage | +8 | +6 | 0.97 |
| Ruda | beam reach | +2 m | none | 0 |
| Ruda | fire damage | +3 | +2 | 0.82 |
| Ruda | fire burn strength | +20% | +4% | 0.98 |
| Ruda | fire radius | +0.8 m to 18 | +4 m to 18 | 0.75, then 0.55 |
| Ruda | fire cooldown | -0.2 s to 2.15 | -0.25 s to 2.75 | 0.58 to 0.75 |
| Ruda | sea burn strength | +25% | +10% | 1.26 |
| Ruda | sea time | +1.5 s | +1.5 s | 0.76 |
| Ruda | sea cooldown | -3 s | -3 s | 0.54 to 0.84 |
| Ruda | sea radius | +1.5 m | none | about 0 |
| Ruda | defilement magic | +1.5% | +1.5% | 0.7 |
| Ruda | defilement time | +1 s | none | 0 (it never runs out) |
| Ruda | hoard | +0.375 | none | 0.15 |
| Ruda | field, further copy | +0.25 m | +0.5 m | 0.5 |
| Ruda | flight mana regeneration | +0.6 | +0.6 | 1.2 |
| Ruda | flight speed | +0.25 m/s | +0.4 m/s | 0.57 |
| Ruda | flight climb | +0.4 | none | about 0 |
| Navij | spear damage | +12 | +12 | 1.36 |
| Navij | spear reload | -0.2 s | -0.2 s | 0.81 |
| Navij | charge lightning | +8 | +8 | 0.75 |
| Navij | spear chain damage | +4 | none | 0.2 |
| Navij | lightning damage | +8 | +8 | 1.33 |
| Navij | lightning chain damage | +4 | +4 | 0.49 |
| Navij | lightning chain reach | +1 m | none | about 0 |
| Navij | lightning cooldown | -0.02 s | none | 0 (mana) |
| Navij | grasp radius | +1.5 m to 26 | +4 m to 26 | 0.83, then 0.56 |
| Navij | grasp time | +0.5 s | +0.5 s | 0.84 |
| Navij | grasp cooldown | -1.5 s to 11 | -1.5 s to 12.5 | 0.96 to 1.45 |
| Navij | dash distance | +0.6 m to 10.8 | +2 m to 11.4 | 0.52 |
| Navij | dash cooldown | -0.2 s | none | no card like a dash |
| Navij | ghostliness resistance | +2% | +2% | 0.6 |
| Navij | ghostliness time | +2 s | none | 0 (it never runs out) |
| Navij | tide: speed, attack speed, crit | +4, +5, +6 | +20, +15, +15 | 1.4, 1.5, 1.5 at full mana; 0.4 on average |
| Navij | sprint | +5% | +5% | 0.54 |
| Navij | jump height | +0.3 m | +0.6 m | 0.5 |
| Navij | slide duration | +15% | +40% | 0.52 |

Ten levels, on average: Navij 7.1, Ruda 8.0, Hex 7.5.

## Assumptions

- A level of a time or a rate is worth the share of uses or time it adds, times the price of what it repeats. It is worth
  nothing where the time is already always there, or where mana runs out first.
- A level of speed, distance or height is priced as speed or jump of the body.
- A level of the stun time is worth its share of the stun's price, though the ruler prices a stun the same however long it
  is. A level of an ultimate's cooldown is taken as more casts.
- A level of the field's strength is worth its share of the legendary card the field is priced at.
- Each of Hex's former rail, mortar and ultimate is priced with the starting mana to itself, as in balance-units.md; with the
  mana the guns bring, one pool pays for all three.

## Unsure

- Ghost tide's levels are held to 1.5 units at full mana. The tide is there 29% of its size on average, so by the ruler's
  average a level is only 0.4.
- The sea of blood is priced by 8 fires in a crowd a minute; it burns four times as hard as the fire, so its worth
  depends on that count more than before. A burning card sets it off as well, far more often than 8 times.
- Hex's lower numbers make the slam and the mortar weak per cast; on paper they are fair, in play they may feel thin.
- The star variations of Hex and Ruda were priced against the old abilities (the gun variations still hit as hard as
  before, with `proc` as before) and are the next pass. Some read what changed here: speed per grip is now 8%, a
  levitation level raises no climb and more speed, and a field variation now stops at 9 copies, so `field_close` grows
  to 6 m, not 8.
