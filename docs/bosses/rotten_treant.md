# The Rotten Tree

The first planet's boss: a tree nobody managed to fell, which cannot stop growing. Two attacks that make one sentence, and a
way of its own to get about. One phase. Remade on January 1, 2027 (before that it walked and had seven attacks).
Code: `mods/core/boss.gd`, looks in `treant_fx.gd` and `treant_roots_fx.gd`, model `tools/blender/treant.py`, clips
`tools/blender/treant_anim.py`, test `tools/tests/treant.gd`, film `tools/showcase/boss_film.sh`.

## The body

It does not walk. It stands grown into the ground, turns to its target, and **grows all through the fight**: 24 m to the
claws it holds up as it arrives, 40 m two minutes later (`GROWS_TO`, `GROWS_OVER`). The longer the fight, the farther it
reaches. The server grows it by steps of 2%, never in the middle of a fall; the clients ease them.

It arrives 17 m beside the beam of its point (`"beside"` in `boss`), since it could not step out of it.

## What it does

Damage is as written in the attack; the boss's 30% comes on top. A root is cast in nobody's name, its 30% is written in, marked \*.

| Attack | Cooldown | Windup / then | Damage | Answer |
|---|---|---|---|---|
| The fall | 4 | 2.4 / lies 2, rises 1.7 | 46 (60 with its 30%) | turn as it leans: it is aimed where you are going |
| The roots | 10 | 1.4 / 2.1, 0.9 | 20\* each, six to a hero | change your way, and mind where to |
| Under the ground | 13, only out of reach | 1.5 / up to 4.1, then the burst 1.6 | burst 31 (40) | off the red circle |

- **The fall.** It creaks and leans back, its shadow lies on the ground it will fall on with a thin red rim, and 1.75 s in it
  tips: 21.7 m long as it arrives, 36 m full-grown. It is aimed at where one on foot will be when it lands, the whole windup ahead of them, round it or straight: running on as before, away too, is not enough. Who flies is hit as the trunk
  passes them, so Ruda has to be to the side of it or over its crown. Lying, it is a body at full length (`EnemyWorld.lay`):
  shots, rays and blows meet it where it is drawn.
- **The roots.** Both arms go into the ground, and a hill runs under it after every hero. Every 0.7 s a root as thick as a tree
  comes up ahead of them, by 0.8 s of their way, and every third right where they are (under one who flies it is the other way round); each is shown 0.75 s. Under a hero who flies over the 8 m they reach, they come up 17 m tall
  (`treant_root_high`). They stay for 20 s as solid bodies, 26 at most, and take room away. The hunt is nobody's: the tree is free before it is over.
- **The link.** A fall onto three standing roots or more runs it through: it loses 5% of its health and lies 6 s instead of 2. The
  hero lays that trap by the way they run. On fewer it breaks them.
- **Under the ground.** Whoever keeps out of its reach is come for: it goes under, a hill with its claws runs at them (24 m/s), and
  it grows up right there. Under the ground nothing hurts it.

## How it picks

The common mind (`BossMind`, the warband's head) with a little of its own in `boss.choose`: after the roots the fall, after a
fall the roots, out of reach under the ground. Roots are worth half while more than 13 stand.

## The four heroes

- **Navij, Toll** (close): stand at its side, step round it as it leans, and hit it while it lies.
- **Hex** (far): inside its reach it shoots and steps aside; outside it, the hill comes.
- **Ruda** (flies): no safer than on foot up to 16 m, where the tall roots end, nor from a fall anywhere under its length. Over its
  crown she is safe, until it has grown.

## Damage a minute

Counted as in [../rebalance/bosses.md](../rebalance/bosses.md): one attack in four hits, further shots at a half, without the 30%.
A round is a fall and the roots, 11.9 s with the pauses: 46 + 15.4 + 5 x 7.7 = 100. At 5 rounds a minute that is
**about 126 a minute**; the guide is 114, the old tree had 98. Only counted, not played.

Two minutes of it by its own choice against a hero moved by a script that dodges nothing (one life after another, no spear
thrown), and the old walking tree against the same, damage a minute:

| The hero | Old | Now |
|---|---|---|
| stands | 990 | 820 |
| circles it at a run, 13 m out | 350 | 200 |
| the same, 19 m out | 340 | 400 |
| runs to and fro | 420 | 370 |
| flies at 12 m | 120 | 105 |
| runs off | 750 | 690 |

## For mods and tests

`treant_hunt`, `treant_root`, `treant_root_high` and `treant_burst` are cast by the tree's own code, not chosen. The attacks it had before (`treant_slam`,
`treant_swipe_*`, `treant_vines`, `treant_spit`, `treant_thicket`, `treant_grove`) and the item `treant_vines` are gone; the shapes
`wave`, `vines` and `volley` they used are the game's and stay. A boss that walks and has them is in `tools/tests/lib/walking_boss.gd`.
