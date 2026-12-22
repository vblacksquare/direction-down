# Sound list

Every sound the base game (`mods/core`) needs, with where it plays and where to look for it. Built from the
code as of 2026-12-22 and from the spec (sections 7, 9, 10, 12). Mood: dark sci-fi, the players are the
invaders; references are Perturbator / Carpenter Brut, DOOM 2016 and Ruiner.

**Priority:** P1 — named in the spec's key sounds or needed for the first playable version;
P2 — the game reads clearly without it, add after P1; P3 — content that is not in the code yet.

**Bus:** `SFX` or `Music` (see `Settings.BUSES`); `UI` sounds go to `SFX` too until a bus of their own exists.

**Var.:** how many variants to find; play them through an `AudioStreamRandomizer` with a small random pitch
(±5–10 %) so repeated sounds don't machine-gun.

## Status (2026-12-22)

A first set of 90 placeholder files is in `mods/core/sounds/`, picked from six Kenney CC0 packs (see
`mods/core/sounds/LICENSES.md` for the source and processing of each file). `mods/core/main.gd` registers
them (`api.sound`) and the game plays them through `Sfx` (docs/modding.md, Sounds).

Hooked: weapons and dash, hits and crits, hurt, deaths and revives, enemy attacks and deaths, projectile
hits, chain lightning, chests, pickups by rarity, HUD messages, pause, end of run, the local player's steps
and landings, menu buttons and sliders, the planet ambience and the crystals' hum. Registered but not played
yet (no client event for them): `ability_denied`, the barrier sounds, `freeze`, `armor_break`,
`jump_double`, `gold`, `drone_hover`, `toast`, `countdown_tick`, `ui_back`, `ui_error`.

Covered: every P1 sound (music: see section 11), plus barrier, chain arc, freeze, armor break, land, double jump,
drone hover, gold, chest denied, HUD and UI sounds, pillar hum. The planet ambience is generated noise over
a Kenney engine rumble, cross-faded to loop.

Still missing: composed end-of-run stingers (the two are short Kenney jingles for now),
burn / poison / bleed / slow / stun / lifesteal, sprint steps, jump, slide, low health, crawler move,
enemy spawn, the boss set, crate break, boss point, run start, difficulty up, fauna calls, steam, and
separate chest sounds per tier. The creature sounds (crawler, spitter) are built from impacts and slime,
since the Kenney packs have no creatures: real creature recordings (Sonniss, Freesound) are the first
upgrade to make.

## Sources (short names used below)

| Name | Where | Licence |
|---|---|---|
| Kenney Impact | kenney.nl → Assets → *Impact Sounds* | CC0 |
| Kenney Sci-Fi | kenney.nl → *Sci-Fi Sounds* | CC0 |
| Kenney UI | kenney.nl → *Interface Sounds*, *UI Audio* | CC0 |
| Kenney Digital | kenney.nl → *Digital Audio* | CC0 |
| Sonniss | sonniss.com/gameaudiogdc, every year's bundle | Sonniss licence: commercial use, no credit needed |
| FS "…" | freesound.org search, filter *License: Creative Commons 0* | CC0 (CC-BY only with a credit line; never NC) |
| sfxr | jsfxr / ChipTone, then layered and processed | own work |
| Logic | made in Logic Pro (synths, layering) | own work |

Record every file in `mods/core/sounds/LICENSES.md`: file, source, licence, author.

## 1. Player weapons and abilities

Played from the ability's `play` callback (`mods/core/main.gd`), so the owner hears it at once (prediction)
and others hear it from the `ability` client event.

| Id | When | Should sound like | Where to look | Var. | P |
|---|---|---|---|---|---|
| `pistol_shot` | `_play_pistol` | short punchy energy pistol, not a real firearm | Kenney Sci-Fi (laser), FS "sci-fi pistol", Sonniss weapons | 4 | P1 |
| `knife_swing` | `knife_combo`, `_play_knives` | fast blade whoosh, metallic edge | Kenney Impact, FS "blade swoosh", "sword whoosh" | 4 | P1 |
| `spear_swing` | `spear_throw`, the wind-up and throw | heavier, longer whoosh than the knife | FS "staff swing", "spear whoosh" | 4 | P1 |
| `spear_hit` | the thrown spear sticks, in an enemy or the ground (`hit_sound` of the `spear` projectile) | deep, heavy blow with a little metal | Kenney Impact + a low synthesized thump | 3 | P1 |
| `bolt_cast` | `_play_bolt` (ghost hand) | ghostly charge + release, airy, cyan | FS "magic cast", "spectral whoosh"; Logic (filtered noise + synth) | 3 | P1 |
| `dash` | `dash` (windup 0.12 s, then takeoff) | thruster burst / air push | FS "jet burst", "dash whoosh"; Kenney Sci-Fi | 3 | P1 |
| `slide` | `slide`, loop while sliding | knees and boots scraping the ground | FS "slide gravel", "metal scrape" | 1 loop | P2 |
| `ability_denied` | ability on cooldown / not enough mana | dry short "nope" blip | Kenney UI, Kenney Digital | 1 | P2 |

## 2. Hits and damage

From the `dmg` client event (`World._client_event`). The spec asks for a different sound for crits.

| Id | When | Should sound like | Where to look | Var. | P |
|---|---|---|---|---|---|
| `hit` | player's attack hits an enemy | flesh/chitin impact, short | Kenney Impact, FS "flesh hit", "bullet impact body" | 5 | P1 |
| `hit_crit` | same, crit | the hit plus a bright metallic "ting" on top | FS "metal ping", layer with `hit` | 3 | P1 |
| `hit_ability` | ability / item damage (not attack) | softer, energy-like | Kenney Sci-Fi | 3 | P2 |
| `hurt` | the local player takes damage | dull thud + armour clank | Kenney Impact, FS "armor hit" | 4 | P1 |
| `low_health` | health under ~25 % | heartbeat or warning pulse, loop | FS "heartbeat", Logic | 1 loop | P2 |
| `barrier_hit` / `barrier_break` / `barrier_gain` | barrier absorbs / ends / is given | glassy energy shield | FS "energy shield", Kenney Sci-Fi | 2 each | P2 |
| `player_died` | `died` event | heavy body fall + power-down | FS "power down", Sonniss foley | 1 | P1 |
| `player_revived` | `revived` event | power-up rise | Kenney Sci-Fi, FS "power up" | 1 | P2 |

## 3. Status effects and item procs

Applied by `effects.gd` / `on_hit` in `mods/core/main.gd`. One short sound when an effect lands; loops only
for the local player, and only one at a time.

| Id | When | Should sound like | Where to look | Var. | P |
|---|---|---|---|---|---|
| `burn` | `burn` applied; `incendiary_rounds` proc | fire whoosh / ignite | FS "fire ignite", Sonniss fire | 2 | P2 |
| `poison` | `poison` applied | wet acidic hiss | FS "acid sizzle" | 2 | P2 |
| `bleed` | `bleed` applied | small wet slash | FS "blood splat" | 2 | P2 |
| `slow` | `slow` applied | low "wub", time-stretch feel | Logic, FS "slow down whoosh" | 1 | P2 |
| `freeze` | `freeze` applied | ice crackle | FS "ice crack", "freeze" | 2 | P2 |
| `stun` | `stun` applied | electric jolt + ring | FS "stun", Kenney Sci-Fi | 1 | P2 |
| `armor_break` | `armor_break` applied | metal plate cracking | FS "metal crack", Kenney Impact | 2 | P2 |
| `chain_arc` | `chain_discharger`, `arcs` event | electric zap, crackle | FS "electric zap", Kenney Sci-Fi | 3 | P2 |
| `lifesteal` | `blood_circuit` heals | very quiet soft suck; or none | FS "heal subtle" | 1 | P3 |

## 4. Movement

From the player animator / motor (`src/client/player_animator.gd`, `src/shared/player_motor.gd`).

| Id | When | Should sound like | Where to look | Var. | P |
|---|---|---|---|---|---|
| `step` | foot contact while walking | heavy boot on rock/metal | Kenney Impact (*footstep_concrete*), Sonniss foley | 6 | P1 |
| `step_sprint` | foot contact while sprinting | the step + a servo whine | layer `step` with FS "servo short" | 6 | P2 |
| `jump` / `jump_double` | jump; extra jump (`jump_implant`) | boot push; small thruster burst for the second | Kenney Impact; Kenney Sci-Fi | 2 each | P2 |
| `land` | landing | heavy thud, louder from high falls | Kenney Impact | 3 | P2 |

## 5. Enemies

Enemy sounds are 3D (`AudioStreamPlayer3D`) and need a voice limit: with 300 enemies only the nearest few may
sound at once (spec section 12: a limit on identical sounds; danger sounds always audible).

| Id | When | Should sound like | Where to look | Var. | P |
|---|---|---|---|---|---|
| `crawler_move` | crawler pack moving (one loop per swarm, not per crawler) | chitin skittering | FS "insect skitter", "crab legs" | 1 loop | P2 |
| `crawler_attack` | crawler bite | quick snap / click | FS "insect bite", "creature snap" | 3 | P1 |
| `crawler_death` | crawler killed | crunch + squish | FS "bug squish", "crunch" | 4 | P1 |
| `spitter_spit` | spitter fires `acid` | wet throaty spit | FS "spit", "creature spit" | 3 | P1 |
| `acid_splash` | `acid` lands (`pend` event) | splash + sizzle | FS "acid splash", "liquid splat" | 3 | P1 |
| `spitter_death` | spitter killed | heavier wet collapse | FS "creature death gurgle" | 2 | P1 |
| `drone_hover` | drone alive, loop | electric hum with a slight wobble | FS "drone hum", Kenney Sci-Fi, Logic | 1 loop | P2 |
| `drone_shot` | drone fires `energy_bolt` | alien energy shot, clearly different from the pistol | Kenney Sci-Fi, FS "plasma shot" | 3 | P1 |
| `bolt_impact` | `energy_bolt` hits / ends | short energy pop | Kenney Sci-Fi | 3 | P1 |
| `drone_death` | drone killed | sparks + small explosion + falling debris | FS "small explosion electric", Sonniss | 2 | P1 |
| `enemy_spawn` | director spawns enemies (out of sight) | distant rumble / chittering, quiet | FS "creature distant" | 3 | P3 |

The repo also has `golem`, `spider` and `wisp` models that aren't registered as enemies yet: they will need
their own set (move, attack, death) when they are.

## 6. Final boss (spec section 9, not in the code yet)

| Id | When | Should sound like | Where to look | P |
|---|---|---|---|---|
| `boss_stomp` | phase 1 stomp / area hit | huge low impact, camera-shake size | Sonniss impacts, FS "giant footstep" | P3 |
| `boss_warning` | before a strong attack (spec: always audible) | rising alarm / charge-up | Logic, FS "charge up" | P3 |
| `boss_summon` | phase 2 calls crawlers and drones | roar + mechanical horn | FS "monster roar", "alarm horn" | P3 |
| `boss_rage` | phase 3 starts | roar layered with machinery | Sonniss creatures | P3 |
| `boss_beam` | phase 3 energy beams, loop | heavy energy beam | FS "laser beam loop" | P3 |
| `boss_death` | boss killed | long collapse + power down | Sonniss | P3 |

## 7. World, items and economy

| Id | When | Should sound like | Where to look | Var. | P |
|---|---|---|---|---|---|
| `chest_open` | `_s_chest_opened` (one per chest tier later: white / green / red) | mechanical latch + hiss; bigger for higher tiers | FS "sci-fi crate open", "airlock" | 3 | P1 |
| `chest_denied` | interact without enough gold | dull buzz | Kenney UI | 1 | P2 |
| `pickup_white` / `_green` / `_red` / `_yellow` | `pickup` event, by item rarity (spec: one per rarity) | rising "reward" chimes, brighter and longer by rarity | Kenney Digital, Kenney UI, Logic | 1 each | P1 |
| `gold` | gold shared after a kill (`_share_gold`) | tiny coin/credit tick; throttled | Kenney Digital, Kenney UI | 3 | P2 |
| `crate_break` | barrels and crates with currency (spec 10) | wood/metal break | Kenney Impact | 3 | P3 |
| `boss_point` | activating the boss point (spec 10) | deep activation + alarm | Logic, FS "activation sci-fi" | 1 | P3 |

## 8. Run and HUD

| Id | When | Should sound like | Where to look | P |
|---|---|---|---|---|
| `run_start` | match begins | landing / drop pod impact | Sonniss, FS "drop pod" | P2 |
| `difficulty_up` | difficulty grows a level ("the planet raises the alarm") | distant siren swell | FS "distant siren", Logic | P2 |
| `toast` | `hud.toast` (messages) | soft blip | Kenney UI | P2 |
| `ally_died` | another player died (`died`) | alert tone | Kenney UI | P1 |
| `pause` / `countdown_tick` | `_s_pause`, unpause countdown | low tone; ticks | Kenney UI | P2 |
| `run_won` / `run_lost` | `_s_run_over` | short music stingers (see Music) | Logic | P1 |

## 9. Menus

Buttons in `main_menu.gd`, `settings_menu.gd`, `game_menu.gd`, `mods_menu.gd`, `stat_sheet.gd`. One set,
hooked once in `ui_theme.gd` / `ui_util.gd` rather than per button.

| Id | When | Where to look | P |
|---|---|---|---|
| `ui_hover` | mouse over a button | Kenney UI | P2 |
| `ui_click` | button pressed | Kenney UI | P1 |
| `ui_back` | close / back | Kenney UI | P2 |
| `ui_slider` | slider step (volume preview) | Kenney UI | P2 |
| `ui_error` | error dialog, failed connect / mod download | Kenney UI | P2 |

## 10. Ambience

| Id | What | Where to look | P |
|---|---|---|---|
| `amb_planet` | base loop: wind over rock, low alien drone | Sonniss ambiences, FS "alien planet ambience" | P1 |
| `amb_fauna` | random distant creature calls, one-shots | FS "distant creature call" | P2 |
| `amb_pillar` | hum near the glowing pillars (`level.gd` `_glow_pillar`), 3D | Logic, FS "electric hum" | P2 |
| `amb_steam` | steam vents, if steam ends up on the level (`steam.gdshader`) | FS "steam hiss loop" | P3 |

## 11. Music (spec section 12)

Dark synthwave crossed with industrial, adaptive in layers. The files in `mods/core/sounds/music/` are
composed and synthesized by `tools/music/compose.py` (standard library plus ffmpeg's Vorbis encoder; the
same files on every run). **Nobody has listened to them yet**: they are checked only by measurement, with
`python3 tools/music/measure.py` (peak and RMS levels, the loop seam, lengths, spectrum per file).

| Id | Track | File | Tempo, length | Heard |
|---|---|---|---|---|
| `music_menu` | `menu` | `menu.ogg` | 96 bpm, 30 s | main menu |
| `music_layer_atmo` | `run` | `run_atmo.ogg` | 120 bpm, 32 s | always in a run: pads, drone, wind |
| `music_layer_rhythm` | `run` | `run_rhythm.ogg` | 120 bpm, 32 s | intensity ≥ 0.12: bass, arpeggio, soft kick |
| `music_layer_synth` | `run` | `run_synth.ogg` | 120 bpm, 32 s | intensity ≥ 0.4: heavy chords and the motif |
| `music_layer_perc` | `run` | `run_perc.ogg` | 120 bpm, 32 s | intensity ≥ 0.65: industrial percussion |
| `music_boss` | `boss` | `boss.ogg` | 150 bpm, 25.6 s | while a boss fights |

The stingers `run_won` / `run_lost` are sounds (section 8), not music tracks.

**Player** (`src/autoload/music.gd`, client only): the layers of a track play through
`AudioStreamSynchronized`, and menu, run and boss are clips of one `AudioStreamInteractive` with a
four-beat cross-fade; a track starts from its beginning each time it comes in. It plays on the `Music` bus.

- **Intensity** (0..1) = `0.7 × enemies within 25 m / 30` + `0.5 × (difficulty − 1) / 3`, each part capped
  at its weight. So a few enemies bring in the rhythm, a horde brings everything, and a high difficulty
  keeps the synths on even in a quiet moment.
- A layer fades in over 2 s. It leaves only after the intensity has stayed 0.08 under its threshold for
  6 s, and then fades out over 5 s, so layers don't flicker.
- **Pause:** the music goes on, 10 dB quieter. At the end of a run it drops 12 dB under the stinger.
- **Boss:** `Music.set_boss(true)` / `Music.set_boss(false)`; it also switches off when the run ends or the
  match is left.

How mods add and replace tracks and layers: docs/modding.md, Music.

## Formats and layout

- Short effects: WAV 16-bit 44.1/48 kHz, mono for 3D sounds. Music and long loops: OGG (music: stereo
  32 kHz; `Music` turns looping on and sets the tempo, the import settings don't matter).
- Files: `mods/core/sounds/<group>/<id>_01.wav` (groups as in this list: `weapons`, `hits`, `effects`,
  `movement`, `enemies`, `boss`, `world`, `hud`, `ui`, `ambience`, `music`).
- Nothing plays on the headless server or for bots: sounds hang off client events and `play` callbacks only.

## Minimum set to start with (P1, about 30 files)

Pistol, knife, spear, bolt, dash; hit, crit, hurt, player death; step; crawler attack/death, spitter
spit/acid splash/death, drone shot/bolt impact/death; chest open; four rarity pickups; ally died; UI click;
planet ambience; two stingers. Kenney Impact + Sci-Fi + UI and one
Sonniss bundle cover most of it.
