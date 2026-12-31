# The rebalance of 27 December 2026

Everything in the game is brought to the prices of [balance-units.md](../balance-units.md). First the broad strokes: what
is far off its price or off the curve is moved, what is within tolerance is left alone. It is all arithmetic: nothing was
played, measured or run. Each part has its own file here, with every number before and after.

## Targets

| What | Target | Tolerance |
|---|---|---|
| A hero, whole | 67 units | 64 to 70 |
| A hero's damage, averaged over a lone enemy and a crowd | 24 units | 20 to 28 |
| A hero's damage on a lone enemy | 14 units | 10 to 18 |
| One level: the best of three cards worth 0.5, 1, 2 or 5 | 1 unit | 0.98 to 1.04 |
| White card | 1 | 0.8 to 1.25 |
| Green card | 3 | 2.4 to 3.8 |
| Epic card | 6 | 4.8 to 7.6 |
| Legendary card | 18 | 14 to 22 |
| Chests a solo hero can pay for on a planet | 19 of 36 on the first, 11 to 13 on each later one | 16 to 20, then 10 to 14 |
| Killing an ordinary enemy, against the start of the run | 1.5 to 3 times faster on planets 2 to 5, never more | |
| Health a middling hero loses a minute, in shares of his full health | no less on planet 5 than on planet 1 | |
| Hero's units against the monsters' ([pace.md](pace.md)): calm / normal / hard / merciless / suffering | 2.25 / 1.5 / 1.0 / 0.67 / 0.33 | 15% from planet 2 on, against a planet's first wave, planets of 8 minutes; planet 1 is a ramp |
| A boss for one hero, the difficulty with no dial turned (`hard` now) | 60 to 100 s on every planet | |

A combination stronger than its cards one by one is normal and is not a reason to weaken a card. Every hero keeps his
role: Hex the lone target, Ruda the crowd, Navij between them.

## How a run grows

A hero who takes 70% of what a planet offers lands on planets 2 to 5 of 6 minutes with about 47, 84, 120 and 155 units,
levels among them. Planets of 6 minutes begin at difficulty 1.0, 2.3, 3.9, 5.9 and 8.3. Enemies are fitted to him: the
threat counted in the same units (`Threat.power`, [pace.md](pace.md)) keeps level with him on the difficulty with no dial turned (`hard` now). Prices and pay
climb curves of their own.

**The first model of this rebalance was wrong**: it put 40% of the units on damage and 35% on health and armor, which
gave a toughness of 1, 7.4, 20, 38 and 62. Counted from the real packs of cards, about 65% of the units a hero picks up
are damage, 10% health and armor, 9.5% healing and the rest movement, utility and other.

| Planet, at its start | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|
| Damage on a lone enemy, planets of 6 minutes | 1 | 5.2 | 13 | 27 | 49 |
| Toughness, planets of 6 minutes | 1 | 2.2 | 3.5 | 5.1 | 6.9 |
| Health lost a minute, % of full, planets of 6 minutes | 32 | 30 | 28 | 31 | 34 |
| Health lost a minute, % of full, planets of 8 minutes | 32 | 32 | 33 | 39 | 43 |

The other parts were counted with 40 units a planet and the model's damage of the time, 1, 4.7, 14, 33 and 68; the
hero now counted is close to it early and weaker on planets 4 and 5.

In 0.6.0 enemies' health grows only to 1, 1.65, 2.45, 3.45, 4.65 over the same planets, and their damage not at all.

## The ordinary minute

What a card with a condition or a chance is worth is counted in the minute of one ordinary hero on the first planet. All
parts use these figures, so that two cards counted by two people compare:

| In a minute | |
|---|---|
| Damage dealt | 1500 |
| Hits of full weight (`proc` 1) | 60, of 25 damage each |
| Kills | 25 |
| Blows taken | 4, of 8 damage each |
| Uses of abilities other than the main attack | 12 |
| Dashes, jumps, slides | 6, 10, 4 |
| Chests opened | 2.6 (21 on a planet of 8 minutes) |

| Condition | Share of the time or of the hits |
|---|---|
| Hero below half health; below a third | 25%; 12% |
| Hero at full or nearly full health | 40% |
| In the air (Ruda always); sliding | 20%; 8% |
| Standing still | 20% |
| Above the target by a floor | 25% |
| Target within 6 m; beyond 15 m | 30%; 40% |
| Target below half health | 50% |
| Target an elite or a boss | 20% |

- Damage a card adds is its DPM / 150, an area by rule 6, a damaging effect by its DPM once, stacks by the average there.
- 1 health a second healed or 60 health of barrier a minute is 1 unit, up to 4 units: more heals nobody. A death prevented
  is worth 9 when it works once a planet or more, less in proportion when rarer.
- Gold and cards from a card: it pays its own price back within one planet of 8 minutes. 19 gold is 1 unit at difficulty 1.
- What a card takes from its owner is subtracted at the same prices.
- A first copy is priced; the second and later copies must not be worth more than 1.5 of it by themselves.
- A new figure this list lacks is written down in the part's file, with the reason, and used for all cards alike.

## Who changes what

| Part | File here | Branch |
|---|---|---|
| Heroes and their levels | [heroes.md](heroes.md) | `feature/rebalance-heroes` |
| Cards: base, harvest, brink, arsenal | [cards-1.md](cards-1.md) | `feature/rebalance-cards-1` |
| Cards: requiem, bastion, relics, vows | [cards-2.md](cards-2.md) | `feature/rebalance-cards-2` |
| Cards: chancery, sideshow, clockwork (29 December) | [cards-3.md](cards-3.md) | `feature/absurd-packs` |
| Ordinary enemies and elites | [enemies.md](enemies.md) | `feature/rebalance-enemies` |
| Upgrades by level: 92 in four rarities | [levels.md](levels.md) | `feature/upgrade-rarities` |
| The pace: growth, waves, gold, chests, terminal, altars | [pace.md](pace.md) | `feature/rebalance-pace` |
| Rarities: odds, prices, stronger cards (28 December) | [rarity.md](rarity.md) | the three above |
| Bosses | [bosses.md](bosses.md) | `feature/rebalance-bosses` |
| Variations of the dead star | [stars.md](stars.md) | `feature/rebalance-stars` |

Decisions of the author that stand: ranged and flying enemies cost the director more than any on foot, and when a price
changes the weight changes the other way; calm first minute, then growing waves; the hardest difficulty (`suffering` now) is very hard; at most twelve
levels a planet, each raising one number; a variation of the star that only strengthens its owner takes something too,
and one that is another weapon gives up the base one; the attack speed card gives 10%.

## Where it stands

All seven parts are merged into `feature/rebalance` and each was recounted by somebody who had not written it; the whole
was counted together twice before the variations came in. Only the syntax of the changed scripts was checked by a
program. No test and no game was run, the changed expectations of the tests included.

**28 December 2026.** Cards are stronger and rarer ([rarity.md](rarity.md)). Gold has no inflation by difficulty: a
chest's price climbs a curve with every one bought in the run, pay climbs a curve from planet to planet, always more
slowly, and a kill pays less the bigger the crowd ([pace.md](pace.md)). Enemies' blows and health grew anew on 29 December, fitted to
the hero's units ([pace.md](pace.md)), and boss health with them ([bosses.md](bosses.md)). Groups have more chests on a map (58 for two, 101 for four). Again only counted, not
run.

Open, for the author to decide (more in each part's "for the author"):

- **Flat damage of cards** does not keep up with a run: such a card is worth about 0.4 of a percentage card on planet 3
  and 0.2 on planet 5. A growth of 1 + 0.1 (d - 1) would need about 1.4 times more enemy health on planet 5.
- **A player who joins late** opens every chest: a limit is proposed in [pace.md](pace.md).
- **The end of planet 1**: ordinary enemies have twice the health there that they had in 0.6.0 (3.2 times the start),
  and hit 29% harder.
- **Bosses and strong heroes**: a lone fight is 61 to 97 s with the model's hero, 24 to 53 s for one who takes every
  source a planet has ([bosses.md](bosses.md)).
- **Great waves** are not in the number of the threat: at the end of a planet they bring twice the first wave, and a
  level hero stands at about 0.65 against them ([pace.md](pace.md)).
- **Two of Hex's gun variations** (the drone and the shotgun) bring him little or no mana.
- **Life on Loan with Hungry Skulls**: kills by the skulls do not count for the life owed, so they can cost the hero it.
- **The published Claude Director mod** (1.3.0) pays plain gold for the enemies it sends; the copy here pays as the crowd.
  Its budget follows the director's income, which now bends below a straight line, so its late gold falls below what was
  meant.
- **The published Pawnbroker mod** still has the old health and blows; the copy here has the new ones.
