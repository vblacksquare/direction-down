# Sound licences

Every sound here is CC0 (public domain, no credit required) or made from CC0 sounds. Sources:

- Music (`music/*.ogg`): own work, CC0. Composed and synthesized by `tools/music/compose.py` from
  oscillators and noise; no samples, downloads or borrowed melodies. Stereo 32 kHz Ogg Vorbis. The
  processing notes below (mono WAV) are not about these files.

- Kenney (www.kenney.nl), packs *Impact Sounds*, *Sci-Fi Sounds*, *Digital Audio*, *Interface Sounds*,
  *RPG Audio*, *Music Jingles*, licence CC0 1.0 (https://creativecommons.org/publicdomain/zero/1.0/).
- Generated noise and tones (ffmpeg `anoisesrc`, `aevalsrc`), own work, CC0.

All files were converted to mono 16-bit 44.1 kHz WAV, trailing silence trimmed and peak-normalised.
"Processing" names anything beyond that (pitch shift, echo, trim, mix of two sounds).

| File | Source (pack/file) | Processing |
|---|---|---|
| `weapons/pistol_shot_01.wav` | sci-fi-sounds/laserSmall_000.ogg | — |
| `weapons/pistol_shot_02.wav` | sci-fi-sounds/laserSmall_001.ogg | — |
| `weapons/pistol_shot_03.wav` | sci-fi-sounds/laserSmall_002.ogg | — |
| `weapons/pistol_shot_04.wav` | sci-fi-sounds/laserSmall_003.ogg | — |
| `weapons/knife_swing_01.wav` | rpg-audio/knifeSlice.ogg | — |
| `weapons/knife_swing_02.wav` | rpg-audio/knifeSlice2.ogg | — |
| `weapons/spear_swing_01.wav` | noise + rpg-audio/knifeSlice.ogg | pink noise, band-pass 520 Hz, swelling to 0.235 s (the blade's hit); the slice pitched down, delayed 0.17 s; mix |
| `weapons/spear_swing_02.wav` | noise + rpg-audio/knifeSlice2.ogg | pink noise, band-pass 430 Hz, swelling to 0.235 s (the blade's hit); the slice pitched down, delayed 0.17 s; mix |
| `weapons/spear_hit_01.wav` | sine sweep 105 to 42 Hz + noise + hits/hit_01.wav + hits/hit_crit_01.wav | the two hits pitched down (asetrate 30000, 36000), mix |
| `weapons/spear_hit_02.wav` | sine sweep 92 to 42 Hz + noise + hits/hit_02.wav + hits/hit_crit_02.wav | the two hits pitched down (asetrate 30000, 36000), mix |
| `weapons/spear_hit_03.wav` | sine sweep 118 to 42 Hz + noise + hits/hit_03.wav + hits/hit_crit_03.wav | the two hits pitched down (asetrate 30000, 36000), mix |
| `weapons/bolt_cast_01.wav` | digital-audio/phaseJump1.ogg | aecho=0.8:0.5:70\|140:0.35\|0.2 |
| `weapons/bolt_cast_02.wav` | digital-audio/phaseJump2.ogg | aecho=0.8:0.5:70\|140:0.35\|0.2 |
| `weapons/bolt_cast_03.wav` | digital-audio/phaseJump4.ogg | aecho=0.8:0.5:70\|140:0.35\|0.2 |
| `weapons/dash_01.wav` | sci-fi-sounds/thrusterFire_001.ogg | atrim=0:0.35,afade=t=in:d=0.02,afade=t=out:st=0.12:d=0.23 |
| `weapons/dash_02.wav` | sci-fi-sounds/thrusterFire_003.ogg | atrim=0:0.35,afade=t=in:d=0.02,afade=t=out:st=0.12:d=0.23 |
| `weapons/ability_denied_01.wav` | interface-sounds/error_004.ogg | — |
| `hits/hit_01.wav` | impact-sounds/impactPunch_medium_000.ogg | — |
| `hits/hit_02.wav` | impact-sounds/impactPunch_medium_001.ogg | — |
| `hits/hit_03.wav` | impact-sounds/impactPunch_medium_002.ogg | — |
| `hits/hit_04.wav` | impact-sounds/impactPunch_medium_003.ogg | — |
| `hits/hit_05.wav` | impact-sounds/impactPunch_medium_004.ogg | — |
| `hits/hit_crit_01.wav` | impact-sounds/impactPunch_heavy_000.ogg + impact-sounds/impactMetal_light_000.ogg | mix |
| `hits/hit_crit_02.wav` | impact-sounds/impactPunch_heavy_001.ogg + impact-sounds/impactMetal_light_001.ogg | mix |
| `hits/hit_crit_03.wav` | impact-sounds/impactPunch_heavy_002.ogg + impact-sounds/impactMetal_light_002.ogg | mix |
| `hits/hurt_01.wav` | impact-sounds/impactPlate_medium_000.ogg | — |
| `hits/hurt_02.wav` | impact-sounds/impactPlate_medium_001.ogg | — |
| `hits/hurt_03.wav` | impact-sounds/impactPlate_medium_002.ogg | — |
| `hits/hurt_04.wav` | impact-sounds/impactPlate_medium_003.ogg | — |
| `hits/player_died_01.wav` | digital-audio/lowDown.ogg + impact-sounds/impactSoft_heavy_000.ogg | mix |
| `hits/player_revived_01.wav` | digital-audio/powerUp12.ogg | — |
| `hits/barrier_gain_01.wav` | sci-fi-sounds/forceField_000.ogg | — |
| `hits/barrier_hit_01.wav` | impact-sounds/impactGlass_light_000.ogg | — |
| `hits/barrier_hit_02.wav` | impact-sounds/impactGlass_light_001.ogg | — |
| `hits/barrier_break_01.wav` | impact-sounds/impactGlass_heavy_000.ogg | — |
| `effects/chain_arc_01.wav` | digital-audio/zap1.ogg | atrim=0:0.5,afade=t=out:st=0.3:d=0.2 |
| `effects/chain_arc_02.wav` | digital-audio/zap2.ogg | atrim=0:0.5,afade=t=out:st=0.3:d=0.2 |
| `effects/freeze_01.wav` | impact-sounds/impactGlass_medium_000.ogg | — |
| `effects/armor_break_01.wav` | impact-sounds/impactMetal_heavy_000.ogg | — |
| `movement/step_01.wav` | impact-sounds/footstep_concrete_000.ogg | — |
| `movement/step_02.wav` | impact-sounds/footstep_concrete_001.ogg | — |
| `movement/step_03.wav` | impact-sounds/footstep_concrete_002.ogg | — |
| `movement/step_04.wav` | impact-sounds/footstep_concrete_003.ogg | — |
| `movement/step_05.wav` | impact-sounds/footstep_concrete_004.ogg | — |
| `movement/land_01.wav` | impact-sounds/impactSoft_heavy_002.ogg | — |
| `movement/land_02.wav` | impact-sounds/impactSoft_heavy_003.ogg | — |
| `movement/land_03.wav` | impact-sounds/impactSoft_heavy_004.ogg | — |
| `movement/jump_double_01.wav` | sci-fi-sounds/thrusterFire_000.ogg | atrim=0:0.25,afade=t=in:d=0.01,afade=t=out:st=0.08:d=0.17 |
| `enemies/crawler_attack_01.wav` | rpg-audio/chop.ogg | — |
| `enemies/crawler_attack_02.wav` | rpg-audio/metalLatch.ogg | — |
| `enemies/crawler_attack_03.wav` | rpg-audio/chop.ogg | aresample=44100,asetrate=55125,aresample=44100 |
| `enemies/crawler_death_01.wav` | impact-sounds/impactWood_light_000.ogg + sci-fi-sounds/slime_000.ogg | mix |
| `enemies/crawler_death_02.wav` | impact-sounds/impactWood_light_001.ogg + sci-fi-sounds/slime_000.ogg | mix |
| `enemies/crawler_death_03.wav` | impact-sounds/impactWood_light_002.ogg + sci-fi-sounds/slime_000.ogg | mix |
| `enemies/spitter_spit_01.wav` | sci-fi-sounds/slime_000.ogg | aresample=44100,asetrate=30869,aresample=44100 |
| `enemies/spitter_spit_02.wav` | sci-fi-sounds/slime_000.ogg | aresample=44100,asetrate=26460,aresample=44100 |
| `enemies/acid_splash_01.wav` | impact-sounds/impactSoft_medium_000.ogg + sci-fi-sounds/slime_000.ogg | mix |
| `enemies/acid_splash_02.wav` | impact-sounds/impactSoft_medium_001.ogg + sci-fi-sounds/slime_000.ogg | mix |
| `enemies/acid_splash_03.wav` | impact-sounds/impactSoft_medium_002.ogg + sci-fi-sounds/slime_000.ogg | mix |
| `enemies/spitter_death_01.wav` | impact-sounds/impactSoft_heavy_001.ogg + sci-fi-sounds/slime_000.ogg | mix |
| `enemies/drone_shot_01.wav` | sci-fi-sounds/laserLarge_000.ogg | — |
| `enemies/drone_shot_02.wav` | sci-fi-sounds/laserLarge_001.ogg | — |
| `enemies/drone_shot_03.wav` | sci-fi-sounds/laserLarge_003.ogg | — |
| `enemies/bolt_impact_01.wav` | digital-audio/phaserDown1.ogg | — |
| `enemies/bolt_impact_02.wav` | digital-audio/phaserDown2.ogg | — |
| `enemies/bolt_impact_03.wav` | digital-audio/phaserDown3.ogg | — |
| `enemies/drone_death_01.wav` | sci-fi-sounds/explosionCrunch_000.ogg | — |
| `enemies/drone_death_02.wav` | sci-fi-sounds/explosionCrunch_002.ogg | — |
| `enemies/drone_hover_loop.wav` | sci-fi-sounds/spaceEngineSmall_000.ogg | loop |
| `world/chest_open_01.wav` | sci-fi-sounds/doorOpen_000.ogg + rpg-audio/metalLatch.ogg | mix |
| `world/chest_open_02.wav` | sci-fi-sounds/doorOpen_001.ogg + rpg-audio/metalLatch.ogg | mix |
| `world/chest_open_03.wav` | sci-fi-sounds/doorOpen_002.ogg + rpg-audio/metalLatch.ogg | mix |
| `world/chest_denied_01.wav` | interface-sounds/error_002.ogg | — |
| `world/pickup_white_01.wav` | interface-sounds/confirmation_001.ogg | — |
| `world/pickup_green_01.wav` | digital-audio/powerUp7.ogg | — |
| `world/pickup_red_01.wav` | digital-audio/powerUp1.ogg | — |
| `world/pickup_yellow_01.wav` | digital-audio/powerUp3.ogg | — |
| `world/gold_01.wav` | rpg-audio/handleCoins2.ogg | — |
| `world/gold_02.wav` | rpg-audio/handleCoins.ogg | atrim=0:0.4,afade=t=out:st=0.25:d=0.15 |
| `hud/ally_died_01.wav` | digital-audio/lowThreeTone.ogg | — |
| `hud/toast_01.wav` | interface-sounds/pluck_001.ogg | — |
| `hud/countdown_tick_01.wav` | interface-sounds/tick_001.ogg | — |
| `hud/pause_01.wav` | interface-sounds/bong_001.ogg | — |
| `hud/run_won_01.wav` | music-jingles/jingles_HIT10.ogg | — |
| `hud/run_lost_01.wav` | music-jingles/jingles_HIT09.ogg | — |
| `ui/ui_hover_01.wav` | interface-sounds/tick_002.ogg | — |
| `ui/ui_click_01.wav` | interface-sounds/click_001.ogg | — |
| `ui/ui_click_02.wav` | interface-sounds/click_002.ogg | — |
| `ui/ui_back_01.wav` | interface-sounds/back_001.ogg | — |
| `ui/ui_slider_01.wav` | interface-sounds/tick_004.ogg | — |
| `ui/ui_error_01.wav` | interface-sounds/error_001.ogg | — |
| `ambience/amb_pillar_loop.wav` | sci-fi-sounds/spaceEngineSmall_003.ogg | loop |
| `ambience/amb_planet_loop.wav` | generated brown noise + sci-fi-sounds/spaceEngineLow_002.ogg | loop |
| `boss/boss_warning_01.wav` | generated by `tools/sounds/boss_sounds.py` (ours) | — |
| `boss/boss_roar_01.wav` | generated by `tools/sounds/boss_sounds.py` (ours) | — |
| `boss/boss_slam_01.wav` | generated by `tools/sounds/boss_sounds.py` (ours) | — |
