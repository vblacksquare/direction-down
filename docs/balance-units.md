# Units of value

The ruler of the balance: what anything in the game is worth, in one unit. The rules are added one by one, as they are
agreed on. How bots measure a run: [balance.md](balance.md).

## 1. The reference

The reference is a character with 1 HP and 0 of everything else: no damage, no abilities, no speed, armor or mana. It is
worth 0, and everything is counted from it.

It is also the measure of the room one enemy takes. Its body is that of a hero, a capsule 0.8 m across, the same for all
three of them; so one enemy takes a cell of 0.8 by 0.8 m.

## 2. The unit

Value is measured in base cards. A base card is a card of the lowest rarity (`white`), and it is worth 1.

In damage a base card is worth **150 damage a minute**. An ordinary hero without cards deals about 25 a second, which is
1500 a minute ([bot runs](balance.md#eight-more-cards-in-every-pack-december-2026)), and the base damage card
(`power_cell`) adds 10% to it. It is the same 150 for every hero, and for the reference too, though 10% of its 0 would be
nothing.

The base cards that raise damage are worth the same 150 each: 10% damage, 10% crit chance (a crit is twice the damage) and
10% attack speed. The attack speed card (`reflex_booster`) used to give 15%, which is 1.5 units, and was lowered for that.

Bonuses of different kinds multiply, so a mix is worth more than its cards one by one: 16 cards of one kind give 2400 DPM,
the best mix of 16 (6 + 5 + 5) gives 3900. That is as it should be, a good combination is the player's gain: cards are not
weakened for it, and it changes no price. Prices are counted with cards of one kind, 150 each.

A card of another rarity is worth several base ones:

| Rarity | Value | Damage a minute |
|---|---|---|
| Base (`white`) | 1 | 150 |
| Green (`green`) | 2 | 300 |
| Epic (`epic`) | 3 | 450 |
| Legendary (`red`) | 9 | 1350 |

Green and epic are as the base pack is built. The nine comes from the chests: with it a unit costs nearly the same in all
three, 19.2, 18.2 and 20.0 gold (a small chest holds 1.30 units for 25 gold, a large one 2.75 for 50, a rare one 5.00 for
100). This is what a card of the rarity should be worth.

Two more counts agree with the four numbers:

- **Exactly equal chests.** With 20 gold a unit in all three the chests ask for 1, 1.5, 3.5 and 8. With a green card at 2
  no exact answer makes sense (an epic one would be worth 1.1), so 1, 2, 3 and 9 are the whole numbers that miss by 5%
  at most from the middle.
- **Rarity against value.** Of all the chests on a planet (70% small, 22% large, 8% rare) a card is white in 56.0% of
  cases, green in 24.1%, epic in 15.3% and legendary in 4.6%. Times their values that is 29, 25, 24 and 22% of the power
  a hero gets: every rarity brings about a quarter.

A unit from a chest costs about 19 gold at the first prices, so a card is worth 19, 38, 57 and 171 gold.

In 0.6.0 two things did not keep to these values:

- **Stat cards of the base pack** give less: a green one 1.8 on average, an epic one 2.1 and a legendary one 7.3 (Kinetic
  Heart 5.1, Mirror Nerves 6.7, Hundred Faces 7.5 with 16 different cards, Heavy Blood 9.8). Luck and the extra jump are
  left out, no base card has them.
- **The terminal** asks 30, 65, 100 and 150 gold, which is 30, 32.5, 33.3 and 16.7 a unit: a legendary card is sold there
  at about half its price, which would be 290.

## 3. Damage without an area

An ability that deals its damage linearly, with no area effect, is valued by its damage a minute (DPM). Its value is the
number of base cards the reference needs to reach the same DPM:

    value = DPM / 150

The DPM is what the ability's own hero deals with it to one target in a minute of constant use, with full mana at the
start and every hit landing, without cards and passives (a passive has a value of its own). It is a whole minute and not a
burst, so that cooldowns, reloads and mana limit the ability as they do in the game.

| Ability | Damage of a hit | Hits a minute | DPM | Value |
|---|---|---|---|---|
| Hex's guns | 5 | 360 | 1800 | 12.0 |

Count the hits in whole server ticks of 1/60 s. The guns' cooldown of 0.15 s would make 400 of them, but they fire once in
10 ticks, which makes 360 (measured in 0.6.0).

## 4. An effect on one enemy

An ability that only puts an effect on an enemy, on one for each use, is worth the damage of the effect and what else the
effect does:

    value = DPM / 150 + effect

The DPM is counted as in 3, and damage is paid for once: an effect that only hurts, as burning, poison and bleeding do, is
worth its DPM and nothing more, though there are cards that give it. What an effect does besides damage is priced in one of
two ways:

- **It changes stats**, raises the hero's or lowers the enemy's: the number of base cards that change them as much, on
  average over the minute. A base card is 10% damage, 10% attack speed, 14% movement speed, 10% crit chance, 8% cooldown,
  4 armor or 25 health. An enemy's resistance lowered by 10% counts as 10% damage.
- **It does anything else:** the value of the cheapest card that gives the same effect, however strong or long it is.
  A stun is 2 (a green card).

An ability that deals damage of its own and puts an effect as well is worth both together.

| Ability | Effect | The same in base cards | Value |
|---|---|---|---|
| Hex's overdrive | +30% attack speed, 36 s of the minute (18 shots of 2 s) | 3 of 10% attack speed, 60% of the time | 1.8 |
| Navij's ghostliness | -30% physical resistance of the enemy from the third hit on | 3 of 10% damage | 3 |

## 5. No damage and no card like it

An effect or an ability that deals no damage and has no equivalent among the cards, base or other, is worth 1 legendary
card.

Ruda's flight, Hex's walking on walls and its leap, and Navij's dash are such: no card gives any of them.

## 6. An area or a chain

An ability whose damage or effect takes an area or runs along a chain is worth what it is worth on one enemy (3 and 4),
times the mean of its use on a lone enemy and on a crowd:

    value = value on one enemy * (1 + crowd) / 2

The crowd is the number of enemies the ability hits there on average. How many fit into the area does not tell it, because
an area is hardly ever full: the farther a place is from the middle, the rarer somebody stands in it. The places are the
cells of the reference (0.8 m, see 1) that lie wholly inside the circle, one of them in the middle. They are numbered from
the middle, and place k is taken in one case out of k:

    crowd = 1 + 1/2 + 1/3 + ... + 1/N

| Radius, m | 1 | 1.5 | 2 | 2.5 | 3 | 5 | 7 | 10 | 14 | 18 |
|---|---|---|---|---|---|---|---|---|---|---|
| Places, N | 1 | 5 | 9 | 21 | 29 | 97 | 213 | 437 | 885 | 1489 |
| Crowd | 1.00 | 2.28 | 2.83 | 3.65 | 3.96 | 5.16 | 5.94 | 6.66 | 7.36 | 7.88 |
| (1 + crowd) / 2 | 1.00 | 1.64 | 1.91 | 2.32 | 2.48 | 3.08 | 3.47 | 3.83 | 4.18 | 4.44 |

From 2.5 m on the last row is about 1.5 + ln(radius).

In a chain enemy number k is there in one case out of k as well, and a hit for a part of the damage counts as that part.
Navij's lightning jumps to three more enemies for half the damage: 1 + (1/2 + 1/3 + 1/4) / 2 = 1.54.

### A shot that goes through enemies

It is counted as an area, only its places lie on one straight line through the middle of the crowd. Each of them is taken
as often as in a circle, and that depends on how far it is from the middle:

| Distance from the middle, m | 0.8 | 1.6 | 2.4 | 3.2 | 4 |
|---|---|---|---|---|---|
| Somebody stands there | 32% | 9% | 4% | 2% | 1% |

There are two places at every distance, before the middle and behind it. A shot that goes through everybody, as Hex's rail
does, meets 2.07 enemies on average, at any length from 15 m on, for the far places are seldom taken:
(1 + 2.07) / 2 = 1.54.

A shot that goes on only through what it kills, as Navij's spear does, gets to a place only when one hit was enough for
everybody before it. With d for the share of enemies that die from one hit, and q for how often a place is taken (1 for
the middle):

    crowd = (1 - product of (1 - (1 - d) * q) over the places) / (1 - d)

| Die from one hit, d | 0 | 25% | 50% | 75% | 100% |
|---|---|---|---|---|---|
| Crowd | 1.00 | 1.19 | 1.43 | 1.72 | 2.07 |
| (1 + crowd) / 2 | 1.00 | 1.10 | 1.21 | 1.36 | 1.54 |

d is counted by the health the enemies are made with, before the difficulty adds to it, and by how often each kind comes.
The spear's 60 damage kills 49% of those who come to the ten planets of 0.6.0: spiders, imps, hoppers, wisps, stingers and
locusts. Its own blow decides whether it flies on; the lightning of a full charge comes after that.

### Abilities counted so far

| Ability | On one enemy | (1 + crowd) / 2 | Value |
|---|---|---|---|
| Ruda's fire, 10 m | 320 DPM, the burning in it: 2.13 | 3.83 | 8.2 |
| Navij's lightning | 520 DPM: 3.47 | 1.27 | 4.4 |
| Hex's rail | 550 DPM: 3.67 | 1.54 | 5.6 |
| Navij's spear, 14 full charges a minute | 840 DPM of the spear: 5.6 | 1.21 | 6.8 |
| and the lightning of its charge | 560 DPM: 3.73 | 1.27 | 4.7 |

The DPM of the lightning is measured in 0.6.0, that of the fire, the rail and the spear is calculated from their numbers
(the fire goes off 16 times a minute, as measured in 0.6.0).

"One case out of k" is an assumption, the simplest one there is; if areas come out too dear or too cheap, this is what to
change. It is of the order the game's rules give: by the director's income the waves of the first planet grow from 4
enemies to 11, so that 2 to 6 are alive on average while a wave is being killed, and a circle of 5 to 10 m gives 5 to 7.

## 7. A whole hero

A hero is worth the sum of its abilities and passives, each by the rules above, and of its body, counted from the reference
in base cards: 25 health, 0.7 m/s (14% of an ordinary hero's 5 m/s) or 1.2 m of jump is 1, and so is 1 health a second (the
archived `nanobots`). Mana is not counted: it is in the DPM of what it pays for. The numbers are those of the rebalance
of 27 December 2026 ([rebalance/heroes.md](rebalance/heroes.md)).

| | Navij | Ruda | Hex |
|---|---|---|---|
| **All** | **64.9** | **66.6** | **68.9** |
| of it damage | 24.2 | 25.8 | 23.6 |
| damage on a lone enemy | 13.6 | 11.8 | 17.9 |

| Navij | How it is counted | Value |
|---|---|---|
| Ghost grasp, 14 m, 3 a minute | a hold is a stun: 2 * 4.18 = 8.4; one spear each time goes through all in the fist 3.6 | 11.9 |
| Spear | see 6 | 11.5 |
| Dash | no such card | 9 |
| Mana the spear brings back | 6 for every enemy hit: 3 more lightnings on a lone enemy, 21 more in a crowd | 4.7 |
| Lightning | see 6 | 4.4 |
| Sprint | 50% more speed, 2.5 m/s | 3.6 |
| Ghostliness | see 4; the grasp puts the same stacks, and they are paid for once | 3 |
| Ghost tide | 7.3 with full mana; half of it is there on average over the minute, which leaves 29% | 2.1 |
| Slide | 2.6 m won in every 2.9 s of jumping and sliding, 0.9 m/s | 1.3 |
| Body | 100 health 4.0, 5 m/s 7.1, 1 health a second 1, a jump of 1.5 m 1.25 | 13.4 |
| **All** | | **64.9** |

| Ruda | How it is counted | Value |
|---|---|---|
| Fire | see 6 | 8.2 |
| Defilement | 4.67 stacks on average: 47% less magic resistance is 4.7, 56% less speed 4.0 | 8.7 |
| Flight | no such card | 9 |
| Field that slows shots | the nearest card, `point_defense`, is legendary | 9 |
| Beam | 290 mana a minute, 12 a second: 24 s of 60 damage, 1450 DPM | 9.7 |
| Sea of blood, 18 m | nothing on a lone enemy; in a crowd 8 fires a minute, over the fire's own burning 36 damage to 6.66 and 48 to 1.22: 2390 DPM | 8.0 |
| Hoarded mana | 16 kills in the first minute by 1.5, 12 on average; 20 mana is 1 (the archived `mana_cell`) | 0.6 |
| Body | 100 health 4.0, 6 m/s 8.6, 1 health a second 1 | 13.5 |
| **All** | | **66.6** |

The hoard goes on growing, by about 1.2 a minute of fighting.

| Hex | How it is counted | Value |
|---|---|---|
| Guns | see 3 | 12.0 |
| Ultimate, 2 a minute | slam of 5 m with a stun: (0.4 + 2) * 3.08 = 7.4; the rotary's 60 DPM over the guns' 0.4; 20 armor less for 18 s 1.5 | 9.3 |
| Mortar, 5 m, 7 a minute | 210 DPM 1.4, 40% less speed and 30% less attack speed for 8.4 s 0.82; both * 3.08 | 6.8 |
| Walls | no such card 9; 5% damage from up there 0.5 | 9.5 |
| Leap | no such card | 9 |
| Rail, 11 a minute | see 6 | 5.6 |
| Overdrive | see 4 | 1.8 |
| Body | 100 health 4.0, 6 m/s 8.6, 1 health a second 1, a jump of 1.5 m 1.25 | 14.8 |
| **All** | | **68.9** |

Rail, mortar and ultimate are paid from the same mana. Each is counted above as if it had the starting mana to itself; the
mana the guns bring pays for all of them together: 254 in a minute against 255.
