# Toll

The first hero who fights hand to hand (`mods/core/toll.gd`). A prototype: the numbers are counted by the ruler
([balance-units.md](../balance-units.md), section 7) and not played yet.

## What he does

| | |
|---|---|
| Sword, left button | Two cuts of 48 before him (4.5 m, 60 degrees to either side), 0.85 s each, of which it takes 0.55 s to land. If one has met somebody the third is the wide blow: 80 to everybody in the half circle of 5.5 m, 1.5 s, 0.75 s to land. Swinging at the air never brings it. After 1.6 s without a blow the combo begins anew |
| Chain, right button | 25 m, 10 damage, 10 mana, every 5 s. He flies to whoever it meets, light or heavy, on the ground or in the air, at 32 m/s, and then hangs beside it for up to 2 s, wherever it goes. He can strike there; a jump lets go. If the enemy dies by his hand in that time, the chain is ready again at once and its 10 mana are given back, and in the air he goes up a little and falls slowly for 1.2 s, so that he can catch the next one |
| Ghost run | After 2 s of running nothing hurts him for up to 4 s. In a jump he is seen and can be hurt while the 4 s run on; on the ground he is a ghost again for what is left of them. A stop, a blow, the chain or a chest ends it. The next one 6 s later; every blow that meets somebody takes 1 s off. Out of the run the wide blow comes at once |
| Debt | Half of the damage he takes is written into his debt, never more than his full health. It heals nothing by itself and burns down by 10% a second of what it was after the last blow on him, gone in 10 s (a level takes 0.5% off, down to 4%). Any healing but the Levy's brings 5% of the debt on top, out of the debt, at most once a second |
| Levy | A blow that meets somebody takes 10% of the debt and heals a quarter more than that |
| Duel, F | The strongest enemy within 25 m (a boss first, then the most health in full) is chained to him for 8 s: a light one comes to him, to a heavy one he flies. Where they meet a graveyard of 4 m rises round them. Who gets farther than 3.5 m from its middle is taken back, except a boss. All other enemies inside are thrown out over the fence, and held at it when they come back; they still shoot, and whoever stands at the fence strikes over it. Bosses and what is built where it stands stay. If he kills it himself in that time, each blow of the sword has 0.2 more plain damage and he has 2.5 more health for the rest of the run. 20 mana, every 30 s; with nobody there it costs nothing |

All times are for attack speed 1.

After the first play (29 December 2026) he was too strong against enemies who fight hand to hand and too weak against those
who shoot. So the wide blow lost its half second without harm, and the duel the 70% it took off the blows of all the others;
the chain now takes him to every enemy that keeps away from him, and a duel is fought by two.

Later the same day the author took half a legendary card (9 units) off the sword by its pace: a round of the combo takes 3.2 s
instead of 2.6, which makes 39.6 units of 48.8, 9.2 less. The debt pays back 5% a blow instead of 10. Counted as healing (5 health
at 56 blows a minute, 0.94 a second, 1 unit for each health a second) that is 4.7 units; the old one was 11.5 counted the
same way, so 6.9 are gone, about two fifths of a legendary card; half a legendary card would have been 3% a blow.

Since 31 December 2026 the two are apart (the author's design). The 4.7 units above are now the Levy's: 10% of a debt of 50
is the 5 health a blow they were counted with; a smaller debt gives less, a larger one more. The debt itself is listed with
1 unit, for what it adds to other healing; neither number has been played.

The prize of a duel is 0.2 damage: 11 a minute over the 56 blows he deals in one, 0.075 of a white card. It is added before all that makes damage larger, so cards raise it like the rest of the blow. At two duels a minute,
all of them won, 30 minutes bring 12 damage a blow, 4.5 units.
The health is a tenth of a white card, whose worth is 25 health: 2.5 for each, 150 in those 30 minutes, 6 units more.

Enemies see the ghost and go after him; Navij's variation of the sprint hides him instead.

## Open

- The variations of a dead star (`stars.md`, five for each ability) are only counted, like all of this.
- Places for the cards worn on the body.
- Whether he hits for about 43% of the time, which is what the advance of two legendary cards is fair at.
