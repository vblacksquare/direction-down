# Units of value

The ruler of the balance: what anything in the game is worth, in one unit. The rules are added one by one, as they are
agreed on. How bots measure a run: [balance.md](balance.md).

## 1. The reference

The reference is a character with 1 HP and 0 of everything else: no damage, no abilities, no speed, armor or mana. It is
worth 0, and everything is counted from it.

## 2. The unit

Value is measured in base cards. A base card is a card of the lowest rarity (`white`), and it is worth 1.

In damage a base card is worth **150 damage a minute**. An ordinary hero without cards deals about 25 a second, which is
1500 a minute ([bot runs](balance.md#eight-more-cards-in-every-pack-december-2026)), and the base damage card
(`power_cell`) adds 10% to it. It is the same 150 for every hero, and for the reference too, though 10% of its 0 would be
nothing.

## 3. Damage without an area

An ability that deals its damage linearly, with no area effect, is valued by its damage a minute (DPM). Its value is the
number of base cards the reference needs to reach the same DPM:

    value = DPM / 150

The DPM is what the ability's own hero, without cards, deals with it to one target in a minute of constant use, with full
mana at the start and every hit landing. It is a whole minute and not a burst, so that cooldowns, reloads and mana limit
the ability as they do in the game.

| Ability | Damage of a hit | Hits a minute | DPM | Value |
|---|---|---|---|---|
| Hex's guns | 9 | 360 | 3240 | 21.6 |

Count the hits in the game and not from the definition. The guns' cooldown of 0.15 s would make 400 of them, but they
fire once in 10 server ticks, which makes 360 (measured in 0.6.0).
