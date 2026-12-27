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
| Hex's overdrive | +30% attack speed, the whole minute | 3 of 10% attack speed | 3 |
| Navij's ghostliness | -30% physical resistance of the enemy from the third hit on | 3 of 10% damage | 3 |

## 5. No damage and no card like it

An effect or an ability that deals no damage and has no equivalent among the cards, base or other, is worth 1 legendary
card.

Ruda's flight and Hex's walking on walls are such: no card gives either.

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

| Ability | On one enemy | (1 + crowd) / 2 | Value |
|---|---|---|---|
| Ruda's fire, 10 m | 628 DPM, the burning in it: 4.19 | 3.83 | 16.0 |
| Navij's lightning | 520 DPM: 3.47 | 1.27 | 4.4 |

The DPM is measured in 0.6.0.

"One case out of k" is an assumption, the simplest one there is; if areas come out too dear or too cheap, this is what to
change. It is of the order the game's rules give: by the director's income the waves of the first planet grow from 4
enemies to 11, so that 2 to 6 are alive on average while a wave is being killed, and a circle of 5 to 10 m gives 5 to 7.
