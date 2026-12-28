# Bosses

The part of the [rebalance](README.md) that covers the nine bosses, the Pawnbroker mod's boss and the three
mini-bosses. **Everything here is arithmetic on the code: nothing was run, played or measured, and no test was run.** A
boss can end any planet (ten planets come on stages 1 to 4 at random), so all are equal at the same difficulty.

## What changed

| What | Before | After |
|---|---|---|
| Base health of a boss | 4500–6500 | 1400–1500 |
| `health_per_difficulty`, `health_difficulty_power` | 1.5, 1.3 | 3.5, 1.5 |
| `health_per_player` | 0.8 | 0.8 (unchanged) |
| Hardest single blow at difficulty 1 | up to 46 | at most 32 |
| A blow with a windup of 1.1 s or less | up to 34 | at most 25 |
| The most one volley, throw or sweep can land on a hero | up to 135 | at most 32 |
| `director_rate`: Rotten Tree, Guardian | 0.25, 0.2 | 0.15, 0.2 |
| Spiders the Tree's vines pull out of the ground | 3 | 2 |
| Guardian's bells | 3 spiders, 2 wisps | 4 spiders |
| Guardian's gold (and experience) | 320 | 240 |
| Pawnbroker (this repository's copy): base health, growth | 4500; 1.5, 1.3 | 1450; 3.5, 1.5 |
| Salt pair: health with the difficulty | does not grow | as any enemy ([pace.md](pace.md)) |
| Storm Mother: health with the difficulty | 1 + 0.5 (d − 1) | as any enemy |
| Price of the salt warden, the lantern, the mother | 90, 80, 60 | 140, 140, 230 |

Health of a boss: `base × (1 + 3.5 (d − 1)^1.5) × (1 + 0.8 × further players)`.

## The count

- A lone hero deals 35 damage a second (14 units) times the model's damage at the end of the planet (4.7, 14, 33, 68);
  60% of it lands on the boss.
- A boss is met at the end of a planet. Its difficulty depends on how long planets take, so both are counted: planets of
  6 minutes give 1.9, 3.4, 5.2, 7.4; planets of 8 minutes 2.2, 4.1, 6.4, 9.3. Called early: 1.3, hero damage 1.45.
- Groups: `difficulty_per_player` 0.1 ([pace.md](pace.md)), each hero deals the same.
- "Before" is the old boss health at the same difficulty and the same heroes.

## Health

One hero.

| Base | Bosses | Early | 6 min: planet 1 / 2 / 3 / 4 | 8 min: planet 1 / 2 / 3 / 4 |
|---|---|---|---|---|
| 1400 | Guardian (cannot be hurt for 7 s of its two changes of phase) | 2.2k | 5.6k / 19k / 43k / 80k | 7.8k / 28k / 64k / 118k |
| 1450 | Rotten Tree, Rime Knight, Windborne (small, or hard to stay on), Pawnbroker | 2.3k | 5.8k / 20k / 45k / 83k | 8.1k / 29k / 66k / 122k |
| 1500 | Keeper, Sower, Pillar, Hermit, Salt Colossus | 2.4k | 6.0k / 21k / 46k / 86k | 8.4k / 30k / 68k / 127k |

The bases are within 7% of each other (before: the Guardian was a third above the rest). Stones that fall on the Pillar
take 3% of its health each, which makes its fight a little shorter.

## Fight length, seconds

The range over the nine bosses, without the Guardian's 7 s.

| Heroes | | Called early | 6 min: planet 1 / 2 / 3 / 4 | 8 min: planet 1 / 2 / 3 / 4 |
|---|---|---|---|---|
| 1 | before | 194–280 | 105–152 / 85–122 / 68–99 / 56–81 | 133–191 / 114–164 / 93–135 / 77–112 |
| 1 | after | 72–78 | 57–61 / 65–69 / 62–66 / 56–60 | 80–85 / 94–101 / 91–97 / 83–89 |
| 2 | before | 180–260 | 102–147 / 84–121 / 68–98 / 56–81 | 130–187 / 113–163 / 94–135 / 78–112 |
| 2 | after | 69–74 | 57–61 / 66–71 / 63–67 / 58–62 | 81–86 / 96–103 / 93–100 / 85–91 |
| 4 | before | 181–261 | 110–159 / 94–136 / 77–112 / 64–92 | 143–206 / 128–185 / 107–155 / 89–129 |
| 4 | after | 72–78 | 66–70 / 77–83 / 74–80 / 68–73 | 94–101 / 114–122 / 111–118 / 102–109 |

Two heroes take 1.0 times as long as one, four 1.2 times. With `difficulty_per_player` 0.15 four would take 1.4 times.

The two paces are 1.4 times apart in health, and the range of 60–100 s is 1.7 times wide, so one formula fits both with
a few seconds over at the ends.

## What one attack can land

One hero standing still, at the nearest distance the attack is used from. Every shot, throw or sweep of one attack that
reaches them within 1.5 s counts as one blow, and is held to what a blow is: 32, or 25 when the windup is 1.1 s or less.
Blows with a warning circle of their own that come apart (the Sower's stalks after the seed) are a blow of their own.

| Attack | Before | After | What changed |
|---|---|---|---|
| Tree: spit, three clods | 48 | 30 | clod 16 → 10 |
| Tree: vines, three thrown | 75 | 24 | thrown enemy 25 → 8 |
| Keeper: flares, five in 2 s | 48 | 32 | flare 12 → 8 |
| Guardian: coals, nine | 126 | 30 | coal 14 → 10, spread 8° → 11°, so that the side ones pass |
| Guardian: low and high beams, two passes near it | 38, 44 | 32 | beam 19 → 16, 22 → 16 |
| Sower: seed | 39 | 30 | seed 13 → 10 |
| Sower: the stalks that come up of it, nine | 135 | 27 | stalk 15 → 3, windup 1.1 → 1.2 s |
| Rime Knight: thorns | 36 | 30 | thorn 12 → 10 |
| Pillar: thrown rock | 54 | 30 | rock 18 → 10 |
| Hermit: logs | 64 | 32 | log 16 → 8 |
| Salt Colossus: shards | 33 | 30 | shard 11 → 10 |
| Thinking enemies: boulders, brine, fire | 64, 75, 70 | 32, 30, 30 | 16 → 8, 15 → 6, 14 → 6 |
| Pawnbroker: coins | 55 | 25 | coin 11 → 5 |
| Pawnbroker: leap; sine and then cosine | 36; 34 | 32; 24 | leap 36 → 32, graphs 17 → 12 |

The Windborne's scraps (30) and the Guardian's hurled block (32) were within it.

## Damage and blows

Damage a minute to a hero who is hit by one attack in four, at difficulty 1. The attacks of a phase are used in equal
numbers, as far as their cooldowns let them, with 0.7 s between two; the phases count alike; the attacks a boss has
only as thinking enemies (roots, cage, trail) are in; what answers only a flying hero is not. **An attack of several
shots counts the first that reaches the hero in full and every further one at a half.** "Before" is the old code counted
the same way.

| Boss | Damage a minute, before → after | Against the mean | Hardest blow | Adds | Gold | Blows changed |
|---|---|---|---|---|---|---|
| Rotten Tree | 154 → 106 | −7% | 40 → 32 | spiders | 200 | swipe 30 → 25, slam 40 → 32 |
| Keeper | 132 → 114 | 0% | 46 → 32 | none | 220 | claw 34 → 25, surge 34 → 32, maelstrom 46 → 32 |
| Guardian | 117 → 103 | −10% | 38 → 32 | spiders | 320 → 240 | hurl 34 → 32, leap, vault 38 → 32, quake 36 → 32 |
| Sower | 197 → 129 | +13% | 38 → 32 | none | 220 | march 38 → 32 |
| Rime Knight | 159 → 134 | +17% | 34 → 32 | none | 210 | thrust 34 → 25, sweep 30 → 25 |
| Pillar | 119 → 93 | −19% | 46 → 32 | none | 220 | slam 38 → 32, smash 46 → 32, inhale 36 → 32 |
| Hermit | 149 → 117 | +2% | 30 → 28 | none | 220 | lunge 30 → 25 |
| Salt Colossus | 135 → 122 | +7% | 36 → 32 | none | 220 | stab 30 → 25, swing 36 → 32 |
| Windborne | 111 → 108 | −5% | 36 → 32 | none | 210 | sweep 34 → 32, bolt 36 → 32 |
| Mean of the nine | 141 → 114 | | | | 217 | |
| Pawnbroker | 164 → 113 | −1% | 36 → 32 | none | 200 | see above |

Blows as the difficulty grows them ([pace.md](pace.md)), against 100 health and no armor, at the boss of each planet:

| | Start | 6 min: 1 / 2 / 3 / 4 | 8 min: 1 / 2 / 3 / 4 |
|---|---|---|---|
| Hardest (32) | 32 | 39 / 48 / 57 / 67 | 41 / 52 / 63 / 75 |
| Quick (25) | 25 | 31 / 38 / 45 / 53 | 32 / 40 / 49 / 59 |

On normal one hero with no defence lives through any one blow up to the end of planet 5, on planets of 8 minutes too.

**The difficulties.** A boss's health follows the difficulty and the `enemy_health` dial, so against normal a fight
takes about 0.62 as long on calm, 1.55 to 1.6 times on hard and 2 times on merciless (planets of 8 minutes, one hero:
39–60 s, 94–157 s and 118–201 s over planets 1 to 4), as far apart as the targets of the threat.

## Summoned enemies

Credits of the director a minute of the fight, on normal: what it earns itself, and the adds at their price.

| | 6 min: planet 1 / 2 / 3 / 4 | 8 min: planet 1 / 2 / 3 / 4 |
|---|---|---|
| The seven without adds (0.25) | 55 / 65 / 73 / 81 | 58 / 69 / 78 / 86 |
| Rotten Tree before (0.25), at most | 110 / 138 / 172 / 213 | 116 / 151 / 196 / 249 |
| Rotten Tree after (0.15), at most | 71 / 76 / 81 / 85 | 72 / 78 / 84 / 89 |
| Guardian before (0.2) | 140 / 162 / 190 / 222 | 145 / 173 / 209 / 251 |
| Guardian after (0.2) | 68 / 74 / 82 / 87 | 69 / 77 / 86 / 91 |

The "before" rows are of the director's straight line of income; the others of the one that bends
([pace.md](pace.md)).

On planet 1 the Tree is at most 1.3 times the others (about equal with half its spiders new: its vines take enemies that
are near before they pull any out of the ground, and what they throw stays alive) and the Guardian 1.25 times; later
both are at or under the others. The Guardian calls only in its second phase; its rows are the average over the fight.

## Mini-bosses

Price is what the threat formula of [enemies.md](enemies.md) asks of a ranged one (three times the threat). The director
never buys them (weight 0), so the price changes nothing in play. Gold stays: the salt pair's is 0.29 of the new price,
about the quarter of the ranged, and the mother's 0.39, the reward for five clutches.

| Mini-boss | Health | Damage a minute | Factor | Threat | Price | Gold |
|---|---|---|---|---|---|---|
| Salt warden | 900 | 440 | 1.6 | 48 | 90 → 140 | 40 |
| Salt lantern | 520 | 680 | 1.7 | 48 | 80 → 140 | 40 |
| Storm Mother | 1300 | 700 | 1.7 | 77 | 60 → 230 | 90 |

The Storm Mother's embers went from 11 to 8 each: three of a salvo land together, 24 and not 33. Her 700 a minute above
was counted before that; the threat falls by a few per cent, the price stays.

Seconds to kill, one hero, at the difficulties of the bosses above (the salt pair counted together):

| | 6 min: planet 1 / 2 / 3 / 4 | 8 min: planet 1 / 2 / 3 / 4 |
|---|---|---|
| Salt pair before | 14 / 5 / 2 / 1 | 14 / 5 / 2 / 1 |
| Salt pair after | 38 / 30 / 23 / 19 | 46 / 40 / 33 / 26 |
| Storm Mother before | 19 / 10 / 6 / 4 | 21 / 11 / 7 / 5 |
| Storm Mother after | 33 / 27 / 22 / 18 | 44 / 36 / 29 / 24 |

Their blows (11 to 24) were within the limits and did not change.

## Assumptions

- The tables of "Fight length" take 40 units a planet. **With the prices of 28 December** a middling hero has about
  48, 83, 116 and 149 units by the end of planets 1 to 4 (planets of 6 minutes; 50, 87, 120 and 155 of 8), which makes
  the fights of one hero, with the levels of 28 December (7 to 34 at a boss):

  | | 6 min: planet 1 / 2 / 3 / 4 | 8 min: planet 1 / 2 / 3 / 4 |
  |---|---|---|
  | Seconds, one hero | 48–51 / 65–69 / 73–78 / 74–80 | 61–65 / 83–89 / 92–98 / 92–99 |

  All are under 110 s, so no health changed. A hero who takes none of the other sources has 38 to 86 units (6
  minutes) and fights up to twice as long on planet 4; one who takes all of them is about a third quicker than the
  first table.
- A boss has no armor, and a hero is on it 60% of the time, adds included.
- Damage a minute leaves out arrivals and the blows of a change of phase, which come once.
- A volley is counted at the nearest distance it is used from. A hero who walks closer during the windup, or two heroes
  side by side, can catch more of a fan.

## For the author

1. **Fight length hangs on how strong heroes really are.** With the heroes of [pace.md](pace.md) (the table under
   "Assumptions") one hero's fights take 48–99 s; only planet 1 of 6 minutes falls under the 60 asked for, 48–51 s.
   `health_per_difficulty` 5 instead of 3.5 would give 63–67 s there, but 117–141 s on planets 2 to 4 of 8 minutes. A
   hero who takes every other source fights about a third quicker. The bot journeys of 0.6.0 also killed late bosses
   several times faster than this model, with many more chests than now. Measure first.
2. **Groups and harder difficulties hit hard late**: with planets of 8 minutes the hardest blow at the end of planet 3
   is 65 for two heroes and 70 for four, 83 and 90 on hard; of planet 4, 79 and 85, on hard 102 and 111, on merciless
   119 and 130.
3. At difficulty 1 a boss does about 115 damage a minute to a hero who avoids three attacks in four: armor and health
   have to carry a fight of 60–100 s.
4. Five bosses leave a yellow item of their own and five leave none (Tree, Sower, Knight, Windborne, Pawnbroker). An
   item of theirs would need an effect, a name and an icon, so none was added.
5. The Rotten Tree has one phase where the others have three.
6. The Tree and the Guardian still bring more enemies than the others on planet 1 (at most 1.3 and 1.25 times).
7. **The published Pawnbroker mod still has the old numbers** (4500 health, 1.5 and 1.3, blows of 36). Only the copy in
   this repository is changed; its version and manifest are as they were.
