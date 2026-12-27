# Rebalance: ordinary enemies and elites

Targets and the author's decisions: [README.md](README.md). All numbers are at difficulty 1 with base values.
**Everything here is arithmetic on the code: nothing was run, played or measured, and no test was run.**

## The threat of an enemy

    threat = 6 * sqrt((health / 40) * (damage a minute / 400)) * factor

400 is the spider's damage a minute (6 every 0.9 s), so a spider is 6. The factor stands for how easily it reaches a
hero and what else it does; a plain walker is 1.

- Price of one on foot: within 30% of the threat. Of a ranged or flying one (*): within 30% of three times the threat.
- Gold keeps to the price: about 0.75 of it on foot and 0.25 ranged, as before. None was off by more than 30%, so it
  moved only where a price did.

## Enemies

`ratio` is price / threat (price / three threats for *), the target is 0.7 to 1.3. An arrow is before and after.

| Enemy | Health | Damage a minute | Factor | Threat | Price | Ratio | Gold |
|---|---|---|---|---|---|---|---|
| Spider | 40 | 400 | 1.0 | 6.0 | 6 | 1.00 | 5 |
| Wisp * | 45 | 633 | 1.7 | 13.6 | 42 | 1.03 | 10 |
| Golem * | 220 | 300 | 1.6 | 19.5 | 72 | 1.23 | 18 |
| Bulwark | 140 | 440 | 1.35 | 15.9 | 18 | 1.13 | 14 |
| Mortar * | 65 | 240 → 293 | 1.6 | 9.5 → 10.5 | 48 → 40 | 1.69 → 1.27 | 12 → 10 |
| Herald | 90 | 323 | 2.2 | 17.8 | 20 | 1.12 | 18 |
| Stinger * | 50 → 55 | 168 → 330 | 1.7 | 7.4 → 10.9 | 39 | 1.76 → 1.20 | 10 |
| Hopper | 30 | 375 | 1.0 | 5.0 | 4 | 0.80 | 3 |
| Grabber | 150 | 748 | 0.9 | 14.3 | 18 | 1.26 | 14 |
| Spitter * | 65 | 343 | 1.7 | 12.0 | 42 | 1.16 | 10 |
| Locust (3.5 of them) | 55 | 278 | 1.2 | 24.6 | 30 | 1.22 | 6 each |
| Cockerel | 160 | 520 | 1.5 | 20.5 | 20 | 0.97 | 15 |
| Icebreaker | 170 | 540 | 1.1 | 15.8 | 20 | 1.27 | 15 |
| Rimeling | 80 | 692 | 1.0 | 11.2 | 16 → 14 | 1.43 → 1.25 | 12 → 11 |
| Hanger | 90 | 462 | 1.15 | 11.1 | 12 | 1.08 | 9 |
| Listener | 260 | 799 | 1.0 | 21.6 | 26 | 1.20 | 18 |
| Turtle | 230 | 531 | 1.05 | 17.4 | 22 | 1.26 | 16 |
| Fisher * | 85 | 244 → 361 | 1.25 | 8.5 → 10.4 | 45 → 40 | 1.76 → 1.28 | 11 → 10 |
| Shaggy thicket | 150 | 333 | 1.32 | 14.0 | 18 | 1.29 | 14 |
| Rootling | 28 | 250 | 1.2 | 4.8 | 6 | 1.26 | 4 |
| Pincertail | 120 | 562 | 0.95 | 11.7 | 17 → 15 | 1.45 → 1.28 | 13 → 11 |
| Gazer | 230 | 672 | 1.0 | 18.6 | 24 | 1.29 | 18 |
| Storm moth * | 80 → 90 | 237 → 285 | 1.4 | 9.1 → 10.6 | 54 → 40 | 1.97 → 1.25 | 13 → 10 |

What changed:

- **Mortar**: shell 18 → 22, price 48 → 40, weight 0.083 → 0.1.
- **Stinger**: dive 14 → 22 every 5 → 4 s, health 50 → 55.
- **Fisher**: spear 18 → 26, claws 10 → 15, price 45 → 40, weight 0.167 → 0.188 (coast guest 0.05 → 0.056).
- **Storm moth**: lightning 22 → 30 every 6.5 → 6 s, health 80 → 90, price 54 → 40, weight 0.2 → 0.27 (guests
  0.03 → 0.04, 0.04 → 0.055).
- **Rimeling**: price 16 → 14, weight 0.35 → 0.4 (guest 0.12 → 0.14).
- **Pincertail**: price 17 → 15, weight 0.24 → 0.27 (guests 0.09 → 0.1, and 0.13 on the coast, see below).

The dearest on foot is still the locust company (30), the cheapest ranged the stinger (39).

One 60 damage spear still kills about as many as before: 49% of the bodies that come to the ten planets once the army
is awake (48% before). No small enemy went over 60 health.

### Where the factors come from

| Enemy | Factor | Why |
|---|---|---|
| Spider | 1.0 | The measure, its wall climbing and pounce included |
| Wisp | 1.7 | Shoots from 24 m and flies; its ball can be dodged |
| Golem | 1.6 | Shoots from 20 m, splash, hard to push; slow and its rock is slow |
| Bulwark | 1.35 | A shield that takes 75% off the front, for those behind too; slow |
| Mortar | 1.6 | Shells from 28 m over walls, an area, behind shields; warned 1.7 s ahead |
| Herald | 2.2 | Heals 8% to twelve and hurries them every 4 s, stays at the back |
| Stinger | 1.7 | Flies out of reach of a blade and drops anywhere; warned, and low after |
| Hopper | 1.0 | Fast and leaps in water, slow on the dry |
| Grabber | 0.9 | Strikes from 9 m under the feet and holds; slow, lies waiting, its ring can be jumped |
| Spitter | 1.7 | Shoots from 23 m, splash, climbs to a perch; a slow lob |
| Locust | 1.2 | Leaps 15 m and backs off; the leap is warned |
| Cockerel | 1.5 | A shield in front and a crow that hurries those around |
| Icebreaker | 1.1 | A crack to 13 m, hard to control; slow |
| Rimeling | 1.0 | Very fast rushes, stands still between them |
| Hanger | 1.15 | An opening blow of 26 from above |
| Listener | 1.0 | Blind (stillness fools it), but its cry hurries everyone near and it is hard to control |
| Turtle | 1.05 | Its shell takes 78% from behind and it is hard to push; slow |
| Fisher | 1.25 | Throws to 14 m and drags; stands still while hauling |
| Shaggy thicket | 1.32 | A shield for those behind, roots that hold; slow |
| Rootling | 1.2 | Fast, swerves, leaps |
| Pincertail | 0.95 | Strikes to 6 m; a step aside beats it |
| Gazer | 1.0 | Its look slows and it comes fast after; slow otherwise |
| Storm moth | 1.4 | Calls lightning from 21 m; warned, flies low, one call at a time for all of them |

## Elites

The multiplier of the threat is `sqrt(health_mult * damage) * 1.1 * power`: 1.1 for the bigger body and the control
resistance every elite has, `damage` for what its power adds to the damage a minute, `power` for the rest. `cost_mult`
is kept within 30% of it, `gold_mult` pays the same.

| Elite | Health | Counted as | Threat × | `cost_mult` | Ratio | `gold_mult` |
|---|---|---|---|---|---|---|
| Fiery | 3.5 | damage 2.5 (burning stacks) | 3.25 | 4 | 1.23 | 4 |
| Shielded | 3.5 | health 1.3 more (a barrier) | 2.35 | 4.5 → 3 | 1.92 → 1.28 | 4.5 → 3 |
| Fast | 2.5 | damage 1.35, power 1.25 (speed) | 2.53 | 3 | 1.19 | 3 |
| Splitting | 2.5 | three bodies of 35% health after it | 3.51 | 5 → 4 | 1.42 → 1.14 | 2 → 1 |
| Mending | 3.0 | power 1.7 (heals eight by 12% every 4 s) | 3.24 | 4 | 1.23 | 4 |
| Grasping | 3.5 | damage 1.1, power 1.35 (drags in) | 2.91 | 4 → 3.5 | 1.37 → 1.20 | 4 → 3.5 |
| Frosty | 3.0 | damage 1.3, power 1.3 (slow) | 2.82 | 3.5 | 1.24 | 3.5 |
| Blinking | 2.5 | damage 1.25, power 1.3 (beside you) | 2.53 | 3.5 → 3 | 1.38 → 1.19 | 3.5 → 3 |
| Mirrored | 3.0 | health 1.4, damage 1.5 (returned shots) | 2.76 | 4 → 3.5 | 1.45 → 1.27 | 4 → 3.5 |
| Bloated | 3.0 | damage 1.5 (the burst) | 2.33 | 3.5 → 3 | 1.50 → 1.29 | 3.5 → 3 |
| Leeching | 3.0 | health 1.3 (drinks), power 1.25 (mana) | 2.71 | 4 → 3.5 | 1.47 → 1.29 | 4 → 3.5 |

A splitting elite pays 1 for its own body and 1 for each of the three, 4 in all, as much as it costs. Health and
powers of the elites did not change.

## Planets

The director draws by weight and saves up for the one drawn, so a planet's mean price is `Σ weight * price / Σ
weight` and the threat a credit buys is `Σ weight * threat / Σ weight * price`. Elites are left out: they are the same
everywhere. Three cases:

- **late**: every `min_difficulty` passed and the natives' alarm up (fauna × 0.7, the army at its own weights). This is
  the game from difficulty 2.2 on, and the last city from the start.
- **no army**: every `min_difficulty` passed, the creatures alone.
- **difficulty 1**: only what may be bought then (a first planet).

| Planet | Price, late | Threat a credit, late | Price, no army | Threat a credit, no army | Price, diff. 1 | Threat a credit, diff. 1 |
|---|---|---|---|---|---|---|
| first | 19.0 → 18.8 | 0.55 → 0.57 | 15.6 | 0.56 | 6.0 | 0.95 |
| ashen_coast | 17.4 → 17.5 | 0.61 → 0.62 | 13.3 → 14.0 | 0.68 → 0.66 | 5.1 → 5.3 | 1.10 |
| native_city | 24.2 → 22.1 | 0.52 → 0.56 | 20.9 → 16.9 | 0.48 → 0.54 | 6.6 → 6.4 | 0.96 → 0.97 |
| hollow | 21.3 → 21.0 | 0.59 → 0.61 | 17.8 | 0.64 | 8.3 | 0.93 |
| salt_waste | 22.6 → 21.2 | 0.56 → 0.59 | 20.2 → 18.5 | 0.58 → 0.61 | 9.6 → 8.8 | 0.82 → 0.88 |
| frozen_reach | 22.6 → 21.8 | 0.55 → 0.58 | 21.2 → 20.4 | 0.56 → 0.58 | 7.4 → 7.3 | 0.91 → 0.94 |
| storm_roost | 25.3 → 19.2 | 0.47 → 0.56 | 25.0 → 17.1 | 0.44 → 0.55 | 6.7 → 6.4 | 0.99 |
| great_roots | 16.4 → 16.5 | 0.61 → 0.62 | 13.4 → 13.7 | 0.66 → 0.65 | 6.0 | 0.90 |
| warm_mire | 17.7 → 17.5 | 0.60 → 0.62 | 15.2 → 15.1 | 0.63 → 0.64 | 5.1 | 1.04 |
| barren_fields | 20.2 → 20.9 | 0.64 → 0.63 | 18.2 → 19.4 | 0.69 → 0.65 | 6.7 → 6.6 | 0.91 → 0.92 |

| Case | Before | After |
|---|---|---|
| late | 0.47 to 0.64 | 0.56 to 0.63 |
| no army | 0.44 to 0.69 | 0.54 to 0.66 |
| difficulty 1 | 0.82 to 1.10 | 0.88 to 1.10 |

Weights changed for this (besides those that follow a price):

| Planet | Weights |
|---|---|
| storm_roost | spider 0.8 → 1.5, wisp 0.33 → 0.24, golem 0.13 → 0.07 |
| native_city | spider 0.22 → 0.33, wisp 0.067 → 0.06, golem 0.053 → 0.045 |
| barren_fields | wisp 0.1 → 0.15, golem 0.117 → 0.16 |
| ashen_coast | spitter 0.15 → 0.2, the pincertail guest 0.09 → 0.13 |
| great_roots | wisp 0.15 → 0.18 |
| salt_waste | spider 0.5 → 0.6 |

The first planet keeps the enemies' own weights. On every planet the guests are at most 28% of the creatures, and
each weighs less than half of what it does at home.

## Assumptions

- Damage a minute is what a hero standing in reach takes: every blow lands. How easy it is to avoid is in the factor.
- A shown attack takes the place of the plain one while it lasts (windup and recovery).
- Of the burning from a wisp's ball one burn (12) is counted per hit.
- The fisher and the moth are the mean of their two ways, from afar and up close. The rimeling strikes every 1.3 s,
  as long as it stands after a blow. A locust leaps every 6 s and lands a third of its spear strikes.
- What all enemies got from thinking in squads (dodging, volleys, leading shots) is the same for all and not counted,
  nor is the shift of weights towards roles that suit the heroes there are.
- Bosses, mini-bosses and the hearts of camps are not counted.

## For the author

- **Wisp burning can be far stronger than counted.** A ball every 1.8 s renews a 3 s burn before it ends, so a hero
  who does not move gets 5 stacks, 20 damage a second: about 1400 a minute from one wisp instead of 630. Left as it is.
- **A fiery elite is very uneven**: on a fast biter (spider, hopper) the burn stacks to 5 and up to quadruples its
  damage, on a golem it never stacks.
- **Storm Roost is now a place of spiders** by numbers: its ranged ones are dear, and with them as common as before a
  credit bought a quarter less threat there. About 30% more bodies come there for the same credits.
- The herald (2.2) and the other factors are judgements, not measurements: they decide much of the above.
