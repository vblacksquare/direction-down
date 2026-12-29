# The Guardian (`guardian`, the last city)

An old beast the city kept chained under its square. It ends its arrival by tearing its chains out, and then fights with
what was done to it: the chains, the masonry grown on its back, the bells, the furnace in its chest. One phase, no gates,
no immunity. Code: `mods/core/guardian.gd`, looks `guardian_fx.gd`. 24 m tall, 6 m wide, walks at 3 m/s.

## Abilities

Damage as written (lands 30% harder: 32 is 42). Ranges are the ones in the game, the boss's size in.

| Ability | Job | Cooldown, s | Windup, s | Damage | On the move | What answers it |
|---|---|---|---|---|---|---|
| Chain sweep (`lash`) | pressure, close | 4.5 | 1.35 | 32 | no | jump it, get behind it, or out past 22 m |
| Block off its back (`hurl`) | at range, air | 5.5 | 1.55 | 32 | 0.5 | turn or stop as it leaves |
| Leap | distance, air | 10 | 1.55 | 32, then a ring 20 | no | out of the 7.5 m circle, then jump the ring; open 1.5 s |
| Chains (`chains`) | ground | 15 | 1.7 | 28; lying: 14 a trip | no | jump them, or go round |
| Tocsin (`toll`) | the city's brood | 21 | 1.8 | 4 spiders | 0.6 | kill them |
| The furnace (`furnace`) | signature | 30 | 3.2 | 32 magical | no | behind a slab it raised, low; open 2.4 s after |

- **Chain sweep**: 100° to each side, 22 m, up to 1.2 m over the ground.
- **Block**: splash, led at a mover, up to 75 m, reaches whoever flies.
- **Leap**: it springs up and swats whoever hangs over the circle, to 20 m. The ring runs out to 22 m from where it
  lands; whoever the leap itself took is passed by. Not used under 13 m.
- **Chains**: one across where the hero is going and two running out past them on either side, a pen open towards the
  beast (with more heroes, one more across each, five at most). They lie for 10 s: walking into one trips (14, legs slowed
  1 s, at most once in 2 s). Nothing over 0.9 m is caught.
- **Furnace**: it raises slabs of paving, one a few steps from every hero and more round the square, tears its furnace
  doors open, and a wall of heat turns once round it (95°/s, 48 m), starting away from the hero it faces. Only who is
  behind a slab and lower than it is passed by; in the air there is no shelter. It will not use it in the first 9 s.

## How it thinks

Common head of the bosses (`warband/bosses.gd`) with `nature`, and its own `boss.choose`:

- a hero **in the air** leaves it the block, the leap and the furnace;
- one **behind cover** (no line from its chest): the leap comes over it, the block is worth half;
- one **at its legs** (under 11 m): the sweep; chains rather not;
- one **running round** it: chains, strung ahead;
- one whose **ability is spent**: the leap.

Pairs: chains → sweep, leap or block; leap → sweep; sweep → chains or block; tocsin → chains or furnace; furnace →
sweep, leap or block; block → leap. Each pair can be got out of: a trip leaves the jump and the dash, the sweep is warned
for 1.35 s, the leap for 1.55 s.

## The four heroes

| Hero | Gets hurt by | Gets the better of it |
|---|---|---|
| Navij, Toll (close) | sweep, the ring after a leap | jump the sweep; strike while it is open after the leap and the furnace |
| Hex (far) | leap, block, chains | move off the circle late, turn under the block, the open seconds are far shots |
| Ruda (flies) | block, leap's swat (under 20 m), furnace | fly higher than the swat, turn from the block, come down behind a slab |

## Damage

As in [../rebalance/bosses.md](../rebalance/bosses.md): attacks used in equal numbers as far as their cooldowns let
them, 0.7 s between two, one in four hits. A minute holds two furnaces and about 2.5 of each other ability: (32 sweep +
32 block + 32 + 10 leap and ring + 28 + 7 chains and a trip) × 2.5 + 32 × 2 = 416, a quarter of it **104 a minute** before
the 30%, plus the spiders. Counted only; nothing was measured.

## What became of the old phases

- **On the chain / Tocsin / Furnace**, the gates, the immunity, the body that changed (`bearings`): gone.
- Kept: the chain sweep and the block; one leap (the second one gone) with the fists' ring now under it; the tocsin's
  spiders; the furnace, as the signature (its slabs and fire, not its beams); the tearing of the chains, now the end of
  the arrival; the thickening smoke of its chimneys as plain wear.
- Gone: fists, cracks, falling masonry, the flail, high beams, coals, eruptions, and with the last two what the thinking
  enemies made of them (`warband_trail`, `warband_fire`: not registered any more).
- Its three yellow items stay, as themes: Fetters (sweep, leap, chains), Bells (tocsin, block), Furnace.
