# Cards: requiem, bastion, relics, vows

All 92 cards of the four packs, priced by [balance-units.md](../balance-units.md) in the ordinary minute of the
[README](README.md). Values are in units (1 = one white card = 150 damage a minute), for a first copy. 73 cards were changed,
19 left exactly as they were. Everything here is arithmetic on the code: nothing was played, run or measured, and the test
expectations that were updated were not run either.

The values are estimates. A damaging card is within about a third of its figure; a card that hangs on a judgement (risen
enemies, stuns, death prevented, gold, synergies) is less sure than that.

| Rarity | Cards | Changed | Mean before | Mean after | Mean without Hungry Moons and Vow of Challenge, before |
|---|---|---|---|---|---|
| white | 36 | 30 | 1.54 | 1.03 | – |
| green | 20 | 13 | 2.69 | 1.97 | – |
| epic | 20 | 18 | 4.97 | 2.98 | – |
| legendary | 16 | 12 | 16.85 | 8.12 | 11.2 |

## Requiem

| Card | Rarity | How it is counted | Before | After | Change |
|---|---|---|---|---|---|
| Wake Candle | white | 25 kills x chance x 30, 0.8 of the souls find somebody | 1.60 | 1.00 | chance % 40 → 25 |
| Grave Chill | white | slow x share of the minute, stacking when put again, x area round a corpse | 2.82 | 1.22 | time s 1 → 0.6; radius m 4.5 → 3 |
| Black Ribbon | white | stacks by kills, held at 85% of the cap | 1.70 | 1.02 | bonus % 4 → 3; cap 20 → 12 |
| Bone Whistle | white | 25 kills, each makes one 25-damage hit stronger | 2.08 | 1.04 | bonus % 50 → 25 |
| Ill Inheritance | white | synergy: counted as if one white ailment card feeds it | ~0.8 | ~0.8 | same |
| Long Vigil | white | no kill for 6 s in 30% of the time | 0.60 | 1.05 | bonus % 20 → 35 |
| Restless Spirit | white | one strike per wait, 0.6 of the time somebody is in reach | 2.10 | 1.05 | wait s 4 → 8 |
| Jar of Souls | white | 4 blows a minute, each frees the stored souls | 3.2 | 1.07 | souls 6 → 2 |
| Mourning Veil | white | a reduction on the blow after a kill, 0.8 of blows | 1.07 | 1.07 | cap 75 → 55; a later copy adds 10% share (was 25%) |
| Mourner's Lyre | epic | 30% of 60 hits, four notes (k-th enemy 1/k), the last stuns | 1.58 | 2.69 | share % 35 → 80 |
| Seal of Sorrow | green | its three ailments by their damage and slow, plus the bonus while all three hold | 0.75 | 1.93 | chance % 15 → 35 |
| Second Toll | green | 20% of 60 hits and every crit (10%, a hit of 50) dealt again at the share | 2.30 | 1.90 | share % 60 → 50; a crit answers by the hit's `proc` |
| Gravedigger's Spade | green | enemy health it cuts off, t / (1 - t), 0.85 of enemies are no boss | 0.54 | 1.87 | below % 6 → 18 |
| Dirge | green | stacks on one enemy: 80% short fights, 20% an elite or boss at the cap | 0.96 | 1.92 | step % 4 → 8; cap 40 → 80 |
| Burial Shroud | epic | death prevented one time in three (3) plus the haste; judgement | 3.2 | 3.2 | same |
| Vial of Tears | green | 25 kills / every x heal, 60 health = 1 u | 0.69 | 2.08 | every 12 → 6; heal 20 → 30 |
| Open Grave | epic | zones per minute x damage over time x area round a corpse, plus its slow at 2.7 stacks | 9.1 | 2.93 | wait s 5 → 18 |
| Three Knives | epic | 25 kills x 3 knives x damage, 0.8 find somebody | 12.8 | 3.2 | damage 32 → 8 |
| Death Mask | legendary | risen enemies standing x their DPM (about 800), plus 1 for drawing blows; judgement | 9.0 | 9.0 | same |
| Borrowed Face | epic | mean of the three faces (6.8, 3.75, 6.7) x share of the minute | 1.53 | 2.68 | time s 8 → 14 |
| Hungry Skulls | legendary | heal from kills (up to 4 u) plus one skull per 10 health healed | 16.5 | 8.3 | heal 8 → 4 |
| Life on Loan | legendary | death prevented once a planet or more | 9.0 | 9.0 | same |
| Ferryman's Chain | legendary | pulls per minute x its share x the dragged crowd, plus the hold | 17.1 | 8.7 | wait s 1.2 → 8 |

## Bastion

| Card | Rarity | How it is counted | Before | After | Change |
|---|---|---|---|---|---|
| Thorn Carapace | white | 4 blows x damage x crowd within reach | 0.93 | 0.93 | same |
| Second Wind | white | 4 blows a minute, the 4 s wait eats one in five | 0.53 | 1.05 | heal 10 → 20 |
| Deep Roots | white | heal per second while standing (20% of the time) | 0.40 | 1.00 | heal 2 → 5 |
| Quiet Wall | white | 4 barriers a minute, 60 = 1 u | 1.00 | 1.00 | same |
| Stubborn Stone | white | armor for half of the time | 1.00 | 1.00 | same |
| Drum of the Steadfast | white | bonus x enemies within 8 m (crowd there x 0.45) | 0.54 | 1.08 | bonus % 4 → 8 |
| Iron Rations | white | 2.6 chests x (heal + barrier) | 2.62 | 1.09 | heal 40 → 15; barrier 20 → 10 |
| Riveted Hide | white | share taken off an 8-damage blow, 4r / (1 - r) | 1.33 | 0.92 | less 2 → 1.5; a later copy adds 1 less (was as the first) |
| Brickwork | white | 60 hits x barrier, 60 = 1 u | 1.00 | 1.00 | same |
| Eggshell | green | one blow in every rest, the share of 4 a minute it takes whole | 5.0 | 2.00 | wait s 12 → 30; a later copy shortens the rest by 4 s, down to 10 s (was one more blow) |
| Grudge Ledger | green | 4 blows x stored damage, no more than the cap | 0.64 | 1.92 | back % 300 → 900 |
| Cold Welcome | green | blows that meet it rested x area damage, plus its slow | 1.95 | 1.95 | same |
| Proud Shield | green | under a barrier 2/3 of the time, if the hero has a barrier card | 1.67 | 1.67 | same |
| Heavy Stance | green | a reduction while standing (20% of the time) | 0.20 | 1.87 | share % 20 → 70; cap 60 → 80 |
| Oath Banner | epic | bonus to damage and attack speed, half of the time inside | 2.20 | 3.0 | bonus % 22 → 30 |
| Crumbling Wall | epic | its barrier, plus the burst and stun each time it breaks | 4.1 | 3.1 | time s 1 → 0.5 |
| Citadel | legendary | barrier (up to 4 u) plus a stun on those around | 6.8 | 7.8 | stun s 2.5 → 3 |
| Storm Ring | epic | strikes per minute x damage x crowd up to 3 | 6.5 | 3.2 | wait s 0.5 → 1 |
| Last Bastion | legendary | max health plus the cut off the biggest blows | 4.4 | 8.1 | max health 100 → 200 |
| Overflowing Chalice | epic | lifesteal of 1500 damage, plus 40% for the overflow barrier | 1.40 | 2.80 | lifesteal % 4 → 8; spell lifesteal % 4 → 8 |
| Point Defense | legendary | half of the blows shot down (4) plus the shots at enemies | 35.5 | 8.8 | damage 35 → 20; wait s 0.4 → 1.5; damage no longer grows with copies |
| Stone Guard | legendary | golems standing x 1.6 plus the blows they draw, 4 u per golem | 3.1 | 8.4 | time s 25 → 45; wait s 30 → 15 |
| Waxed Cloak | epic | its stats, the barrier and the burn on two afflictions a minute | 2.64 | 2.64 | same |

## Relics

| Card | Rarity | How it is counted | Before | After | Change |
|---|---|---|---|---|---|
| Rusted Key | white | a free chest a planet at 1 card a chest, found 3 of 4 | 1.31 | 1.05 | key chest odds % 55/28.67/14/2.33 → 80/14/3.67/2.33 |
| Ash Pouch | white | kills that refill all abilities; a full refill is 1.5 extra uses | 2.16 | 1.08 | chance % 6 → 3 |
| Glass Charm | white | bonus, alive half of the time | 1.00 | 1.00 | same |
| Dead Coin | white | gold a minute, 19 gold = 1 u, paid back within a planet | 6.3 | 1.05 | chance % 15 → 5; gold 4 → 2 |
| Crooked Die | white | mean of the three gifts x 10 of 12 s | 1.51 | 1.13 | gift % 20 → 15 |
| Treasure Compass | white | bonus per chest, mean over a planet of 21 chests, 10 at most | 2.29 | 1.14 | bonus % 3 → 1.5 |
| Sand Glass | white | freeze seconds held a minute | 2.00 | 1.00 | time s 0.75 → 0.5; wait s 8 → 20 |
| Milestone | white | value on planet 3 | 1.50 | 0.90 | bonus % 5 → 3 |
| Seventh Bead | white | bonus / 7 | 1.43 | 1.00 | bonus % 100 → 70 |
| Ring of Ash | green | rings opened a minute (11 great blows, its rest) x 3 waves x damage x area | 8.3 | 1.91 | need 120 → 50; damage 45 → 8 |
| Ring of Rime | green | rings opened a minute x area damage, plus the freeze | 12.5 | 2.09 | need 120 → 50; damage 120 → 15; time s 1.5 → 0.5; wait s 10 → 30 |
| False Bottom | epic | 21 chests x chance x the average card (1.9 u) | 8.8 | 3.2 | chance % 22 → 8 |
| Twin Idol | green | 4 cards with a twin | 1.20 | 2.00 | bonus % 3 → 5 |
| Beggar's Crown | green | gold from hits minus gold lost to blows (purse of 30) | 6.1 | 2.02 | chance % 20 → 6; loss % 8 → 2 |
| Lost Parcel | green | one card by its odds, a planet | 1.65 | 1.65 | same |
| Hollow Ring | epic | rings opened a minute x burst x area, plus gathering counted as a short stun | 14.8 | 3.2 | need 120 → 50; damage 135 → 30; wait s 10 → 40 |
| Torn Page | legendary | copies x the average card (1.9 u) | 3.8 | 9.5 | copies 2 → 5 |
| Rust Mite | epic | damage gained on physical hits (2/3) from stripped armor, 80% ordinary and 20% boss | 1.34 | 2.66 | armor 2 → 10; cap 40 → 60 |
| Hungry Moons | legendary | moons x damage x area, 0.9 of the time somebody is in reach (before its meals) | 71.4 | 7.4 | damage 120 → 25; wait s 3 → 6; meal s 60 → 240 |
| Traitor's Ring | legendary | turned enemies standing x their DPM, plus the kills it removes | 15.7 | 9.4 | chance % 10 → 6 |
| Mad Censer | legendary | 12 spells, mean of its five wonders | 19.9 | 9.1 | damage 110 → 40 |
| Deep Bloom | epic | cards turned x the step of a rarity (1.82 u) | 1.82 | 3.6 | cards 1 → 2 |
| Coin Storm | epic | extra damage while there is spare gold (half of the time) minus the gold spent | 10.7 | 2.89 | share % 45 → 100; gold 2 → 1; cost and gold now grow with copies |

## Vows

| Card | Rarity | How it is counted | Before | After | Change |
|---|---|---|---|---|---|
| Vow of Weight | white | armor minus move speed | 1.79 | 1.04 | armor 10 → 7 |
| Vow of Fever | white | attack speed minus health | 2.20 | 1.00 | attack speed % 30 → 18 |
| Vow of the Road | white | move speed minus armor | 0.54 | 1.04 | move speed % 25 → 32 |
| Vow of Silence | white | no spell for 6 s in a third of the damage; minus max mana | -0.17 | 1.00 | bonus % 25 → 60 |
| Vow of Hunger | white | heal per kill minus health | 1.90 | 1.07 | heal 6 → 4 |
| Vow of the Far | white | bonus on 42% of the damage, minus damage | 0.68 | 1.10 | bonus % 40 → 50 |
| Vow of the Near | white | bonus on 30% of the damage, minus damage | 0.20 | 0.95 | bonus % 40 → 65 |
| Vow of Fasting | white | damage minus healing lost (60 a minute healed besides regen) | 1.90 | 1.00 | damage % 22 → 13 |
| Vow of Precision | white | damage x crit multiplied, from a crit of 200% | 0.81 | 0.81 | a later copy adds crit_mult 0.05 (was 0.25) and damage -7% (was -8%) |
| Glass Oath | green | damage minus health | 2.50 | 2.50 | same |
| Blood Debt | green | damage 1.0, lifesteal at its end a second with 85 health 1.7, minus health 0.6 | 0.80 | 2.10 | damage % 0 → 10; health -30 → -15, a later copy -5; lifesteal % stays 8 |
| Vow of Stillness | epic | bonus for 20% of the time plus the move speed it takes | 0.63 | 2.53 | bonus % 85 → 180 |
| Vow of the Open Wound | green | crit chance minus health paid per crit | 2.25 | 2.25 | same |
| Vow of Poverty | green | bonus half of the time | 2.00 | 2.00 | same |
| Vow of Prayer | green | cooldown minus attack speed | 1.75 | 1.75 | same |
| Vow of the Mountain | epic | health minus move speed | 4.3 | 3.1 | max health 130 → 100 |
| Dead Man's Die | epic | luck at Fate Core's price (0.7 = 3 u) minus damage | 1.50 | 2.79 | luck 0.7 → 1 |
| Vow of the Last Day | epic | damage minus health | 4.7 | 3.2 | damage % 65 → 50 |
| Vow of the Storm | epic | 12 spells x damage x up to 5 enemies, minus armor | 5.9 | 3.0 | damage 55 → 35 |
| Vow of the Hollow | legendary | barrier (up to 4 u) minus health | 2.00 | 2.00 | same |
| Vow of Challenge | legendary | challenges a planet x cards x the average card (1.9 u), 11 at most | 41.8 | 7.6 | wait s 30 → 240 |
| Vow of Ecstasy | legendary | bonus while up, minus the hangover and the health it costs to fight harder | 7.7 | 7.7 | same |
| Vow of the Arena | legendary | bonus minus enemies' bonus, up 12 of 20 s with the hero inside 4/5 of that: 0.48 | 5.7 | 9.1 | bonus % 130 → 200 |

## Flat damage

A card's damage goes through `Combat.deal`, which multiplies it by the hero's damage percent and by the cards that add
damage (`damage_bonus`). Item damage has `proc` 0, so it does not crit and does not set off "hit" cards; attack speed only
brings what comes from hits more often. A card's flat damage therefore misses two of the three multipliers of a hero's
damage. By damage percent alone it grows, by the README's growth, about 1, 1.8, 2.7, 3.5, 4.3 over the planets, against
enemies' health of 1, 2.15, 6.5, 12.9, 22.8 with the pace part of the rebalance (1 to 4.9 in 0.6.0) and a hero's whole
damage of 1, 4.7, 14, 33, 68. Against the new health a flat card keeps about a fifth of its worth on the last planet.
Flat heals and barriers do not grow at all. All damage cards are priced on the first planet; the mechanic was left as it
is.

Cards that deal a share of the hit grow with the hero. Ferryman's Chain and Coin Storm also undo the hit's `proc`, so they
are worth the same to every hero. Mourner's Lyre and Second Toll do not: their chance, the Toll's answer to a crit too,
is multiplied by the hit's `proc` and their share is of that hit, and most of Hex's hits are gun shots of 5 with `proc`
0.125. With Hex the Lyre is worth about 2.1 (2.7 in the ordinary minute) and the Second Toll about 1.3 (1.9).

## The rings and the three heroes

Ring of Ash, Ring of Rime and Hollow Ring open when one enemy takes their `need` within a second. The heroes' part of the
rebalance brings Hex down (guns 30 a second, rail 50), and a need of 120 would be out of his reach, so it is 50. Only the
heroes' own attacks count (card damage and burning have `proc` 0). No other card in these packs waits for a size of blow. With the numbers of `feature/rebalance-heroes`:

| Hero | How it reaches 50 | Chances a minute |
|---|---|---|
| Navij | one spear (60, more with a charged bolt) | about 14 |
| Ruda | nine of a second's ten beam pulses on one enemy (54 with her 50 mana) | about 10 |
| Hex | one rail shot (50) | about 11 |

The rings are priced at 11 chances a minute: with their rests Ring of Ash opens 3.9 times a minute, Ring of Rime 1.7,
Hollow Ring 1.3. The "before" column has them as they were, with 6 chances at 120. The need is flat, so later in a run the
chances only become more frequent, and the rest caps what that gives.

## Burning that stacks

The heroes' part also changes stacking: an application past the cap replaces only as many stacks as it brings, and a weaker
one no longer prolongs a stronger pile. The cards here are not moved by it: each pile they make has one strength (Borrowed
Face's embers, Mad Censer's fire, Rust Mite's corrosion, Waxed Cloak's ailments). Where a card burns an enemy Ruda has lit,
it now takes over one weak stack a hit instead of all five at once.

## Assumptions

- Areas are counted by rule 6 of the price ruler: value on one x (1 + crowd) / 2. Round a corpse the middle place is
  empty: (crowd - 1) / 2. A card with a target cap takes no more than its cap.
- An effect on an area, chain or line (slow, stun, freeze) is multiplied by the same area factor and the same share of
  reach as damage. A slow put again before it ends adds a stack, up to three, and each stack counts (Open Grave: 2.7
  stacks; Grave Chill: about 1.3 when two kills come close).
- Only the first copy is priced. Later copies were checked against 1.5 of it, with numbers that grow together counted
  together. Beggar's Crown, Point Defense, Mourning Veil, Riveted Hide, Eggshell and Vow of Precision were changed for
  it.
- A card is priced without the other cards it may combine with, except where it is nothing without them (Proud Shield,
  Ill Inheritance, Sorrow Seal).

## Figures added to the ordinary minute

| Figure | Value |
|---|---|
| Another enemy alive near a kill: within 8 m; 12 m and more | 60%; 80% |
| A critical hit, for a card that answers one | 10% of hits, each twice the mean hit |
| An enemy within reach at a random moment: 3-6 m; 8-9 m; 11-14 m; 18 m; 22 m and more | 30%; 45%; 60%; 85%; 90% |
| At the time of a blow somebody is within 6 m | 70% |
| Blows | at random, half within 4 s of another, half of them shots |
| Stun, freeze or pull that holds: 3 s held a minute or more | 2 u (less in proportion), then by the area rule |
| One stack of slow for the whole minute | 2.9 u |
| Damage not taken, a share r | 4r / (1 - r) u, times the share of time or blows it covers |
| A barrier that is always laid again | up to 4 u |
| Healing besides regeneration | 60 a minute |
| Lifesteal's end a second (`lifesteal_cap`, [pace.md](pace.md)): 2% of full health | 120 a minute at 100 health, on damage that flows evenly; Overflowing Chalice's 8% just reaches it |
| The average card out of a chest | 1.9 u |
| Purse | 30 gold on average; above a small chest's price half of the time |
| A great blow (50 on one enemy in 1 s) | about 11 chances a minute |
| An enemy that fights for the hero | about 800 damage a minute |
| An enemy stays in a zone on the ground | half of its time, and holds 2.7 stacks of its slow for each second in it |
| No spell for 6 s; no kill for 6 s | a third of the damage; 30% of the time |
| Elite or 25th-kill face | 2 a minute |
| Stacks kept up by kills | 85% of the cap |
| Physical share of damage | 2/3 |
| A value that grows by planet | counted on planet 3 |
| A hidden chest is found | 3 times of 4 |
| A hero with a barrier card is under a barrier | 2/3 of the time |
| The hero is inside the Arena's ring while it lasts | 4/5 of the time |

## Cards that could not really be priced

- Ill Inheritance: worth what the hero's ailment cards are worth, nothing without one. Left alone.
- Sorrow Seal and Proud Shield: the bonus needs other cards. The Seal is now mostly its own ailments.
- Shroud, Reprieve, Death Mask: survival and allies, counted by judgement. All left alone.

## For the author

1. **Vow of the Hollow** (legendary) is worth 2 and no number can reach 9: the barrier counts up to 4 u and the health it
   takes is subtracted. It needs another gift or another rarity. Left as it is.
2. **Three Knives** (epic) was worth about 13: three knives from every kill. Its damage went from 32 to 8 a knife.
3. **Vow of Stillness** (epic) needs +180% while standing to be worth its rarity, and **Heavy Stance** (green) takes 70%
   off blows while standing. Both are very strong for a hero who never moves and nothing for one who does not stand.
4. **Rusted Key** (white) was over the price of a white card. The chest it opens now gives poorer cards (white 80%,
   green 14%, epic 3.7%; legendary unchanged).
5. **Hungry Moons** (legendary) is now about 7.4 before its meals and eats a card once in four minutes, so about once a
   planet; with that meal it is worth about 10. It dealt 17-49% of the spearman's damage in bot journeys before; check
   it there again.
6. **Coin Storm** (epic) is very sensitive to how much gold lies spare: with a full purse all the time it is near 7, with
   none it is nothing.
7. **Grudge Ledger** (green): later copies only raise a cap that a single copy seldom reaches, so they add nearly nothing.
8. **Rust Mite**: its `cap` value is only shown in the text, the real limit is the effect's 60 stacks. The value now says
   60 too (it said 40).
9. **Traitor's Ring**: its `bonus` value (200%) is read by nothing; a turned enemy gets the +300% of the "risen" effect.
10. **Vow of the Challenge** (legendary) was worth about 40: a challenge every 30 s. It now rests 240 s, about two a planet.
11. **Open Grave** (epic) was worth about 9, more than half of it the slow that stacks: a grave now opens once in 18 s.
12. **Later copies held low.** Mourning Veil, Riveted Hide and Eggshell add less with a later copy than with the first
    (Eggshell's copies only shorten its rest), so they no longer stack as the other cards do; the test that asks for it
    lets these three pass. Vow of Precision: from the sixth copy on each one takes more than it gives.
13. **Vow of Poverty**: the bonus holds while the gold is under a sum that grows with prices but not with the chests the
    hero has bought, each of which makes the next 6% dearer. Late on a planet the next chest costs more than the sum, so
    saving for it takes the bonus away.
