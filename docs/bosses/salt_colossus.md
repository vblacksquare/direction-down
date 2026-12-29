# The Salt Colossus (`salt_waste`)

A sluice that walks. One phase: every ability from full health to none, no health gate, no turning blows away. Under 35%
its right arm hangs off its ring on the chain ("idle@2", "walk@2"): wear only.

## Abilities

Damage is written without the boss's `damage_pct` 30 (casts in nobody's name carry it in their own number). Cooldown and
windup in seconds, distances in metres.

| Ability | Cooldown | Windup | Damage | What it is | What answers it |
|---|---|---|---|---|---|
| Blade stab (right, left) | 5 | 1.1 | 25 | a blade driven down where the hero stands, out to 11 | step off the circle |
| Rolled ring | 9 | 1.5 | 32 | the right ring rolls down a lane 24 long | step aside |
| ... and back | | 1.3 | 25 | it returns by a bow through where the hero stood when it turned | move again |
| Brine | 12 | 1.4 | 32 burst, 20 ring | a burst ahead, then a low ring running out 18 | jump the ring |
| ... walls | | 1.6 | 10 | salt walls 6.5 × 3.4 grow 11–17 from it, one by each hero | cover; do not stand on one |
| Striding throw | 9 | 1.4 | 10 a shard, 25 a blade | salt from both rings while it takes three 6–9 strides | move; stay off the blade marks |
| Chain arm | 10 | 1.7 | 32 | the loose arm whirled low round it (7.5), walking | jump, or out of reach |
| Sluice (signature) | 26 | 3.0 | 32, once | a torrent out of the empty ring turns once round the floor (7–45) | a salt wall, between its legs, above 16 |

- **Walls** stand 40 s, at most 6. Blades, footfalls, the swinging arm, the rolled ring and the boss's own legs break
  them; the torrent breaks each one as it passes. They are ground: heroes can climb them.
- **Sluice**: it starts 150° behind the nearest hero, one way or the other, and takes 4.8 s round, so there are at least 5 s
  from the first sign to run to a wall (at most 18 away). The floor is shown red, the ground behind each wall warm. It is
  chosen only when every hero has a wall within reach. Spent after it for 2.5 s, bent over its knees.
- **Strides** carry it 18–27 in one throw, over players. No footfalls are cast when every hero is high in the air.
- Moves during the throw (0.3, plus the strides) and the chain arm (0.5); rooted for the rest.

## How it picks

Chains: stab → the other stab or the chain arm; rolled ring → stab or throw; throw → stab or chain arm; brine → sluice or
rolled ring. On top of its mind: more throw at a flyer; ring and throw at a hero behind a wall; chain arm and stabs at one
hugging its legs; brine and throw at one running round it; the heavy ones at one who has just spent an escape; less brine
while three walls stand. Against the heroes: Navij chain arm and ring, Hex throw and ring, Ruda throw, Toll chain arm
and stabs.

## The four heroes

| Hero | Against it |
|---|---|
| Navij | dashes aside from the ring and again from its return; stays between the legs for the sluice; strikes while it is spent |
| Hex | punishes from range while it stands without its ring; walls stop Hex's shots too, so cover costs damage |
| Ruda | the ground blows pass under her; the shards reach her, and so does the sluice up to 16 |
| Toll | jumps the chain arm and the brine ring; a wall is where he waits out the torrent, next to where it will stride |

## Damage a minute

By the count of `docs/rebalance/bosses.md` (one hit in four, equal uses, 0.7 between, further hits of one attack at half):
seven attacks take 29.7 s plus pauses, 1.7 uses each a minute; one of each adds up to 233 (the throw counted as one
shard, two halves and one blade), **about 101 a minute**, 103 with walls growing underfoot. Under the 114 asked: the
signature alone holds it 10.5 s. Counted only; balance is judged by playing.

## What became of the phases

- Shut (stabs, ring, throw), Brine, Loose (the arm): all there from the start; their names and lang keys are gone.
- The attack and move speed the later phases gave are gone.
- The arm hanging on its chain is the one bearing left, under 35%.
