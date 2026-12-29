# The Windborne

Planet: the Storm Roost. Code: `mods/core/storm_windborne.gd`, `storm_windborne_fx.gd`. Rules: [README.md](README.md).

It never stands still: it glides round its hero, drops on them, and fights with its sword, its ribbons and its wind.
No phases. All six abilities are there from the first second.

## Abilities

Damage as written, without the boss's 30%. Windup, cooldown, recover in seconds.

| Ability | Job | Windup / cd / recover | Damage | What answers it |
|---|---|---|---|---|
| Sweep: the sword drawn round in a wide arc | Pressure | 1.2 / 4 / 0.8, on the move | 30 | Step out, get behind, or jump it |
| Scraps: nine torn ends of ribbon thrown | Air | 1.2 / 7.5 / 0.8, on the move | 10 a scrap | Turn aside in time |
| Stoop: it rises and comes down sword first on a marked spot; the blade sticks | Distance | 1.8 / 10 / 1.8 | 32 | Leave the circle, then punish the stuck sword |
| Lanes: ribbons run out, snap tight and drag; then lie for 6 s and slow | Ground | 1.8 / 10 / 0.8 | 28 | Stand between them; jump the ones left lying |
| Squall: draws the wind in and lets it go, after which it blows one way for 8 s | Space | 1.6 / 18 / 0.6, on the move | 22 | Get out of the circle, then walk against the wind (3.5 m/s, a run is 7.5) |
| The storm: it plants five ribbon stakes and raises the sword; the lightning runs from stake to stake and a ring runs out from the blade | Signature | 4.0 / 30 / 1.8 | blade 32, ribbons 24, ring 24 | Stand between the lightning's paths and jump the ring, or cut three stakes: it earths into the sword and the boss reels for 3.5 s |

A stake has 1% of the boss's health. Cutting one takes away the lightning on both sides of it.

## How it moves

Its own walk: beyond 12 m it takes the way to its hero; closer, it circles at about 8 m and changes side now and then.
It checks the ground ahead, so it does not glide off a shelf. During the stoop it travels to the marked spot.

## How it picks

The common boss head (`warband/bosses.gd`) weighs what reaches the hero; on top of that (`boss.choose`):

- hero up in the air: scraps;
- hero out of sight behind cover: stoop;
- hero at its legs: squall, stoop;
- hero running round it: lanes, squall;
- hero who has just spent an ability: stoop, squall.

Chains: lanes then sweep, scraps then stoop, squall then scraps, the storm then scraps.

## How each hero beats it

- **Navij** (spear, close): jumps the sweep, keeps on its back, cuts stakes with a throw on the way past.
- **Hex** (guns, far): shoots stakes down from where they are; moves off the stoop, which is meant for them.
- **Ruda** (flies): over the sweep, the lying ribbons and the ring; the scraps and the lightning still reach her, so the beam goes to the stakes.
- **Toll** (two-handed sword, close): lives on the stuck sword and the reel, the two long openings.

## Damage a minute

Counted as in [../rebalance/bosses.md](../rebalance/bosses.md): hit by one attack in four, equal numbers as far as cooldowns
allow, 0.7 s between. Time an attack takes with that pause: sweep 2.7, scraps 3.9, stoop 4.3, lanes 3.3, squall 2.9, the
storm 8.1 (twice a minute). So each of the other five comes about 2.6 times:
2.6 × (30 + 20 + 32 + 28 + 22) + 2 × (32 + 12) = 431, a quarter of it **108** (before: 108; the mean aimed at: 114).

## What became of the old phases

- The three stages and their names are gone, and so is losing ribbons as a rule of the fight.
- The torn and bare bodies stay as plain wear: below two thirds and one third of its health its attacks are played by them.
- The gust became the squall; the lightning, once the last stage's, is the signature.
