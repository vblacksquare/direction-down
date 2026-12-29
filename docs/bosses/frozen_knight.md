# Rime Knight (`frozen_knight`, Frozen Reach)

The duellist: few blows, each with a stance of its own. Rules for all bosses: [README.md](README.md).
Code: `mods/core/frozen_knight.gd`, looks in `frozen_knight_fx.gd`, tests in `tools/tests/frozen_knight.gd`.

## Abilities

Damage as written, before the boss's 30% and the run's growth. Distances at the boss's own size (1.5 times the model).

| Ability | Cooldown | Windup | Damage | What it is, and what answers it |
|---|---|---|---|---|
| Lunge | 6 s | 1.1 | 22 | A lane 24 m long, 3.9 wide. Step aside. |
| Combination | 8 s | 1.0 | 18 | A sweep, 12 m, open only behind it. Then what is below. |
| - backhand | - | 0.75 | 18 | In 65% of them. Aimed anew. |
| - held blade | - | 0.4 + 0.45-1.3 | 25 | The blade hangs overhead for an unknown time, then a red lane, 0.75. Do not move early. Open 2 s after. |
| Guard | 14 s | 0.45 | none | 2.2 s: blows from 75 degrees either side of its front lose 85%. It turns 54 degrees a second. |
| - its answer | - | 0.7 | 22, or 10 x3 | Only to a blow after 0.7 s of guard: a lunge, or thorns at one far off or in the air. Wait it out or go round. |
| Step through the ice | 10 s | 1.3 | 22 | Comes up 3.4 m beside where the hero is going, facing them. Leave the circle (4.2 m). |
| Thorn volley | 8 s | 1.2 | 10 x3 x3 | Reaches anyone in the air. It walks meanwhile. Turn aside. |
| Sown thorns | 10 s | 1.2 | 16 | One under each hero and two near the first. It walks meanwhile. They stand 14 s, at most 8: a prick of 10 (30% included) every 0.8 s, jumpable (1.5 m). |
| Crown | 28 s | 2.2 | 28, then 24 | The blade into the ground: a round under its feet (4.5 m) and 8 spokes to 21 m, 14 m high. 1.2 s later the gaps between the spokes. Step into a gap, then to where a spoke was. Open 1.5 s after. |

A thorn standing where any blow of the blade passes bursts with that blow (21, 4 m, 30% included); the crown bursts all of
them. So a hero keeps track of where thorns are against where the blade is going.

## How it moves and picks

- It walks in from beyond 13 m, circles at about 10.5 m, turning about every 3-6.5 s, and backs off from under 7 m unless the
  hero is in the air. Speed 3.2.
- The common head picks. Chains: step, sweep; sown thorns, lunge; lunge, sweep; guard, sweep; volley, step.
- What it reads (hook `boss.choose`): the guard is thought of only after two blows from the front in 3 s; one in the air
  gets the volley; behind cover or over 20 m off, the step; hugging its legs, the sweep or the crown; circling it, sown
  thorns; an ability just spent, the lunge, the sweep or the step.
- The combination is let go if the hero gets 24 m away.

## The four heroes

- **Navij** (spear): stays just past the sweep, strikes into the 2 s after the held blade, goes round the guard. Thorns and
  the step punish keeping off.
- **Hex** (guns): far off means the step and the volley. Stop firing into the guard or walk round it.
- **Ruda** (beam, flies): the volley and the answer of the guard reach any height, the crown 14 m: higher than that it misses.
- **Toll** (sword): lives behind its back during the sweep, waits out the guard, and must watch the thorns underfoot.

## Damage a minute

Counted as in [../rebalance/bosses.md](../rebalance/bosses.md): attacks used in equal numbers as cooldowns allow, one blow
in four hits, further shots of a volley at half. Written damage of one of each: lunge 22, combination 55, guard 11, step 22,
volley 20, thorns 16, each about 2.4 times a minute, is 350; the crown twice a minute with its second wave, 104. A quarter of
454 is **about 113**. Pricks and bursting thorns come on top, for who stands by them.

## The old phases

There is one. The step and the crown (the old burst of thorns) are there from the first second; the items of the two later
phases and the names on the bar are gone. It still stoops and drags its point as it is worn down (`bearings`, `charge`):
looks only. Health, its growth and `stats` are as before.
