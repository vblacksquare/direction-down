# Cards: base, harvest, brink, arsenal

Part of the [rebalance of 27 December 2026](README.md). Every card of the four packs is priced by
[balance-units.md](../balance-units.md) and the ordinary minute, from what its handler does in the code. Only
arithmetic: nothing was run, played or measured, and the tests whose expectations changed were not run either.

93 cards, 89 priced, 69 changed, 24 left (3 of them not priced; Reprieve is changed and not priced). "Before" and "After" are units for one copy. "Numbers"
are the first copy's; where a later copy's step differs from it, it is said.

| Rarity | Cards priced | Mean before | Mean after | Target |
|---|---|---|---|---|
| White | 35 | 1.4 | 1.0 | 0.8 to 1.25 |
| Green | 20 | 3.1 | 2.0 | 1.6 to 2.5 |
| Epic | 18 | 5.7 | 3.0 | 2.4 to 3.8 |
| Legendary | 16 | 18.8 | 8.7 | 7 to 11 |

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
| Combat Stimulant (`combat_stimulant`) | green | attack speed and speed | 2.7 | 2.0 | attack_speed_pct 20 → 15, move_speed_pct 10 → 7 |
| Stranger's Pulse (`quick_pulse`) | green | own time: attack, speed and cooldowns | 2.9 | 2.0 | time_pct 10 → 7 |
| Flaw Scanner (`weakness_scanner`) | green | crit chance x (1 + mult bonus), own crit only | 0.7 | 2.0 | crit_chance 5 → 10, crit_mult 0.3 → 1, crit_mult of a later copy 0.3 → 0.1 |
| Leech Filter (`leech_filter`) | green | 4% lifesteal = 1 HP a second | 1.0 | 2.0 | lifesteal 4 → 8, spell_lifesteal 4 → 8 |
| Jump Implant (`jump_implant`) | green | no base card has a jump in the air | — | — | same |
| Lucky Chip (`lucky_chip`) | green | worth only what other cards give it | — | — | same |
| Clear Head (`clear_head`) | epic | cooldown, and 20% mana cost as 0.9 | 3.0 | 3.0 | same |
| Reaper Optics (`reaper_optics`) | epic | crit and lifesteal | 2.3 | 3.0 | crit_chance 12 → 15, lifesteal 4.5 → 6, spell_lifesteal 4.5 → 6 |
| Executioner's Eye (`executioner_eye`) | epic | as Flaw Scanner | 1.4 | 3.0 | crit_chance 8 → 15, crit_mult 0.7 → 1, crit_mult of a later copy 0.7 → 0.1 |
| Blood Circuit (`blood_circuit`) | epic | lifesteal 2.4 under its end a second, health 0.8 | 1.8 | 3.2 | lifesteal 7 → 10, spell_lifesteal 7 → 10, max_health 0 → 20 |
| Core of Fate (`fate_core`) | epic | as Lucky Chip | — | — | same |
| Kinetic Heart (`kinetic_heart`) | red | its own speed and the damage it turns into | 5.1 | 8.9 | per 1 → 1.5 (of a later copy 1 → 0), move_speed_pct 30 → 40 |
| Heavy Blood (`heavy_blood`) | red | 150 health and the damage above 100 | 9.8 | 9.8 | per of a later copy 2.5 → 0 |
| Mirror Nerves (`mirror_nerves`) | red | attack speed and the cooldown it turns into | 6.7 | 9.2 | attack_speed_pct 35 → 50 |
| Hundred Faces (`hundred_faces`) | red | 16 different cards | 7.5 | 7.5 | same |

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
| Arc Coil (`arc_coil`) | green | chain to 3 others | 0.5 | 1.9 | chance 20 → 35, share 50 → 100 |
| Grave Bloom (`grave_bloom`) | green | blast round a corpse, 25 kills | 5.7 | 2.0 | damage 20 → 7 |
| Devouring Burn (`wildfire`) | green | its own burns, and 10 burning corpses a minute spreading | 6.2 | 2.3 | dps 6 → 4, stacks 2 → 1, marked stacks 2 → 1 |
| Opened Vein (`split_vein`) | green | bleeds on crits (10%) and by chance, both by the hit's proc | 4.5 | 2.2 | dps 10 → 5; a crit answers by the hit's proc |
| Concussion Charge (`concussion_charge`) | green | a stun is a green card | 2.0 | 2.0 | same |
| Red Harvest (`red_harvest`) | epic | bleeds, and 8 bleeding corpses bursting | 2.3 | 3.0 | share 18 → 30 |
| Leech Vines (`leech_vines`) | epic | a vine every 0.5 s with an enemy in reach 37% of the time, and the healing | 5.7 | 2.9 | damage 12 → 6 |
| Catalyst (`catalyst`) | epic | its ailments, and 10 blasts a minute | 10.1 | 3.1 | damage 45 → 8 |
| Storm Heart (`storm_heart`) | epic | chain to 4 round a corpse | 0.6 | 2.9 | chance 18 → 30, damage 30 → 90 |
| Funeral Bell (`funeral_bell`) | epic | a stun (2) and 2.5 tolls a minute, both times the area 6 m and the enemy within it 30% | 4.7 | 3.1 | radius 9 → 6 |
| Heart of Winter (`winter_heart`) | red | ring at 10 m, a beat every 0.5 s, and the slow (before: 3 stacks all the time; after: 1 stack 80% of it), both by area and reach | 54.9 | 9.2 | most 14 → 10, slow 0.8 s → 0.4 s (in the handler), damage 18 → 4 |
| Moon Sickle (`moon_sickle`) | red | 7 throws a minute, out and back, a path 4.4 m wide and 22 m long by the piercing rule (factor 2.86) | 45.5 | 9.4 | damage 170 → 35 |
| Corpse Flower (`corpse_flower`) | red | poison (3 stacks, half the minute) and the healing | 31.5 | 9.3 | dps 20 → 5 |
| Shared Agony (`shared_agony`) | red | share of all damage on 1 or on 2.45 bound | 8.1 | 8.1 | same |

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
| Return Spring (`return_spring`) | green | 10 s of recharge a minute, as cooldown | 1.8 | 1.8 | same |
| Ground Slam (`landing_shock`) | green | 10 landings, enemy within 4 m 20% | 1.5 | 1.9 | damage 40 → 50 |
| Flywheel (`flywheel`) | green | bonus 60% of the time | 1.2 | 2.1 | bonus 20 → 35 |
| Overload Pact (`overload_pact`) | green | damage less the health | 2.9 | 1.9 | damage_pct 35 → 25 |
| Spare Charge (`spare_round`) | green | 40% more from the primary attack (60% of damage) | 2.4 | 2.4 | same |
| Undertow (`undertow`) | green | moving fast, enemy within 2.8 m | 1.8 | 1.8 | same |
| Blood Price (`blood_price`) | epic | 18 uses that spend mana, less the health paid | 6.3 | 3.3 | damage 52 → 30 |
| Static Soles (`static_soles`) | epic | 12 charges, the 5 nearest | 6.8 | 3.3 | damage 52 → 25 |
| Berserker Core (`berserk_core`) | epic | 2.4 steps of missing health on average | 1.4 | 2.9 | bonus 6 → 12 |
| Reprieve (`last_stand`) | epic | not priced: a death prevented, see "For the author" | — | — | wait 80 → 480 |
| Afterburner (`afterburner`) | epic | 6 blasts, and the free charges as 0.5 | 1.8 | 2.8 | damage 55 → 100 |
| Echo Circuit (`echo_coil`) | red | that share more of all damage | 5.5 | 9.0 | chance 55 → 90 |
| Open Throttle (`open_throttle`) | red | 2 openings a minute: attack speed and extra casts (estimate) | 7.2 | 7.2 | same |
| Falling Star (`falling_star`) | red | 10 landings of 1.1 s, enemy in reach 30%, and the jump | 14.4 | 8.7 | damage 180 → 100, jump_height of a later copy 2 → 0.2 |
| Stopped Heart (`stopped_heart`) | red | blows 70% weaker when a kill forgives, 0.8 of the time | 7.5 | 7.5 | same |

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
| Cluster Salvo (`salvo_rack`) | green | 12 spells, single-target rockets | 4.0 | 1.9 | damage 25 → 12 |
| Shrapnel Jacket (`shrapnel_jacket`) | green | chain to 3 others; 6 crits of 50 and a chance on the rest, by the hit's proc | 0.8 | 2.1 | share 40 → 100; a crit answers by the hit's proc |
| Cluster Charge (`cluster_charge`) | green | 6 crits, 3 charges, area 2.5 m | 3.5 | 2.1 | share 25 → 15 |
| Sky Battery (`sky_battery`) | green | 12 rockets from airborne hits, area 2.5 m | 9.3 | 1.9 | damage 50 → 10; fires by the hit's proc |
| Magma Lobber (`magma_lobber`) | green | 6 triggers, 2 of 3 lumps hit, burns, area 2.5 m | 6.6 | 2.0 | share 70 → 20, dps 6 → 2 |
| Shoulder Launcher (`shoulder_launcher`) | epic | 6 rockets, area 3 m | 6.9 | 3.0 | share 280 → 120 |
| Field Sentry (`field_sentry`) | epic | 4.1 turrets, 23 shots, enemy in reach 70% | 7.6 | 3.1 | damage 17 → 7 |
| Doomsday Clock (`doomsday_clock`) | epic | one strike each wait, area 6 m | 15.0 | 3.0 | wait 12 → 60 |
| Swarm (`swarm_command`) | epic | a salvo each time it is ready | 12.6 | 2.8 | wait 3 → 15 |
| Slow Star (`slow_star`) | epic | one ball each time, lone enemy in it half the way, area 7 m | 11.4 | 3.0 | wait 14 → 60 |
| Behemoth Barrel (`behemoth_barrel`) | red | share of all damage, area 4.5 m | 20.6 | 8.8 | share 70 → 30 |
| Mother of Rockets (`rocket_mother`) | red | her own launches, 3 rockets each, area 3 m | 31.5 | 8.4 | damage 45 → 12 |
| Orbital Lens (`orbital_lens`) | red | 7.5 beams, area 5 m | 15.4 | 8.7 | share 400 → 225 |
| Loyal Drone (`loyal_drone`) | red | 100 shots and 20 rockets a minute | 29.2 | 9.3 | damage 14 → 5, rocket 60 → 18 |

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
| Lifesteal ends at 2% of full health a second (`lifesteal_cap`, [pace.md](pace.md)): 120 health a minute at 100 health, on damage that flows evenly | a hero who is on a target less of the time gets less |
| Crit multiplier counts with the card's own crit chance only | as balance-units.md counted the stat cards |
| A card that answers a crit with a share of it counts 50 damage for it, twice the mean hit | the share is of the blow as dealt |

## Estimates, weaker than the rest

- **Open Throttle** 7.2: two openings a minute, +50% attack speed for 23% of the time and about 18 extra casts.
- **Corpse Flower**: 3 stacks of poison on the enemies in reach for half the minute.
- **Catalyst**: 10 blasts a minute without other cards of ailments.
- **Slow Star**: a lone enemy is in the ball's reach for half of its strokes and the burst.
- **Stopped Heart**: with 25 kills a minute nearly all that is put off is forgiven, so it is priced as toughness.
- **Afterburner**'s free charges, 0.5.

## Not priced

- **Jump Implant, Lucky Chip, Core of Fate**: no base card gives a jump in the air or luck. Left as they are.
- **Reprieve**: see "For the author".
- Pushes and tosses (Ground Slam, Undertow, Falling Star) are counted as nothing: they are not effects on the enemy and
  no card is one. Priced as a stun, Ground Slam would be about 3.0 and leave the green range.
- What a card gives together with others (Mother of Rockets with other rockets, chances on hit with each other) changes no
  price.

## Quick weak weapons

Every card of the eight packs that answers a hit or a crit was checked for the hit's `proc`. Three answered every crit
whatever the weapon: Shrapnel Jacket, Second Toll ([cards-2.md](cards-2.md)) and Opened Vein, the last a bleed of up to
6.5 units with Hex's guns and 10 at a 50% crit chance. Sky Battery ignored it too, and Ruda, always in the air with ten
beam pulses a second, fired it three times as often as the price counts. All four answer by `proc` now, which changes
nothing for a full-weight hit. Hex, whose guns have `proc` 0.125 and whose rail and mortar have 1, gets about two thirds
of the price from Shrapnel Jacket and Second Toll and the whole of it from Opened Vein. Ruda gets about a quarter from the
first two (0.6 and 0.5), and still twice the price from Sky Battery (3.9): her beam alone sends a rocket every 1.3 s.

The other cards that answer a hit weigh it by `proc` already, or are held by a wait, a distance or an amount of damage
(Catalyst's blast, Static Soles, Sand Clock, Swarm, Hot Casing, the rings, Grudge Ledger, Gravedigger's Spade). Bone
Whistle strengthens one hit a kill whatever it weighs: the spear gets 2.4 times the price.

## Later copies

A later copy is no more than 1.5 of the first:

- Kinetic Heart and Heavy Blood keep the first copy's link and add only stats after it.
- Falling Star's later copy adds the damage and 0.2 m of jump instead of 2 m: a longer flight raises the damage too, and
  the third copy gave 1.8 of the first. Now 0.9 to 1.1 up to the seventh.
- Oil Flask's later copy adds burning and no more bonus to it: the third copy gave 1.8 of the first.
- The crit multiplier of Flaw Scanner and Executioner's Eye grows by 0.1 a copy (it goes past 1.5 from the seventh copy).

The base pack's `_card` got an argument for `ItemDef.growth` for that.

A second Leech Filter brings nothing at 100 health, for one already reaches the end of lifesteal a second; it counts
once health grows. A second Blood Circuit brings 1.2 units.

## For the author

- **Reprieve** (`last_stand`, epic) is not priced. It keeps one death prevented a planet (the wait went from 80 s to
  480 s; every wait is forgotten on a new planet), and by the README a death prevented once a planet or more is worth 9.
  No number makes it an epic card: it wants to be legendary, or to be something else.
- **Belly Razor** needs +120% to be a white card, for a slide is 8% of the time.
- **Ruda** is always in the air and never lands: Skyline Sight is five times its price for her and Sky Battery twice, Ground
  Slam and Falling Star nothing.
- **Echo Circuit** at 90% nearly doubles Hex's guns, and does nothing for the spear.
- **Doomsday Clock, Slow Star** (60 s), **Hot Casing** (20 s) and **Swarm** (15 s) became rare and large rather than small
  and often.
- **Catalyst** with cards that burn and poison blasts far more often than alone, up to 100 times a minute.
- **Winter** was about 55 units and the **Moon Sickle** 45; Behemoth Barrel, Mother of Rockets and Loyal Drone 20 to 31;
  mostly from the area factor.
- **Heart of Winter** holds one stack of cold now (0.4 s, put every 0.5 s) in a ring of 10 m.
- **Flaw Scanner and Executioner's Eye** are no longer given to enemies: a crit of triple damage on blows that grow with
  the difficulty kills at one stroke. Enemies keep other green and epic cards.
- Enemies carry these changed cards too: Combat Stimulant, Leech Filter, Reaper Optics, Blood Circuit, Kinetic Heart, Smouldering Round, Venom Gland, Serrated Edge, Rime Needle,
  Carrion Sense, Arc Coil, Opened Vein, Catalyst, Berserker Core (up to +108% when nearly dead).
  Blood Circuit gives an enemy its 20 health as well.
