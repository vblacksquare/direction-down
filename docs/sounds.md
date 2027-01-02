# Sounds

Every sound of the base game (`mods/core`): what it is, when it plays and how it is made. Mood: dark sci-fi,
the players are the invaders; references are Perturbator / Carpenter Brut, DOOM 2016 and Ruiner.

Effects are made by `tools/sounds/make_sounds.py`, the same files on every run, in two ways:

- **From recordings** (`tools/sounds/recorded.py`): weapons, hits, enemies, the boss, status effects, breaking
  things, footsteps. Real blows, bones, stone, fire and guns, with a little synthesis for weight.
- **Synthesized** (`tools/sounds/make_sounds.py`): everything with a note in it (pickups, HUD, menus), the
  loops and the ambience.

All of them were only measured, nobody has judged them by ear yet. On 2026-12-24 every recording was exchanged for one that
is in the public domain; the recipes stayed, and each sound was fitted to the loudness, length and tone of the one before.

## No squeals

A narrow tone that glides is heard as a squeal, and a cartoon or a toy laser at that. So:

- Nothing that warns or shoots sweeps a tone (no saw sirens, no sine whistles, no rising "servos"). A falling shell
  is noise resonating round it; a motor is a low rough hum under 450 Hz; a shriek is air.
- What warns is told apart by what it is made of, not by its pitch: wood, roots, chain, water, horn, electricity.
- What is big is low. Keep some of it above 300 Hz all the same, or a laptop plays silence.

Pitch changes at playback only by `pitch_random` (no sound is sped up by the game's time), so 0.08 is the most
a file can shift.

## The recordings

They are in the public domain (CC0), from two libraries named in
[LICENSES.md](../mods/core/sounds/LICENSES.md), so that the sounds may lie in a public repository, and mods may take and
change them. A new recording has to be CC0 too: a licence that only allows use inside a game does not let its sounds lie
here as files.

- `tools/sounds/recordings.tsv` lists them: name, place in the library, address, SHA-256.
- `tools/sounds/recordings.py` names the takes the recipes use: `(recording, second, semitones)`.
- `python3 tools/sounds/fetch.py` downloads what is missing, about 220 MB, into `~/Downloads/direction-down-cc0` or the
  folder `DD_SOUND_LIBRARY` names.

Without them `make_sounds.py` makes only the synthesized sounds and leaves the rest alone.

## Changing a sound

1. Edit its recipe in `recorded.py` or `make_sounds.py`: the function has the sound's name. The building blocks
   (thumps, struck metal, bubbles, crackle, throats, rooms) are in `tools/sounds/synth.py`. The third planet's are
   in `city.py`; the structures, the lift-off, the towers, the lobby and the other later cues in `cues.py`.
2. `uv run tools/sounds/make_sounds.py hit` makes only that sound again.
3. `uv run tools/sounds/measure.py` shows its loudness and balance and fails on clipping or a clicking loop.
4. A sound in `tools/sounds/levels.json` is brought to the loudness it has there, so the mix stays; for another one correct
   its `volume_db` in `mods/core/main.gd` if the loudness moved (see Mix).

A finished file works as well: put it in its place and note its source in
`mods/core/sounds/LICENSES.md`, but take the recipe out, or the next run overwrites the file.

How they are built:

- A recorded blow is cut exactly on its transient, pitched, shortened and layered with one to three others.
- A synthesized blow is a click (the first millisecond), a body (what was struck), a thump (its weight) and a tail (the
  place). The bass is trimmed and the detail lifted at the end, so small speakers get the blow too.
- Sounds with a note in them (pickups, UI) are in E minor, like the music, and are registered
  with `pitch_random` 0 to stay in tune. Everything else varies in pitch.
- What repeats often has more variants: `step` 8, `hit` 6, `pistol_shot` and `spider_death` 5.

## Mix

Every file is about equally loud; `volume_db` puts it in its place. The place is the loudness
`measure.py` reports plus `volume_db`, near LUFS:

| Level | Sounds |
|---|---|
| −9 to −12 | the boss, the end of the run, the player's death, `pickup_yellow` |
| −10 | `ship_strike`, `ship_liftoff` |
| −13 to −15 | `spear_hit`, `hit_crit`, `hurt`, golems, `wisp_death`, chests, `pickup_green`, `pickup_epic`, `pickup_red`, `ally_died` |
| −16 to −21 | weapons, `hit`, `kill`, spiders, shots, barrels, `barrier_*`, `chain_arc`, pauses |
| −22 to −28 | status effects, landings and jumps, `slide`, `low_health`, `gold`, `ui_click`, `ability_ready`, `blood_debt`, `ui_card`, the structures' voices at the structure (further off they fall away), `watch_hold` |
| −30 to −36 | `step`, `ui_hover`, `ui_slider`, the loops of the place (calls −25 to −28) |

`Settings._mix` adds three effects: a compressor on `SFX` (a horde presses itself down instead of piling
up), one on `Music` that listens to `SFX` (the music steps back a little under loud blows) and a limiter on `Master`.

Under water `WaterMuffle` puts a light low pass (2 kHz) before that limiter, over everything: while the eye is under the
surface, and for just under a second as the local player plunges in (the water seldom closes over his head).

## Weapons and abilities

`AbilityDef.sound`: the owner hears it at once (prediction), the others from the `ability` client event.

| Id | When | Sounds like | Files |
|---|---|---|---|
| `pistol_shot` | the pistol | a revolver with an energy pulse in it | 5 |
| `knife_swing` | the arm knives | a fast whoosh with a steel edge | 4 |
| `spear_swing` | the spear's wind-up and throw (`spear_throw`) | a long heavy whoosh, loudest at 0.235 s | 4 |
| `spear_charged` | a throw held back is fully charged (`WeaponDef.charged_sound`) | a struck glass fifth and voices rising out of it | 1 |
| `ghost_grasp` | the giant ghost hand falls (`grasp` event) | torn air, a deep blow 0.55 s in, a wet squeeze under voices | 1 |
| `spear_hit` | the thrown spear sticks, in an enemy or the ground (`hit_sound` of the `spear` projectile) | an axe in flesh, stone and ringing iron | 4 |
| `shotgun_shot` | the shotgun | a cannon over a low revolver, a lever 0.3 s in | 4 |
| `bow_shot` | an arrow leaves the bow | a string's snap and a short whoosh | 4 |
| `beam` | while the heat ray is held (`WeaponDef.loop_sound`, `BeamView`) | a rough low fifth with a sizzle on it | loop |
| `bolt_cast` | the ghost hand | a laser and a zap, a breath of glass and voices | 4 |
| `dash` | the strafe | a push, and a take-off 0.12 s in | 3 |
| `slide` | while sliding on the ground (`PlayerSounds`) | a wet ghostly rush | loop |
| `ruda_fire` | the mage's fire (leaves the ground 0.28 s in) | a rising hum, a thump and a roar all round | 3 |
| `ruda_spread` | fire running over her sea of blood | a wide soft whoosh, wet crackle under it | 2 |
| `ruda_beam` | while her beam of blood is held (`WeaponDef.loop_sound`) | a wet jet that swells with the two knocks of a heart | loop |
| `ruda_sea` | her ultimate (0.5 s in) | a long breath in, a wet crack and a deep thick gulp, slow bubbles and a low ring | 1 |
| `ability_denied` | a press with no mana or no charge | two dry low blips | 1 |
| `ability_ready` | an ability with a cooldown of 4 s or more has a charge again, after at least 1.5 s with none; not a primary attack or a weapon; several at once are one (`PlayerSounds`) | one small glass note over a soft knock | 1 |
| `mine_lay` | a card's charge is set on the ground (Hex's Tripwire after a leap, `seekers.gd`); `rocket_blast` is its end | a catch thrown, then three ticks, quicker each time | 2 |

Hex is steel and hydraulics (all from recordings):

| Id | When | Sounds like | Files |
|---|---|---|---|
| `hex_shot` | its twin guns | a short heavy shot, the barrel's iron, the recoil taken up | 4 |
| `hex_rail` | the rail shot | a dull electric discharge and a heavy blow | 2 |
| `hex_mortar` | the mortar | a hollow barrel thumping the shell out | 2 |
| `hex_leap` | the leap | rams letting go and a push of air | 2 |
| `hex_overrun` | the leg stomp | straining rams, a blow at 0.38 s | 1 |
| `hex_swap` | the ultimate: a heavier turret comes up | rams lift it, a dull clank as it locks, its motor waking | 1 |
| `hex_step` | each foot (`rig.step_sound`) | three dull steel toes and the weight on them | 6 |

## Hits and the player's body

`dmg` and `kill` client events; the rest is `src/client/player_sounds.gd`, which watches the local player.

| Id | When | Sounds like | Files |
|---|---|---|---|
| `hit` | the player's attack hits an enemy | an axe blow in flesh, a crunch of bone | 6 |
| `hit_crit` | the same, a crit | the same, heavier, with ringing iron | 4 |
| `kill` | the player's kill (also by fire) | a wet splatter and a heavy drop | 3 |
| `hurt` | the player takes damage | a punch and armour plates | 4 |
| `low_health` | health under 25% | a heartbeat | loop |
| `barrier_gain`, `barrier_hit`, `barrier_break` | the barrier grows, shrinks, is gone | glass and energy | 1, 3, 1 |
| `player_died`, `player_revived` | the player dies; anybody comes back, or the player appears as a run begins | a fall and a power-down; a rising chord | 1 each |
| `step`, `jump`, `jump_double`, `land` | movement | boots on gravel; a thruster for the air jump | 8, 3, 2, 4 |
| `toll_step` | each foot of Toll as it comes down, by itself for others, over `step` for who plays him | the Guardian's slam, far down | 3 |
| `water_splash` | any player falls into water (`WaterEntry`), quieter from a low drop; it covers `land` | a slap on the surface, water raining back, bubbles closing | 4 |
| `blood_debt` | Blood Debt has given back 4 health beyond what returns by itself, at most every 3 s (`PlayerSounds`) | something wet drawn back in, one low breath | 2 |

## Status effects and procs

`EffectDef.sound`: where the effect takes hold of an enemy, or without a place on the local player.

| Id | Sounds like | Files |
|---|---|---|
| `burn` | a fire catches | 2 |
| `poison` | bubbles and a hiss | 2 |
| `bleed` | a small wet slash | 2 |
| `slow` | a sinking wobble | 1 |
| `freeze` | cracking ice | 2 |
| `stun` | a jolt, ringing ears | 1 |
| `armor_break` | a plate cracks | 2 |
| `chain_arc` | stuttering lightning (`arcs` event) | 4 |

## Enemies

Positional, with few voices each: with 300 enemies only the nearest few sound at once.

| Id | When | Sounds like | Files |
|---|---|---|---|
| `spider_attack`, `spider_death` | the bite; the death | two fangs and a hiss; a shell snaps, a wet drop, a squeal | 4, 5 |
| `golem_throw`, `golem_death` | the throw; the death | stone grinding and a low strain, then the rock tears loose; he comes apart stone by stone | 3, 3 |
| `boulder_impact` | his boulder lands | a heavy burst of rock | 4 |
| `wisp_shot`, `wisp_death` | the shot; the death | its fire crackles as it gathers and leaves with a dull gulp; it is sucked in, bursts and wails | 4, 3 |
| `fireball_impact` | its fireball hits | a burst of fire | 4 |
| `army_strike`, `army_death` | a blow of the army; one of it falls | a heavy iron-shod thud; armour coming apart on the ground | 4, 5 |
| `army_block` | a shield stops a hit | a flat clang | 4 |
| `army_lob`, `army_shell_hit` | the mortar fires; its shell lands | a far cough and a soft, breathy whistle coming down; a blast and rubble | 3, 3 |
| `army_rally` | the banner pulses | two war drum blows and ringing iron | 3 |
| `army_dive` | a stinger drops | a heavy rush of air growing to the blow over the beat of its motor | 3 |
| `hopper_attack`, `hopper_death` | a hopper of the coast nips; one dies | a wet double click; a shell cracked underfoot | 4, 5 |
| `grabber_warn`, `grabber_snap`, `grabber_death` | the grabber's ring opens; it seizes; it dies | water sucked down and a creak; the lid slams; the shell splits and drains | 3, 3, 3 |
| `spitter_spit`, `spitter_splash`, `spitter_death` | a spitter lobs brine; it bursts; it dies | a wet hawk; a bladder bursting and hissing; a soft collapse | 4, 4, 3 |
| `alarm_horn` | the planet raises the alarm | three long horn calls, each higher, over drums; over the whole map | 1 |
| `boss_call` | the Rotten Tree is called: the telegraph of its arrival | a knock as of a felled trunk, old wood groaning and a drone from orbit that grows until it lands, 4.5 s | 2 |
| `boss_warning` | a blow is coming (the Tree's sweep; what a mod's boss attack names) | a dry knock of wood and a short creak | 3 |
| `treant_warn_fall` (files `treant_warn_wave_*`) | the Tree leans back to fall: to the side | two hollow knocks, then the ground rumbles | 2 |
| `treant_warn_roots` (files `treant_warn_vines_*`) | the roots are about to go after the heroes | a dry rustle and ticking of roots, growing, with no knock | 2 |
| `treant_warn_spit`, `treant_spit` | files only: the Tree spat until January 2027 | a wet gurgle climbing a straining trunk; a cough as wide as a barrel and wet lumps | 2, 3 |
| `keeper_call` | the Keeper is called | a buoy bell struck far down, the sea drawing back, iron groaning, over a growing drone | 1 |
| `guardian_call` | the Guardian is called | three strokes of a buried bell, stone grinding, chains, a growl that rises until the paving gives, 6 s | 1 |
| `guardian_warn_blow`, `_crack`, `_fall`, `_fire` | its blows are shown | chain hauled taut and a groan; stone splitting faster; a heave and the air round a thrown block; the furnace drawing breath | 3, 2, 2, 1 |
| `guardian_warn_hurl`, `guardian_hurl` | it tears a block off its back; the block leaves its hand | stone grinding on stone in jerks until it gives; heavy air and a chain dragged after the arm | 2, 3 |
| `guardian_warn_coals`, `guardian_coals` | coals are about to fly out of the furnace; each handful | three strokes of a bellows, each harder, over shifting coals; a dull gulp of flame | 2, 3 |
| `keeper_warn_blow` | its claw or anchor | a chain drawn taut and a dull clank | 3 |
| `keeper_warn_spout` | the sea will burst under the players | a gulp of water and bubbles welling up | 2 |
| `keeper_warn_wave` | the ninth wave or the maelstrom | one short low blast of the harbour's horn and shingle dragged back | 2 |
| `keeper_warn_lamp` | its beams | a heavy switch, a mains hum swelling and crackling | 1 |
| `keeper_warn_flare`, `keeper_flare` | its lamp takes aim; each flare leaves | three quick strokes of a buoy bell over a burning fuse; a short cough of powder and a hiss | 2, 3 |
| `tide_horn` | the sea is coming back (the coast) | two long low horn calls, very far off | 1 |
| `boss_roar`, `boss_slam`, `boss_death` | arrival and phases; a blow lands; its death | a throat of stone; a huge impact; a long collapse | 3, 3, 1 |
| `treant_swing`, `treant_vines` | an arm sweeps past (the Salt Colossus, the Hermit); a root breaks out of the ground | creaking wood and a wide rush of air; soil tearing, a wet stretch, wood straining | 3, 2 |
| `treant_step` | files only: the Tree walked until January 2027 | a deep thud of the ground, grit, a short creak of wood | 3 |
| `treant_creak` | it draws back to strike | old wood groaning in slow jerks over a low swell that rises to the end, 1 s | 3 |
| `treant_rumble` | the ground before it comes up | a rumble that grows for 3.6 s, stones cracking, roots tearing; ends at full strength | 2 |
| `treant_erupt` | the earth bursts open | a heavy blow, splintering wood, clods and stones raining down | 3 |
| `treant_ridge` | a ridge of earth and roots runs off | rolling, tearing bursts that grow duller and weaker, 1.5 s | 2 |
| `treant_roar`, `treant_roar_wounded` | its roar; badly hurt | breath through a hollow trunk, shuddering wood, a deep sub and splinters; wounded: higher strung, the voice catching, the trunk cracking | 3, 2 |
| `keeper_roar`, `keeper_death` | the second planet's boss arrives and changes phase; it goes down | the harbour's fog horn over groaning iron and surf; the horn running down as the sea closes | 2, 1 |
| `guardian_roar`, `guardian_death` | the third boss tears free and changes phase; it goes down | a huge growl over screeching iron and a bell; three falls with bells as its towers go | 2, 1 |
| `guardian_slam`, `guardian_burst`, `guardian_fire` | its blows land; the paving bursts; the furnace lets go | a stone hammer and a sub-boom; a blast and thrown stone; a blast of flame that holds | 3, 3, 1 |
| `guardian_bell`, `guardian_chain`, `guardian_snap` | the bells; its chains move; they give | bronze bells with a minor third; links dragged over stone; iron snapping with a bell | 3, 3, 1 |
| `keeper_swing`, `keeper_chain` | its claw sweeps; its anchor and chain (and the chain it leaves behind) | a heavy rush of water and air; iron links drawn tight | 3, 3 |
| `keeper_spout`, `keeper_surge` | the sea bursts up under a player; the ninth wave and the maelstrom break | a burst of water on rock; a breaking sea | 3, 1 |
| `keeper_lamp` | its beams strike | a lever, a crackle of current and a bell over a cold hum | 1 |

## The way off the planet

| Id | When | Sounds like | Files |
|---|---|---|---|
| `sight_part` | a part of the ship's sight unfolds over the boss point; it aims and locks on | dry catches, a heavy latch and a low note | 2 |
| `orbital_charge` | the last 3 seconds before the shot, round the departure | a low weight gathering overhead, beating faster and faster | 1 |
| `orbital_strike` | the shot that burns the sector | a crack, a blow, a column of fire | 1 |
| `evacuation_alarm` | the void fog starts, and starts to kill | two horn calls falling a fifth | 1 |
| `void_fog` | near the fog and in it | a hollow wind with faint crackles | loop |
| `ship_hum` | aboard the ship between two planets | a deep engine under the floor, air in the vents | loop |
| `hatch_open` | the hatch of the ship opens: the jump | a heavy latch, two leaves sliding apart, the air rushing out | 1 |
| `ship_strike` | everybody is aboard: one at each of the last 3 seconds, instead of `countdown_tick` | a ram coming home, the hull ringing dully, pressure let out | 2 |
| `ship_liftoff` | the ship takes off with somebody aboard | clamps let go, engines biting, the weight climbing away | 1 |

## The watchtowers of the last city

| Id | When | Sounds like | Files |
|---|---|---|---|
| `watch_bell`, `watch_sweep`, `watch_break` | a tower sees you; its light finds you; its lamp is shot out | a hand bell struck fast; a low swelling hum; glass and fittings | 1, 1, 2 |
| `watch_hold` | while the light is on the local player, louder as the tower is closer to seeing them | a rough beating buzz and the arc spitting | loop |
| `watch_lose` | the light had them a while and has lost them | a shutter drops, the lamp breathes out | 1 |
| `army_lob`, `army_shell_hit` | the shells a tower calls (the army's mortar) | see Enemies | |
| `call_city_window` | a call of the place in the last city, at most every 35 s: a light put out near by | a shutter, a latch, or a voice that stops short | 3 |

## The voices of the ancients' structures

Loops (`MapObjectDef.voice`) heard within a dozen metres, silent once the structure is used up. Each is made of
something else, so that they are told apart.

| Id | Structure | Made of |
|---|---|---|
| `voice_blood` | altar of blood | thick drops into a bowl, a slow breath of stone |
| `voice_chance` | altar of chance | a few coins shifting in a bronze bowl |
| `voice_trial` | altar of trial | two slow beats of a great drum, iron answering |
| `voice_terminal` | terminal | a mains hum under 450 Hz, relays clicking |
| `voice_exchanger` | exchanger | a wheel of stone turning over, a ratchet |
| `voice_stone` | stone of the ancients | hushed voices backwards and one note |

Their moment of use was there already (`altar_use`, `trade_use`).

## World, HUD, menus, ambience

| Id | When | Files |
|---|---|---|
| `chest_open`, `barrel_break`, `crate_break` | a chest opens, a barrel or a crate breaks (`MapObjectDef.sound`) | 3 each |
| `altar_use` | an altar takes a price (`MapObjectDef.sound`) | 2 |
| `item_drop`, `gold` | an item lands; the player's gold grows | 2, 4 |
| `pickup_white`, `_green`, `_epic`, `_red`, `_yellow` | an item is picked up: the rarer, the longer the run of notes | 1 each |
| `hud_message` (`chest_denied`) | a message for the player, such as not enough gold | 1 |
| `ally_died`, `pause`, `countdown_tick`, `run_won`, `run_lost` | the HUD's news; the ticks count down to the end of a pause | 1 each |
| `toast` | a player joins or leaves (and for mods) | 1 |
| `ui_card` | a pack or a card picked in the card pages | 2 |
| `lobby_join`, `lobby_leave`, `lobby_ready` | in the lobby: somebody comes (two notes up), goes (down), another is ready (a latch) | 1 each |
| `ui_hover`, `ui_click`, `ui_slider` | every button and slider | 1, 2, 1 |
| `ui_back`, `ui_error` | back, close and cancel buttons; a failed mod download | 1 each |
| `ui_start`, `ui_tick`, `ui_open` | a lock in, "ready" or "continue"; a second of the lobby's countdown; a page coming in | 1 each |
| `amb_pillar` | near a glowing crystal | loop |
| `amb_rain`, `amb_storm` | the weather (`WeatherDef.sound`), over `amb_planet`: rain on leaves, a downpour with howling wind (stereo, from recordings) | loop |
| `thunder` | after a stroke of lightning, later and fainter the further it is (`WeatherDef.thunder_sound`) | 4 |

## The sound of the place

Mixed by `src/client/soundscape.gd` from the layers in `mods/core/ambience.gd` (docs/modding.md, The sound of a place),
on the `Ambience` bus with its own volume slider. Recipes: `tools/sounds/ambience.py` (`amb_planet` in
`make_sounds.py`). `Level` is the file's loudness plus `volume_db`, near LUFS.

| Loop | Heard | Made of | Level |
|---|---|---|---|
| `amb_planet` | everywhere: wind, a drone on E, far groans | synthesis | −31 |
| `amb_field` | open ground | dry grass, low air | −34 |
| `amb_growth` | tall growth | gusts in leaves | −33 |
| `amb_insects` | tall growth and water, not in rain; hushes in a fight, gone late | short trills | −36 |
| `amb_water` | by water | a brook, a lapping shore | −30 |
| `amb_ruins` | among towers and ruins | wind in hollow pipes on E | −31 |
| `amb_height` | high over the ground round about; grows late | howling wind | −31 |
| `amb_border` | near the fog round the map | low beating, breath | −31 |
| `amb_underwater` | under water (with a low pass on the rest) | weight and bubbles | −28 |

Calls, three takes each, every one already "far" (dull, in a big space) and played only with a direction:

| Call | Heard | Level |
|---|---|---|
| `call_beast` | open, growth, height: a great animal's long note; gone late | −25 |
| `call_bird` | open, height, ruins: a cry from high up; gone late | −28 |
| `call_water` | by water: something surfaces; gone late | −27 |
| `call_stone` | open, ruins, height: stone groans and cracks | −26 |
| `call_collapse` | anywhere, rare: something falls far off | −25 |
| `call_metal` | ruins: old metal under load | −27 |
| `call_howl` | ruins, height, border: the wind in the towers; more late | −27 |

The weather's loops (`amb_rain`, `amb_storm`, `thunder`) are on the same bus. At the start a call comes about every
14 to 30 s, late in a run every 50 to 105 s; `tools/tests/soundscape.gd` prints a simulated 20-minute run.

## Not made yet

Sprint steps with a servo, a crawling swarm and a hovering wisp (loops that follow the nearest enemies), the
boss's beams, the start of a run, the difficulty going up, separate chest sounds per tier, lifesteal.

## Music (spec section 12)

"Cold Flame": everything grows out of one guitar idea of Denis's, three rubbing grips (F and A with E on top, E flat
against the open E, B flat under E and F) and one string pulled from E to F, "ta-ta-ta-taaa". A sampled Les Paul through
hard amplifiers, a grand piano, an 808 and drum and bass over half-time chords, cellos and a choir. The rubbing seconds
E-F and E flat-E are meant.

The files are written by `uv run tools/music/cold_flame.py`: `band.py` has his notes and how the instruments play them,
`boss.py` the fight, `cold_flame.py` the other pieces, `compose.py` the instruments and the loop, `sampler.py` plays them
from the sound library of Logic Pro (so Logic and its content must be installed to make the music again; the game does
not need them), and `effects.py` has the guitar amplifier, rooms and echo. The sound is the same on every run (the files
are not, byte for byte: the Ogg stream number is random). The script fails if a note grinds that is not his. `uv run
tools/music/measure.py` checks peak and RMS levels, the loop seam, lengths and spectrum. Give both a folder to try things
out without touching the game.

| Id | Track | File | Tempo, length | Heard |
|---|---|---|---|---|
| `music_menu` | `menu` | `menu.ogg` | 72 bpm, 80 s | main menu: his introduction alone, the grips, the move from far away, a quiet piano |
| `music_layer_atmo` | `run` | `run_atmo.ogg` | 82 bpm, 117 s | always in a run: slow picking, piano, harmonics, cellos, choir |
| `music_layer_rhythm` | `run` | `run_rhythm.ogg` | 82 bpm, 117 s | intensity ≥ 0.12: the 808 and a beat at half time |
| `music_layer_guitar` | `run` | `run_guitar.ogg` | 82 bpm, 117 s | intensity ≥ 0.4: his grips and the moaning string |
| `music_layer_perc` | `run` | `run_perc.ogg` | 82 bpm, 117 s | intensity ≥ 0.65: drum and bass, the dirty bass, the piano at full weight |
| `music_ship` | `ship` | `ship.ogg` | 66 bpm, 58 s | aboard the ship between planets: the piano alone with his move |
| `music_boss` | `boss` | `boss.ogg` | 82 bpm (drums at 164), 105 s | while a boss fights |
| `music_holder` | `holder` | `holder.ogg` | 89 bpm, 108 s | while the Holder, the last boss of the chapter, fights: the owner's second riff, "Track 2 v17", mixed outside the repository; its guitar is to be recorded anew |

The run has five parts of 8 bars: the grips, the climbing move, a slow wide middle, the move an octave up, and the way
home. A beat is a whole number of samples, so the exact tempo of the run is 81.99058 bpm: a layer of a mod stays in step
if it is at that tempo (32272 samples a beat at 44.1 kHz) and 8, 20 or 40 bars long.

The endings `run_won` / `run_lost` are sounds (HUD above), written by the same script. They are music of 14 s, so the
track is silent under them (`Music.play_ending`); they fade out if the next run starts sooner.

**Loudness**, near LUFS: the menu -16, the ship -17, the bosses -13.5 (all at `volume_db` 0); the run -20 with the atmosphere
alone (`volume_db` +2, the other layers 0), -18 with the rhythm, -14 with all four layers, which peak at -0.9 dB.

**Player** (`src/autoload/music.gd`, client only): the layers of a track play through
`AudioStreamSynchronized`, and menu, run, ship and the boss tracks are clips of one `AudioStreamInteractive` with a
four-beat cross-fade; a track starts from its beginning each time it comes in. It plays on the `Music` bus.

- **Intensity** (0..1) = `0.7 × enemies within 25 m / 30` + `0.5 × (difficulty − 1) / 3`, each part capped
  at its weight. So a few enemies bring in the rhythm, a horde brings everything, and a high difficulty
  keeps the guitars on even in a quiet moment.
- A layer fades in over 2 s. It leaves only after the intensity has stayed 0.08 under its threshold for
  6 s, and then fades out over 5 s, so layers don't flicker.
- **Pause:** the music goes on, 10 dB quieter. At the end of a run it is silent under the ending and 12 dB down after it.
- **Boss:** `Music.set_boss(true, track)` (the boss's `"music"`, `boss` by default) / `Music.set_boss(false)`; it also switches off when the run ends or the
  match is left.

How mods add and replace tracks and layers: docs/modding.md, Music.

## Formats and layout

- Effects: WAV 16-bit 44.1 kHz mono (`amb_planet` and the weather stereo); the sound of the place: OGG. Music: OGG, stereo 44.1 kHz (`Music` turns looping on
  and sets the tempo, the import settings don't matter).
- Files: `mods/core/sounds/<group>/<id>_01.wav`, loops `<id>_loop.wav`.
- Nothing plays on the headless server or for bots.
