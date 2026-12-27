# The heroes, rebalance of 27 December 2026

Prices are those of [balance-units.md](../balance-units.md): 1 unit is 1 white card, 150 damage a minute. Targets are in
[README.md](README.md). Everything here is arithmetic. Nothing was played, run or tested; the tests that pin these numbers
were edited by reading and have not been run.

Sources: `mods/core/hex.gd`, `ruda.gd`, `innate_pack.gd`, `main.gd` (spear, lightning, grasp, dash). Cards, enemies, dials
and the star variations were not touched.

## Result

| | Navij | Ruda | Hex |
|---|---|---|---|
| Whole, before | 64.9 | 66.8 | 102.4 |
| Whole, after | 64.9 | 66.2 | 68.9 |
| Damage, before | 24.2 | 25.0 | 47.6 |
| Damage, after | 24.2 | 25.4 | 23.6 |
| Lone enemy, before | 13.6 | 10.6 | 37.0 |
| Lone enemy, after | 13.6 | 11.8 | 17.9 |

Hex is still the best on a lone enemy, Ruda still the best in a crowd, Navij between them. Hex's 68.9 and 17.9 are near the
upper end of their tolerances (70 and 18).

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
| Sea burn strength, % | 100 | 60 |
| Field, % more per further copy | 0.25 | 0.6 |
| Field, most copies | 25 | 11 (the same 15% end) |

## Ruda: value

| Row | Before | After | Calculation after |
|---|---|---|---|
| Fire | 16.0 | 8.2 | (8 + 5 stacks x 0.8 x 3 s = 12) x 16 / 150 = 2.13, x 3.83 |
| Defilement | 9.7 | 8.7 | magic 4.7 + speed 4.0 (56% over 14) |
| Flight | 9 | 9 | no such card |
| Field | 9 | 9 | a legendary card |
| Beam | 6.4 | 9.7 | 24 s x 60 a second = 1450 DPM |
| Sea of blood | 2.5 | 7.6 | 8 fires x 36 x 7.88 = 2270 DPM, a crowd only, so half |
| Hoarded mana | 0.6 | 0.6 | |
| Body | 13.5 | 13.5 | |
| **All** | **66.8** | **66.2** | |

The sea of blood is now worth 7.6 (asked: about 8; it was 2.5). The fire gave up 7.8 and defilement 1.0, the beam took 3.3
for the lone enemy.

### The burning cliff

Before, a fire left 2 stacks that burned 3 s, and a new one refreshed them all: with three cards of -8% cooldown the fires
came closer together than the burning lasted, the stacks piled up to 5, and the fire went from 741 to 1467 DPM.

Now every fire leaves all 5 stacks at once, weak ones. A shorter cooldown has no more stacks to add, so the fire grows
with its cooldown only. The sea does the same with stronger ones (3.0 against 1.0), so the two give the same whichever
lands first: the stronger strength applies to all stacks.

What is left of it: a burn from a card on an enemy the fire has lit finds 5 stacks and raises all of them to the card's own
strength, up to 20 a second. That is the same ceiling a card burn could reach on 0.6.0 by stacking, reached faster. Only a
change of how burning stacks would remove it.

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
| Ruda | hoard | +0.375 | +0.375 | 1.2 |
| Ruda | field, further copy | +0.25% | +0.6% | 0.6 |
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
| Navij | tide: speed, attack speed, crit | +4, +5, +6 | +25, +20, +20 | 0.52, 0.58, 0.58 |
| Navij | sprint | +5% | +5% | 0.54 |
| Navij | jump height | +0.3 m | +0.6 m | 0.5 |
| Navij | slide duration | +15% | +40% | 0.52 |

Ten levels, on average: Navij 7.3, Ruda 8.4, Hex 7.5.

## Assumptions

- A level of a time or a rate is worth the share of uses or time it adds, times the price of what it repeats. It is worth
  nothing where the time is already always there, or where mana runs out first.
- A level of speed, distance or height is priced as speed or jump of the body.
- A level of the stun time is worth its share of the stun's price, though the ruler prices a stun the same however long it
  is. A level of an ultimate's cooldown is taken as more casts.
- A level of the field's strength is worth its share of the legendary card the field is priced at.
- Each of Hex's rail, mortar and ultimate is priced with the starting mana to itself, as in balance-units.md; with the
  mana the guns bring, one pool pays for all three.

## Unsure

- Ghost tide's levels are large numbers: the tide is there 29% of its size on average, so a level swings from nothing to a
  lot with the mana.
- The sea of blood is priced by 8 fires in a crowd a minute; it now gives 36 damage to each enemy a fire, three times the
  fire's own, so its worth depends on that count more than before.
- Hex's lower numbers make the slam and the mortar weak per cast; on paper they are fair, in play they may feel thin.
- The star variations of Hex and Ruda were priced against the old abilities (the gun variations still hit as hard as
  before, with `proc` as before) and are the next pass. Some read what changed here: speed per grip is now 8%, a
  levitation level raises no climb and more speed, and a field variation now stops at 11 copies, so `field_close` grows
  to 6.25 m, not 8.
