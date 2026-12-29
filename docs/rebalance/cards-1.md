# Cards: base, harvest, brink, arsenal

Part of the [rebalance of 27 December 2026](README.md). Every card of the four packs is priced by
[balance-units.md](../balance-units.md) and the ordinary minute, from what its handler does in the code. Only
arithmetic: nothing was run, played or measured, and the tests whose expectations changed were not run either.

On 28 December the green, epic and legendary cards were raised to the values of [rarity.md](rarity.md): 3, 6 and 18.
"Before" and "After" are units for one copy. "Numbers" are the first copy's; where a later copy's step differs from it,
it is said.

- Green, epic and legendary rows: "Before" is the value of 27 December, "Numbers" the change of 28 December.
- White rows did not change on 28 December: they still show the change of 27 December.

93 cards, 89 priced. On 28 December 56 changed: the 54 priced green, epic and legendary cards, and the two luck cards.
Jump Implant and Reprieve did not change (see "Not priced").

| Rarity | Cards priced | Mean before | Mean after | Target | Tolerance |
|---|---|---|---|---|---|
| White | 35 | 1.0 | 1.0 | 1 | 0.8 to 1.25 |
| Green | 20 | 2.0 | 3.0 | 3 | 2.4 to 3.8 |
| Epic | 18 | 3.0 | 6.0 | 6 | 4.8 to 7.6 |
| Legendary | 16 | 8.7 | 18.0 | 18 | 14 to 22 |

"Mean before" is what each rarity was worth on 27 December. Every priced card is within its tolerance.

## Base

| Card | Rarity | How it is counted | Before | After | Numbers |
|---|---|---|---|---|---|
| Reflex Booster (`reflex_booster`) | white | 10% attack speed | 1.0 | 1.0 | same |
| Leg Servos (`leg_servos`) | white | 14% speed | 1.0 | 1.0 | same |
| Power Cell (`power_cell`) | white | 10% damage | 1.0 | 1.0 | same |
| Targeting Module (`targeting_module`) | white | 10% crit | 1.0 | 1.0 | same |
| Vitagel (`vitality_gel`) | white | 25 health | 1.0 | 1.0 | same |
| Armor Plate (`armor_plate`) | white | 4 armor | 1.0 | 1.0 | same |
| Heat Sink (`heat_sink`) | white | 8% cooldown | 1.0 | 1.0 | same |
| Tall Boots (`tall_boots`) | white | 0.6 m of jump 0.5, 7% speed 0.5 | 1.0 | 1.0 | same |
| Combat Stimulant (`combat_stimulant`) | green | attack speed and speed | 2.0 | 3.0 | attack_speed_pct 15 → 22, move_speed_pct 7 → 11 |
| Stranger's Pulse (`quick_pulse`) | green | own time: attack, speed and cooldowns | 2.0 | 3.0 | time_pct 7 → 10 |
| Flaw Scanner (`weakness_scanner`) | green | crit chance x (1 + mult bonus), own crit only | 2.0 | 3.0 | crit_chance 10 → 15 |
| Leech Filter (`leech_filter`) | green | 4% lifesteal = 1 HP a second (2 units at most at 100 health), 4 armor = 1 | 2.0 | 3.0 | armor 0 → 4 |
| Jump Implant (`jump_implant`) | green | no base card has a jump in the air | — | — | same |
| Lucky Chip (`lucky_chip`) | green | worth only what other cards give it, about in line with the luck | — | — | luck 0.3 → 0.45 |
| Clear Head (`clear_head`) | epic | cooldown, 20% mana cost as 0.9, 0.5 mana a second as 1 | 3.0 | 6.0 | cooldown_pct -17 → -20, mana_regen 0 → 1.3 |
| Reaper Optics (`reaper_optics`) | epic | crit and lifesteal | 3.0 | 6.0 | crit_chance 15 → 40, lifesteal 6 → 8, spell_lifesteal 6 → 8; no more given to enemies |
| Executioner's Eye (`executioner_eye`) | epic | as Flaw Scanner | 3.0 | 6.0 | crit_chance 15 → 25, crit_mult 1 → 1.4 |
| Blood Circuit (`blood_circuit`) | epic | lifesteal under its end 2.5, health and armor together 3.5 | 3.2 | 6.0 | max_health 20 → 25, armor 0 → 8 |
| Core of Fate (`fate_core`) | epic | as Lucky Chip | — | — | luck 0.7 → 1.4 |
| Kinetic Heart (`kinetic_heart`) | red | its own speed and the damage it turns into | 8.9 | 18.1 | per 1.5 → 3.8 (of a later copy still 0); no more given to enemies |
| Heavy Blood (`heavy_blood`) | red | 200 health and the damage above 100 | 9.8 | 18.0 | max_health 150 → 200, per 2.5 → 5 |
| Mirror Nerves (`mirror_nerves`) | red | attack speed and the cooldown it turns into | 9.2 | 18.2 | attack_speed_pct 50 → 115 |
| Hundred Faces (`hundred_faces`) | red | 16 different cards: damage times attack speed 14.9, speed 3.4 | 7.5 | 18.3 | damage_pct 10 → 20, per 1.5 → 3 (a later copy's 1.5) |

## Harvest

| Card | Rarity | How it is counted | Before | After | Numbers |
|---|---|---|---|---|---|
| Smouldering Round (`ember_round`) | white | 9 burns a minute, 3 s each | 2.2 | 1.1 | chance 30 → 15 |
| Venom Gland (`venom_gland`) | white | 9 poisons, 5 s each | 1.8 | 0.9 | chance 30 → 15 |
| Serrated Edge (`serrated_edge`) | white | bleeds, 4 s each | 1.6 | 1.0 | chance 20 → 12 |
| Rime Needle (`frost_needle`) | white | slow (speed 1.4, attack 1.5) for the share of time it is on | 0.6 | 1.0 | chance 20 → 35 |
| Bone Ward (`bone_ward`) | white | barrier a minute, 25 kills | 1.7 | 1.0 | barrier 4 → 2.5 |
| Marrow Tap (`marrow_tap`) | white | health a minute, 25 kills | 1.2 | 1.2 | same |
| Carrion Sense (`carrion_sense`) | white | the bonus on 40% of hits | 0.5 | 1.0 | bonus 12 → 25 |
| Crimson Tally (`crimson_tally`) | white | 25 health, full within a minute | 1.0 | 1.0 | same |
| Oil Flask (`oil_flask`) | white | its own burns and the bonus on them; the bonus grew with them | 0.9 | 0.9 | bonus of a later copy 25 → 0 |
| Arc Coil (`arc_coil`) | green | chain to 3 others | 1.9 | 3.0 | share 100 → 160 |
| Grave Bloom (`grave_bloom`) | green | blast round a corpse, 25 kills | 2.0 | 3.1 | damage 7 → 11 |
| Devouring Burn (`wildfire`) | green | its own burns, and 10 burning corpses a minute spreading | 2.3 | 2.9 | dps 4 → 5 |
| Opened Vein (`split_vein`) | green | bleeds on crits (10%) and by chance, both by the hit's proc | 2.2 | 3.1 | dps 5 → 7 |
| Concussion Charge (`concussion_charge`) | green | a stun is 2 however long or often ([balance-units.md](../balance-units.md)), and the damage | 2.0 | 3.0 | damage_pct 0 → 10 |
| Red Harvest (`red_harvest`) | epic | bleeds, and 8 bleeding corpses bursting | 3.0 | 6.0 | dps 5 → 10, share 30 → 60 |
| Leech Vines (`leech_vines`) | epic | a vine every 0.5 s with an enemy in reach 37% of the time, and the healing under lifesteal's end 0.7 | 2.9 | 5.7 | damage 6 → 17 |
| Catalyst (`catalyst`) | epic | its ailments, and 10 blasts a minute | 3.1 | 6.0 | damage 8 → 23, wait 0.6 → 2 |
| Storm Heart (`storm_heart`) | epic | chain to 4 round a corpse | 2.9 | 5.9 | chance 30 → 50, damage 90 → 110 |
| Funeral Bell (`funeral_bell`) | epic | a stun (2) and 2.5 tolls a minute, both times the area 6 m and the enemy within it 30% | 3.1 | 5.9 | damage 70 → 240 |
| Heart of Winter (`winter_heart`) | red | ring at 10 m, a beat every 0.5 s, and the slow (before: 3 stacks all the time; after: 1 stack 80% of it), both by area and reach | 9.2 | 18.5 | damage 4 → 11 |
| Moon Sickle (`moon_sickle`) | red | 7 throws a minute, out and back, a path 4.4 m wide and 22 m long by the piercing rule (factor 2.86) | 9.4 | 17.9 | damage 35 → 67, wait 2 → 4 |
| Corpse Flower (`corpse_flower`) | red | poison (3 stacks, half the minute) and the healing | 9.3 | 18.2 | dps 5 → 11 |
| Shared Agony (`shared_agony`) | red | share of all damage, by rule 6 on 2.45 bound: 10 x share x 1.73 | 8.1 | 18.1 | share 60 → 105 |

## Brink

| Card | Rarity | How it is counted | Before | After | Numbers |
|---|---|---|---|---|---|
| Last Breath (`last_breath`) | white | bonus 25% of the time | 0.5 | 1.0 | bonus 20 → 40 |
| Fever Valve (`fever_valve`) | white | attack speed 25% of the time | 0.4 | 1.0 | speed 15 → 40 |
| Drover's Step (`hunter_step`) | white | speed 71% of the time | 0.5 | 1.0 | speed 10 → 20 |
| Belly Razor (`belly_blade`) | white | bonus 8% of the time | 0.2 | 1.0 | bonus 30 → 120 |
| Skyline Sight (`skyline_sight`) | white | bonus 20% of the time | 0.4 | 1.0 | bonus 20 → 50 |
| Dash Shield (`dash_ward`) | white | barrier, 6 dashes | 1.5 | 1.0 | barrier 15 → 10 |
| Mana Wringer (`mana_siphon`) | white | mana a second (0.5 = 1) | 1.7 | 1.0 | mana 2 → 1.2 |
| Last Swallow (`emergency_flask`) | white | 0.8 swallows a minute | 0.3 | 1.0 | below 35 → 50, heal 30 → 75 |
| View from the Cliff (`high_ground`) | white | bonus on 25% of hits | 0.5 | 1.0 | bonus 20 → 40 |
| Return Spring (`return_spring`) | green | 10 s of recharge a minute, as cooldown | 1.8 | 3.2 | cut 0.4 → 0.7 |
| Ground Slam (`landing_shock`) | green | 10 landings, enemy within 4 m 20% | 1.9 | 3.0 | damage 50 → 80 |
| Flywheel (`flywheel`) | green | bonus 60% of the time | 2.1 | 3.0 | bonus 35 → 50 |
| Overload Pact (`overload_pact`) | green | damage less the health | 1.9 | 3.0 | damage_pct 25 → 36 |
| Spare Charge (`spare_round`) | green | 40% more from the primary attack (60% of damage), and the mana | 2.4 | 3.0 | mana_regen 0 → 0.3 |
| Undertow (`undertow`) | green | moving fast, enemy within 2.8 m | 1.8 | 3.1 | damage 35 → 60 |
| Blood Price (`blood_price`) | epic | 18 uses that spend mana, less the health paid | 3.3 | 6.1 | damage 30 → 50 |
| Static Soles (`static_soles`) | epic | 12 charges, the 5 nearest | 3.3 | 5.9 | damage 25 → 45 |
| Berserker Core (`berserk_core`) | epic | 2.4 steps of missing health on average | 2.9 | 6.0 | bonus 12 → 25; no more given to enemies |
| Reprieve (`last_stand`) | epic | not priced: a death prevented, see "For the author" | — | — | same |
| Afterburner (`afterburner`) | epic | 6 blasts, and the free charges as 0.5 | 2.8 | 6.0 | damage 100 → 240 |
| Echo Circuit (`echo_coil`) | red | (1 + the echo's 80%) x (1 + 55% damage) | 9.0 | 17.9 | chance 90 → 80, damage_pct 0 → 55 (a later copy's 100), no `most` |
| Open Throttle (`open_throttle`) | red | 2 openings a minute: attack speed 40% of the time and about 31 extra casts (estimate) | 7.2 | 16.3 | speed 50 → 150, time 7 → 12, wait 20 → 25; a later copy adds 40% attack speed and no time |
| Falling Star (`falling_star`) | red | 10 landings of 1.1 s, enemy in reach 30%, and the jump | 8.7 | 18.2 | damage 100 → 230 |
| Stopped Heart (`stopped_heart`) | red | health times the put off share mostly forgiven (11.4), and 65% damage | 7.5 | 17.9 | share 70 → 60, max_health 0 → 75, damage_pct 0 → 65 |

## Arsenal

| Card | Rarity | How it is counted | Before | After | Numbers |
|---|---|---|---|---|---|
| Sticky Charge (`sticky_charge`) | white | 6 charges, area 3 m | 1.2 | 1.2 | same |
| Looter's Salute (`chest_salute`) | white | 2.6 chests | 4.2 | 1.0 | damage 40 → 10 |
| First Word (`opening_shot`) | white | bonus on 30% of hits | 0.9 | 0.9 | same |
| Tripwire (`tripwire`) | white | 6 mines, enemy within 3.5 m 17% | 0.7 | 0.9 | damage 35 → 50 |
| Hot Casing (`hot_shell`) | white | a blast each time it is ready | 8.4 | 1.1 | damage 35 → 20, wait 4 → 20 |
| Dead Man's Hand (`dead_drop`) | white | 4 blows, enemy still within 4 m half the time | 1.7 | 0.9 | damage 45 → 25 |
| Hunter's Fuse (`bounty_fuse`) | white | 1 elite killed a minute | 2.1 | 1.1 | damage 40 → 20 |
| Siege Rounds (`siege_rounds`) | white | bonus on 20% of hits | 0.4 | 1.0 | bonus 20 → 50 |
| Steel Star (`steel_star`) | white | a star each time one comes back | 4.0 | 1.0 | damage 30 → 15, wait 3 → 6 |
| Cluster Salvo (`salvo_rack`) | green | 12 spells, single-target rockets | 1.9 | 3.0 | damage 12 → 19 |
| Shrapnel Jacket (`shrapnel_jacket`) | green | chain to 3 others; 6 crits of 50 and a chance on the rest, by the hit's proc | 2.1 | 3.1 | share 100 → 150 |
| Cluster Charge (`cluster_charge`) | green | 6 crits, 3 charges, area 2.5 m | 2.1 | 3.1 | share 15 → 22 |
| Sky Battery (`sky_battery`) | green | 12 rockets from airborne hits, area 2.5 m | 1.9 | 3.0 | damage 10 → 16 |
| Magma Lobber (`magma_lobber`) | green | 6 triggers, 2 of 3 lumps hit, burns, area 2.5 m | 2.0 | 3.1 | share 20 → 30, dps 2 → 3 |
| Shoulder Launcher (`shoulder_launcher`) | epic | 6 rockets, area 3 m | 3.0 | 6.0 | share 120 → 240 |
| Field Sentry (`field_sentry`) | epic | 4.1 turrets, 23 shots, enemy in reach 70% | 3.1 | 6.2 | damage 7 → 14 |
| Doomsday Clock (`doomsday_clock`) | epic | one strike each wait, area 6 m | 3.0 | 6.1 | damage 140 → 280 |
| Swarm (`swarm_command`) | epic | a salvo each time it is ready | 2.8 | 6.0 | damage 22 → 47 |
| Slow Star (`slow_star`) | epic | one ball each time, lone enemy in it half the way, area 7 m | 3.0 | 6.0 | damage 9 → 18, blast 110 → 230 |
| Behemoth Barrel (`behemoth_barrel`) | red | share of all damage, area 4.5 m | 8.8 | 17.6 | share 30 → 60 |
| Mother of Rockets (`rocket_mother`) | red | her own launches, 3 rockets each, area 3 m | 8.4 | 18.2 | damage 12 → 26 |
| Orbital Lens (`orbital_lens`) | red | 7.5 beams, area 5 m | 8.7 | 18.1 | share 225 → 470 |
| Loyal Drone (`loyal_drone`) | red | 100 shots and 20 rockets a minute | 9.3 | 18.2 | damage 5 → 10, rocket 18 → 35 |

## Flat damage and the hero

A card's flat damage (`ItemTriggers.Trigger.deal`, `area`, burning, poison, bleeding) goes through `Combat.deal` as any
damage does, with `proc` 0:

- it is multiplied by the hero's `damage_pct` and by the cards that add damage (`damage_bonus`);
- it does not crit;
- attack speed raises only what comes from hits (more chances a second, up to the card's own wait); what waits for time,
  casts, dashes, landings or wounds does not gain;
- ability levels do nothing for it.

Shares of a hit (`deal_share`) carry everything the hit had: damage, crits, bonuses. So flat cards grow with one of the
three damage multipliers, percentages and shares with all of them, and flat cards fade as a run goes on. The mechanic is
left as it is.

## Figures added to the ordinary minute

| Figure | Why |
|---|---|
| 10% of hits are critical (one crit card) | the minute names none, and crit cards are otherwise worth nothing |
| An enemy is within r m of the hero 5% of the time a metre up to 6 m, then 3.3% a metre more, up to 100% | the README gives 30% within 6 m and 60% within 15 m |
| Area round a corpse, or one that leaves out the body struck: the area factor of rule 6 minus 1. A chain to n others: (1/2 + ... + 1/(n+1)) / 2 | a lone enemy gives such a card nothing |
| An application of a burn, poison, bleed or slow on hit counts its own duration once | what renewing adds, enemies dying early take away |
| An effect put on an area takes the area's factor and the reach share as its damage does; a slow held on those in a ring counts its stacks for the time it is on | rule 6 of balance-units.md |
| A wide path is counted by the piercing rule with every 0.8 m cell wholly inside it (Moon Sickle: 5 across, crowd 4.73) | the rule names a line one cell wide |
| An enemy has 60 health and takes 2.4 hits, so a chance p on hit is on 1 - (1-p)^2.4 of the dead | 1500 damage and 60 hits over 25 kills |
| A card with a wait acts min(events, 60 / (wait + half the time between events)) times a minute | the event rarely comes the moment the card is ready |
| 40% of the dead are burning with Devouring Burn | its own burns reach 22%, the fire it passes on the rest |
| Hits from the air 20% of 60; moving faster than a walk 60% of the time | the run starts by itself after 0.7 s |
| 1 elite killed a minute; a jump with Falling Star's height is 1.1 s in the air | |
| After a blow an enemy is still within 4 m half the time | |
| The primary attack is 60% of the damage | |
| 0.5 mana a second is 1 unit (the archived `mana_condenser`); 20% less mana cost is 0.9 | |
| Lifesteal, and what Leech Vines drink, end together at 2% of full health a second (`lifesteal_cap`, [pace.md](pace.md)): 120 health a minute at 100 health, on damage that flows evenly | a hero who is on a target less of the time gets less |
| Parts of one card that multiply are counted together: echo x damage, damage x attack speed, health x armor, health x damage put off | added, they would be counted below what they do |
| A card with luck is raised by the same factor as its rarity's value (green 1.5, epic 2) | it is not priced, and what it adds grows about in line with the luck |
| A damage share over a chance on hit, an ability's echo, is counted as a chance of at most 100% | a chance is at most 100% |
| Damage put off counts as toughness, 0.8 of the time forgiven: 1 + 0.8 x share / (1 - share) times the health, 4 units a whole health | it gives the 7.5 Stopped Heart was priced at on 27 December |
| Crit multiplier counts with the card's own crit chance only | as balance-units.md counted the stat cards |
| A card that answers a crit with a share of it counts 50 damage for it, twice the mean hit | the share is of the blow as dealt |

## Estimates, weaker than the rest

- **Open Throttle** 16.3: two openings a minute, +150% attack speed for 40% of the time and about 31 extra casts.
- **Corpse Flower**: 3 stacks of poison on the enemies in reach for half the minute.
- **Catalyst**: 10 blasts a minute without other cards of ailments.
- **Slow Star**: a lone enemy is in the ball's reach for half of its strokes and the burst.
- **Stopped Heart**: with 25 kills a minute nearly all that is put off is forgiven, so it is priced as toughness.
- **Afterburner**'s free charges, 0.5.

## Not priced

- **Jump Implant** (green): no card but it gives a jump in the air, so it has no price. Left as it is, and so not
  raised.
- **Lucky Chip** (green), **Core of Fate** (epic): no base card gives luck. Raised 1.5 and 2 times, as their rarities.
- **Reprieve** (epic): see "For the author".
- Pushes and tosses (Ground Slam, Undertow, Falling Star) are counted as nothing: they are not effects on the enemy and
  no card is one. Priced as a stun, Ground Slam would be about 4.2.
- What a card gives together with others (Mother of Rockets with other rockets, chances on hit with each other) changes
  no price.

## Quick weak weapons

Every card of the eight packs that answers a hit or a crit was checked for the hit's `proc`. Three answered every crit
whatever the weapon: Shrapnel Jacket, Second Toll ([cards-2.md](cards-2.md)) and Opened Vein, the last a bleed of up to
6.5 units with Hex's guns and 10 at a 50% crit chance at the numbers of 27 December. Sky Battery ignored it too, and
Ruda, always in the air with ten beam pulses a second, fired it three times as often as the price counts. All four
answer by `proc` now, which changes nothing for a full-weight hit. Hex, whose guns have `proc` 0.125 and whose rail and
mortar have 1, gets about two thirds of the price from Shrapnel Jacket and the whole of it from Opened Vein. Ruda gets
about a quarter from Shrapnel Jacket (0.8), and still twice the price from Sky Battery (about 6): her beam alone sends a
rocket every 1.3 s.

The other cards that answer a hit weigh it by `proc` already, or are held by a wait, a distance or an amount of damage
(Catalyst's blast, Static Soles, Sand Clock, Swarm, Hot Casing, the rings, Grudge Ledger, Gravedigger's Spade). Bone
Whistle strengthens one hit a kill whatever it weighs: the spear gets 2.4 times the price.

## Later copies

A later copy is no more than 1.5 of the first:

- Echo Circuit's later copy adds 100% damage and no chance: 18 units, the echo stays at 80%.
- Hundred Faces' later copy adds 20% damage and half as much per card: about 13 units.
- Open Throttle's later copy adds 40% attack speed, about 4 units, and no time: an opening is 12 s of every 25 at most.
- Kinetic Heart and Heavy Blood keep the first copy's link and add only stats after it.
- Falling Star's later copy adds the damage and 0.2 m of jump instead of 2 m: a longer flight raises the damage too.
- Oil Flask's later copy adds burning and no more bonus to it: the third copy gave 1.8 of the first.
- The crit multiplier of Flaw Scanner and Executioner's Eye grows by 0.1 a copy. The copy passes 1.5 of the first from
  the seventh Flaw Scanner and the eighth Executioner's Eye.

The base pack's `_card` got an argument for `ItemDef.growth` for that.

A second Leech Filter brings its armor only, at 100 health: one already reaches the end of lifesteal a second. A second
Blood Circuit brings about 5 units.

## For the author

- **Reprieve** (`last_stand`, epic) is not priced and not changed. It keeps one death prevented a planet, and by the
  README that is worth 9, above the epic's 4.8 to 7.6. No number makes it an epic card: it wants to be legendary, or to
  be something else.
- **Jump Implant** (`jump_implant`, green) is not raised: its one number is a count of jumps.
- **No longer given to enemies**: Kinetic Heart (+150% damage and +40% speed: a blow of 15 becomes 37), Reaper
  Optics (a golem's crit at difficulty 8.8 takes a whole hero of 100 health) and Berserker Core (up to +225% when
  nearly dead). Flaw Scanner and Executioner's Eye already were not.
- **Enemies carry no legendary card** at all, from any pack: Kinetic Heart was the last one. The director's weight of
  that rarity goes to the other three.
- Enemies still carry these raised cards: Combat Stimulant, Leech Filter (4 armor), Blood Circuit (25 health and
  8 armor), Arc Coil (the lightning is 56% of the blow to another hero), Opened Vein, Catalyst.
- **Echo Circuit** makes what it repeats about 2.8 times as strong on average, and repeats neither the spear nor a dash.
- **Leech Vines** drink within lifesteal's end: a hero whose lifesteal already reaches it gets only their damage.
- **Stopped Heart** puts off 60% of every blow, and its 75 health makes it about 4.4 times as hard to kill among small
  enemies, where kills forgive 30 each. Against a boss alone all of it is paid.
- **Shared Agony**'s 8.1 of 27 December was counted below rule 6: by it, it was 10.4.
- **Kinetic Heart** makes a Leg Servos worth about 5 units more; **Heavy Blood** makes a Vitagel worth 1.25 more.
- **Flaw Scanner and Executioner's Eye** together give crits of 4.4 times the damage.
- **Storm Heart** (110) and **Funeral Bell** (240) kill ordinary enemies of the first planet, so their lightning and
  tolls set each other off, up to the limit of three in a row. The price does not count that.
- **Moon Sickle** kills whom it meets, and its kills throw it again, every 4 s at the most.
- **Catalyst** with cards that burn and poison blasts up to about 30 times a minute (100 on 27 December).
- **Ruda** is always in the air and never lands: Skyline Sight is five times its price for her and Sky Battery twice,
  Ground Slam and Falling Star nothing.
- **Belly Razor** needs +120% to be a white card, for a slide is 8% of the time.
- **Doomsday Clock, Slow Star** (60 s), **Hot Casing** (20 s) and **Swarm** (15 s) are rare and large rather than small
  and often.
- **Clear Head**: five copies still make spells free; the recharge stops at -75%.
