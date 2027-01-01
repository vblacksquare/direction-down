# Direction Down

Cooperative 3D roguelike shooter (Godot 4.8, GDScript). Authoritative headless server, clients send input
and draw; everything in the game — including the base content — is loaded as a mod.

## Run

Godot binary on macOS: `/Applications/Godot.app/Contents/MacOS/Godot` (below: `godot`).

```bash
# Client with menu ("Играть" starts its own local server process on a free port (27100-27999), connects to it
# and opens the lobby)
godot --path .

# Dedicated server
godot --headless --path . -- --server --port=27015

# Client that connects at once
godot --path . -- --connect=127.0.0.1:27015 --name=Denis

# Test bot (no window)
godot --headless --path . -- --connect=127.0.0.1:27015 --bot
```

Other arguments (after `--`): `--seed=N` (every run of the match on that seed; without it each has its own), `--max-players=N`, `--max-enemies=N`, `--quit-after-sec=N`
(prints a `[report]` line and exits), `--start-planet=ID` (to play a planet at once: every run begins on it, on the
route or not; for a dedicated server, or for the game whose menu starts the match; `--start-planet=` alone is the
first planet), `--lang=xx` (the language for this run: `ru`, `en` or one a mod
brings), `--mods-dir=PATH`, `--test-enemy-item=ITEM_ID` (every enemy gets this item),
`--test-enemy=ID,ID` (the director spawns only these enemy types),
`--test-elite=ID` (every enemy the director buys is that elite: `fiery`, `shielded`, `fast`),
`--test-evacuation=SECONDS` (the countdown to the departure takes that long, its deadly part a third of it; the
console command `flight` goes aboard the ship at once, without boss or evacuation),
`--test-boss` or `--test-boss=HEALTH_MULT` (players appear by the boss point and the fight starts at once, in
every run; bots then fight it), `--config=PATH` (server modpack, see the modding guide), `--mods-cfg=PATH`, `--mod-set=id,id`,
`--accept-mods` (bot downloads the server's mods), `--mods-api=URL` (instead of the GitHub API),
`--menu=mods`, `--menu=settings` or `--menu=characters` (open that page of the main menu), `--menu=game` or `--menu=game-settings`
(open the in-game menu, or its settings page, on joining), `--settings=PATH` (another settings file; without it
bots and `--write-movie` recordings use the default settings and save nothing), `--profile=PATH` (another profile
file; without it bots, `--autoplay`, `--write-movie` recordings and headless runs record nothing), `--menu=stats`
(the statistics page).

Lobby and server settings: `--no-lobby` (server or menu game: joining players enter the match at once, e.g.
for `--write-movie` recordings with `--connect`; `--autoplay` and bots get ready by themselves),
`--lobby-countdown=SEC` (3), `--friendly-fire[=false]`, `--max-players=N` (8), `--max-enemies=N` (300),
`--bot-to-lobby` (test bots ask for the lobby on the end screen instead of the next run),
`--mode=story|trial`, `--difficulty=calm|normal|hard|merciless|suffering` and `--modifiers=ID,ID` (a trial only, below), `--packs-off=ID,ID` (packs of cards left out on this server for everybody; each player also switches packs off for themself in the lobby), `--intro` (client: show the opening again).

`--show-mounts`, `--show-armor`, `--show-areas=blade_edge,leg.L` (client) show the heroes' accessory points (blue: body,
orange: weapon), armour slots and particle areas, in the menu and in a match; `--test-items` shows how given items
look on them.

Tests: `tools/tests/run_all.sh` runs every headless check in `tools/tests/` in parallel (some of them:
`tools/tests/run_all.sh movement level`); `tools/tests/smoke.sh` plays a match with two bots,
`tools/tests/bench.sh` times the server with 300 enemies, and `tools/test_mod_download.sh` checks the modpack
download and join, against a local mock of GitHub. All of them run the game in a temporary `HOME`, so none reads or
writes your settings and profile. CI, releases and exports: [docs/building.md](docs/building.md).
The client that installs versions and mods from GitHub is a repository of its own:
[docs/building.md](docs/building.md#the-client).

What of the first version's spec is in, and what nobody has seen yet: [docs/v1-status.md](docs/v1-status.md).

Network testing (client): `--sim-lag=MS` adds that much round-trip time and `--sim-loss=PCT` drops that share of
packets, both only for unreliable traffic (snapshots and input; reliable messages are not affected).
`--enemy-budget=BYTES` (server, default 900) sets how much enemy data each client gets per snapshot.
`--bot-pause-at=SEC` makes a test bot pause the match; bots unpause any pause after 3 s.
`--late-join-grace=SEC` (server, default 60) is how far into a run a new player still spawns alive.
`--restart-timeout=SEC` (server, default 60) is how long the end screen waits for the players;
`--test-end-run=SEC` ends every run at that run time (`SEC:won` as a victory). Test bots ask for the next
run at once.

```bash
godot --headless --path . -- --connect=127.0.0.1:27015 --bot --perf --sim-lag=100 --sim-loss=2
```

Performance, how to measure it and what was found: [docs/performance.md](docs/performance.md). F3 in a match shows what
the game costs right now; `tools/fps.sh` records the real frame rate.

Benchmark: `--perf` prints timings every 5 s (server: enemy update, enemy bytes and real ENet traffic per client; client: FPS, enemy decode/render, prediction error);
`--bench-enemies=N` keeps exactly N enemies alive; `--invulnerable` keeps players alive;
`--revive-after=SEC` brings dead players back while someone else is still alive.
`--test-items=id:count,id` gives every joining player these items; `--no-cooldowns` and `--infinite-mana` (server and client both) drop ability cooldowns (weapon attacks and held abilities keep their rate of fire) and mana costs; `--test-effects` applies each status effect
in turn to players and nearby enemies (`--test-effects=all` also keeps every enemy burning and slowed);
`--test-barrier=AMOUNT[:physical|magical|any]` gives players (on joining) and enemies (on spawning) a
barrier for a minute.
`--autoplay` makes a normal (visible) client play like a bot, e.g. for `--write-movie` recordings;
`--test-spawn=X,Z` makes players appear at that point (e.g. past the map border, to see the fog there).
`--weather=clear|rain|storm` (client) keeps one kind of weather all the time.
`--hold=action,action` keeps input actions pressed (`--hold=stat_sheet` opens the character sheet).

```bash
godot --headless --path . -- --server --bench-enemies=300 --invulnerable --perf
godot --headless --path . -- --connect=127.0.0.1:27015 --bot
godot --path . -- --connect=127.0.0.1:27015 --perf
```

Heroes: Navij the spearman (`navij`), Hex (`hex`), a six-legged machine that runs on walls and ceilings (it walks into a wall to take hold of it, Space pushes off, Ctrl lets go; it has no sprint, slide or dash and leaps instead), and Ruda, the mage of fire and blood (`ruda`), who floats (hold Space to rise, Ctrl to sink; no sprint, slide or dash) and has spells instead of a basic attack.

Controls: WASD, mouse, Space jump, walking turns into a run by itself after a moment (Shift: at once), Ctrl crouch (land with it held to slide), Q strafe, LMB / RMB the character's weapons, R reload, E open chest, barrel or crate / take an item / wake the boss, Tab opens and closes the character sheet (you keep running, the cursor is free: point at an item, ability, stat or effect for its details; G drops one copy of the item under it; with others in the match ◀ ▶ over the stats, or the ← → keys, show their sheets, to look at only), Alt (hold) the cursor without the sheet, for the details of the abilities, passives and items on the HUD, P pause / unpause, ` console, Esc menu.
Abilities from items take Q, F, C, V, then 1–9.

Gamepad (all of it can be rebound, and the game shows the pad's buttons once the pad is used): left stick move, right
stick camera, A jump, B crouch, X open / take / wake, L3 sprint, R3 reload, RT / LT the weapons (they also place and
cancel an aimed ability), RB and Y abilities, LB (hold) the ability wheel with everything that has no button, View the
character sheet (X drops an item there, LB / RB show another player's), d-pad up pause, Start menu. Menus work with the d-pad, A, B and the bumpers.
Settings has the stick sensitivity, dead zones, swapped sticks, aim assist and rumble. So far it has only been tried
with simulated input.

A player's first run opens with a few lines over the menu (any key or button skips them; a setting turns them off), and
short hints name the key or button as each thing is first needed.

## Console

The key `` ` `` (Ё on a Russian keyboard, rebindable) opens the console anywhere in the game: Tab completes commands,
ids and players, the up and down arrows go through earlier lines, `;` separates commands, Esc closes it. `help` lists
the commands, `help give` tells how one is written, `list item` (or `enemy`, `stat`, `effect` and so on) shows the ids.
The beginning of an id or of a player's name is enough.

```
god on; nocooldowns on; infinitemana on
give armor_plate 3 all
spawn golem 5; freeze on
stat move_speed 12
fly 20
level - 42; time 600; speed 0.5
weather storm
```

`stat move_speed reset` gives a stat back to the items, `walk` ends the flight,
`weather auto` lets the weather change again.

Commands change the match on the server, so only the host of the lobby may use them. A server started with `--cheats`
takes them from everybody, except `eval` (any expression, run on the server) and `kick`. `reset` takes back every
switch; the switches also end with the match. Players die in a game started from the menu as on any server; `undying on`
keeps them alive, and so does starting the game with `-- --invulnerable`.

The commands are in `src/server/console_server_commands.gd` and `src/client/console_client_commands.gd`; mods add theirs
with `api.command` ([docs/modding.md](docs/modding.md#console-commands)).

## Loot

Chests (common, large, rare) sell an item for currency: it flies out to a random side and lies there glowing until
somebody takes it with E; some stand up on platforms and tower stairs, within
reach of the default jump. Barrels and crates are free and pay currency to the whole living team; barrels also
break when hit. From the character sheet a player can drop items for the others to take (not innate ones, nor
the starting weapons). All of it is data mods can add to ([docs/modding.md](docs/modding.md), Map objects).

## The lobby

Players who join wait in the lobby: on the left the list of players with their characters and "Готов" marks and
the address and port to give to friends, on the right a card of the lobby's settings and a card of the server's mods
(with a mark for one this game lacks). The run
starts when everyone is ready, after a 3 s countdown that a player cancels by taking the ready back; a newcomer
cancels it too. "Персонаж" opens the character selection again.

The settings begin with a card of what is played, with a picture of the place. It opens the page «Режим и карта», where
the host picks on one of two tabs and the others may look. «Сюжет» shows the chapters as cards of their places, so far
one, «Начало» on the Quiet Plains: only the difficulty is chosen for it. «Испытания» is the same run with any number of run modifiers on top (no jump, bursting
bodies, no health regeneration, ambushes at chests, melting gold, a hunting elite, one life; each says its numbers).
They are picked on a page that «Модификаторы» opens: what each does, what opens a closed one and how many are on.
The other settings are the difficulty (Затишье, Обычная, Тяжёлая, Беспощадная, each a card with what it changes), the
player limit, friendly fire (players' weapons, projectiles and chain lightning hurt other
players, through the usual damage pipeline; off by default) and the enemy limit. Only the host changes them:
the player whose game started the local server, proven by a secret the game hands to that process (an
environment variable), not by name or order of joining. A host whose game crashes is the host again: the game
keeps a record of its server in `user://local_server/` (readable by its owner only), and after a restart
"Играть" finds that server still running and joins it with the secret instead of starting a new one. With
nobody else connected the server waits 10 minutes for a game lost in a run before it exits, after which
"Играть" starts a new one.
A dedicated server has no host: it takes them from `server.cfg` and its arguments, which win:

```json
{"version": 1, "modpack": [], "settings": {"max_players": 8, "friendly_fire": false, "max_enemies": 300}}
```

`"tick_budget_ms"` (default 12; `--tick-budget=MS`, 0 turns it off) is how long a server tick may take on
average. Over it, the server eases off a level at a time: the director spawns less often and far enemies think
less often; with room again, both come back. Only the server's start sets it, not the lobby.

`"cores"` (default 0; `--cores=N`) is the most processor cores a tick may use: 0 leaves it to the server, 1 keeps it on
one. The server starts on one core and takes more by itself once its ticks grow longer than 4 ms, if a trial on the
running match shows that they help on this machine; it gives them back when the ticks are short again
([more cores](docs/performance.md#more-cores)). Without the setting it takes up to 8 and leaves one of the machine's
free; a server that a player's own game started leaves half to that game.

**Finding servers.** "Серверы" in the main menu lists the favourites (with names of your own), the servers joined
lately and those of the local network, each with its state and ping; a new one is added by address there too (a link such
as `https://10.0.0.5:27015/`, which messengers make of an address, is understood). The
list of this computer is in `user://servers.cfg` (`--servers=PATH`). A server answers the question "who is there"
on the first free UDP port of 26990–26999: its name (`"server_name"` in `"settings"`, or `--server-name=NAME`), how
many play, the mode, level, difficulty, version and mods. `"announce": false` or `--no-announce` turns that off; a
server on the internet needs these ports open as well for those who saved it to see its state (joining needs only
the game port). The client asks the local network by broadcast, and beyond it only the servers the player saved.
When joining fails the game says why and offers to try again. On a Mac that may be the system: it asks once whether the
program may use the local network, a VPN among them, and drops what the game sends until the player allows it
(`src/client/local_network.gd`).

The local server listens on every network interface, so friends in the same network connect to the address the
lobby shows (the system firewall may ask once). A host who leaves a run alone stops it at once; with others still
playing it goes on, and "Продолжить" goes back to it. It exits after 30 s with nobody connected, or after 10 minutes
if the last player of a run was lost without a goodbye (a crash, a dead connection) and may come back.

A server with nobody in the match stands still: the run clock and difficulty wait for a player. A player who
connects while a run is on goes straight into it, or watches if the run is over a minute old.

### Saving a run

The server saves the run as everybody arrives on a planet, the first one included. "Продолжить" in the main menu
shows where that run stands (stage, planet, time, difficulty, who was in it) and starts its planet over: quitting
in the middle of a planet loses what was done on it, and the pause menu says so to the host before they leave. The
save holds the seed, stage, planet, mode, difficulty, modifiers, clock, difficulty's growth, raised alarms, every
player's character, items, gold, health, mana and record of the run, what the achievements have counted, what mods
keep, and the mods with their versions. Not saved: enemies, the boss, loot on the ground, used chests and camps (the
planet starts over, with its objects where they were), cooldowns and effects (an arrival resets them), dials turned
from the console.

There is one save, `user://run_save.json`. It goes when the run ends in death or victory, so it cannot undo a lost
run. Everybody gets their own back by name, as after a lost connection; those who are missing can come later, and
somebody new is let in by the rules for late joiners. A new run replaces the save (the menu asks first; the old file
is kept once as `run_save.json.old`). A file that is broken, of another version or made with other mods is refused
with a message and left as it is.

A dedicated server goes on with its save with `--continue`, or `"continue": true` among the settings of
`server.cfg`; without it a new run is played and takes the save's place. `--run-save=PATH` names another file. A
server started with a test switch (`--test-…`, `--quit-after-sec`, `--autoplay`) saves only to a file named so.
Mode, difficulty, modifiers and friendly fire stay the saved run's; the player and enemy limits are the server's.

## Elites

As difficulty grows some enemies come as elites: bigger, tougher, outlined and glowing in their modifier's
colour, with the name shown when aimed at. Fiery ones set you alight, shielded ones raise a barrier now and
then, fast ones run and strike faster; what each does comes from an item chests never give. They pay more gold.

## The finale

In the middle of the target site (marked on the minimap) stands the boss point. Press E next to it: the
Rotten Tree wakes, a treant three golems tall. Its attacks are shown in red on the ground before they land, and all of
them fling whoever they hit far away, its own kind too (which does not hurt them):

- it sweeps an arm wide in front of it, the right one or the left;
- it brings both fists down, and a wave runs out over the ground — jump over it;
- its vines seize up to three enemies near it (or pull spiders out of the ground) and throw them at the players one by one
  — step out of the circle, or kill the thrown one in the air.

It fights the same way to its end, and killing it opens the way off the planet (below). Each attack has its own animation
(`tools/blender/treant.py`, `treant_anim.py`):

![The Rotten Tree](docs/images/boss.png)

On the Ashen Coast waits another: the Keeper of the Drowned Harbour («Бакенщик»), a beacon on a crab's shell and legs
with a chain and anchor for an arm. It fights in three phases by its health and by the planet's sea: at ebb it claws,
drags whoever stands in the anchor's lane to it and bursts water up under the players; then it calls the sea over its
arena and sends a ninth wave that only small dry circles escape; at "dead water" the lamp's beams sweep the ground, to
be jumped over, and a maelstrom drags everybody to the middle. It leaves each living player a yellow card of its own,
the Keeper's Chain.

## The weight of blows

A direct hit pushes an enemy back, a light one less than a heavy one; a heavy blow also breaks off its swing and may
lift a small body off its feet. Heavy bodies barely move, bosses, nests and beacons not at all. The dead fall the way
the blow went, or fly apart, and the last of a heavy hit is felt in the camera and in the hero's hands. "Отлетающие
тела" in the settings turns the flying bodies off.

## Pings, chat and phrases

Middle mouse (D-pad right) marks what the player looks at for everybody: an enemy, the boss, a fallen teammate, a card
on the ground, a chest with its price, a terminal, the boss point, the landing zone with its votes to fly home, or just
a spot. Pressing it on a mark says "mine", or takes one's own mark back. Holding T (D-pad left) opens the wheel of
quick phrases, read by each in their own language. Enter writes a line (`/` for a console command); the chat also
tells who joined, left, fell or was revived, took a rare card, beat a boss, cleared a camp or a planet and voted to fly
home. Anyone can be muted on one's own computer, and the server limits how often each may speak or mark.

## The journey

The ship does not end the run: it takes those in the landing zone on to the next planet. While the countdown runs,
pressing interact in the zone votes to fly home instead; if more than half of those aboard vote so, the run ends there,
won. Items and gold stay, the dead come back (unless the run has the "one life" modifier), those who joined too late
to play come in, the clock goes on and every planet is harder than the last.

Every planet begins with about a minute of calm, in which few enemies come. Then they come in waves, one about every
35 seconds, each larger than the one before.

There are two planets, taken in turn: the Quiet Plains and the Ashen Coast, a drowned harbour coast where the sea comes
back on a timer, announced first, and slows whoever stands in it, heroes and enemies alike. Terminals, chests, altars
and camps stand above the high water.

## Camps, the alarm and trade

Nests of the fauna and outposts of the natives stand about each planet: a core that calls reinforcements, guards that
wake when somebody comes near or hits them, and a locked cache that opens, with gold for the party, once all of them are
dead. When the run's difficulty has grown enough the planet raises the alarm: from then on the natives' army joins the
fauna (shield bearers, mortars, heralds that shield others, divers), on every planet after as well.

Somewhere on each planet stand two terminals of the ancients, each with three cards for sale, and an exchanger that
takes a copy of a card and gives another of the same rarity. Cards come in packs: stat cards, "Жатва"
(what happens on a hit and on a kill), "На краю" (power for taking risks), "Арсенал" (rockets, mines and shards),
"Реквием" (souls, songs and the risen dead), "Бастион" (blows put out and given back), "Реликвии" (old things with a
will of their own), the vows (each gives one thing and takes another), "Канцелярия" (stamps, files and gold: a war on
paper), "Балаган" (peels, pianos, luck and size) and "Часовая мастерская" (time: blows that come twice, a beat to strike
on). Cards are common, uncommon, epic or
legendary. Each pack has 23 or 24 of them, four legendary and five epic ones: a legendary card is rare and changes how
one plays. A chest draws the pack first, each with the same chance, then a card inside it.
In the lobby every player switches packs off for themself: what they open gives no card of those, while enemies and the
terminals carry the packs that at least one player has on. That page (`src/client/pack_picker.gd`) says how each pack
plays, how many cards of each rarity it has and which are its legendary ones, and opens the pack's cards in full.

What a player walks up to and deals with stands 2 to 3 metres tall, all of it old grey stone of the ancients. One is told
from the others across the map by its outline and by the light that burns in it (its colour is the same on the minimap),
which goes out once it is spent:

| | What it is | Its light |
| --- | --- | --- |
| Altar of blood | a headless giant on its knees, blood in its hands | dark red |
| Altar of chance | two broken spires under an arch, dead bells on chains between them | gold: one bell is still alight |
| Altar of challenge | two hooded guards, brow to brow and palm to palm | violet, kept between them |
| Terminal | a stump turned to stone, full of niches with doors and things wrapped in linen | turquoise candles |
| Exchanger | a broken ring, half dark and half pale, still water standing in it | green; the water runs out with the last use |
| Stone of the ancients | a seated hooded statue with one arm, a book in its lap | none |

All six follow one drawing, `docs/images/structures/concepts.jpg`. Five are carved by formula
(`tools/blender/build_structures.py`, its tools for stone are in `stone.py`); the altar of blood was grown from the drawing
by an image-to-3D model and made fit for the game by `tools/blender/fit_structure.py`.
They are modelled three times as large as they stand (`STRUCTURE_SCALE` in `mods/core/altars.gd`).
`tools/blender/preview_level.py --put` stands them in a level.

## What heroes wear

Seventy cards show on the hero who carries them: the ones that are a thing one can wear (a crown, a mask, a banner, rings, a
bell on the belt, boots) or that would follow him (moons, skulls, a spirit). Each has a list of places, best first
(`LOOKS` in `mods/core/worn.gd`); a card that finds all of its places taken is not shown, so a hero never turns into a heap. What
hangs swings as he runs, cloth streams, candles and censers burn, and farther than 28 m from the camera it all stands still.

The models are one library, `mods/core/models/worn.glb`, with one picture for their colours: each is sculpted over its card's
icon and painted with it, by [`tools/blender/worn`](tools/blender/worn/README.md). The sentry and the hungry moons that cards put
into the world come from there too (`mods/core/things.gd`). The places are measured on the models of Navij, Ruda and Hex by `tools/gen_mounts.gd`: run it again after changing one of them.
For mods see "Accessories" in [docs/modding.md](docs/modding.md#accessories).

## How enemies find their way

Ground enemies head straight for their player while the way is clear. When a wall, a drop they can't climb or a
platform is in the way, they follow a path field shared by the whole swarm: one search for each group of nearby
players and kind of body, not one per enemy. Spiders climb walls (and walk round very tall ones), golems and the
boss keep to gaps wide enough for them, wisps fly over. `HOME=$(mktemp -d) godot --headless --path . --script
res://tools/tests/run.gd -- res://tools/measure_reach.gd` measures how many enemies reach a player in awkward
places on real levels.

## Settings

Main menu → Settings, or Esc in a run (the run goes on meanwhile). Every key and every ability can be bound to
any key or mouse button (taking a key another action has swaps the two); mouse sensitivity and inversion, field of
view, fullscreen, vsync, frame limit, graphics quality (below), volumes (the `Master`, `Music` and `SFX` buses), damage numbers, enemy hit
flash, camera shake (when hurt and from the player's own heavy blows) and effects intensity (it thins out tracers, lightning and bursts). They are saved to
`user://settings.cfg`, a readable ConfigFile with a `version` for migrations. An ability keeps the key it got the
first time it was met.

### Graphics quality and weak PCs

Three presets; "high" is the default and the game's full look. Changing any one of their settings shows the
preset as "custom". All of them apply at once, in a run too.

| Setting | Low | Medium | High |
|---|---|---|---|
| Grass blades | 30% | 60% | 100% |
| Flowers, bushes, pebbles, debris | 35% | 70% | 100% |
| Distance of grass and small things | 50% | 75% | 100% |
| Far scenery (planet, vista) | off | on | on |
| Shadows | off | simple (one split, 63 m, half the map size) | full (two splits, 140 m) |
| Ambient occlusion, volumetric fog | off | off | on |
| Bloom | off | on | on |
| 3D render scale | 70% | 85% | 100% |
| Antialiasing (MSAA) | off | 2x | 4x |
| Ink outline round enemies | off | on | on |
| Particles | 35% | 70% | 100% |

What a preset draws round the spawn (seed 7, counted headless by `tools/tests/graphics.gd`; not a frame rate,
which nobody has measured):

| Preset | Grass patches | Other scatter | Triangles of scatter and vista | Scatter chunks | Fog volumes | Pixels |
|---|---|---|---|---|---|---|
| High | 21 310 | 3 175 | 3.13 M | 67 | 1 | 100% |
| Medium | 13 846 | 1 490 | 1.49 M | 41 | 0 | 72% |
| Low | 7 416 | 428 | 0.43 M | 20 | 0 | 49% |

**Renderer** (needs a restart): Forward+ (default) or Mobile, which is lighter and has no ambient occlusion or
volumetric fog. The choice is written to `user://override.cfg`, which Godot reads at start
(`application/config/project_settings_override`), in exported builds too. If the game does not start with it,
delete that file, or run once with `--rendering-method forward_plus`. Godot's Compatibility (OpenGL) renderer
is not offered: the game's shaders have never been run by it.

**Effects in a crowded fight** ("Убавлять эффекты в свалке", on by default): when many decorative effects are
alive, or frames take longer than 60 FPS (or your frame limit) allows, fewer and dimmer ones are shown, sinking
and recovering smoothly, down to a quarter. Danger telegraphs, area-shot rings and effects within 3 m of the
watched player are never reduced. It multiplies with "effects intensity".

## Item browser

Main menu (or Esc in a match) → Предметы: every pack with its cards by rarity, and the chosen card in full with where
it comes from (`src/client/item_browser.gd`). Every item is shown in full from the start. What characters
start with, movement skills and weapons, is the pack "Врождённые способности" with a rarity of its own
(`mods/core/innate_pack.gd`). No chest gives it. Kills give experience, and each
new level of the hero lets the player raise one of three of these in the middle of the fight (keys 1, 2, 3): its numbers
get better (damage, radius, time, cooldown) and nothing else.

A boss leaves each living player a shard of a dead star (`mods/core/dead_star.gd`, `src/game/variations.gd`). It offers
three variations of three different inborn abilities, passive or ultimate alike (each ability has five): a spear that
flies slowly and shoots, an ultimate that raises the dead. The player takes one (keys 1 to 3) in the place of the ability
it varies, or declines them all (key 4). Level and key stay.

## Profile and statistics

Main menu → Статистика shows the player's local profile: totals (runs, wins, deaths, kills, damage, time
played), best results (longest run, highest difficulty, fastest win), runs and wins per character, the items
ever found (others as silhouettes), enemies killed by type and bosses beaten. It also keeps the last chosen
name and character, which the menu starts with, and counts runs and wins by difficulty and modifier and the planets
cleared.

It is `user://profile.json`, readable JSON with a `version` for migrations (`src/client/profile.gd`). Writes go
to a temporary file that is renamed over the profile, the state before stays in `profile.json.bak`, and a file
that cannot be read is put aside as `profile.json.broken-<time>` in favour of the backup. A file from a newer
version of the game is shown and never overwritten.

The server sends every player its own record of the run every 5 s and at its end, so a run left early still
counts (up to the last record; a run left in its first 5 s does not). A run is counted once, also after leaving
and coming back to it. A player who only watched (joined too late) gets nothing.

## Achievements and unlocks

Only unlocks last between runs: there is no permanent growth of power. Main menu → Достижения (also in the pause menu)
lists what there is to earn, the progress and what each one opens; secret ones are only counted until earned. What
opens: other starting kits and colours for the three characters (in the character selection), and run modifiers (in
the lobby). The characters, their usual kits and all cards are open from the start; an achievement of a mod may still
close a card.

Unlocks belong to the player's profile. In co-op a closed card or modifier is in the match if at least one player
has it open; kits and skins are each player's own. The server does not try to prove what a client says it has earned.
The console command `unlocks open|close|reset|list` opens or closes everything for testing without touching the
profile. Definitions: `mods/core/unlocks.gd`; for mods see "Achievements and unlocks" in `docs/modding.md`.

## Journal

Main menu → Журнал (also in the pause menu) keeps what the player has come across, between runs: the creatures met,
with a few lines about each, how many were killed and what they were seen carrying; the cards (the item browser); the
planets and places visited (the stone of the ancients, the altars, camps, terminals); and the records that tell the story, 23 of them in the base game. What has not been met
is a blank line, and a whole page is walked with the keys or a gamepad.

Records are found by what happens (a first landing, a planet cleared, a boss beaten, an altar used, a fall, a
revival) and at the stone of the ancients: one stands on every level far from the landing, and each reading gives the
next record. Content: `mods/core/journal.gd`, texts in `mods/core/lang/ru.json`, the stone's model is built by
`tools/blender/build_structures.py`.

## Spectating

A dead player watches the living ones until a revival or the next run: a third-person camera behind a
teammate, the mouse turns it, LMB / RMB switch to another; the HUD shows who is watched and their health.
Movement, abilities and interaction do nothing meanwhile. The team list and the tags over teammates' heads
show health, "dead" or "watching".

A living player revives a dead one by standing next to the body and holding the interact key for 4 s: they get up
where they lay with half of their health. Letting go, or being stunned, starts it over. Near a body the key does
nothing else.

Someone new who joins more than 60 s into a run (`--late-join-grace=SEC` on the server) watches too, with no
body, until a revival or the next run; earlier joiners spawn alive, and so does the first player of a run. A player who comes
back under the same name gets their state back, alive or not.

Spectators are no targets and do not count for the director, gold sharing or the "everyone is dead" check.
The difficulty, chest prices and the boss fight count everyone taking part in the run, dead ones too (a late
joiner who only watches is not one of them), so a death does not make the run easier; difficulty never falls
during a run, unless a mod's `difficulty.compute` lowers it. Each spectator receives enemies as seen from the
player it watches.

## The end of a run

A run ends when the last living player dies (or is won). Everyone gets the end screen: the result
("Планета зачищена" or "Вы погибли"), the run time, the difficulty reached and a card per player with kills,
damage dealt and taken, deaths, items, the most useful item and who killed them. The next run starts when
every connected player has pressed "Ещё раз" or "В лобби", or after 60 s (`--restart-timeout`), so an absent
player cannot hold the server; if anyone asked for the lobby, everyone goes back there instead, and so does
a server left with nobody. "В меню" leaves the run. A run that is over can't be paused, and a player leaving it
doesn't pause the server; with nobody left the next run starts at once.

The server gathers the statistics (`src/server/run_stats.gd`) by player name, so they survive a reconnect,
and clears them with each new run.

## Pause and reconnect

Any player can pause the whole server ("Пауза" in the Esc menu, or P), and a disconnect of someone taking part in the run (alive, or dead in
it) pauses it automatically; a late joiner who only watches may come and go. Any player can unpause; the
match resumes after a 3-2-1 countdown. Everything drawn stands still meanwhile (`MatchClock` stops the engine's
time: animations, effects, grass, water). While paused the mouse only turns the camera around the hero; it swings
back to the aim as the countdown ends. There is no timeout. The timer says "Пауза" and the
Esc menu names who paused. A player who comes back under the same name during
the same run gets their items, gold, health, mana and position back. The server drops a silent client after
3–8 s.

## Layout

| Path | What |
| --- | --- |
| `src/autoload/` | `Net` (args, ENet, handshake), `Hooks` (event bus), `Content` (registry), `Mods` (loader), `Sfx` and `Music` (client audio) |
| `src/shared/` | Code used by server and client: stat calculation, player movement, mod API, content definitions |
| `src/server/` | Server-only: `BossFight` (the finale), `EnemyAttacks` (telegraphed attacks), `Spectators` (who watches instead of playing), `EnemyWorld` (enemies in packed arrays), `ProjectileWorld` (enemy and item shots), `Director` (spawns), `Combat` (damage pipeline), `Effects` (status effects), `RunStats` and `RestartVote` (end of a run) |
| `src/game/` | `World` (one match, carries the RPCs), `Lobby` (before it, its own RPCs), `Player`, `Level` |
| `src/client/` | Menu, HUD, enemy rendering (MultiMesh), effects, input bindings |
| `mods/core/` | The base game, registered as a built-in mod |
| `mods_src/` | Source of our mods, the Pawnbroker and the Claude Director (ignored by Godot, packed with `tools/pack_mod.gd`) |
| `templates/mod-template/` | Starting point of a mod repository with a release workflow |
| `tools/` | Pack builder, hook docs generator, music composer (`tools/music/`), tests, CI setup |
| `addons/` | Editor plugin used by exports |
| `docs/` | Modding guide, building and CI, level blocks, sounds |

## Network model

- Server ticks physics at 60 Hz, runs enemy AI and sends snapshots at 30 Hz.
- The owning client predicts its own movement with the same `PlayerMotor` and replays unacknowledged
  inputs when a snapshot arrives; other players and enemies are interpolated between snapshots.
- Lag compensation (`src/server/lag_compensation.gd`): the server keeps the last 300 ms of enemy positions
  and checks a player's aim rays and melee cones against what that player saw. Each input frame carries the
  enemy time on screen; the server rewinds by it plus each enemy's own update interval, within what the
  connection's round trip explains and never more than 250 ms, so above roughly 150 ms of ping, and for
  rarely updated far enemies sooner, the last part is not made up. Damage applies to the present; enemy
  attacks and projectiles are not rewound. `--no-lag-compensation` (server) turns it off; a server used with
  the clients' `--sim-lag` needs the same `--sim-lag`, or it takes their added latency for a false claim
  and cuts it. `--perf` shows `view_age_ms` and the share `view_clamped`.
- Enemies travel as byte packets under the MTU, 10 bytes per enemy (12 when off the ground, one more for an elite; otherwise y comes
  from the level height map). Each client gets its own selection (`EnemyReplicator`): near enemies in every
  snapshot, far ones a few times a second, within a byte budget, plus a bit mask of the living ones. Each packet
  decodes on its own, and the client moves every enemy from update to update at its own rate.
- On join the client sends its list of `both`-side mods; the server rejects a mismatch and answers with
  its modpack, from which the client can download what it lacks.
