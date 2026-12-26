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

A card of another rarity is worth several base ones: a green one 2 and an epic one 3, as the base pack is built, and a
legendary one (`red`) 9. The nine is a working figure: with it a base card costs about the same in all three chests, 18 to
20 gold.

## 3. Damage without an area

An ability that deals its damage linearly, with no area effect, is valued by its damage a minute (DPM). Its value is the
number of base cards the reference needs to reach the same DPM:

    value = DPM / 150

The DPM is what the ability's own hero deals with it to one target in a minute of constant use, with full mana at the
start and every hit landing, without cards and passives (a passive has a value of its own). It is a whole minute and not a
burst, so that cooldowns, reloads and mana limit the ability as they do in the game.

| Ability | Damage of a hit | Hits a minute | DPM | Value |
|---|---|---|---|---|
| Hex's guns | 9 | 360 | 3240 | 21.6 |

Count the hits in the game and not from the definition. The guns' cooldown of 0.15 s would make 400 of them, but they
fire once in 10 server ticks, which makes 360 (measured in 0.6.0).

## 4. An effect on one enemy

An ability that only puts an effect on an enemy, on one for each use, is worth the damage of the effect and the effect
itself:

    value = DPM / 150 + effect

The DPM is counted as in 3, and an effect that does not hurt has none. The effect itself is priced in one of two ways:

- **It changes stats**, raises the hero's or lowers the enemy's: the number of base cards that change them as much, on
  average over the minute. A base card is 10% damage, 15% attack speed, 14% movement speed, 10% crit chance, 8% cooldown,
  4 armor or 25 health. An enemy's resistance lowered by 10% counts as 10% damage.
- **It does anything else:** the value of the cheapest card that gives the same effect, however strong or long it is.
  Burning, poison and bleeding are 1 (white cards), stun is 2 (a green one).

An ability that deals damage of its own and puts an effect as well is worth both together.

| Ability | Effect | The same in base cards | Value |
|---|---|---|---|
| Hex's overdrive | +30% attack speed, the whole minute | 2 of 15% attack speed | 2 |
| Navij's ghostliness | -30% physical resistance of the enemy from the third hit on | 3 of 10% damage | 3 |

## 5. No damage and no card like it

An effect or an ability that deals no damage and has no equivalent among the cards, base or other, is worth 1 legendary
card.

Ruda's flight and Hex's walking on walls are such: no card gives either.

## 6. An area or a chain

An ability whose damage or effect takes an area or runs along a chain is worth what it is worth on one enemy (3 and 4),
times the mean of its use on 1 enemy and on 10:

    value = value on one enemy * (1 + enemies hit out of 10) / 2

- **An area** hits as many of the ten as fit into its circle: the whole cells of 0.8 m in it (see 1), with one of them in
  the middle. A cell that is only partly inside does not count. If all ten fit, it is (1 + 10) / 2 = 5.5.
- **A chain** hits the first enemy and those it jumps to, and one hit for half the damage counts as half an enemy. Navij's
  lightning jumps to three more for half the damage: (1 + 2.5) / 2 = 1.75.

| Ability | On one enemy | Mean of 1 and 10 | Value |
|---|---|---|---|
| Ruda's fire | 628 DPM and burning: 4.2 + 1 = 5.2 | 5.5 | 28.5 |
| Navij's lightning | 520 DPM: 3.5 | 1.75 | 6.1 |

Measured in 0.6.0, a minute on 1 enemy and a minute on 10: the fire deals 628 and 6264, the lightning 520 and 1300.

How many enemies fit into a circle:

| Radius, m | 1 | 1.5 | 2 | 2.5 | 3 | 5 | 7 | 10 | 14 | 18 |
|---|---|---|---|---|---|---|---|---|---|---|
| Whole cells | 1 | 5 | 9 | 21 | 29 | 97 | 213 | 437 | 885 | 1489 |
| Mean of 1 and 10 | 1 | 3 | 5 | 5.5 | 5.5 | 5.5 | 5.5 | 5.5 | 5.5 | 5.5 |

All ten fit from 2.1 m on. A real crowd stands as close: of 30 spiders round a hero who does not move, 18 are within 2.5 m
of him (0.6.0).
