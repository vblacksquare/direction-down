# Variations of the dead star

A variation is worth its base ability plus 3 to 6 units, after the price it takes, and the five of one ability stay within
25% of their mean. Units are those of `docs/balance-units.md`; base values are those of `heroes.md`. All of it is
arithmetic: nothing was run or played, and the changed expectations in `tools/tests/dead_star.gd` were not run.

140 variations. Of the 115 of the first three heroes 97 changed in their numbers, proc or price, 17 only in their levels, 1 left as it was.
"Before" is the old numbers counted by the new ruler. "level" is what one level adds, "end" where levels stop.
Spread is the farthest variation from the mean.

## Assumptions

| What | Taken as |
|---|---|
| Hits | every one lands |
| Wide lines, sectors, capsules | the places they cover, weighted as for a circle |
| "Up to n nearest" | a chain to n if the blow is split or shared, else at most n of the crowd |
| Dash and leap that hurt | used all the time, 11 a minute |
| Heavy shots of Hex | 18 a minute together: 11 of the rail, 7 of the mortar |
| Ultimates and the sea | casts that start inside the minute, the first at once: 2 for cooldowns of 30 to 59 s |
| Mana the guns bring | not counted, as the ruler says; the rotary drives the guns for 10 s of the minute |
| Auras, rings and patches | whoever is near stays in them; patches that overlap all hurt |
| Condition the player chooses (standing still, hanging still) | holds 40% of the time |
| Walls, for the grip | half the time |
| Flight that cannot rise | loses half the value of flight |
| Enemy shots entering Ruda's field | 12 a minute |
| Defiled enemies killed; the weaker defilement of `def_*` | 16 a minute; 3.5 units |
| Running; jumps; slides | 30% of the minute; about 10 jumps and 4 to 5 slides a minute |
| Spear mana | 4.7 units for the 84 mana of the base spear, as in `heroes.md` |
| Pushes, tosses | 0 |
| Burning and bleeding | an application past the cap replaces only its own stacks; other effects as before |

A variation that is another weapon or another use of the key has no price, as before (`star_prices.gd`).
Every price that was there stays and is worth at least one unit.

## A lone enemy

Every variation of a main attack deals at least 60% of its base's damage a minute to one enemy; the average still counts
the crowd.

| Base | Variations, damage a minute on one enemy |
|---|---|
| Spear, 1400 (spear and its lightning) | sentry 2360, storm 1188, tether 1150, rain 840, orbit 1466 (1066 without the ring) |
| Guns, 1800 | rocket 1078, ricochet 1939, flame 1092, shotgun 2520, drone 2475 |
| Beam, 1450 | scatter 886, anchor 2100, orbit 873, rain 864, lance 1300 |

## Navij

### Spear: base 16.2, target 19.2 to 22.2 (mean 38.5 → 21.3, spread 62% → 3%)

| Variation | Before | After | Price | Numbers changed |
|---|---|---|---|---|
| `spear_sentry` | 26.6 | 21.2 | none (another weapon) | shot 13→9, level 2.6→1; radius level 0.7→0; reload level -0.2→-0.3; dart proc 0.4→0.15 |
| `spear_storm` | 40.3 | 21.5 | none (another weapon) | damage 14→6, level 2.8→0.5; proc 0.5→0.25 |
| `spear_tether` | 22.0 | 22.0 | none (another weapon) | damage level 10→6; radius level 0.3→0; stun_time level 0.1→0 |
| `spear_rain` | 41.2 | 21.4 | none (another weapon) | damage 32→10, level 6.4→1; count 7→4; radius 4→2.3, level 0.25→0 |
| `spear_orbit` | 62.5 | 20.7 | none (another weapon) | damage 5.5→1, level 1.1→0.2; blast 45→18, level 9→3; time level 0.5→0; proc of the ring 0.3→0.2 |

### Hand: base 4.4, target 7.4 to 10.4 (mean 12.2 → 8.5, spread 66% → 9%)

| Variation | Before | After | Price | Numbers changed |
|---|---|---|---|---|
| `hand_orb` | 10.7 | 8.5 | none (another weapon) | shot 20→16, level 4→2; cooldown level -0.06→0 |
| `hand_drain` | 5.9 | 8.2 | none (another weapon) | damage 9→14; heal level 0.25→0.5; range level 1→0 |
| `hand_mine` | 20.3 | 8.9 | none (another weapon) | damage 70→25, level 14→6; radius 4→2.5, level 0.25→0.5, end 7→5.5; stun_time level 0.15→0; count level 0.5→0; cooldown level -0.04→0 |
| `hand_storm` | 19.2 | 9.1 | none (another weapon) | shot 36→17, level 7.2→2; radius level 0.4→0; cooldown level -0.15→0 |
| `hand_leash` | 5.0 | 7.8 | none (another weapon) | damage 20→40; share level 4→10, end 80→90; time level 0.4→0; cooldown level -0.1→0 |

### Grasp: base 11.9, target 14.9 to 17.9 (mean 20.3 → 16.0, spread 40% → 5%)

| Variation | Before | After | Price | Numbers changed |
|---|---|---|---|---|
| `grasp_slam` | 28.5 | 16.1 | none (another weapon) | damage 170→70, level 34→10; radius level 0.6→2; stun_time level 0.15→0 |
| `grasp_black_hole` | 22.8 | 16.2 | none (another weapon) | shot 14→8, level 2.8→2; blast 80→40, level 16→14; radius level 0.8→4, end 20→25; time level 0.3→0.5 |
| `grasp_army` | 15.2 | 15.2 | none (another weapon) | count level 0.5→0.34 |
| `grasp_throw` | 19.1 | 16.6 | none (another weapon) | damage 90→70, level 18→10; radius level 0.6→2 |
| `grasp_possess` | 16.0 | 16.0 | none (another weapon) | time level 1.5→3; radius level 0.4→4, end 14→20; stun_time level 0.1→0 |

### Dash: base 9, target 12.0 to 15.0 (mean 26.4 → 14.3, spread 17% → 4%)

| Variation | Before | After | Price | Numbers changed |
|---|---|---|---|---|
| `dash_blink` | 22.2 | 14.3 | none (another weapon) | distance level 0.7→2; blast 35→14, level 7→3; radius level 0.2→1; cooldown level -0.2→0 |
| `dash_back` | 25.5 | 13.8 | none (another weapon) | distance level 0.6→2, end 14→15; blast 70→18, level 14→4; radius level 0.25→0; cooldown level -0.2→0 |
| `dash_slam` | 29.4 | 14.5 | none (another weapon) | distance level 0.4→2; blast 60→10, level 12→5; radius 5.5→3, level 0.3→0.5, end 9→6; stun_time 0.7→0.2; cooldown level -0.2→0 |
| `dash_charge` | 24.0 | 14.8 | none (another weapon) | distance level 0.7→2; blast 45→8, level 9→6; stun_time 0.8→0.2, level 0.08→0.06; cooldown level -0.25→0 |
| `dash_trail` | 30.7 | 14.4 | none (another weapon) | distance level 0.5→2, end 12→13; shot 16→4, level 3.2→0.8; time level 0.3→0.4; cooldown level -0.15→0 |

### Tide: base 2.1, target 5.1 to 8.1 (mean 5.2 → 5.7, spread 80% → 6%)

| Variation | Before | After | Price | Numbers changed |
|---|---|---|---|---|
| `tide_ebb` | 3.6 | 5.4 | -10 armor | speed level 4→20; haste 45→65, level 6→15; crit 35→45, level 6→15 |
| `tide_blood` | 5.1 | 5.9 | 6% health per ability (was 3%) | cost 3→6; share 8→10, level 1→2; time level 0.3→0 |
| `tide_storm` | 5.4 | 5.4 | +10% longer cooldowns | radius level 0.5→0 |
| `tide_still` | 2.5 | 5.8 | -14% move speed (was -10) | share 50→100, level 6→15; crit 30→70, level 5→15 |
| `tide_undertow` | 9.3 | 6.0 | -10 armor | radius level 0.5→0; slow_time 2→1.2 |

### Ghostliness: base 3, target 6.0 to 9.0 (mean 8.2 → 6.6, spread 91% → 11%)

| Variation | Before | After | Price | Numbers changed |
|---|---|---|---|---|
| `ghost_doom` | 15.7 | 7.4 | -10% attack speed | damage 90→45, level 18→6; radius level 0.2→0 |
| `ghost_leak` | 1.2 | 6.0 | -10% damage | heal 1.5→6, level 0.25→1.5; mana 1.5→4, level 0.25→0.75 |
| `ghost_weight` | 6.5 | 6.5 | +10% longer cooldowns | slow_time level 0.2→0 |
| `ghost_plague` | 13.2 | 7.0 | -10% attack speed (was -8) | damage 35→20, level 7→3; radius level 0.5→0 |
| `ghost_army` | 4.5 | 6.2 | -25 max health (was -20) | chance 25→35; count level 0.34→0 |

### Sprint: base 3.6, target 6.6 to 9.6 (mean 7.3 → 7.6, spread 51% → 18%)

| Variation | Before | After | Price | Numbers changed |
|---|---|---|---|---|
| `sprint_rush` | 3.6 | 7.1 | -4 armor (was -10) | speed 70→90, level 6→10, end 130→150; time 6→3, end 4→2; sprint level 2→5% |
| `sprint_fire` | 6.7 | 7.0 | -20 max mana (was -10) | shot 9→11; sprint level 2→5% |
| `sprint_ghost` | 7.7 | 7.3 | -25 max health (was -15) | sprint level 2→5% |
| `sprint_ram` | 9.8 | 7.7 | -10% attack speed | damage 30→15; slow_time level 0.15→0.3; sprint level 2→5% |
| `sprint_battery` | 9.0 | 9.0 | +10% longer cooldowns | sprint level 2→5% |

### Jump: base 1.25, target 4.2 to 7.2 (mean 7.5 → 5.3, spread 138% → 20%)

| Variation | Before | After | Price | Numbers changed |
|---|---|---|---|---|
| `jump_double` | 4.7 | 4.2 | -25 max health (was -15) | jump height level 0.1→0.6 m |
| `jump_slam` | 17.7 | 6.1 | -14% move speed (was -8) | damage 45→10, level 9→4; radius 5→3, level 0.3→0.6, end 9→6; stun_time 0.6→0.2; jump height level 0.2→0.6 m |
| `jump_glide` | 2.1 | 5.2 | -4 armor (was -12) | share 25→60, level 4→15, end none→150; jump height level 0.3→0.6 m |
| `jump_rocket` | 9.3 | 6.0 | -25 max health (was -15) | damage 30→15; radius level 0.25→0; height level 0.4→0.6; jump height level 0.4→0.6 m |
| `jump_ghost` | 3.6 | 4.9 | -10% damage | share level 4→0; barrier 12→20; jump height level 0.2→0.6 m |

### Slide: base 1.3, target 4.3 to 7.3 (mean 5.4 → 5.4, spread 20% → 13%)

| Variation | Before | After | Price | Numbers changed |
|---|---|---|---|---|
| `slide_ice` | 5.6 | 5.4 | -10% attack speed (was -8) | time level 0.4→1.2; stun_time level 0.08→0.16; slide level 15→40% |
| `slide_blades` | 6.5 | 6.0 | -20 max mana (was -10) | radius level 0.2→0; slide level 10→40% |
| `slide_shield` | 4.6 | 4.6 | -10% damage | slide level 10→40% |
| `slide_reload` | 4.4 | 4.8 | +25% dearer abilities (was 15) | mana 6→12, level 0.8→4; delay level -0.35→-1; slide level 10→40% |
| `slide_magnet` | 6.0 | 6.0 | -10 armor | radius level 0.5→2, end 13→14; count level 0.8→2; slide level 10→40% |

## Hex

### Guns: base 12, target 15.0 to 18.0 (mean 47.5 → 17.4, spread 57% → 2%)

| Variation | Before | After | Price | Numbers changed |
|---|---|---|---|---|
| `guns_rocket` | 51.6 | 17.2 | none (another weapon) | damage 30→11, level 6→0.8; proc 0.5 set on the shot |
| `guns_ricochet` | 25.1 | 17.8 | none (another weapon) | damage 9→7, level 1.8→0.5; chain_reach level 0.5→0; proc 1 / 0.4→0.25 / 0.125 |
| `guns_flame` | 74.6 | 17.5 | none (another weapon) | damage 6→2.2, level 1.2→0.2; range 12→7, end 18→13; proc 0.25→0.125; burn power 1→0.25 |
| `guns_shotgun` | 44.4 | 17.4 | none (another weapon) | damage 7→3, level 1.4→0.2; range level 1→0; proc 1→0.5 |
| `guns_drone` | 42.0 | 17.1 | none (another weapon) | shot 12→5.5, level 2.4→0.3; count level 0.34→0; range level 1→0; time level 0.8→0; dart proc 0.5→0.125; in the rotary 2x the darts→1.2x |

### Rail: base 5.6, target 8.6 to 11.6 (mean 16.6 → 9.8, spread 64% → 9%)

| Variation | Before | After | Price | Numbers changed |
|---|---|---|---|---|
| `rail_split` | 6.1 | 9.1 | none (another weapon) | damage 55→80, level 11→10; blast 38→60, level 7.6→10; count level 0.5→0; chain_reach level 0.8→0; cooldown level -0.08→0 |
| `rail_gravity` | 23.9 | 10.1 | none (another weapon) | damage 55→15, level 11→5; radius 6→3, level 0.35→0.5, end 10→6; stun_time level 0.05→0; cooldown level -0.1→0 |
| `rail_nail` | 22.3 | 10.2 | none (another weapon) | damage 35→25; blast 85→35, level 17→7; radius 4→3, level 0.25→0.75, end 7→6; stun_time level 0.1→0; cooldown level -0.1→0 |
| `rail_sweep` | 22.9 | 10.7 | none (another weapon) | damage 75→35, level 15→4; range level 1.5→0; cooldown level -0.1→0 |
| `rail_mark` | 7.8 | 9.1 | none (another weapon) | damage 30→40; share level 4→5; time level 0.4→0; cooldown level -0.05→0 |

### Mortar: base 6.8, target 9.8 to 12.8 (mean 15.8 → 11.4, spread 55% → 4%)

| Variation | Before | After | Price | Numbers changed |
|---|---|---|---|---|
| `mortar_cluster` | 7.1 | 11.4 | none (another weapon) | blast 28→45, level 5.6→4; radius level 0.4→0; cooldown level -0.3→0 |
| `mortar_well` | 20.6 | 11.3 | none (another weapon) | blast 85→35, level 17→7; radius 9→6, level 0.5→1, end 15→10; time level 0.1→0; cooldown level -0.4→0 |
| `mortar_turret` | 20.5 | 11.2 | none (another weapon) | shot 11→6, level 2.2→0.5; range level 0.8→0; cooldown level -0.4→0; dart proc 0.35→0.1 |
| `mortar_carpet` | 13.4 | 11.9 | none (another weapon) | blast 45→40, level 9→4; count level 0.67→0.5; cooldown level -0.3→0 |
| `mortar_frost` | 17.5 | 11.4 | none (another weapon) | blast 35→15, level 7→6; radius 6→5, level 0.4→1, end 11→9; stun_time level 0.15→0; time 5→3, level 0.4→0.6, end 9→6; cooldown level -0.35→0 |

### Leap: base 9, target 12.0 to 15.0 (mean 20.3 → 13.7, spread 47% → 11%)

| Variation | Before | After | Price | Numbers changed |
|---|---|---|---|---|
| `leap_bomb` | 24.8 | 13.2 | none (another weapon) | blast 70→20, level 14→5; radius 5→4, level 0.3→0; cooldown level -0.25→0; distance level 1→2.4, end 24→26.4 |
| `leap_ram` | 20.5 | 13.6 | none (another weapon) | damage 50→20, level 10→5; cooldown level -0.25→0; distance level 1.2→3, end 28→33 |
| `leap_short` | 11.4 | 12.2 | none (another weapon) | barrier 6→8; cooldown level -0.12→0; distance level 0.5→1.4, end 13→15 |
| `leap_decoy` | 15.0 | 15.0 | none (another weapon) | time level 0.2→0.4; share level 8→12; cooldown level -0.35→0; distance level 1→2.4, end 24→26.4 |
| `leap_slam` | 30.0 | 14.5 | none (another weapon) | blast 60→10, level 12→5; radius 6→3, level 0.35→0.8, end 10→7; stun_time 0.8→0.2, level 0.08→0; cooldown level -0.25→0; distance level 0.8→2, end 20→22 |

### Grip: base 9.5, target 12.5 to 15.5 (mean 16.7 → 13.9, spread 85% → 10%)

| Variation | Before | After | Price | Numbers changed |
|---|---|---|---|---|
| `grip_ambush` | 11.3 | 14.4 | -25 max health (was -15) | same |
| `grip_web` | 31.0 | 14.2 | +10% longer cooldowns | damage 12→2, level 2.4→0.5; radius 9→4, level 0.5→1, end 15→9; slow_time level 0.15→0 |
| `grip_heavy` | 15.5 | 15.2 | slow on walls (pace 10→6) | share level 6→10; pace 10→6 |
| `grip_sprinter` | 12.7 | 12.7 | -12 armor | haste level 7→10 |
| `grip_magnet` | 13.1 | 13.1 | -12% attack speed | count level 0.34→0; radius level 0.5→0; barrier level 1→2.5 |

### Swap: base 1.8, target 4.8 to 7.8 (mean 8.1 → 5.4, spread 97% → 44%)

| Variation | Before | After | Price | Numbers changed |
|---|---|---|---|---|
| `swap_double` | 4.0 | 5.8 | +25% dearer abilities (was 20) | share 50→70, level 5→10, end 100→130 |
| `swap_cooling` | 7.2 | 7.2 | -10% damage | mana level 0.6→1 |
| `swap_shield` | 3.0 | 3.0 | -10% attack speed | same |
| `swap_rain` | 16.0 | 5.4 | -14% move speed (was -8) | damage 18→7, level 3.6→1 |
| `swap_inverse` | 10.4 | 5.4 | +12% longer cooldowns | count level -0.67→0; share 120→70, level 15→7 |

### Overrun: base 9.3, target 12.3 to 15.3 (mean 19.1 → 13.6, spread 96% → 9%)

| Variation | Before | After | Price | Numbers changed |
|---|---|---|---|---|
| `overrun_siege` | 37.5 | 13.4 | none (another weapon) | blast 75→30, level 15→3; radius 4→3, level 0.25→0.4, end 7→6; armor level 5→10 |
| `overrun_swarm` | 20.1 | 14.7 | none (another weapon) | damage 30→22, level 6→1.5; range level 1.5→0 |
| `overrun_emp` | 13.5 | 13.5 | none (another weapon) | radius level 1→0; stun_time level 0.2→0 |
| `overrun_laser` | 12.8 | 12.8 | none (another weapon) | damage level 6→3; range level 1→0 |
| `overrun_overload` | 11.8 | 13.4 | -25 max health (was -15) | haste level 8→0; share level 5→0; time level 0.6→1.2; blast 160→200, level 32→25; radius level 0.5→2 |

## Ruda

### Beam: base 9.7, target 12.7 to 15.7 (mean 21.1 → 14.2, spread 55% → 6%)

| Variation | Before | After | Price | Numbers changed |
|---|---|---|---|---|
| `beam_scatter` | 20.0 | 14.6 | none (another weapon) | damage 6→5.5, level 1.4→0.4; range 13→12, level 0.7→0; fan 0.88→0.98 (28° to 11° each side) |
| `beam_anchor` | 32.7 | 14.0 | none (another weapon) | shot 7→3, level 1.5→0.25; range level 1→0; count level 0.25→0; cooldown level -0.05→0; proc 0.25→0.08 |
| `beam_orbit` | 26.1 | 14.6 | none (another weapon) | damage 24→22, level 5→1.5; range 13→5.5, level 0.7→0; new count 4; proc 0.4→1; cuts the 4 nearest (new), reaches flat with the enemy's size, 16 m up and down |
| `beam_rain` | 14.6 | 14.3 | none (another weapon) | damage 8→9, level 1.8→0.6; radius 4→3, level 0.25→0.6; range level 1.5→0; proc 0.25→0.5 |
| `beam_lance` | 12.0 | 13.3 | none (another weapon) | damage 45→50, level 10→4; range level 2→0; cooldown level -0.03→0; proc 1→2 |

### Fire: base 8.2, target 11.2 to 14.2 (mean 48.8 → 12.7, spread 50% → 4%)

| Variation | Before | After | Price | Numbers changed |
|---|---|---|---|---|
| `fire_meteor` | 40.1 | 12.8 | none (another weapon) | damage 95→30, level 19→4; radius 6→5, level 0.4→1, end 11→9; power 100→40, level 20→10 |
| `fire_snake` | 46.5 | 12.4 | none (another weapon) | shot 18→5, level 3.6→0.6; time level 0.4→0; speed level 0.5→0; new power 25; cooldown level -0.2→0 |
| `fire_mines` | 68.4 | 12.7 | none (another weapon) | blast 55→12, level 11→1.5; radius 4→3, level 0.25→0.5, end 7→5; new power 20 |
| `fire_shield` | 64.8 | 13.3 | none (another weapon) | shot 11→2.5, level 2.2→0.3; radius level 0.3→1.5; new power 10 |
| `fire_spirits` | 24.5 | 12.6 | none (another weapon) | damage 24→15, level 4.8→1.5; range level 1→0; new power 25; proc 0.4→0.2 |

### Sea: base 8, target 11.0 to 14.0 (mean 27.3 → 12.8, spread 110% → 8%)

| Variation | Before | After | Price | Numbers changed |
|---|---|---|---|---|
| `sea_tide` | 20.6 | 12.9 | none (another weapon) | shot 16→10, level 3.4→0.8; radius level 0.8→0 |
| `sea_heart` | 35.7 | 12.5 | none (another weapon) | damage 50→16, level 10→2; radius level 1→0; heal level 0.8→2 |
| `sea_rebirth` | 9.1 | 12.1 | none (another weapon) | time level 0.6→0; share level 5→0; heal level 6→15; blast 120→180; radius level 0.6→0 |
| `sea_harvest` | 13.8 | 13.8 | none (another weapon) | damage level 9→4; range level 1.5→0; heal level 0.5→2; mana level 0.5→1.5 |
| `sea_eclipse` | 57.6 | 12.4 | none (another weapon) | damage 55→12, level 11→1.5; range level 1.2→0; new power 20 |

### Levitation: base 9, target 12.0 to 15.0 (mean 18.5 → 13.0, spread 46% → 6%)

| Variation | Before | After | Price | Numbers changed |
|---|---|---|---|---|
| `lev_comet` | 26.1 | 13.5 | +10% longer cooldowns | damage 60→16, level 12→5; radius 6→5, level 0.35→1.5, end 10→9; new power 50 |
| `lev_storm` | 21.5 | 13.4 | -14% move speed (was -10) | damage 22→9, level 4.4→1.5; radius level 0.6→0 |
| `lev_ground` | 10.2 | 12.4 | cannot rise | speed 45→55, level 4→7; share 25→40, level 4→5; speed stat 45→55, damage stat 25→40; level speed 4→7, damage 4→5 |
| `lev_wings` | 24.5 | 13.3 | +25% dearer abilities (was 10) | speed 80→50, level 6→10; damage 32→8, level 6.4→2.5; its 3 m reaches flat with the enemy's size, 16 m up and down |
| `lev_anchor` | 10.0 | 12.1 | -15% move speed | share level 5→12; barrier level 1→1.5; haste level 4→12 |

### Defilement: base 8.7, target 11.7 to 14.7 (mean 9.7 → 12.7, spread 64% → 8%)

| Variation | Before | After | Price | Numbers changed |
|---|---|---|---|---|
| `def_brittle` | 16.0 | 13.7 | weaker defilement | damage 110→90, level 22→8; radius level 0.25→0.75 |
| `def_link` | 5.5 | 11.9 | weaker defilement | share 30→100, level 3→8, end 60→150; radius level 0.6→0; count 4→6, level 0.4→0 |
| `def_boil` | 12.4 | 12.4 | weaker defilement | damage level 5.6→3.5; delay level -0.08→0 |
| `def_rage` | 7.3 | 13.0 | weaker defilement | stacks 4→2; time 7→10, level 0.5→1, end 12→15; count level 0.34→0 |
| `def_pull` | 7.4 | 12.5 | weaker defilement | radius level 0.6→0; damage 8→50, level 1.6→6 |

### Hoard: base 0.6, target 3.6 to 6.6 (mean 3.7 → 4.8, spread 104% → 24%)

| Variation | Before | After | Price | Numbers changed |
|---|---|---|---|---|
| `hoard_life` | -0.1 | 3.6 | -10% damage | health 1→2, level 0.25→0.5; heal 2→15, level 0.4→0 |
| `hoard_spend` | 0.2 | 4.5 | +25% dearer abilities (was 10) | share 12→100, level 1.5→12; count level 1→0 |
| `hoard_shard` | 6.7 | 5.0 | -10% attack speed (was -8) | damage 35→28; radius level 0.8→0 |
| `hoard_servants` | 5.6 | 5.1 | -20 max mana (was -10) | count level 0.4→0 |
| `hoard_gold` | 6.1 | 5.7 | -25 max health (was -15) | same |

### Field: base 9, target 12.0 to 15.0 (mean 14.6 → 13.2, spread 66% → 8%)

| Variation | Before | After | Price | Numbers changed |
|---|---|---|---|---|
| `field_return` | 12.4 | 13.3 | -14% move speed (was -8) | delay level -0.08→0; damage 40→60 |
| `field_mire` | 24.2 | 13.6 | field slows shots less | slow 40→20; damage 12→5, level 2.4→1.2; slow stacks a hit 2→1 |
| `field_tithe` | 9.6 | 13.4 | -10% damage (was -8) | mana 2→6, level 0.3→1.5; barrier 3→15, level 0.75→2.5 |
| `field_limit` | 16.5 | 13.5 | +10% longer cooldowns | delay level -0.2→0; damage 50→30, level 10→6 |
| `field_close` | 10.4 | 12.2 | field is small | radius level 0.125→0.5, end 8→9; slow 80→90; growth of the radius 0.125→0.5 |

## Toll

Counted on Dec 29, 2026, after his sword was slowed: base values are those of `toll.md`. They are new, so there is no
"before". As above it is arithmetic; `tools/tests/toll_star.gd` checks what they do, not what they are worth.

Since Jan 1, 2027 the sword is worth 45.5 (55 / 55 / 92 damage), and its variations went up with it, by about 13% in damage.
`run_ambush` adds 95% instead of 110%, which is the same damage as before out of the stronger blow.
The debt writes down 60% instead of 50 and gives 10% instead of 5, in its variations too; `debt_usury` writes 90% instead of 80.

### Blade: base 45.5, target 48.5 to 51.5 (mean 49.9, spread 1%)

| Variation | Worth | Price | What it does |
|---|---|---|---|
| `blade_wave` | 50.0 | none (another weapon) | 45 / 79 damage, the third blow always wide; its wave 48 over 14 m |
| `blade_slab` | 49.9 | none (another weapon) | one blow every 1.9 s: 86 damage within 3 m, stun 0.5 s |
| `blade_wounds` | 50.1 | none (another weapon) | 34 / 57 damage and 2 wounds a blow, 5 at most, 6.1 a second each |
| `blade_leap` | 49.5 | -10 armor | the base blows; leaps up to 7 m to whom they would not reach |
| `blade_echo` | 50.0 | none (another weapon) | 45 / 77 damage; his ghost repeats 30% of it after 0.7 s |

On a lone enemy, against 3790 of the base: wave 4070, slab 2720, wounds 4170.

### Chain: base 9, target 12.0 to 15.0 (mean 13.4, spread 4%)

| Variation | Worth | Price | What it does |
|---|---|---|---|
| `chain_net` | 13.0 | none (another weapon) | 20 damage within 3 m, all who are light are brought to him |
| `chain_hook` | 14.0 | none (another weapon) | 2 charges, holds on to anything; 15 damage within 3 m where he lands |
| `chain_lash` | 13.3 | none (another weapon) | 38 damage in half a circle of 11 m; cooldown 4 s, 8 mana |
| `chain_return` | 13.7 | none (another weapon) | 10 damage, then back unhurt, 30 to all in the way |
| `chain_leech` | 13.2 | none (another weapon) | 4 damage and 1 health every 0.25 s for as long as it holds |

### Ghost run: base 12.6, target 15.6 to 18.6 (mean 16.8, spread 4%)

| Variation | Worth | Price | What it does |
|---|---|---|---|
| `run_reap` | 16.5 | -10 armor | 25 damage to whom he runs through, once a second each |
| `run_bell` | 17.2 | -10% attack speed | 35 damage within 5 m and a stun of 0.7 s as the ghost ends |
| `run_shroud` | 17.1 | -25 health | ghost of 5 s, unseen, +40% speed |
| `run_ambush` | 16.9 | -20 mana | +95% for the blow out of the run |
| `run_rest` | 16.1 | -10% damage | 8 health a second as a ghost, 4.5 s of rest |

### Debt: base 4.7, target 7.7 to 10.7 (mean 8.5, spread 4%)

This table is of Dec 29, 2026, before the debt and the Levy were parted, and is not counted again: the debt is worth 7.2 now
and the Levy 5.9.

| Variation | Worth | Price | What it does |
|---|---|---|---|
| `debt_eye` | 8.2 | no healing | all of what he took, up to 14 a blow added to its damage |
| `debt_pledge` | 8.6 | -14% move speed | back 6%, and as much barrier, 30 at most |
| `debt_respite` | 8.7 | -25 health | a deadly blow leaves 25% health, once in 90 s |
| `debt_collector` | 8.7 | -10% attack speed | 6 s; a kill gives the whole debt back |
| `debt_anger` | 8.2 | -4 armor | up to +50% attack speed at a debt of 30 |

### Duel: base 9, target 12.0 to 15.0 (mean 13.3, spread 2%)

| Variation | Worth | Price | What it does |
|---|---|---|---|
| `duel_pit` | 13.2 | none (another weapon) | 6 s, 7 m: all around are dragged in and kept, 90 damage each |
| `duel_verdict` | 13.6 | none (another weapon) | 6 s: +50% damage to the bound one, 250 if it outlives the time, and then no win |
| `duel_hands` | 13.2 | none (another weapon) | nobody is kept out; 14 damage every 0.5 s and a slow to all on it |
| `duel_tourney` | 13.0 | none (another weapon) | 7 s; after a win it is ready at once and its mana is back |
| `duel_vassal` | 13.5 | none (another weapon) | the beaten one serves 20 s, two at most |

A win brings each of them the same prize as the base duel.

## For the author

- **Hot swap shield** stays 1.2 units over its base, under the 3 asked, and the swap's spread is 44%: the ruler counts a
  barrier up to 4 units and it is there already. Numbers cannot close this; it needs a second thing to give.
- **Hoard of life** (`hoard_life`): the health it gives has no end. A level of it is worth little in one minute and much
  over a planet.
- **Standing still** carries `tide_still`, `grip_ambush` and `lev_anchor`. If players hold it far more or less than 40%
  of the time, these three move together.
- **Levels the ruler cannot see**: `ghost_weight` (its stun already holds over 3 s a minute) and `slide_shield` (barrier
  at its cap) keep one level so that they can be taken.
- **Lower prices**: `sprint_rush` and `jump_glide` give up 4 armor instead of 10 and 12, because what they give is small.
- **Damage of movement** is the least certain figure: at 11 dashes a minute the dash variations were worth twice their
  target, and their blasts went down three to six times. If in play the dash is used far less, they are now weak.
- **Proc**: `spear_sentry`, `spear_storm`, `spear_orbit`, `beam_anchor` and others got a new chance multiplier so that a
  hero stays at 45 to 90 hits x `proc` a minute.
- **Guns and mana**: the ruler counts no mana, but the guns' mana pays for the rail, the mortar and the ultimate.
  `guns_drone` brings none and `guns_shotgun` 34 a minute on one enemy, against 144 of the guns. In play these two
  starve the other turrets; a feed on the drones' darts and a larger one on the shotgun would close it.
- **Reach from the air**: `beam_orbit` (now 5.5 m, was 13) and `lev_wings` find enemies as her fire does: flat, with
  their size, 16 m up and down. To give a lone enemy its 60% inside the average, the orbit cuts only the 4 nearest and
  `beam_scatter` is a narrow fan of 12 m.
- **Tall bosses**: `beam_scatter` and `guns_flame` test the point of a body level with the aim, with its thickness, and
  hit everybody in the jet (they looked at 24 before). The picture of `beam_orbit` is drawn at her height only; not
  changed.
- **The field**: `field_mire` and `field_limit` still measure their 9 m from her body, so from about 9 m up they reach
  nobody on the ground; the same holds for the 10 m burst of `sea_rebirth`.
- **Toll**: the most uncertain are `debt_respite` (one death spared in 90 s has no unit of its own), `duel_vassal` (it
  is worth what the strongest one near him is worth) and `run_ambush` (counted as a blow out of every ghost run).
- **No price**: 73 variations take nothing. Of Toll four of the blade (not `blade_leap`), his chain and his duel; of the
  others 59: all five of the spear, the ghost hand, the grasp, the dash, the guns, the
  rail, the mortar, the leap, the beam, the fire and the sea, and four of the overrun (not `overrun_overload`). The
  reason is written in `star_prices.gd`: they are "another weapon, not a better one".
