# The Pawnbroker

A mod (`mods_src/pawnbroker`), on the first planet beside the Rotten Tree. An old moneylender: an axe with a percent sign cut
through it, a bouquet of hydrangeas. Denis's own ideas, the graphs and the sums, are the heart of her; **interest** ties the
fight together: what lies on the ground grows, and she comes back for it.

## Abilities

Damage is written without her +30%. `cd` cooldown, seconds. "Moves" is the share of her speed while she winds up.

| Ability (`id`) | Job | cd | Windup / after | Damage | Moves | What answers it |
| --- | --- | --- | --- | --- | --- | --- |
| Sweep (`pawn_sweep`): the axe round a 160° arc, about 10 m | Pressure | 5 | 0.9 / 1.0 | 22 | no | Jump (it is 1 m high), back out, get behind |
| Leap (`pawn_lunge`): from 8 to 60 m, a circle of 5 m, three coins round the crater | Distance | 7 | 1.3 / 1.9 | 32 | no | Step out; then her axe is stuck, 1.9 s to hit her |
| Graphs (`pawn_sine`, `pawn_cosine`, `pawn_run`): sine, cosine, then both slide along the axis for 3.5 s | Ground | 9 | 0.75 + 0.55 + 0.6 | 12, 12, 8 | 0.5 | Stand between the lines, jump them, fly over |
| Coins (`pawn_coins`): salvos of 1, 2, 4 up to 70 m, up in the air too; what misses lies | Air | 8 | 1.1 / 0.8 | 5 a coin | 0.5 | Change your way after each rap; cover |
| Calling in (`pawn_collect`): every lying coin comes home to her along a line | Interest | 14 | 1.6 / 0.8 | 14 (+4, +10 grown) | 0.4 | Take the coins first; step out of the lines |
| Audit (`pawn_audit`): every hero is seized and set a sum | Signature | 36 | 2.0 / 1.0 | 0, Debt | no | Count. Nothing else: it reaches everywhere |

She comes down with `pawn_arrival` (9.8 m grown with her, 22) and leaves four coins.

**Interest.** A coin is worth 1, after 7 s 2, after 15 s 4; at most 10 lie. A hero who walks over one takes it. 4 in value
pays one stack of Debt; a hero who owes nothing keeps up to 4, and that pays the next wrong answer. So a coin taken is a
line less when she calls, and money against the sum to come.

**Sums.** Harder by one step a minute of the fight, and by one more for whoever carries two Debts or more; two seconds less
for each step (14, 12, 10). Debt: damage −10% and health regeneration −15%, up to five, until the planet is left behind.

## How it thinks

- Walks up to 7.5 m and heads off one who runs; keeps looking where an attack began while it walks.
- Sweep for whoever is at her legs; leap for one behind cover, running away or without a spent ability; sine for one who
  circles; coins for one in the air.
- Audit: not in the first 20 s, then before anything else whenever it is ready. Calling in only with 3 coins down, sooner
  the more they are worth.
- Sentences: leap → sweep → sine → coins → calling in → leap.
- Against the heroes: Ruda more coins and fewer graphs, Hex more leaps, Navij more sweeps, Toll more sweeps and calls.

## Damage a minute

About sixteen casts a minute. All of it landing on one hero: sweep 2.5 × 29, leap 3.5 × 42, graphs 3.5 × 41, coins 4 × 20,
calling in 1.5 × 23, about 470. A hero who avoids three blows in four takes about 118. Arithmetic only; Denis judges it by
playing.

## The old phases

Gone. "Overdue" (under half health: faster, harder sums) is `pawn_interest` removed; the sums grow with time and debt
instead. Under half health she still shoulders the axe and stops smiling (`bearings`), which changes nothing.
