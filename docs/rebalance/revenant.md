# The revenant

The first hero who fights hand to hand (`mods/core/revenant.gd`). A prototype: the numbers are counted by the ruler
([balance-units.md](../balance-units.md), section 7) and not played yet.

## What he does

| | |
|---|---|
| Sword, left button | Two cuts of 48 before him (4.5 m, 60 degrees to either side), 0.7 s each. If one has met somebody the third is the wide blow: 80 to everybody in the half circle of 5.5 m, 1.2 s, and nothing hurts him for the first 0.5 s of it. Swinging at the air never brings it. After 1.6 s without a blow the combo begins anew |
| Chain, right button | 25 m, 10 damage, 10 mana, every 5 s. A light enemy flies to him, one in the air too; to a heavy one, an elite or a boss he flies himself, at 32 m/s |
| Ghost run | After 2 s of running nothing hurts him for up to 4 s. A stop, a blow, the chain or a chest ends it. The next one 6 s later; every blow that meets somebody takes 1 s off. Out of the run the wide blow comes at once |
| Debt | Half of the damage he takes is owed to him for 3 s; a blow that meets somebody brings back up to 10% of his full health of it |
| Duel, F | The strongest enemy within 25 m (a boss first, then the most health in full) is chained to him for 8 s: a light one comes to him, to a heavy one he flies, and who gets farther than 7 m is taken back, except a boss. The blows of all other enemies are 70% weaker for him. If he kills it himself in that time, each blow of the sword has 0.2 more plain damage and he has 5 more health for the rest of the run. 20 mana, every 30 s; with nobody there it costs nothing |

All times are for attack speed 1. The half second without harm gets shorter with the blow: else attack speed 2.4 would make
him invulnerable for good.

The prize of a duel is a tenth of a white card: 15 of its 150 damage a minute over the 69 blows he deals in one is 0.22, taken
as 0.2. It is added before all that makes damage larger, so cards raise it like the rest of the blow. At two duels a minute,
all of them won, 30 minutes bring 12 damage a blow, 6 units.
The health is a fifth of a white card, whose worth is 25 health: 5 for each, 300 in those 30 minutes, 12 units more.

Enemies see the ghost and go after him; Navij's variation of the sprint hides him instead.

## Open

- The variations of a dead star: only his jump has them, so a shard always offers that one alone.
- Places for the cards worn on the body.
- Whether he hits for about 43% of the time, which is what the advance of two legendary cards is fair at.
