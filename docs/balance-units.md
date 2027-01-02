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

| Rarity | Value | Damage a minute | Of the cards in chests | Of a hero's power |
|---|---|---|---|---|
| Base (`white`) | 1 | 150 | 74.5% | 36% |
| Green (`green`) | 3 | 450 | 15.4% | 22% |
| Epic (`epic`) | 6 | 900 | 7.8% | 22% |
| Legendary (`red`) | 18 | 2700 | 2.3% | 20% |

Until 28 December 2026 they were worth 1, 2, 3 and 9. The author made a legendary and an epic card twice as strong and
twice as rare, and a green one a base card stronger and 1.5 times as rare. A hero gets as much power for his gold as
before (53 units for 1000 gold, was 52), only in fewer and bigger pieces.

A unit costs nearly the same in all three chests, 18.2, 19.2 and 20.0 gold: a small one holds 1.38 units for 25 gold, a
large one 4.68 for 90, a rare one 10 for 200. The odds and the other sources are in [rarity.md](rebalance/rarity.md).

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
  A stun is 2: a green card gave it when a green card was worth 2, and a stun has not become better since.

An ability that deals damage of its own and puts an effect as well is worth both together.

| Ability | Effect | The same in base cards | Value |
|---|---|---|---|
| Navij's ghostliness | -30% physical resistance of the enemy from the third hit on | 3 of 10% damage | 3 |

## 5. No damage and no card like it

An effect or an ability that deals no damage and has no equivalent among the cards, base or other, is worth 9 units. That
was 1 legendary card when the rule was made; the cards have grown to 18 since, the abilities have not.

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
| Hex's rail, 20 s of the minute | 1000 DPM: 6.67 | 1.54 | 10.3 |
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
of 27 December 2026 ([rebalance/heroes.md](rebalance/heroes.md)), Hex's those of 1 January 2027.

| | Navij | Ruda | Hex |
|---|---|---|---|
| **All** | **64.9** | **66.4** | **64.0** |
| of it damage | 24.2 | 25.8 | 23.7 |
| damage on a lone enemy | 13.6 | 11.8 | 18.0 |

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
| Hoarded mana | 16 kills in the first minute by 1 (1.5 until 29 December 2026), 8 on average; 20 mana is 1 (the archived `mana_cell`) | 0.4 |
| Body | 100 health 4.0, 6 m/s 8.6, 1 health a second 1 | 13.5 |
| **All** | | **66.4** |

The hoard goes on growing, by about 0.8 a minute of fighting.

| Hex | How it is counted | Value |
|---|---|---|
| Guns | see 3 | 12.0 |
| Stomp, 7 m, 8 a minute | 240 DPM 1.6, a stun 2; both * 3.47 | 12.5 |
| Ultimate, 2 a minute | the mean of its three turrets, 20 s of the minute each, less the guns' 4.0 in that time | 6.2 |
| Walls | no such card 9; 5% damage from up there 0.5 | 9.5 |
| Leap | no such card | 9 |
| Body | 100 health 4.0, 6 m/s 8.6, 1 health a second 1, a jump of 1.5 m 1.25 | 14.8 |
| **All** | | **64.0** |

The turrets of the ultimate are made to be worth the same, so that the fight decides between them:

| Turret | DPM of a minute with 20 s of it | How it is counted | Value |
|---|---|---|---|
| Rotary | 3.5 * 18 a second: 1260 | 8.4; 20 armor less for a third of the minute 1.7 | 10.1 |
| Rail | 50 a second: 1000 | 6.67 * 1.54 | 10.3 |
| Mortar, 5 m | 25 a second: 500 | 3.33 * 3.08 | 10.3 |

On a lone enemy Hex is worth 18.0 with the rotary: the guns' 12.0 and the stomp's 1.6, and 4.4 that the rotary's damage is over
the guns'. The stomp and the ultimate ask for 160 mana in the minute and the leap for 110; the guns bring 144.

### A hero who fights hand to hand

The ruler counts every second as a second of hitting. A hero with nothing but a blade spends some of them on the way to the
enemy, so he gets an advance of two legendary cards: **36 units are taken off his sum**, and he may be worth that much more.
It is the author's decision of 29 December 2026: fair if he hits for about 43% of the time (one card would be fair at 63%).
That share is a guess and has to be looked at in play. The advance is for a hero whose main attack is a melee one, and it is lost with
a strong ranged attack.

Toll ([rebalance/toll.md](rebalance/toll.md)):

| Toll | How it is counted | Value |
|---|---|---|
| Sword, 4.5 m and 5.5 m | 55, 55 and 92 in 3.2 s, 3790 DPM: 25.3 on a lone enemy; in a crowd 2.6 are met on average, an even mean of both | 45.5 |
| Ghost run | sprint 3.6, no harm for up to 4 s in 12 no such card 9 | 12.6 |
| Chain, 25 m | takes him to anybody, up into the air as well, for 2 s; ready again at once after a kill in them; no such card | 9 |
| Debt | 10% of the debt a second on top of other healing, and health that comes back by itself is such: 6 a second at a debt of 60; the Levy takes its share of 60 and not of 50, 1.2 more | 7.2 |
| Levy | 10% of the debt a blow that lands and a quarter more, 6.25 health at a debt of 50; 0.94 blows a second: 5.9 health a second | 5.9 |
| Duel, 2 a minute | nobody else within 4 m of him for 8 s, no such card; what the wins add is counted as it comes, 0.2 for each: 0.1 of damage and 0.1 of health | 9 |
| Jump | 1.5 m | 1.3 |
| Body | 100 health 4.0, 5 m/s 7.1, 1 health a second 1 | 12.1 |
| **Sum** | | **102.6** |
| Advance for the melee | | **-36** |
| **All** | | **66.6** |

## 8. The number the player sees

Every item carries what one copy of it is worth, `ItemDef.power`, and the interface shows it as "Power". It is only
shown: no rule of the game goes by it.

| What | Where the number is |
|---|---|
| A card | the table `POWER` of its pack (`mods/core/*_pack.gd`): the column "After" of [rebalance/cards-1.md](rebalance/cards-1.md) and [cards-2.md](rebalance/cards-2.md), "Value" of [cards-3.md](rebalance/cards-3.md) |
| An inborn ability or passive, at level 1 | `POWER` in `innate_pack.gd`, `ruda.gd` and `hex.gd`: section 7 |
| What a boss leaves behind | `"power"` at the item in the boss's file |
| A hero's body | `CharacterDef.power`: 12.1 (Navij, its jump counted in `skill_jump`), 13.5 (Ruda and Hex) |
| Anything that says nothing | `RarityDef.power` of its rarity; a variation of a dead star, the ability it stands in for plus 4.5 |

A hero's total (`Power.of_hero`, `src/shared/power.gd`) is the body, plus every inborn item at its first level and half a
unit for each further copy (a level card of 1, 2, 4 or 10 points adds 0.5, 1, 2 or 5), plus every card times its copies.
An inborn item of a mod written for an API before 1.32 adds a whole unit a copy: its copies are whole levels. An ability
is counted once, by the item that gives it. Copies past a card's most or past the end of its numbers add nothing; an item
of levels ends only where every number its cards raise has an end. At the start of a run that is 64.9 for Navij, 66.5 for Ruda, 64.0 for Hex and 66.6 for Toll.

Each ability is shown with what the hero's cards add to it (`Power.of_grown`): its own number, plus the part of every
card's value that is of use to it. That part is the card's stats by section 2 and, if its behaviour concerns the ability,
the rest of its value; the cards where the game cannot tell it by the triggers are in `mods/core/card_boosts.gd`. A card
that helps several abilities is whole in each, so they add up to more than the hero.

A spear's number holds the mana it brings back (11.5 + 4.7), and Ruda's hoard the mana of her first minute only: what she
gathers later is not added. Combinations are not in it either: cards multiply each other (section 2), so a well matched
hero is stronger than the number says.

Where the tables of the rebalance give no number, it was counted by this ruler: Jump Implant 1.3 (a jump in the air,
1.25), Lucky Chip 3 and the Core of Fate 6 (their rarity's), Reprieve 9, the cards put away, what bosses leave behind,
Hex's second leap 4.5 and the weapons of the characters nobody can pick.
