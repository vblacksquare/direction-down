# Bosses

The part of the [rebalance](README.md) that covers the nine bosses, the Pawnbroker mod's boss and the three
mini-bosses. **Everything here is arithmetic on the code: nothing was run, played or measured, and no test was run.** A
boss can end any planet (ten planets come on stages 1 to 4 at random), so all are equal at the same difficulty.

## 15% less health, 31 December 2026

At Denis's word: the bosses are too thick. Every boss and mini-boss has **0.85 of the health** the rest of this file
and the definitions give, at any minute, on any planet, with any number of heroes and on any difficulty. It is the rule
`boss_health` (0.85, `Dials.RULES`), read in one place (`EnemyWorld._refresh_body`) for whatever has `EnemyDef.boss`,
a mod's boss too, the published Pawnbroker among them. The definitions, their growth and the difficulties are as they
were. What is a share of a boss's health (phases, stakes, stalks, the lamp, falling stones, a forced catch, the health
a cut root takes) stays that share. A boss that would take 100 s now takes 85 s. Arithmetic only.

One hero, planets of 8 minutes, `calm`, health before → after:

| Base | Bosses | Early | Planet 1 / 2 / 3 / 4 / 5 |
|---|---|---|---|
| 3700 | Guardian | 5.4k → 4.6k | 14k → 12k / 38k → 33k / 75k → 64k / 128k → 109k / 196k → 167k |
| 3850 | Rotten Tree, Rime Knight, Windborne, Pawnbroker | 5.6k → 4.7k | 14k → 12k / 40k → 34k / 78k → 66k / 133k → 113k / 204k → 174k |
| 4000 | Keeper, Sower, Pillar, Hermit, Salt Colossus | 5.8k → 4.9k | 15k → 13k / 41k → 35k / 81k → 69k / 139k → 118k / 212k → 180k |
| 5200 | The Holder (stage 5 only) | | planet 5: 276k → 234k |

Fight length now, seconds:

| Bosses | | Planet 1 / 2 / 3 / 4 / 5 |
|---|---|---|
| Guardian | calm | 100 / 103 / 102 / 91 / 80 |
| | normal | 142 / 152 / 152 / 136 / 121 |
| | hard | 172 / 187 / 189 / 169 / 150 |
| | merciless | 430 / 488 / 499 / 452 / 404 |
| Base 3850 | calm | 104 / 107 / 106 / 94 / 83 |
| | normal | 148 / 158 / 158 / 142 / 126 |
| | hard | 179 / 195 / 196 / 176 / 156 |
| | merciless | 447 / 507 / 519 / 470 / 420 |
| Base 4000 | calm | 108 / 111 / 110 / 98 / 87 |
| | normal | 154 / 164 / 164 / 147 / 131 |
| | hard | 186 / 202 / 204 / 183 / 162 |
| | merciless | 465 / 527 / 540 / 488 / 436 |
| The Holder | calm / normal / hard / merciless | planet 5: 113 / 170 / 211 / 567 |

The mini-bosses take 0.85 of the seconds of [their table](#mini-bosses); their health at difficulty 1: salt warden
900 → 765, salt lantern 520 → 442, Storm Mother 1300 → 1105.

## Harder by 30%, and grown like the enemies

At Denis's word on 29 December 2026: every boss 30% harder on every difficulty, and growing about as the enemies do, a
little faster. **What follows in this file is of the numbers before it.**

- Health: `base × (1 + 2.15 (d − 1)^1.3) × (1 + 0.8 × further players)`, base 3700 / 3850 / 4000 (1400 / 1450 / 1500
  before, with 4.4 for 2.15). An enemy's is `1 + 1.8 (d − 1)^1.15`.
- Blows: `damage_pct` 30 on the boss itself. **The `damage` of its attacks is written without it**: at most 32, or 25 with
  a windup of 1.1 s or less, lands as 42 and 32. A cast in nobody's name (slot −1) does not get it.

One hero, planets of 8 minutes, `hard`:

| Planet | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|
| Difficulty at the boss | 2.2 | 4.1 | 6.4 | 9.3 | 12.6 |
| Health of 3850, against before | 14k, × 1.50 | 40k, × 1.37 | 79k, × 1.33 | 133k, × 1.32 | 204k, × 1.31 |
| Growth of a boss / of an enemy | 3.7 / 3.2 | 10.3 / 7.6 | 20 / 14 | 35 / 22 | 53 / 31 |
| Fight, seconds: calm | 67 | 60 | 57 | 50 | 44 |
| normal | 85 | 81 | 79 | 70 | 61 |
| hard | 122 | 126 | 125 | 111 | 98 |
| merciless | 174 | 189 | 191 | 170 | 151 |
| suffering | 427 | 508 | 522 | 471 | 419 |

Called early it is no longer soft: in the first minute 4.6k on hard (2.0k before) and 7.9k on suffering.
Counted only; the bosses are being remade one by one ([../bosses/README.md](../bosses/README.md)).

## What changed

| What | Before | After |
|---|---|---|
| Base health of a boss | 4500–6500 | 1400–1500 |
| `health_per_difficulty`, `health_difficulty_power` | 1.5, 1.3 | 4.4, 1.3 |
| `health_per_player` | 0.8 | 0.8 (unchanged) |
| Hardest single blow at difficulty 1 | up to 46 | at most 32 |
| A blow with a windup of 1.1 s or less | up to 34 | at most 25 |
| The most one volley, throw or sweep can land on a hero | up to 135 | at most 32 |
| `director_rate`: Rotten Tree, Guardian | 0.25, 0.2 | 0.15, 0.2 |
| Spiders the Tree's vines pull out of the ground | 3 | 2 |
| Guardian's bells | 3 spiders, 2 wisps | 4 spiders |
| Guardian's gold (and experience) | 320 | 240 |
| Pawnbroker (this repository's copy): base health, growth | 4500; 1.5, 1.3 | 1450; 4.4, 1.3 |
| Salt pair: health with the difficulty | does not grow | 1 + (d − 1)^1.5, its own |
| Storm Mother: health with the difficulty | 1 + 0.5 (d − 1) | as any enemy |
| Price of the salt warden, the lantern, the mother | 90, 80, 60 | 140, 140, 230 |

Health of a boss: `base × (1 + 4.4 (d − 1)^1.3) × (1 + 0.8 × further players)`.

## The count

- A lone hero deals 35 damage a second (14 units) times the model's damage at the end of the planet; 60% of it lands on
  the boss.
- The hero is that of [pace.md](pace.md): 70% by value of what a planet offers, plus the levels. At the bosses of planets
  1 to 5 that is 47, 84, 120, 155 and 190 units on planets of 6 minutes (damage × 5.2, 13, 27, 49, 84) and 50, 89, 126,
  164 and 201 on planets of 8 (× 5.6, 15, 30, 57, 99).
- A boss is met at the end of a planet. Its difficulty depends on how long planets take, so both are counted: planets of
  6 minutes give 1.9, 3.4, 5.2, 7.4, 9.9; planets of 8 minutes 2.2, 4.1, 6.4, 9.3, 12.6. Called early: 1.3 (the second
  minute), hero damage 1.7.
- Groups: `difficulty_per_player` 0.1 ([pace.md](pace.md)), each hero deals the same.
- "Before" is the old boss health at the same difficulty and the same heroes.

## Health

One hero.

| Base | Bosses | Early | 6 min: planet 1 / 2 / 3 / 4 / 5 | 8 min: planet 1 / 2 / 3 / 4 / 5 |
|---|---|---|---|---|
| 1400 | Guardian (cannot be hurt for 7 s of its two changes of phase) | 2.7k | 6.8k / 20k / 41k / 70k / 107k | 9.2k / 28k / 57k / 98k / 150k |
| 1450 | Rotten Tree, Rime Knight, Windborne (small, or hard to stay on), Pawnbroker | 2.8k | 7.0k / 21k / 42k / 72k / 111k | 9.5k / 29k / 59k / 101k / 156k |
| 1500 | Keeper, Sower, Pillar, Hermit, Salt Colossus | 2.9k | 7.3k / 22k / 44k / 75k / 115k | 9.9k / 30k / 61k / 105k / 161k |

The bases are within 7% of each other (before: the Guardian was a third above the rest). Stones that fall on the Pillar
take 3% of its health each, which makes its fight a little shorter.

## Fight length, seconds

The range over the nine bosses, without the Guardian's 7 s.

| Heroes | | Called early | 6 min: planet 1 / 2 / 3 / 4 / 5 | 8 min: planet 1 / 2 / 3 / 4 / 5 |
|---|---|---|---|---|
| 1 | before | 166–239 | 95–137 / 91–131 / 85–123 / 77–111 / 68–98 | 111–160 / 109–158 / 103–149 / 92–133 / 81–117 |
| 1 | after | 75–81 | 62–66 / 73–78 / 73–78 / 67–72 / 61–65 | 78–84 / 91–97 / 90–96 / 82–88 / 72–78 |
| 2 | before | 154–222 | 92–133 / 90–130 / 85–123 / 77–111 / 68–99 | 108–157 / 109–157 / 103–149 / 93–134 / 81–118 |
| 2 | after | 72–77 | 62–66 / 73–79 / 73–78 / 68–73 / 61–65 | 78–84 / 91–98 / 90–97 / 82–88 / 73–78 |
| 4 | before | 154–223 | 99–144 / 101–146 / 96–139 / 88–127 / 78–113 | 119–172 / 123–178 / 118–171 / 106–154 / 94–136 |
| 4 | after | 76–82 | 70–75 / 84–90 / 84–90 / 78–83 / 70–75 | 89–96 / 105–113 / 104–112 / 95–102 / 85–91 |

One hero's fight is 61 to 97 s on every planet of either length. Two heroes take as long as one, four 1.15 times.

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

(The names below are those of 29 December, see [the five difficulties](pace.md#five-difficulties): calm is `normal` now,
normal is `hard`, hard is `merciless`. On `suffering` a fight takes about 4 times as long as on `hard`.)

**The difficulties.** A boss's health follows the difficulty and the `enemy_health` dial, so against normal a fight
takes about 0.65 as long on calm, 1.5 times on hard and 1.85 times on merciless (planets of 8 minutes, one hero: 46–63 s,
109–146 s and 136–181 s over the five planets; of 6 minutes 39–52, 90–116 and 111–144), as far apart as the targets of
the threat.

**January 1, 2027:** the Rotten Tree was remade with two heavier attacks, about 116 a minute and 46 at most, and without spiders
([../bosses/rotten_treant.md](../bosses/rotten_treant.md)). Its rows here are of the one before.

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

| | 6 min: planet 1 / 2 / 3 / 4 / 5 | 8 min: planet 1 / 2 / 3 / 4 / 5 |
|---|---|---|
| Salt pair before | 13 / 5 / 3 / 1 / 1 | 12 / 5 / 2 / 1 / 1 |
| Salt pair after | 24 / 24 / 24 / 23 / 22 | 28 / 30 / 31 / 30 / 28 |
| Storm Mother before | 17 / 10 / 7 / 5 / 4 | 18 / 11 / 8 / 6 / 4 |
| Storm Mother after | 31 / 27 / 24 / 20 / 17 | 36 / 32 / 28 / 23 / 19 |

Their blows (11 to 24) were within the limits and did not change.

## Assumptions

- A hero who takes every source a planet has (64, 115, 163, 211 and 259 units on planets of 6 minutes) fights 1.5
  (planet 1) to 2.5 times (planet 5) as quickly: 24–42 s. One who only opens chests (35 to 132 units) takes 88 to 166 s.
- A boss has no armor, and a hero is on it 60% of the time, adds included.
- Damage a minute leaves out arrivals and the blows of a change of phase, which come once.
- A volley is counted at the nearest distance it is used from. A hero who walks closer during the windup, or two heroes
  side by side, can catch more of a fan.

## For the author

1. **Fight length hangs on how strong heroes really are.** With the hero of [pace.md](pace.md) one hero's fights take
   61–97 s, with every source taken 24–53 s. The bot journeys of 0.6.0 also killed late bosses several times faster
   than this model, with many more chests than now. Measure first.
2. **Groups and harder difficulties hit hard late**: with planets of 8 minutes the hardest blow at the end of planet 3
   is 65 for two heroes and 70 for four, 83 and 90 on hard; of planet 4, 79 and 85, on hard 102 and 111, on merciless
   124 and 135.
3. At difficulty 1 a boss does about 115 damage a minute to a hero who avoids three attacks in four: armor and health
   have to carry a fight of 60–100 s.
4. Five bosses leave a yellow item of their own and five leave none (Tree, Sower, Knight, Windborne, Pawnbroker). An
   item of theirs would need an effect, a name and an icon, so none was added.
5. The Rotten Tree has one phase where the others have three.
6. The Tree and the Guardian still bring more enemies than the others on planet 1 (at most 1.3 and 1.25 times).
7. **The published Pawnbroker mod still has the old numbers** (4500 health, 1.5 and 1.3, blows of 36). Only the copy in
   this repository is changed; its version and manifest are as they were.
