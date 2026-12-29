# First version against the spec

Checked on 2026-12-22 on `fix/v1-spec-audit` (the merged `feature/v1-integration` plus the client fixes of the
audit), by reading the code and running headless tests. Section numbers are the spec's.

Updated on 2026-12-23 on `integration/night-december-23`: the branches of that night's first and second round are
merged into it (not into `main`), with the rows below changed and [what goes beyond the spec](#beyond-the-spec) listed
at the end. All of it was checked headless only.

Updated on 2026-12-24, when `integration/night-december-24` was merged into `main`: the last rows of
[what goes beyond the spec](#beyond-the-spec) and those marked with that night's names below. Frames of the running game
were looked at without a window; nobody has played or heard it.

Status: **done**, **partly**, **missing**, **changed** (differs on purpose: a later decision in the code).

**†** after a status: added by the fifteen merged branches or by this audit and only checked headless, so
**nobody has seen or heard it in a window**. The audit itself opened no window: looks, sound, feel and client FPS
are unverified for everything here.

`t/x` means `tools/tests/x.gd`.

## 3. Game loop

| Requirement | Status | Proof |
|---|---|---|
| Explore, collect, activate the boss point, kill the boss, win | done † | `t/boss`, `t/loot` |
| All players dead means defeat | done | `t/run_rules` |
| Difficulty grows with time; items, events and mods add to it through a hook | done | `World._compute_difficulty`, `difficulty.compute` |
| Finales given by content and mods; architecture allows looping levels | done † | `finale.start` hook (`t/boss`); the story goes from planet to planet and round again (`journey.gd`, `t/journey`, `t/journey_net`) |
| Only unlocks persist between runs | done † | achievements open starting kits, colours and run modifiers (`mods/core/unlocks.gd`, `t/unlocks`, `t/unlocks_net`); the profile also keeps statistics and the journal |

## 4. Scope of the first version

| Requirement | Status | Proof |
|---|---|---|
| One level with a finale: combat, enemies, items, difficulty over time, boss | done † | `t/boss`, `tools/tests/smoke.sh`; there are three planets now |
| Death and revival | done † | death, spectating; a teammate revives by holding the interact key at the body (`src/server/revival.gd`, `t/revive`) |
| Co-op: dedicated server plus clients | done | `smoke.sh`, `t/lobby_net` |
| `mods/`, hooks, load order, base game as a built-in mod | done | `src/autoload/mods.gd`, `t/modding` |
| One example mod adding an item | done | `tools/tests/mods/example_shock`, `tools/test_mod_download.sh` |
| Simple or free graphics, minimal sound | done † | `mods/core/models`, `mods/core/sounds`, `t/sounds` |
| 1 character with two attacks and a dash | changed | spearman (default) and Hex, `mods/core/main.gd` |
| 3 enemy types: melee, ranged, flying | done | spider, golem, wisp; `t/enemies` |
| 1 boss, 10 stacking items, 1 map with a finale | done † | the Rotten Tree, then the way off the planet (`src/server/evacuation.gd`, `t/evacuation`); the 15 cards of the base pack (9 more are archived), 106 more in seven others; each planet has a boss of its own |
| Not doing: PvP, consoles, payments, open world, HTML5, crafting | done | export presets: Windows, Linux, macOS, Linux server |

## 5. World and story

| Requirement | Status | Proof |
|---|---|---|
| Sci-fi setting, players are the invaders | done | item lore in `mods/core/lang/ru.json` |
| Fauna first, the natives' army as difficulty grows | done | four army enemies (`mods/core/army.gd`) join when the alarm goes up at difficulty 2.2 (`AlarmDef`); not yet seen in play |
| Short intro | done † | three lines over the menu's stage before a player's first run, skippable, a setting (`intro_screen.gd`, `t/intro`) |
| Lore in item and enemy descriptions | done † | items and enemies have their lines (`t/journal`) |
| Unlockable records | done † | 23 records, found by deeds and at the stone of the ancients (`journal.gd`, `t/journal`) |

## 6. Character

| Requirement | Status | Proof |
|---|---|---|
| Cyborg with pistol and knives as the starting character | changed | the spearman starts, Hex (a six-legged machine) and the mage (she flies) are the other choices; the cyborg (now shotgun and heat ray) and the archer are in the code but not offered (`"selectable": false`) |
| Knife kills restore mana | done | `_on_enemy_killed`, `KNIFE_KILL_MANA`; no character starts with the knives any more |
| Sprint, dash, slide and extra jumps only from items | changed | sprint, slide, dash and jump are innate (`skill_*` items; Hex has neither sprint, slide nor dash, it leaps; the mage has none of them either, she flies); levels, earned by kills, raise their numbers; a shard of a dead star from a boss turns one of them into another of its five variations; walking turns into a run by itself after 0.7 s |

## 7. Combat and movement

| Requirement | Status | Proof |
|---|---|---|
| Free aim over the shoulder | done | `src/game/player.gd`, `t/pause_camera` |
| Gamepad aim assist | done † | slows and pulls near enemies, strength in settings, 0 off; `aim_assist.gd`, `t/gamepad`; feel not judged on a real pad |
| Health, mana, regen, armor, magic resist, evasion, barriers, 3 damage types, lifesteal; mods add stats | done | `t/stats`, `api.stat` |
| Crit chance without a cap (double crits), crit multiplier | done | `src/server/combat.gd`, `t/stats` |
| Burn, poison, bleed, slow, freeze, stun, armor break; stacking; mods add effects | done | `mods/core/main.gd`, `t/stats` |
| Bosses and elites resist control, not damage over time | done † | `control_resist`, `t/elites`, `t/boss` |
| Friendly fire as a server setting, off by default | done † | `t/lobby` |
| Damage numbers, white flash, hit and crit sounds, camera shake, each switchable | done | `src/client/settings.gd`, `src/client/fx.gd`, `t/settings` |

## 8. Items and economy

| Requirement | Status | Proof |
|---|---|---|
| Rarities as data; mods add their own | done | `api.rarity` |
| Linear stacking, caps on defensive stats | done | `t/stats` |
| Abilities come from items, any number, each bound to any key | done | `t/abilities`, `t/settings` |
| Items only from chests; enemies drop only currency | done † | `t/loot` |
| One currency, split between living players; prices grow with difficulty | done † | `World._share_gold`, `MapObjects.cost_of`, `t/loot` |
| Opener gets the item; it can be dropped and taken by an ally | done † | `t/loot`, `t/screens` |
| The first ten items | changed † | replaced by the base pack, 14 stat cards and 9 archived ones: `mods/core/base_pack.gd`, `t/base_pack` |
| No yellow items in the first version | changed † | yellow items belong to elites and the boss |

## 9. Enemies and bosses

| Requirement | Status | Proof |
|---|---|---|
| Crawler, spitter, guard drone | changed | spider, golem, wisp |
| Enemies use the same items as players, mod items included; more over time | done † | `director.gd` `_roll_items`, `t/elites` |
| Elites: modifiers that are items | done † | fiery, shielded, fast; `mods/core/elites.gd`, `t/elites` |
| Adaptive limit: swarms with one path and boids, AI level of detail, load shedding | done † | swarming kinds near each other have one mind: one aim, one path question, one decision, boids and a cheap step (`swarm_mind.gd`, `t/swarm_mind`); shared path fields (`t/swarm_paths`), far enemies think less, `LoadControl` puts more under one mind before it cuts spawns; bodies are not merged into one tougher body ([why](performance.md#swarm-minds)) |
| 300+ enemies on mid hardware, limit in server settings | partly † | default 300, `--max-enemies`; `tools/tests/bench.sh` times the server only |
| Director: points over time, spawns out of sight | done † | `director.gd`; a calm minute on every planet, then growing waves (`spawn_waves.gd`, `t/spawn_waves`); spawns 25-40 m from a player, preferring points outside every view cone or behind cover (`spawn_sight.gd`, `t/spawn_sight`); when 12 tries find none it spawns in sight |
| Boss with 3 phases: melee and areas, waves, beams below 30% | done † | `mods/core/boss.gd`, `t/boss`, `t/boss_model` |

## 10. Levels

| Requirement | Status | Proof |
|---|---|---|
| One generated map from handmade pieces; mods add pieces and rules | done † | `t/level_pieces`, `t/level_seeds`, `docs/level-blocks.md`; a planet has pieces of its own (`t/planets`) |
| About 5 minutes on foot from edge to edge | changed | 410 m, under 2 minutes (`map_blocks` 41) |
| Passable with the default jump | done † | `t/level`, `src/game/reachability.gd`; the coast too (`t/ashen_coast`), also with no jump at all (`t/run_options`) |
| Boss point activation wins the run | done † | `t/boss` |
| 3 chest kinds, barrels, crates, secret chests up high | done † | `t/loot` |
| Shrines and altars | done † | three altars (`mods/core/altars.gd`, `t/altars`) |

## 11. Graphics

| Requirement | Status | Proof |
|---|---|---|
| Low-poly with neon; colours by meaning, red for danger | done † | `palette.gd`; needs eyes |
| Volumetric fog, bloom, emissive light | done † | `level.gd`, `t/graphics`, `t/level_visuals`; shaders only compiled (`t/shaders`) |
| Item effects visible (burn, lightning, aura) | done † | tints, flames on burning bodies (`flames.gd`, `t/flames`), chain arcs, elite glow |
| Effects thin out in chaos; intensity slider | done † | `effect_load.gd`, `t/graphics` |
| Simple animations | done † | `t/anim_states`, `t/boss_model` |
| Items shown on the character | changed | not in the first version |

## 12. Sound and music

| Requirement | Status | Proof |
|---|---|---|
| Adaptive layers (Cold Flame: guitars, piano, drum and bass) growing with difficulty and nearby enemies | done † | `src/autoload/music.gd`, `t/music`; composed by script, played on sampled instruments |
| Separate boss track | done † | `music_boss`, `t/music` |
| Pistol, knife, hit, crit, death, pickup per rarity, chest, hurt, boss warning | done † | `t/sounds`; made from recordings and by script, levels checked by numbers, never heard in the game |
| Voice limit and priorities | done † | `src/autoload/sfx.gd`, `t/sounds` |
| No voice acting | done | |

The sound of the place (layers by surroundings, rare far calls, a volume of its own): `src/client/soundscape.gd`,
`t/soundscape`. Every registered sound is played by something (`t/sounds`).
Harmless life and small motion round the player (creatures that flee, motes, far flocks, drifting flakes, plants
that part round bodies; client only, off in the low preset): `src/client/ambient_life.gd`, `t/ambient_life`.

## 13. Interface

| Requirement | Status | Proof |
|---|---|---|
| Health with barrier and mana bottom left | done † | `hud.gd` |
| Abilities with keys and cooldowns, wrapping | changed † | bottom right, movement skills bottom centre; wraps (`t/screens`) |
| Currency bottom right, items on the right | changed † | both top left; items wrap (`t/screens`) |
| Run time and difficulty top right, boss health top centre | done † | `hud.gd`, `boss_bar.gd`, `t/boss` |
| Enemies: name, health and harmful effects overhead, one bar for three or more ordinary ones together, elites keep their own | done † | `enemy_bars.gd`, `enemy_crowds.gd` (a setting), `t/enemy_bars` |
| Allies: names and health overhead and as a list | done † | `teammate_info.gd`, `t/spectator` |
| Crosshair; hit marker, a separate one for crits | done † | `hud.gd`, `hit_marker.gd` (hit, crit, kill; a setting), `t/hit_marker` |
| Menu: play, connect, mods, settings, quit | done † | `main_menu.gd`, `t/menu`; plus statistics |
| Lobby: ready, character, host settings, server mods with missing ones marked | done † | `lobby_screen.gd`, `t/lobby`, `t/lobby_net`; the whole party stands on the stage as the heroes they chose (`lobby_party.gd`) |
| Mods menu: list, on/off, order, conflicts, open folder | done | `mods_menu.gd` |
| Pickup: name and short phrase | done † | `Hud.pickup` |
| Full description on hovering an icon (pause or Tab) | done | holding Tab frees the cursor: items, abilities, stats and effects tell everything on hover |
| End screen: result, time, difficulty, per player stats, killer with items, again / menu | done † | `run_summary_screen.gd`, `t/run_summary`; before it a short ending that any key skips (`run_ending.gd`, `t/endings`, `t/endings_net`) |
| Every key rebindable | done | `t/settings`; hints name the bound key (`t/screens`) |
| Hints for a newcomer | done † | move, abilities, chests, boss point, sheet; keys or pad buttons; remembered in the profile, a setting; `first_hints.gd`, `t/first_hints` |
| Gamepad | done † | every action and menu, rebinding, ability wheel, hints, rumble; `gamepad.gd`, `pad_nav.gd`, `t/gamepad`, `t/gamepad_menus`; only tried with simulated events |
| Accessibility | done † | interface and text size (80–150%), shapes beside colour, three colour-blind palettes, danger colour, subtitles with direction, one switch for flashes and motion, hold or switch, mono, crosshair, outlines, presets at the first start; `access.gd`, `t/accessibility`; colours, sizes and subtitle choice not judged by eye |
| Russian only, all text through translation keys; mods add languages | done † | Russian and English, chosen in the settings and switched at once; `t/translations`, `t/languages` |

## 14. Multiplayer

| Requirement | Status | Proof |
|---|---|---|
| Player limit set by the host, mods can change it | done † | `server.settings`, `t/lobby`; default 8, at most 64 |
| End screen with more than 8 players | done † | the summary holds up to 64 players and the cards scroll (`t/run_summary`) |
| Single player is a local server; server always headless and authoritative | done | `t/local_server` |
| Join by IP:port | done | `main_menu.gd`; plus a server list with favourites, recent and the local network (`server_browser.gd`, `t/server_list`) |
| Join mid-run as a spectator | changed † | joiners in the first minute play, later ones watch (`t/spectator`) |
| Dead players spectate; `player.died` and `player.revived` hooks | done † | `t/spectator`, `t/revive` |
| Anyone pauses; auto pause on disconnect; return with items; 3-2-1 | done † | `t/run_rules`, `t/pause_camera` |
| Host's game crashes: the server stays paused and the host returns | done † | `t/host_return`, `t/local_idle`; a local server left alone exits after 30 s, after 10 min if the last player of a run was lost without a goodbye |
| Difficulty from the number of players | done † | `t/run_rules` |

## 15. Mods

| Requirement | Status | Proof |
|---|---|---|
| Mods add items, abilities, stats, effects, rarities, enemies, characters, bosses, pieces, objects, director rules, difficulty, finales, UI, music | done † | `mod_api.gd`, `docs/modding.md`, `t/modding`, `t/boss`, `t/music` |
| Mods add sounds, music and models from a `.pck` | done † | `t/packed_mod` (a pack made by `tools/pack_mod.gd`: `.wav`, `.ogg`, `.mp3`, level piece, scatter and scenery `.glb`, textures, files replaced by `overrides/`), `t/screens` (enemy and map object `.glb`, icons); nobody has heard or seen them |
| GDScript `.pck`, may replace any file; later mod wins | done | `src/autoload/mods.gd` |
| Modpack of GitHub releases; client downloads after confirming; full match required | done | `tools/test_mod_download.sh` (local mock, never real GitHub) |
| Client mods not checked; each mod marked server, client or both | done | `mod.json` `side` |
| Template repository with an Action building the `.pck` | done † | `templates/mod-template`; the workflow has never run on GitHub |
| Warning to install only trusted mods | done † | mods menu and download dialog (`t/screens`) |
| Docs: structure, descriptor, generated hook list, item, enemy, level piece, file replacement; one example | done | `docs/modding.md`; its examples were run once as a mod during the audit |

## 16. Technical

| Requirement | Status | Proof |
|---|---|---|
| Godot 4, GDScript; client, server and shared code apart | done | Godot 4.8, `src/client`, `src/server`, `src/shared` |
| Rust for heavy modules | missing | no Rust; GDScript with packed arrays so far |
| Forward+ with a low-end renderer | done † | Mobile and presets, `t/graphics` |
| 60 FPS on minimum hardware, 144+ on mid | missing | never measured on such hardware; GPU time only on an M5 Max (`docs/performance.md`); dynamic resolution and a preset by the machine at the first start, `t/dynamic_resolution`, `t/machine_preset` |
| Prediction, lag compensation, interpolation; playable at 200 ms | done † | `t/prediction`, `t/lag_compensation`; feel at latency untested by hand |
| Tick rate 30, configurable on a dedicated server | changed | physics 60 Hz, enemies and snapshots 30 Hz, fixed (`net_const.gd`) |
| Profile and settings as versioned readable files; server config file | done † | `t/profile`, `t/settings`, `server.cfg` |
| Monorepo, CI on push: lint, tests, headless server with 2 bots | partly † | `.github/workflows/ci.yml`; own test runner, on GitHub only by hand for now; lint does not block |
| Tag: client builds for 3 platforms and a Linux server in Releases | partly † | `release.yml`, never run |
| CI benchmark with 300 enemies, failing on FPS or tick time | partly † | `bench.sh` checks the server tick; no FPS |

## Beyond the spec

Merged on 2026-12-23. All † (headless only), and no balance of any of it has been judged by a player.

| What | Proof |
|---|---|
| The Ashen Coast, a second planet: its own pieces, scatter, weather odds, a tide that comes and goes by the run's clock and slows who stands in it, its own sound and life | `planet_ashen_coast.gd`, `t/ashen_coast`, `t/planets` |
| The last city, a third planet where the natives still live: terraces, stairs, canals and bridges, windows that go dark as the run goes on, watchtowers whose beams draw shells or a patrol, the army from the first minute | `planet_native_city.gd`, `city_plan.gd`, `city_watch.gd`, `city_lights.gd`, `t/native_city` |
| The journey: the ship takes the party on to the next planet, or home with the run won if most of those aboard vote for it; items and gold stay, the fallen come back (not under "one life"), every stage is harder, a raised alarm stays up | `journey.gd`, `t/journey`, `t/journey_net` |
| Four difficulties and seven run modifiers, chosen in the lobby, runs and wins by each counted in the profile | `run_options.gd`, `t/run_options` |
| The natives' army: four units with shields, mortars, auras and dives, and the planet's alarm that wakes them | `army.gd`, `alarms.gd`, `t/native_army` |
| Nests and outposts: a core, guards, reinforcements and a locked cache | `camps.gd`, `t/camps` |
| The coast's own fauna: a swarm that is quick in water, one that lies buried under the tide and seizes, one that climbs and lobs brine; a nest of theirs; which creatures live on a planet is data | `coast_fauna.gd`, `src/shared/fauna.gd`, `t/coast_fauna` |
| A terminal that sells cards and an exchanger that swaps them | `trade.gd`, `t/trade`, `t/trade_net` |
| The Guardian of the Planet, the last city's own boss: an old beast chained under the great square for so long that the city grew over it; three phases (on the chain, the alarm, the furnace) that change its body, beams that slabs of the paving shield from, a theme of its own and a yellow card it leaves | `guardian.gd`, `guardian_fx.gd`, `t/guardian`, `t/guardian_model` |
| The Keeper of the Drowned Harbour, the coast's own boss: three phases on the planet's tide, and a yellow card it leaves | `keeper.gd`, `t/keeper`, `t/keeper_model` |
| Weight of blows: pushes, heavy blows that break a swing off or lift a body, deaths that fall or fly apart | `impact.gd`, `t/combat_feel`, `t/heavy_blows`, `t/enemy_deaths` |
| Achievements with what they open, and a journal of creatures, cards, places and records | `unlocks.gd`, `journal.gd`, `t/unlocks`, `t/journal` |
| Marks, quick phrases, typed chat, and a list of servers with what answers in the local network | `pings.gd`, `chat.gd`, `announcer.gd`, `t/pings`, `t/chat`, `t/server_list` |
| Two card packs, harvest and brink (15 and 16 cards), and triggers items act by | `harvest_pack.gd`, `brink_pack.gd`, `item_triggers.gd`, `t/effect_packs` |
| Four more card packs, 60 cards: arsenal, requiem, bastion, relics; what they send flies after its target on the client from one event | `arsenal_pack.gd`, `requiem_pack.gd`, `bastion_pack.gd`, `relics_pack.gd`, `seekers.gd`, `t/new_packs`, `t/pack_cards` |
| Every pack that chests give has at least 15 cards, the vows too | `vows_pack.gd`, `t/effect_packs` |
| Every pack has 23 or 24 cards (since the epic rarity: four legendary and five epic ones, once seven legendary), and the lobby's pack page says how each plays, what it holds and which its legendary ones are; the icons of the 64 new cards are plain signs until painted ones are made | `card_kit.gd`, `card_looks.gd`, `pack_picker.gd`, `t/bigger_packs`, `t/pack_choice` |
| Saving a run on each arrival and going on with it: "Продолжить" in the menu, `--continue` for a dedicated server, one save that goes when the run ends | `run_save.gd`, `run_keeper.gd`, `t/run_save`, `t/run_save_net` |
| Hex, a playable six-legged machine that runs on walls and ceilings, with legs moved by code and four weapons of its own | `hex.gd`, `surface_walk.gd`, `walker_rig.gd`, `t/surface_walk`, `t/hex_kit`, `t/walker_rig` |
| The mage of fire and blood, a playable character who flies and has spells instead of a basic attack: fire round her, a held beam of blood paid for with mana, defilement, and a sea of blood where one fire lights all; flight is a stat any item can give | `ruda.gd`, `ruda_fx.gd`, `player_motor.gd`, `t/ruda_kit`, `t/prediction` |
| Deeper mods: currencies, goals, screens, damage types, settings and held keys of a mod's own, a catalogue of published mods, a new-mod script, a checker and hot reload | `docs/modding.md`, `t/mod_gaps`, `t/mod_tools`, `t/mod_catalogue` |
| Mods without closed doors (mod API 1.18): sides of combatants with minions, charm and factions, entities of a mod's own, walls, doors and roofs during a run, moving platforms and vehicles, several boss fights, teams, stats from effects, ability and item gates, looks and models of anything, the camera, cutscenes, the lobby's options, patches of definitions and of the game's methods, data kept on the server, tools and a tutorial for authors without the sources | `docs/modding.md`, `docs/modding-tutorial.md`, `tools/tests/mods`, `t/sides`, `t/entities`, `t/runtime_solids`, `t/platforms`, `t/boss_fights`, `t/mod_builds`, `t/mod_looks`, `t/mod_camera`, `t/mod_scenes`, `t/mod_patches`, `t/method_patches`, `t/mod_assets`, `t/mod_tooling` |
| Mods tried by three big ones and made calm to live with (mod API 1.21): a broken mod is named and the game goes on, a start that hung or crashed is followed by one without mods, F3 and `modcost` show what each mod costs, fuller API stubs, weather on command | `mod_start.gd`, `mod_profiler.gd`, `t/mod_broken`, `t/mod_cost` |
| Enemies with a life of their own: they come into the world with an animation, keep out of each other, climb spires and hunt a player up a wall; a few have moods, a pack surrounds and comes in waves, and forty or more after one player are a horde that just runs, simulated coarsely enough for thousands; the Rotten Tree is a towering, erupting boss; players and Hex stand on enemies, Hex on teammates too | `enemy_appear.gd`, `enemy_hunt.gd`, `enemy_tactics.gd`, `enemy_world.gd`, `teammate_hold.gd`, `treant_fx.gd`, `docs/performance.md`, `t/enemy_appear`, `t/enemy_overlap`, `t/enemy_hunting`, `t/enemy_tactics`, `t/horde`, `t/stand_on_enemies`, `t/climb_teammates`, `t/treant` |
| A dedicated server takes more cores of its machine by itself while its ticks are long, and gives them back; the enemies' decisions stay on one, their movement does not | `server_cores.gd`, `enemy_mover.gd`, `enemy_scout.gd`, `projectile_ahead.gd`, `docs/performance.md`, `t/server_cores` |
| Cheaper journeys and networking: levels prepared off the main thread, compressed packets, other players sent less often, an overlay with the numbers | `docs/performance.md`, `level_prep.gd`, `player_feed.gd`, `t/level_prep`, `t/player_feed` |
| The end of a run: the party aboard the ship watches the planet go out, or the camera rises from the last who fell while the enemies walk away; one line each, chosen by what happened in the run; mods add endings (`api.ending`) | `ending_def.gd`, `run_ending.gd`, `enemy_leaving.gd`, `t/endings`, `t/endings_net` |
| Three moods for each planet, taken by the level's seed: its light, sky, fog, ground tint and weather odds; mods add their own (`api.planet_mood`) | `planet_moods.gd`, `planet_mood_def.gd`, `t/planet_moods` |
| The Guardian sleeps under the great square as a hump with belfries and wakes as the same body | `guardian.gd`, `boss_view.gd`, `t/guardian_sleep` |
| One client for the game: it gets versions and mods from GitHub releases, downloads only what changed between two builds, starts the game and says what went wrong; the repository's address is still empty | the repository `direction-down-client`, [building.md](building.md#the-client) |
| Nothing is built or read on the main thread at its first sight: bosses, the mage, the ship and the loading screen keep their frames short | `match_prep.gd`, `effect_warmup.gd`, `docs/performance.md`, `tools/tests/first_times.sh`, `t/boss_no_reads` |
| Bots that play a run to measure the balance, and what they found (nothing changed in the numbers yet) | `tools/playtest/`, `docs/balance.md`, `t/playtest_bot` |

### Known weak spots

- Nobody has played a whole run over several planets by hand, so how it feels is unknown. Bots have now played them with
  bosses at full health ([balance.md](balance.md), "Whole journeys"): a run is decided in its first ten minutes, groups
  of four die early and weak groups mostly on the first planet, past the third planet a hero is hardly hurt, bosses last
  seconds and gold piles up with nothing to buy. No balance number was changed: the proposals wait for the owner.
- From about 6 players the guards of all nests and outposts add up to more than the third of the enemy limit they may
  take, and every camp gets the same share of them: with 16 players a camp is about as strong as with 7. With a very
  low enemy limit some camps still wait until others are cleared, and guards who come late may appear next to players.
- How long the server stands still on a change of level: see `docs/performance.md`.
- The Keeper's numbers are placeholders: measured against the Rotten Tree by a script, never fought by a person.
- Marks, chat and the server list have only been exercised headless: how they look and how a pad reaches the chat
  line (only from the lobby) is for a player to judge.
- With its three new buttons the main menu scrolls on a window 648 pixels high.
- The mage's numbers are first guesses, some of them set by the owner after a first try. Staying 36 m up costs nothing,
  which may be too safe against enemies that only bite, but from up there her beam, 30 m long, no longer reaches the ground.
  Her looks and spells have been filmed in the running game, not judged in a long fight.
- Nobody has played Hex together with the rest: how it moves for another player (its wall is sent 10 times a
  second) is only checked by a headless test.
- The second kits of Hex and the mage and what their deeds ask (75 kills from a wall, 4 on one rail, 12 lit in
  the sea, 40 mana in a run) are first guesses that nobody has played by hand.
