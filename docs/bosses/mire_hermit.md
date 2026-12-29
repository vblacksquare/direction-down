# The Hermit of the Mire

A great stooped fish of the bog with its house on its back and a warm light in the window. The light is how it hunts:
everything it does either keeps you looking at it or keeps you standing still near it. Code: `mods/core/mire_hermit.gd`.

One phase. It walks by its own behaviour and turns slowly (1.7 rad/s), so its back can be reached, and has a tail for that.

## Abilities

Damage as written in the attack; the boss adds its 30%. Times in seconds.

| Ability | Job | Cooldown | Windup / open after | Damage | What answers it |
|---|---|---|---|---|---|
| Jaws (lunge down a lane, 3-12 m) | pressure | 5 | 1.0 / 0.9 | 25 | a step to the side |
| Tail (only at one behind it) | keeps its back honest | 5 | 0.85 / 0.8 | 24 | a jump, or step out of reach |
| Logs (4 from its own walls, 9-70 m), walks | air, distance | 7 | 1.2 / 0.7 | 9 each | keep moving |
| Mud (bursts under everybody, leaves pools) | ground | 10 | 1.4 / 0.8 | 30 | step off; jump the pools |
| The window (blazes, drags who looks), walks | pulls the far in, reaches 12 m up | 12 | 1.6 / 0.6 | 20 | look away, or get behind something |
| The dive (goes under, its light comes for you) | signature | 32 | 1.8 | - | shoot the light down |
| ...the light arrives: jaws from below, 6 m | | | 1.3 / 1.8 | 32 | leave the circle |
| ...the light is shot: it comes up choking | | | 0.6 / 2.8 | none | hit it: +30% damage for 3 s |

**Pools** (radius 2.8, 7 s, at most 12): 5.2 about once a second however many overlap, and legs stick (-40% speed). Only
for feet lower than 0.8 m. They go when it dies.

**The window** hits whoever has it within 60 degrees of their view, 45 m or nearer, with nothing of the level between.
A thread of light runs to you while you would be hit. It drags at 17 m/s, towards the body.

**The dive** is not used in the first 14 s. While under, the body cannot be hit. The light has 2.5% of the boss's health,
drifts at 5.5 m/s at the nearest hero's height and climbs to a flying one; it arrives within 2.2 m or gives up after 5 s,
and the jaws come up under it either way.

## How it thinks

- The jaws and the mud go where a running hero will be: turn or stop, do not just run on.
- Chains: window → jaws or mud (dragged in, then what is near); mud → logs or jaws; logs → window or mud.
- At one it cannot see: never the window, the dive oftener (the light goes round the cover).
- At one hugging its legs (under 9-10 m): no window, more mud. Circling it: more mud. Far off: more window and logs.
- One who has just used an ability that is away for a while gets the jaws oftener.
- Against the heroes: Navij and Toll get more mud, less window; Hex more window and dive; Ruda more logs and window.

## How each hero beats it

- **Navij** (spear): stay at its flank; side-step the jaws, jump the tail, spear the light as it comes.
- **Hex** (guns): strafe the logs; turn away from the window, which means not shooting for that second; shoot the light.
- **Ruda** (beam, flies): over the mud and the tail, but the logs and the window reach her; her beam must be taken off
  the window in time; burning the light down buys the longest free beam of the fight.
- **Toll** (two-handed sword): let the drag bring him in and dodge the jaws that follow; wait at the light and cut it.

## Damage a minute

About 112 at one hero hit by one attack in four (the method of `docs/rebalance/bosses.md`: equal use as cooldowns allow,
0.7 s between, four logs as one in full and three at a half), with one bite of a pool for each burst. The tail, which
only answers a hero behind it, is not counted.

## What became of the phases

- The house still wears down with health (whole, broken open at 66%, gutted at 33%): a look only. Pieces fly off and it
  bellows as each look begins; no attack is broken off and nothing changes in the fight.
- The mud, which came with the second phase, is its from the start.
- The wandering bursting lights of the third phase are gone; their light is now the one that leaves in the dive.
- The third phase's faster attacks and steps are gone.
