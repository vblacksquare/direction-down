# Bosses

The part of the [rebalance](README.md) that covers the nine bosses and the three mini-bosses. **Everything here is
arithmetic on the code: nothing was run, played or measured, and no test was run.** A boss can end any planet (ten
planets come on stages 1 to 4 at random), so all nine are equal at the same difficulty.

## What changed

| What | Before | After |
|---|---|---|
| Base health of a boss | 4500–6500 | 1400–1500 |
| `health_per_difficulty`, `health_difficulty_power` | 1.5, 1.3 | 3.5, 1.5 |
| `health_per_player` | 0.8 | 0.8 (unchanged) |
| Hardest single blow at difficulty 1 | up to 46 | at most 32 |
| A blow with a windup of 1.1 s or less | up to 34 | at most 25 |
| `director_rate`: Rotten Tree, Guardian | 0.25, 0.2 | 0.2, 0.15 |
| Guardian's bells | 3 spiders, 2 wisps | 3 spiders, 1 wisp |
| Guardian's gold (and experience) | 320 | 260 |
| Salt pair: health with the difficulty | does not grow | 1 + (d − 1)^1.5, as any enemy |
| Storm Mother: health with the difficulty | 1 + 0.5 (d − 1) | 1 + (d − 1)^1.5, as any enemy |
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
| 1450 | Rotten Tree, Rime Knight, Windborne (small, or hard to stay on) | 2.3k | 5.8k / 20k / 45k / 83k | 8.1k / 29k / 66k / 122k |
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

## Damage and blows

Damage a minute to a hero who is hit by one blow in four, at difficulty 1. The attacks of a phase are used in equal
numbers, as far as their cooldowns let them, with 0.7 s between two; the phases count alike; the attacks a boss has
only as thinking enemies (roots, cage, trail) are in; what answers only a flying hero is not.

| Boss | Damage a minute, before → after | Against the mean | Hardest blow | Adds | Gold | Changed |
|---|---|---|---|---|---|---|
| Rotten Tree | 162 → 149 | +8% | 40 → 32 | spiders | 200 | swipe 30 → 25, slam 40 → 32, thrown enemy 26 → 25 |
| Keeper | 150 → 140 | +2% | 46 → 32 | none | 220 | claw 34 → 25, surge 34 → 32, maelstrom 46 → 32 |
| Guardian | 112 → 107 | −22% | 38 → 32 | spiders, wisps | 320 → 260 | hurl 34 → 32, leap, vault 38 → 32, quake 36 → 32 |
| Sower | 153 → 152 | +11% | 38 → 32 | none | 220 | march 38 → 32 |
| Rime Knight | 175 → 156 | +14% | 34 → 32 | none | 210 | thrust 34 → 25, sweep 30 → 25 |
| Pillar | 140 → 133 | −3% | 46 → 32 | none | 220 | slam 38 → 32, smash 46 → 32, inhale 36 → 32 |
| Hermit | 159 → 152 | +11% | 30 → 28 | none | 220 | lunge 30 → 25 |
| Salt Colossus | 135 → 125 | −9% | 36 → 32 | none | 220 | stab 30 → 25, swing 36 → 32 |
| Windborne | 122 → 119 | −13% | 36 → 32 | none | 210 | sweep 34 → 32, bolt 36 → 32 |
| Mean | 145 → 137 | | | | 220 | |

Blows as the difficulty grows them ([pace.md](pace.md)), against 100 health and no armor, at the boss of each planet:

| | Start | 6 min: 1 / 2 / 3 / 4 | 8 min: 1 / 2 / 3 / 4 |
|---|---|---|---|
| Hardest (32) | 32 | 34 / 44 / 71 / 123 | 35 / 53 / 98 / 186 |
| Quick (25) | 25 | 26 / 35 / 56 / 96 | 28 / 42 / 77 / 145 |

One hero with no defence lives through any one blow up to the end of planet 3.

## Summoned enemies

Credits of the director a minute of the fight, on normal: what it earns itself, and the adds at their price.

| | 6 min: planet 1 / 2 / 3 / 4 | 8 min: planet 1 / 2 / 3 / 4 |
|---|---|---|
| The seven without adds (0.25) | 54 / 82 / 116 / 157 | 60 / 95 / 140 / 193 |
| Rotten Tree before (0.25), at most | 110 / 138 / 172 / 213 | 116 / 151 / 196 / 249 |
| Rotten Tree after (0.2), at most | 100 / 121 / 149 / 181 | 104 / 132 / 168 / 210 |
| Guardian before (0.2) | 140 / 162 / 190 / 222 | 145 / 173 / 209 / 251 |
| Guardian after (0.15) | 90 / 106 / 127 / 151 | 93 / 114 / 141 / 173 |

The Tree's vines take enemies that are near before they pull spiders out of the ground, and what they throw stays
alive, so its rows are the most it can be; with half of the spiders new it is about a third above the others on planet 1
and within 15% from planet 2. The Guardian calls only in its second phase; its rows are the average over the fight. It is
55–65% above the others on planet 1 and within 30% from planet 2.

## Mini-bosses

Price is what the threat formula of [enemies.md](enemies.md) asks of a ranged one (three times the threat). The director
never buys them (weight 0), so the price changes nothing in play. Gold stays: the salt pair's is 0.29 of the new price,
about the quarter of the ranged, and the mother's 0.39, the reward for five clutches.

| Mini-boss | Health | Damage a minute | Factor | Threat | Price | Gold |
|---|---|---|---|---|---|---|
| Salt warden | 900 | 440 | 1.6 | 48 | 90 → 140 | 40 |
| Salt lantern | 520 | 680 | 1.7 | 48 | 80 → 140 | 40 |
| Storm Mother | 1300 | 700 | 1.7 | 77 | 60 → 230 | 90 |

Seconds to kill, one hero, at the difficulties of the bosses above (the salt pair counted together):

| | 6 min: planet 1 / 2 / 3 / 4 | 8 min: planet 1 / 2 / 3 / 4 |
|---|---|---|
| Salt pair before | 14 / 5 / 2 / 1 | 14 / 5 / 2 / 1 |
| Salt pair after | 27 / 22 / 19 / 17 | 33 / 31 / 28 / 25 |
| Storm Mother before | 19 / 10 / 6 / 4 | 21 / 11 / 7 / 5 |
| Storm Mother after | 24 / 20 / 18 / 16 | 31 / 28 / 25 / 23 |

Their blows (11 to 24) were within the limits and did not change.

## Assumptions

- Heroes grow as the [README](README.md) says: 40 units a planet, whatever the planet takes. The other parts of the
  rebalance bring them there.
- A boss has no armor, and a hero is on it 60% of the time, adds included.
- Damage a minute leaves out arrivals and the blows of a change of phase, which come once.

## For the author

1. **Fight length hangs on how strong heroes really are.** [pace.md](pace.md) finds about 15 units a planet beyond the
   model's 40; with 55 a planet the fights take about 40–60 s on planet 1 and 30–45 s on planet 4. The bot journeys of
   0.6.0 also killed late bosses several times faster than this model, with many more chests than now. Measure first.
2. **Groups and harder difficulties can lose a hero to one blow on planet 3**: with planets of 8 minutes the hardest
   blow there is 111 for two heroes, 140 for four, and hard adds a quarter.
3. At difficulty 1 a boss does about 140 damage a minute to a hero who avoids three blows in four: armor and health
   have to carry a fight of 60–100 s.
4. Five bosses leave a yellow item of their own and four leave none (Tree, Sower, Knight, Windborne).
5. The Rotten Tree has one phase where the others have three.
