# The Rotten Tree

The first planet's boss: the clearest of all to read, yet not beaten by standing still or running in a circle. One phase.
Code: `mods/core/boss.gd`, looks in `treant_fx.gd` and `treant_roots_fx.gd`, clips in `tools/blender/treant_anim.py`, test `tools/tests/treant.gd`.

Damage is as written in the attack: the boss's own 30% comes on top of it, and is already written into what it does not
cast itself (the closing ring, the lanes, the marked root), marked \*.

## What it has

| Ability (job) | Cooldown | Windup / recover | Damage | Answer |
|---|---|---|---|---|
| Swipes, right and left (pressure) | 3 | 0.95 / 0.75 | 25 | back out of the cone, or get behind it |
| Slam and wave (punish) | 8 | 1.35 / 0.7, rooted 2.2 after | 32, wave 22 | away from the fists, jump the ridge, then hit it |
| Vines (distance) | 14 | 1.5 / 0.7 | 8 a thrown one | step aside, or kill what hangs |
| Spit, walking (air) | 6 | 1.25 / 0.95 | 3 x 10 | move across it, or get behind a wall |
| Closing ring (ground) | 13 | 1.4 / 0.7 | 22, ring 31\* | out through the gap |
| Forest (signature) | 32 | 2.4, holds 8, 1.2 | lanes 29\*, burst 29\* | cut the marked roots, step out of lanes |

- **Ring.** 10 m round a hero, closes to 0.8 m in 5 s and stands 0.6 s. A gap of 75° to one side of the tree, never
  straight into it. Too high to jump; a hero overhead is not touched. It flings out over the wall, so nobody is held.
- **Forest.** A marked root for every hero comes up 13 m off, ahead and to one side, and crawls at them (4.2 m/s, 60
  health times the growth of enemies). Within 2 m it swells 0.9 s and bursts; cut, or outrun for 7 s, it does nothing.
  Lanes 2.6 m wide run in at the tree through each hero in turn at 0.6, 2.8 and 5.0 s, each shown 1.2 s. With every
  marked root cut the lanes stop, it loses 4% of its health and stands bare for the rest of the hold.

It walks on while it spits (0.75 of its speed). Everything else it does standing.

## How it picks

The common mind (`BossMind`, and the warband head's `nature`) with its own weighing in `boss.choose`:

- A hero in the air: no ring and no forest, spit worth more.
- Circling it (over 3 m/s round it), far off (16 m), or with an ability just spent: the ring.
- Hugging its legs (under 6.8 m): the slam. Behind cover: vines, which come down over it, and much less spit.
- The forest not in the first 14 s, then before anything else.

Chains: ring into spit or slam; vines into the ring; spit into vines or slam; a swipe into the other swipe or slam;
slam into a swipe (head only). Against Navij and Toll it throws and slams more, against Hex it shuts in more, against
Ruda it spits more.

## The four heroes

- **Navij, Toll** (close): jump the wave, hit it while it is stuck after the slam and all through the forest; a root
  is one blow or two.
- **Hex** (far): shoots the roots as they come; the ring is what stops him standing still, the gap is his way out.
- **Ruda** (flies): ring and forest do not reach her up there; the spit does, and the tree spits more at her.

## Damage a minute

Counted as in [../rebalance/bosses.md](../rebalance/bosses.md): one attack in four hits, used in equal numbers as
cooldowns let them (about 1.9 each a minute), further shots at a half. A round of all seven is 25 + 25 + 32 + 16 + 20 +
35 (ring, and half its coming up) + 55 (root, and three lanes at a half): **about 98 a minute**, without the 30% on
the boss's own blows. It was 106; the guide is 114. It is under it on purpose as the first boss, and because the forest
pins it for 11 s.

## What became of the old phases

It had one already. The head's borrowed roots and boulders are gone: the ring and the forest do their jobs, and are its
own. Vines, slam, swipes and spit are as they were, but that the spit walks.

For mods and tests: three casts it does not choose are `treant_thicket_ring`, `treant_lane`, `treant_root_burst`.
