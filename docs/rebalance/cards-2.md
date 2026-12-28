# Cards: requiem, bastion, relics, vows

All 92 cards of the four packs, priced by [balance-units.md](../balance-units.md) in the ordinary minute of the
[README](README.md). Values are in units (1 = one white card = 150 damage a minute), for a first copy. On 28 December
2026 green, epic and legendary cards went to the new values of [rarity.md](rarity.md): 3, 6 and 18 (within 2.4-3.8,
4.8-7.6 and 14-22). Everything here is arithmetic on the code: nothing was played, run or measured, and the test
expectations that were updated were not run either.

In the tables of green, epic and legendary cards "Before", "After" and "Change" are of 28 December. In the rows of white
cards they are of 27 December, when the white cards got their price: they did not move since, the Rusted Key aside.

The values are estimates. A damaging card is within about a third of its figure; a card that hangs on a judgement (risen
enemies, stuns, death prevented, gold, synergies) is less sure than that.

| Rarity | Cards | Changed on 28 December | Mean before | Mean after | Outside the tolerance |
|---|---|---|---|---|---|
| white | 36 | 1 | 1.03 | 1.02 | as on 27 December |
| green | 20 | 20 | 1.97 | 3.03 | none |
| epic | 20 | 19 | 2.98 | 5.97 | none |
| legendary | 16 | 16 | 8.12 | 18.12 | none |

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
| Mourner's Lyre | epic | 30% of 60 hits, four notes (k-th enemy 1/k), the last stuns | 2.69 | 5.9 | share % 80 → 180; time s 0.6 → 1.2 |
| Seal of Sorrow | green | its three ailments by their damage and slow, plus the bonus while all three hold | 1.93 | 3.0 | chance % 35 → 45; bonus % 35 → 60 |
| Second Toll | green | 20% of 60 hits and every crit (10%, a hit of 50) dealt again at the share | 1.90 | 3.0 | share % 50 → 80 |
| Gravedigger's Spade | green | enemy health it cuts off, t / (1 - t), 0.85 of enemies are no boss | 1.87 | 3.0 | below % 18 → 26; cap 30 → 40 |
| Dirge | green | stacks on one enemy: 80% short fights (half a stack), 20% an elite or boss at the cap | 1.92 | 3.0 | step % 8 → 15; cap 80 → 120 |
| Burial Shroud | epic | death prevented one time in three (3), the haste and its health; judgement | 3.2 | 6.0 | time s 6 → 8; speed % 45 → 70; max health 0 → 65 |
| Vial of Tears | green | 25 kills / every x heal, 60 health = 1 u | 2.08 | 3.1 | heal 30 → 44 |
| Open Grave | epic | zones per minute x damage over time x area round a corpse, plus its slow at 2.7 stacks | 2.93 | 6.1 | damage 7 → 24 |
| Three Knives | epic | 25 kills x 3 knives x damage, 0.8 find somebody | 3.2 | 6.0 | damage 8 → 15 |
| Death Mask | legendary | risen enemies standing x their DPM (about 800), plus 1 for drawing blows; judgement | 9.0 | 17.8 | chance % 12 → 18; time s 30 → 42 |
| Borrowed Face | epic | mean of the three faces (10.2, the ward counted at 4, 10.5) x share of the minute | 2.68 | 5.5 | time s 14 → 20; burn 8 → 12; face damage % 20 → 30; ward % 30 → 45; face speed % 45 → 70, attack speed % 35 → 55 |
| Hungry Skulls | legendary | heal from kills (up to 4 u) plus one skull per 10 health healed | 8.3 | 17.9 | damage 110 → 270; a skull's bite steals no life and its kill sets off no card |
| Life on Loan | legendary | death prevented once a planet or more (9) plus its health and damage | 9.0 | 18.0 | max health 0 → 150; damage % 0 → 30 |
| Ferryman's Chain | legendary | pulls per minute x its share x the dragged crowd, plus the hold | 8.7 | 17.8 | share % 130 → 420 |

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
| Eggshell | green | 60 / rest u: the share of 4 blows a minute it takes whole | 2.00 | 3.0 | wait s 30 → 20 |
| Grudge Ledger | green | 4 blows x stored damage, no more than the cap | 1.92 | 3.0 | back % 900 → 1400 |
| Cold Welcome | green | blows that meet it rested x area damage, plus its slow | 1.95 | 3.0 | damage 30 → 55 |
| Proud Shield | green | under a barrier 2/3 of the time, if the hero has a barrier card | 1.67 | 3.0 | bonus % 25 → 45 |
| Heavy Stance | green | a reduction while standing (20% of the time) | 1.87 | 3.0 | share % 70 → 79; cap 80 → 85 |
| Oath Banner | epic | bonus to damage and attack speed, half of the time inside | 3.0 | 6.0 | bonus % 30 → 60; the oath holds up to 240 stacks (was 200) |
| Crumbling Wall | epic | its barrier, plus the burst and stun each time it breaks | 3.1 | 6.0 | damage 75 → 170; time s 0.5 → 1; rest between bursts s 1 → 3 |
| Citadel | legendary | barrier (up to 4 u), a stun on those around, its health and armor | 7.8 | 18.1 | stun s 3 → 4; max health 0 → 150; armor 0 → 12 |
| Storm Ring | epic | strikes per minute x damage x crowd up to 3 | 3.2 | 6.0 | damage 9 → 17 |
| Last Bastion | legendary | max health plus the cut off the biggest blows | 8.1 | 18.1 | max health 200 → 450 |
| Overflowing Chalice | epic | lifesteal of 1500 damage, 40% more for the overflow barrier, plus its health | 2.80 | 6.2 | lifesteal % 8 → 12; spell lifesteal % 8 → 12; max health 0 → 50 |
| Point Defense | legendary | half of the blows shot down (4) plus the shots at enemies | 8.8 | 18.4 | damage 20 → 60 |
| Stone Guard | legendary | golems standing x 1.6 plus the blows they draw, 4 u per golem, plus its health | 8.4 | 18.3 | time s 45 → 50; max health 0 → 225 |
| Waxed Cloak | epic | its stats, the barrier and the burn on two afflictions a minute | 2.64 | 5.9 | barrier 14 → 40; max health 30 → 90 |

## Relics

| Card | Rarity | How it is counted | Before | After | Change |
|---|---|---|---|---|---|
| Rusted Key | white | a free chest a planet at 1.48 cards' worth a chest, found 3 of 4 | 1.05 | 1.11 | key chest odds % 80/14/3.67/2.33 → 87.67/9.33/1.83/1.17 |
| Ash Pouch | white | kills that refill all abilities; a full refill is 1.5 extra uses | 2.16 | 1.08 | chance % 6 → 3 |
| Glass Charm | white | bonus, alive half of the time | 1.00 | 1.00 | same |
| Dead Coin | white | gold a minute, 19 gold = 1 u, paid back within a planet | 6.3 | 1.05 | chance % 15 → 5; gold 4 → 2 |
| Crooked Die | white | mean of the three gifts x 10 of 12 s | 1.51 | 1.13 | gift % 20 → 15 |
| Treasure Compass | white | bonus per chest, mean over a planet of 21 chests, 10 at most | 2.29 | 1.14 | bonus % 3 → 1.5 |
| Sand Glass | white | freeze seconds held a minute | 2.00 | 1.00 | time s 0.75 → 0.5; wait s 8 → 20 |
| Milestone | white | value on planet 3 | 1.50 | 0.90 | bonus % 5 → 3 |
| Seventh Bead | white | bonus / 7 | 1.43 | 1.00 | bonus % 100 → 70 |
| Ring of Ash | green | rings opened a minute (11 great blows, its rest) x 3 waves x damage x area | 1.91 | 3.1 | damage 8 → 13 |
| Ring of Rime | green | rings opened a minute x area damage, plus the freeze | 2.09 | 3.0 | damage 15 → 42 |
| False Bottom | epic | 21 chests x chance x the average card (2.09 u) | 3.2 | 6.1 | chance % 8 → 14 |
| Twin Idol | green | 4 cards with a twin | 2.00 | 3.0 | bonus % 5 → 7.5 |
| Beggar's Crown | green | gold from hits minus gold lost to blows (purse of 30) | 2.02 | 3.0 | chance % 6 → 8 |
| Lost Parcel | green | its cards x the average card by the parcel's odds (1.81 u), a planet | 1.65 | 3.6 | cards 1 → 2; parcel odds % 60/25/13.33/1.67 → 75.83/16.67/6.67/0.83 |
| Hollow Ring | epic | rings opened a minute x burst x area, plus gathering counted as a short stun | 3.2 | 6.1 | damage 30 → 150 |
| Torn Page | legendary | cards copied by their worth, 18 a planet | 9.5 | 18.0 | copies 5 → worth 18; a card once; cards that give cards are not copied |
| Rust Mite | epic | damage gained on physical hits (2/3) from stripped armor, 80% ordinary and 20% boss, plus its damage | 2.66 | 6.0 | armor 10 → 20; damage % 0 → 25 |
| Hungry Moons | legendary | moons x damage x area, 0.9 of the time in reach; mean of 2 and 4 moons (less the card eaten) on the first planet | 7.4 | 18.9 | damage 25 → 48, a later copy 5 less, down to 25; moons stop at 12; no card is eaten at 12 |
| Traitor's Ring | legendary | turned enemies standing x their DPM, plus the kills it removes | 9.4 | 18.1 | chance % 6 → 8; time s 25 → 38 |
| Mad Censer | legendary | 12 spells, mean of its five wonders | 9.1 | 18.4 | damage 40 → 100 |
| Deep Bloom | epic | cards turned x the step of a rarity (2.96 u) | 3.6 | 5.9 | same |
| Coin Storm | epic | extra damage while there is spare gold (half of the time) minus the gold spent | 2.89 | 5.9 | share % 100 → 160 |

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
| Glass Oath | green | damage minus health | 2.50 | 3.0 | damage % 35 → 40 |
| Blood Debt | green | damage 2.0, lifesteal at its end a second with 85 health 1.7, minus health 0.6 | 2.10 | 3.1 | damage % 10 → 20 |
| Vow of Stillness | epic | bonus for 20% of the time plus its health, minus the move speed it takes | 2.53 | 5.9 | bonus % 180 → 250; max health 0 → 50 |
| Vow of the Open Wound | green | crit chance minus health paid per crit | 2.25 | 3.0 | crit chance % 25 → 33 |
| Vow of Poverty | green | bonus half of the time | 2.00 | 3.0 | bonus % 40 → 60 |
| Vow of Prayer | green | cooldown minus attack speed | 1.75 | 2.7 | cooldown % -30 → -37.5 |
| Vow of the Mountain | epic | health minus move speed | 3.1 | 5.9 | max health 100 → 170 |
| Dead Man's Die | epic | luck at Fate Core's price (0.7 = 3 u) minus damage | 2.79 | 6.0 | luck 1 → 1.75 |
| Vow of the Last Day | epic | damage minus health | 3.2 | 6.0 | damage % 50 → 78 |
| Vow of the Storm | epic | 12 spells x damage x up to 5 enemies, minus armor | 3.0 | 6.0 | damage 35 → 56 |
| Vow of the Hollow | legendary | barrier (up to 4 u), armor and damage minus health | 2.00 | 18.0 | armor 0 → 24; damage +100% |
| Vow of Challenge | legendary | challenges a planet x cards x the average card (2.09 u), 8 cards a chest at most | 7.6 | 18.2 | cards 2 → 4, two copies 8 (the gift was capped at 5); wait s 240 → 220 |
| Vow of Ecstasy | legendary | bonus and speed while up, minus the hangover and the health it costs to fight harder | 7.7 | 17.9 | bonus % 140 → 260; time s 7 → 12; speed % 70 → 65 (half a step a stack → a quarter) |
| Vow of the Arena | legendary | bonus minus enemies' bonus, up 16 of 20 s with the hero inside 4/5 of that: 0.64 | 9.1 | 18.0 | bonus % 200 → 290; time s 12 → 16 |

## Flat damage

A card's damage goes through `Combat.deal`, which multiplies it by the hero's damage percent and by the cards that add
damage (`damage_bonus`). Item damage has `proc` 0, so it does not crit and does not set off "hit" cards; attack speed
only brings what comes from hits more often. A card's flat damage therefore misses two of the three multipliers of a
hero's damage. By damage percent alone it grows, by the README's growth, about 1, 1.8, 2.7, 3.5, 4.3 over the planets,
against enemies' health of 1, 2.15, 6.5, 12.9, 22.8 with the pace part of the rebalance (1 to 4.9 in 0.6.0) and a hero's
whole damage of 1, 4.7, 14, 33, 68. Against the new health a flat card keeps about a fifth of its worth on the last
planet. Flat heals and barriers do not grow at all. All damage cards are priced on the first planet; the mechanic was
left as it is.

Cards that deal a share of the hit grow with the hero. Ferryman's Chain and Coin Storm also undo the hit's `proc`, so
they are worth the same to every hero. Mourner's Lyre and Second Toll do not: their chance, the Toll's answer to a crit
too, is multiplied by the hit's `proc` and their share is of that hit, and most of Hex's hits are gun shots of 5 with
`proc` 0.125. With Hex the Lyre is worth about four fifths (4.6) and the Second Toll about 2.1 (3.0 in the ordinary
minute).

## The rings and the three heroes

Ring of Ash, Ring of Rime and Hollow Ring open when one enemy takes their `need` within a second. The heroes' part of
the rebalance brings Hex down (guns 30 a second, rail 50), and a need of 120 would be out of his reach, so it is 50.
Only the heroes' own attacks count (card damage and burning have `proc` 0). No other card in these packs waits for a
size of blow. With the numbers of `feature/rebalance-heroes`:

| Hero | How it reaches 50 | Chances a minute |
|---|---|---|
| Navij | one spear (60, more with a charged bolt) | about 14 |
| Ruda | nine of a second's ten beam pulses on one enemy (54 with her 50 mana) | about 10 |
| Hex | one rail shot (50) | about 11 |

The rings are priced at 11 chances a minute: with their rests Ring of Ash opens 3.9 times a minute, Ring of Rime 1.7,
Hollow Ring 1.3. The need is flat, so later in a run the chances only become more frequent, and the rest caps what that
gives.

## Burning that stacks

The heroes' part also changes stacking: an application past the cap replaces only as many stacks as it brings, and a
weaker one no longer prolongs a stronger pile. The cards here are not moved by it: each pile they make has one strength
(Borrowed Face's embers, Mad Censer's fire, Rust Mite's corrosion, Waxed Cloak's ailments). Where a card burns an enemy
Ruda has lit, it now takes over one weak stack a hit instead of all five at once.

## Assumptions

- Areas are counted by rule 6 of the price ruler: value on one x (1 + crowd) / 2. Round a corpse the middle place is
  empty: (crowd - 1) / 2. A card with a target cap takes no more than its cap.
- An effect on an area, chain or line (slow, stun, freeze) is multiplied by the same area factor and the same share of
  reach as damage. A slow put again before it ends adds a stack, up to three, and each stack counts (Open Grave: 2.7
  stacks; Grave Chill: about 1.3 when two kills come close).
- Only the first copy is priced. Later copies were checked against 1.5 of it, with numbers that grow together counted
  together. Beggar's Crown, Point Defense, Mourning Veil, Riveted Hide, Eggshell and Vow of Precision were changed for
  it on 27 December; on 28 December no later copy is over the limit: Heavy Stance adds 1.5 u to 3.0, Vow of Ecstasy
  19.4 u to 17.9 (its time does not grow), Vow of Challenge 18.2 u to 18.2, Vow of the Hollow about 14 u to 18, Hungry
  Moons 11.3 u to 14.3, Torn Page 18 u to 18.
- A card is priced without the other cards it may combine with, except where it is nothing without them (Proud Shield,
  Ill Inheritance, Sorrow Seal).
- The average card is 2.09 u out of a chest (85, 11 and 4 small, large and rare chests of 100), 1.81 u out of the
  parcel. A card opened by Deep Bloom goes up 2.96 u: white to green 2, green to epic 3, epic to legendary 12, by the
  same shares.
- A plain stat that a card got is priced by the ruler as it is: 25 health, 4 armor or 10% damage is 1.
- A death prevented is worth 9 at most, so Life on Loan, Citadel and the Shroud carry the rest in plain stats.
- A face of Borrowed Face is worth its stats: 10.2 for embers, 4 for the ward (a barrier laid again counts no more),
  10.5 for haste.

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
| The average card out of a chest | 2.09 u (1.9 before 28 December) |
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
- Sorrow Seal and Proud Shield: the bonus needs other cards. The Seal is mostly its own ailments.
- Shroud, Reprieve, Death Mask: survival and allies, counted by judgement.

## For the author

1. **Vow of the Hollow** (legendary) got 24 armor and +100% damage, so it is worth 18. Two copies still leave 1 health.
2. **Plain stats carry much of some legendary cards**: Last Bastion (450 health: 550 in all, and the lifesteal cap rises
   with it), Stone Guard (225 health), Citadel (150 health, 12 armor), Life on Loan (150 health, 30% damage).
3. **Hungry Moons** by copies, before the meals are taken off: 14.3, 25.6, 33.9, 39.3, 41.7, 44.6 u (2 to 12 moons).
   Each moon hits weaker the more there are. It dealt 17-49% of the spearman's damage in bot journeys before all this.
4. **Hungry Skulls** bite for 270. A bite steals no life and its kill sets off no card (a tag of `Combat.deal`,
   "feeds_nothing"; the "bloodthirst" modifier heeds it too), so no skull calls another. The hero's own kills and
   lifesteal feed them as before. What the skulls kill is missing from other kill cards.
5. **Torn Page** copies cards worth 18 a planet, each card once: one legendary, or three epic, or a mix. A bag with less
   than that of different cards gets less. Lost Parcel, Deep Bloom, Rusted Key, False Bottom, Vow of Challenge and the
   Page itself are never copied. A bag picked for it gives up to about 30.
6. **Standing still** is very strong: Vow of Stillness +250% damage, Heavy Stance 79% off blows (85% with two). With the
   armor of Citadel and others, little of a blow is left.
7. **Dirge** (green) gives +120% damage on an elite or a boss after eight hits, and +240% with two copies.
8. **Dead Man's Die** gives luck 1.75: a small chance comes about 2.7 times as often. It multiplies every chance card.
9. **Vow of the Last Day** still takes 45 health: two copies leave a hero 10, three leave 1. Vow of the Mountain or a
   health card is the way out, as before.
10. **Crumbling Wall** now bursts at most once in 3 s (was 1 s): a small barrier from Brickwork breaks on every blow,
    and 170 damage with a stun every second would hold everybody about for good.
11. **Stone Guard**: a hero who is hurt all the time has three golems standing.
12. **Vow of Ecstasy** gives +260% damage for 12 of every 16 s of casting, **Vow of the Arena** +290% inside its ring.
13. **Coin Storm** is very sensitive to how much gold lies spare: with a full purse all the time it is near 12, with
    none it is nothing.
14. **Grudge Ledger**: later copies only raise a cap that a single copy seldom reaches, so they add nearly nothing.
15. **Rust Mite**: its `cap` value is only shown in the text, the real limit is the effect's 60 stacks.
16. **Traitor's Ring** and **Death Mask**: the `bonus` value is read by nothing, both get the +300% of the "risen"
    effect.
17. **Later copies held low.** Mourning Veil, Riveted Hide and Eggshell add less with a later copy than with the first
    (Eggshell's copies only shorten its rest); the test that asks for linear growth lets four pass: these three and
    Hungry Moons, whose later copy adds moons and weakens each. Vow of Precision: from the sixth copy on each one takes
    more than it gives.
18. **Gold on a card** (Dead Coin, Beggar's Crown, Coin Storm, Vow of Poverty) is the first planet's sum, times the
    planet's pay step, so each keeps its share of the income on every planet. Prices grow faster than pay, so against a
    chest it is worth less on later ones ([pace.md](pace.md)). Vow of Poverty's sum does not follow the chests the hero
    has bought: late in a run it is under half of a small chest.
