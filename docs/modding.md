# Modding

A mod is a folder `res://mods/<id>/` with a `mod.json` and an entry script. The base game is the mod
`mods/core` and works exactly the same way, so it is the best example. New here? Follow
[the tutorial](modding-tutorial.md): from nothing to a packed mod.

## Contents

<!-- toc:begin -->
- [Making a mod](#making-a-mod)
- [Tools](#tools)
- [Files](#files)
  - [Other languages](#other-languages)
- [Build and install](#build-and-install)
- [Patching methods](#patching-methods)
- [In the mods menu](#in-the-mods-menu)
- [Publish your mod so that players find it](#publish-your-mod-so-that-players-find-it)
  - [Tags](#tags)
- [Publish and share with a server](#publish-and-share-with-a-server)
- [API (`api`)](#api-api)
  - [Changing and removing content](#changing-and-removing-content)
- [Stats and item texts](#stats-and-item-texts)
- [Items that act](#items-that-act)
- [Damage and barriers](#damage-and-barriers)
- [Damage types](#damage-types)
- [Currencies and prices](#currencies-and-prices)
- [Objectives](#objectives)
- [Pages and HUD parts of your own](#pages-and-hud-parts-of-your-own)
- [Camera, aim and input](#camera-aim-and-input)
  - [A camera of your own](#a-camera-of-your-own)
  - [Taking the input](#taking-the-input)
- [Scenes and dialogue](#scenes-and-dialogue)
- [Pausing from a mod](#pausing-from-a-mod)
- [The main menu](#the-main-menu)
- [End screen](#end-screen)
- [Player profile](#player-profile)
- [Enemies](#enemies)
  - [Coming into the world](#coming-into-the-world)
  - [Enemy behaviour](#enemy-behaviour)
  - [Squads and heads](#squads-and-heads)
  - [Moods and swarms](#moods-and-swarms)
  - [Swarm minds](#swarm-minds)
  - [Enemy deaths](#enemy-deaths)
  - [Who lives where](#who-lives-where)
  - [Factions, shields, auras and alarms](#factions-shields-auras-and-alarms)
- [Sides and allies](#sides-and-allies)
- [Teams](#teams)
- [Camps](#camps)
- [Level pieces](#level-pieces)
- [Projectiles](#projectiles)
  - [Hooks along the flight](#hooks-along-the-flight)
- [Status effects](#status-effects)
- [Movement](#movement)
- [Abilities](#abilities)
  - [Numbers in the tip](#numbers-in-the-tip)
  - [Levels](#levels)
  - [Variations](#variations)
  - [Aiming](#aiming)
  - [Reacting to abilities](#reacting-to-abilities)
  - [Lag compensation](#lag-compensation)
- [Weight of blows](#weight-of-blows)
- [Sounds](#sounds)
- [The sound of a place](#the-sound-of-a-place)
- [Life and small motion](#life-and-small-motion)
- [Music](#music)
- [Characters](#characters)
  - [Power](#power)
  - [Machines with legs](#machines-with-legs)
  - [Cloaks, tails and bodies that float](#cloaks-tails-and-bodies-that-float)
  - [Textured models](#textured-models)
  - [Weapon classes](#weapon-classes)
- [Accessories](#accessories)
  - [What a hero wears: `worn_view`](#what-a-hero-wears-worn_view)
  - [Places](#places)
- [Looks of your own](#looks-of-your-own)
  - [Models](#models)
  - [A node of your own: `view`](#a-node-of-your-own-view)
  - [A ready view: `api.model_view`](#a-ready-view-apimodel_view)
  - [A look on one body: `api.look` and `world.set_look`](#a-look-on-one-body-apilook-and-worldset_look)
  - [The level: `level.dressed`](#the-level-leveldressed)
  - [What is drawn over the game](#what-is-drawn-over-the-game)
- [Visual effects and hero animations](#visual-effects-and-hero-animations)
  - [Effects](#effects)
  - [Animations](#animations)
- [Map objects](#map-objects)
  - [Altars](#altars)
  - [Trade](#trade)
- [Builds](#builds)
  - [Stats without items](#stats-without-items)
  - [Whether an ability may be used, and its price](#whether-an-ability-may-be-used-and-its-price)
  - [Forms](#forms)
  - [What a player may take](#what-a-player-may-take)
  - [Healing, mana and the last word on damage](#healing-mana-and-the-last-word-on-damage)
- [Building during a run](#building-during-a-run)
  - [Roofs](#roofs)
  - [A vault](#a-vault)
  - [Things to use with the interact key](#things-to-use-with-the-interact-key)
  - [Map objects and items during a run](#map-objects-and-items-during-a-run)
- [Moving platforms and vehicles](#moving-platforms-and-vehicles)
- [Entities](#entities)
- [Passing items](#passing-items)
- [Elites](#elites)
- [Bosses and finales](#bosses-and-finales)
  - [Worn down and hit hard](#worn-down-and-hit-hard)
  - [Several fights](#several-fights)
  - [Mini-bosses](#mini-bosses)
- [Enemy movement](#enemy-movement)
- [Dials](#dials)
- [Rules](#rules)
- [Game modes and levels](#game-modes-and-levels)
  - [The pace of a level](#the-pace-of-a-level)
  - [The journey](#the-journey)
  - [Options on the lobby's card](#options-on-the-lobbys-card)
- [Difficulty and run modifiers](#difficulty-and-run-modifiers)
  - [Stages of threat](#stages-of-threat)
- [Achievements and unlocks](#achievements-and-unlocks)
- [Journal](#journal)
- [Weather](#weather)
- [Planet moods](#planet-moods)
- [Marks on the ground](#marks-on-the-ground)
- [Pings](#pings)
- [Chat](#chat)
- [Hooks](#hooks)
  - [Client hooks](#client-hooks)
- [Changing the interface](#changing-the-interface)
- [State and timers of a mod](#state-and-timers-of-a-mod)
  - [Keeping it with a saved run](#keeping-it-with-a-saved-run)
- [Kept on the server](#kept-on-the-server)
- [Synced state](#synced-state)
- [Messages between server and clients](#messages-between-server-and-clients)
- [Console commands](#console-commands)
- [The intro](#the-intro)
- [The endings](#the-endings)
- [Gamepad](#gamepad)
- [Hints for a newcomer](#hints-for-a-newcomer)
- [Settings of your own](#settings-of-your-own)
- [Player settings](#player-settings)
- [Accessibility](#accessibility)
<!-- toc:end -->

## Making a mod

With the installed game alone, see [Tools](#tools); with its sources:

```bash
tools/new_mod.sh my_mod                     # a new mod from templates/mod-template, in mods_src/my_mod
godot --path . -- --mod-dev=mods_src/my_mod  # play it straight from its folder
tools/check_mod.sh mods_src/my_mod          # what is wrong with it
```

`--mod-dev=folder,folder` runs mods from their source folders, on the client and on the server it starts; such a mod is
on whatever the menu says, and stands for a packed one of the same id. In the console:

- `reload` (or `reload my_mod`) reads the folder again and runs the mod anew, here and on your server: its
  definitions are registered over the old ones, its hooks subscribed again, its texts and files read again
  (`mods.reloaded` tells the mod). A script that does not compile is not taken: the old one runs on. What a reload
  cannot do it says: something no longer registered stays, `side` and `requires` of `mod.json`, level pieces and
  scenery, and `overrides/` of what is already loaded need a restart, and what the mod built on `hud.ready` or
  `menu.ready` is rebuilt with the next match or menu. What the mod held is let go: its timers, its pause holds and
  input captures and the scenes on screen. What it put into the world (solids, enemies, looks, modifiers) and the
  values of its synced tables stay.
- `mods` lists for every mod its errors (each place once) and the problems found in it, here and on the server, and
  `modcost` what each one costs (see below).

The server answers these two for its host only (or anybody on a `--cheats` server).

**The checker** loads the mod as the game would and lists, with file, line and what was probably meant: unknown keys
of `mod.json` and fields of definitions, unknown hooks, handlers that take the wrong number of arguments, ids used
twice, names without texts, files that are not there, and scripts that don't compile. Give it the folders of the mods
yours requires after its own. The game runs the same checks as it loads mods and writes them to the log.

**Trying it with bots.** A match needs no window: start a server, then clients that play by themselves. `--bot` draws
nothing and is the cheap one; `--autoplay` plays the same way in a client that draws, to look at your mod while it
plays. Each prints a `[report]` when it leaves, and script errors go to its output:

```bash
godot --headless --path . -- --server --mod-dev=mods_src/my_mod --mode=my_mode --seed=1 --invulnerable
godot --headless --path . -- --connect=127.0.0.1 --bot --name=A --mod-dev=mods_src/my_mod --quit-after-sec=60
godot --path . -- --connect=127.0.0.1 --autoplay --character=my_hero --mod-dev=mods_src/my_mod
```

With the sources, `tools/tests/mods_net.sh <folder of mods_src> <seconds>` runs the server and two bots and fails on a
script error, and `tools/tests/claude_director.gd` shows a test of a mod on a server world, run with
`godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/claude_director.gd`.

An error in a mod's code is reported once, with the mod's name; the other mods and the game go on.

**When a mod is broken.** The game names the mod, and the file and line where there is one, in the log, on the
"Моды" page under the mod and in `mods` in the console, and goes on:

| What | What happens |
| --- | --- |
| `mod.json` or a pack that cannot be read | The mod is not there |
| The entry script is missing, does not compile or does not extend `ModBase` | The mod is not started, nor one that `requires` it |
| An error in `_mod_init` or in a hook | It is reported once; what the failing function had left to do is not done |
| A hang or a crash while the mods start | The next start of the game comes up without mods, says which one it was in and offers to switch it off |
| The game's own server never gets that far | The player is told the same, with "without mods" to go on |

The note of a start that did not finish is kept until a start gets a few frames into the game. A dedicated server
only says so and starts with its mods; `--no-mods` starts a server or a client with the base game alone. An endless
loop later, in a match, freezes the game like any program.

Two mods that change the same definition of the game are listed on the "Моды" page: the one lower in the list
wins where they meet.

**What a mod costs.** F3 shows, while it is open, the milliseconds of an average frame and tick that each mod's code
takes on your computer, and what of it takes the most. The console's `modcost` starts the same measuring, says on the
next call what was spent since, here and on the server, and `modcost off` stops it. With `--mod-cost` it runs from the
start and the `[report]` lines of a bot or a server end with it. While nobody asks, nothing is timed.

Counted: hook handlers, `api.after` and `api.every`, messages, `before_` and `after_` method patches, and the
functions you put into definitions (an ability's `use` and `tick`, an entity's `tick`, a map object's `on_use`...).
Not counted: your own nodes (`_process`, `_draw`), `around_` patches and the drawing of what you made. A hook run from
inside another counts in both.

## Tools

You need neither the sources of the game nor Godot to make a mod: the installed game is the tool (since API 1.18).
Run its program with `--headless` and one of these after `--` (on macOS the program is
`Direction Down.app/Contents/MacOS/Direction Down`, on Windows run it from a terminal):

```bash
direction-down --headless -- --new-mod=my_mod            # a new mod in mods_src/my_mod beside the game
direction-down --headless -- --new-mod=my_mod --out=~/mods_src/my_mod
direction-down --headless -- --check-mod=my_mod          # what is wrong with it; more folders: what it requires
direction-down --headless -- --pack-mod=my_mod           # my_mod/build/my_mod.pck (--out=<folder> for elsewhere)
direction-down --headless -- --make-stubs=my_mod         # the API stubs again, after an update of the game
```

Each exits with 1 when it fails or finds problems. A relative path is from the folder you run it from (on Windows,
from the game's folder: give full paths there). `--check-mod` runs
only the folders you name, none of your installed mods. With the sources, `tools/new_mod.sh` and `tools/check_mod.sh`
do the same.

**API stubs.** `--new-mod` also puts `addons/dd_api/` and a `project.godot` into the folder: open it as a project in
Godot 4.8 and the editor completes and documents `ModApi`, `ModBase`, the definitions and the
[stable members](stable-api.md) of `World` and the rest, their constants, and the singletons (`Content`, `Sfx`...). They are declarations only, written from the game's own
scripts, so they are as new as the game that wrote them. They are never packed into the mod.

## Files

```
my_mod/
  mod.json
  main.gd
  lang/ru.json, lang/en.json
  icons/          optional: <item or ability id>.svg (or .png), pack_<pack id>.svg (or .png),
                  hero_<character id>.png
```

An icon is one of two kinds:

- `.png`: a picture in its own colours on a transparent background (256×256 works well). It is shown as it is, over
  a glow in the item's rarity colour; an ability's fills its slot. Items in a pack and the abilities are drawn
  this way; the icons of one pack share a style.
- `.svg`: a white sign (`stroke="#fff"` on a 24×24 view box works best), which the HUD tints in the item's rarity
  colour or the ability's colour. It goes first when there are both.

An item or ability without an icon shows the first letters of its name instead. A pack's picture on its page in the
item browser is `icons/pack_<id>.png`; without one the page shows three of its cards. The pictures of the game's packs are
generated: simple chunky low-poly objects, matte shading, faded cold colours, light from the upper left, a
little large-scale wear, one faint glow, a transparent background. `tools/icons/cut_sheet.gd` cuts a sheet of
such items into 256x256 icons.

`mod.json`:

```json
{
	"id": "my_mod",
	"name": "My Mod",
	"version": "1.0.0",
	"author": "you",
	"api": "1.0",
	"side": "both",
	"entry": "main.gd",
	"languages": ["ru"]
}
```

- `id` must match the folder name and the pack name (`my_mod.pck`).
- `side`: `both` — gameplay content, must match exactly between server and clients;
  `server` — only the server loads it; `client` — only clients (visuals, UI), servers don't check it.

- `api`: the version of the mod API you write for, `ModApi.VERSION` of your game. The game starts a mod with the same
  first number and a second one no greater than its own; any other is refused with the reason in the log and in the
  "Моды" menu. The first number changes when something mods use changes or goes, the second when something is added.
  A mod that names none is started, with a warning.
  What the promise covers in the game's own classes (`world.*`, `Player`, `Combat`...) is listed in
  [stable-api.md](stable-api.md); the rest may change in any update.
- `requires` (optional): mods yours cannot run without, each with the versions that will do:
  `"requires": {"other_mod": "1.2.0"}`. They start before yours whatever the order in the menu; if one is missing,
  of another version, switched off or refused itself, yours is not started. A `both` mod can only require `both` mods.
- `optional` (since API 1.18): mods yours works with if they are there, `{"other_mod": ">=2"}` or `["other_mod"]`.
  They load before yours; one in a version you do not name refuses yours. Ask `api.has_mod` before you use them.
- `conflicts` (since API 1.18): mods yours cannot run beside, `{"other_mod": "<1.5"}` or `["other_mod"]`. One of the
  two is not started: a mod of one side gives way to a `both` mod, otherwise the one lower in the order does.
- `load_after` (optional): `["other_mod"]`, mods that have to come before yours if they are there.
- `save_from` (since API 1.18): the oldest version of your mod whose saved runs still load, see
  [Keeping it with a saved run](#keeping-it-with-a-saved-run).

**Versions** (since API 1.18): in `requires`, `optional` and `conflicts`, `"1.2"` means 1.2 or newer and `""` or `"*"`
any version; `">=1.2 <2.0"` lists comparisons that must all hold (`>`, `>=`, `<`, `<=`, `=`). Why a mod is not started
is said in the log, the menu and by the checker.

```gdscript
if api.has_mod("other_mod", ">=2.0"):  # runs on this side, in such a version
	api.patch("item", "other_thing", func(def: ItemDef) -> void: def.stats["armor"] = 5.0)
```
- `patches` (optional): methods of scripts your mod runs code with, see [Patching methods](#patching-methods).

The joining player gets only the mods in the server's modpack, so list there what your mod requires, too.

`main.gd` extends `ModBase` and registers everything in `_mod_init()`:

```gdscript
extends ModBase

func _mod_init() -> void:
	api.item({"id": "my_item", "rarity": "white", "stats": {"armor": 5.0}})
	api.on("damage.after", _on_damage_after)

func _on_damage_after(ctx: Dictionary) -> void:
	var world: World = ctx.world
	if world.ref_stacks(ctx.attacker, "my_item") > 0:
		pass  # do something
```

Texts are translation keys. An item `my_item` uses `ITEM_MY_ITEM_NAME`, `ITEM_MY_ITEM_DESC`,
`ITEM_MY_ITEM_LORE`, and `ITEM_MY_ITEM_SHORT`, the short phrase shown when it is picked up. The game adds
the numbers under it by itself: every stat the item raises and by how much. Numbers of its behaviour go into the phrase
as `{name}` from `values`, as in `DESC` (without a phrase and stats, the first line of the description is shown). Put them into `lang/ru.json`. Its stat bonuses describe themselves (see
[Stats and item texts](#stats-and-item-texts)), so `DESC` only explains behaviour and may be left out.

### Other languages

**A second language for your own mod:** put `lang/en.json` beside `lang/ru.json` with the same keys and write
`"languages": ["ru", "en"]`; `description` in `mod.json` may then be `{"ru": "...", "en": "..."}`.

`languages` lists the files of `lang/` your mod has. A text missing in the player's language is shown in Russian; a mod
without Russian texts shows those of its first language. The mod lower in the order wins, so a mod can also reword
the game or another mod.

The game itself speaks Russian and English. On the settings page the player picks one of these, a language a mod
brought, or "as the system": a language of the system's that somebody brings, otherwise Russian for a Russian,
Ukrainian or Belarusian system and English for the rest. `--lang=xx` after `--` overrides the setting for a run. A
change applies at once.

**Add a language to the game.** Make a mod with `"side": "client"`, `"languages": ["de"]` and `lang/de.json`, a
`{"KEY": "text"}` file with the keys of `mods/core/lang/en.json`. It must have `LANGUAGE_NAME`, the language's own name
for itself ("Deutsch"): that key puts the language on the settings page. Keys you leave out are shown in Russian.

**Translate another mod.** The same, with the keys of that mod's `lang/` files; add `"optional": ["that_mod"]` so yours
loads after it. Leave `LANGUAGE_NAME` out if the game already speaks the language: a `client` mod with `lang/en.json`
translates a Russian mod into English. A mod that only translates its own content leaves it out too.

What a translation has to keep:

- the values a text takes: `{name}`, `{0}`, `%s`, `%d` (the `%` ones in the same order, a percent sign as `%%`), tags
  and line breaks;
- the leading and trailing spaces of a text, where it has them;
- an elite's name may be `"m|f|n"` forms, chosen by the enemy's `ENEMY_<ID>_GENDER` (`m`, `f` or `n`); a language
  without grammatical gender gives one form.

[glossary-en.md](glossary-en.md) has the terms and the voice of the English. `tools/tests/translations.gd` checks the
game's own two dictionaries and names every key that lacks a text in one of them.

**Text your code writes.** A `Control` whose text is a bare key follows a change of language by itself. What you compose
(`tr()` with values) you have to write again on `NOTIFICATION_TRANSLATION_CHANGED`. The game's screens are built anew
on a change, so their hooks (`menu.ready`, `lobby.ready`, `settings.page` and the others) fire again with new boxes.

## Build and install

```bash
godot --headless --path . --script res://tools/pack_mod.gd -- mods_src/my_mod build/mods
```

Packs go into the `mods/` folder next to the game executable (`build/mods/` when running from the project).
The packer copies files as they are, and the game reads them from the pack: scripts, `lang/*.json`, icons,
sounds and music (`.wav`, `.ogg`, `.mp3`), `.glb` models (enemies, map objects, level pieces, scatter, far
scenery) and level textures (`.png`, `.jpg`, `.webp`). No Godot project or import is needed to make a mod.
Godot's import does not run on these files, so what it would have done does not happen: `.import` files are not
read, models get no levels of detail and no handling of node name suffixes such as `-col`, and textures are
not compressed in video memory (they do get mipmaps). Each file is read once, when the game first needs it.

**Files of a mod are ordinary resources** (since API 1.18). `load()` and `preload()` read the pictures (`.png`, `.jpg`,
`.webp`, `.svg`), fonts (`.ttf`, `.otf`, `.woff`, `.woff2`), models (`.glb`, `.gltf`, as a `PackedScene`) and sounds
(`.wav`, `.ogg`, `.mp3`) of a pack and of a `--mod-dev` folder, and so do the scenes (`.tscn`) and resources (`.tres`)
that name them:

```gdscript
const ICON := preload("art/icon.png")                       # beside the script
var panel: PackedScene = load(api.mod.dir.path_join("ui/panel.tscn"))
```

In a scene saved by the editor with your mod's folder as its project, the packers turn `res://art/icon.png` into the
file's path in the game (`res://mods/<id>/art/icon.png`). Paths written in scripts are not touched: write them relative
to the script, or from `api.mod.dir`. Under `--mod-dev` such a scene is packed the same way.

Files under `overrides/` in the mod folder replace game files (`overrides/src/x.gd` → `res://src/x.gd`). This
works for the game's sounds, music, textures, icons and models too, except the hero's model
(`mods/core/models/player.glb`): give the characters another one instead, see [Characters](#characters).

Replacing a script is the last way to change what no definition or hook reaches; try a
[patch of one method](#patching-methods) first. Packs are mounted before the game's scripts are loaded, so every one of
them can be replaced, autoloads too, but for the few that find, mount and patch the mods (`boot.gd`, `mod_set.gd`,
`mod_info.gd`, `mod_requirements.gd`, `pck_reader.gd`, `mod_packer.gd`, `mod_source.gd`, `mod_patches.gd`,
`mod_patch_run.gd`, `mod_resource_loader.gd`). Mind the price: of two mods that replace the same script only one
works, and an update of the game may break yours. Start from the script of the very
version of the game you write for, and make the mod `both` if the server and the clients run it. If a replaced script does not
compile, a server stops with the reason, and a client starts without the mod and says so in the "Моды" menu. Pack such a mod
with the current `tools/pack_mod.gd`: an older one makes packs whose scripts an exported game ignores.

Load order and disabled mods are set in the "Моды" menu and stored in `user://mods.cfg`
(`[mods] order=[...] disabled=[...]`); `core` always loads first, the mod lower in the order wins.
Changes apply on restart. The menu warns when two enabled packs contain the same file: it reads each
pack's file table without mounting it, so no manifest is needed.

## Patching methods

A patch runs code of your mod before, after or around one method of a script of the game, and leaves the rest of the
script alone, so several mods can change the same method (since API 1.18). Name the script and your patch in `mod.json`:

```json
{"id": "my_mod", "api": "1.18", "patches": {"res://src/server/combat.gd": "patches/combat.gd"}}
```

```gdscript
# patches/combat.gd: a plain script. For a method X: before_X, after_X, around_X.
var hits := 0


# Before the method. Change args to change what it gets: Combat.deal(world, attacker, target, amount, dtype, proc, tags).
func before_deal(_self, args: Array) -> void:
	if args[1].get("kind") == "enemy":
		args[3] *= 1.5


# Around it: `next.call(args)` runs the other mods' patches and the method, and returns what it returned.
func around_deal(next: Callable, _self, args: Array) -> Dictionary:
	var out: Dictionary = next.call(args)
	if out.get("killed", false):
		hits += 1
	return out


# After it. Return something to replace the result, nothing (null) to leave it.
func after_deal(_self, _args: Array, _result: Dictionary) -> void:
	pass
```

| Patch method | |
| --- | --- |
| `before_X(self_, args)` | Every mod's, in load order |
| `around_X(next, self_, args)` | The first mod's is outermost. Its return value is the method's; without `next.call(args)` the method does not run, nor the `around_` of later mods |
| `after_X(self_, args, result)` | Every mod's, in load order, each given the result so far |

- `self_` is the object whose method runs, or for a `static func` its script. `args` holds every parameter, defaults
  filled in; `before_`, `around_` and `after_` see the same array.
- The patch script has one instance, so its variables keep values between calls. It may use `Hooks`, `Content` and the
  game's classes like any script of a mod.
- For a method that awaits, `await next.call(args)` in `around_`; `before_` and `after_` may await too. A patch of a
  method that does not await must not: the mod is refused that patch.
- A typed method (`-> int`) wants the same type back from `around_`. For `-> void` the `result` of `after_` is null.
- Only methods the script declares itself: an inherited one is patched where it is declared, and inner classes cannot
  be. A subclass that overrides the method without `super` does not run your patch.
- Any `res://` script can be patched, another mod's too (`res://mods/their_id/x.gd`), and one that a mod replaces with
  `overrides/`: the patch then goes onto the replacement. Not the few that find and mount the mods (see above).
- A patch runs in the processes that run your mod: a method only the server calls (`src/server/`) is patched by a
  `both` or `server` mod, a picture's by `both` or `client`.
- Only a patched method costs anything, and patched scripts alone are changed. `reload` does not apply a changed patch:
  restart the game.
- A patch of a script or method that is not there, with the wrong arguments or otherwise impossible, is refused as a
  whole (that script's), with the reason and the closest name, in the log, the console's `mods` and `--check-mod`; the
  mod runs without it. A patch that does not compile works like a replaced script that does not: a server stops, a
  client starts without the mod.
- Your code runs on the server's main thread. A busy server shares some sums among several cores
  (`ServerCores`); with one of the methods in `ServerCores.SHARED` patched, or its script replaced, it stays on one core
  and says so in its log. How an enemy's body moves (`_walk`, `_climb`, `_fly`, `_separation`...) is among them, in
  `EnemyMover`, and so is what a plain enemy decides, in `EnemyThinker`; neither is in `EnemyWorld` any longer. A
  behaviour, a hook or a rule costs nothing of this. The one exception to the main thread is a
  [behaviour that asks for it](#enemy-behaviour) (`behavior_apart`).
- `ModPatches.of("res://src/server/combat.gd", "deal")` lists the mods that patch a method.

The methods in [stable-api.md](stable-api.md) keep their names and arguments, so patches of them last. Any other method
may change with an update of the game; a refused patch tells you.

## In the mods menu

`mod.json` may say more about the mod (since API 1.16):

```json
"description": {"ru": "Что делает мод", "en": "What the mod does"},
"picture": "picture.png",
"tags": ["item", "burn"],
"repo": "owner/repository"
```

`description` is a text or a text per language, `picture` a `.png`, `.jpg`, `.webp` or `.svg` in the mod (shown also
while the mod is off). `repo` is where its releases are, for a pack copied by hand; a downloaded one is remembered
anyway. `tags` are the words it is found by, see [Publish your mod](#publish-your-mod-so-that-players-find-it).

The list shows each mod's tags by name, and the search field above it finds by name, author, tag and the other words of
a tag, in both languages.

The menu shows for each mod its details: description, picture, version, what it requires (also what it works with and
what it conflicts with) and what of that is missing, the game's files it replaces and, for a running one, the
definitions of other mods it replaced, changed or removed. It also:

- installs by `owner/repository` (the latest release) or `owner/repository@tag`: every `<id>.pck` the release holds;
- checks the mods installed from GitHub for a newer latest release and updates them (a running mod takes the new pack
  at the next start, as everything in this menu does);
- keeps profiles, named sets of mods with their order, exported and imported as text:

```
direction-down mod profile
name: Hard run
+ core 0.1.0
+ my_mod 1.2.0 owner/repo@v1.2.0
- other_mod 0.1.0
```

`--mods-api=URL` points the downloads elsewhere than `https://api.github.com` (mirrors, tests).

## Publish your mod so that players find it

No server holds the mods: GitHub does. A scheduled job of the client's repository (`direction-down-client`) looks for
the repositories with the topic `direction-down-mod` every 3 hours, reads their releases and writes one list, which
the client downloads and searches on the player's machine. Nothing is sent in or approved by hand.

1. **The repository** is public and made of [the template](../templates/mod-template/README.md), `mod.json` at its
   root. An `id` belongs to the repository that had it first. `core` and ids that start with `example_` are taken.
2. **The topic** `direction-down-mod` (the gear beside **About** on the repository's page). Add your tags as topics
   too: GitHub's own search then works, `topic:direction-down-mod topic:grapple`.
3. **Tags** in `mod.json`, 1 to 12 words a player looks for:

```json
"tags": ["item", "burn", "explosives"],
"description": {"ru": "Что делает мод", "en": "What the mod does"}
```

4. **A release**: `tools/release.sh` in the mod's folder (`patch`, `minor`, `major` or a version), then the two pushes
   it prints, the branch first and the tag on its own. The workflow checks that the tag is `v` and the `version` of
   `mod.json` and that the tags are well formed, then makes the release: `<id>.pck` (one pack), `mod.json`,
   `SHA256SUMS`, and as notes the section of `CHANGELOG.md` for the version, or else the commits since the last tag.
   A version with a suffix, such as `1.2.0-beta`, is a pre-release and is not listed, nor is a draft.

The list shows the name, author, description, tags and the version of the API from `mod.json`; the `picture` (a `.png`,
`.jpg` or `.webp` of at most 2 MB, taken from the repository at the tag); the notes and date of each release; the
stars and downloads GitHub counts. It also says what the pack holds, read from the text of its scripts without running
them: how many items, enemies and so on it registers, which effects and hooks it names, whether it changes what the
game has. A new mod or version is there within about 3 hours.

To take a mod out of the list, remove the topic (or make the repository private): it is gone at the next renewal.
Players who have installed it keep it.

### Tags

A tag is lowercase letters, digits and `-`, at most 35 of them. These are the game's: each has a button and a name in
both languages, and is found by other words too (`fire` finds `burn`, «крюк» finds `grapple`):

- What is in the box: `character`, `item`, `ability`, `enemy`, `boss`, `map`, `planet`, `mode`, `interface`, `look`, `sound`, `library`
- What one does with it: `movement`, `grapple`, `flight`, `dash`, `summon`, `turret`, `currency`, `trade`, `teams`, `waves`, `boss-rush`, `defense`, `transform`, `camera`, `puzzle`, `weather`, `events`, `difficulty`, `progression`, `melee`, `ranged`, `explosives`, `building`
- What it does to bodies: `burn`, `poison`, `bleed`, `slow`, `freeze`, `shock`, `stun`, `corrosion`, `armor-break`, `barrier`, `heal`, `lifesteal`, `crit`, `pull`, `knockback`, `invisibility`, `haste`, `mind-control`

Any other tag works as well and is searched as it is, only without a button; `--check-mod` says when one looks like a
misspelling of the game's, and which tags the scripts show that `mod.json` does not name.

## Publish and share with a server

Start from [`templates/mod-template/`](../templates/mod-template/README.md): pushing a tag builds
`<id>.pck` and attaches it to a GitHub release.

A server lists its modpack in `server.cfg`, next to the server executable (`build/server.cfg` when running
from the project, or `--config=PATH`):

```json
{
	"version": 1,
	"modpack": [
		{"id": "my_mod", "repo": "owner/repo@v1.0.0", "side": "both"}
	]
}
```

The same file may hold the server's settings, `"settings": {"max_players": 8, "friendly_fire": false,
"max_enemies": 300}` (the command line wins over it). A mod changes them with the `server.settings` hook, and
adds to the lobby screen with `lobby.ready`. What a server tells those who look for one (its name, players, mode,
level, mods) a mod changes with `server.announce` (since API 1.12).

Weapons of your own should hit what `world.melee_bodies(player, reach, half_angle)` and
`world.shot_ray(caster, origin, dir, range).body` return (body references): enemies, and with friendly fire on
other players. `melee_targets` and `aim_ray` see enemies only. `aim_ray` and `shot_ray` take `wide` last: metres beside an enemy that
still count as a hit. `world.chain_targets(from, reach, jumps, skip)` picks the enemies for a chain of lightning.

A mod that `server.cfg` does not name is offered too if its release is known: the mods menu and the client write down where
they got a mod (`[sources]` in `mods.cfg`), and for the rest the `repo` of `mod.json` counts, with the tag `v<version>`. So
friends of a player who pressed Play can get that player's mods. An entry of `server.cfg` goes first.

The server does not download anything itself: put the same packs into its `mods/` folder. It refuses to
start if a listed `server` or `both` mod is not loaded.

A joining client must run exactly the server's `both` mods (`id@version`). If it does not, the game lists
the repositories and, after the player confirms, downloads `<id>.pck` from the release with that tag into
the client's `mods/` folder (replacing another version of the same mod), then restarts the client and
connects again. Other `both` mods are switched off for that session only (`--mod-set`). `client` mods are
never checked. Private repositories are not supported.

## API (`api`)

| Call | Registers |
| --- | --- |
| `api.stat({...})` | Stat: `id`, `default`, `min`, `max`, `percent`, `unit`, `flag`, `group`, `headline` |
| `api.access_preset({...})` | A ready set of accessibility settings: `id`, `name_key`, `values` (setting → value), offered with the game's own (see [Accessibility](#accessibility), since API 1.16) |
| `api.rarity({...})` | Rarity: `id` (its name is `RARITY_<ID>` in `lang/ru.json`), `color`, `weight` (how often enemies get its items; chests have their own weights), `power` (since API 1.32; what one of its items is worth unless it says its own, 1 by default, see [Power](#power)), `pickup_sound`, `mark` and `blind_colors` (see [Accessibility](#accessibility)) |
| `api.pack({...})` | Pack of cards: `id`, `weight` (its chance against the other packs in a chest, default 100, as all of the game's that chests give; 0: never), `always` (since API 1.20: nobody can leave it out of a run, as the game's `base`; false by default), `color` (its accent in the item browser); its picture is `icons/pack_<id>.png`, its name is `PACK_<ID>` in `lang/ru.json`, a description `PACK_<ID>_DESC` is optional. Core has `base`, the cards that only raise stats (`mods/core/base_pack.gd`), `harvest`, on hit and on kill (`mods/core/harvest_pack.gd`), `brink`, risk, movement and abilities (`mods/core/brink_pack.gd`), `arsenal`, rockets and mines, `requiem`, souls and the risen, `bastion`, defence, `relics`, odd old things (`mods/core/<id>_pack.gd`), and `innate`, what characters start with and raise with their levels (`mods/core/innate_pack.gd`). Every pack with items gets a page in the item browser (hook `items.page`) |
| `api.item({...})` | Item (a card): `id`, `pack` (id of the pack it belongs to; without one neither chests nor the director give it, which is right only for the own items of elites and bosses, made `hidden`), `rarity`, `power` (since API 1.32) and `boosts` (since API 1.34; see [Power](#power)), `stats` (value per copy), `mana_stats` and `mana_neutral` (see [Stats and item texts](#stats-and-item-texts)), `values` (numbers of its behaviour), `gold_values` (since API 1.32, the names among `values` that are sums of gold, see [Stats and item texts](#stats-and-item-texts)), `triggers` (what it does, see [Items that act](#items-that-act)), `enemy_allowed`, `chest_allowed`, `archived` (put away: nothing gives it and no list shows it, but it works for whoever has it; to bring one of the game's back, set `archived` to false and `chest_allowed` to true in an `api.patch`), `droppable` (see Passing items), `ability` (id of the ability it grants), `price` (since API 1.31, see [Variations](#variations)), `growth`, `levels` and `charges` (since API 1.29, see [Levels](#levels)), `reforges` and `boss_drop` (since API 1.29) and `aboard` (since API 1.30, see [Variations](#variations)), `counts` (id of another item whose copies the HUD counts on this passive's icon, "+24": what it has gathered; since API 1.20), `enemy_attacks` (attacks an enemy carrying it uses, see Bosses), `hidden`, `innate` (see Movement), `mounts`, `worn_view`, `worn_files`, `particles`, `particle_color` (see [Accessories](#accessories)) |
| `api.variation(of, {...})` | Another working of the inborn ability or passive `of`, one a shard of a dead star may turn it into: the fields of `api.item`, and in `ability` what is different in that one's ability (since API 1.29, see [Variations](#variations)) |
| `api.enemy({...})` | Enemy: `id`, `health`, `speed`, `damage`, `attack_range`, `attack_cooldown`, `radius`, `height`, `cost`, `gold`, `xp` (experience it gives, as much as its gold unless said; since API 1.29), `min_difficulty`, `weight`, `color`, `control_resist`, `mass` (how hard it is to push, see [Weight of blows](#weight-of-blows)), `model` (.glb; an animated one times the attack, see `tools/blender/ANIMATION.md`); ranged: `projectile`, `preferred_range`, `spread` (degrees); flying: `fly_height`; climbing walls of any height and over other enemies (a pressing horde piles up, riders move with what they stand on): `climbs`; how far such a melee climber leaps at a player hanging within it, or down onto one below: `pounce` (metres, 0: never); leaping onto ledges and onto enemies in the way, then running over their backs: `jump_height` (metres); a short scramble over a body in its way, for one that does not leap: `hop` (metres, see [Enemy movement](#enemy-movement)); sounds: `attack_sound`, `death_sound`; how it comes into the world: `appear`, see [Coming into the world](#coming-into-the-world); marks on the ground: `tracks`, `remains`; how its body goes: `death`, `death_view`, see [Enemy deaths](#enemy-deaths); how it holds itself when worn down: `bearings`, see [Worn down and hit hard](#worn-down-and-hit-hard); a boss: `boss`, see Bosses; its own mind: `behavior`, see [Enemy behaviour](#enemy-behaviour); how it comes at players, alone and in a crowd: `tactics` (since API 1.19), see [Moods and swarms](#moods-and-swarms); a swarming kind that shares one mind with those near it: `flock` (since API 1.23), see [Swarm minds](#swarm-minds); whether it fights in squads like the game's own: `warband` (since API 1.31), see [Squads and heads](#squads-and-heads) |
| `api.mood({...})` | Since API 1.19: a way for a lone enemy to act for a few seconds, see [Moods and swarms](#moods-and-swarms) |
| `api.enemy_attack({...})` | Telegraphed attack of an enemy, see Bosses |
| `api.fauna(planet_id, {id: weight})` | Who lives on a planet, see [Who lives where](#who-lives-where) |
| `api.attack_shape({...})` | A new shape for them: `id`, `outline`, `aim`, `strike`, `hold` and `drape` (since API 1.25), `draw`, see Bosses |
| `api.elite({...})` | Elite modifier, see [Elites](#elites) |
| `api.projectile({...})` | Projectile, see below |
| `api.effect({...})` | Status effect, see below |
| `api.ability({...})` | Active ability, see below |
| `api.damage_type({...})` | A kind of damage with its own colour, see [Damage types](#damage-types) |
| `api.currency({...})` | A second kind of money, see [Currencies and prices](#currencies-and-prices) |
| `api.screen({...})` | A page of the mod's own, see [Pages and HUD parts of your own](#pages-and-hud-parts-of-your-own) |
| `api.set_setting(id, value)` | Sets the mod's own setting (since API 1.18), see [Options on the lobby's card](#options-on-the-lobbys-card) |
| `api.character({...})` | Playable character, see below |
| `api.sound({...})` | Sound, see below |
| `api.music({...})` | A looping layer of a music track, see Music |
| `api.intro({...})` | The opening before the first run, see [The intro](#the-intro) |
| `api.ending({...})` | What is seen at the end of a run, before its results, see [The endings](#the-endings) |
| `api.ambience({...})` | A layer of the sound of a place, see [The sound of a place](#the-sound-of-a-place) |
| `api.ambient_life({...})` | Harmless creatures and small motion, see [Life and small motion](#life-and-small-motion) |
| `api.planet({...})` | A planet for levels to lie on, see [Game modes and levels](#game-modes-and-levels) |
| `api.ground_mark({...})` | A footprint, scorched earth, cracks, see [Marks on the ground](#marks-on-the-ground) |
| `api.weather({...})` | A kind of weather, see [Weather](#weather) |
| `api.planet_mood({...})` | One of the ways a planet may look in a run, see [Planet moods](#planet-moods) |
| `api.dials({...})`, `api.dial({...})` | Turns time, sizes, damage and other multipliers of the game; adds one of your own, see [Dials](#dials) |
| `api.mode({...})` | A game mode, see [Game modes and levels](#game-modes-and-levels) |
| `api.threat({...})` | A stage of threat the HUD shows the difficulty by, see [Stages of threat](#stages-of-threat) |
| `api.difficulty({...})`, `api.modifier({...})` | A difficulty of the run, a twist to play it with, see [Difficulty and run modifiers](#difficulty-and-run-modifiers) |
| `api.action({...})`, `api.movement({...})`, `api.motor_state({...})` | A key, the numbers of the movement, state of a move of your own, see [Movement](#movement) |
| `api.map_object({...})` | Something on the map that can be used once, see [Map objects](#map-objects) |
| `api.map_object_group({...})` | Map objects sharing one count: `id`, `count`, and `per_player`, the share of `count` added for every player after the first (since API 1.32; 0). The added ones are placed after everything else on the level, from a generator of their own (a `placement` function is handed it), and one that finds no free place is left out |
| `api.entity({...})` | A networked thing of your own: a turret, a payload, a totem, see [Entities](#entities) (since API 1.18) |
| `api.level_piece({...})`, `api.level_blocks(folder)` | Pieces of the level, see [Level pieces](#level-pieces) |
| `api.level_scatter(folder)`, `api.level_textures(folder)`, `api.level_vista(folder)` | Small things on the ground, terrain and water textures, far scenery: see [level-blocks.md](level-blocks.md) |
| `api.vfx({...})`, `api.animation({...})` | A visual effect, or a change to one of the game's; an animation of the hero: see [Visual effects and hero animations](#visual-effects-and-hero-animations) |
| `api.ping_kind({...})` | A kind of mark players put on the world, see [Pings](#pings) |
| `api.phrase({...})` | A quick phrase of the chat, see [Chat](#chat) |
| `api.command({...})` | A command of the console, see [Console commands](#console-commands) |
| `api.patch(kind, target, func)`, `api.remove(kind, target)` | Changes or takes away what others registered, see [Changing and removing content](#changing-and-removing-content) (since API 1.18) |
| `api.has_mod(id, versions)` | Whether another mod runs, see [Files](#files) (since API 1.18) |
| `api.after(seconds, func, repeat)` | A timer by the run's clock, see [State and timers of a mod](#state-and-timers-of-a-mod) (since API 1.18) |
| `api.server_data()`, `api.set_server_data(data)` | What the server keeps between runs, see [Kept on the server](#kept-on-the-server) (since API 1.18) |
| `api.synced(name, defaults)` | A dictionary the server writes and clients read, see [Synced state](#synced-state) (since API 1.18) |
| `api.platform_path(id, func)`, `api.platform_drive(id, func, predict)` | A path of a moving platform told by time, what a driver does to a vehicle, see [Moving platforms and vehicles](#moving-platforms-and-vehicles) (since API 1.18) |
| `api.on(event, callable, priority)` | Hook handler; lower priority runs first |
| `api.off(event, callable)` | Removes a handler |
| `api.declare(event, description)` | A hook of your own for other mods to subscribe to; emit it with `Hooks.emit(event, ctx)` |

Registering an existing id replaces it: that is how a mod replaces base content, and the log says so
(`[content] item leg_servos from core replaced by my_mod`). To change a value of what is there, patch it
(below), so that several mods can change the same thing; to change behaviour, prefer a hook.

### Changing and removing content

Since API 1.18. Ask in `_mod_init`; nothing happens at once. When every mod has registered, the changes are applied
mod by mod in the order of the menu, on server and clients, and then checked. So a patch also sees what mods below
yours registered, a reload (`reload` in the console) applies every change exactly once, and the log and the mod's
details say what was changed by whom.

```gdscript
func _mod_init() -> void:
	api.patch("item", "leg_servos", func(def: ItemDef) -> void: def.stats["move_speed_pct"] += 4.0)
	api.patch("enemy", "*", func(def: EnemyDef) -> void: def.health *= 1.2)
	api.patch("item", func(def: ItemDef) -> bool: return def.rarity == "white",
		func(def: ItemDef) -> void: def.values["mine"] = true)
	api.remove("map object", "crate")
	api.on("content.ready", func(ctx: Dictionary) -> void:
		print(Content.items.size()))  # everything is in place here
```

`target` is an id, `"*"` or a filter `func(def) -> bool`. A patch gets the definition itself; change its fields,
not `id` or `mod_id`. Two patches of one value both count when they add or multiply; when they set it, the mod lower
in the order wins. Reading `Content` in `_mod_init` shows it before the patches: read it in `content.ready` (also run
again after a reload, with `ctx.reload`).

Kinds: `stat, rarity, pack, item, enemy, effect, ability, character, projectile, sound, enemy attack, attack shape,
alarm, camp, elite, music, ambience, ambient life, planet, weather, ground mark, mode, difficulty, modifier,
achievement, kit, skin, record, place, command, hint, action, damage type, currency, threat stage, ping kind, phrase,
level piece, effect look, look, animation, map object, entity, ending`.

`api.remove` takes away: `pack` (its cards are no longer given), `item, enemy, elite, map object, planet, camp, alarm,
character` (one always stays), `kit, skin, achievement, record, place, mode` (not `story` or `trial`), `difficulty,
modifier, sound, music, ambience, ambient life, weather, ground mark, effect look, look, animation, hint, phrase, command,
threat stage, entity, ending`. Only a `both` mod may remove what matters to play; a `client` mod may remove looks and sounds. The rest
of the content goes along: camps lose removed guards (and go, if none is left), characters and elites lose removed
items, a removed planet is skipped on the journey and its boss does not move elsewhere. Saved runs go on without what
was removed. What your own code, or another mod's, names by id may be gone: ask `Content.items.has(id)`.
`world.give_item` of a removed item does nothing.

Once every mod is loaded, the game checks what they registered and warns in the log, starting with the
mod's id (`[mods] my_mod: item my_item: unknown field "rarty" (did you mean "rarity"?)`): fields a
definition doesn't have, an item's stat, rarity or ability nobody registered, an effect's damage type,
a sound file that doesn't exist, a sound id nobody registered, a hook nobody declared, and items,
abilities and effects without a name text.

## Stats and item texts

A body's stats are the stat defaults, then its own values (enemy definition), then the bonus of every
item copy (and what effects and `world.set_modifier` add, see [Builds](#builds)), then `stats.compute` handlers,
then each stat's `min`/`max`. Players and enemies use the same
stats. The base ones: `max_health`, `health_regen`, `max_mana`, `mana_regen`, `armor`, `magic_resist`,
`evasion`, `damage_pct`, `attack_speed_pct`, `crit_chance`, `crit_mult`, `luck` (see below), `lifesteal` (from attacks),
`spell_lifesteal` (from everything else), `extra_rounds` (of the primary attack, see [Abilities](#abilities)), `move_speed`, `move_speed_pct`, `sprint`, `slide`,
`slide_duration_pct`, `slide_invulnerable`, `slide_speed` (what a slide from a standstill reaches where it is above the
usual, m/s), `jump_height`, `extra_jumps`, `air_speed_pct` (faster off the ground), `control_resist`, `shot_field` (metres
round a player within which enemy shots fly slower, 15 at most), `shot_field_slow` (by how much, 50% unless changed,
90 at most), `shot_field_less` (how much less a shot that ends in the field deals, %, 0 unless changed), `size_pct` and
`time_pct` (how much bigger the body is and how much faster its own time runs, see [Dials](#dials)).

`luck` helps every chance rolled with `Combat.roll(world, attacker, chance)`, crits included: each point is one
more try (10% becomes 19%), a fraction counts in part. Roll the chances of your items with it.

A stat is named by `STAT_<ID>`. `percent: true` shows it with `%`; `unit` puts another suffix after the
number (a translation key such as `UNIT_PER_SECOND`, `UNIT_METRES_PER_SECOND`, `UNIT_SECONDS`, or plain
text); `flag: true` shows "yes" / "no" instead of a number and leaves the stat out of item texts.

The character sheet shows the stats that something has changed; those of one `group` stand together: `body`, `attack`,
`movement`, `other` (the default) or your own. `headline: true` puts a stat among the few in large digits at the top,
changed or not, under the name `STAT_<ID>_SHORT` (else its usual one). An optional `STAT_<ID>_DESC` says in the tip what
the stat is for. Under each item stands the first of its `stats` (else of its `mana_stats`): put the main one first.

An item's `mana_stats` add to a player's stats by how full the mana is: the whole value (per copy) when it is full,
nothing at `mana_neutral` (a share of max mana, 0 by default), and below that a penalty on the same straight line. The
client predicts with them. They are added after `stats.compute`; `max_health` and `max_mana` do not belong there.

```gdscript
api.item({"id": "my_focus", "rarity": "green", "mana_stats": {"move_speed_pct": 20.0}, "mana_neutral": 0.5})
# full mana: +20%, half: 0, empty: -20%
```

Press Tab in the game for the character sheet: the main and the changed stats, the items and the effects, each told about
in full when the cursor is on it, as are the abilities on the HUD's bar beside it (hook `sheet.tip` changes these texts). Hold Alt for the same tips over the abilities, passives and
items on the HUD, the effects over the health and the barrier. With more than one player in the match the sheet also
shows the others, living and dead: the arrows over the stats (← → or LB / RB, actions `sheet_prev` and `sheet_next`)
turn it to their stats, items and effects, with their purse at the top and their abilities on the bar, all to be looked at
only. In a team mode those of another team are listed only under the rule `team_health`. The health stays one's own, or
the watched player's; `world.hud.sheet_player()` says whose sheet it is (since API 1.30), and `sheet.tip` gives that player for a tip about
them. An item whose owner's damage leaves status effects names them in `hit_effects`, `{effect id: stacks}`:
its tip and those of the owner's abilities with a `reach` describe them (your code applies them). Item descriptions are built from data:

- each entry of `stats` becomes a line "Armor +30 (+10 per copy)" (`flag` stats are left out: say what they do in
  `DESC`);
- `DESC` explains behaviour, with `{name}` for each entry of `values`;
- `LORE` follows in italics.

`values` maps a name to `[first copy, each further copy, unit, limit]`; the last two may be left out, and the limit
(since API 1.29) is where the number stops growing. The item's code reads the same numbers,
so the text and the behaviour cannot drift apart:

A sum of gold among them (what a card pays, keeps or asks for) is named in `gold_values` (since API 1.32): the number is
that of the first planet, its text shows it times the planet's pay step, and `MapObjects.card_gold(number, world)`
gives the same sum to your code (`t.pay` takes the number of the first planet and pays that sum itself).

```gdscript
api.item({"id": "my_spikes", "rarity": "green", "values": {"chance": [10.0, 5.0, "%"], "damage": [8.0, 0.0]}})
# lang/ru.json: "ITEM_MY_SPIKES_DESC": "С шансом {chance} попадание наносит ещё {damage} урона."
# Two copies read: "С шансом 15% (+5% за копию) попадание наносит ещё 8 урона."

func _on_damage_after(ctx: Dictionary) -> void:
	if ctx.proc <= 0.0:  # only real attacks: its own extra hit must not set it off again
		return
	var world: World = ctx.world
	var stacks := world.ref_stacks(ctx.attacker, "my_spikes")
	var def: ItemDef = Content.items["my_spikes"]
	if stacks > 0 and Combat.roll(world, ctx.attacker, def.value("chance", stacks) / 100.0):
		Combat.deal(world, ctx.attacker, ctx.target, def.value("damage", stacks), "physical", 0.0)
```

## Items that act

An item that does something names what it reacts to in `triggers` (since API 1.11). The game listens to its own hooks once and calls
the triggers of the items a body carries, players and enemies alike, so a card is a table of numbers and one function.
`mods/core/harvest_pack.gd`, `brink_pack.gd`, `arsenal_pack.gd`, `requiem_pack.gd`, `bastion_pack.gd`, `relics_pack.gd`,
`vows_pack.gd`, `chancery_pack.gd`, `sideshow_pack.gd` and `clockwork_pack.gd` are the examples, `card_kit.gd` what they share, `card_looks.gd` and `prop_looks.gd` what they leave
standing in the world.

```gdscript
api.item({"id": "my_leech", "pack": "harvest", "rarity": "green", "values": {"heal": [2.0, 2.0]}, "enemy_allowed": false,
	"triggers": {"kill": func(t: ItemTriggers.Trigger) -> void: t.heal(t.value("heal"))}})
# lang/ru.json: "ITEM_MY_LEECH_DESC": "Убийство возвращает {heal} здоровья."
```

| Trigger | When | Carriers |
| --- | --- | --- |
| `damage_bonus` | `func(t) -> float`: more damage for this hit, as a share (0.2 is +20%). The shares of all items add up and multiply the hit once; the end screen credits each item its part | all |
| `hit` | An attack (`proc` above 0) has hurt somebody | all |
| `kill` | An enemy was killed. Runs on the next tick, never inside the blow | players |
| `ability` | An ability was used | players |
| `land` | Came down after at least 0.4 s off the ground | players |
| `tick` | Every 0.25 s | all |
| `dying` | `func(t) -> bool`: about to die; true keeps them alive with `t.hp` | players |
| `hurt` | Somebody's blow (`t.target`, `t.amount`) has hurt the owner, who lives; not damage over time or items (since API 1.20) | all |
| `guard` | `func(t) -> float`: such a blow is about to land: the share of it to take off, 1 for all of it; the strongest item counts (since API 1.20) | all |
| `loot` | Got an item out of a chest or an altar (`t.loot` is what `object.used` was told; since API 1.20) | players |
| `heal_bonus` | `func(t) -> float`: more healing for the owner, as a share, or less below 0; the shares of all items add up (since API 1.27) | all |
| `heal` | The owner is healed: `t.amount`, of which `t.over` found no room (since API 1.27) | all |
| `afflict` | `func(t) -> bool`: `t.target` is about to put the harmful effect `t.effect` on the owner; true keeps it off (since API 1.27) | all |

The two of healing hear nothing of the health that comes back by itself (`health_regen`).

Give a card with only player triggers `enemy_allowed: false`, or enemies are dealt cards that do nothing for them.

`t` (`ItemTriggers.Trigger`) carries `world`, `owner`, `stacks`, `item` and what the trigger is about: `target`,
`amount`, `type`, `crits`, `coef`, `killed` (hit); `position`, `victim_health`, `victim_effects`, `elite`, `victim` (kill: the enemy's id, since API 1.20);
`ability`; `air_time` (land); `chain`; since API 1.27 also `dot` (damage_bonus: this is damage over time), `over` and
`reason` (healing: `heal`, `lifesteal` or a mod's own) and `effect` (afflict). A trigger may set `t.feeds_nothing`
before it deals damage: such a blow steals no life and what it kills sets off no card, for an item whose blows would
otherwise bring on more of them. Its calls:

| Call | What it does |
| --- | --- |
| `value(name)` | The item's number for these copies (`values`) |
| `times(chance)` | How many times a chance comes true: over 100% is certain once and tried for more; luck helps. Multiply an on-hit chance by `t.coef` |
| `deal(body, amount, type)` | Damage of the item's own: it crits and sets off nothing, and counts for the item on the end screen |
| `deal_share(body, share)` | A share of the hit that set it off, without its bonuses counting twice |
| `foes(at, radius, most, skip)`, `area(at, radius, amount, type, most, skip)` | Who the owner fights round a point; damaging them |
| `apply(body, effect, power, stacks, duration)` | A status effect of the item's, credited to it. `power` multiplies damage over time |
| `buff(effect, stacks, duration)` | Keeps a status on the owner at so many stacks (core's `fervor`, +5% attack speed a stack, and `haste`, +5% speed); a larger pile of it is left to run out |
| `barrier(amount, duration, cap)`, `heal(amount)` | A barrier that items do not pile up past `cap`; health |
| `show(vfx, at, args)`, `arcs(from, bodies)` | An effect of `Fx` on every client, lightning to bodies; only a few a tick are drawn. `"important": true` in `args` always is (since API 1.27): for what stands there for a while or marks a dangerous place |
| `seek(vfx, from, body, seconds, landed, look)` | Sends something after a body: `landed(at, body)` is called when it arrives. Only the launch goes over the network, each client flies the effect by itself (since API 1.20). With `{}` for a body `look` may name the place in `to` (since API 1.27) |
| `notes()` | A dictionary the item keeps for this owner until the next level (since API 1.20) |
| `still_for()` | Seconds the owner has stood on one spot (since API 1.20) |
| `health_left(body)`, `friends(at, radius)` | The health a body has left, in points; the living players of the owner's side round a point, the owner among them (since API 1.20) |
| `pay(gold, from)` | Gives the owner gold: `gold` on the first planet, times the pay step on later ones (since API 1.32; before it grew with the difficulty); `from`: where it is seen to come from, may be left out (since API 1.20) |
| `is_player()`, `health_share()`, `health_share_of(body)`, `sliding()`, `airborne()`, `moving_fast()` | About the owner. The last three still hold for 0.6 s after |

`t.triggers.ready(t, seconds)` is a cooldown of the item's for this owner, `t.triggers.count(t)` a number it keeps
between calls.

Rules the game keeps for every such card:

- **Linear stacking.** Make `[first, each further]` the same. Damage over time grows in `power`, not in stacks, so
  that an effect's `max_stacks` does not swallow the later copies.
- **No endless loops.** What an item deals has proc 0, so it sets off no `hit`. Damage that began with a kill carries how
  many kills led to it (`chain`), and so do the effects `apply` puts on others after a kill; each link leaves 0.6 of the
  item's strength, and after the third nothing more is dealt or passed on.
- **Fast weapons.** A hit counts for its attack's `proc`: a chance is multiplied by `t.coef`, the `proc` of the weapon
  (spear 2, bow 1.5, heat beam and Ruda's beam 0.25, Hex's guns 0.125, others 1) times the tag `effect_power` of a
  weakened hit.
- **Enemies** hit with their items at the rule `item_proc_enemy_share` (0.35) of the strength.
- **Load.** Kills are handled 12 a tick, at most 8 effects and 6 damage numbers of items are shown a tick.

The hook `item.trigger` (`world, owner, item, trigger, stacks, cancel`) comes before each of them: watch or stop one.

For cards that touch more than bodies, on the server (since API 1.27):

- `world.projectiles.hostile_near(body, at, radius, most)` gives the ids of the shots in the air that could hurt the body, the
  nearest first; `world.projectiles.shoot_down(id)` takes one out of the air and returns where it was.
- `world.director.call_one(at, elite)` spawns, for free, one of the enemies the director could buy now and returns its slot;
  -1 when the map is full or nobody lives there.

On the client `ZoneAim.circle(color, radius, strength, curtain)` is a circle on the ground, bent over the terrain, for a
place that does something; `ZoneAim.dress(mark, color, radius, strength)` changes it as it grows or fades (`card_looks.gd`).

## Damage and barriers

`Combat.deal(world, attacker, target, amount, type, proc, tags)` runs every hit in this order:
`damage_pct` and crits (attacks only), `damage.before`, evasion (physical attacks only), armor or
`magic_resist` (`pure` ignores both), barriers, health, lifesteal (`lifesteal` for attacks,
`spell_lifesteal` for any other damage), `damage.after`. Since API 1.32 lifesteal brings a hero, or an ally, at most
`lifesteal_cap` percent of full health a second (2; 0: no end), before `heal.before` sees it.

A barrier soaks up damage before health. Each body has three pools: `physical` and `magical` take only
their own type, `any` takes every type, pure included; a hit goes to its own pool first, then to `any`.
Adding to a pool stacks the amount and keeps the longer time. Players see their barrier over the health bar.

```gdscript
Barriers.add(world, target, 50.0)                    # "any", 10 s
Barriers.add(world, target, 30.0, "magical", 5.0)
Barriers.amount(world, target)                       # all pools; or pass a type
```

`damage.after` reports `absorbed` (the barriers' part); `amount` is still the whole hit. `barrier.add`
can change or cancel a barrier before it is given.

A target or an attacker is `{"kind": "player" | "enemy" | "entity", "id"}`, an attacker also `{"kind": "none"}`. Ask
for the kind you mean before you use the id: with [entities](#entities) about, "not a player" is not yet "an enemy"
(since API 1.18).

`tags` is a dictionary that travels with the hit. Set `source` to the id of the item (or of the ability it
grants) behind your damage, so that the end screen can name the most useful item:

```gdscript
Combat.deal(world, attacker, target, 20.0, "magical", 0.0, {"source": "my_item"})
```

Damage over time carries the item given to `Effects.apply` (see [Status effects](#status-effects)) and has
the tags `dot` and `effect`. The jumps of the ghost hand's lightning have `chain` (1 for the first) and `effect_power`,
the strength (0 to 1) that effects put on by this hit should have.

## Damage types

The game's own types are `physical`, `magical` and `pure`. A mod adds more (since API 1.16, a `both` mod); its name is
`DAMAGE_TYPE_<ID>` in the mod's texts.

```gdscript
api.stat({"id": "frost_resist", "max": 100.0, "percent": true})
api.damage_type({"id": "frost", "color": Color(0.5, 0.8, 1.0), "resist_stat": "frost_resist"})
Combat.deal(world, attacker, target, 20.0, "frost", 0.5)
```

| Field | Meaning |
| --- | --- |
| `color` | Of its damage numbers |
| `flash` | What an enemy hit by it flashes with; its own colours are multiplied by it, white by default |
| `defence` | `"magic"` (default): magic resistance counts; `"armor"`: armor; `"none"`: neither |
| `resist_stat` | A stat that takes that percent off, on players and enemies (give it to an enemy in its `stats`) |
| `evadable` | Evasion works against it, as against physical attacks |
| `barrier` | The barrier pool that takes it before `any`: `""` (only `any`), `"physical"`, `"magical"`, or the type's own id |

The type is usable wherever a type is named: effects, weapons, projectiles, enemy attacks and `damage.before`, which
sees it as `ctx.type`.

## Currencies and prices

A currency (since API 1.16) is money beside gold: the server keeps what each player has, clients are told their own, and
the HUD, the character sheet and the end screen show it. Its name is `CURRENCY_<ID>`.

```gdscript
api.currency({"id": "echo", "color": Color(0.55, 0.9, 1.0), "start": 0.0, "keep": true})
world.currencies.add(player, "echo", 3.0, "kill")   # server; "currency.gain" may change or cancel it
world.currencies.spend(player, "echo", 3.0)         # server; false if there is not enough
world.currencies.of(player, "echo")                 # server: anybody; client: this player
```

A player who is paid sees it: the purse at the top left counts up and shows "+3". What a container or a camp pays also
bursts out of it and flies to them (the effect `gain`, see [Effects](#effects)); that goes for a currency added from
`object.used`, `camp.cleared` or an object's `choose`, and for `world.currencies.add(player, id, amount, reason, position)`
with a place of your own.

Gold is `player.gold`, on the server: take from it yourself after checking there is enough
(`if player.gold >= price: player.gold -= price`), and the clients follow.

`keep` false leaves it behind with each planet; `always` true shows it even at zero. Everything is cleared when a run
starts over.

An object may cost it: `api.map_object({..., "cost": 9.0, "currency": "echo"})`. Two hooks say more:

* `object.price` (server and clients, so register it in a `both` mod) may change what an object costs this player, in
  what currency (`""`: gold). The price tag and the prompt follow it.
* `object.pay` (server) names who pays: change `payers` (`[{peer, amount}]`) to share a price, or cancel.

Since API 1.32 a price rises with what its buyer has bought, and gold is paid by planet. Neither follows the
difficulty. The count is of the whole run and is each player's own, so the price tag, the prompt and what the server
takes are those of the player looking; a spectator sees the watched player's. Only a paid use counts, the user's even
where `object.pay` lets others pay: what is free, or costs another currency, neither counts nor grows the count.

- An object with `price_growth` (since API 1.30) asks a player that share of its first price more for each object of its
  group (without a group: of its id) they have already paid gold for: a straight line.
- An object with `price_curve: true` (since API 1.32) rises as the game's chests do instead: times
  `1 + price_step * n + price_bend * (n / price_bend_at) ^ price_bend_power` (rules: 0.05, 0.7, 20, 4), slowly at first
  and then ever faster. The game's chests, terminal, altar of chance and exchanger have it.
- `price_follows` (since API 1.32; the id of a group, or of an object without one) counts that one's purchases in place
  of the object's own.
- The rule `price_growth_scale` multiplies every such rise (0: none).
- `price_difficulty` is the power of the difficulty the price grows by (0 unless said, since API 1.32; before it, 1 and
  more).

What kills, containers, camps and altars pay is the plain sum times `gold_pay_start` (0.7) and the planet's pay step,
`1 + gold_pay_step * b + gold_pay_bend * b ^ gold_pay_bend_power` with `b` planets left behind (rules: 0.2, 0.3, 2.5:
1, 1.5, 3.1, 6.3 and 11.4 on the first five planets), the same from landing to leaving; a mode without a journey stays
at 1 (`world.objects.pay_step()`). `world.objects.cost_of(object, player)` is the price before hooks,
`price_of(player, object)` after them.

```gdscript
# A shrine that asks 20 gold, and 2 more for each one this player has used.
api.map_object({"id": "my_shrine", "count": 6, "cost": 20.0, "price_growth": 0.1})
# One that rises with the chests, along their curve.
api.map_object({"id": "my_vault", "count": 2, "cost": 60.0, "price_curve": true, "price_follows": "chest"})
```

Players can hand each other items with `world.pass_item(from, to, item_id, count)` (server): innate and undroppable items
stay, the other one does not count it as found (`item.passed`, not `item.picked`).

## Objectives

A goal shown to everybody (since API 1.16): a line in the HUD with its progress, a mark in the world with the distance.
Any way of winning is made of these, `world.finish_run` and `world.evacuation.start`; `tools/tests/mods/example_relay` is the
full example.

```gdscript
world.objectives.set_objective("beacon", {"text": "MY_BEACON", "values": [1], "position": at, "progress": 0.0})  # server
world.objectives.set_objective("beacon", {"progress": 0.6})   # only what changed
world.objectives.set_objective("beacon", {"done": true})      # "objective.done"
world.objectives.remove("beacon")
```

The fields: `text` (a key, `{0}` from `values`), `position`, `progress` (0 to 1), `done`, `color`, `order`. At most 16;
they are cleared with the level. `objective.changed` runs on the server and on every client, so a mod can draw them its
own way (the HUD parts `objectives` and `objective_marks` are the game's).

## Pages and HUD parts of your own

`api.screen` (since API 1.16, any side that draws) registers a page; `ModScreen.open(id, data)` shows it over the game or
the menu. While it is open the mouse is free and the hero takes no input, Esc, gamepad B and its button close it, and the
gamepad reaches its controls by focus. Its title is `SCREEN_<ID>`.

```gdscript
api.screen({"id": "bank", "build": _build_bank})

func _build_bank(box: VBoxContainer, data: Dictionary, screen: ModScreen) -> void:
	var button := Button.new()
	button.text = "OK"
	button.pressed.connect(func() -> void: api.send_to_server("bank", data.get("amount", 0)); screen.close())
	box.add_child(button)

api.receive_on_client("open_bank", func(ctx: Dictionary) -> void: ModScreen.open("bank", ctx.data))
```

`screen.refresh(data)` builds the body again; `ModScreen.close_screen(id)` closes it from elsewhere.

Since API 1.18 a page has a `"kind"`:

| `kind` | What it is |
| --- | --- |
| `"modal"` | The page described above (default) |
| `"panel"` | A slab beside the game, which goes on: the mouse stays with the hero, nothing is taken away from the input and only the mod closes it. `"place"`: `"left"`, `"right"` (default), `"top"`, `"bottom"` or `"center"`; `"width"`: 320 by default |
| `"full"` | The whole screen with nothing of the game's around `box`, over a dim backdrop; Esc and gamepad B close it |

```gdscript
api.screen({"id": "quest", "kind": "panel", "place": "left", "build": _build_quest})
api.screen({"id": "map", "kind": "full", "build": _build_map})
```

A panel that wants clicks or keys takes them itself: `world.capture_input("quest", {"cursor": true})`.

`world.hud.add(name, control, after)` adds a part of your own, beside the part `after` or over the whole screen; other
mods find it with `world.hud.part(name)`. For a HUD drawn all by a mod, `hud.update` gives every frame what the game's
own shows (vitals with currencies, abilities with keys and cooldowns, items, effects, the boss, the hint in the middle),
so nothing has to be dug out of the game's classes; hide the game's parts with `world.hud.part(name).hide()`.

What `hud.update` holds:

| Key | What |
| --- | --- |
| `vitals` | `{hp, max_hp, barrier, mana, max_mana, gold, currencies, alive}` |
| `abilities` | In the HUD's order, each `{id, name, key` (as written on the key)`, charges, max_charges, recharge` (seconds left)`, cooldown` (of a whole charge)`, mana_cost}` |
| `items` | item id -> copies |
| `effects` | `[{id, time, stacks}]` |

## Camera, aim and input

Since API 1.18. All of this is on the client: it changes what one player sees and presses, nothing on the server.

### A camera of your own

Besides `distance` and `fov`, the hook `camera.update` takes:

| Key | Meaning |
| --- | --- |
| `transform` | A `Transform3D`: where the camera stands and looks. It is applied after everything the game does with the camera (walls, shake, the pause orbit) |
| `hide_hero` | `true`: the followed hero is not drawn (first person) |
| `see_through` | `true` (since 1.19): enemies, grass and plants between the camera and the hero are drawn see-through; `false` draws them whole. In first person and in cutscenes they always are |
| `aim` | A point the hero aims at, instead of the look of the mouse |
| `aim_dir` | A direction to aim in |
| `aim_cursor` | `true`: aim at the ground under the cursor; on a gamepad where the right stick points, else where the left stick walks |
| `aim_height` | How high above that ground (1 m). An ability placed on a zone is aimed at the ground itself |
| `move_yaw` | Which way the movement keys call "forward" (radians). With `transform` and an `aim*` key it is the camera's heading, so W walks up the screen |

To read: `at` (the followed hero as drawn), `eye` (where its shots leave from), `yaw`, `pitch`, `pad`, `stick` (the right
stick) and `placing` (an ability is choosing its ground). The aim goes to the server as it always did, so abilities,
hits and lag compensation work from any camera, and the crosshair moves to the aimed point.

```gdscript
# First person: the mouse looks as usual, the camera sits in the eyes.
api.on("camera.update", func(ctx: Dictionary) -> void:
	ctx.transform = Transform3D(Basis.from_euler(Vector3(ctx.pitch, ctx.yaw, 0.0)), ctx.eye)
	ctx.hide_hero = true
	ctx.fov = 90.0)

# Top-down, aiming with the mouse.
api.on("camera.update", func(ctx: Dictionary) -> void:
	var at: Vector3 = ctx.at
	ctx.transform = Transform3D(Basis.IDENTITY, at + Vector3(0, 16, 7)).looking_at(at, Vector3.UP)
	ctx.aim_cursor = true
	(ctx.world as World).capture_input("topdown", {"look": true, "cursor": true}))
```

`tools/tests/mods/example_topdown` is a whole mode seen from above.

### Taking the input

`world.capture_input(id, what)` takes a part of the player's input from the game until `world.release_input(id)`, so a
dialogue, an inventory or a minigame can use the same keys. `what` holds any of:

| Key | Taken |
| --- | --- |
| `move` | Walking, jumping, sprinting, crouching |
| `look` | Turning the camera by mouse or stick |
| `actions` | Abilities, "interact" and every other button of the hero's |
| `cursor` | The mouse is free and shows a cursor; the hero still obeys the keys that are not taken |

Several captures work at once, under their own ids. All of them end with the level, with the run and when a mod is
reloaded. Esc and the game menu, the pause key, the chat and the console stay the player's. The hero is still in the
world: capturing does not protect it.

```gdscript
world.capture_input("backpack", {"actions": true, "look": true, "cursor": true})
ModScreen.open("backpack")
# ... and when it closes:
world.release_input("backpack")
```

## Scenes and dialogue

Since API 1.18. `world.play_scene(steps, who, options)` on the server plays a cutscene or a dialogue for players
(`who`: nothing for everybody, a peer id, a player reference or a list of them) and returns its id; on a client it plays
for that client alone. A player who joins later is not part of it. `world.stop_scene(id)` ends it early.

A step is a Dictionary:

| Key | Meaning |
| --- | --- |
| `camera` | A `Transform3D`, or `{"at": Vector3, "look": Vector3}` |
| `fov` | The camera's field of view |
| `move` | Seconds the camera takes to get there (1.5; 0: a cut) |
| `ease` | `"in_out"` (default), `"in"`, `"out"`, `"linear"` |
| `time` | Seconds the step lasts; without it a step with `text` or `choices` waits for the player. A step with `choices` shows them running out (since API 1.25) and ends without an answer |
| `speaker`, `text` | Translation keys of a line; `values` fills its `%s` |
| `choices` | `[{"id": "yes", "text": "MYMOD_YES"}, ...]`: the step waits for an answer |

| Option | Default | Meaning |
| --- | --- | --- |
| `id` | `""` | A name of your own, given back to the hooks |
| `skippable` | `true` | Players may skip it. Over the network everybody watching has to vote |
| `safe` | `true` | Watchers take no damage until it ends |
| `letterbox` | `true` | Black bars |
| `hide_hud` | `true` | The HUD is put away |
| `hide_hero` | `false` | The own hero is not drawn |

While it plays the watcher's input is taken. The hook `scene.choice` hears every answer (`ctx.player`, `ctx.choice`,
`ctx.step`, `ctx.scene`, `ctx.name`), `scene.ended` the end. A scene nobody finishes ends by itself. The motion and text
size settings of the player are kept: with calm menus the camera cuts instead of gliding.

```gdscript
api.on("run.started", func(ctx: Dictionary) -> void:
	var here: Vector3 = ctx.world.alive_player_targets()[0][1]
	ctx.world.play_scene([
		{"camera": {"at": here + Vector3(0, 9, 7), "look": here}, "time": 3.0},
		{"speaker": "MYMOD_GUIDE", "text": "MYMOD_ASK", "choices": [{"id": "yes"}, {"id": "no"}]},
	], null, {"id": "opening"}))

api.on("scene.choice", func(ctx: Dictionary) -> void:
	if ctx.name == "opening" and ctx.choice == "yes":
		ctx.world.finish_run(true))
```

## Pausing from a mod

Since API 1.18. `world.set_pause(source, on, reason_key)` on the server holds the match still under the name `source`,
or lets it go. It is beside the players' own pause: the match goes on when no mod holds it and no player paused it.
`reason_key` is shown to everybody. The host (on a server without one, anybody) sees who holds it and lifts every hold
with the pause key; the end of the run, going back to the lobby, the last player leaving and reloading a mod drop them
all. It returns false when nothing was done, e.g. on an empty match or after the run is over.

```gdscript
ctx.world.set_pause("mymod_vote", true, "MYMOD_PAUSE_VOTE")
# ... when the votes are in:
ctx.world.set_pause("mymod_vote", false)
```

`world.after` and everything else that goes by match time stands still with the match, so end such a hold from a message
of a client (`api.receive_on_server`) or a hook that still runs.

## The main menu

Since API 1.18. The hook `menu.stage` replaces what stands behind the menu: set `scene` to a `Node3D` of your own (with
its lights and environment), `hero` to false to leave the hero out, and `camera` to a `Transform3D` to look from
elsewhere. It runs each time the menu comes back, so build a new node every time.

`menu.ready` may move and remove the game's own parts of `box`. They are its children by name: `NameRow`, `Gap`,
`Continue`, `SaveText`, `Play`, `Connect`, `JoinRow`, `Servers`, `LastRun`, `Items`, `Stats`, `Achievements`, `Journal`, `Mods`,
`Settings`, `Intro`, `Quit` (some are there only when the game has what they show: ask with `box.has_node`).

```gdscript
api.on("menu.stage", func(ctx: Dictionary) -> void:
	ctx.scene = (load(api.mod.dir.path_join("menu.tscn")) as PackedScene).instantiate()
	ctx.hero = false)

api.on("menu.ready", func(ctx: Dictionary) -> void:
	var box: VBoxContainer = ctx.box
	box.get_node("Intro").queue_free()
	box.move_child(box.get_node("Mods"), box.get_node("Play").get_index()))
```

## End screen

`run.summary` runs on the server when a run ends, before the summary is sent: add lines for the whole team
(`ctx.lines`) or for one player's card (`ctx.players[i].lines`). A line is a text, a translation key, or
`[key, value, ...]` whose translation has `{0}`, `{1}`. Translation keys are looked up on the client, so
they need a `both` or `client` mod. At most 6 team lines and 4 per player, 120 characters each, are shown.

```gdscript
api.on("run.summary", func(ctx: Dictionary) -> void:
	ctx.lines.append(["MY_CHESTS", ctx.world.counters.chests])  # "MY_CHESTS": "Открыто сундуков: {0}"
	for p: Dictionary in ctx.players:
		p.lines.append("MY_MEDAL"))
```

A mode or a mod may also give the screen its own `title` (a translation key, instead of won or lost) and `facts`
(beside the time). Currencies are listed on each player's card by themselves. What a mod wants in the profile goes into
`run.record` (server, since API 1.16): put it under `record.mods[your id]`; a mode with `"records": false` leaves no
record at all.

## Player profile

The player's local statistics (`Profile`, see the README) are client only; use these from a `client` or `both`
mod. On a server they are empty.

- `api.profile()`: a copy of the whole profile: `name`, `character`, `totals`, `best`, `characters`,
  `items_found`, `enemies_killed`, `bosses_beaten`, `difficulty_runs`, `difficulty_wins`, `modifier_runs`,
  `modifier_wins`, `facts`, `facts_best`, `unlocks`, `loadout`, `journal`, `mods`.
- `api.profile_data()` / `api.set_profile_data(dict)`: your mod's own data, kept under your mod's id. JSON
  types only (numbers come back as floats after a restart), at most 64 KiB. `set_profile_data` returns false if
  nothing was saved: not JSON, too large, or a run of the game that saves no profile (a bot, a test).
- Hook `profile.recorded` (`profile, run`): the profile has been credited with more of a run.
- Hook `profile.page` (`screen, box, profile`): the statistics page is open, add your Controls to `box`.

`unlocks` holds what has been earned and `loadout` the chosen kits and skins (see "Achievements and unlocks"): a
mod adds achievements with `api.achievement` and does not write there itself. Nothing in the profile may give power
in a run.

```gdscript
api.on("profile.recorded", func(ctx: Dictionary) -> void:
	var mine: Dictionary = api.profile_data()
	mine["best_kills"] = maxi(int(mine.get("best_kills", 0)), int(ctx.run.kills))
	api.set_profile_data(mine))
```

## Enemies

An enemy is a definition; the director starts buying it once `min_difficulty` is reached (and, for a faction an
[alarm](#factions-shields-auras-and-alarms) wakes, once that alarm is up). It needs no code, and
the name is `ENEMY_<ID>` in `lang/ru.json`; `ENEMY_<ID>_LORE` adds a line shown in the player's statistics. It can carry any item (see [Elites](#elites) and Bosses).

```gdscript
api.enemy({"id": "spiker", "health": 40.0, "speed": 6.0, "damage": 8.0, "attack_range": 1.8, "attack_cooldown": 1.2,
	"radius": 0.5, "height": 1.0, "cost": 10.0, "gold": 3.0, "weight": 1.0, "min_difficulty": 1.0,
	"color": Color(0.6, 1.0, 0.15), "attack_sound": "spider_attack", "death_sound": "spider_death"})
```

Without a `model` it is drawn as a plain shape of its `radius`, `height` and `color`.

### Coming into the world

A newly spawned enemy takes about a second to come into the world. Meanwhile it stands where it is, attacks and harms
nobody and cannot be shoved or thrown, but it can be hit and killed. The game does it for every enemy, a mod's too:

- A walker comes up out of the ground: the ground cracks with a cold light, earth is thrown up, the body pushes up and
  shakes itself off (the effect and the sound `enemy_rise`).
- A flyer (`fly_height`) condenses out of mist and sparks (`enemy_condense`).
- A model with a one-shot VAT clip named exactly `appear` plays it instead of being moved by the game, and takes its
  length; the effect and sound still go with it. Start the clip with nothing to see (under the ground for a walker:
  below the model's origin is hidden) and end it in the first pose of `idle`. 0.6 to 1.2 s reads best.

Without a clip the time grows with `height`, from 0.7 to 1.2 s. `appear` of an enemy changes any of it; every field may
be left out:

```gdscript
api.enemy({"id": "lurker", "appear": {"time": 1.6, "effect": "my_portal", "sound": "my_hum"}})
api.enemy({"id": "mine", "appear": "none"})  # simply there
```

| Field | Meaning |
| --- | --- |
| `time` | Seconds, 0.1 to 5; 0: simply there. A model's `appear` clip is stretched to it |
| `effect` | An id of [an effect](#effects) drawn at its feet, `""` for none. It gets `position`, `radius`, `height`, `seconds`, `flies`, `def_id` and `flat` (it stands on a rock or a ruin, not on the terrain) |
| `sound` | An id of [a sound](#sounds), `""` for none |
| `after` | Seconds into the appearance when the effect and the sound begin: for a clip in which the body drops in from above and lands later |

For an enemy of the game: `Content.enemies["spider"].appear = {"time": 0.0}` (on the server and the clients alike, as
for anything both sides work out). To redraw the way of all enemies at once, register `enemy_rise` or `enemy_condense`
again with `api.vfx` or `api.sound`.

Who does not play it: a [camp](#camps)'s garrison, which has been there all along (those it calls into a fight do),
bosses, and enemies a player hears of only later, by joining or coming near. Code that spawns one which should be there
at once calls `world.enemies.settle(slot)`; `world.enemies.appearing[slot]` is the time left.

### Enemy behaviour

By default an enemy closes in and strikes, or keeps its distance and shoots, as its
[squad](#squads-and-heads) or its [moods and swarm](#moods-and-swarms) would have it. `behavior` decides instead, on the server,
each time the enemy is updated while a player lives:

```gdscript
api.enemy({"id": "stalker", "speed": 7.0, "attack_range": 1.8, "behavior": _stalk})

# Circles at 8 m, rushes in every few seconds, and spits when hurt.
func _stalk(turn: EnemyTurn) -> bool:
	turn.memory.rest = float(turn.memory.get("rest", 3.0)) - turn.delta
	if turn.memory.rest < 0.0:
		turn.direction = turn.way()  # to the target, round walls
		if turn.attack():
			turn.memory.rest = 3.0
		return true
	var to := turn.to_target()
	turn.facing = to
	turn.direction = to.cross(Vector3.UP) + to * (turn.distance - 8.0) * 0.3
	if turn.world.enemies.hp[turn.enemy] < turn.world.enemies.max_hp[turn.enemy] * 0.5:
		turn.use_ability("acid_spit")
	return true
```

It sets `direction` (1 long: full speed) and `facing`, and starts attacks with `attack()` (the basic one), `cast(id)` (a
telegraphed one) and `use_ability(id)`; each returns whether it started, and keeps to its own cooldown. Returning `false`
leaves the update to the game. The game still does the walking: walls, ledges, the crowd, stuns. `memory` is that
enemy's own dictionary. An enemy far from everyone is updated less often, so count time with `turn.delta`. It runs for
every such enemy, up to hundreds, 30 times a second: keep it short. An enemy of the game takes one too:
`Content.enemies["spider"].behavior = _stalk`.

Since API 1.28 the turn also has at hand where the enemy stands and looks (`position`, `yaw`), how far its basic attack
goes (`reach`), and how fast it is next to usual (`pace`, below 1 while slowed). With `"behavior_apart": true` a busy
server asks the behaviour on several processor cores at once ([performance.md](performance.md#more-cores)). Say so only
of one that keeps to itself: it reads the match, but

- writes nothing except the turn and its `memory`: no other enemy, no member of your script;
- throws no dice (`world.rng`, `randf()`), emits no hooks and touches no nodes (`Player.position` is one:
  `turn.target_position` is not);
- acts only by `attack()`, `cast()` and `use_ability()`. They then return whether it is ready, and it happens right after
  every enemy has been asked; at most one `cast()` or `use_ability()` a turn. An attack that then does not start after
  all (the hook `enemy.telegraph` cancels it) counts as not ready for half a second.

One that breaks this may crash the server, and nothing can check it for you. `_stalk` above keeps to it. Without the
field all is as before: the behaviour is asked on the main thread, one enemy after another, and may do anything.

It and every function it calls also keep to [the rule for code on several threads](#code-that-several-threads-run).

#### Code that several threads run

Godot 4.8 crashes, now and then, when several threads run an operator for the first time at once and it does not know the
types of both sides when the script is compiled ([godot#124010](https://github.com/godotengine/godot/issues/124010)).
This goes for a `behavior_apart` behaviour and for every function you give to `WorkerThreadPool` or
`LevelTerrain.each`, a lambda too. There:

- give the type to what comes out of an `Array`, a `Dictionary` or a `Variant` before an operator meets it:
  `var top: float = rise[3]`, `float(memory.get("waited", 0.0)) > 1.0`;
- instead of `x == null` ask `is_instance_valid(x)` of an object and `typeof(x) == TYPE_NIL` of anything else;
- instead of `%` and `/` between whole numbers, typed or not, write `posmod(a, b)` (never negative, unlike `%`) and
  `int(float(a) / b)`, and for a `Vector2i`, `Vector3i` or `Vector4i` do so component by component. Only exported
  release builds crash on these two, the editor never does, so a try in the editor shows nothing;
- write `if` / `elif` instead of `match`.

**Abilities.** `"enemy_range": 15.0` on an ability lets any enemy that carries its item use it, on its cooldown, at the
nearest player within that distance. `use` then gets `{"kind": "enemy", ...}` as the caster: `world.ref_aim(caster)`
points at the target, and `world.shot_ray(caster, origin, dir, range).body` is the player it hits. `play`, `predict` and
mana are for players only; clients see the enemy's attack animation and hear the ability's `sound`.

### Squads and heads

Since API 1.31 (before, the mod Warband). In every run the game's enemies think (`mods/core/warband`); only the run modifier
`mindless` leaves that out, for four times as many of them. Nobody has any more health or damage for it.

| What they do | What it means for the players |
| --- | --- |
| **Squads** of up to 12 gather out of reach, close a ring and strike together | A few seconds before every strike, and it can be heard coming |
| **Waves.** Two squads strike at a time, three while the hero is open; the rest wait behind them, each on its own side | Break one and the next takes its place |
| **Falling back.** A squad that has lost more than half leaves for 3 s and comes again | Finish it, or it is back |
| **Dodging.** The light ones sidestep about every other shot from far away, never one from close by | Let them come nearer |
| **Leading.** Shots and blows on the ground go where the hero will be. The shots are no faster for it | Change direction |
| **Volleys.** Shooters fire by threes, a volley every 0.8 to 1.3 s | Neither stand still nor run straight |
| **Learning.** Those who fall in heaps stand up to 60% wider; those shot down while they wait do so up to 70% less; a lead that misses is changed for another | What worked on one planet works less on the next |

They know each hero (`heroes.gd`): how far to stay, what has to be spent before he is open, whom the director sends more of.
A hero of a mod is judged by their abilities. A boss chooses its attacks instead of drawing them, by what reaches the hero, what has
hit so far and what it has not used for a while, chains up to three and is then out of breath. The first three bosses have two
attacks more each for it (`attacks.gd`).

**An enemy of a mod** finds its place by its definition: a shield goes first, a heavy one straight, a light one round, one that
shoots keeps off. One with a [behaviour](#enemy-behaviour) of its own keeps it and is only held back, sent in and kept out of harm;
all behaviours run on the main thread then, `behavior_apart` or not. One whose definition names a `flock` or `tactics` is left out:
it goes by them, as [below](#moods-and-swarms), and no squad counts on it. `"warband": true` or `false` says so whatever else is
named, for a boss too: a boss that is left out draws its attacks. A single enemy that a mod leads itself leaves its squad while
`world.enemies.tactics.on[slot]` is 0 (set it back to 1 after); `tactics: "none"` keeps a whole kind at 0.

```gdscript
api.enemy({"id": "gnat", "flock": true})                            # keeps to its flock
api.enemy({"id": "guard", "tactics": {"flee": 0.0}, "warband": true})  # thinks; its tactics count under "mindless" only
Content.enemies["spider"].warband = false                           # an enemy of the game goes by its flock again
```

The hook `warband.hero` is what they know of a hero, asked once a player and hero:

```gdscript
api.on("warband.hero", func(ctx: Dictionary) -> void:
	if ctx.character == "mymod_archer":
		ctx.profile.answers = ["mymod_volley"]  # while all of these are away, they rush
		ctx.profile.ring = 15.0                 # metres at which they gather
		ctx.profile.screen = true)              # the light ones hide behind the broad
```

A boss with a head weighs its attacks by the hero as well, and by what has hit them so far; the hook `boss.choose` and
`"chains"` work on it as on any other ([How a boss chooses](#bosses-and-finales)).

The old mod Warband does not run beside this game: it would teach everybody a second time.

### Moods and swarms

Since API 1.19. This is how enemies fight in a run with the modifier `mindless`, and in every run those that are left out of
the [squads](#squads-and-heads). An enemy does not walk straight at a player. Alone or in small numbers, each is in a **mood** for a few seconds and then
picks another, each on its own clock: it presses on, circles, follows without striking, hangs back for an angle, a ranged
one moves between its shots, a flyer drifts and swoops. A player who runs straight at one may send it off for a moment.
From `enemy_swarm_from` (8) enemies round one player they go by one plan instead: some press, some go round the sides and
back, some hold off; waves of attack take turns with short lulls in which all draw back and circle the same way, and each
change spreads from one of them to the rest. All of it is decided on the server; clients see only where enemies are.

From `enemy_horde_from` (40) after one player there are no tactics at all: the **horde** rushes straight in, with no
moods, roles, waves or lulls, and costs nothing more however big it gets. It stops being one below three quarters of that.
Past a few hundred enemies the counts are estimates from a sample of them.

With more than `world.enemies.horde_live` (600) enemies alive the server also simulates a horde more coarsely the
deeper in the crowd an enemy is (see [performance.md](performance.md#a-horde-of-thousands)). That touches only plain
melee walkers and climbers: an enemy
with a behaviour, an elite, a boss, a flyer, a shooter, one with an owner, an attack of its own, an aura, an effect or a barrier
takes the full step, and whatever is done to one (a hit, a push, fire, a hold) wakes it at once. A mod that writes
`world.enemies.pos` or `vel` itself calls `world.enemies.wake(slot)`, or the enemy may take up to 0.2 s to go on from
there. `world.enemies.horde_full`, `horde_near` and `horde_deep` (600, 600, 500) bound how many plain members of hordes
are simulated a step in full, in full now and then, and cheaply: smaller is cheaper and coarser.
`world.enemies.horde_after(peer)` says whether there is a horde after that player.

An enemy going for another enemy or an entity ([sides](#sides-and-allies)) has its moods against that one, but no swarm or horde forms
round it, and nothing but a player can scare it off. One that fights for the players has no tactics at all.

`tactics` of an enemy changes any of it, every field optional:

```gdscript
api.enemy({"id": "stalker", "tactics": {
	"moods": {"press": 2.0, "angle": 3.0, "my_pounce": 1.0},  # mood id -> weight, instead of the moods' own weights
	"time": 1.5,     # its moods last this many times as long (0: none)
	"flee": 0.0,     # chance to run off when charged, instead of the "enemy_flee_chance" rule
	"swarm": 0.5,    # share of them that join a swarm's plan; the rest keep to their moods
	"roles": {"press": 0.2, "flank": 0.8},  # how a swarm of them splits: "press", "flank", "hold"
	"bend": 2.0,     # how crooked its paths are; 0: straight
}})
api.enemy({"id": "drone", "tactics": "none"})  # straight at its target
Content.enemies["spider"].tactics = {"roles": {"flank": 1.0}}  # an enemy of the game, with "warband" false or "mindless" on
```

Bosses have none. An enemy with a `behavior` has none while the behaviour takes the update (returns `true`), and none is
in a swarm's count. They are also left alone while they find their way round something, climb a wall, hunt a player up
high, or guard a camp that sleeps.

**A mood of your own.** `steer` is called on the server a few times a second while the mood lasts. It gets the same
`EnemyTurn` as a [behaviour](#enemy-behaviour), with `direction` already holding where the game would go by itself:

```gdscript
api.mood({"id": "my_pounce", "seconds": [1.0, 2.0], "strikes": true, "haste": 1.2, "steer": _pounce,
	"weights": {"melee": 1.0}})

# Sideways, then straight in.
static func _pounce(turn: EnemyTurn) -> void:
	var to := turn.to_target()
	turn.direction = to.cross(Vector3.UP) * turn.side if turn.mood_time < 0.6 else to
	turn.facing = to
```

| Field | Default | |
|---|---|---|
| `id` | | The game's: `press`, `circle`, `follow`, `angle`, `flee`, `reposition`, `drift`, `swoop`; the same id replaces one |
| `steer` | | `func(turn: EnemyTurn) -> void`. It must outlive the registration: a `static func`, or a method of an object your mod keeps |
| `seconds` | [2, 4] | Least and most it lasts (times `enemy_mood_time` and the enemy's `time`) |
| `weights` | {} | Kind of body (`melee`, `ranged`, `flyer`) -> weight, for enemies that name no `moods` |
| `strikes` | true | Whether the basic attack is started. One that does not never follows another such, and ends when the enemy is hurt |
| `haste` | 1 | A melee enemy's basic attack comes round this many times as fast in it |
| `on_charge` | false | Taken only when a player runs straight at the enemy |

Beside what a behaviour has, a mood's `turn` holds `side` (-1 or 1: the way round it goes; set it to turn round),
`reach`, `keep` (the range a ranged one likes, 0 for melee), `mood_time` (seconds in the mood) and `lift` (set it to
bring a flyer lower or higher, metres). `attack()` is not for a mood: the game starts the basic attack. In a mood that
strikes, a melee enemy whose bite is ready goes straight in from within 2.5 times its reach, whatever `steer` said.

`world.enemies.tactics` tells and changes: `mood_of(slot)`, `set_mood(slot, id, seconds)`, `role_of(slot)` (in a swarm),
`plans` (peer -> the swarm's plan), `horde` (peer -> true while that player's enemies are one; only those are in it, and
`set_mood` does not hold on them). The hooks `enemy.mood` and `enemy.swarm` see and change each mood taken up and each
wave and lull. The rules `enemy_mood_time`, `enemy_flee_chance`, `enemy_swarm_from`, `enemy_horde_from`,
`enemy_wave_time` and `enemy_lull_time` set the common numbers (see [Dials](#dials)).

### Swarm minds

Since API 1.23. Like the moods, this is for a run with the modifier `mindless` and for those left out of the
[squads](#squads-and-heads). Whoever gives a kind a behaviour in the middle of a match calls `world.enemies.mind.read_kinds()`. Enemies of a **swarming kind** that are near each other and after the same player are one swarm with one mind: one look
for what is in the way and one decision for all of them, taken a few times a second. The pack animals of the first planet
(`spider`) and the coast's swarm (`coast_hopper`) are such kinds. From `enemy_flock_from` (8) of them, no further apart
than `enemy_flock_link` (3.5 m), they move as a flock: each keeps apart from the others, keeps to its half of the swarm
and goes the way that half goes, and weaves a little on its own; the swarm opens to both sides as it closes in, so it
comes at its player from two sides. A swarm has at most 40; a bigger crowd is several. It decides:

| Decision | When |
|---|---|
| `come` | closing in, opened out to both sides |
| `surge` | enough of it is near: all go in |
| `circle` | in a lull of the swarm's waves (above), whose roles and bites stay in force |
| `scatter` | it lost a third of itself at once (`enemy_flock_losses`): it flies apart |
| `gather` | after that: it draws together, then comes again |
| `rush` | in a horde: straight at the player, with no tactics, as above |

Up against its player a member gives way and sidles while its bite is not ready. It costs the server less than a single
enemy: beyond a few metres of its player it takes the cheap step of a horde, further off only every other one, and it
thinks of its way five times a second rather than at every step. While the server is loaded (`server.load`,
`ctx.flock`) the mind takes more of them: any plain melee kind, smaller groups, members that think less often; fewer
spawn only after that. Elites, bosses, enemies with a
`behavior` (the natives' army), guards of camps, those on another [side](#sides-and-allies) and those with `tactics`
"none" never join. Nothing more goes over the network.

```gdscript
api.enemy({"id": "gnat", "flock": true})  # a swarming kind of your own
api.enemy({"id": "rat", "flock": {
	"cohesion": 1.5,  # how strongly it keeps to its half of the swarm
	"align": 0.5,     # how much it goes the way the others go
	"wander": 2.0,    # its own weaving
	"wings": 0.0,     # how far the swarm opens to both sides (0: straight in)
}})
Content.enemies["spider"].flock = false  # an enemy of the game
```

The hook `enemy.flock` sees each change of a swarm's decision and may change `decision` and `seconds`:

```gdscript
api.on("enemy.flock", func(ctx: Dictionary) -> void:
	if ctx.decision == "scatter":
		ctx.decision = "surge")  # a swarm that never breaks
```

`world.enemies.mind` tells and changes: `decision_of(slot)`, `swarm_of(slot)` (`members`, `centre`, `peer`),
`decide(swarm, decision, seconds)`, `swarms` (id -> swarm). The rules `enemy_flock_from` (0: no swarm minds),
`enemy_flock_link`, `enemy_flock_wings`, `enemy_flock_losses` and `enemy_flock_bite` set the common numbers.

### Enemy deaths

Without a word about it, a dead enemy burns away in pieces, like paper (`src/client/enemy_burn.gd`). An animated model
with a `death` clip of its own plays that instead, lies there for a while and only then burns. `death` changes it:

- `"burn"`: burns at once, even if the model has a `death` clip;
- the name of a clip of the model: plays that one;
- `"none"`: is gone at once.

Unless it is a boss, the body is thrown by the blow that killed it: it tumbles, lies where it lands and then
burns (`src/client/body_throw.gd`, since API 1.12). A model with a `death` clip slides instead of tumbling.

`death_view` draws a death in code instead, on the clients. It gets `def_id`, `position` (the feet), `yaw`, `scale`,
`elite` (id or empty), `blow` (the way the killing blow went, zero if unknown) and `force` (0 light to 2 heavy); return `true` when the game should show nothing of its own, `false` to add to it:

```gdscript
api.enemy({"id": "bomber", "death_view": _pop})

func _pop(world: World, death: Dictionary) -> bool:
	Fx.shockwave(world, death.position, 3.0 * death.scale)
	return true
```

For an enemy of the game: `Content.enemies["spider"].death = "none"`, also from a `client` mod.

**A body that stays** (since API 1.35). `world.lay_body(def_id, clip, at, yaw, since = 0.0, size = 0.0)`, on a client,
lays the model of an enemy type where you say as a body of no enemy: it plays `clip` once and holds its end, neither
burns nor is pushed out by the other dead, and goes with the level. `size` is times its model, 0 for the definition's own:
a death view passes its `death.scale`, so that a boss that died bigger lies bigger. Move it by the `at` and `yaw` of what
it returns; `world.body_lies(body)` says whether it is still there. Null means the model is not loaded yet: ask again on
a later frame. Let the `death_view` that lays it return true: the ordinary body is not drawn then.

### Who lives where

Each planet has its own creatures. `"fauna"` of a planet names them with their weights, as `"weather"` names its
weathers: of the enemies with `"faction": "fauna"` only those named are bought there, at those weights. Enemies of other
factions (the army, a mod's machines) and of none go everywhere, at their own `weight`. A planet without a list, like the
first one, has every enemy at its own `weight`; so give a creature `"weight": 0.0` when it lives only where it is named.
(Since API 1.16.)

```gdscript
api.planet({"id": "ice", "fauna": {"frost_tick": 1.0, "yeti": 0.3}})  # no spiders, wisps or golems there
api.fauna("ice", {"spider": 0.2})             # one more on a planet, the game's or another mod's ("" is the first)
api.fauna("ashen_coast", {"coast_hopper": 0.0})  # one less
```

`api.fauna` outweighs the planet's own list. The hook `level.fauna` changes `weights` for one level, after all of that:
it is how a mod would have the coast's creatures come home with the party (`ctx.stage` counts the levels of a run).
The game does not: on every turn of the [journey](#the-journey) each planet keeps its own, and what grows is the
difficulty. `world.director.weight(def)` is the answer for the level being played, on the server.

The game's coast (`mods/core/coast_fauna.gd`, a file to copy from) has the hopper, the grabber and the spitter.

**Water.** `water` on an enemy makes the sea matter to it:

```gdscript
api.enemy({"id": "eel", "water": {
	"speed": 1.4,        # share of its speed kept in water, instead of the slowing of the tide
	"dry": 0.5,          # ... and out of it
	"effect": "sea_fed", # an EffectDef it is under while its feet are in water
	"tide": false}})     # true: also wherever it is while the sea is coming or in
```

In water means the tide over its feet, or a river or a pool. Players see the effect's colour on it, so what the sea
does to a creature is seen.

### Factions, shields, auras and alarms

The natives' army of the game is made of these; it is all in `mods/core/army.gd`, a good file to copy from
(since API 1.11).

**A shield.** `guard` on an enemy makes it cover itself and those behind it: a direct hit of a player coming from its
front loses `reduction` of its damage. The shield turns with the enemy, so turn it slowly in a `behavior` and players
get round it. Damage over time goes through, and a stunned or flung bearer covers nobody.

```gdscript
api.enemy({"id": "wall", "guard": {"angle": 65.0,  # half angle of the front, for hits on the bearer itself, degrees
	"width": 3.2, "reach": 5.0,  # of the shield, and how far behind it others are covered, metres
	"reduction": 0.75, "sound": "army_block",
	"vfx": "burst", "look": {"color": Color(0.3, 0.9, 1.0), "size": 0.7}}})  # an effect and what it is told
```

**An aura** is a pulse every few seconds that heals and strengthens the enemies round its owner (bosses and other aura
bearers are left out):

```gdscript
api.enemy({"id": "drummer", "aura": {"every": 4.0, "radius": 9.0, "count": 12,
	"heal": 0.08,  # share of each one's full health
	"effect": "rallied", "duration": 4.5,  # an EffectDef
	"sound": "army_rally", "vfx": "shockwave", "look": {"duration": 1.6},
	"rooted": 0.6}})  # seconds the bearer stands for it
```

**Alarms.** `faction` names an enemy's side. An alarm goes up once a run, when difficulty reaches it: from then on the
director buys the factions it wakes, and picks others more or less often. Players hear its `sound` over the whole map,
see `message_key` on the HUD, flares rising and a mark by the difficulty. It stays up until the run ends: on the
[planets after](#the-journey) the director buys what it woke from the first moment, the planet being warned (its `squad`
and message come only as it goes up).

```gdscript
api.alarm({"id": "machines", "difficulty": 3.0, "factions": ["machine"], "weights": {"fauna": 0.5},
	"squad": {"spider_bot": 2}, "per_player": 0.5,  # come at once as it goes up, paid out of the director's credits
	"message_key": "ALARM_MACHINES", "sound": "alarm_horn", "color": Color(0.3, 0.9, 1.0), "flares": 6})
api.enemy({"id": "spider_bot", "faction": "machine"})  # not bought before the alarm
```

An enemy without a faction, or of one no alarm wakes, is never held back. The game's alarm is `natives`
(`Content.alarms["natives"].difficulty = 1.5` brings the army sooner; its enemies still have their own
`min_difficulty`), the factions are `fauna` and `army`, and the rule `alarm_difficulty_scale` moves every alarm.
On the server `world.director.alarms.raise(id)` raises one now; hooks `alarm.raise` (change the `squad`, or cancel)
and `alarm.raised`. Hooks `enemy.guard` and `enemy.aura` see each blocked hit and each pulse.

## Sides and allies

Every combatant is on a side (since API 1.18). `""` is hostile, as all of the game's enemies are; `"players"` fights
with the players; any other string is a faction of its own, hostile to all the rest. It is set by `side` of an enemy
definition, or on the server:

```gdscript
var slot := world.spawn_ally("spider_bot", at, ctx.player)  # -1: no room
world.enemies.set_side(slot, "rats", {})                    # false: no such enemy, a boss, or no room
world.enemies.side_of(slot)                                 # "", "players" or the faction
world.enemies.owner_of(slot)                                # {"kind": "none"} for none
```

(`faction` is something else: the side an [alarm](#factions-shields-auras-and-alarms) reads. A boss takes no side.)

**What it changes.** Enemies go for the nearest of the players and of the other sides' enemies (those within 25 m).
Melee, rays, chains, projectiles, blasts and telegraphed attacks hit the other sides and pass their own; auras, vines
and shields work for their own side. The players' attacks, aim assist and hit markers pass over allies, and damage
and harmful effects do not reach them, unless friendly fire is on. Allies never hurt players.

**Kills.** A kill by an ally counts for its `owner`: `enemy.killed` names the player as the `attacker` (and
`tags.ally` the slot), gold is shared and the run's numbers count it. Enemies killing each other pay nobody. An ally
that falls is no kill and pays nothing: the hook is `ally.died` (`world, attacker, enemy, def_id, position, owner`),
not `enemy.killed`. To end one yourself, deal it damage from `{"kind": "none", "id": 0}`.

**What an ally does** with an owner: it follows, fights what comes within 18 m (and no further than 25 m from the
owner), and appears beside them when left 40 m behind or stuck. While the owner is down it keeps by the nearest
living player; without an owner it holds its ground. A sleeping camp is left alone. A `behavior` still decides
first: with something to fight it gets its turn as any enemy does (`turn.target` is below 0 when it is an enemy,
`turn.target_body()` names it).

**Limits.** At most `ally_max` (a [rule](#rules), 40) allies at once; they do not count against the director's limit
of enemies, so they never starve a run of them. An ally holds no camp, altar or objective, and goes with its level.
An owner who reconnects gets their allies back.

**The hook `enemy.target`** (server: `world, enemy`, mutable `target`) sees each choice, about five times a second per
enemy, and only while somebody listens. Bosses keep to the players, though their attacks hit allies too.

```gdscript
api.on("enemy.target", func(ctx: Dictionary) -> void:
	if ctx.world.enemies.side_of(ctx.enemy) == "players":
		return
	if ctx.world.ref_stacks(ctx.target, "my_scary_mask") > 0:
		ctx.target = {"kind": "none", "id": 0})
```

**Stealth, taunts, decoys.** `world.set_targeting(body, data, source)` changes how enemies see a player or an enemy.
`hidden`: nobody goes for it. `weight`: how much more it draws than others (2: from twice as far). `{}` takes back
what `source` said; sources add up. All of it is cleared with the level and a new run.

```gdscript
world.set_targeting(ctx.player, {"hidden": true}, "my_mod:cloak")
world.after(6.0, func() -> void: world.set_targeting(ctx.player, {}, "my_mod:cloak"))
world.set_targeting({"kind": "enemy", "id": doll}, {"weight": 4.0}, "my_mod:decoy")
```

Clients are told of every side, late joiners included: an ally wears the players' neon, its bar says so and carries a
sign (and stays with enemy bars off), the minimap draws it as a square of its own.

## Teams

Teams of players (since API 1.18). A mod registers them, a [mode](#game-modes-and-levels) names which it is played with:

```gdscript
api.team({"id": "duel_red", "color": Color("#e8503a"), "mark": "triangle"})
api.team({"id": "duel_blue", "color": Color("#3a8fe8"), "mark": "square"})
api.mode({"id": "duel", "teams": ["duel_red", "duel_blue"], "team_choice": "pick"})
```

A team has `id`, `name_key` (`TEAM_<ID>`), `color`, `mark` (the shape that tells it apart without colour: `circle`,
`triangle`, `diamond`, `star`, `square`, `hexagon` or `cross`) and optionally `blind_colors`, as a damage type does. It
belongs in a `both` mod.

| Mode field | Meaning |
| --- | --- |
| `teams` | The ids of the teams the mode is played with |
| `team_choice` | `"auto"`: the server deals and keeps them even; `"pick"`: everybody chooses in the lobby |
| `keep_teams` | `true`: teams stay into the next run; otherwise they are dealt anew |

The server may move anybody at any time, in any mode: `world.set_team(peer, "duel_red")` (`""`: none).
`world.team_of(peer)` and `world.team_members(id)` answer on both sides. Teams are told to every client and to late
joiners, and a player who reconnects comes back to theirs.

**Who is hostile.** `world.hostile(a, b)` (body references) is the one answer, and everything asks it: teammates never
hurt each other and members of other teams always do, whatever `friendly_fire` says. With no team on either side it is
as ever. This holds for damage, harmful effects, melee, rays, projectiles, thrown weapons, blasts, chains, items and
aim assist. An [ally](#sides-and-allies) and an [entity](#entities) of the players belong to their owner's team: they
fight the other teams and what is theirs, and are spared by their own. Heals and buffs reach one's own only, and only a teammate can revive.

A mode with its own hits asks the same: `if world.hostile(caster, body): ...`, and `world.chain_bodies(caster, at,
reach, jumps, skip)` is `chain_targets` through hostile players too.

**Kills of players.** `player.killed` (`world, player, attacker, tags, effects`) comes when another player, or their
ally, brought somebody down. Items' kill triggers count it between teams, and everybody reads who did it.

**Where players appear, and coming back.** `player.place` (`world, player, reason`: `"start"`, `"respawn"`, `"level"`,
`"flight"` or `"joined"`; mutable `position, yaw`) moves them. `world.respawn(player, {"delay", "position", "health"})` brings a
dead player back after a countdown on their screen; the run is not lost while somebody is on the way.

```gdscript
api.on("player.died", func(ctx: Dictionary) -> void: ctx.world.respawn(ctx.player, {"delay": 5.0}))
api.on("player.place", func(ctx: Dictionary) -> void:
	if ctx.world.team_of(ctx.player.id) == "duel_red":
		ctx.position = Vector3(-40.0, ctx.position.y, 0.0))
```

**Winning.** `world.finish_run(true, "duel_red")` ends the run with one team (or a list of peers) winning. The end screen
says who won and shows the players by team, and only the winners' profiles record a win.

**What is per team** is a [rule](#rules) the mode or the mod may change:

| Rule | Default | What it is |
| --- | --- | --- |
| `team_gold` | 1 | Gold of kills and objects is shared by the team that earned it |
| `team_items` | 1 | Items are passed and shared within a team only |
| `team_pings` | 1 | Pings are seen by one's own team only |
| `team_health` | 0 | 1: the health of other teams is shown |

**What players see:** the team's colour and mark on name plates and the minimap, an outline round other players, their
own team in the teammate list, a team channel in the chat, and the team in the lobby and on the end screen. The
colour-blind palettes apply, and the mark and the name say it without colour.

`tools/tests/mods/example_arena` is two teams against each other: each at its own end, the fallen back after five seconds, the
first to the lobby's score wins.

## Camps

A camp stands on a level from its start: guards that stay round it, a core that calls more of them while the camp is
fighting, and a locked cache that opens once all are dead. The game's nests and outposts are in `mods/core/camps.gd`
(since API 1.11).

```gdscript
api.enemy({"id": "totem", "health": 400.0, "speed": 0.0, "weight": 0.0,  # weight 0: the director never buys it
	"control_resist": 100.0, "behavior": func(_turn: EnemyTurn) -> bool: return true})  # it stands and does nothing
api.map_object({"id": "totem_cache", "model": "models/chest.glb", "mark": "", "cost": 0.0, "per_player": true,
	"rarities": {"green": 80.0, "red": 20.0},
	"can_use": func(_w: World, _p: Player, o: Dictionary) -> String:
		return "" if o.state.get("open", false) else "HUD_CAMP_LOCKED"})
api.camp({"id": "grove", "count": 2, "core": "totem", "guards": {"spider": 8}, "cache": "totem_cache", "gold": 40.0,
	"reinforce": {"every": 10.0, "squad": {"wisp": 2}, "max": 4, "waves": 3, "sound": "army_rally"},
	"color": Color(0.3, 0.9, 1.0), "mark": "nest", "cleared_key": "CAMP_GROVE_CLEARED"})
```

| Field | Default | What it is |
|---|---|---|
| `count` | 1 | How many a level gets (times the rule `camp_count_scale`) |
| `planets` | [] | Planet ids it stands on (`""`: the first). Empty: wherever some of its guards of the fauna [live](#who-lives-where); a camp with none of those, anywhere |
| `min_from_start`, `spacing` | 35, 35 | Metres from the middle of the map and from another camp |
| `guards`, `per_player` | {}, 0.5 | Enemy id -> how many; that share more for every player after the first |
| `core` | "" | The thing in the middle, an enemy; the camp is cleared when it and every guard are dead |
| `radius`, `wake`, `leash` | 6, 22, 32 | Ring they stand on; how near a player wakes them (so does hurting one); how far they go |
| `cache`, `gold` | "", 0 | MapObjectDef of the reward; currency at difficulty 1 shared as the camp is cleared |
| `reinforce` | {} | `every`, `first`, `squad` (id -> count), `max` alive at once, `waves` in all, `sound`, `vfx`, `look` |
| `color`, `mark` | orange, "nest" | Its minimap mark ("nest" or "outpost"), shown once a player has come within 45 m |
| `name_key`, `cleared_key` | `CAMP_<ID>`, `CAMP_<ID>_CLEARED` | Translation keys |
| `placement` | — | `func(level, rng) -> Variant`: where its middle goes, null to leave it out |

To change the game's camps: `Content.camps["outpost"].count = 4`. Camps appear only in modes with a director, and
together put at most a third of the server's enemy limit on the map: where the guards `per_player` asks for would not
fit, every camp gets the same share of them (never fewer than two while they fit at all). A
guard waits at the strength of the run's start and is brought up to the present difficulty (health and items) as
its camp first wakes. On the server, `world.camps.list` holds the camps of the level and
`world.camps.add(id, position)` puts one more, from a `camp.place` handler. Hooks: `camp.place` (move, change or
cancel), `camp.call` (change the `squad` the core calls), `camp.cleared`.

## Level pieces

The level is assembled from pieces, and a mod adds its own with `api.level_piece` or, for a folder with a
`blocks.json` and its models, `api.level_blocks`. The format and the rules are in
[level-blocks.md](level-blocks.md); a mod with pieces has to be `both`, the server and the clients build the
same level. The smallest piece is a height field:

```gdscript
var heights := PackedFloat32Array()
heights.resize(11 * 11)  # a 1 m grid over one 10 m block; the border must stay 0
for j in range(3, 8):
	for i in range(3, 8):
		heights[j * 11 + i] = 1.2  # a low mound in the middle
api.level_piece({"id": "my_mound", "size": [1, 1], "weight": 2.0, "tags": ["terrain"], "heights": heights})
```

## Projectiles

A projectile flies instead of hitting at once. The server simulates it; clients get only the launch and fly
it themselves, so a projectile costs one network event, not a stream of positions.

```gdscript
api.projectile({"id": "acid", "speed": 15.0, "gravity": 14.0, "radius": 0.25, "life": 4.0,
	"damage_type": "physical", "splash_radius": 1.6, "effect": "poison", "effect_stacks": 2,
	"color": Color(0.6, 1.0, 0.15)})
```

Fields: `speed` (m/s), `gravity` (0 = straight; above 0 the shooter lobs it), `radius`, `life` (s),
`damage_type`, `effect` / `effect_stacks` / `effect_duration` (applied on hit), `splash_radius`
(> 0: bursts on landing and hurts everyone in range), `color`, `hit_sound` (played where it hits), `mark` (what it leaves on the ground),
`comes_back` (turns back to its shooter at the end instead of vanishing) and `return_speed`.

How it looks in flight: `shape` is `"ball"` (the default) or `"rock"`, an irregular faceted stone that tumbles;
`glow` is how bright it shines (8 by default, for shots of light and fire: a ball of flame of `color` with a hot heart
and a torn tail behind it, drawn out along its flight).
`"glow": 0.0` makes a solid thing of `color`, lit like the world, with an ink outline and a shadow. The two are free of
each other: a glowing rock is a lump of lava, a ball that does not glow an iron shot.

```gdscript
api.projectile({"id": "cannonball", "speed": 30.0, "gravity": 14.0, "radius": 0.3,
	"color": Color(0.25, 0.27, 0.3), "glow": 0.0})
```

Two more are looks, effect ids ([Effects](#effects)) a client draws: `impact_vfx` where it hits or bursts, in place of
`projectile_impact` (`args` `radius` of the splash, `dir` its velocity), and `trail_vfx` behind it as it flies, many
times a second (`args` `dir`, its velocity; keep it cheap). `projectiles.explode` takes such an id as its last argument
to draw its burst with (`args` `radius`), in place of the ring and the scorch.

An enemy with `"projectile": "<id>"` becomes ranged: it keeps `preferred_range` from its target, circles it, and
fires when the target is within `attack_range` and in sight; `damage` is the projectile's damage. With an
animated model the shot leaves from the attack's socket when the animation throws it. Projectiles
fired by enemies hit players; sliding (invulnerable) players are flown through.

Items and mods can fire their own from the server; a projectile fired by a player hits enemies:

```gdscript
world.projectiles.spawn("acid", {"kind": "player", "id": peer_id}, from, velocity, damage)
# A last argument {"pierce": 2, "tags": {"source": "my_item"}} lets it through two bodies and adds tags for Combat.deal;
# "proc" is what its hit counts for in Combat.deal (1 by default, 0: no attack); "knock": Vector2(8.0, 3.0) flings the
# players it hits, m/s on along its flight and up (since API 1.29).
# ProjectileMotion.aim(from, to, speed, gravity) gives the launch velocity, Vector3.ZERO if out of reach.
```

### Hooks along the flight

Every projectile, the thrown spear too, goes through the same stages, each a hook (contexts in [Hooks](#hooks)):

1. `projectile.launch`: change its speed, damage, `size` or life, fire more beside it, or cancel it.
2. `projectile.fly`, every tick: bend the flight (homing, spirals, slowing down) or end it with `stop`.
3. `projectile.hit`, at every contact: `fly_on = true` pierces a body, or bounces with a new `velocity`.
4. `projectile.end`: it is about to vanish or turn back; `comes_back` decides which. The place for an explosion.
5. `projectile.back`: its owner caught it.

```gdscript
func _mod_init() -> void:
	api.on("projectile.end", _explode)
	api.on("projectile.hit", _bounce)
	api.on("projectile.fly", _spiral)   # what it hits
	api.on("projectile.draw", _spiral)  # what the clients see


func _explode(ctx: Dictionary) -> void:
	var stacks: int = ctx.world.ref_stacks(ctx.owner, "my_warhead")
	if stacks > 0 and ctx.reason != "lost":
		ctx.world.projectiles.explode(ctx.owner, ctx.by_player, ctx.position, 3.0, 10.0 * stacks)


func _bounce(ctx: Dictionary) -> void:
	var left: int = ctx.data.get("bounces", 2)
	if ctx.target.kind == "none" and left > 0:
		ctx.data.bounces = left - 1
		ctx.velocity = ctx.velocity.bounce(ctx.normal)
		ctx.fly_on = true


func _spiral(ctx: Dictionary) -> void:
	if ctx.projectile == "acid":
		ctx.velocity = ctx.velocity.rotated(Vector3.UP, 3.0 * ctx.dt)
```

- The server decides what is hit. Clients get events only (launched, hit, turned back, gone) and draw the flight
  themselves; the path is never sent. A bend made in `projectile.fly` alone is not seen: register the handler for
  `projectile.draw` too, in a `both` mod.
- `data` belongs to one projectile (on a client, to its picture) and lives as long as it does: count bounces there. A
  `projectile.launch` handler that fires more shots passes `{"split": true}` as the last argument of `spawn` and
  skips shots that have it, or it would never end.
- A projectile hurts each body once on the way out and once on the way back, when it flies through everything.
- A thrown weapon has `id` -1 and `thrown` true. Its ability deals the damage, so `damage` is 0 there (use
  `damage.before`), and it comes back with its owner's reload, whatever `comes_back` says: one still in the air then
  ends with the reason `recalled`. `returning` is only true in its `projectile.back`. A cancelled launch puts it back in
  the magazine. The thrower draws the throw at once, before a `projectile.launch` handler can change it.

## Status effects

```gdscript
api.effect({"id": "frostbite", "color": Color(0.6, 0.9, 1.0), "duration": 4.0, "max_stacks": 3,
	"control": true, "move_speed_pct": -15.0, "damage_per_second": 1.0, "damage_type": "magical"})
```

| Field | Meaning (strengths are per stack) |
| --- | --- |
| `duration` | Default duration, seconds. Applying again adds a stack and refreshes the timer (damage over time at the cap: see `max_stacks`). 3600 or more stands for "until something takes it away": the HUD then shows no seconds (since API 1.25) |
| `max_stacks` | Stack cap, up to 255. A stronger application raises the `power` of all the stacks. Not so with damage over time: there it takes the place of only as many stacks as it brings, adding what it has over their mean `power`, and at the cap a weaker one changes nothing and does not refresh the timer |
| `control` | Crowd control: the target's `control_resist` stat (percent) shortens it |
| `damage_per_second`, `damage_type` | Damage over time, ticked twice a second |
| `damage_percent_per_second` | The same as a share of the body's full health, percent |
| `health_regen_pct` | Change of a player's `health_regen`, percent; -100 in all stops it. Other healing is not touched |
| `move_speed_pct`, `attack_speed_pct` | Negative slows down |
| `armor` | Added armor; negative breaks it |
| `physical_resist` | Percentage points of physical damage blocked on top of armor; negative makes even a body without armor take more. Scaled by `power` |
| `magic_resist` | The same for magical damage, on top of the stat of that name, and for types of your own with `"defence": "magic"` (since API 1.20) |
| `stuns` | No movement, attacks or abilities |
| `sound` | Sound id played where the effect takes hold of a body |
| `color`, `priority` | Tint of an affected enemy; the highest priority wins |
| `mark` | What an affected body leaves on the ground as it goes, see [Marks on the ground](#marks-on-the-ground) |
| `tint` | How far the tint takes over from the enemy's own colours, 0 to 1 (1 by default) |
| `flames` | Little flames in `color` play on an affected enemy or player, whatever tints it |
| `coils` | Threads of liquid in `color` wind round an affected enemy or player, one for every stack, and drip |
| `buff` | Whether the character sheet counts it as good. By default only what does not hurt, slow, stun or take armor or resistance away. The harmful ones show over enemies, see below |

The bar over an enemy shows its harmful effects as signs in `color`: `icons/effect_<id>.svg` (white, like other icons) in your
mod's folder, or a picture `icons/effect_<id>.png` (shown at about 16 pixels: one simple bright shape), or without
one the first letters of the name. The same signs show on the HUD for what the player has. The hook `enemy.bars`
changes the bars themselves.

The name is `EFFECT_<ID>_NAME`; `EFFECT_<ID>_DESC` is optional and says what your code adds to the numbers. Apply from a hook on the server:

```gdscript
Effects.apply(world, attacker, target, "frostbite")  # optional: duration, power, stacks, item
Effects.stacks(world, target, "frostbite")
```

`power` multiplies damage over time, `physical_resist` and `magic_resist`; `item` is the id of the item behind the effect, which the end screen
credits with that damage. Base effects: `burn`, `poison`, `bleed`, `slow`, `freeze`,
`stun`, `armor_break`, `ghostly`, `void_poison`. At most 63 effects can be registered.

## Movement

The player moves by stats, read every physics step: `move_speed`, `move_speed_pct`, `sprint` (> 0 unlocks
sprinting), `speed_up_time` (seconds from a standstill to the walk, and as many from the walk to the run; 0: at once), `slide` (> 0: landing with crouch held slides), `jump_height` (metres the feet rise; 0 takes
jumping away, e.g. for a difficulty modifier) and `extra_jumps`. The owning client predicts its own movement
with the same stats, so a `stats.compute` handler that changes them belongs in a `both` mod: from a `server`
mod the client would mispredict and keep getting pulled back.

Without items a body can only walk. Sprint, jump, slide and the strafe (the `dash` ability) are movement
skills the game gives every character as hidden items (`skill_sprint`, `skill_jump`, `skill_slide`,
`skill_dash` in core):

```gdscript
api.item({"id": "skill_jump", "hidden": true, "innate": true, "stats": {"jump_height": 1.5}})
```

| Field | Meaning |
| --- | --- |
| `hidden` | Not shown as an item: not on the HUD's item strip, among the items of the character sheet or as a pickup. One that is in a pack still shows in the item browser and under "Врождённые способности" in the sheet, and on the ability bar if it grants no ability: put what your characters start with into the pack `innate`, with the rarity `innate`. Chests and enemies don't get it unless `chest_allowed` / `enemy_allowed` say so; with `levels` a new level of the hero can raise it (see [Levels](#levels)) |
| `innate` | Every character starts every run with one copy, besides its own starting items |

`sprint_pct` (since API 1.29) makes the sprint alone faster. `"without": ["skill_slide"]` on a character keeps it from getting one of them. To take a skill away from everyone, replace its item with one without the stat; to change it, edit the
item's `stats` (`Content.items["skill_jump"].stats["jump_height"] = 2.0`).

A body with the `sprint` stat that has been on the move for `AUTO_RUN_DELAY` seconds runs by itself; the sprint
button skips the wait. `api.movement({"auto_run_delay": 0.0})` makes everybody run at once, a huge number leaves
running to the button.

Crouch (Ctrl by default) halves the walking speed on the ground. Landing with it held (falling at least
`PlayerMotor.SLIDE_MIN_FALL` m/s) turns into a slide if the body has the `slide` stat: the way it was
going, speeding up by `SLIDE_ACCEL` per second to the speed it had plus part of the fall, between
`SLIDE_MIN_SPEED` and `SLIDE_MAX_SPEED`. The slide lasts while crouch is held, turns a little with the
movement keys and fades to the crouching walk. Its speed outlives it: a jump out of it keeps it in the air,
letting go of crouch runs it out along the ground. After a slide no landing starts another one for
`SLIDE_REST` seconds (`motor["slide_rest"]` is what is left), so jumping from slide to slide does not pay.

A jump within `HOP_WINDOW` seconds of landing (or pressed just before it) while moving and not crouched is a
bunny hop: it adds `HOP_GAIN` m/s, up to `HOP_MAX_MULT` times the walking or sprinting speed.

**Numbers.** `api.movement({"gravity": 12.0, "air_accel": 40.0})` changes them for everybody; the names are the keys of
`PlayerMotor.TUNING`. To let items change one, register a stat of that name with the game's value as its default
(`api.stat({"id": "gravity", "default": 24.0, "min": 1.0})`): then each body goes by its own.

**Walls and ceilings** (since API 1.16). `surface_walk` (> 0) lets a body run on them (`SurfaceWalk`): it takes hold of a wall it walks,
jumps or leaps into and of a ceiling it jumps up to, goes round inner and outer edges with the same key held, and is back
to the ordinary step on something flat. A jump pushes off, crouch lets go, a blow or a dash throws it off. Such a body is
lower (`SurfaceWalk.BODY_HEIGHT`) wherever it stands. `SurfaceWalk.normal(player.motor)` is the surface it is on, zero on
the ground, on clients too; aim from `player.eye()`, not from `PlayerMotor.aim_origin`, which knows no walls.
On the ground its legs carry it over whatever is lower than `SurfaceWalk.STEP_UP`: it rises before a bump and comes down
behind it without losing speed.
`SurfaceWalk.leap(motor, direction, speed, seconds)` in an ability's `predict` flies it straight on until it meets
something, and there it holds on.

Such a body also holds on to teammates (`TeammateHold`, since API 1.19): when it jumps or leaps into one or comes down on one, never by
running into one. It crawls over them with the movement keys, is carried wherever they go, pushes off with a jump and lets
go with crouch; it lets go as well when the carrier dies, leaves or is moved to another place. The carrier feels nothing of
it, their friendly fire goes past the rider, and the rider is drawn see-through to them. `TeammateHold.carrier(motor)` is
the peer held on to (0: nobody); `SurfaceWalk.normal` stays zero there, so what counts hanging on walls does not count it.
The rule `climb_teammates` (0) turns it off.

**Flight** (since API 1.20). `flight` (> 0) lets a body hang in the air instead of falling: the jump key held takes it up,
crouch down, without them it keeps its height, and it moves in the air as fast as on the ground. It neither crouches nor
slides, and a stun drops it. It climbs no higher than `flight_ceiling` metres above what is under it, or, with the
stat `flight_over_land` (> 0, since API 1.30), above the highest ground of the map (`Level.layout.land_top`; buildings do
not count); `flight_climb`,
`flight_sink` and `flight_accel` are the other numbers, all in `PlayerMotor.TUNING`; the first three are stats too, so a
character or an item can have its own. Any item can give it: `"stats": {"flight": 1.0}`. `PlayerMotor.flies(player.stats)` tells who has it, and the model plays its flying clips by
itself. `mods/core/ruda.gd` is a character built on it.

**Moves of your own** (a grappling hook, a wall run) take part in the step itself. The server and the owning
client run every step, and the client runs its latest ones again after each correction, so a handler may only read its
arguments and the level, and change `motor` and the velocity: no effects, no sounds, no random numbers, no enemies.
What a move has to remember goes into `motor`, in fields the mod adds; a variable of the mod would not go back
when the client starts over. The mod has to be `both`.

```gdscript
func _mod_init() -> void:
	api.action({"id": "hook", "bind": "X", "hold": true})  # lang/ru.json: "ACTION_HOOK": "Крюк"
	api.motor_state({"hook_at": Vector3.ZERO, "hooked": false})
	api.on("move.velocity", _pull)

func _pull(ctx: Dictionary) -> void:
	if not ActionDef.pressed(ctx.frame, "hook"):
		ctx.motor.hooked = false
		return
	var body: CharacterBody3D = ctx.body
	if not ctx.motor.hooked:
		var from := PlayerMotor.aim_origin(body.position, ctx.frame[3])
		var to := from + PlayerMotor.aim_dir(ctx.frame[3], ctx.frame[4]) * 40.0
		var hit := body.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))
		if hit.is_empty():
			return
		ctx.motor.hook_at = hit.position
		ctx.motor.hooked = true
	ctx.velocity = body.position.direction_to(ctx.motor.hook_at) * 20.0
```

`stance = "fly"` on a `Player` makes the hero's model fly instead of falling. Draw the rope in `client.tick`, from
`motor`, which clients have for every player. `tools/tests/mods/example_hook` is this mod in full.

`time` in the context of the `move.` hooks (since API 1.18) is the server's clock at that input: the same on both sides
and in a replay. Use it, not `world.run_time`, for a move that goes by the clock (a swinging rope, a pull that pulses).

<!-- move-hooks:begin -->
| Event | Context |
| --- | --- |
| `content.ready` | `side` ("server" or "client"), `reload` (a mod was run again from its folder): every mod has registered, patches and removals are applied (`api.patch`, `api.remove`): read `Content` here, or build what depends on all of it |
| `level.tide` | `level, tide, seed, stage, planet, data`: the tide of a level of a planet that has one (`tide`, mutable: TideClock.DEFAULTS keys; empty it for none); go only by what is in here, or the players will have different seas |
| `tide.changed` | `level, phase, height, time, n`: the sea of the level turned: `low`, `warning`, `rising`, `high` or `falling` |
| `move.before` | `body` (the Player), `frame, stats, motor, delta, cancel`: a player is about to make one step of movement; change `motor` or `body.velocity`, or set `cancel` and move the body yourself. `time`: the server's clock at this input, the same in a replay |
| `move.velocity` | same without `cancel`, plus `velocity` (mutable): what the game made of the keys, gravity, jumps and slides, right before the body moves by it |
| `move.after` | `body, frame, stats, motor, delta`: the step is made; `motor.grounded` is this step's |
| `ability.check` | `world, body` (the Player), `ability` (id), `stacks` and mutable `cancel, mana, cooldown`: a player is about to use an ability, before the charge and the mana are spent. The server and the predicting client both ask, any number of times (the HUD too), so only read what both have and register it in a `both` mod |
| `dials.changed` | `world`: a dial or a rule has been changed (`Dials.of(id)`), on the server and then on every client |
| `weather.choose` | `seed, stage, planet, mood, data, n` (how many came before it), `time` (of the run, when it sets in), `before`, `weather` (id, mutable), `seconds` (mutable; `INF`: it stays): which weather comes next; go only by what is in here, or the players will have different weather |
| `interact.find` | `world, player` (a Player), `candidates` (mutable): the interact key and its hint ask what of a mod's is in reach; append `{position, reach` (metres, 2.5), `hint` (text or translation key), `key` (any value of yours), `use}`, with `use.call(world, player, candidate)` run by the server for the nearest one in reach |
| `objective.changed` | `world, id, objective` (the Objectives entry, {} once removed): on the server and on every client |
| `object.price` | `world, player, object, def_id` and mutable `currency` ("" gold), `price`: what an object costs this player; asked on both sides, so register it in a `both` mod |
| `mods.reloaded` | `id, world` (or null): a mod was run again from its folder (`reload` in the console); build anew what you keep of it |
| `mana.before` | `world, target, source, reason` ("restore": world.restore_mana; "regen": by itself, every input frame, only while somebody listens) and mutable `amount, cancel`: a player is about to get mana. "regen" is predicted by the owning client too: register in a `both` mod and only read what both have |
| `stats.compute` | `stats` (mutable), `base`, `items`, `enemy` (false for a player), `body` (its reference, {} if unknown), `world` (null if unknown); `stats` already holds what effects and `world.set_modifier` add |
| `scene.choice` | `world, scene` (id), `name` (the `id` option), `step` (index), `choice` (id), `player` (body reference): a watcher of a scene picked an answer; on a client for a scene of its own (since API 1.18) |
| `scene.ended` | `world, scene, name, skipped, players` (peers who watched it): a scene is over, run through, skipped or stopped (since API 1.18) |
<!-- move-hooks:end -->

**The game's keys.** A movement hook reads them from its frame with `PlayerMotor.down(ctx.frame, key)` (since API
1.21): `"jump"`, `"sprint"`, `"crouch"`, `"reload"`, `"interact"` while held, `"jump_pressed"` and
`"interact_pressed"` in the one frame of the press. `ctx.frame` is otherwise the game's own and may change.

**Doing something from a move.** A movement hook may only move the body and change `motor`: the owning client runs it
again whenever the server corrects it, so a blow struck there would be struck many times, and on one side only. Count
what happened in a field of `api.motor_state`, and act on the count on the server:

```gdscript
func _land(ctx: Dictionary) -> void:          # move.after: both sides
	if ctx.motor.get("falling", false) and ctx.motor.get("grounded", false):
		ctx.motor.falling = false
		ctx.motor.slams += 1

func _on_tick(ctx: Dictionary) -> void:       # run.tick: the server
	for p: Player in ctx.world.players.values():
		if p.motor.get("slams", 0) > _answered.get(p.peer_id, 0):
			_quake(ctx.world, p)
		_answered[p.peer_id] = p.motor.get("slams", 0)
```

**Keys.** `api.action` adds a key to the settings page: `id`, `bind` (default key, as for abilities; if something has
it, the player has to choose one), `hold`. A `both` mod's key travels with the player's input: `ActionDef.pressed(frame, id)` in the
hooks above, and `action.pressed` on the server for one without `hold`. A `client` mod reads its own with
`Input.is_action_just_pressed(def.action())`. The mods together have room for 24 keys the server knows.
On a gamepad the action takes the button named in `pad` if it is free, else a free one of the d-pad's down, left and
right (the game's quick phrases are on left and its ping on right), else it is on the ability wheel (see "Gamepad"); a `client` mod that reads the key itself gets all of these.

Two stats change the slide, for any item (no item of the base game uses them now):

- `slide_duration_pct`: a slide takes that much longer to lose its speed after speeding up;
- `slide_invulnerable` (> 0): the body is invulnerable for as long as it slides, and the next slide has to wait
  as long as this one lasted, at least `SLIDE_REST`, so longer slides never cover more than half of the time.

`motor["slide_vel"]` is the slide's velocity (zero when not sliding), `motor["slide_time"]` how long it has lasted.

## Abilities

An ability comes from an item; players bind each one to a key (defaults: Q, F, C, V, 1–9).
Enemies use only abilities with an `enemy_range` (see [Enemy behaviour](#enemy-behaviour)); give the items of the others
`"enemy_allowed": false`.

```gdscript
api.ability({"id": "leap", "mana_cost": 12.0, "cooldown": 6.0, "predict": _predict_leap, "use": _use_leap})
api.item({"id": "leap_boots", "rarity": "green", "ability": "leap", "enemy_allowed": false})

# Server and owning client: movement only.
func _predict_leap(motor: Dictionary, frame: Array, _stats: Dictionary, _stacks: int) -> void:
	PlayerMotor.burst(motor, PlayerMotor.move_direction(frame), 20.0, 0.3)

# Server only: damage, effects, spawns.
func _use_leap(world: World, caster: Dictionary, _stacks: int) -> void:
	pass
```

| Field | Meaning |
| --- | --- |
| `mana_cost`, `cooldown` | Cooldown restores one charge |
| `charges`, `charges_per_extra_copy` | Base charges and extra ones per item copy after the first; an item can add some too, see [Levels](#levels) |
| `upgrades` | What its level improves, see [Levels](#levels) |
| `facts` | The numbers its tip and the character selection tell, see [Numbers in the tip](#numbers-in-the-tip) |
| `predict` | `func(motor, frame, stats, stacks)`. Runs on both sides, so it may only read its arguments and change `motor` |
| `use` | `func(world, caster, stacks)`, server only |
| `enemy_range` | > 0: enemies carrying the item use it too, at a player within this many metres |
| `play` | `func(player)`, clients only, looks only (animation, effects). Runs on the owning client when it predicts the ability and on the others when the server reports it. Without it clients show a ring |
| `hold` | Held down, it goes off again whenever it is ready (weapons); otherwise once per press |
| `attack` | A weapon attack: attack speed shortens its cooldown |
| `swing` | A blow made with the whole body: refused during a dash or slide |
| `weapon` | Makes it a weapon of one of the classes, see [Weapon classes](#weapon-classes). `attack` and `hold` are then true by default, and `cooldown`, `use` and `play` come with the class |
| `armed` | Refused while the player has a throwing weapon but none in the hand. Default: the same as `attack` |
| `bind` | Default key: `"mouse_left"`, `"mouse_right"`, `"mouse_middle"` or a key name (`"Q"`). Every hero's dash is on `Q`, the game's own heroes keep their special power on `F` and `mouse_right`, and `E`, `R`, Space, Shift and Ctrl are the game's: the checker tells of two starting abilities on one key |
| `primary` | The attack the stat `extra_rounds` is about. Default: the one bound to `mouse_left`. A throwing weapon holds that many more; any other goes off that many times more by itself, 0.1 s apart (sooner if its cooldown is shorter), free, with 40% of its damage and proc: `use` is called again with a `caster` that carries this `share`, which `Combat.deal` and projectiles count in, and `play` with `player.repeating` true |
| `reach` | Metres it reaches; 0 = not aimed. The test bot uses it |
| `zone` | Radius in metres of the circle the player lays on the ground first, within `reach`: the key shows it, the left button uses the ability there, the right one or the key again cancels. In `use` the place is `world.zone_point(caster, reach)`. 0 = goes off at once |
| `choices` | Since API 1.38. What it can be used as, one at a time: `[{"id": "rail"}, {"id": "mortar", "icon": "mortar_shot"}]`. Held, its key opens a wheel of them, and letting it go uses the one pointed at; a short press uses the last one again (before the first use, the first). In `use` and `play` `player.choice_of(ability_id)` is its number, from 0 on; the other clients are not told it, so show them what was chosen by an effect or an event of your own. `name_key` is by default `ABILITY_<ID>_<CHOICE>_NAME`, `icon` (a picture in the mod's `icons` folder) the choice's id. A bot chooses at random. Not together with `zone` or `hold`. Hex's ultimate is one (`mods/core/hex.gd`) |
| `movement` | A movement skill (the strafe): on the HUD's ability bar it stands after the weapons, in a box of its own (`movement`, see [Changing the interface](#changing-the-interface)) |
| `special` | The character's special: last on the ability bar, after the passives |
| `effects` | Status effects it puts on whoever it hits, `{effect id: stacks}`: its tip describes them. `use` still has to apply them |
| `color` | HUD frame and use effect |
| `sound` | Sound id played when it is used, at the same moments as `play` |
| `vfx`, `animation` | Its own effects and the hero's animation on use, see [Visual effects and hero animations](#visual-effects-and-hero-animations) |

`motor` offers `PlayerMotor.burst(motor, direction, speed, time, hover, windup)` for forced movement (`windup`
seconds of a slow step come first, for a push-off) and
`motor["invuln_time"]` for invulnerability. Texts: `ABILITY_<ID>_NAME`, `ABILITY_<ID>_DESC`.

The server checks charges and mana, spends them and runs `predict` in the same input frame as the
owning client, so the client moves at once and the server agrees. Everything else goes into `use`. `can_use` and the
stats that change costs and cooldowns are described under [Builds](#builds).

### Numbers in the tip

A tip lists what the weapon definition already says (damage, rounds, times, range) and the mana and cooldown. Every
other number goes into `facts`, filled from the constants the code uses, so the two cannot differ:

```gdscript
const DAMAGE := 40.0
const RADIUS := 5.0
api.ability({"id": "nova", "use": _use_nova, "facts": [
	{"name": "damage", "value": DAMAGE},
	{"name": "radius", "value": RADIUS, "unit": "UNIT_METRES"}]})
```

| Key | Meaning |
| --- | --- |
| `name` | Its words are `ABILITY_<ID>_<NAME>`, else `FACT_<NAME>`, with `%s` for the number. The game has `DAMAGE`, `ROUND_DAMAGE`, `CHARGED_DAMAGE`, `CHAIN_DAMAGE`, `RANGE`, `RADIUS`, `DISTANCE`, `TIME`, `STUN_TIME`, `SLOW_TIME`, `JUMPS`, `CHAIN_REACH`, `MANA_HIT` |
| `value` | The number |
| `unit` | A translation key or plain text after it (`UNIT_METRES`, `UNIT_SECONDS`, `%`) |
| `count` | Above 1 it reads `3×7`: so many of them at once |
| `damage` | A blow: in a run the tip shows it with the hero's `damage_pct` and the `player_damage` dial, in the menu as it is. True by default for the name `damage` |

`reach` of a definition is not shown: it tells the test bot how far to press from. Say `range` in `facts` if the
player should know it. A tip can't know what a hook does to a blow, so say that in the description.

### Levels

An ability's level is the number of copies of the items that grant it, the `stacks` its functions get, and has no
top: `world.give_item(player, "spear")` raises the level of the spear. The HUD shows the level on the ability. With
the character sheet open (Tab) the cursor is free, and over an ability it shows what the next level improves:

- each entry of `upgrades`, `name: [at level 1, each further level, unit, limit]`, like an item's `values`. One that has
  reached its limit is left out;
- charges, if `charges_per_extra_copy` is set;
- the `stats` and `growth` of the hidden item that grants it. Innate skills without an ability (sprint, jump, slide) and
  passives have only these, and the `values` that have a name (`ITEM_<ID>_UP_<NAME>`, else `UPGRADE_<NAME>`).

```gdscript
api.ability({"id": "leap", "upgrades": {"damage": [40.0, 8.0], "stun": [1.0, 0.1, "UNIT_SECONDS"]}, "use": _use_leap})
# lang/ru.json: "ABILITY_LEAP_UP_STUN": "Оглушение"   ->   "Оглушение: 1 с → 1.1 с (+0.1 с за уровень)"

func _use_leap(world: World, caster: Dictionary, level: int) -> void:
	var def: AbilityDef = Content.abilities["leap"]
	var damage := def.upgrade("damage", level)  # the same number the tip shows
```

A name is translated by `ABILITY_<ID>_UP_<NAME>`, else by `UPGRADE_<NAME>` (the game has `DAMAGE`, `COOLDOWN`,
`MANA_COST`, `REACH`, `RADIUS`, `TIME`, `RELOAD`, `DISTANCE`, `BURN`, `CHAIN_DAMAGE`, `CHAIN_REACH`, `SLOW_TIME`,
`STUN_TIME`). Most of `upgrades` only describes: the ability's code has to read the numbers. Since API 1.29 the game itself
reads these, on the server and in the owner's prediction alike, so they need no code:

| Name | What it is at each level |
| --- | --- |
| `cooldown` | Seconds a charge takes to come back; the stat `cooldown_pct` is applied to it. Not for a weapon |
| `radius` | Of the circle an ability with a `zone` is aimed with |
| `damage`, `reach`, `reload` | Of a `weapon`: its damage, how far it goes, its `reload_time` |
| `mana_cost` | Mana a use takes, of a held beam one pulse; the stat `mana_cost_pct` is applied to it. Since API 1.32 |
| `charge_time` | Seconds from the press to a full charge of a `throwing` weapon that has one, never less than its `throw_time`. Since API 1.32 |

`def.at("radius", level, own)` is the number of a level, or `own` if `upgrades` does not name it. A number of `facts` that
`upgrades` names too is shown at the level the player has.

**One number a level (API 1.30).** A level chosen for experience raises one number of the ability, not all of them. The
server draws it for each of the three cards from those that can still grow, and the card says which and by how much before
it is taken. So an ability has no one level any more: each of its numbers has its own.

- The numbers of an item are its `stats`: the names of `upgrades`, `"charges"`, the stats of `growth`, and the growing
  entries of `values`. A value that repeats the numbers of an upgrade or of a stat (the same pair) goes by that one's name.
- The level the hero is shown is still the number of copies, all levels together. `world.give_item` and the console give
  a copy that raises every number.
- A `use` is still told the shown level. To read a number, ask for its own: `world.stat_level(caster, "leap", "stun",
  level)`, or `world.ref_level(caster, "leap", "stun")`, `world.ref_stacks(ref, item_id, "stun")` of an item,
  `player.level_of("leap", "stun")`. In a `predict`, `Abilities.predicted_level("leap", "distance", level)`. A trigger's
  `t.value(name)` already reads the right one. The game reads `cooldown`, `radius`, `damage`, `reach`, `reload`,
  `mana_cost`, `charge_time` and the charges itself.
- A mod whose `mod.json` says an API before 1.30 keeps the old way: a level of its items raises every number, so code that
  reads `def.upgrade("stun", level)` stays right. To have its numbers raised one at a time, set `"api": "1.30"` and read
  them as above.
- A variation takes over what was raised: a stat of the same name keeps its levels, the others are dealt out in turn to
  the stats the new working has.

**Rarities (API 1.32).** Each card of a level comes in one of four rarities of its own, and gives its number more the
rarer it is:

| Rarity | How often (rule) | Copies it gives (rule) |
| --- | --- | --- |
| `white` | 75 (`upgrade_white_weight`) | 1 (`upgrade_white_points`) |
| `green` | 20 (`upgrade_green_weight`) | 2 (`upgrade_green_points`) |
| `epic` | 4 (`upgrade_epic_weight`) | 4 (`upgrade_epic_points`) |
| `red` | 1 (`upgrade_red_weight`) | 10 (`upgrade_red_points`) |

So one copy is half a level's worth, and the better of three cards is about a level's worth on average. Write the steps
of `upgrades`, `growth` and `values` for one copy, half of what a level should give, and twice the `max_copies`.

- The card's copies all go to its one number, and the shown level rises by as many.
- A card is only offered in a rarity whose copies all count: none lost past the end of a number (the last bit before an
  end that is not a whole number of steps is left to the `white` card), and a whole number (`"#"`) moves. So a whole
  number with a step of 0.5 comes as `green` or rarer every other time, one with a smaller step only as the rarer cards.
  Its last step is taken by the least card that reaches it, even if that one has copies to spare.
- If no number of an item takes the rarity rolled, the card comes lower. If none lower either, another item is drawn for
  it; a card comes rarer than rolled only when no item is left that takes the roll or less. A rarity of weight 0 comes
  only when no other fits.
- The rarities are the game's own (`api.rarity`): their colours, marks and names are on the card. One with `announce` is
  told to all in the chat and sounds as an item of it.
- A hook `level.offer` sees and may change `ctx.rarities`, in the order of `ctx.items`. A card it adds without one gets
  one rolled; a rarity the item cannot come in is replaced as above.
- A mod whose `mod.json` says an API before 1.32 keeps cards without rarity: each gives one copy, as its steps were
  written. An item that is not an inborn one (`levels`), put there by a hook, gives one copy too.
- A run saved before this has its levels of the inborn abilities doubled as it is loaded.
- A variation of such a mod counts a level in one copy. A hero who goes over to it from one of the game's has the copies
  halved, and doubled on the way back, halves rounded up. Its `max_copies`, and the steps of `upgrades` it takes over
  from the original, are counted over the same way.

**The hero's level.** Since API 1.29 kills give every living hero experience (`xp` of the enemy, `xp_mult` of an elite), and
enough of it a level of the hero himself. Each such level lets him choose one of three of his inborn items, right in the
fight, and gives a further copy of it. An item takes part with `levels`:

```gdscript
api.item({"id": "my_leap", "pack": "innate", "rarity": "innate", "hidden": true, "droppable": false,
	"ability": "leap", "levels": true, "max_copies": 21})
api.item({"id": "my_hide", "pack": "innate", "rarity": "innate", "hidden": true, "droppable": false,
	"stats": {"armor": 10.0, "surface_walk": 1.0}, "growth": {"armor": 3.0, "surface_walk": 0.0}, "levels": true})
```

- What is offered is drawn from what the hero has and what a card would still make better: a number at its
  limit, `max_copies`, or `"no_growth": ["skill_jump"]` on the character keeps an item out.
- `growth` is what each further copy adds to a stat, in place of what the first one gives in `stats` or `mana_stats`. A
  stat that is only in `growth` begins with the second copy.
- `ends` (`{stat: the most}`) stops what the copies give a stat, and no card goes past it in part; `whole` (stat ids)
  rounds a stat down, for what is counted. A value of `values` named after a stat is what the card of a level shows for
  that stat, what the body has without the item included.
- An item whose levels move the share of mana its `mana_stats` begin at has it in `values` too, as `mana_neutral` in
  percent.
- A number of `values` that begins at 0 can have a sentence of its own after the description, shown once a level has
  raised it: `ITEM_<ID>_WITH_<NAME>`, else that of the item it is a variation of, else `WITH_<NAME>`, with the same
  `{name}` marks as the description. A fact of an ability with an upgrade of its name is left out while it is 0.
- A number that levels bring down to 0 may change the whole description: `ITEM_<ID>_DESC_NO_<NAME>` takes its place.
- `world.give_item` gives a copy too, `world.experience.gain(player, amount, reason)` experience.
- `player.hero_level`, `player.xp` and `Experience.needed(level)` tell where a hero stands, on the server and on clients.
  The rules `xp_first`, `xp_growth`, `xp_slowdown`, `xp_slowdown_level`, `xp_bend_at`, `xp_bend_power`, `xp_split`,
  `xp_planet_levels` and `xp_over_share` and the dial `xp` set the pace (see [Rules](#rules)).
- Since API 1.32 a kill of an enemy the director's waves or alarms sent gives less experience in a bigger crowd
  (`kill_gold_crowd_power`; gold is not cut by the crowd), a group shares a kill out evenly (`xp_split`), and one kill never
  brings more than one level.
- On one planet a hero gains `xp_planet_levels` levels at the full pace. After the last of them only `xp_over_share` of
  a kill's experience counts until the next planet; a kill that goes past the limit is cut only in the part past it.
  Each hero's count is their own, stays with one who drops out and comes back to the same planet, and is saved with the
  run. Only kills are held to it: what `gain` gives for another reason (`"give"`) counts whole, though the levels it
  makes are counted too. The hook `xp.gain` sees the amount already cut.
- A level takes `xp_first × (1 + xp_growth × (level − 1))`, times a steep start that rises smoothly from 1 at the first
  level to `xp_slowdown` at level `xp_slowdown_level`, times a bend far up, `1 + ((level − 1) / xp_bend_at) ^
  xp_bend_power` (since API 1.32; 0 as `xp_bend_at`: none). With the game's numbers: 25, 71, 156, 204, then slowly up
  to 380 at level 20 and 1940 at level 60.
- Hooks: `xp.gain`, `level.gained` and `level.offer`, where `items` may be any items, an ordinary card too, and since
  API 1.32 `rarities` says how rare each card is.
- Since API 1.30 the gold left in a purse as the party leaves a planet for the next one becomes that hero's experience
  (reason `"gold"` of `xp.gain`), aboard the ship or, with no flight, before the next level. One gold is worth
  `gold_to_xp` experience on the first planet and less where gold pays more (since API 1.32: divided by
  `world.objects.pay_step()`, and by `difficulty^kill_gold_exponent`), times the dial `xp`; one exchange brings at most
  `gold_xp_levels` levels, counted among those of the planet flown to. The dead,
  those who watch and those gone for the moment are paid too. The hook `gold.exchange` changes what is taken and what
  it becomes, or cancels.
- `charges`, `{ability id: number}`, is for an item that gives more charges of an ability without raising its level:
  `{"dash": 1}` lets who can dash do it twice in a row.

### Variations

A boss (not a mini-boss) is good for one shard of a dead star for every player, the dead and the gone too. It is had
once the party has left that planet: aboard the ship, on the next planet where there is no ship, at once in a mode
without a journey. Whoever holds one is offered three variations, each of another of his inborn abilities, passive or
ultimate alike, drawn by the server (fewer if fewer can change). The cards say all they do; he takes one, which stands
in the place of its ability from then on, or none of them, and the shard is spent. The level, the key and the place on
the bar stay; a second shard may make yet another of the same ability, never the one it was. Every inborn ability of the
base game has five variations (`mods/core/star_navij.gd`, `star_ruda.gd`, `star_hex.gd`). Since API 1.29 a mod adds its
own, to the game's abilities as well as to those of its own character:

```gdscript
# Laid over what "spear" is: only what is different is said. The texts are ITEM_SPEAR_BOUNCE_NAME and _DESC.
api.variation("spear", {"id": "spear_bounce",
	"values": {"damage": [40.0, 8.0], "jumps": [3.0, 0.34, "#", 7.0]},
	"ability": {"weapon": null, "attack": true, "cooldown": 1.2, "use": _use_bounce,
		"upgrades": {"damage": [40.0, 8.0], "jumps": [3.0, 0.34, "#", 7.0]}}})
# Of a passive: an item like any other.
api.variation("skill_jump", {"id": "jump_far", "values": {"share": [20.0, 3.0, "%"]}, "triggers": {"land": _on_land}})

func _use_bounce(world: World, caster: Dictionary, level: int) -> void:
	var t := world.ref_trigger(caster, "spear_bounce", level)  # deals, heals, shows and keeps notes like a card's trigger
	for body in t.foes(t.position, 12.0, int(t.value("jumps"))):
		t.deal(body, t.value("damage"))
```

- `api.variation(of, {...})` takes the fields of `api.item`; `ability` those of `api.ability` that differ. A `weapon` is laid
  over the original's, `null` takes it away. Key, place, colour, sound and the hero's movement stay unless said otherwise.
- The unit `"#"` is for what is counted: the number is a whole one at every level.
- `"price": {"move_speed_pct": -10.0}` is what it takes in return (since API 1.31, for any `api.item`): stats, the same at
  every level. The text names them at its end by itself ("In return: Movement speed -10%"). Those of the base game are in
  `mods/core/star_prices.gd`.
- The original is gone while a variation stands for it: `world.ref_stacks(ref, "spear")` is 0. Code that means the ability
  whatever has become of it asks `world.ref_variation(ref, "spear")`, which gives the id of what he has, or "".
- What a shard offers is in `Player.star_offer`: ids of variations. `world.variations.change(player, id)` takes one of them
  for the shard. (Up to game 0.7.1 it held abilities, and what became of the chosen one was shown after.)
- `world.variations.vary(player, item, to)` changes one without a shard (`to` "": any); the hook `ability.vary` picks
  another or holds it back. `Content.variations(id)` lists them.
- An item with `"reforges": true` is such a shard: whoever gets one, however (`world.give_item` too), is offered three.
- `"boss_drop": 1` lets every boss leave that many for each player. With `"aboard": true` (API 1.30) they are not thrown
  from the boss but handed out as above, to every player; that is what a `reforges` item does unless it says
  `"aboard": false`.

### Aiming

During `use` the caster aims as in the input frame that used the ability:

```gdscript
api.ability({"id": "bolt", "mana_cost": 15.0, "cooldown": 4.0, "use": _use_bolt})

func _use_bolt(world: World, caster: Dictionary, stacks: int) -> void:
	var aim := world.ref_aim(caster)  # {"origin", "dir"}: the crosshair for players, facing for enemies
	var hit := world.aim_ray(aim.origin, aim.dir, 60.0)  # {"position", "distance", "enemy" (slot or -1), "hit"}
	world.push_event(["arcs", aim.origin, [hit.position]])  # lightning to the point hit, for every client
	if hit.enemy >= 0:
		Combat.deal(world, caster, {"kind": "enemy", "id": hit.enemy}, 40.0 * stacks, "magical", 0.0)
```

`aim_ray` stops at the level and at enemies, like a pistol shot. Deal ability damage with `proc = 0`
so it doesn't crit or trigger on-hit items.

### Reacting to abilities

`ability.used` runs on the server after `use`, for any ability, e.g. for an item that rewards casting:

```gdscript
api.on("ability.used", func(ctx: Dictionary) -> void:
	var world: World = ctx.world
	var stacks := world.ref_stacks(ctx.caster, "my_focus_ring")
	if stacks > 0:
		world.ref_heal(ctx.caster, 5.0 * stacks))
```

There is no `ability.before` here: the owning client has already moved by the time the server would ask,
so cancelling there would snap the player back. To refuse an ability or change its price, use
`ability.check`, which both sides ask before anything happens (see
[Whether an ability may be used](#whether-an-ability-may-be-used-and-its-price)).

Weapons aim the same way; for melee there is `world.melee_targets(player, reach, half_angle)`, and
`world.after(seconds, callable)` runs something later in match time (it waits while paused), e.g. when
an animation lets a projectile go.

### Lag compensation

A player aims at enemies as their client draws them, a little in the past. `aim_ray` and `melee_targets`
rewind enemies to what that player saw (at most 250 ms), so hit checks work at any ordinary ping with nothing
for a mod to do:

- in `use`, in `ability.used` and in a `world.after` scheduled from them, `aim_ray` uses the caster's view;
- anywhere else (a timer of your own, a hook on something else) pass the player:
  `world.aim_ray(origin, dir, range, {"kind": "player", "id": peer})`, or nothing is rewound;
- `melee_targets(player, ...)` always uses that player's view.

Only the choice of who was hit looks into the past: damage, death and effects apply to the enemy as it is
now, and `ref_pos`, `enemies.nearest` (chain lightning, splashes) and projectiles use present positions.

## Weight of blows

A direct hit does more than damage (since API 1.12): it pushes the body, a heavy one lifts it and breaks off its
attack, the body flinches, a heavy blow holds for a moment, and what dies is thrown. The server decides what moves
(`src/server/enemy_shoves.gd`); the rest is looks only (`src/client/combat_feel.gd`).

An ability says how heavy its blows are in `impact` (`src/shared/impact.gd`); every key is optional:

```gdscript
api.ability({"id": "hammer", "reach": 3.0, "swing": true, "use": _use_hammer,
	"impact": {"push": 8.0, "lift": 4.0, "force": "heavy", "stop": 0.05, "kick": Vector3(30.0, 6.0, 4.0)}})
```

| Key | Meaning |
| --- | --- |
| `push`, `lift` | m/s along the ground and upwards, before the body's mass. A weapon's `knock` and `lift` are these two |
| `force` | `"light"` (the default), `"normal"` or `"heavy"`: how hard the body flinches; only a heavy one interrupts |
| `interrupt` | Breaks off the attack of a light enemy; by default for `force: "heavy"` |
| `stop` | Seconds of hit stop, 0 for never. Without it a heavy blow and a crit hold for about 0.04 s, a melee kill for 0.06 s, and a held attack that repeats faster than every 0.3 s never does |
| `kick` | `Vector3(pitch, yaw, roll)`, degrees per second: the camera's recoil when the attack lets go |

Damage dealt in `use` takes the profile of the ability named by its `source` tag, or by `ability` where the source
is something else. These tags of `Combat.deal` change it:

- `impact`: a profile for this hit, over the ability's (`{"impact": {"push": 6.0, "force": "heavy"}}`);
- `dir`: the way the blow goes (default: from the attacker to the body);
- `push_share` (0 to 1): the part of the weapon that met this body, as pellets and a half-drawn bow do;
- `charge` (0 to 1): a charged attack pushes up to 40% harder;
- `melee`: a kill with it holds for a moment.

Damage over time pushes nothing. `ability.impact` of an ability of the game may be changed the same way:
`Content.abilities["pistol_shot"].impact.push = 4.0`.

**Weight against weight.** A push is divided by the enemy's `mass`; without one it goes by size
(`(radius / 0.55)²`, at least 1, so a spider weighs 1). `control_resist` takes its share too, the dial `knockback`
scales it all, and bosses are never moved. Enemies of mass 2.5 and less are light: a heavy blow lifts them
(no more often than every 2.5 s) and, unless they are elites, breaks off their attack (every 3 s), so a crowd
cannot be held in the air. A body thrown against a wall loses 5% of its health, one that falls more than 2 m loses
5% for every further metre, 25% at most (`pure` damage with the tag `slam`, credited to whoever pushed). Nothing is
pushed further into the fog past the border.

```gdscript
api.enemy({"id": "statue", "radius": 0.5, "mass": 8.0})  # small and very heavy
world.enemies.shoves.push(slot, direction, 9.0, 4.0, peer_id)  # a push of your own: along the ground, up
world.enemies.shoves.interrupt(slot)
```

The server hook `enemy.push` sees each direct hit before it pushes: change `push`, `lift`, `dir` or `interrupt`, or
cancel it. The client hook `blow.felt` sees each blow about to be shown: change `flinch`, `hit_stop` and `throw`
(how hard a killed one is flung), 0 for none.

```gdscript
api.on("blow.felt", func(ctx: Dictionary) -> void:
	if ctx.killed and ctx.ability and ctx.ability.id == "hammer":
		ctx.throw = 1.6)
```

**What players can turn down.** Settings `camera_kick` and `hit_stop` (0 to 1) scale the recoil and the pause,
`thrown_bodies` (0 to 1, 0 in the low graphics preset) how many of the dead are flung. A mod's own effects should
follow them.

## Sounds

A sound is one or more files; each time it plays, one of them is picked at random, with a little random
pitch and volume. Files are relative to the mod's folder; WAV for short sounds, OGG for long ones (MP3 works
too). A file that doesn't exist is reported as "no file" when the mod loads, one that cannot be read as
"cannot load" when it is first played.

```gdscript
api.sound({"id": "spike_hit", "files": ["sounds/spike_01.wav", "sounds/spike_02.wav"], "volume_db": -4.0})
```

| Field | Meaning |
| --- | --- |
| `files` | Paths in the mod's folder (or `res://` paths); one is picked each time |
| `volume_db` | Volume, dB |
| `pitch_random`, `volume_random_db` | Random change per play: pitch by up to this fraction (0.06 = ±6%), volume by up to this many dB |
| `max_voices` | Copies sounding at once at most; a new one stops the oldest (default 4) |
| `min_interval` | Seconds: a play this soon after the last one is dropped (default 0.03) |
| `bus` | `"SFX"` (default), `"Ambience"` (the sound of the place) or `"Music"`, so the player's volume sliders reach it |
| `loop` | Plays until stopped (only through `Sfx.loop`) |
| `max_distance` | Metres a sound played at a point carries (default 40) |
| `priority` | Above 0 it plays even when the game is short of voices (48 at once) |
| `subtitle` | Translation key of what the sound tells ("A war horn"), written with where it comes from when the player turned subtitles on (see [Accessibility](#accessibility), since API 1.16). Leave it out for a sound that tells nothing the eyes don't |

Definitions name their sounds: `AbilityDef.sound`, `EnemyDef.attack_sound` and `death_sound`,
`ProjectileDef.hit_sound`, `RarityDef.pickup_sound`, `EffectDef.sound` (where the effect takes hold). The game plays these ids by itself, so registering one
again replaces that sound everywhere:

| Id | When |
| --- | --- |
| `hit`, `hit_crit` | The local player's attack hits an enemy (crit: the second) |
| `hurt` | The local player takes damage (not damage over time) |
| `player_died`, `ally_died`, `player_revived` | The local player / another player dies; a player comes back |
| `hud_message` | A message for the local player (not enough gold) |
| `chain_arc` | Lightning between enemies |
| `enemy_rise`, `enemy_condense` | An enemy comes into the world, a walker or a flyer (`EnemyDef.appear`) |
| `chest_open` | A chest opens, where it stands (the core chests' `sound`) |
| `item_drop` | An item is dropped or thrown out of a chest, where it lands |
| `run_won`, `run_lost`, `pause` | End of the run; the match pauses or resumes |
| `kill` | The local player's kill, over the enemy's own death sound |
| `step`, `jump`, `jump_double`, `land`, `slide` | The local player's movement (`slide` loops) |
| `water_splash` | A player falls into water |
| `low_health` | Loops while the local player's health is under 25% |
| `barrier_gain`, `barrier_hit`, `barrier_break` | The local player's barrier grows, shrinks, is gone |
| `gold` | The local player's gold grows |
| `ability_denied` | A press of an ability with no mana or no charge |
| `ability_ready` | An ability with a cooldown of 4 s or more (not a primary attack or a weapon) has a charge again |
| `blood_debt` | "Blood Debt" (`vow_blood`) has given some health back to the local player |
| `mine_lay` | A charge of a card is set on the ground (`seeker_charge` with no body) |
| `countdown_tick` | Every second before a pause ends |
| `toast` | A player joins or leaves |
| `ship_strike`, `ship_liftoff` | Everybody is aboard: a strike of the ship's machinery each of the last three seconds, then the take-off |
| `sight_part`, `orbital_charge`, `orbital_strike`, `evacuation_alarm`, `void_fog` | The way off the planet: the sight, the shot that burns the sector, the fog (`void_fog` loops) |
| `ship_hum`, `hatch_open` | Aboard the ship between two planets: its engine (loops), the hatch at the jump |
| `amb_pillar` | An ambience loop for a glowing crystal |
| `ui_hover`, `ui_click`, `ui_slider` | Every button and slider in menus and the HUD |
| `ui_back`, `ui_error` | Back, close and cancel buttons; a failed mod download |
| `ui_card` | A pack or a card picked in the card pages |
| `lobby_join`, `lobby_leave`, `lobby_ready` | In the lobby: somebody joins, leaves, another player gets ready |

Client code plays sounds through `Sfx` (it does nothing on a server or a headless client):

```gdscript
Sfx.play("ui_click")                    # no position: UI, the local player's own sounds
Sfx.play_at("wisp_death", position)     # from a point in the world
var hum := Sfx.loop("amb_pillar", node) # loops until freed; positional under a Node3D
```

A control with the meta `silent` (`button.set_meta("silent", true)` before adding it) gets no menu
sounds; the meta `click_sound` with a sound id replaces `ui_click` on a button.

## The sound of a place

What is heard all round follows where the listener is and how the run goes (`src/client/soundscape.gd`): **loops** that
fade in and out with the surroundings, and **calls**, single sounds from far off with quiet between them. The base game's
are in `mods/core/ambience.gd`. It is sound only, decided by each client, so any mod may bring its own.

```gdscript
# A loop by the water, only in the rain.
api.sound({"id": "frogs", "files": ["sounds/frogs.ogg"], "loop": true, "bus": "Ambience", "volume_db": -14.0})
api.ambience({"id": "frogs", "sound": "frogs", "places": ["water"], "weather": ["rain"], "fades": 1.0})
# A call late in a run, high over the ruins.
api.sound({"id": "bell", "files": ["sounds/bell_1.ogg", "sounds/bell_2.ogg", "sounds/bell_3.ogg"], "bus": "Ambience"})
api.ambience({"id": "bell", "kind": "call", "sound": "bell", "places": ["ruins"], "min_difficulty": 2.5,
	"height": Vector2(20.0, 40.0), "cooldown": 90.0})
```

| Field | Meaning |
| --- | --- |
| `kind` | `"loop"` (default) or `"call"` |
| `sound` | SoundDef id (default: the `id`); a looping one for a loop, on the `"Ambience"` bus. A call with 3 files or more never plays the same file twice in a row. `""` removes the layer of this `id` |
| `places` | Where: `any` (default), `open`, `growth` (tall grass), `water`, `ruins`, `height`, `underwater`, `border` (near the fog round the map), `sea` (towards the open sea of a coast, or where its tide lies). As loud (a call: as likely) as the most there is of any of them. Under water, layers without `underwater` are faint |
| `weather`, `not_weather` | Only in these WeatherDef ids; not in these |
| `planets` | Only on these PlanetDef ids (`""`: the first planet); empty: on any |
| `min_difficulty`, `max_difficulty` | Only while the run's difficulty is between these |
| `volume_db` | On top of the sound's own |
| `weight`, `cooldown` | A call's chance against the others (default 1), and the seconds before it may be heard again (40) |
| `distance`, `height` | A call: `Vector2` of metres from the listener (30 to 80) and above them (0 to 6) |
| `shy` | 0 to 1: how much a fight hushes it (default: 1 for a call, 0 for a loop) |
| `fades` | -1 to 1: how much of it is gone once the planet is spent; below 0 it comes out more. 1 for the living, below 0 for wind |

A planet may name its own set: `api.planet({"id": "ice", "ambience": ["planet", "frogs"], ...})` hears those (their
`planets` do not matter then) and whatever names it in `planets`, so another mod can add to it; without the list it
hears every layer that names no planet, or names it. The base game's coast (`ashen_coast`) has its own set.

The planet answers to the run. How much of it is **spent** (`toll`, 0 to 1) grows with the difficulty and the kills:
calls get further apart, what `fades` goes, and late in a run little but the wind is left. A **fight** (enemies within
30 m, heavy music, the boss, the way off) hushes what is shy; it comes back only after some calm, slowly. When the
boss dies everything falls silent for a few seconds, the music too (`Music.hush(seconds)`).

The hook `ambience.update` lets a mod change what is heard, a few times a second: `places` (add a place of your own
here), `toll`, `fight`, and `volume` (layer id to a factor). `ambience.call` tells of a call about to sound, with its
`position`, and can cancel it.

```gdscript
api.on("ambience.update", func(ctx: Dictionary) -> void:
	ctx.places["ice_field"] = 1.0 if ctx.world.view_player().position.y > 12.0 else 0.0
	ctx.volume["planet"] = 0.5)
```

## Life and small motion

Harmless things move round the player (`src/client/ambient_life.gd`): creatures that keep away from trouble, motes
among the plants, birds far off, flakes on the wind; and grass, flowers and bushes make way for players and enemies.
The base game's are in `mods/core/life.gd`, their models in `tools/blender/build_life.py`. It is looks only, drawn by
each client with a MultiMesh a kind: nothing of it is on the server or the network, nothing can be hit or picked up.
The player's "ambient life" graphics setting turns it off (the low preset does, and so does the simplified renderer).

```gdscript
api.ambient_life({"id": "snail", "model": "models/snail.glb", "count": 6, "places": ["water"],
	"weather": ["rain"], "speed": 0.1, "flee": 2.0, "fades": 1.0})
# A planet of its own: only these, and whatever names it.
api.planet({"id": "ice", "ambient_life": ["snail", "ash"]})
```

| Field | Meaning |
| --- | --- |
| `kind` | `"crawler"` (default: walks or hops, burrows away), `"flyer"` (flutters low, flies off), `"swarm"` (a cloud of tiny things among the plants, or over water if `places` has `water`), `"flock"` (birds circling far off), `"drift"` (flakes carried by the wind) |
| `model` | A `.glb` of one mesh with vertex colours, front at -Z, origin on the ground (fliers: at its centre). Wings lie along X: they flap by distance from the middle. `""` removes the kind of this `id` |
| `color`, `glow`, `size` | Multiplies the colours; its own light, 0 to 1 (keep it low, or it looks like a pickup); `Vector2` of scales |
| `count`, `group` | How many at once at the start of a run at full quality; `Vector2i` of how many come together (crawlers, flyers, flocks) |
| `places` | As for a sound of the place: how many there are follows how much of these there is around |
| `weather`, `not_weather`, `planets`, `min_difficulty`, `max_difficulty` | As for a sound of the place |
| `speed`, `flee` | Metres a second (drift: how hard the wind takes it); how near a body frightens a crawler or a flyer |
| `way` | Drift: the `Vector3` the flakes are carried along, about 1 long (since API 1.35; default `Vector3(0.8, -0.32, 0.45)`) |
| `hop`, `height`, `rise` | Crawler: height of a hop; flyer, swarm, flock, drift: `Vector2` of height above the ground; swarm: how far a mote floats up before starting again |
| `fades` | -1 to 1: how much of it is gone once the planet is spent; below 0 that much is missing at first |

The hook `ambient_life.update` changes what there is, a few times a second: `share` (kind id to a factor of its
number), `places`, `toll`, `weather`.

```gdscript
api.on("ambient_life.update", func(ctx: Dictionary) -> void:
	ctx.share["duskmoth"] = 2.0 if ctx.difficulty < 2.0 else 0.0)
```

## Music

A music definition is one looping layer of a track. Layers with the same `track` play together, in step,
so give them one tempo and length; how much is going on decides which are heard. The game plays the tracks
`menu`, `run`, `ship` (between planets) and `boss` (a boss can name a track of its own with `"music"`)
(docs/sounds.md, Music, lists the base layers and what raises the intensity).

```gdscript
# A new layer for the run, heard when a lot is going on:
api.music({"id": "my_choir", "track": "run", "file": "sounds/choir.ogg", "bpm": 81.99058, "beats": 160, "intensity": 0.8})
# Another loop for the base game's drums:
api.music({"id": "music_layer_perc", "track": "run", "file": "sounds/drums.ogg", "bpm": 81.99058, "beats": 160, "intensity": 0.65})
# Without the base game's arpeggio layer:
api.music({"id": "music_layer_rhythm", "file": ""})
```

| Field | What |
| --- | --- |
| `id` | Registering an id again replaces that layer, a new id adds one |
| `track` | `menu`, `run` (default), `ship`, `boss` or one of your own |
| `file` | OGG or WAV, relative to the mod's folder; `""` removes the layer |
| `intensity` | 0..1: heard from this much going on; 0 (default) always |
| `volume_db` | Its volume (the base layers use -6) |
| `bpm`, `beats` | Tempo and length of the loop (default 120; 0 beats: from the file) |

To replace a whole track, replace or remove each of its layers. A client hook, `music.update`, can change
which track plays and how intense it is (a track of your own name plays when a hook asks for it):

```gdscript
api.on("music.update", func(ctx: Dictionary) -> void:
	if ctx.track == "run" and ctx.world.run_time < 30.0:
		ctx.intensity = 0.0)
```

## Characters

A character is only the items it starts every run with; its weapons are ordinary items whose abilities are
attacks. The first character registered is the default; players pick one in the main menu
(`--character=<id>` on the command line).

```gdscript
api.ability({"id": "axe_swing", "attack": true, "hold": true, "bind": "mouse_left", "cooldown": 0.6,
	"reach": 2.5, "use": _use_axe_swing, "play": func(p: Player) -> void: p.play_attack(true)})
api.item({"id": "axe", "ability": "axe_swing", "chest_allowed": false, "enemy_allowed": false})
api.character({"id": "berserker", "items": {"axe": 1, "armor_plate": 2}})
```

`stats` gives the character's body values of its own instead of the stats' defaults (`"stats": {"move_speed": 4.5,
"speed_up_time": 0.3}`: slower than the rest and gathering speed, as the spearman does); items add to them (since API 1.16, as are `speed_up_time` and a character's `rig` and `without`).

`size` is how big the character's body is next to an ordinary one, 1 by default (since API 1.19; Hex is 0.595):
it is drawn, collided with, hit and climbing at this size, and the camera comes a little closer to a small one, unless
`camera` says how many metres behind the shoulder it hangs (since API 1.30; 3.5 for an ordinary hero, 3.73 for Hex).
`camera_height` hangs it that many metres higher than the size has it (since API 1.36; 0, and 0.3 for Hex); where the
character aims from (`p.eye()`) goes up with it, so that shots still land under the crosshair. Both grow with it. Its
strength is not touched: its attacks reach as far as anyone's, and speed, jumps and health are its stats. The stat
`size_pct`, `world.set_body` and the `player_size` dial multiply on top, and these grow the reach of attacks as they
always did. In a mod's ability, take `p.size_scale()` for a place on the body and `p.growth()` for a reach.

`power` (since API 1.32; 12.1) is what the body is worth before any item, see [Power](#power).

### Power

The player is shown how strong things are (since API 1.32): on the tips of items, abilities and passives, on the cards
of a level, in the item browser, at a terminal, at the choice of a character and, for the whole hero, on the character
sheet. The unit is one white card of the game ([balance-units.md](balance-units.md): 150 damage a minute). It is only
shown: no rule goes by it.

- `"power": 3.0` on `api.item` is what one copy is worth; of an inborn item with `levels`, what it is at its first level,
  and each further copy adds 0.5 (1 in a mod whose `mod.json` says an API before 1.32: its copies are whole levels).
  Without it an item counts as its rarity's `power` (`api.rarity`; the game's: white 1,
  green 3, epic 6, red 18, yellow 6, innate 9, star 0). A `hidden` item that is neither `innate` nor has `levels` or an
  `ability`, such as the own items of elites, counts for nothing.
- A variation (`api.variation`) without its own `power` counts as the item it stands in for plus 4.5.
- `"power"` on `api.character` is its body: 25 health or 0.7 m/s of speed is 1.
- A hero is its body plus its items times their copies. Copies past `max_copies` or past the end of an item's numbers
  add nothing, nor does an item in the character's `no_growth`. An item with `levels` ends only where every number its
  cards raise has an end, after the copies that take them all there.

An ability, a passive and the cards of a dead star are shown with what the hero's items add (since API 1.34), and the
tip lists those items. The game tells which ones help by itself:

- The item's stats: damage, crit and luck help what deals damage, `attack_speed_pct` the attacks, `cooldown_pct` everything
  else that is pressed, `mana_cost_pct` what costs mana, `extra_rounds` the primary attack, `move_speed` sprint, slide and
  the like, `jump_height` and `extra_jumps` the jump. `charges` help the ability they name.
- Its behaviour, the rest of its `power`: with the triggers `damage_bonus` and `hit` it helps what deals damage, with
  `ability` the spells.
- `"boosts"` on `api.item` says it where the triggers do not or are wrong: a list of what the behaviour helps, or
  `{what: share}` for a part each, `[]` for nothing. What: `"damage"`, `"attack"`, `"shot"` (an attack that is not thrown),
  `"cooldown"`, `"cast"` (a spell), `"movement"`, `"primary"`, `"mana"` (costs mana), `"paid"` (the same, no weapon),
  `"jump"`, `"speed"`, or the id of an inborn item. `"boosts": {"damage": 0.5, "attack": 0.5}` is a banner that gives both.

A card that helps three abilities is counted whole for each of them, so the abilities do not add up to the hero's power.

A weapon swung with the hero's combo gets its weight from three calls (the knives in `mods/core/main.gd` are the
full example):

- `predict`: `PlayerMotor.next_blow(motor, 3)` counts the blows, always on to the next; `motor["combo"]` is 0, 1 or 2.
  Give the ability `"swing": true` too, so that it waits for a dash or slide to end.
- `play`: `p.play_swing(cooldown, reach, half_angle, "hit_sound_id")` plays that blow. When the blade lands, the
  owner sees it bite: what it meets is jolted and sparks, the swing holds for a moment, the camera is thrown.
- `use`: deal the damage in `world.after(SwingLayer.hit_delay(step, cooldown, p.attack_speed()), ...)`, the moment
  the blade is seen to land, not at the click. `world.enemies.knock(slot, push)` shoves an enemy (m/s);
  `world.enemies.hold(slot, feet, seconds, pull)` lifts one to a place in the air and holds it there, then lets it fall
  (the ghost grasp in `mods/core/main.gd`; not for bosses, nor for one still [coming into the
  world](#coming-into-the-world)). How hard the blow itself pushes is the ability's `impact`,
  see [Weight of blows](#weight-of-blows).

A dash is `PlayerMotor.burst(motor, direction, speed, time, true, windup)` in `predict`: the hero plays `dash` by himself.
`p.play_dash(color)` in `play` gives it the trail of the game's own dash (images of the hero, streaks, liquid kicked
back from under his foot: `DashTrail`), let go when the windup is over, instead of the ring.

### Machines with legs

A model without clips can be moved by code (since API 1.16): give the character a `rig` (`WalkerRig`; `mods/core/hex.gd` is the full
example). Every foot stays where it was put down until its turn to step and finds the floor, a wall or an edge by itself,
the body hangs between the feet on springs, and the turret on top points where the player aims.

```gdscript
api.character({"id": "crab", "model": "models/crab.glb", "items": {"cannon": 1}, "without": ["skill_slide"],
	"rig": {"first": "cannon_shot", "step_sound": "clank", "turrets": {"cannon_shot": "models/cannon.glb"}}})
```

| Part of the model | What it is |
| --- | --- |
| `Body` | Everything that hangs between the legs; the origin of the model is on the ground under it, its front is -Z |
| `Leg_<name>_Thigh` > `Leg_<name>_Shin` > `Leg_<name>_Foot` | A leg, each node with its origin in its joint, the toes at y = 0. Names start with `L` or `R` and a number from the front: `L1`, `R1`, `L2`... |
| `TurretMount` | On the body: where the turrets stand |

A turret is a scene of its own: `Gun` tilts, `Muzzle_1`, `Muzzle_2`... on it are where shots leave in turn, `Barrels` spins.
`turrets` says which one belongs to which ability, `first` which is up when nothing is fired. In an ability's `play`,
`p.fire_turret("cannon_shot", power, delay)` brings it up (in `WalkerRig.SWAP_TIME` seconds) and kicks it, and
`p.world.fx_shot(p, reach)` draws the shot from its muzzle. `p.rig.slam()` rears up and strikes the ground
`WalkerRig.SLAM_AT` seconds later. Walking, jumping, landing, being hurt, dying and getting up need nothing.
Materials with `glow` in their name go out with it.

For the look of firing: a gun with barrels of its own, `Barrel_1`, `Barrel_2`... (in the order of the muzzles), kicks
back the one that fires; `p.rig.warm(ability, 0.05)` heats that ability's barrels, and meshes named `Barrel...` glow red
until they cool; `p.rig.brace(power, delay)` shoves the whole machine back on its legs for a heavy blow;
`p.rig.muzzle_transform(fallback)` is the next muzzle and the way it points (-Z); `p.rig.jolt(way, power)` rocks it.
`p.rig.overdriven = true` lights the seams of its hull. A `rig` may also carry `"attach": func(rig: WalkerRig)`, called
once when the model is built, to hang effects of your own on it: the signals `took_off`, `leapt`, `landed(hard)`,
`rig.footholds()` (`[place, normal]` under each foot), `rig.on_body(point)` (a point of the model at rest, on the body as
it hangs now) and `rig.up()`.

### Cloaks, tails and bodies that float

A character's model can hang and lean by itself (since API 1.20; `mods/core/ruda.gd` is the full example):

```gdscript
api.character({"id": "witch", "model": "models/witch.glb", "items": {"broom": 1},
	"swings": [{"chains": ["cloak_0.L", "cloak_0.R"], "drag": 0.22, "off": {"thigh.L": 0.09, "thigh.R": 0.09},
		"behind": {"hips": 0.03}, "floor": 0.07}],
	"lean": {"forward": 34.0, "side": 20.0}})
```

`swings` lets chains of bones swing on springs. A chain is named by its first bone and goes down as long as each bone has one
child. The clips still pose it: the springs pull it back to that pose.

| Key of an entry | Meaning |
| --- | --- |
| `chains` | The first bones |
| `stiffness` | How hard it keeps the clip's pose (1.5) |
| `drag` | How much the air holds it back (0.4). With more of it a cloak streams further behind and swings less |
| `gravity` | How hard it hangs down (0.6) |
| `radius`, `tip` | How thick it is (0.02) and how far its last bone reaches (0.1), metres |
| `centre` | A bone whose own motion it does not feel. Without one it feels all of it, a run and a fall too |
| `off` | `{bone: radius}`: it stays that far from the bone, all along it |
| `behind` | `{bone: metres}`: it stays behind the bone, that far back, so no wind blows it through the body |
| `floor` | How high over the ground it lies down on it, metres; 0: it does not |
| `fall` | How much it feels of the speed the body drops with, m/s (0: all of it): the cloak of a flyer streams up behind the shoulders in a dive and does not fly over the head. Nothing of a teleport is felt with it set. Not with `centre` |
| `wind` | Since API 1.34. How hard the air stirs it, in the units of `gravity` (0: not at all). It then moves on a body that stands still, a wave from chain to chain, and flaps on one that runs. About as much as `gravity` is a light rag |

`lean` tilts a body that floats into the way it goes; its legs follow like a pendulum and its head stays level. In degrees:
`forward`, `back`, `side` at `speed` metres a second, `bank` more in a turn, `climb` more in a dive and as much less in a climb.
`ground` is the share of it left on the ground, `look` how far the head follows the look up and down. The defaults are
`FlightLean.DEFAULTS`. It needs the bone `hips` and takes `chest`, `neck`, `head`, `thigh.L` and `thigh.R` where there are
any; a model on the hero's skeleton does not lean.

`sway` (since API 1.23) is how such a body answers what moves it: it goes into a pose for the way it flies, is thrown the
other way as it starts and stops, leads a turn with its shoulders and is yanked by a blow.

```gdscript
"sway": {"speed": 6.0, "climb": 5.0, "turn": 3.5, "ground": 0.45}
```

The poses are clips of the model. One of up to 0.2 s is a pose held; a longer one is a loop, played round for as long as
she has any of it, so that a long flight keeps moving. Only those the model has are used:

| Clip | When she is all the way in it |
| --- | --- |
| `sway_ahead`, `sway_back`, `sway_right`, `sway_left` | Going that way at `speed` metres a second |
| `sway_up`, `sway_down` | Rising or sinking at `climb` metres a second |
| `sway_swung_ahead`, `sway_swung_back`, `sway_swung_right`, `sway_swung_left`, `sway_swung_up`, `sway_swung_down` | Her limbs went on that way: she has just stopped going ahead (`swung_ahead`), or just started to (`swung_back`), and so on |
| `sway_turn_right`, `sway_turn_left` | Turning that way at `turn` radians a second |
| `sway_struck` | A blow taken. Only the arms and legs take it, the torso is the `hurt` animation's |

The poses are laid over whatever clip plays, and every part follows on a spring of its own: hips, chest, head, upper arms,
hands with their fingers, thighs, shins, the left side a little behind the right. `ground` is the share left while the body
stands on something, `amount` how much of it there is at all, `clips` names other clips for poses, `{"ahead": "lunge"}`.
The bones are found by name (`hips`, `spine`, `chest`, `shoulder.R`, `upper_arm.R`, `hand.R`, `thigh.R`...); the defaults
are `SwayLayer.DEFAULTS`. Nothing of it moves a body that is dead or stunned or that a clip has all of, and a model on the
hero's skeleton does not sway. With `sway`, the sideways movement of an upper-body clip's root (a recoil) also shows while
the body is on the move.

`stance` (since API 1.21) is how the character stands in the lobby once its player is ready, `{"clip": "call", "at": 0.5}`:
a clip of the model and, with `at`, the second it is held at (without it the clip goes on by its own loop). Without
`stance` it takes the crouch, if the model has one; a walker (`rig`) braces low over its legs whatever it says.

### Textured models

A surface with a texture keeps the material it came with, lit like in any other game, so it stands out among the flat bands of
light here. `surfaces` (since API 1.20) puts it into the game's cel shading with its own pictures: colour, normals,
occlusion and metal (the glTF material's), glow. The names are the materials'; `mods/core/ruda.gd` is the full example:

```gdscript
api.character({"id": "witch", "model": "models/witch.glb", "items": {"broom": 1},
	"surfaces": {"armour": {"shine": 0.6, "glow": 4.0, "pulse": 1.0}, "cloak": {"embers": 1.0}}})
api.animation({"id": "witch_cast", "clip": "cast", "upper": true, "flare": 1.0})
```

| Key of a surface | Meaning |
| --- | --- |
| `albedo`, `brightness` | A tint (white) and a factor (1) for the colour picture |
| `tone` | A colour the picture is drawn towards, as far as its alpha says |
| `occlusion`, `relief` | How dark the crevices are (0.5), how much of the normals the bands of light follow (0.65); less is calmer |
| `shine` | The hard glint of steel (0). It is there from every side and takes the colour of the light |
| `glow` | How bright the glow picture is (0) |
| `pulse`, `glow_from` | How far the glow beats (0), and the point the beat runs out from, in the rest pose, metres |
| `glow_low`, `glow_mid`, `glow_high` | Colours of the glow from dim to hot: dark red, orange, pale yellow |
| `embers`, `embers_top` | The glow is a smouldering edge instead (0), and the height up to which the cloth over it is charred (0.62 m) |
| `hand` | Where the flare of a spell is hottest, rest pose; the right hand if there is a bone `hand.R` |
| `half_band`, `rim_strength`, `rim_light` | The light itself: the half-lit band (0.45), the rim in the surface's colour (0.6) and in the light's (0) |

`flare` of an animation, 0 to 1, is how far all that light blazes up while it plays. In death the light goes out by itself, for as long as
the `death` clip plays: the limbs first, `glow_from` last.
`Models.set_flare(player.visual, flare, left)` sets it from code. A surface drawn this way is one-sided.

`"aura": "my_effect"` (an id of `api.vfx`, since API 1.20) is an effect that stays with the character's figure in a match: its
`play` runs once as the figure is built, with the figure's node as the parent and the player in `args.player`, and goes with
it. `mods/core/ruda_wake.gd`, the embers and ribbons behind the mage in flight, is an example. In the warm-up of a match
(`args.warmup`) there is no player: show what the effect is made of and stand still.

The game plays `step` for whoever plays a character, once every 1.7 m, which fits the hero's stride. A model with a stride
of its own sets `"own_steps": true` (since API 1.36) and says itself when a foot is down, from its aura: `Drag` in
`mods/core/toll_fx.gd` is an example. A walker (`rig`) needs none of it.

### Weapon classes

A weapon that is not swung is an ability with a `weapon`. Its class brings the magazine, the timing, the damage, the
prediction, the look and the HUD, so data is enough (the four in `mods/core/main.gd` are the examples):

```gdscript
api.projectile({"id": "axe", "speed": 28.0, "gravity": 14.0, "radius": 0.3, "life": 3.0})
api.ability({"id": "axe_throw", "bind": "mouse_left", "reach": 20.0, "swing": true, "sound": "spear_swing",
	"weapon": {"class": "throwing", "projectile": "axe", "damage": 35.0, "magazine": 5,
		"draw_time": 0.25, "throw_time": 0.15, "reload_time": 1.2}})
```

| Class | How it plays | Its keys |
| --- | --- | --- |
| `throwing` | A magazine of things to throw. After a throw the next one is taken out of the bundle at the waist. They go through what they kill, stick in the first body that lives or in the level, and the reload brings them all back into the bundle | `projectile` (how fast it flies is its `speed`), `magazine`, `draw_time` (taking the next one), `throw_time` (click to release), `reload_time` (all of them); a throw that can be held back: `charge_time` (press to full charge, more than `throw_time`), `charge_speed` (how many times its speed at full charge, 2 by default), `charge_move` (share of the walking speed meanwhile), `charged_sound` |
| `shotgun` | A cone of pellets; those that meet one body are one hit. Shells go in one by one and a shot breaks the reload off | `pellets` (each deals `damage`), `spread` (half angle, degrees), `reach`, `recoil` (m/s, felt in the air), `magazine`, `interval`, `reload_time` (per shell), `reload_single` |
| `bow` | Drawn while held, shoots when let go. Crouching, a stun or a pause lets it down | `projectile`, `charge_time`, `min_power` (share of damage and speed of the weakest shot), `pierce` (bodies a full draw goes through), `charge_move` (share of the walking speed while drawn), `interval` |
| `beam` | Pulses while held, stronger the longer it stays on one body; overheats and then has to cool down fully | `reach`, `interval` (between pulses), `ramp_time`, `ramp_damage` (how many times the first pulse), `heat_time`, `cool_time`, `loop_sound`, `mark` (what its end leaves on the ground). With `"heat_time": 0` (since API 1.20) it never overheats and runs for as long as it is held and paid for: the ability's `mana_cost` is that of one pulse. `"vfx": {"beam": id}` of the ability draws another beam: `play` (its `args`: `color`, `player`, `reach`) returns a `Node3D` one metre long along Y round its origin, which is stretched from the hand to the end. If the node has a property `sunk`, it is told every frame how many metres of the beam are inside the body it ends in; if it has a method `let_go()`, that is called when the beam ends and the node goes by itself (`mods/core/ruda_beam.gd`) |

All of them: `damage`, `scaling` (stat id → damage added per point of it the wielder has: `{"max_mana": 0.02}`; since API 1.20), `damage_type`, `proc` (as in `Combat.deal`, and the weight of on-hit chances of items, see
[Items that act](#items-that-act); give what hits many times a second less, what hits seldom more),
`knock` and `lift` (m/s along the ground and up, see [Weight of blows](#weight-of-blows)) and `on_hit`: `func(world, caster, body, hit)`, server only, after a hit that was not evaded (not for
the bow: its arrow is a projectile, use `projectile.hit`).

- Times are at attack speed 1; attack speed shortens every one of them, the reload and the cooling too.
- An empty magazine reloads by itself, the reload key (R) fills one that is not empty. `charges_per_extra_copy` on the
  ability adds rounds for more copies of its item.
- `Player.ability_state[id]` of a weapon is `[rounds, reload left, rounds it holds, time to the next attack, gauge]`
  (`WeaponDef.ROUNDS`, `RELOAD`, `TOP`, `WAIT`, `GAUGE`); the gauge is how far a bow is drawn, how long a throw has been held back or how hot a beam is, 0 to 1.
- A throwing weapon with a `charge_time` goes when the button is let go. Within `throw_time` it is an ordinary throw, as
  quick as without a charge; held longer it gathers a charge from 0 to 1, shown on the shaft (`ThrowCharge`) and round
  the crosshair. Crouching, a stun or a pause lets it down. `on_hit` gets `hit.charge`, `hit.nth` (which body of this
  throw, from 0) and `hit.position`, so a full charge can do more: the spear's lightning is `_on_spear_hit` in
  `mods/core/main.gd`. The damage is tagged with `charge`.
- The damage is tagged with `source` (the ability) and `weapon` (the class).
- Bring your own `use` or `play` to change a part and call `Weapons.use(world, caster, def, level)` or
  `WeaponFx.play(player, def)` for the rest.
- `p.play_throw()` throws the hero's polearm in one of five ways at random (`ThrowLayer.THROWS`; `p.play_cast()` has
  five too, `CastLayer.CASTS`).
- Every character with a `throwing` weapon looks the same around it, with nothing to set up: what is in store hangs in
  a roped bundle at the left side of the waist (`WeaponBundle`, at most 5 are drawn; an empty one is a rope hanging down), `draw_time` is the hand taking the
  next one out of it (`ThrowLayer.draw`), and in a reload a ghost hand comes out of nothing above the shoulders for each
  thrown one, catches it and puts it away (`GhostReturn`). The return takes 1.2 s before the last `draw_time` of the
  reload, less if the reload is shorter. More charges add to the bundle: `charges_per_extra_copy`, or the `charges` of another item.

Texts: `CHARACTER_<ID>_NAME`, `CHARACTER_<ID>_DESC`. The character selection shows them with the starting items
(hidden ones only if they grant an ability: the weapons). Optional `color` on the character tints its card, pedestal and backlight there; `preview`
on an ability says what its "show" button makes the hero do: `"attack"` (the default for an attack), `"heavy"`,
`"throw"`, `"cast"` or `""` (no button). Its portrait is `icons/hero_<id>.png`, 256×256 on a transparent background, shown in
the selection, the lobby, the statistics and the results of a run, down to 24 pixels; without one only the name stands there.
The game's are ink stencils on a torn plate of the hero's colour; `tools/icons/hero_portrait.py` makes one from a painted bust.

**A model of its own.** `"model": "models/knight.glb"` on a character replaces the hero in the match, for every player,
and in the character selection. It is drawn in metres as it was exported, standing on its origin and facing -Z, times the
character's `size`; the body that is hit is 1.8 m high and 0.8 m wide, times `size` too. A surface with a texture keeps its material; the others are cel shaded in
their colour, and the ones named `body` and `neon` take the game's.

- *Any figure* with an `AnimationPlayer` plays its clips by name: `idle` (without it nothing moves), `walk`, `run`,
  `jump`, `air_jump`, `fall`, `land`, `crouch`, `crouch_walk`, `dash`, `slide`, `attack`, `attack_heavy`, `draw` (taking the next thing to throw), `hurt`,
  `death`, `revive`, `appear` (entering the world), `stunned`, and `weak_idle`, `weak_walk`, `weak_run` under a quarter of the health. A
  missing one is played by the nearest it has (`src/shared/anim_states.gd`). With both `death_fall` (looped) and `death_land`, whoever dies in the
  air plays the first until the ground and the second from there, instead of `death`. `walk` is made for 1 m/s, `run` for 5,
  `crouch_walk` for 2.5. `play_swing` plays `attack`, and the blow still lands when the server deals it.
- A body with the `flight` stat flies by itself. A mod that makes players fly in its own way sets `player.stance = "fly"` on
  the clients (`""` to stop): in the air the model then plays `takeoff`, `fly_up`, `fly_down`, `hover` and `fly` instead of jumping and falling. It changes the looks only.
- *On the hero's skeleton* (`Models.HERO_BONES`) with the clips of `player.glb`, it also gets his combo, throws, casts and the bundle at the waist.
- Items show on it if there is a `<model>.mounts.json` beside it (see [Accessories](#accessories)).

To dress a character of the game: `Content.characters["navij"].model = "res://mods/my_mod/models/knight.glb"`,
also from a `client` mod: then only that player sees it.

The game's heroes go by their names: `navij`, `hex` and `ruda`. Before API 1.26 they were `spearman`, `walker` and `mage`.
What a mod *gives* the game may still say those: the `character` of a kit or a skin, the `characters` of an item or of an
achievement's `needs`, `api.patch("character", …)`, `Content.character(id)`, `world.set_character`. What it *reads* has the new
ones: write `Content.characters["hex"]` and `player.character == "hex"`.

Everything that was called after them went the same way in API 1.26: `mage_fire` is `ruda_fire`, `walker_guns` is
`hex_guns`, the kit `spearman_hollow` is `navij_hollow`, the achievement `win_mage` is `win_ruda`, the fact
`core:mage_hoard` is `core:ruda_hoard`; so are the sounds, effects, animations and the surfaces of Ruda's model. The whole
list is in `src/shared/former_ids.gd`. Again a mod may still *give* the former id: in the definition of an item, sound,
effect, animation, kit, skin or achievement (it then replaces the one of today), in the `items` of a kit or a character, in
`api.patch` and `api.remove`, in `api.count`, `Sfx.play` and `Fx.play`. What it *reads* has today's: `Content.items["ruda_fire"]`,
`player.items.get("hex_guns", 0)`, `ctx.tags.source == "ruda_fire"`. The keys of the texts are of today too
(`ITEM_RUDA_FIRE_NAME`), as are the files of `mods/core` (`models/ruda.glb`). Profiles and saved runs are read either way.

## Accessories

An item shows on the hero only if it asks to, with `mounts` or `particles`. With a look of its own (`worn_view`, or
`view`) it is that; without one it is a placeholder in the colour of its rarity: a band round a limb, a plate on the
body or the polearm, or a piece of armour over the body. `mounts` lists where it may go;
the first free place is taken, and a name without its side takes both (`"knee_pad"` is `knee_pad.L` and
`knee_pad.R`). `particles` lists the areas sparks rise from while it is carried:

```gdscript
api.item({"id": "my_ring", "rarity": "green", "mounts": ["finger_ring.L", "finger_index.L"]})
api.item({"id": "my_boots", "rarity": "white", "mounts": ["boot"]})
api.item({"id": "my_fire", "rarity": "red", "mounts": ["guard"], "particles": ["blade_edge", "leg.R"],
	"particle_color": Color(1.0, 0.4, 0.1)})  # without a colour: the rarity's
```

An item whose places are all taken is not shown, nor are hidden items. Copies share one place.

Seventy cards of the base game are worn: `mods/core/worn.gd` has a table of them, each with its places, and
`tools/blender/worn` sculpts and paints their models after the icons. A mod moves one to another place, or takes it off the heroes (`[]`):
`api.patch("item", "oath_banner", func(def: ItemDef) -> void: def.mounts = ["lower_back"])`.

### What a hero wears: `worn_view`

Since API 1.30. `worn_view` of an item is a [node of your own](#a-node-of-your-own-view) for the hero alone: where the item
lies it keeps its picture (`view` is for both). `worn_files` lists the models and textures it needs, to be read as the match
loads instead of as the item is picked up:

```gdscript
api.item({"id": "my_lantern", "rarity": "green", "mounts": ["belt_hang", "hip.L"], "worn_files": ["res://mods/my_mod/lantern.glb"],
	"worn_view": func(_world: World, _info: Dictionary) -> Node3D:
		var out := Node3D.new()
		var lantern: Node3D = load("res://mods/my_mod/lantern.glb").instantiate()
		lantern.basis = Basis(Vector3.LEFT, Vector3.BACK, Vector3.UP)  # upright, its +Z out of the body
		out.add_child(lantern)
		return out})
```

`info` has `point` (the id of the place), `at` (its kind), `size`, `scale`, `color` and `def_id`. How the axes lie depends
on the kind:

| `at` | Axes | `size` |
| --- | --- | --- |
| `surface` | Y out of the body, Z up it (on the weapon: toward the blade) | the room there is: width, thickness, height |
| `ring` | Y along the limb, Z away from the body (on the head, the trunk and the waist: ahead); the origin in the middle of the limb | X and Z: half the width of the limb, Y: the height of the band |
| `free` | Y up, Z ahead; beside the body, for what floats | - |

The node is drawn `scale` times as big as on Navij: 0.85 on the slender Ruda, 1.5 on Hex. The game tells it how many copies
there are by `on_copies(n)`, if it has that method, at once and whenever the number changes. In a menu `world` is null.

### Places

Armour slots (`*`: also `.L` and `.R`): `helmet`, `mask`, `gorget`, `cuirass`, `cloak`, `belt`, `trousers`, `pauldron`*,
`rerebrace`*, `elbow_pad`*, `bracer`*, `glove`*, `thigh_guard`*, `knee_pad`*, `greave`*, `boot`*.

| Part | Points |
| --- | --- |
| Head | `crown`, `horn`*, `forehead`, `face`, `eye`*, `cheek`*, `chin`, `temple`*, `ear`*, `back_of_head`, `back_of_head_low` |
| Head, since API 1.30 | `crown_band` (a crown sits on it), `brow_band` |
| Neck | `neck`, `neck_low`, `nape`, `throat`, `neck_side`*, `pendant` (what hangs from the neck lies there; since API 1.30) |
| Chest and belly | `chest`, `chest_band`, `collar`, `collarbone`*, `pec`*, `ribs`*, `solar_plexus`, `belly`, `belly_low`, `flank`* |
| Back | `upper_back`, `mid_back`, `lower_back`, `shoulder_blade`*, `lat`*, `kidney`*, `tailbone`, `back_slant`* (across the back, up to that shoulder, for long things; since API 1.30) |
| Hips | `waist`, `waist_high`, `belt_front`, `belt_side`*, `belt_back`*, `pocket`*, `buttock`*, `hip`* |
| Arms | `trapezius`*, `shoulder`*, `shoulder_front`*, `shoulder_back`*, `arm_top`*, `biceps`*, `biceps_low`*, `biceps_front`*, `biceps_outer`*, `triceps`*, `elbow`*, `elbow_inner`*, `forearm`*, `forearm_low`*, `forearm_outer`*, `forearm_inner`*, `wrist`*, `wrist_top`* |
| Hands | `hand`*, `hand_back`*, `palm`*; for `index`, `middle`, `ring`, `pinky`: `finger_index`*, `finger_index_mid`*, `finger_index_tip`*, `knuckle_index`*, `nail_index`*; `finger_thumb`*, `finger_thumb_tip`*, `nail_thumb`* |
| Legs | `thigh`*, `thigh_top`*, `thigh_band_low`*, `thigh_front`*, `thigh_outer`*, `thigh_back`*, `thigh_low`*, `knee`*, `knee_side`*, `knee_back`*, `shin`*, `shin_top`*, `shin_band`*, `shin_outer`*, `calf`* |
| Feet | `ankle`*, `ankle_outer`*, `ankle_inner`*, `foot`*, `foot_band`*, `foot_outer`*, `toes`*, `heel`*, `sole`* |
| Blade | `blade_tip`, `blade_edge`, `blade_back`, `blade_flat`* (each also `_low` and `_high`: `blade_flat_low.L`), `blade_base`, `blade_band`, `blade_band_high` |
| Beside him, since API 1.30 | `orbit_01`, `orbit_02`, `orbit_03` |
| Shaft | `guard`, `guard_front`, `guard_side`*, `socket`, `socket_side`*, `pennant`, `pennant_low`, `shaft_top`, `shaft_upper`, `shaft_mid`, `shaft_lower`, `shaft_bottom`, `shaft_side`*, `butt`, `butt_side`*, `butt_band` |

Rows of thin rings, side by side: name the row and the item takes its first free ring (`"thigh_ring.L"`; without a
side, one on each leg), or name one (`"thigh_ring_07.L"`). `thigh_ring`* (15), `shin_ring`* (15), `upper_arm_ring`* (10),
`forearm_ring`* (12), `belly_ring` (8), `chest_ring` (5), `neck_ring` (5), `shaft_ring` (20), `shaft_low_ring` (8),
`blade_ring` (15). Since API 1.30 the same goes for the places on the belt things hang from, `belt_hang` (8), and for those beside the
hero, `orbit` (3).

| Areas | |
| --- | --- |
| Weapon | `weapon` (all of it), `blade`, `blade_edge`, `blade_back`, `blade_tip`, `guard`, `shaft`, `butt` |
| Body | `body`, `upper_body`, `lower_body`, `torso`, `arm`*, `leg`* |
| Parts | `face`, `head`, `hair`, `neck`, `shoulders`, `chest`, `belly`, `hips`, `upper_arm`*, `forearm`*, `hand`*, `thigh`*, `shin`*, `foot`* |

A mod can also light an area by itself: `AreaParticles.attach(skeleton, MountPoints.of(Models.PLAYER), ["leg.L"], color)`;
free what it returns to put it out.

Every place is measured on the model by `tools/gen_mounts.gd`, which writes it beside the model: Navij's are in
`mods/core/models/player.mounts.json` and `player.armor.res`; run it again after rebuilding a hero's `.glb` (`-- --only=ruda` for
one of them). Characters without a model of their own share Navij's, places and all. Since API 1.30 Ruda
(`ruda.mounts.json`) and Hex (`spider_robot.mounts.json`) have places too, by the same names, but fewer: neither armour nor
areas, and no weapon to hang things on; Hex has no fingers, ribs or ears. An item with no place there on its list is not shown on them, so
end the list with a common one (`shoulder.L`, `thigh.R`, `chest`, `mid_back`, `belt_hang`). The model of a hero from a mod gets its places the
same way, from a `<model>.mounts.json` beside the `.glb`.
Client switches show them in the menu and in a match: `--show-mounts` every point, `--show-armor` every piece of
armour, `--show-areas=blade_edge,leg.L` sparks from these areas. Enemies do not show their items.

## Looks of your own

Since API 1.18. All of this is drawn on clients alone: hits, sizes and timing stay the server's. The example mod
`tools/tests/mods/example_looks` shows an animated enemy without baking, a gilded look and another sky.

### Models

A mod's `.glb` (`model` of an enemy, a map object, a hero) keeps its textures, and every mesh of the file is drawn
where it stands in it. A surface named `body…` still takes the body's colour of the definition and one named `neon…`
glows; a textured surface keeps its picture and is tinted when the body flashes. A map object swings its node `lid` by
itself. An enemy drawn from `model` alone stands in its file's pose: for motion give it a `view` (below), or bake the
animation (`tools/blender/ANIMATION.md`; a baked model has no textures, its UVs hold the vertex ids). It is baked
as every vertex at every frame, or, for a big model moved by one or two bones a vertex, as the bones alone (since API
1.21), a tenth of the size.

### A node of your own: `view`

`view` of an enemy, a projectile, an item or a weapon (and `beam_view` of a beam weapon) is
`func(world, info) -> Node3D`, called on clients. The game places your node, turns it, scales it, hides it and frees
it, and draws nothing of its own in its place. Your node's own transform stays yours. `world` can be null in a menu.

| Where | `info` | Space of the node |
|---|---|---|
| `api.enemy` `view` | `kind: "enemy", def_id, slot, elite, height, radius, color` | origin at the feet, facing -Z |
| `api.projectile` `view` | `kind: "projectile", def_id, radius, color` | -Z along the flight |
| `api.item` `view` | `kind: "pickup", def_id, rarity, color, height` | the middle of what floats; it turns and bobs |
| `api.item` `worn_view`, else `view`, on a hero | `kind: "worn", def_id, point, at, size, scale, color` | at the mount point, on its bone, see [What a hero wears](#what-a-hero-wears-worn_view) |
| `weapon` `view` | `kind: "held", def_id, player` | the grip at the origin, +Y along the shaft |
| thrown (`view` of the projectile, else of the weapon) | `kind: "thrown", def_id, player, color` | as in the hand; the point is 1.54 m up |
| `weapon` `beam_view` | `kind: "beam", def_id, player, color` | at the hand, -Z to the end |

An item needs `mounts` to be worn; pieces of armour over the body stay the game's. A weapon with a `view` takes the
place of the polearm in the hand.

The node is told what happens to it, by whichever of these methods it has:

| Method | Called |
|---|---|
| `on_state(clip, time)` | enemies: what the body does changed: `idle`, `walk`, `run`, `hover`, `fly_up`, `fly_down`, `attack` or an attack's `anim`; a projectile turning back: `return` |
| `on_hit()` / `on_hit(at)` | an enemy was hit / a projectile or thrown weapon hit something |
| `on_death(info) -> float` | it died or ended: return the seconds to keep the node (0 or nothing: gone at once) |
| `on_effect(effects)` | an enemy's status effects changed: `{effect id: stacks}` |
| `on_rate(rate)` | an enemy's pace of time changed |
| `on_copies(n)` | how many copies of a worn item the hero has (since API 1.30) |
| `on_beam(from, to)` | a beam moved; without it the node is scaled along -Z by the length, so make it 1 m long |
| `clip_length(clip) -> float` | how long the node shows an `attack` |

Enemies and projectiles as nodes cost far more than the game's instances, so only so many are nodes at once:
`view_limit` (48 enemies, 64 projectiles per type) and, for enemies, `view_range` metres from the camera (45). The
nearest get the nodes; the others are drawn from `model` (a projectile: as the game's ball). An enemy with `view` and
no `model` shows the plain shape beyond the limit.

```gdscript
api.projectile({"id": "my_orb", "speed": 20.0, "view": func(_world: World, info: Dictionary) -> Node3D:
	var ball := MeshInstance3D.new()
	ball.mesh = SphereMesh.new()
	ball.scale = Vector3.ONE * info.radius * 2.0
	return ball})
```

### A ready view: `api.model_view`

`api.model_view(path, options)` is a `view` from a `.glb` of the mod: textures as in the file, and the clips of its
`AnimationPlayer` played by what the body does. Name the clips `idle`, `walk`, `run`, `attack`, `hurt`, `death`,
`hover`… (or like an attack's `anim`); one that is missing has a stand-in. No Blender baking.

```gdscript
api.enemy({"id": "my_beast", "health": 40.0, "height": 0.9, "model": "beast.glb",
	"view": api.model_view("beast.glb"), "view_limit": 32})
```

Options: `height` (metres to scale to; the body's by default, 0: as in the file), `scale`, `yaw` (degrees, for a model
that does not face -Z), `corpse` (seconds a dead one lies after its `death` clip, 3 by default).

### A look on one body: `api.look` and `world.set_look`

A look is registered once and put by the server on any enemy or player; every client draws it, also those who join
later. A body wears as many as you put on it, and they go with the body; a player who reconnects keeps them.

```gdscript
func _mod_init() -> void:
	api.look({"id": "my_gilded", "tint": Color(1.6, 1.15, 0.35), "glow": Color(1.0, 0.7, 0.15), "scale": 1.12})
	api.on("enemy.spawned", func(ctx: Dictionary) -> void:
		if randi() % 10 == 0:
			ctx.world.set_look({"kind": "enemy", "id": ctx.enemy}, "my_gilded"))
```

| Field of `api.look` | What it does |
|---|---|
| `tint` | multiplies the body's colour, above 1 brightens; alpha: how much of it |
| `glow`, `glow_energy` | light along the edges |
| `model`, `model_scale` | a `.glb` of the mod hung on the body |
| `view` | a node of your own instead of `model` (`info`: `kind: "look", def_id`) |
| `point` | where it hangs: `"head"`, `"center"`, `"feet"`, a `Vector3` from the feet, or a hero's mount point (`"crown"`) |
| `scale` | the body is drawn this much bigger; hits stay as they were |

`world.set_look(ref, id, false)` takes it off, `world.looks_of(ref)` lists what a body wears. A look is for looks: for
a body that is really bigger or faster use `world.set_body`.

### The level: `level.dressed`

After every level is built: `environment` (the `Environment`), `sun`, and `materials` with `sky`, `terrain`, `water`
and `border_fog`, each of which you may replace (`null`: no water, no fog past the border). The game goes on feeding
the weather into uniforms of the same names as its own shaders' (`src/client/sky.gdshader`, `water.gdshader`), and a
new sky is told `sun_dir` and `planet_dir`. The weather also sets the fog, the sun's light and the exposure again when
it changes.

```gdscript
api.on("level.dressed", func(ctx: Dictionary) -> void:
	var sky := ShaderMaterial.new()
	sky.shader = Shader.new()
	sky.shader.code = "shader_type sky;\nvoid sky() { COLOR = mix(vec3(0.1, 0.0, 0.1), vec3(0.0), EYEDIR.y); }"
	ctx.materials.sky = sky)
```

### What is drawn over the game

A client mod restyles or switches off each of these (see "Client hooks"):

| Hook | Switch off with |
|---|---|
| `telegraph.draw`: the ground marks of enemies' attacks; `color` recolours the flat shapes, `node` takes your own | `ctx.cancel = true` (the sound and the motion stay) |
| `minimap.marks`: every mark is `{kind, position, color, size, inset, edge}`; add `{position, color}` or `{position, icon, size}` | `ctx.marks = []`, `ctx.enemies = false` |
| `nameplate.show`: the text over a teammate's head, every frame | `ctx.visible = false` |
| `pickup.show`: an item on the ground: `color`, `name`, `body`, `glow`, `light`, `particles` | those set to `false`, or `ctx.cancel = true` |
| `player.dressed`: a hero's body is built: `visual`, `figure`, `skeleton`, `nameplate` | `ctx.worn = false` (no placeholders of items); `ctx.figure.visible = false` |

```gdscript
api.on("minimap.marks", func(ctx: Dictionary) -> void:
	ctx.marks = ctx.marks.filter(func(m: Dictionary) -> bool: return m.kind != "pickup")
	ctx.enemies = false)
```

## Visual effects and hero animations

Looks only, on the clients: register them in a `client` or `both` mod. What a blow, a dash or a throw does, and when,
stays the server's.

```gdscript
func _mod_init() -> void:
	api.vfx({"id": "shockwave", "color": Color(1.0, 0.4, 0.2), "size": 1.5})   # recolour one of the game's
	api.vfx({"id": "my_nova", "play": _nova})                                  # one of your own
	api.animation({"id": "my_run", "state": "run", "file": "anims/run.glb", "speed": 1.1, "blend": 0.25})
	api.ability({"id": "leap", "vfx": {"use": "my_nova"}, "animation": "my_leap", "use": _use_leap})
	api.animation({"id": "my_leap", "file": "anims/leap.glb"})

func _nova(parent: Node3D, args: Dictionary) -> Node:
	var ring := Fx.draw_builtin("shockwave", parent, args.merged({"radius": 4.0}, true))  # the game's, and more
	Fx.burst(parent, args.position, "shield", args.shine)
	return ring
```

### Effects

An effect has an id. The game's (`Fx.BUILTIN`) are drawn by `Fx`'s functions (`Fx.shockwave`...), which go through the
same lookup, so a change reaches every use of them:

| id | What | What `args` holds besides `position` |
| --- | --- | --- |
| `damage_number` | The number over a hit | `amount, crits, on_player, type`, or `text` to float words of your own |
| `tracer` | A shot's line (no `size`) | `from, to` |
| `burst` | A flash (`fx` events); `burst_<kind>` changes one kind only | `kind` |
| `arcs` | Lightning from one point to others | `from, targets` |
| `impact` | A blade meeting a body | `dir, power, sparks` |
| `shockwave` | A torn wave of dust running over the ground out to `radius` (a stamp, a blast) | `radius` |
| `ability` | A thin torn front of light running over the ground where an ability was used (`position`: about the user's waist) | |
| `treasure` | A container falling open | |
| `enemy_rise`, `enemy_condense` | An enemy coming into the world, a walker or a flyer (see [Coming into the world](#coming-into-the-world)); `color` is that of its cold light | `radius, height, seconds, flat` |
| `gain` | Money just paid: coins burst out of what paid and fly to the player, "+$25" over the spot (payments close by add up) | `amount, currency` ("" gold), `player` |
| `ghost_lightning` | The bolt of the ghost hand and its chain | `from, to, hand, skin, power` |
| `ghost_splash` | Ghostly liquid splashing off a body | `dir, power` |
| `water_splash` | A player falls into water, on its surface | `power` (1: a jump from the bank), `player` |
| `ghost_grasp` | The giant hand (`size` and `duration` do nothing: its times are the server's) | `radius, seconds, viewer, middle` |
| `projectile_impact` | Where a projectile ends | `radius` (of an area shot, else 0), `normal` (the way the ground there faces; up for a shot without an area) |
| `dash_trail` | What a dash leaves behind (`play` gets the player as `args.player`) | `player` |
| `slide_ward`, `slide_slick`, `slide_cut`, `blade_trail` | What stays on the hero in a slide or a blow: `color` only | |

`api.vfx` fields: `id`; `color`, `size`, `duration` (the last two multiply); `play`, a
`func(parent: Node3D, args: Dictionary) -> Node` that draws it instead; `base`, to make a new effect out of one of the
game's (`{"id": "my_fire", "base": "shockwave", "color": Color.ORANGE}`); `warmup`. Registering an id again changes only
what it names.

- `args` always has `position, size, duration, shine, color` (`Color.WHITE` if nobody gave one). Set the node's
  `position` from `args.position`, scale by `size`, make it last `duration` times as long, dim it to `shine`
  (`EffectLoad.dim`), and free it yourself.
- `Fx.play(id, world.fx_root(), {"position": at})` draws any effect. Like the game's own it is left out by the
  "effects intensity" setting and a busy fight; `"important": true` keeps it (a warning, the player's own). `Fx.show`
  draws without that, for when you have decided already.
- On the server, `world.push_event(["vfx", "my_nova", position, {"size": 2.0}])` plays one for every client.
- Each mod effect is drawn once, out of sight, as a match loads, so its first use does not freeze the game
  (`args.warmup` is true then and `args.player` is null: play no sounds). `"warmup": false` leaves it out. What it drew
  keeps its materials while the match lasts, so the renderer does not let them go. What your content builds in code and
  draws otherwise (a boss's `strike_view`, a mark on a surface a shot hit) has no such first draw: register an effect
  that draws one of each, as `keeper_warm` in `mods/core/keeper.gd` does, and make a `Shader` once (a static), not one
  an effect.
- The client hook `vfx.play` sees every effect before it is drawn and may change its `id` or `args`, or cancel it.
- A character swaps effects for its own players: `"vfx": {"tracer": "my_tracer", "dash_trail": "my_trail"}`, for
  `tracer`, `impact`, `shockwave`, `ghost_lightning` and `dash_trail`. An ability has `"vfx": {"use": id}` (where it is
  used; without a `play` it replaces the ring) and, for a shotgun, `"tracer"` (seen by its owner).

Hex's effects are effects of the mod `core` (`src/client/hex_fx.gd`), so registering one of these ids again
recolours, resizes or redraws it:

| id | What | What `args` holds besides `position` |
| --- | --- | --- |
| `hex_tracer`, `hex_round` | A round of the twin guns, of the rotary: flash, casing, line and hit | `from, to` |
| `hex_rail_charge` | Light gathering on the rails before the shot | `rig, seconds` |
| `rail_beam` | The rail's line, its wake, the hole and the bursts out of bodies | `from, to` |
| `hex_mortar_fire` | The shot of the mortar | `dir, ground` |
| `hex_shell_trail`, `hex_mortar_mark`, `hex_mortar_blast` | The shell's trail; where it will land (its shooter only); the explosion | `dir`; `radius, seconds`; `radius` |
| `hex_push_off`, `hex_landing`, `hex_smear` | The leap: the claws push off, bite in, and the light dragged in the air | `footholds, up`; `footholds, up, hard`; `lines` |
| `hex_overrun`, `hex_overrun_burst` | The ultimate's blow on the ground; the bodies it throws | `radius, up, dir, claws`; `radius` |
| `hex_vent` | Steam from a vent, smoke off hot barrels | `dir` |
| `hex_short`, `hex_collapse` | Its death: a short circuit in the hull, and the belly coming down on the ground | `dir, power`; `up` |

The blows that show an area (`radius`) are drawn as wide as the area: keep it so in a redraw.

`FxMotes.of(parent)` throws the small things such effects are made of, pooled, one draw call a kind, moved on the GPU:
`spark`, `puff` (smoke, dust, steam), `bit` (a casing, a chip of stone), `tracer`, `star` (a muzzle flash) and `lamp` (a
short light). Thin their number with `FxMotes.some(count, at)`, which follows the particle and intensity settings and a
busy fight (`src/client/fx_motes.gd`).

### Animations

`api.animation` gives the hero a clip. With `state` it takes that action's place for every character: `idle`, `walk`,
`run`, `crouch`, `crouch_walk`, `jump`, `air_jump`, `fall`, `land`, `dash`, `slide`, `stunned`, `death`, `revive`,
`appear`, `hurt`, `draw`, `attack`, `attack_heavy`, `throw`, `cast`, and the flying and `weak_` states
(`src/shared/anim_states.gd`). Without `state` it is named by id: a character's
`"animations": {"run": "my_run"}` (only its players, before the ones for everybody), an ability's `"animation"` (once,
when it is used) or `p.play_animation("my_leap")` in `play`.

The clip is one of: `file` (a `.glb` of the mod with an animation on the model's skeleton; `clip` names it, else the
id), `build` (`func(model: Node3D) -> Animation`), or `clip` alone (another clip the model has). With none, `speed` and
`blend` tune the model's own clip of that state. `speed` multiplies (walk and run still follow the ground speed),
`blend` is the seconds it fades in, `loop` repeats it (by default as the game's clip of the state does). If the model has
`cast`, `cast_2`... and `clip` names the first, any of them but the last one plays each time.

- A clip for `attack`, `throw`, `cast` or `hurt` takes the whole body in place of the layered pose, so the legs stop
  while it plays. Blows, throws and bolts happen at the game's moments whatever the clip's length.
- `"upper": true` (since API 1.20) plays it from the waist up, over whatever the body is doing: the legs run or fly on, and
  the blow goes where the clip has it however far the body leans. `"aim": true` turns the torso and the arms up and down
  with the look on top. For models of your own with the bones `hips` and `spine` (`hips` its parent), not for the hero's
  skeleton; of a `hurt` only the jolt of the spine, chest, neck, head and shoulders is laid over the pose, and the
  hands stay where they were. A hand that is behind the back as such a clip comes or goes
  swings round the hip, not through it (bones `upper_arm.R`, `forearm.R`, `hand.R` and `.L`).
- `"legs": 1.0` with `upper` (since API 1.20) lets the hips, the legs and the height of the body follow the clip too, that far,
  while he stays where he is; the faster he goes the less of it is left, and at 3 m/s the legs do only what they did.
- `"held": 0.35` with `upper` (since API 1.20) repeats the clip, and playing it again only prolongs it: it goes on for that many
  seconds after the last time. For what is held, like a beam, which plays its `animation` with every pulse.
- The clips are made for the skeleton they are exported with: `player.glb`'s for the hero, your own for a model of
  your own. The character selection plays a character's own ones too, and the one an ability names when it is picked there.

**Held keys and a gauge** (since API 1.16). `"tick": func(motor, frame, held, delta, player)` runs every frame on the
server and the owning client for every ability a player has, with whether its key is down: charging, channelling,
overheating. Keep its state in `motor`. `"gauge": func(player) -> Dictionary` (`{value: 0..1, color, text}`) is drawn in
the ability's slot. `"tally": func(player) -> Array` (since API 1.33) is what the ability has brought its owner by now, a
line each (`{text, color}`) over its slot and in its tip: the health a skill has saved up. A line with a `"short"` too (since
API 1.34), a number or so, stands on the icon itself instead. One with `"tip": true` (since API 1.36) is only in the tip and the
slot shows nothing: what Toll has won in his duels.

**Stats in a definition.** `api.character` and `api.enemy` take `"stats": {"frost_resist": 50.0}`: what the body has
before any item (since API 1.16). For a character the number stands instead of the stat's default; for an enemy it is
added to what the game gives that body (its health, armour, speed and damage), else to the default.

## Map objects

Chests, barrels and crates are map objects (`_register_map_objects` in core): the server places them when a
run starts, a player uses one with the interact key, once (or as many times as its `uses`, see [Altars](#altars)).

```gdscript
api.map_object({"id": "my_urn", "count": 10, "gold": 8.0, "breakable": true,
	"model": "models/urn.glb", "color": Color(0.4, 0.3, 0.2), "sound": "crate_break"})
# Another kind of chest, rolled among the base game's 36:
api.map_object({"id": "my_chest", "group": "chest", "weight": 10.0, "cost": 60.0, "rarity": "red",
	"model": "models/my_chest.glb", "placement": "high", "mark": "chest", "rarities": {"red": 100.0}})
```

The `object` your functions and hooks are given is a dictionary: `id`, `kind` (the id of its `api.map_object`), `pos`
(`Vector3`), `used`, `tries`, `wins`, `state` (your own plain values). `world.objects.list` holds them all by id,
`world.objects.add` returns the id of a new one, and `world.objects.price_of(player, object)` is what it costs that
player now, `{currency, price}`: a price is set for the planet and rises with what that player bought on it.

| Field | Meaning |
| --- | --- |
| `count` | How many on the map. Members of a group use the group's count instead |
| `planets`, `modes` | Placed only on these planets (`""`: the first) or in these modes; empty: in all |
| `currency` | What `cost` is paid in, see [Currencies and prices](#currencies-and-prices); left out: gold |
| `group`, `weight` | Objects of one group share its count and are rolled by weight (core: group `chest`) |
| `placement` | `"ground"` (default), `"high"` (on a prop the default jump can reach: platforms, stair steps, tower floors), `"mixed"` (`high_share` of them high, the rest on the ground), or `func(level, rng) -> Variant` (a `Vector3`, or `null` to leave it out) |
| `cost` | The first price; it rises with `price_growth` or `price_curve`, and with the difficulty only where `price_difficulty` says so |
| `gold` | Currency it gives: gold is paid times `gold_pay_start` and the planet's pay step (since API 1.32), shared between the living players |
| `rarities`, `roll_tier` | Rarity weights of the item it gives, and the `tier` that `chest.roll` handlers see (default: the id; core chests: `small`, `large`, `rare`) |
| `on_use` | `func(world, player, object)`, server only, for anything else it does |
| `sound`, `voice` | Ids of [sounds](#sounds): `sound` when it is used; `voice`, a looping one, heard round it until it is used up, so that it is found by ear (its `max_distance` says from how far; the core structures: 14 m). `""` for silence |
| `breakable`, `hit_radius` | Also used by hitting it: any blow through `world.melee_targets`, or `world.objects.strike_ray(player, from, to)` |
| `body_size` | The solid box players and shots run into, `Vector3` in metres before `scale` (default 1.2 x 0.7 x 0.8); `Vector3.ZERO` to walk through it |
| `obstacle` | Since API 1.18. `true`: the body is part of the ground too, so enemies go round it (or over it, up to 0.7 m high) and projectiles stop on it. Without it they pass through |
| `upright` | Since API 1.19. `true` for a structure: it stands straight on a slope (let the model reach a metre below y = 0) and is placed on fairly level open ground with room for its whole body, apart from the others |
| `turn` | Since API 1.37. `func(level, position) -> float`: which way it stands, radians round the vertical, the same for the model and the body; asked on the server and on every client, so it may depend on nothing else. Without it every one faces +Z |
| `reach` | Since API 1.19. How far from its middle a player can use it, metres. By default 2.5, or 1.2 past the corner of a wider body |
| `remove_on_use` | Gone once used; otherwise it stays, open and with its glow off |
| `model`, `scale`, `color`, `rarity`, `glow` | A .glb with `body` and `neon` surfaces; `color` paints the body, the neon takes the colour of `rarity`, or `glow` without one. Without a model: a box |
| `trim` | Colour of the surfaces named `plate` (plinths, cornices) |
| `lamp`, `lamp_reach` | Since API 1.23. A light of the glow's colour that burns in the object until it is spent: where, `Vector3` in metres before `scale` (default `Vector3.ZERO`: none), and how far it reaches, metres (default 1.5) |
| `paints` | Since API 1.19. Colours of surfaces with names of your own, e.g. `{"wood": Color(0.3, 0.2, 0.1)}`. Since API 1.23 a colour with an alpha below 1 makes it still water: seen through, and gone once the object is spent |
| surface `weeds` | Grass round the foot of the model: takes the colour of the ground it stands on. On open ground an object leans with the slope and stands 5 cm deep in worn earth, so let the model reach a little below y = 0 |
| `lid_turn`, `lid_move` | A mesh node named `lid` in the .glb opens: from where it stood it turns by `lid_turn` (degrees, `Vector3`, about its own origin: put that on the hinge; default `(112, 0, 0)`, back over the rear edge) and moves by `lid_move` (metres). Light and sparks come by themselves |
| node `emblem` | Since API 1.19. A mesh node of this name in the .glb is a sign over the object: it hovers, turns its front (-Y in Blender) to the camera and is gone once the object is spent. Make it big and simple: it is what is read from afar |
| `look` | `func(def) -> Node3D`, a look of your own (client) |
| `update` | Since API 1.18. `func(node, object)`, client: called when the object appears (also for one who joins) and on every change of `tries`, `wins`, `state`, `used` or `moving`. `node` is the object's node, what `look` made is its child `"Look"` |
| `mark` | On the minimap: `"chest"`, `"altar"` (a bigger diamond), `"dot"` (default) or `""` |
| `ping` | The kind of mark a ping on it makes, see [Pings](#pings); `""` (default): `chest`, `terminal` or `object` by what it is; `"-"`: it cannot be marked |
| `sound` | Played where it is used |

The name is `OBJECT_<ID>_NAME`. Map objects need a `both` mod. The hooks `object.spawn`, `object.use` (price,
gold, rarities and the odds can be changed, or the use cancelled) and `object.used` run on the server for every object,
and `chest.roll` for every object that gives an item. An item is drawn in two
steps: first the pack, by the `weight` of each (an item in no pack never comes out), then a card inside it: its rarity by the object's `rarities`, then any card of that
rarity. A pack without a card of the object's rarities is left out; a rarity the pack lacks gives its share to
the others. `world.objects.add(id, position)` places one by hand.

The game's rarities, rarest last (since API 1.30 with `epic` between `green` and `red`):

| Id | Name | Enemy weight | Common chest | Large chest | Rare chest | Terminal price |
|---|---|---|---|---|---|---|
| `white` | Common | 87.67 | 87.67 | — | — | 30 |
| `green` | Uncommon | 9.33 | 9.33 | 68 | — | 95 |
| `epic` | Epic | 2.67 | 2.67 | 26 | 66.67 | 190 |
| `red` | Legendary | 0.33 | 0.33 | 6 | 33.33 | 575 |

A table is used as it is written: a mod's chest, camp cache or altar whose `rarities` name no `epic` gives no epic
card, and its `red` stays as often as the mod said. A mod's pack without an epic card still works in the game's
chests: the share of `epic` goes to the rarities the pack has. A mod's card of `"rarity": "epic"` is drawn like any
other.

The item does not go to the player who opened the object: it is thrown out to a random side, lands within 3 m, and
lies there turning and glowing in its rarity's colour (as the mod's `icons/<id>.png` or `.svg`; without an icon, a shard)
until anybody takes it with the interact key. That fires `item.picked`. A `hidden` item goes to the opener at once.

### Altars

An altar is a map object with a deal. Core has three (`mods/core/altars.gd`), made with the calls below:
blood (health for currency, sometimes an item), chance (currency for a chance at an item) and challenge
(guards rise; beating them pays every player). Map objects of all kinds take these fields:

| Field | Meaning |
| --- | --- |
| `uses` | Times it gives its reward before it is spent (default 1) |
| `cost_growth` | Every paid try multiplies `cost` and `health_cost` by this |
| `price_growth`, `price_difficulty` | Since API 1.30. The share of its price added with every one of its group a player has paid gold for, and the power of the difficulty the price grows by (see [Currencies and prices](#currencies-and-prices)) |
| `price_curve` | Since API 1.32. The price rises along the game's curve, as a chest's does, instead of by `price_growth` |
| `price_follows` | Since API 1.32. The group (or id) whose purchases `price_growth` or `price_curve` counts; left out: its own |
| `health_cost` | Price as a share (0..1) of the player's current health, at most 0.9. The last point is never taken |
| `chance` | Chance a paid try gives anything; a miss takes the price and does not count against `uses` |
| `item_chance` | Chance the item of `rarities` comes with a successful try |
| `deferred` | The reward waits: the object is busy until you call `world.objects.complete(object)` |
| `per_player` | The item is thrown out once for every living player |
| `params` | Numbers of your own for your functions |
| `can_use` | `func(world, player, object) -> String`, server: a text key why it refuses, `""` to go on. For a price of your own, check it here and take it in `on_use`. Of an object with `choose` it is asked again at every choice |
| `words`, `words_reach` | Since API 1.37. `func(world, object) -> String`, client: words over the picture of everybody within `words_reach` metres (default 30), slow to come and go like those of the fog past the border of the map, and instead of them. `""`: none for now, and the fog round it says nothing either |
| `hint` | `func(world, player, object) -> String`, client: the line after the interact key. Say the price and the reward with numbers. `""`: no line at all |
| `report` | `func(world, player, object, result) -> Array`, server: `[text key, values...]` the player is told after a try (`result`: `won, cost, health, gold, item, spent`) |
| `bot` | `false`: test bots leave it alone |

```gdscript
# Trade 10 mana for a white item, twice.
api.map_object({"id": "mana_shrine", "count": 2, "uses": 2, "mark": "altar", "bot": false,
	"model": "models/shrine.glb", "rarities": {"white": 1.0},
	"can_use": func(_world, player, _object) -> String: return "" if player.mana >= 10.0 else "HUD_NO_MANA",
	"on_use": func(_world, player, _object) -> void: player.mana -= 10.0,
	"hint": func(_world, _player, _object) -> String: return "Святилище: 10 маны за белый предмет"})
# lang/ru.json: "OBJECT_MANA_SHRINE_NAME": "святилище маны", "HUD_NO_MANA": "Не хватает маны"
```

A `deferred` object takes the price, calls `on_use` and waits. Keep what its clients must know in `object.state`
(plain values; late joiners get it too) and send changes with `world.objects.refresh(object)`; `state.awake = true`
turns its light to the colour of danger. `world.objects.tell(peer, object, key, values)` says a line to one player
(peer 0: everybody). `world.objects.complete(object)` then gives the `gold` and the item and spends one use.
Wait with `world.after`, which stops in a pause and is dropped with the run or the level (the challenge altar does).

`hint` runs on the client, where `object` has `tries`, `wins` and `state`, but not what hooks on the server changed:
a handler that changes `chance` or `health` in `object.use` should change the text too.

To change a core altar, edit its definition (`Content.map_objects.altar_chance.chance = 0.6`, after core has
loaded) or register its id again with every field. `object.use` changes a single deal.

### Trade

Core's terminal and exchanger (`mods/core/trade.gd`, since API 1.11) are map objects that offer choices. The
terminal sells three cards, each once: what is bought is the buyer's and everybody sees it is gone (its prices rise with
the chests the buyer has paid for, see [Currencies and prices](#currencies-and-prices)). The exchanger
takes a copy of a card that may be passed on and gives a random other card of the same rarity.

A map object with `choose` costs nothing to use: it calls `on_use` to get ready, then the player gets a panel of
cards, all of them buttons for mouse, keyboard or pad. Two fields make it, two more keep the player safe meanwhile:

| Field | Meaning |
| --- | --- |
| `choices` | `func(world, player, object) -> Array`, client: the rows now, from `object.state` and the player's items. A row: `{"key": int or String, "item": item id, "cost": int, "enabled": bool, "note": String, "gives": bool}` (`gives`, since API 1.22: the player gives this item away, so its numbers are those of now) |
| `choose` | `func(world, player, object, key) -> Dictionary`, server: the player picked a row. `{"error": text key}` refuses; else it counts against `uses`, and `item` and `cost` in the result reach `report` and `object.used`. It takes the price itself. `key` comes from the client: check it |
| `safe_inside`, `safe_after` | Since API 1.29. Seconds nothing can hurt the player from the opening of the panel (default 10), and from its closing on (default 3; it takes the place of what was left of the first). Only at the first visit of each player to each object; 0: none |

```gdscript
# Sells an armor plate, as often as five times.
api.map_object({"id": "smith", "count": 1, "uses": 5, "mark": "altar", "bot": false, "model": "models/smith.glb",
	"choices": func(_world, player, _object) -> Array:
		return [{"key": 0, "item": "armor_plate", "cost": 20, "enabled": player.gold >= 20}],
	"choose": func(world, player, _object, _key) -> Dictionary:
		if player.gold < 20:
			return {"error": "HUD_NOT_ENOUGH_GOLD"}
		player.gold -= 20
		world.give_item(player, "armor_plate")
		return {"item": "armor_plate", "cost": 20}})
# lang/ru.json: "OBJECT_SMITH_NAME": "кузнец", "OBJECT_SMITH_DESC": "..." (the panel's line under the name, optional)
```

The terminal's numbers are in its `params`: `offers` (how many cards), `rarities` (weights of each card's rarity; the
pack is then drawn as in a chest) and `prices` (by rarity, at difficulty 1; they grow with it like the chests').
`Content.map_objects.terminal.params.prices.white = 20.0` changes one. The hook `trade.offers` changes what one terminal
sells, `object.choose` sees or stops a choice, `chest.roll` sees each card drawn (`tier` "terminal" or "exchanger").
`world.take_item(player, id, count)` takes copies away, `world.objects.roll_item(tier, rarity weights, without)` draws a
card as a chest does.

## Builds

Since API 1.18. A player's numbers, abilities, items and healing are open to mods. The complete example is
`tools/tests/mods/example_shapeshifter`: a second form with another character's body and weapons, a resource that
`can_use` spends and an effect that carries stats.

### Stats without items

```gdscript
# An effect gives stats for as long as it lasts, per stack.
api.effect({"id": "war_cry", "duration": 8.0, "max_stacks": 3, "stats": {"damage_pct": 10.0, "move_speed": 0.5}})

# Server: stats that last until you take them back, one set per source. {} removes it.
world.set_modifier(player_ref, "my_talents", {"max_health": 40.0, "cooldown_pct": -15.0})
```

Both work on players and enemies, and reach the owning client, so its prediction holds. Modifiers follow a player
through a reconnect and are gone with a new run; a saved run does not keep them (store what they come from with
`run.save` and set them again). `stats.compute` also gets `body` (a ref) and `world` where they are known.
Negative `stats` make an effect a harmful one unless it says `"buff": true`.

### Whether an ability may be used, and its price

```gdscript
api.ability({"id": "finisher", "cooldown": 1.0, "can_use": _can_finish, "predict": _spend, "use": _strike})

func _can_finish(player: Player, _stacks: int) -> bool:
	return int(player.motor.get("combo", 0)) >= 3    # motor state: the server and the owner's client both have it

# A silence, a discount: the same question for every ability of every player.
api.on("ability.check", func(ctx: Dictionary) -> void:
	var who := {"kind": "player", "id": ctx.body.peer_id}
	if Effects.stacks(ctx.world, who, "silence") > 0:
		ctx.cancel = true)
```

`can_use` and `ability.check` run before a charge and mana are spent, on the server and on the predicting client
(and for the HUD), many times over: only read what both have (stats, mana, effects, `motor`), and register them in a
`both` mod. A refused press gets the usual sound, and the HUD slot shows the ability held back. `ability.check` may
change `mana` and `cooldown`. The stats `cooldown_pct` (a weapon keeps its own pace) and `mana_cost_pct` change every
ability of a player; the HUD and the tips show the result (`Abilities.cost_of`, `cooldown_of`).

### Forms

`world.set_character(player, "bear", true)` turns a player into another character: with `keep_items` what was
collected stays, only what the old character started with is swapped, and the share of health is kept. The abilities
of the new form arrive ready. A character with `"selectable": false` is such a form: the character selection does not
offer it, who reconnects comes back in it, and a new run gives the player the character they picked.

### What a player may take

```gdscript
api.item({"id": "crown", "max_copies": 1})                     # one is all a player holds
api.item({"id": "quiver", "characters": ["archer"]})           # nobody else takes it

api.on("item.before_take", func(ctx: Dictionary) -> void:      # also: count, why (a translation key), cancel
	if ctx.item == "greed_idol" and ctx.world.players[ctx.player.id].gold < 100.0:
		ctx.why = "HUD_GREED_TOO_POOR"
		ctx.cancel = true)

api.on("items.changed", func(ctx: Dictionary) -> void:         # found, passed, dropped, taken, a new character
	print(ctx.item, ": ", ctx.before, " -> ", ctx.after))
```

`max_copies` and `characters` count for chests, pickups, gifts from other players, trades and `world.give_item`
(which returns how many were taken), not for enemies. A refused pickup stays on the ground and the player is told
why; `world.take_refusal(player, item)` asks the same without giving. A chest does not roll an item that nobody in the
run may take, and `chest.roll` is told whom it is for (`player`).

### Healing, mana and the last word on damage

```gdscript
api.on("heal.before", func(ctx: Dictionary) -> void:           # reason: "heal", "regen", "lifesteal" or a mod's own
	if ctx.reason == "lifesteal" and ctx.world.ref_stacks(ctx.target, "anti_heal") > 0:
		ctx.cancel = true)

api.on("damage.crit", func(ctx: Dictionary) -> void:           # before the roll: chance (1 = sure), mult, cancel
	if "backstab" in ctx.tags:
		ctx.chance = 1.0)

api.on("damage.apply", func(ctx: Dictionary) -> void:          # after armor and resistances, before barriers
	if ctx.target.kind == "player":
		ctx.amount = minf(ctx.amount, 50.0))                   # no hit takes more than 50
```

`world.ref_heal(ref, amount, source, reason)` and `world.restore_mana(ref, amount, source, reason)` say who gives and
why. `mana.before` is the same for mana; its `"regen"` is predicted by the owner's client too, so register it in a
`both` mod. Regeneration asks only while somebody listens.
## Building during a run

Since API 1.18. `world.solids` puts boxes into the level while the run goes on: walls, doors, roofs, bridges. The
server calls it, everybody is told, late joiners too.

```gdscript
var wall := world.solids.add({"center": Vector3(0, 2, 10), "size": Vector3(8, 4, 1), "yaw": 0.3})
var door := world.solids.add({"center": Vector3(6, 2, 10), "size": Vector3(3, 4, 1), "color": Color.SADDLE_BROWN})
world.solids.open(door)          # sinks away; open(door, false) stands it up again
world.solids.remove(wall)        # the ground under it is as it was
```

| Field of `add` | Meaning |
| --- | --- |
| `center`, `size` | `Vector3`, the middle of the box and its sides, each above 0 and at most 200 |
| `yaw` | Turned round the vertical, radians |
| `walkable` | `true` (default): its top is the ground. Enemies walk round it or climb on it, their paths are searched anew, projectiles stop on it, things and enemies are put on top of it. `false`: it is overhead, see [Roofs](#roofs) |
| `players` | `true` (default): a body that players, hitscan shots and the camera stop at. `false`: they pass |
| `open` | `true`: not there yet, until `open(id, false)` |
| `color` or `model` | The look: a box of this colour, or a .glb of your mod (`api.mod.dir + "/models/gate.glb"`) whose origin is the middle of the box's floor |
| `data` | Plain values of yours; the clients see them in `world.solids.list[id].data` |

Whoever stands inside a new solid (or a door that shuts) is moved: up onto it if its top is within a step of their
feet, else out of its nearest free side. `"solid.draw"` lets a mod draw a solid its own way, `"solid.changed"` see it
open and close.

Solids are not part of a saved run, and another level or run starts without them: build yours on `run.started`
(also when `resumed`) and `level.changed`, and take what your mod's state says is open from [`run.save`](#keeping-it-with-a-saved-run).

Things to know:

- The ground is a grid of 0.5 m cells. A wall thinner than 0.72 m stops enemies as if it were that thick; make walls
  about 1 m thick.
- A client hears of a change a moment after the server. A player running into a wall that just appeared may be set
  back once; on a link that loses packets, a few times.
- Rain and snow fall through roofs and through what was put up during a run. Map objects inside a new solid stay: remove them.
- A solid does not move. For a lift, a ferry or a vehicle use [Moving platforms](#moving-platforms-and-vehicles).

### Roofs

A box with `walkable: false` collides and is drawn but is not the ground: players, enemies and items are on the floor
under it, projectiles and enemies' lines of sight stop at it, flyers duck under it, and enemies are spawned under it.
It makes a building or a cave of one storey. Two floors above each other, to walk on both, are not possible: enemies
and paths know one height of the ground at every spot.

```gdscript
world.solids.add({"center": Vector3(0, 4.2, 0), "size": Vector3(10, 0.4, 10), "walkable": false})
# In a generator or a planet's `shape`:
layout.add_box(Vector3(0, 4.2, 0), Vector3(10, 0.4, 10), Color(0.3, 0.3, 0.35), false)
```

A [level piece](level-blocks.md) says it with a seventh element of a box: `[cx, cy, cz, sx, sy, sz, false]`.

### A vault

Since API 1.31. A level may lie under a vault: a second height field over the ground, the height of the underside of
what is overhead, on the same grid of one metre. Where it is `INF` the sky is open. Everything at and above it is rock,
so caves are halls and passages left between the two: a wall is the ground rising steeply until it meets the vault. A
generator or a planet's `shape` fills it; the base game's cave, the Hollow (`mods/core/hollow_plan.gd`), does.

```gdscript
# In a generator or a planet's `shape`: a long hall 9 m high, rock all round.
layout.shape(func(x: float, z: float) -> float: return 0.0 if absf(x) < 8.0 else 14.0)
layout.roof(func(x: float, z: float) -> float: return 9.0)
```

`layout.vault_at(x, z)` reads it, `layout.has_vault()` asks whether there is one. It is drawn with the material of the
ground and collides like it; players, hitscan shots, projectiles and thrown bodies stop at it, flyers go round its rock
by the same paths as walkers, climbers do not climb into it, and no enemy, chest or object is put inside it. A cell with
less than 2 m between ground and vault is closed to enemies, so make passages at least 8 m wide and 6 m high. The keys
of the ground's own look apply to it too. A level under a vault has no shadows of the sun, no far ground and no horizon
pieces (`vista`); the chests and objects are put only where the spawn can be walked from (`world.level.open_spots()`), so
keep every hall joined to it. A level without a vault behaves as before and pays nothing for it.

`layout.notes` is a dictionary of plain values a generator or a `shape` leaves about the level it made, for the
planet's own code (where a pit lies): the same on the server and every client.

### Things to use with the interact key

A lever, a person to talk to, a vehicle to get into: the hook `interact.find` offers them to the interact key and to
its hint. It is asked on both sides, so use a `both` mod; `use` runs on the server, which checks the reach itself.

```gdscript
const LEVER := Vector3(4, 0, 2)

func _mod_init() -> void:
	api.on("interact.find", func(ctx: Dictionary) -> void:
		ctx.candidates.append({"position": LEVER, "reach": 2.0, "hint": "MY_LEVER", "use": _pull}))

func _pull(world: World, player: Player, candidate: Dictionary) -> void:
	world.chat.system("MY_LEVER_PULLED", [player.player_name])
```

The nearest thing in reach wins: a mod's candidate, a map object or an item lying there. What the client needs to know
to find it (where the lever is, if the server decides that) can travel in a solid's `data`.

### Map objects and items during a run

`world.objects.add` and `remove` work at any time. `world.objects.move(id, position, seconds)` carries one there in a
straight line (following the ground, if it starts and ends on it), for a walking merchant or a payload: the server
sends the move once and everybody plays it. While it moves, `object.moving` is the direction it goes, `update` is
called as it sets out and as it arrives, and an `obstacle` is off the ground until it stops.

`world.pickups.place(item_id, position)` lays an item on the ground without a player (returns its id), and
`world.pickups.remove(id)` takes it away.

## Moving platforms and vehicles

Since API 1.18. `world.platforms` puts up boxes and discs that move and carry whoever stands on them: lifts, ferries,
turntables, vehicles. The server adds them and everybody is told, late joiners too. A platform and its path are sent
once, so both sides know where it is at any time of the run; a player's prediction runs each input with the platforms
posed at that input's time, and riding one costs no more corrections than walking on the ground.

```gdscript
var lift := world.platforms.add({"size": Vector3(4, 0.4, 4), "loop": "pingpong", "time": 4.0, "wait": 2.0,
	"ease": "smooth", "path": [Vector3(8, 0.2, 0), Vector3(8, 7, 0)]})
# A ferry that turns round on the way: a point may say its yaw, its leg's seconds and its pause.
world.platforms.add({"size": Vector3(4, 0.3, 6), "loop": "pingpong", "time": 8.0, "path": [
	{"center": Vector3(-8, 0.2, 0), "yaw": 0.0}, {"center": Vector3(-8, 0.2, -18), "yaw": PI, "wait": 3.0}]})
world.platforms.stop(lift)
```

| Field of `add` | Meaning |
| --- | --- |
| `size` | `Vector3`, the sides, each above 0 and at most 40; of a cylinder `x` is its diameter and `y` its height |
| `shape` | `"box"` (default) or `"cylinder"` |
| `center`, `yaw` | Where the middle is and how it is turned, when there is no `path` |
| `path` | Points (`Vector3`, or `{center, yaw, time, wait}`) or a function of time `{"func": id, "args": value}` |
| `loop` | `"loop"` (default: from the last point on to the first), `"pingpong"` (there and back), `"once"` |
| `time`, `wait`, `ease` | Seconds of a leg (4), of the pause at each point (0), `"linear"` or `"smooth"` |
| `start` | The run's time (`world.run_time`) it sets off, now by default |
| `color` or `model` | The look: a colour of the plain shape, or a .glb whose origin is the middle of the floor |
| `data` | Plain values of yours; both sides see them in `world.platforms.list[id].data` |
| `seats`, `exit_jump`, `turn_view` | Places to sit (`Vector3` from the middle; one on top by default), a jump gets up (true), riders' views turn with it (true) |
| `drive` | The id of an `api.platform_drive`: a vehicle, which goes where its driver takes it instead of along a path |

On the server: `add(d)` returns the id, `remove(id)`, `set_path(id, path, {start, loop, time, wait, ease})`,
`stop(id, at)`. A change of a running platform takes effect a quarter of a second later (`start`, `at`), so that the
clients hear of it before they get there; a shorter notice costs a rider on a slow link a correction. On both sides:
`pose(id, time)`, `velocity_at(id, point, time)`, `under(point)` (the platform whose top is there), `driver_of(id)`,
`list`. `"platform.draw"` draws one your own way.

A path function says where the platform is so many seconds after it set off, and must give the same everywhere: no
random numbers, nothing of the match. Register it on both sides:

```gdscript
api.platform_path("my_mod:circle", func(t: float, args: Dictionary) -> Variant:
	return [args.middle + Vector3(cos(t * 0.5), 0.0, sin(t * 0.5)) * 6.0, -t * 0.5])  # [center, yaw]
world.platforms.add({"size": Vector3(3, 0.4, 3), "path": {"func": "my_mod:circle", "args": {"middle": Vector3(0, 1, 0)}}})
```

**What it does to what is there.** A player on top is carried and turned; off its edge or jumping they keep its speed
until they land, so a jump on a moving platform comes down where it took off. A side pushes; caught between it and a wall,
a player is put beside or on it, never into the ground. A low top (0.4 m) is stepped onto. Enemies stand on platforms
and ride them (a low one they walk under they go up onto) and are pushed aside by tall ones; their paths do not know of
them. Shots, projectiles and the camera stop at them; items lying on one go with it. The state of the ride is in
`player.motor.ride`.

**Seats and vehicles.** `sit(id, player, seat)` seats a player (or a peer id; `-1`: any free seat), `drive(id, player)`
gives the wheel (seat 0), `drive(id, 0)` and `leave(player)` take them off; a jump gets off too. A seated player is not
moved by the keys; their weapons and abilities work. Offer the seat to the interact key with
[`interact.find`](#things-to-use-with-the-interact-key).

A vehicle's drive is a function of the driver's input that changes the platform's state; the game then moves it by the
velocity and stops it at the level:

```gdscript
func _mod_init() -> void:  # both sides
	api.platform_drive("my_mod:hover", func(input: Dictionary, state: Dictionary, delta: float) -> void:
		var move: Vector2 = input.move  # zero without a driver
		var wish := Basis(Vector3.UP, input.yaw) * Vector3(move.x, 0.0, move.y) * 10.0
		var flat := Vector3(state.velocity.x, 0.0, state.velocity.z).move_toward(wish, 12.0 * delta)
		state.velocity = Vector3(flat.x, (input.ground + 0.9 - state.center.y) * 6.0, flat.z))

# Server:
var sled := world.platforms.add({"size": Vector3(2, 0.4, 3), "center": Vector3(0, 1, 0), "drive": "my_mod:hover"})
world.platforms.drive(sled, player)
```

`input`: `move` (the movement keys), `yaw`, `pitch`, `buttons` (`NetConst.BTN_*`), `driven`, `time`, `ground` (the
level's height under it), `frame`, `world`, `platform`. `state`: `center`, `yaw`, `velocity`, `data` (plain values of
yours, sent along). It runs on the server, and in the driver's own client, so that the vehicle answers at once; the
client goes by `input`, `state` and the level alone, and is set right by the server. A drive that needs more than that
takes `api.platform_drive(id, func, false)`: then only the server runs it, and the driver sees it a round trip late.

The example mod `tools/tests/mods/example_lift` has a lift, a ferry that turns and a hover sled for two.

Things to know:

- Platforms are not part of the ground: enemies' paths, `level.height_at` and map objects do not see them.
- They are not part of a saved run, and another level or run starts without them: add yours on `run.started` and
  `level.changed`.
- A vehicle stops at the level and at solids, not at enemies or players: it pushes them.
- A passenger standing (not seated) on a vehicle another drives may be set back a little when it turns sharply.
## Entities

A thing of the mod's own that stands in the world and is neither an enemy nor a map object (since API 1.18): a turret,
a payload to escort, a totem, a trap, somebody to talk to. It is registered on both sides, the server spawns and moves
it, and the clients are told and draw it, those who join late too.

```gdscript
api.entity({"id": "my_totem", "health": 120.0, "radius": 0.5, "height": 1.6, "solid": true, "lifetime": 20.0,
	"model": "models/totem.glb",
	"tick": func(world: World, e: Dictionary, delta: float) -> void:
		e.memory.wait = float(e.memory.get("wait", 0.0)) - delta
		if e.memory.wait <= 0.0:
			e.memory.wait = 1.0
			for i: int in world.enemies.nearest(e.position, 6.0, 8):
				Combat.deal(world, Entities.ref(e.id), {"kind": "enemy", "id": i}, 5.0, "magical", 0.0)})

# On the server, say in an ability:
world.entities.spawn("my_totem", at, {"owner": caster})
```

| Field | |
| --- | --- |
| `id`, `name_key` | The name over its bar and by the interact key: `ENTITY_<ID>_NAME` in `lang/ru.json` |
| `radius`, `height` | The upright cylinder on its position that shots, blows and enemies meet, metres |
| `health` | 0 (default): it cannot be hurt, nothing targets it, no bar |
| `side` | As [sides](#sides-and-allies): `"players"` (default), `""` hostile, or a faction |
| `solid` | Players and enemies run into it; shots that strike at once, thrown weapons and the camera stop at it, the players' own too. Projectiles pass through, unless it can be hurt and is not of their side |
| `speed` | Metres a second of `move` without a time |
| `lifetime` | Seconds until it is removed; 0: none |
| `keep` | It goes on to the next level, near its owner; anything else is gone with the level |
| `tick` | Server: `func(world, entity, delta)`, every enemy step |
| `on_hit`, `on_death` | Server: `func(world, entity, hit)` with `attacker, amount, type, tags, killed`; `func(world, entity, attacker)`. `on_death` may give it health again (`world.ref_heal`), and it stays |
| `use`, `hint`, `use_reach` | The interact key: server `func(world, player, entity)`; the line shown, a text key or on the client `func(world, player, entity) -> String` (`""`: nothing to do); metres from its side |
| `view`, `model`, `scale` | `func(def, entity) -> Node3D`, or a `.glb` with its origin on the ground; without either a plain cylinder of `color` |
| `update` | Client: `func(node, entity)` when it appears and when its state or health changes or a move starts or ends |
| `mark`, `color` | `"dot"` (default) or `""` on the minimap, in this colour |
| `values` | Numbers of your own |

**The server** works through `world.entities`:

```gdscript
var id := world.entities.spawn("my_cart", at, {"owner": ctx.player, "yaw": 0.0, "state": {"load": 0},
	"side": "players", "health": 300.0, "lifetime": 0.0})  # -1: no such entity, or no room
world.entities.move(id, to, 4.0)          # in 4 seconds; without the time at its `speed`
world.entities.move(id, to, 0.0)          # there at once; to where it is: stop
world.entities.turn(id, yaw)              # radians, 0 faces -Z
world.entities.set_state(id, {"load": 3}) # plain values, at most 4096 bytes, replaces the lot
world.entities.hurt(id, 25.0)             # returns the health it took
world.entities.remove(id)
world.entities.info(id)                   # {} once it is gone
world.entities.near(point, 8.0, func(e: Dictionary) -> bool: return e.def == "my_cart")  # ids, nearest first
```

An entity is a dictionary: `id, def, position, yaw, side, team, owner, health, max_health, state, memory, left, keep`,
and `moving` (the way it goes) while it moves. Read it, and change it through the methods; only `memory` is yours to
write, and only the server has it. `state` is what the clients see. `owner` is a number (`world.encode_ref`): a peer
id when a player owns it, 0 for nobody.

**A body like any other.** `{"kind": "entity", "id": id}` (`Entities.ref(id)`) goes wherever a
[body reference](#damage-and-barriers) does:

- `Combat.deal` hurts it and `world.ref_heal` heals it; as an attacker it deals damage for its side. Its own side is
  spared, by a player too unless friendly fire is on; one of the players never hurts them. With [teams](#teams) it is
  of its owner's team, and the other teams are its foes.
- The players' bullets, pellets, beams, thrown weapons, projectiles, blasts, melee sweeps and item effects reach the
  hostile ones and pass over their own. Enemies of another side go for it (bosses keep to the players), and their
  melee, shots and telegraphed attacks hit it. `world.set_targeting` hides it or makes it draw more.
- `world.shot_ray`, `world.projectiles.spawn` and `world.ref_aim` take it as the shooter: a turret fires as anyone
  does, and what it kills counts for the player who owns it (`enemy.killed`, `tags.entity`). A kill by one that is
  nobody's or of a faction pays nobody.
- Effects that deal damage burn on it; slows, stuns and buffs do not take. It has no barriers, is not pushed, and has
  no size or pace to change (`world.set_body` answers false).
- Not by itself: aim assist, `world.aim_ray`, `world.melee_targets` and `world.chain_targets` see enemies only, lag
  compensation does not rewind entities, and enemies find no way round walls to one: they walk straight at it.

**The network** carries events, never a path: it appeared, it goes from here to there in so many seconds, its state,
its health (in hundredths, a few times a second), it is gone. At most `entity_max` (a [rule](#rules), 128) at once.
Entities are not part of a saved run.

**Hooks.** Server: `entity.spawned` (`world, entity`), `entity.hurt` (`world, entity, attacker, amount, type, tags`),
`entity.died` (`world, entity, attacker`). Client: `entity.view` (`world, entity, node, cancel`), to dress another
mod's entity or replace its look.

## Passing items

On the character sheet (Tab) G (`drop_item`) drops one copy of the item under the cursor. It lies in the
world in its rarity's colour, and anybody takes it with the interact key. Innate and hidden items, the weapons
a character starts with and items with `"droppable": false` stay with their owner; `item.drop` can cancel a
drop. A taken item fires `item.taken`, not `item.picked`, brings no health and no ready ability charges, so
handlers of `item.picked` can't be fed by passing one item back and forth. At most 48 dropped items lie around.

## Elites

An elite is an ordinary enemy body with a modifier: items of its own, more health and reward, a colour and a size.
What it *does* is all in the items, so anything an item can do can make an elite. `mods/core/elites.gd` is the
example, and `mods/core/elite_powers.gd` what most of its items do. The base game's eleven: "fiery" (its attacks set
alight), "shielded" (a barrier every 8 s), "fast", "splitting" (leaves three small ones), "mending" (heals those
near), "grasping" (drags in whoever is inside its ring), "frosty" (leaves patches of frost), "blinking" (steps out
beside its target), "mirrored" (turns ranged blows away from the front for a while), "bloated" (bursts after it
dies) and "leeching" (drinks mana).

```gdscript
# An item only elites carry: not in chests, not in the director's ordinary roll.
api.item({"id": "thorn_hide", "rarity": "yellow", "chest_allowed": false, "enemy_allowed": false,
	"stats": {"armor": 30.0}})
api.elite({"id": "armored", "items": {"thorn_hide": 1}, "color": Color(0.7, 0.45, 1.0),
	"cost_mult": 3.5, "weight": 1.0, "min_difficulty": 2.0, "health_mult": 3.0, "gold_mult": 3.5,
	"control_resist": 30.0, "size": [1.5, 2.0], "mark": "square", "feature": "plates"})
# lang/ru.json: "ELITE_ARMORED_NAME": "Ржавый|Ржавая|Ржавое"
```

The name is an epithet put in front of the enemy's: «Ржавый Шкребунок». In a language with genders give its
masculine, feminine and neuter forms with `|` between them; one form alone suits every enemy. An enemy whose name is
not masculine says so in the text `ENEMY_<ID>_GENDER`: `"f"` or `"n"`.

| Key | Meaning |
| --- | --- |
| `items` | item id → copies, on top of what the director rolls for the enemy |
| `color` | Outline, glow and name. Keep away from bright red, which means danger |
| `cost_mult` | The director pays the enemy's `cost` times this |
| `weight`, `min_difficulty` | Which elite is picked, and from what difficulty (`weight` 0: never by the director) |
| `health_mult`, `gold_mult`, `xp_mult` | Health, the gold it pays and the experience it gives (as much more as gold unless said; since API 1.29) |
| `control_resist` | Added to the enemy's, percent |
| `scale` | How much bigger it is drawn. Without `size` this is looks only: hits and movement are unchanged |
| `size` | `[min, max]`, since API 1.30: each elite rolls its own size between the two, times `scale` (1.2 if left out), and its body really is that big: what hits it, what it blocks, how far the blows out of its body reach. The base game's is `[1.5, 2.0]` |
| `mark` | Since API 1.30: a shape of `Access.MARKS` drawn before its name when the player turned color marks on |
| `blind_colors` | Since API 1.30: its colour per kind of colour blindness, as `Access.color` takes it |
| `feature` | Since API 1.30: what it wears, so that it is read before it strikes: `flames`, `plates`, `fins`, `lumps`, `lantern`, `claws`, `ice`, `rings`, `mirror`, `sacs`, `orb` |
| `view` | Since API 1.30: `func(parent: Node3D, info: Dictionary) -> Node3D`, on the clients, in place of `feature`: `info` holds `id`, `radius`, `height` and `color`; the node stands at the enemy's feet, facing -Z. Give it `func told(what: String, value: Variant)` to hear `tell_elite` |

The director makes a share of its enemies elite, from none at difficulty 1 by 5% a point up to 12%, and saves
up for the price. `director.spawn` sees the choice (`elite`) and may change it. Bosses are never elite.
`world.enemies.spawn(id, position, items, hp_mult, elite_id)` places one by hand (a big one is moved off a wall it
would stand in), and `--test-elite=fiery` makes every enemy that elite. `world.enemies.tell_elite(slot, what, value)`
(since API 1.30) tells the clients once something about an elite that its record does not show, for its `view`.
Players see the colour, the size, what it wears and, aiming at one, its name; the end screen names it and its items.
A mod with elites has to be `both` (the client draws them), and there is room for 31.

The stat `barrier_pulse_pct` (share of maximum health as a barrier, 4 s every 8 s) works for any body.
Give `"enemy_allowed": false` to an item that does nothing for an enemy (an extra jump, mana, sliding, an
ability to press), or the director hands it out to no effect.

## Bosses and finales

In the middle of the level's target site stands the boss point. A player next to it presses "interact", the boss
arrives, and killing it leads to the finale. Everything about it is data and hooks; `mods/core/boss.gd` is the full
example.

A boss is an enemy with a `boss` dictionary. The director never rolls it (but for a [mini-boss](#mini-bosses)); the
point brings one of the bosses of the planet the level is on (`boss.activate` can choose another).

**Which boss waits where** (since API 1.12) is data of the planet: `"boss"` is one enemy id or an array of them, and the
point then names the boss before anybody calls it. A planet that names none gets one of the bosses no planet names, so
a mod that only adds a boss still sees it on the first planet. A boss with `"default": true` stays among those even
when a planet names it too: the Rotten Tree does, so the first planet keeps it while the last city borrows it. The base
game's second planet, the Ashen Coast, names `drowned_keeper`.

```gdscript
api.planet({"id": "ice", "boss": "frost_queen"})
```

```gdscript
api.enemy_attack({"id": "frost_ring", "shape": "circle", "radius": 10.0, "height": 0.8, "damage": 25.0,
	"windup": 1.5, "cooldown": 9.0, "warn_sound": "boss_warning", "hit_sound": "boss_slam"})
api.item({"id": "frost_heart", "enemy_attacks": ["frost_ring"], "chest_allowed": false, "enemy_allowed": false})
api.enemy({"id": "frost_queen", "health": 2500.0, "radius": 1.5, "height": 4.0, "weight": 0.0,
	"control_resist": 80.0, "model": "models/queen.glb", "boss": {
		"phases": [
			{"below": 1.0, "items": {"frost_heart": 1}, "name_key": "PHASE_COLD"},
			{"below": 0.4, "items": {"treant_deeproots": 1}, "name_key": "PHASE_ROOTS"},  # the Rotten Tree's roots
		],
		"health_per_player": 0.8,      # share of health added per further player
		"health_per_difficulty": 1.5,  # and per point of difficulty above 1
		"health_difficulty_power": 1.0, # those points are taken to this power first: above 1 it grows ever faster (since API 1.31)
		"arrival": "frost_ring",       # the blow it arrives with; its windup is the arrival time
		# "beside": 17.0,              # it arrives this many metres beside its point, not in the beam there (since API 1.38)
		"director_rate": 0.25,         # the director's pace during the fight
		"drops": {"frost_crown": 1},   # what every living player is thrown when it falls (since API 1.12)
		"roar": "boss_roar",           # the sound of its arrival and of a new phase
		# "call": "boss_call",         # the sound of its arrival, when it should not bellow until it stands
		"line_key": "FROST_LINE",      # a line of its story, told as it arrives
		"music": "boss",               # the music track of the fight
		"finale": "evacuation",        # "victory" (the default): the run is won at once
		"evacuation": {"time": 120.0}, # changes to the rules evacuation_*
	}})
```

**Phases are items.** Under `below` (share of health left) the boss gains that phase's items: their stats apply
and their `enemy_attacks` join its attacks. Any enemy given such an item attacks the same way, so a mod can put
a boss's attack on a golem (`--test-enemy-item=treant_limbs` to try).

**A boss and the sea** (since API 1.12). On a planet with a [tide](#game-modes-and-levels) a phase may call the sea:
`"tide": {"above": 0.45, "seconds": 7.0}` under it brings it that many metres over the ground at the boss point,
`{"height": -0.2}` to a height as the planet's tide counts it, `{"low": true}` out to the planet's low water. The boss's
`arrival_tide` does the same while it arrives. When the boss dies, or the run is reset, the sea goes back to its own
clock. A level without a tide ignores all of it, so such a boss works anywhere. In code, on the server:
`world.call_tide(height, seconds)` and `world.release_tide(seconds)`. `"tide_proof": true` on an enemy: water does not
slow it.

**Attacks** are telegraphed in the danger colour, warn with `warn_sound` and land `windup` seconds later; the
server decides who is still inside. Each kind of attack of the base bosses has a warning of its own, so that a player
learns it: `boss_call` (a boss arriving), `boss_warning` (a blow), `treant_warn_fall` (to the side), `treant_warn_roots`,
`treant_warn_sink`, `treant_warn_burst`, `keeper_call`, `keeper_warn_blow`, `keeper_warn_spout`, `keeper_warn_wave`, `keeper_warn_lamp`,
`keeper_warn_flare`. A mod names any of them
or brings its own; registering an id again (`api.sound`) replaces that warning. `shape`:

| Shape | What it does | Keys besides `damage`, `damage_type`, `windup`, `cooldown`, `recover`, `min_range`, `max_range` |
| --- | --- | --- |
| `circle` | Round the enemy, under each player with `"at": "players"` (up to `count`), or under the nearest one with `"at": "target"` | `radius`, `height` (> 0: can be jumped over), `at`, `count` |
| `cone` | In front, towards the nearest player | `reach`, `angle` (half angle) |
| `leap` | A circle where the nearest player stands; the enemy jumps there | `radius` |
| `dive` | A circle where the nearest player stands; in the last `duration` seconds of the windup the enemy swoops down into it, and stays low while it recovers (flyers). At a player more than 3 m off the ground the circle hangs in the air where the player is (since API 1.30) | `radius`, `duration` (of the swoop), `recover` |
| `beams` | Beams turning round the enemy for `duration` seconds, to be jumped over | `count`, `length`, `width`, `spin` (°/s), `beam_height`, `duration` |
| `summon` | Enemies appear round it | `summon` (id → number for one player), `per_player` |
| `wave` | A blow on the ground ahead, then a ring running out from it over the ground (not up cliffs), to be jumped over | `reach` (how far ahead), `radius` (of the blow), `length`, `width`, `duration` (of the ring), `height`, `wave_damage` (of the ring; left out: `damage`) |
| `vines` | Seizes the nearest enemies, holds them up and throws them at the players in turn; bosses are never taken | `radius` (how far it reaches), `count`, `per_player`, `duration` (of all `count` throws), `summon` (whom it pulls out of the ground when too few are near), `throws` (id of the `circle` attack a thrown enemy comes down as) |
| `volley` | Shots at every player in reach, up in the air too (since API 1.29) | `projectile`, `salvos`, `duration`, `spread`, `lead`, `muzzle`, `pickup`, see below |

**Shots, and those who fly** (since API 1.29). A blow on the ground reaches 3 m up, so whoever flies higher is safe from all the
shapes above. A `volley` fires a [projectile](#projectiles) at each of them, wherever they are:

```gdscript
api.projectile({"id": "my_clod", "speed": 27.0, "gravity": 7.0, "radius": 0.55, "shape": "rock", "glow": 0.0, "splash_radius": 1.6})
api.enemy_attack({"id": "my_spit", "anim": "spit", "shape": "volley", "projectile": "my_clod", "salvos": [1, 3],
	"duration": 0.6, "spread": 7.0, "muzzle": Vector3(0.0, 4.9, -3.9), "damage": 16.0, "knock": 11.0, "knock_up": 5.0,
	"windup": 1.2, "recover": 0.9, "cooldown": 6.0, "min_range": 9.0, "max_range": 70.0})
```

- `salvos`: how many shots side by side in each, `spread` degrees apart. The first leaves as the windup ends, the last
  `duration` seconds later (0, all at once, if left out). `damage` is that of one shot; its type, splash and effect are the projectile's.
- `lead`: 1 aims where a moving target will be, 0 where it is. Its shots fly on by themselves, so a turn in time dodges them.
- `muzzle`: where they leave, metres from the enemy's feet (x to its right, y up, z behind it). What is about to fly is
  seen growing there over the windup, or, with `pickup`, is brought there from that place (a block off its back).
- `hit_sound` sounds as each salvo leaves; what is heard where a shot hits is the projectile's.

`"air": true` says that an attack of another shape reaches who flies too (the Guardian's falling blocks); a volley always
does. While the nearest target is up in the air, an enemy with several attacks ready picks among those.

Since API 1.30 `"reach_up"` says how many metres up a blow reaches instead of 3, and `"grows": false` keeps the attack
its own size whatever the size of the enemy (a ring that drags players in, a mark under where it will step out).

**On the move** (since API 1.34). `"moves": 0.6` lets the enemy walk on at that share of its speed while the attack is under
way, from the telegraph to the end of `recover`, instead of standing. It is for an enemy whose `behavior` says where it goes
(a boss's does), and it starts no other attack meanwhile. The telegraph stays where it was shown, so it suits volleys,
marks under the players and shapes of your own that follow the enemy; a volley's shots leave from where the enemy is by
then. In code: `world.enemy_attacks.is_striding(slot)`.

**An effect on the hit.** `"effect": "<effect id>"` is left on every player the attack hits and does not dodge, for
`effect_time` seconds (without it, the effect's own `duration`; since API 1.16). The grabber's `grabbed` slows the legs
and leaves the jump and the dash.

A telegraph lying where the tide covers the ground is drawn on the sea above it, so that it is seen; the hit is still
judged from the ground.

**A lobbed shell.** `"lob": "<projectile id>"` shows that projectile arcing from the caster into the first circle over
the windup, and bursting there as the blow lands (its `impact_vfx`, else `projectile_impact`, with `radius` of the
circle). It is only a picture: the circle is what hits.

**Knockback.** `knock` and `knock_up` (m/s, along the ground and up) fling the players an attack of any shape hits. With
`"shove": true` it flings the other enemies in it too, without hurting them; wide ones and those with `control_resist` fly
less far, bosses stand. A negative `knock` drags towards the middle of the attack instead (since API 1.12). What a
player dodges does not fling him. A hook sees and may change it as `tags.knock` in
`damage.before` and `damage.after`; the dial `knockback` scales it all. In code: `player.knock(push)`,
`world.enemies.toss(slot, push)` and `world.enemies.throw_at(slot, position, seconds)`.

**Currents, dry places and looks** (since API 1.12).

- `"current": 1.8, "current_radius": 22.0` on an attack: while it is under way, whoever stands that near its first point
  is carried towards it, m/s. The server moves them and the client predicts it (`world.current_at(feet)`).
- A current's telegraph may shelter and lift (since API 1.35), set in `aim` so that the client predicts the same.
  `t.lee`, boxes `[centre, size, yaw]`: whoever stands up to `EnemyAttacks.LEE_REACH` (9 m) behind one of them, down the
  current, is not carried. `t.aloft`, `[height, times]`: whoever is higher than that above the first point is carried
  that many times as hard. `t.within`, `[middle, radius]`: nobody farther than that from the middle is carried.
  `t.current_kind`, a name: the currents of one kind do not add up, the strongest counts.
- A telegraph's `safe`, `[[position, radius], ...]`, are circles the blow passes by: they are cut out of the red and
  ringed in a warm colour. A shape of your own sets them in `aim` (`t.safe = [...]`).
- `"strike_view": func(world, telegraph)`: what the clients see at the moment the blow lands. It is called once: by the
  client's own clock, or as the server says the attack is over, whichever comes first; never for an attack called off
  before its blow.
- `"warn_view": func(world, telegraph, node)` (since API 1.19): what they see as the telegraph appears. What is added under `node` shows
  the blow coming and goes with the telegraph.
- A `wave` may draw its own ring (since API 1.19): `"wave_view": func(world, telegraph) -> GroundWave`, a `GroundWave` of your own with
  `run(seconds)`. Keep its front in the danger colour, so that the jump can be timed.

**The Rotten Tree's looks** are `mods/core/treant_fx.gd` and `treant_roots_fx.gd`, all through these and the effects `treant_tremor`,
`treant_cracks`, `treant_blow`, `treant_eruption`, `treant_roar`, `treant_flock`, `treant_fall`, `treant_shafts`, `treant_pinned` and `treant_root_breaks`: register one of
those ids again (`api.vfx`) to redraw it, or an attack again to give it other looks.

**Shapes of your own.** `outline` gives the area on the ground round each point of the attack, in metres: x to the right
of the enemy, y ahead of it. The server hits who stands in it and the clients draw it, so the mod has to be `both`.
Register the shape before its attacks:

```gdscript
api.attack_shape({"id": "cross", "outline": _cross})
api.enemy_attack({"id": "cross_slam", "shape": "cross", "values": {"arm": 9.0}, "damage": 30.0, "windup": 1.0})

func _cross(telegraph: Dictionary) -> Array:
	var arm: float = telegraph.values.arm
	return [PackedVector2Array([Vector2(-1, -arm), Vector2(1, -arm), Vector2(1, arm), Vector2(-1, arm)]),
		PackedVector2Array([Vector2(-arm, -1), Vector2(arm, -1), Vector2(arm, 1), Vector2(-arm, 1)])]
```

Optional: `aim(world, telegraph)` moves its `points` or `yaw` before it is shown, `strike(world, telegraph, enemy)` adds
to the blow (projectiles, effects), `draw(telegraph, node)` adds to what the clients see. With `hold(world, telegraph,
enemy, dt)` (since API 1.25) the attack goes on after its blow: it is asked every tick for the attack's `duration` seconds
at most, until it returns `false`, and the caster stands and plays its `<anim>_loop` meanwhile. An `outline` that returns
`[]` hits nobody and draws nothing: the attack is then all `strike` and `hold`. `drape = true` (since API 1.25) is for
a long shape: what is drawn follows the ground up and down, and fills from the enemy outwards, as a line being drawn, and
it strikes on slopes too (looks of your own find that ground with `world.level.ground_along(from, x, z)`). `at`, `count` and `height`
work as for `circle`. `aim` may also leave `values` for its own `outline` (the Keeper's anchor aims its lanes this
way), and `outline` and `aim` get the telegraph the clients get, so whatever is chosen there is what everybody sees.
`mods/core/keeper.gd` has four such shapes.

**A body that has fallen** (since API 1.38). On the server `world.enemies.lay(slot, from, to, thick)` has an enemy lie at full
length between two points, `thick` metres in radius, until `world.enemies.stand_up(slot)`: shots, rays, blows and areas meet it
there instead of in its upright column, and the clients are told. Its clip has to lie the same way; `mods/core/boss.gd` does both in
its shape `treant_fall`. `world.enemies.body_at(slot, point)` gives the nearest point of its axis, standing or lying.

**Animations.** `"anim": "slam"` on an attack plays the caster's own clips of that name: `slam` (windup and
recovery, a socket marking the strike), for beams, waves, vines and volleys also `slam_loop` and `slam_end`. It works for any enemy
whose model is animated; a model without them plays its `attack` clip. The boss's `arrival` attack is seen
during its telegraph the same way, and a boss model with `roar` and `death` clips bellows on a new phase and
stays lying for a while when killed. See `tools/blender/ANIMATION.md`.

### Worn down and hit hard

Any animated enemy, boss or not, may show how much it has left and reel from a heavy blow. Both are looks only, on the
clients; neither touches what the server does.

- `"bearings": [0.66, 0.33]` on `api.enemy`: shares of full health, highest first. Under the first its movement takes
  the clips `idle@2`, `walk@2` (and `run@2`, `hover@2`, ...), under the second `idle@3`, `walk@3`. A clip the model
  lacks falls back to the lower bearing, then to the plain one, so `idle@3` alone works. Each time the bearing gets
  worse the model's `roar` plays once it stands still. The Rotten Tree has three.
- `"charge": {"rest": [0.4, 1.2, 2.2], "peak": 3.2}` on `api.enemy` (since API 1.19): a light inside an animated model that rises
  before its blows. The model's materials named `charge*` glow at the `rest` share of the colour they are made with (one
  value per bearing, the last for all further), rise to `peak` over the windup of a telegraphed attack or through a
  `roar`, sink again after it, and gutter out when it dies. The Rotten Tree's maw and cracks do this.
- A model with a `stagger` clip plays it when a heavy blow lands (a finisher, a heavy hit or ability) on an enemy that
  stands: at most once in 6 seconds (`EnemyView.STAGGER_REST`). Without the clip the body is only jolted.

An enemy that dies nearly dead starts its `death` from that stance: make the clip begin in the pose of `idle@3`, or the
body straightens at once before it falls.

**Phases that count.** A phase may hold the boss at its threshold and change more than items (since API 1.16):
`"gate": true` (one great blow stops there instead of jumping over the phase), `"immune": 2.0` (seconds nothing hurts it,
then `boss.phase_started`) and `"attacks": ["frost_ring"]` (replaces what its items gave; `[]` none). `boss.phase` may
change `immune` and `attacks`, and clients hear `boss.changed` for their own bar.

**How a boss chooses** (since API 1.31). Any other enemy picks one of its ready attacks at random and strikes where the
nearest player stands. A boss weighs its attacks against every player in reach: whether one would still catch them as it
lands, how many others it would catch, who is badly hurt. Its circles, cones and waves go ahead of whoever runs, by a
different share each time, up to 8 m and no farther than the first wall or ledge; a stop or a turn dodges them. It rests
for the rule `enemy_attack_pause` between two attacks, half as long near the end of its health. `"chains"` names what it
goes on with almost without a rest: one link after the first attack, two below half its health, then a full rest, the
moment to hit it.

```gdscript
"chains": {"frost_ring": ["frost_spear"], "frost_spear": ["frost_ring", "frost_leap"]},
```

This is a boss that is left out of the [squads](#squads-and-heads), or any in a run with `mindless`. One with a head knows
the hero as well, remembers what has hit them, rests less and goes on with up to two links whatever its health.

`"nature"` in `boss` (since API 1.34) says how one with a head fights; every key may be left out:

```gdscript
"nature": {
	"stance": 6.0,                                  # metres it likes to stand at; left out: its own behavior walks it
	"extra": ["frost_cage"],                        # attacks it has only with a head
	"chains": {"frost_cage": ["frost_spear"]},      # instead of what "chains" says of that attack
	"against": {"ruda": {"frost_volley": 1.4}}},    # hero -> attack -> how much more it is worth against them
```

The hook `boss.choose` may change what each attack is worth at that moment, or erase one. Both kinds of boss ask it. The `aim` of a shape of your
own finds the players by `world.enemy_attacks.aims_at()` instead of `world.alive_player_targets()` to be aimed ahead too.

**Which bosses a planet has.** A planet's `"boss": "frost_queen"` (or an array) names them; `"boss": []` leaves no
boss point at all (the planet is won some other way, see [Objectives](#objectives), since API 1.16). A boss may also
name planets itself (since API 1.21), `boss: {"planets": ["ashen_coast"]}`, and waits there beside the planet's own; it waits on no
other planet. The console's `boss start <enemy id>` (and the launch flag `--test-boss=<enemy id>`) calls any boss to
the point of the level one is on.
A boss that lies under its point before the fight says so with `boss: {"sleeps": {"planet": "my_planet",
"clip": "sleep", "wake": "wake", "every": 12.0}}` (since API 1.21). While a solid with `"data": {"sleeper": <enemy id>, "at": <the
point>}`
stands on that planet and no fight is on, its figure lies on the point, holding the end of the model's clip `clip` (played
again every `every` seconds). The arrival then begins with the clip `wake`, which should end in the pose the arrival's own
clip has at that moment, and the figure turns from facing the middle of the map to whoever called it. The solid is the
mod's to put up (server) and to take away as the arrival begins, and so is everything seen round the sleeper; the base
game's Guardian does it in `mods/core/guardian_sleep.gd`.

**Cover against beams.** Since API 1.21 a telegraph of a `beams` attack may carry `cover`, boxes `[centre, size, yaw]`: a beam stops
at a box it would pass through, and whoever stands behind it is not hurt. A handler of `enemy.telegraph` fills it and
usually raises a solid of the same size, as the third boss of the base game does with slabs of paving (`guardian`,
`mods/core/guardian.gd`): it comes to the natives' city, changes its body in each of its three phases and, below 30 %,
sweeps the square with beams that only those slabs stop.

**The finale's looks.** What the way off the planet looks like is the client's own and the client hook `finale.look`
changes it: it runs as each part is made, with `part` and its `look` (mutable).

The part `sight`, what stands on the boss point and unfolds into the gun's sight (`OrbitalSight.LOOK`):

| Key | What |
| --- | --- |
| `model` | A .glb with the mesh nodes `petal` (one of the five stones; its point is toward -Z, its face toward -Y), `dish`, `lens` and `key` (the broken ring). Surfaces whose material is named `sight_...` are the light; `native_stone` is painted as the towers are. `tools/blender/gun_sight.py` makes the game's |
| `cold`, `locked` | The light while the gun is taking aim, and once it has it |
| `shot`, `shot_core` | The shaft of fire of the shot and its core |

What lies on the ground there has no collision: keep it no higher than a step.

The part `fire`, the planet burning after the ship's shot (`Hellfire.LOOK`):

| Key | What |
| --- | --- |
| `noise`, `cracks` | Pictures, seamless: a path of the game's or of a mod's (`user://` PNG too) |
| `char_color`, `ash_color` | The burnt ground: char, and the drifts of ash over it |
| `ember_color`, `ember_deep` | The glow in its cracks and in the sparks, hottest and cooled |
| `flame_core`, `flame_color`, `flame_edge` | A tongue of flame in three flat bands, from the heart at its root to the rim and tip; `flame_color` is also the light the fires throw on the ground and the sky |
| `outline_color` | The line round the near flames |
| `smoke_color`, `dust_color` | The clouds and columns of smoke; the ring of dust the shot throws out and the smoke at the beam's foot |
| `zenith_color`, `sky_color`, `horizon_color` | The smoky sky from overhead down to the glow at its foot; `horizon_color` is also what far things and the level's fog turn into |
| `light_color` | What the level's sun and ambient light turn into as it burns |

Every key but `noise`, `cracks` and `light_color` is a uniform of the shaders (`src/client/hellfire*.gdshader`). `noise`
holds four patterns, one a channel (broad, fine, ridged, one that bends the others), `cracks` wide cracks, fine cracks, a
number for every slab and broad patches; `tools/blender/fire_textures.py` makes both, start from it.

```gdscript
func _mod_init() -> void:
	api.on("finale.look", func(ctx: Dictionary) -> void:
		if ctx.part == "fire":
			ctx.look.flame_color = Color(0.2, 0.5, 0.9))
```

**Finales.** When the boss dies, `finale.start` runs with the boss's `finale`. `victory` wins the run at once.
`evacuation` is the Rotten Tree's: the ship in orbit locks its gun on the boss point through the sight that unfolded there during
the fight and holds it, a landing zone opens, and once a player in it asks to leave, the void fog closes in on it. As soon
as every living player is in the zone the countdown is cut to its last seconds; if somebody steps out before those run
out, the whole countdown comes back, less the time gone. Whoever is in the zone at the end is saved; then the ship fires and burns the whole sector with every enemy and player left in it.
The run is won if anybody is saved. Its numbers (`src/server/evacuation.gd`, changed by the boss's
`evacuation` or the hook `evacuation.start`):

| Rule | Default | Meaning |
| --- | --- | --- |
| `charge` | 3 | Seconds from the boss's death until the gun is locked on and the zone opens |
| `radius` | 9 | The landing zone, metres |
| `time` | 180 | Seconds from the first wish to leave to the departure |
| `ready_time` | 3 | How many are left of them once every living player is in the zone; the fog rushes in from where it stood, and on a journey a vote starts these seconds again (since API 1.20) |
| `poison_time` | 60 | How many of the last seconds the fog poisons |
| `poison`, `poison_every` | `void_poison`, 10 | The effect, and the seconds between its stacks |
| `rush` | 1.6 | 1: the fog comes evenly; more: fast at first, slower near the zone |
| `burn` | 5 | Seconds the sector burns after the shot, until the run ends |
| `at` | `"boss"` | Since API 1.35. Where the zone opens: at the boss point, or `"landing"`, where the party came down. With `landing` the void fog starts some 70 m beyond the boss point, so that it follows whoever runs from there |
| `leaves` | `false` | Since API 1.35. `true`: the countdown starts by itself as the zone opens (`evacuation.leave` is told with `player` `{"kind": "none"}`, and may refuse it: the zone then waits for a player) |
| `end` | `"fire"` | Since API 1.35. What becomes of those who stay behind: `"fire"`, the ship burns the sector, or `"swallowed"`, there is no sight, no gun and no fire: the ship only comes for the party, and whoever is neither aboard nor holding at the end dies. No fog closes in either: the ground past the front goes black, cracks and lifts off towards where the planet's sun stands, and the sky stays clear |
| `hold_radius` | 0 | Since API 1.35. Above 0: within this many metres of the boss point a living player may take the boss's place by holding "interact" for a second and a half, and let go of it the same way. Who holds it cannot walk or fight, and `move.before` and `move.velocity` are not run for them; nothing hurts them (the fog, and the void too: who took the place in the air over it is set down at the boss point and pays nothing); they count as much as those aboard, and everybody is told who it is. A death lets go of the place (a command's, a mod's, also one undone at once). Who loses the connection holds it still: while somebody holds, the run is not lost by nobody being alive, the countdown runs on (and is cut short, with nobody to wait for). The run is won if anybody left or anybody stayed |
| `hold_ready_time` | 10 | Since API 1.35. `ready_time` while somebody holds the boss point: the choice ends the run for them, and there is time to take it back |
| `title` | `""` | Since API 1.35. With `end` `"swallowed"`, a translation key: what the HUD calls the countdown |

With `"at": "landing", "leaves": true, "end": "swallowed", "hold_radius": 6.0` together the way back is a long one, its
countdown starts by itself, and somebody may stay. `World.evacuation_state()` says `at`, `end`,
`hold_at`, `hold_radius`, `holding` (peer ids), `holders` (their names, also of one who has left the game) and `span` (the whole countdown in seconds) as well. Who holds is in
their movement state too (`motor.holding`). The hook `evacuation.hold` (`world, player, holding`) says when a place is
taken or let go, and the client hook `evacuation.view` (`world, state, time_left, share`), every frame of an evacuation,
how far the way off has gone: `share` grows to 0.8 with the countdown and to 1 as the ship leaves. Draw what falls
apart by it.

To stage an
ending of your own, cancel it and call `world.finish_run(true)` when it is over:

```gdscript
api.on("finale.start", func(ctx: Dictionary) -> void:
	ctx.cancel = true
	var world: World = ctx.world
	world.after(20.0, world.finish_run.bind(true)))  # survive 20 more seconds
```

### Several fights

The boss point's fight is one of any number (since API 1.18). The server starts another anywhere, and each has its own
phases, attacks, health bar and end:

```gdscript
var fight := world.boss_fight.call_boss("frost_queen", world.boss_fight.point() + Vector3(12.0, 0.0, 0.0),
	{"health_mult": 0.5, "group": "sisters"})
```

`call_boss` returns the fight's id, or -1 if none began (no such boss, the run is over, or 32 are on already). The
position is put on the ground. Options, all optional:

| Option | Default | Meaning |
| --- | --- | --- |
| `finale` | `""` | What the death leads to: `""` nothing but the reward (gold, `drops`), `"victory"`, `"evacuation"` (its landing zone is at the boss point unless its rules say otherwise) or a word of your own for `finale.start` |
| `health_mult` | 1 | Times the health the definition and the difficulty give |
| `count_players` | `true` | `health_per_player` counts the players of the run; `false`: as for one; a number: as for that many |
| `music` | the boss's | A music track; `""` leaves the music as it is |
| `name_key` | the boss's name | The name on its bar |
| `warning` | `true` | Announced like any boss; `false`: silently; or a translation key to announce it with (`%s`: its name) |
| `group` | `""` | Fights of one group share one bar, and their finale runs when the last of them has fallen |

`world.boss_fight` itself (`stage`, `def_id`, `slot`, `phase`, `activate`) is the main fight, id 0, the one of the boss
point. Also on it:

| Method | |
| --- | --- |
| `fights()` | The ids of the fights that are on (arriving or being fought) |
| `fight(id)` | `{id, def_id, stage, slot, phase, phases, hp, max_hp, group, finale, mini, position}`; `{}` once it is over |
| `fight_of(slot)`, `is_boss(slot)` | The fight whose boss is in a slot (-1: none) |
| `end_fight(id)` | Takes its boss away, with no reward and no finale |
| `rearm()` | Makes the boss point usable again once its fight is over; the evacuation goes on as it is |

`boss.spawned`, `boss.phase`, `boss.phase_started`, `boss.killed`, `finale.start` and the client's `boss.changed` say
which fight in `fight`. A handler of `boss.activate` may set `ctx.group`, so that fights it calls share the point's bar
and finale. A boss put on the map with `world.enemies.spawn` is still just a big enemy: `call_boss` is what gives it a
fight. Clients show up to three bars in full (the main fight's first, then the nearest) and the rest small; the client
hook `hud.update` has `boss` (the main or nearest) and `bosses` (all of them). Fights are not part of a saved run: a
saved run goes on from the arrival on a planet, where none is on. A mod that counts them keeps that itself
(`run.save`).

### Mini-bosses

`"mini": true` in `boss` makes a boss without ceremony (since API 1.18): no boss point, announcement, music or finale.
The director buys it by its `cost` and `weight`, camps may name it among their `guards` or as their `core`, and
`world.enemies.spawn` puts one anywhere. Wherever it appears it begins a fight of its own, with its phases, its `drops`
and the `boss.*` hooks, and whoever stands within 35 m sees a small bar at the top of the screen.

```gdscript
api.enemy({"id": "brute", "health": 900.0, "cost": 40.0, "weight": 0.2, "min_difficulty": 2.0, "radius": 1.0,
	"height": 3.0, "boss": {"mini": true, "phases": [
		{"below": 1.0, "items": {"treant_limbs": 1}},
		{"below": 0.4, "items": {"guardian_fetters": 1}},
	]}})
```

Like every boss it is never elite, pushed about or won over. Its kills are counted under its own id (`boss:brute` in
achievements), not among the bosses beaten.

**Enemies of your own placing.** `world.enemies.spawn(def_id, position, items, hp_mult)` (server) returns the slot of
the new enemy, or -1; `items` and `hp_mult` may be left out (since API 1.21). `world.enemies.def_of(slot)` is the
definition of who stands in a slot, `hp`, `max_hp` and `pos` hold the rest, and `alive[slot]` is 1 while it lives.
To send enemies against a thing of your own rather than the players, give them a target in `enemy.target`.

## Enemy movement

An enemy's definition decides how it gets to players; nothing else needs setting:

- `climbs: true` — goes up walls; its path leads over walls up to 6 m and round taller ones. It follows a player up
  anything, to the top of a spire or a tower. A spire that only stands in the way and rises more than
  `enemy_spire_over` metres (16) over its target is walked round where the way is open.
- `fly_height > 0` — flies over what is in the way, with no path. It keeps that height above the ground or, since API
  1.30, above its target when that is higher up: it follows a hero in flight or on a tower to any height, and comes
  down again with it.
- neither — walks: up ledges of 0.7 m (or its `jump_height`), down any drop. With `radius` 0.8 or more it
  keeps one metre clear of walls, with 1.6 or more two, so it does not try gaps it can't use.

A melee enemy that gets no closer to its target for `enemy_stall_time` seconds (2; 0: never) tries another way:
the other of straight and by the path, then sidelong. A climber on a wall keeps the way that took it there until
it is off it.

Melee climbers go after a player up high: one hanging by a wall (as Hex does) they climb to and bite there,
one hanging under a ceiling or an overhang they leap at, one above them they climb up to. With `pounce` one also
drops onto a player below. Not the whole pack goes: the `enemy_climb_share` rule says how many, the rest wait at
the foot.

On the way there and round their target, enemies go by their [moods and swarm](#moods-and-swarms), and the swarming
kinds by their [swarm mind](#swarm-minds).

Every living enemy, flyers and bosses too, is floor for heroes: they land and stand on it, are carried along and
jump off again; one that walks on its legs (`surface_walk`) goes over small ones and climbs big ones. It takes no
mod: the back is the enemy's `radius` (plus 0.3 m) and `height`.

Living enemies do not stand in each other: after they move they are pushed apart, down to the rule
`enemy_overlap` (0.1 of their two radii; 1 turns it off). The heavier one (`mass`, or its size) gives way less;
a boss and what is rooted (`control_resist` 100) not at all. One held up by a slower or standing enemy gets
past it: climbers climb over, those with `jump_height` leap over, those with `hop` scramble over what is no
higher than that, the rest step round; one much heavier than what is in the way walks on and shoves it aside.

The paths are fields shared by all enemies of a kind of body and all players standing together (`SwarmNav`,
`src/server/swarm_nav.gd`), followed only while the straight way is blocked. Bosses use them too. When the
server's ticks run over budget, the hook `server.load` says how much it eases off (`LoadControl.LEVELS`).

## Dials

A dial is a multiplier the whole match goes by, 1 in the ordinary game (since API 1.5). The server turns it; every client
predicts and draws by the same value, also when the mod is on the server only.

```gdscript
api.dials({"enemy_size": 1.5, "gravity": 0.5})                       # as long as the mod is on
api.mode({"id": "giants", "dials": {"enemy_size": 3.0, "enemy_time": 0.6}})  # while the mode is played
ctx.world.set_dial("time", 0.3, "my_mod")                            # server, any moment; ends with the run
ctx.world.set_dial("time", 1.0, "my_mod")                            # ... or with this
```

What several mods, the mode and the console set is multiplied and kept within the limits, so nobody undoes another's.

| Dial | Limits | What it multiplies |
| --- | --- | --- |
| `time` | 0.1-4 | The pace of the whole match |
| `player_time`, `enemy_time`, `projectile_time` | 0.1-4, the last two from 0 | ... of one part of it, on top: moves, attacks, cooldowns, effects, animations |
| `player_size`, `enemy_size` | 0.2-5 | Bodies: what is hit, what is seen, how far a melee blow and an attack out of the body reach |
| `projectile_size` | 0.1-10 | Shots, their splash too |
| `pickup_size` | 0.2-5 | Items on the ground, looks only |
| `player_damage`, `enemy_damage` | 0-100 | All damage of a side |
| `player_health`, `enemy_health` | 0.01-100 | Max health; when it is turned everybody keeps their share |
| `player_attack_speed` | 0.1-5 | |
| `cooldown_speed` | 0-20 | How fast abilities that are not attacks recharge |
| `player_speed`, `enemy_speed` | 0-5 | Walking and running |
| `gravity` | 0.05-5 | For bodies, shots and throws |
| `knockback` | 0-10 | Shoves of enemies |
| `spawn_rate` | 0-20 | What the director earns |
| `gold` | 0-100 | Gold for kills |
| `xp` | 0-100 | Experience for kills (since API 1.29) |
| `difficulty_growth` | 0-20 | How fast the difficulty grows from now on |

**One body.** The stats `size_pct` and `time_pct` work on players and enemies alike, so an item, an elite's item or a
`stats.compute` handler can make a giant or slow somebody down. Without an item: `world.set_body(body, {"size": 2.0,
"time": 0.5})`, for the rest of an enemy's life or of the player's run; an enemy with `"time": 0.0` stands still. All of it
is multiplied with the dials. One shot: `size` in `projectile.launch`. A map object: `scale` of its definition.
An enemy type with `"stats": {"size_pct": 50.0}` is that large from the first moment, the mark of its arrival and the figure
on its way included; the telegraph of an attack says how large the one who strikes is (`size`).

**Your own.** `api.dial({"id": "meteor_rate", "min": 0.0, "max": 10.0})` adds a dial that modes, other mods and the
console turn like the rest; read it with `Dials.of("meteor_rate")`. Call it before anything sets it. The hook
`dials.changed` comes after every change.

**Limits.** Enemies find their way as their type does: a giant takes the gaps of its ordinary kin. How high they step,
how high a flyer hangs and how far a shot is fired from do not grow with the body, nor does an enemy beyond about 16 times
its size.

In the console: `dials`, `dial enemy_size 2`, `dial enemy_size reset`, `size 3 aim`, `pace 0.5 enemies`, `speed 0.5`.

## Rules

A rule is a plain number of the run's rules: seconds, metres, chances (since API 1.6). Unlike a [dial](#dials) it does not
multiply a value, it says what the value is. The server decides; every client gets the rules that were changed, also one
who joins late, so hints and predictions go by them.

```gdscript
api.rules({"revive_time": 2.0, "enemy_spawn_near": 15.0})             # as long as the mod is on
api.mode({"id": "hardcore", "rules": {"revive_health": 0.2, "elite_chance_max": 0.6}})  # while the mode is played
ctx.world.set_rule("evacuation_time", 60.0, "my_mod")                 # server, any moment; ends with the run
ctx.world.reset_rule("evacuation_time", "my_mod")                     # ... or with this
```

When several set one rule, the values are not combined, one counts:

1. the console (`rule revive_time 2`);
2. else server code (`world.set_rule`), the latest set;
3. else the `rules` of the run's [difficulty and modifiers](#difficulty-and-run-modifiers);
4. else the mode's `rules`;
5. else `api.rules`, of the mod loaded last (the log says who overrode whom; `load_after` in `mod.json` orders them);
6. else the default.

A source taken away leaves the next one in place. A new run drops what server code set; the mode's, the mods' and the
console's stay. A value outside the limits is kept within them.

| Rule | Default | Limits | What it is |
| --- | --- | --- | --- |
| `revive_time` | 4 | 0.1-60 | Seconds the key is held |
| `revive_range` | 2.5 | 0.5-30 | Metres from the body |
| `revive_health` | 0.5 | 0.01-1 | Share of health a revived player gets (also `world.revive_player` without a share) |
| `late_join_grace` | 60 | 0-3600 | Second of the run until which a newcomer still spawns alive (`--late-join-grace` overrides it) |
| `difficulty_per_minute` | 0.15 | 0-10 | Growth of the difficulty; a change counts from now on |
| `difficulty_per_player` | 0.1 | 0-5 | How much faster it grows with every player after the first, as a share |
| `difficulty_per_stage` | 0.2 | 0-5 | On a [journey](#the-journey) every further planet makes the difficulty this share higher |
| `chests_on_heights` | 1 | 0-1 | 0: chests never stand on ledges that take a jump |
| `revival_allowed` | 1 | 0-1 | 0: the fallen cannot be revived, also not by a journey's next planet |
| `director_rate_base` | 1.25 | 0-100 | The director earns `(base + per_difficulty × (1 + (difficulty - 1) ^ difficulty_power)) × (1 + per_player × other players)` a second |
| `director_rate_per_difficulty` | 1.25 | 0-100 | See above |
| `director_rate_per_player` | 0.25 | 0-10 | See above |
| `director_rate_difficulty_power` | 0.45 | 0.1-3 | How the income bends with the difficulty; 1: a straight line, `base + difficulty × per_difficulty`. Below it fewer bodies come later, and the kill of one the waves sent pays as many times more gold and experience as fewer come (since API 1.32) |
| `spawn_burst` | 8 | 1-64 | Most enemies bought in one tick |
| `calm_time` | 60 | 0-3600 | Seconds of calm a level begins with, see [The pace of a level](#the-pace-of-a-level) (this and the next six since API 1.26) |
| `calm_rate` | 0.25 | 0-10 | The share of the director's income that comes during the calm |
| `spawn_wave_every` | 35 | 0-3600 | Seconds from one wave of enemies to the next; 0: an even stream without waves |
| `spawn_wave_share` | 0.7 | 0-1 | The share of the income that comes in waves; the rest is a stream between them |
| `spawn_wave_time` | 6 | 0-600 | Seconds one wave takes to arrive |
| `spawn_wave_growth` | 0.1 | 0-10 | How much larger each further wave of a level is, as a share of the first |
| `spawn_wave_growth_max` | 1 | 0-100 | ... at most |
| `enemy_spawn_near` | 25 | 0-200 | Metres from a player: the nearest place an enemy appears |
| `enemy_spawn_far` | 40 | 1-200 | ... the farthest; never less than `near` |
| `enemy_spawn_tries` | 12 | 1-64 | Tries to find a place nobody sees |
| `enemy_spawn_view_angle` | 70 | 0-180 | Half of the view cone in degrees that counts as seen |
| `enemy_health_per_difficulty` | 1.8 | 0-10 | Health of enemies (summoned ones too) is `1 + this × (difficulty - 1)` to the power of the next rule, times the definition's (this formula since API 1.32) |
| `enemy_health_difficulty_power` | 1.15 | 0.1-5 | See above; 1: the same share for each point of difficulty (since API 1.32) |
| `enemy_damage_per_difficulty` | 0.25 | 0-10 | Grows, the same way, what enemies' blows, shots and casts do to players and allies: also the bursts that dead elites and enemies leave and the city watch's shells; not damage over time, what an item deals by itself or hazards of the level that hurt everybody (since API 1.32) |
| `enemy_damage_difficulty_power` | 0.8 | 0.1-5 | See above (since API 1.32) |
| `elite_chance_per_difficulty` | 0.05 | 0-1 | Chance of an elite for each point of difficulty above 1 |
| `elite_chance_max` | 0.12 | 0-1 | ... at most |
| `enemy_item_chance_per_difficulty` | 0.15 | 0-1 | Chance of one item roll, for each point of difficulty above 1 |
| `enemy_item_chance_max` | 0.8 | 0-1 | ... at most |
| `enemy_item_rolls_per_difficulty` | 1 | 0-5 | Item rolls of an enemy for each point of difficulty |
| `alarm_difficulty_scale` | 1 | 0.1-100 | Alarms go up at their difficulty times this |
| `camp_count_scale` | 1 | 0-5 | Nests and outposts on a level: their counts times this |
| `item_proc_enemy_share` | 0.35 | 0-10 | Strength of what enemies' items deal and put on players (see [Items that act](#items-that-act)) |
| `enemy_attack_pause` | 1.2 | 0-30 | Seconds between two attacks of one enemy |
| `enemy_attack_first_delay` | 1 | 0-30 | ... and before its first |
| `enemy_beam_rehit` | 0.8 | 0.1-30 | Seconds before a beam hits the same player again |
| `enemy_overlap` | 0.1 | 0-1 | Share of their two radii living enemies may sink into each other; 1: they are not pushed apart |
| `enemy_stall_time` | 2 | 0-30 | Seconds a melee enemy may get no closer to its target before it tries another way; 0: never |
| `enemy_mood_time` | 1 | 0-10 | Moods of a lone enemy last this many times as long; 0: no moods, see [Moods and swarms](#moods-and-swarms) |
| `enemy_flee_chance` | 0.12 | 0-1 | Chance that a lone enemy runs off when a player charges it |
| `enemy_swarm_from` | 8 | 0-1000 | So many enemies round one player act by one plan; 0: never |
| `enemy_horde_from` | 40 | 0-100000 | So many enemies after one player are a horde with no tactics at all; 0: never |
| `enemy_wave_time` | 6 | 1-60 | Seconds of a swarm's wave of attack |
| `enemy_lull_time` | 1.4 | 0-30 | Seconds of the lull between two waves; 0: none |
| `enemy_flock_from` | 8 | 0-1000 | So many of a swarming kind near each other have one mind, see [Swarm minds](#swarm-minds); 0: never |
| `enemy_flock_link` | 3.5 | 1-10 | How near they are for that, metres |
| `enemy_flock_wings` | 1 | 0-2 | How far a swarm opens to close in from two sides; 0: straight |
| `enemy_flock_losses` | 0.34 | 0-1 | The share of a swarm lost at once that breaks it for a moment; 0: never |
| `enemy_flock_bite` | 1.3 | 0.5-3 | How much sooner a member's bite comes round while its swarm comes on in a wave after a player on the move (standing, and a single enemy: 1.75) |
| `enemy_climb_share` | 0.6 | 0-1 | Share of melee climbers that go up after a player on a wall or a height; the rest wait below |
| `climb_teammates` | 1 | 0-1 | A body that runs on walls can hold on to a teammate (see [Movement](#movement)); 0: it cannot |
| `enemy_spire_over` | 16 | 0-1000 | A climber goes round, not over, a spire that rises more than this above its target (metres) |
| `upgrade_white_weight` | 75 | 0-1000000 | How often a card of a level is `white`, next to the other three (since API 1.32) |
| `upgrade_green_weight` | 20 | 0-1000000 | ... is `green` (since API 1.32) |
| `upgrade_epic_weight` | 4 | 0-1000000 | ... is `epic` (since API 1.32) |
| `upgrade_red_weight` | 1 | 0-1000000 | ... is `red` (since API 1.32) |
| `upgrade_white_points` | 1 | 1-100 | Copies a `white` card of a level gives its number (since API 1.32) |
| `upgrade_green_points` | 2 | 1-100 | ... a `green` one (since API 1.32) |
| `upgrade_epic_points` | 4 | 1-100 | ... an `epic` one (since API 1.32) |
| `upgrade_red_points` | 10 | 1-100 | ... a `red` one (since API 1.32) |
| `xp_first` | 25 | 1-1000000 | Experience from the first level of a hero to the second (21 before API 1.32) (since API 1.29) |
| `xp_growth` | 0 | 0-10 | How much dearer each further level is, as a share of the first (0.15 before API 1.32) (since API 1.29) |
| `xp_slowdown` | 8 | 1-100 | How many times as dear levels get over the first few, on top of `xp_growth`; 1: no steeper (since API 1.30) |
| `xp_slowdown_level` | 4 | 2-1000 | The level from which it is that dear; up to it the factor rises smoothly from 1 at the first level (since API 1.30) |
| `xp_bend_at` | 20 | 0-1000000 | Levels after the first at which the far bend doubles a level's price; 0: no bend (since API 1.32) |
| `xp_bend_power` | 2 | 1-10 | How sharply the price of a level bends upwards: the power of `(level - 1) / xp_bend_at` (since API 1.32) |
| `xp_planet_levels` | 12 | 0-1000 | Levels a hero gains on one planet at the full pace; 0: no limit (since API 1.30) |
| `xp_over_share` | 0.1 | 0-1 | The share of a kill's experience that counts once the planet's levels are gained (since API 1.30) |
| `xp_split` | 1 | 0-1 | How a kill's experience is divided in a group: each of `n` heroes gets its worth / (1 + this × (n - 1)); 0 all of it to each, 1 evenly (0.35 before API 1.32) (since API 1.29) |
| `kill_gold_exponent` | 0 | 0-3 | A kill pays the enemy's gold × difficulty to this power; 0: the same all run (1 before API 1.32) |
| `kill_gold_crowd_power` | 1 | 0-3 | The experience for a kill of an enemy the director's waves or alarms sent is divided by the crowd to this power (gold is too, but only by a crowd below 1: more players or a lower `spawn_rate` pay more, bigger waves take nothing): the size of the waves × the square root of the dial `spawn_rate` × the players' share of the income, 1 for a lone hero on normal in a level's first wave. It pays at most 3 times and at least a quarter of the plain gold, and then as many times more as fewer bodies come than a straight line of income would send (rule `director_rate_difficulty_power`, also to this power). Bosses, mini-bosses, camps and whatever else comes pay their plain gold; 0: nothing is divided (since API 1.32) |
| `price_step` | 0.05 | 0-100 | Share of its first price a chest (or any object with `price_curve`) gets dearer with each one its buyer has bought in the run (since API 1.32) |
| `price_bend` | 0.7 | 0-1000 | What the bend of that curve adds, as a share of the first price, at `price_bend_at` bought (since API 1.32) |
| `price_bend_at` | 20 | 1-100000 | The number bought at which the bend takes over (since API 1.32) |
| `price_bend_power` | 4 | 1-10 | How sharply the curve bends: the power of `n / price_bend_at` (since API 1.32) |
| `gold_pay_start` | 0.7 | 0-100 | Times the plain gold of a kill, container, camp or altar, on every planet (since API 1.32) |
| `gold_pay_step` | 0.2 | 0-100 | The straight part of the pay step: added for every planet left behind (since API 1.32) |
| `gold_pay_bend` | 0.3 | 0-100 | The curved part of the pay step, times the planets left behind to `gold_pay_bend_power` (since API 1.32) |
| `gold_pay_bend_power` | 2.5 | 1-10 | How sharply pay bends from planet to planet (since API 1.32) |
| `price_growth_scale` | 1 | 0-100 | Times the rise of every price that grows with purchases, `price_growth` and `price_curve` alike; 0: prices do not rise (since API 1.30) |
| `gold_to_xp` | 0.125 | 0-100 | Experience one leftover gold is worth on the first planet (0.3 before API 1.32) as the party leaves a planet (see [Levels](#levels)); 0: the gold is kept (since API 1.30) |
| `gold_xp_levels` | 1 | 0-100 | The most levels one such exchange brings, the rest of the gold is lost; 0: no limit (3 before API 1.32) (since API 1.30) |
| `lifesteal_cap` | 2 | 0-100 | Lifesteal brings a hero, or an ally, at most this percent of full health a second, attacks and the rest together, what Leech Vines drink too; 0: no end (since API 1.32) |
| `armor_strength` | 0.06 | 0-1 | Armor blocks `k·armor / (1 + k·|armor|)` of physical damage |
| `barrier_pulse_period` | 8 | 0.5-120 | Seconds between the barriers of the stat `barrier_pulse_pct` |
| `barrier_pulse_time` | 4 | 0.1-120 | ... how long each lasts |
| `boss_activate_range` | 4 | 1-50 | Metres from which a player activates the boss point |
| `boss_health` | 0.85 | 0.01-100 | Share of its health every boss and mini-boss has, a mod's too: times what its definition, the difficulty, the players and `health_mult` make of it |
| `ally_max` | 40 | 0-500 | The most allies of the players alive at once (since API 1.18, see [sides](#sides-and-allies)) |
| `entity_max` | 128 | 0-1000 | The most [entities](#entities) of mods at once (since API 1.18) |
| `team_gold` | 1 | 0-1 | 1: gold is shared by the team that earned it (since API 1.18, see [teams](#teams)) |
| `team_items` | 1 | 0-1 | 1: items are passed and shared within a team only |
| `team_pings` | 1 | 0-1 | 1: pings are seen by one's own team only |
| `team_health` | 0 | 0-1 | 1: the health of other teams is shown |
| `evacuation_charge` | 3 | 0-60 | Seconds from the boss's death until the landing zone opens |
| `evacuation_radius` | 9 | 1-100 | Metres of the landing zone |
| `evacuation_height` | 12 | 1-200 | Metres above or below the zone's ground that still count as in it |
| `evacuation_time` | 180 | 1-3600 | Seconds of the countdown |
| `evacuation_ready_time` | 3 | 0-3600 | ... how many are left once every living player is in the zone; as many as `evacuation_time` or more: never cut short (since API 1.20) |
| `evacuation_hold_ready_time` | 10 | 0-3600 | ... the same with somebody holding the boss point (rule `hold_radius`; since API 1.35) |
| `evacuation_poison_time` | 60 | 0-3600 | ... how many of the last ones the void fog poisons |
| `evacuation_poison_every` | 10 | 0.5-600 | Seconds between two stacks of the poison |
| `evacuation_rush` | 1.6 | 0.1-10 | How the fog comes: 1 evenly, above 1 fast at first |
| `evacuation_burn` | 5 | 0-60 | Seconds the sector burns after the ship's shot |
| `flight_allowed` | 1 | 0-1 | 0: no [flight](#the-flight) between two planets, the next one follows at once |
| `flight_jump_time` | 30 | 0-600 | Seconds from the first player on the hatch to the jump |
| `flight_ready_time` | 3 | 0-60 | ... once every living player is on it |

Read a rule with `Dials.of(id)`. A text of an item may name one: `{barrier_pulse_period}`. The hook `dials.changed`
comes after every change.

**Your own.** `api.dial` with a `default` adds a rule: `api.dial({"id": "meteor_every", "default": 30.0, "min": 5.0,
"max": 600.0})`; it is set and read like the game's. Its description is `DIAL_<ID>` unless `desc_key` says otherwise.

**Where a number is not enough**, use a hook: `difficulty.compute`, `director.rate`, `director.wave`, `director.spawn` (elite, items,
health), `revive.compute` (time and health by who revives whom), `gold.share`, `evacuation.start`, `object.use`.

The evacuation's rules are read when the boss dies; what the boss says (`EnemyDef.boss` "evacuation") counts over them.
In the console: `rules`, `rule revive_time 2`, `rule revive_time reset`; `reset` takes back everything the console set.

## Game modes and levels

A match is played by a mode. The lobby shows the chosen one as a card with a picture, which opens a page with two tabs,
the story's chapters and the trials, and a card for every mode; the host chooses (a dedicated server: `"mode"` in `settings` of its config file, or `--mode=<id>`). The
game has one chapter, «Начало» (`story`, the default), and one trial (`trial`): the same journey, with run modifiers.
Both go by the drawn journey ([the journey](#the-journey)).
A mod adds its own of either kind.

```gdscript
api.mode({"id": "journey", "hooks": {"finale.start": _go_on, "level.changed": _arrive}})
api.mode({"id": "chapter_two", "tab": "story", "order": 1, "planet": "ice", "journey": true})  # a chapter
```

| Field | Meaning |
| --- | --- |
| `id`, `name_key`, `desc_key` | The texts are `MODE_<ID>` and `MODE_<ID>_DESC` unless given |
| `tab` | `"trial"`: the lobby's tab it is offered on; `"story"` makes it a chapter |
| `order` | Where its card stands on the tab, lowest first (100); equal ones by id |
| `run_modifiers` | Whether it is played with the [run modifiers](#difficulty-and-run-modifiers); `true` for a trial, `false` for a chapter |
| `lose_when_all_dead` | `true`: the run is lost once nobody is alive |
| `journey` | `false`: after an evacuation the run goes on to the next planet ([the journey](#the-journey)) |
| `boss` | `true`: the boss point stands on the target site |
| `director` | `true`: enemies are spawned over time |
| `planet` | Where its runs begin, see below |
| `picture` | The picture on its card, a file of the mod (`.png`, `.jpg`, `.webp`), best 1280x576. Without one it is the `picture` of its planet, on the first planet the story's. The journal shows a planet's picture too (a globe without one) |
| `dials` | Dial -> value while this mode is played, see [Dials](#dials) |
| `rules` | Rule -> value while this mode is played, see [Rules](#rules) |
| `hooks` | Hook -> handler, like `api.on`, but they run only while this mode is played |

`GameModeDef.now().id` is the mode being played, on the server and on clients. A mode has to be in a `both` mod.

**Winning and losing.** `world.finish_run(won)` ends the run. Cancel `run.ending` to let it go on, `player.dying` to keep
a player alive.

**The next level.** `world.change_level()` (server) goes on to another level in the same run: players keep items, gold and
health, the clock and the difficulty go on; enemies, objects, pickups, effects and `world.after` calls are gone. The match
stands still until everybody has built it, then `level.changed` comes. The dead stay dead unless the mode revives them.

- `world.change_level({"seed": 5, "stage": 3, "data": {"planet": "ice"}})` names the level; by default it is the next
  `stage`, with a seed made of the last one. `data` (plain values) reaches every client.
- `level.choose` decides which level a new run begins on (by default one with a seed of its own since API 1.30; the
  same as before on a server started with `--seed`) and may change any other choice.
- `level.rules` gets `seed`, `stage`, `planet`, `data` and `mode`: build a different level by them. It runs on every computer, so go
  by nothing else, or the players will stand in different worlds.
- The land itself is rules too: whether a run is flat (`relief_flat_chance`), how high the raised land is
  (`highland_height`), how much of the map it takes (`highland_share`) and which shapes a run draws from
  (`highland_shapes`, with shapes of your own). See [Relief](level-blocks.md#relief-levelrelief):

```gdscript
Hooks.connect("level.rules", func(ctx: Dictionary) -> void:
	ctx.rules.relief_flat_chance = 0.0
	ctx.rules.highland_height = 18.0)
```

- `world.level` is a new node after a change: do not keep the old one.

**Where the ground is.** `world.level.height_at(x, z)` is the height of the land there, on the server and the clients
alike, for what you put down yourself (`world.objects.add`, `world.enemies.spawn`, `world.entities.spawn`);
`world.level.ground_point(rng, room)` picks a free place on the map. In a generator of your own,
`LevelGenerator.blank(map_blocks, ring_blocks)` is an empty flat layout: a square of `map_blocks` blocks of 10 m a side
to play on and `ring_blocks` more on every side beyond the border.

**Planets.** A level lies on a planet: `api.planet` describes one, and the server names it for each level: the mode's
`planet` (where its runs begin), `world.change_level({"planet": "ice"})`, or `ctx.planet` in `level.choose`. The next
level stays on the same planet unless told otherwise. Without a name it is the first planet, the game's own.

```gdscript
api.planet({"id": "ice", "atmosphere": {"sun_color": Color(1.0, 0.6, 0.5), "fog_end": 900.0},
	"rules": {"river": false}, "textures": "level/textures", "generator": _lay_out})
api.mode({"id": "expedition", "planet": "ice"})
```

| Field | Meaning |
| --- | --- |
| `name_key`, `desc_key` | Its name and a line about it, shown as a level begins: `PLANET_<ID>` and `PLANET_<ID>_DESC` unless given. Without a name nothing is shown; the client hook `planet.title` changes it. `<name_key>_BORDER`, if translated, is what the fog past the border of its map says instead of `BORDER_WORDS` (hook `border.words`) |
| `atmosphere` | Air, light, sky and colours: the keys of `LevelAtmosphere.DEFAULTS`, the ground's own too (`meadow_green`, `meadow_moss`, `meadow_dry`, `soil_color`, `grass_amount` 0 to 1, and `bare_growth` 0 to 1: how thickly the planet's flowers and bushes stand on ground that grows no grass, in patches of its own, never under a piece or on paving; bushes show there from 0.2, flowers only from 0.6) and the water's: `water_color`, `water_clarity`, `water_waves`, `water_foam`, `water_flow` (1 as made, 0 none; looks only, nothing changes what is wet or deep). `cloud_depth` (0 to 1) is how deep the shadows of passing clouds are, `clump_depth` (0 to 1) how much the near ground stands in clumps, and `paving_stone` (a `Color` the slabs' own colour is multiplied by), `paving_dust` (0 to 1, how far they take the ground's colour), `paving_grey` (0 to 1, how far they are pulled toward grey), `paving_reach` (metres from the eye by which the paving has sunk into the grass, keeping to flat ground; 0: it shows everywhere) and `paving_joints` draw the ancients' paving. For a night or narrow streets, `shadow_opacity` below 1 and a second light on the shaded side (`fill_energy`, `fill_color`, `fill_pitch`) keep the shade from being black. `ambient_color` (since API 1.31) with an alpha above 0 lights the shade with that one colour in place of the sky, for a place without one. The client hook `level.atmosphere` changes them level by level |
| `rules` | The keys of `LevelGenerator.DEFAULT_RULES`, before `level.rules`. A planet of its own has no [relief](level-blocks.md#relief-levelrelief) unless these say `"relief": true` |
| `blocks`, `textures`, `scatter`, `vista` | Folders as for `api.level_blocks` and the others, for this planet only. What it lacks comes from the first planet |
| `common_pieces` | `true`: it is also built of the pieces made for no planet in particular. A piece names its own in `planets` |
| `weather` | Weather id -> its chance here (`{"rain": 3, "storm": 1}`); what is not named never comes. Without it all kinds come |
| `fauna` | Enemy id -> its weight here: of the creatures only these live on the planet, see [Who lives where](#who-lives-where) |
| `picture` | A picture of it (`.png`, `.jpg`, `.webp`, best 1280x576) for the lobby's cards of the modes that begin here |
| `journey_order` | 0 or more (100): [the journey](#the-journey) comes here; negative: it does not. The order of a run is drawn; only a mode with a planet of its own goes by this number |
| `journey_end` | `true` (since API 1.35): a drawn journey ends here: it comes after the planets of a round, always, and nowhere from here ([the journey](#the-journey)) |
| `journey_hidden` | `true` (since API 1.37), with `journey_end`: no ship flies to this end and round follows round; the party has to find a way of its own there (`world.journey.cross`) |
| `green` | `true`: living green land, a run may begin here (since API 1.31) |
| `weather_change` | The chance that the weather changes, once, while the level is played (0.2); 0: never |
| `generator` | `func(run_seed, pieces, rules) -> LevelGenerator.Layout` instead of the game's |
| `generator_threaded` | `true`: the generator touches nothing but its arguments, so it may run on the level's worker thread: the loading screen does not wait for it, and a journey makes the level ahead. Its `rules.parallel` is then `false` while the level is made ahead: keep off the worker pool, a match is going on |
| `merge_pieces` | `true`: clients join the meshes of the pieces that share a material, one mesh per 80 m square, so that a town of hundreds of pieces costs few draw calls. A shader of such a piece reads the place of its piece from `CUSTOM0.xyz` (zero when not merged), not from `MODEL_MATRIX` |
| `shape` | `func(layout, pieces, rules, run_seed)`: reshapes the ground once the layout is made (the game's or a generator's), same rules as a generator: pure data, it may run on a worker thread |
| `tide` | A sea that comes and goes: see below |
| `boss` | The boss that waits on it, or an array of them: see [Bosses and finales](#bosses-and-finales) |

What a generator or a `shape` gives to several threads keeps to
[the rule for such code](#code-that-several-threads-run).

A generator runs on the server and on every client and must make the same of the same arguments: take random numbers
from a `RandomNumberGenerator` with that seed only. `LevelGenerator.blank(map_blocks, ring_blocks)` is flat ground to
start from, with the spawn in the middle and the boss's site near the border (`spawn_rect`, `target_rect`; keep both
level). `layout.far_rise` (since API 1.31) is how high the low hills beyond the border may stand, as a share of
the usual (1): 0.1 for a land that is flat to the horizon. `layout.shape(func(x, z) -> height)` makes the ground, `layout.add_box(center, size, color)` a solid thing to
climb on (with a fourth argument `false`, since API 1.18, a [roof](#roofs) instead), `layout.models` (`{"path", "transform"}`) what is only seen, `layout.water` the height of water. A map made by hand is a
generator that ignores the seed. It may also call `LevelGenerator.generate` and change the result. One that returns
something incomplete is reported, and the game's generator steps in.

Chests, structures and camps are put down on any level, dry, free ground the game finds, and it may find the back of
something tall that nobody can get up on. Since API 1.31 a generator bars such places: `layout.barred` is one byte per
terrain sample (as `layout.terrain`), not 0 where nothing of the run is put down; empty, everywhere may be used.
`layout.is_barred(x, z)` asks. Boss, enemies and what a mod puts down itself are not held back by it.

`layout.solids` is collision for what a generator or a planet's `shape` draws by itself (broken rock, an invisible lid
over a shaft): an array of `PackedVector3Array`, each a list of triangles, three points each. It is not drawn. It stops
players, cameras, aim and instant shots; flying projectiles, enemies and the ground go by the height map and do not know
it, so keep it off the floor they walk on.

Since API 1.31 `layout.tones`, one number for every sample of `layout.terrain` (empty: nothing), lightens (up to 1) or
darkens (to -1) the ground there on top of what its form gives it: furrows, a beaten track. What your code wants to know
about the level later goes into `layout.notes`: the third sowing of the Barren Fields
(`mods/core/planet_barren_fields.gd`) finds its fields that way.

**A void** (since API 1.35). A level may hang over nothing: islands in the air, a chasm with no floor. Set
`layout.abyss` to a height, in metres: ground lower than it is no ground at all. Nothing is drawn or collides there, no
far land or border fog is laid round the level, and `layout.is_void(x, z)` (also `world.level.is_void`) asks. Fill the
terrain of the empty places well below the line (the line less `LevelGenerator.VOID_DROP` will do), so that no triangle of the ground reaches into them. The edges are walls of nothing:

- A player who drops under the line is put back where they last had firm ground under their feet and pays a fifth of
  their full health, which never kills (the hook `player.swallowed` may change the place and the share).
- An ordinary enemy that drops dies and counts as killed; a boss is put back on the ground.
- Nobody on foot walks over the edge by itself; whoever is thrown, shoved or leaping goes over. Flyers keep their height
  over the void.
- Items land on the nearest ground; chests, structures, camps and enemies are never put over the void or on its very
  edge (`layout.is_firm(x, z, margin)` asks, `world.level.firm_near(p, margin)` finds the nearest ground).

A level without `abyss` (`-INF`, the usual) is as it always was.

**Tides** (since API 1.11, as are `shape` and the ground's colours). A planet with a `tide` has a sea that stands out, is announced, rises, stays and falls, round and round.
Whoever has its feet in it, heroes and enemies alike, is slower. It follows from the level's seed and the time of the
run, so everybody has the same sea and nothing is sent; chests and other objects are never put where it reaches.

```gdscript
api.planet({"id": "ice", "tide": {"low": -1.2, "high": -0.15, "slow": 0.5, "warning": 15.0, "hold": Vector2(20, 30)}})
```

| Key | Meaning (default) |
| --- | --- |
| `low`, `high` | Height of the sea when it is out and when it is in, metres; flat ground is 0 (-1.15, -0.15) |
| `slow`, `full_depth` | Share of the speed kept at `full_depth` metres of water, less of the loss in less (0.6, 0.45) |
| `first`, `calm` | Seconds before the first warning of a level, and between two tides; a `Vector2(least, most)` is drawn each time (45-65, 55-80) |
| `warning`, `rise`, `hold`, `fall` | Seconds of the warning, the rise, the sea being in and the fall (12, 14, 28-42, 14) |

The ground has to go low enough for the sea to reach it: use `shape`. The hook `level.tide` changes or removes the tide
of one level (go only by what is in `ctx`), `tide.changed` tells of every turn, `world.level.tide` says where the sea is
(`phase`, `height`, `depth_at(pos)`, `floods(pos)`) and `world.level.ground_mult(pos)` what it takes from a walker.
The words are `TIDE_WARNING`, `TIDE_WARNING_LINE` (`%d`: seconds), `TIDE_RISING`, `TIDE_RISING_LINE` (`%d`: per cent
slower), `TIDE_FALLING`, `TIDE_FALLING_LINE`; the horn is the sound `tide_horn`.

`tools/tests/mods/example_ice_planet` is a planet with all of this but `shape` and `tide`. The base game's second planet,
`ashen_coast` (`mods/core/planet_ashen_coast.gd`), has those too. The third, `native_city`
(`mods/core/planet_native_city.gd`), has a generator of its own (`city_plan.gd`), [windows that go out](level-blocks.md#the-last-city-the-third-planet)
and watchtowers whose beams follow the run's clock (`city_watch.gd`): all of it through the same calls a mod has.

`tools/tests/mods/example_journey` is a mode of three levels in a row.

**The keys of `atmosphere`.** What is left out keeps the value of the first planet; the values themselves are
`LevelAtmosphere.DEFAULTS` in the API stubs.

| Group | Keys |
| --- | --- |
| Haze | `fog_color, fog_begin, fog_end, fog_curve, fog_max, fog_color_lost` (past the border) |
| Ground mist | `mist_color, mist_density, mist_height, mist_falloff, mist_edge_fade, mist_air, mist_air_lost` |
| The border | `border_color, border_density` |
| Sun and light | `sun_pitch, sun_yaw` (degrees), `sun_color, sun_energy, ambient_energy` |
| The picture | `exposure, saturation, contrast, tint` |
| Sky | `sky_zenith, sky_horizon, sky_ground, sky_cloud, sky_sun, cloud_cover` |
| The planet in the sky | `planet_radius` (0: none), `planet_dark, planet_light, planet_land, planet_air` |
| Water | `water_color, water_clarity, water_waves, water_foam, water_flow` |
| Ground | `meadow_green, meadow_moss, meadow_dry, soil_color, grass_amount` (0 to 1), `rock_color, structure_color` |

### The pace of a level

Every level begins with a calm: for `calm_time` seconds the director gets only `calm_rate` of its income, so a few
enemies come and there is time to look round and open the first chests. Then they come in waves, one every
`spawn_wave_every` seconds, each `spawn_wave_growth` larger than the first one was, up to `spawn_wave_growth_max`; the
rest of the income is a thin stream between them. The next planet begins calm again, while the difficulty stays what it
is. Guards of camps, bosses and what a mod spawns itself do not ask the pace.

These are [rules](#dials), so a difficulty, a mode or a mod can set them; `calm_time` 0 with `spawn_wave_every` 0 is the
even stream the game had before API 1.26. The hook `director.wave` tells of each wave and may change what it is worth:

```gdscript
# Every third wave is twice as large.
api.on("director.wave", func(ctx: Dictionary) -> void:
	if ctx.wave % 3 == 0:
		ctx.credits *= 2.0)
```

On the server `world.director.waves` knows `wave` (how many have come on this level), `time` and `calm()`.

### The journey

In the story (and every mode with `"journey": true`) the evacuation after a boss does not end the run: the ship takes
those in the landing zone on to the next planet. Items, gold and health stay with them, the fallen and those who only
watched come back, the clock goes on, every stage is harder (rule `difficulty_per_stage`), and a raised
[alarm](#factions-shields-auras-and-alarms) stays up. Everything else starts over with the level: enemies, shots, loot,
camps, map objects, the sea, and what items counted or had cooling down. While the countdown runs, but for its first
second (whoever presses together with the first one wants the same), "interact" in the zone is a vote to go home
instead; if more than half of those the ship takes have voted so, the run ends there, won. A boss with the finale
`"victory"` still wins at once.

The route is data. Since API 1.31 the planets of a run are drawn from its seed: out of the first planet (`""`) and every
`api.planet` whose `journey_order` is 0 or more (100 by default; `-1` keeps a planet out), four different ones make a
round, and after a round the next four are drawn. A round begins on a green planet, one with `"green": true` (the first
planet is one), and never on the planet just left. With fewer than four planets each round has all of them. The players
see the stages of every round counted from the first again ("Loop 2 · Stage 1"), while `stage` in the hooks, and the
difficulty with it, goes on: 4 there. The same seed
and the same planets give the same order, so a run gone on with from a save keeps its route. A mod may set the whole
route instead, in a fixed order, round and round:

```gdscript
api.planet({"id": "ice", ...})                            # one more planet the draw may take
api.planet({"id": "meadow", "green": true, ...})          # ... and one a run may begin on
api.journey(["ice", "", "ashen_coast"])                   # or the whole route; "" is the first planet
```

**The end of the journey** (since API 1.35). A planet with `"journey_end": true` is where a drawn journey is over. It
follows the four planets of the first round, always (fewer planets: all of them), and nothing is flown to from it: no
next planet, no second round, no vote to fly home in its evacuation. It is out of the draw whatever its
`journey_order`. With several such planets the run's seed draws one. Stages are then counted on ("Stage 5", no
"Loop 2"). A run saved further on, under the old rounds, flies to the end after the planet it stands on. A mod's fixed
route (`api.journey`) and a mode with a `planet` of its own are not touched.

```gdscript
api.planet({"id": "last_door", "journey_end": true, "boss": "keeper_of_the_door", ...})
```

With `"journey_hidden": true` as well (since API 1.37) the ship never flies there: round follows round without end, and
the journey is over only for a party that gets there by a way of its own. On the server:

```gdscript
if world.journey.can_cross():            # not aboard the ship, not burning, the run not over
	world.journey.expect("last_door")    # begins to work it out, if the crossing comes only in some seconds
	world.journey.cross("last_door")     # everybody alive or fallen, at once, as the next stage
```

`cross` takes the party to any planet, not only to an end: there is no flight between, the fallen come back as they do
aboard, what gold is left becomes experience, and the planet left does not burn and does not count as cleared.

A mode with a `planet` of its own begins its journey there and goes on in a fixed order: by `journey_order`, equal ones in
the order of registration. `level.choose` may still change any stage, and the hook `evacuation.end` (`home`, mutable) may
send the ship home or on whatever the players voted. A run that stands on another planet than its stage has (saved before
the route changed, or sent there by a hook) does not come to it again at once: a fixed route goes on from that planet, a
drawn one with the planet its stage should have had.

#### The flight

Since API 1.19. Between two planets the players are aboard the ship (`ShipFlight`), in its navigation core: a round hall
under a glass dome with the planet they have left burning in it, a board on the wall for each of them (damage and its
share of the team's, kills, damage taken, deaths, items), and an iris hatch in the lowest floor. The fallen are back as soon as they are aboard, nothing spawns and
the difficulty stands still, however long they stay. The first player to step on the hatch starts a countdown (rule
`flight_jump_time`), which is short once all the living are on it (`flight_ready_time`) and stops when they all step off.
Then the hatch opens and the next planet follows, for everybody.

In the dome hangs a gyroscope with the way of the run in it as light (`RouteChart`): the planets burned, the one that
burns, the next one and those after it (`ShipFlight.route`, sent to the clients). Its rings spin up as the hatch is about
to open.

To the right of the hatch stands the chart table (`ShipBay.TABLE`, solid): while the ship flies, the land of the next
planet rises over it as a picture of light, made of the heights of the level being prepared, with its water, its great structures and the
landing place, under the planet's `name_key`, the mood's name and its line (or the planet's `desc_key`). A mod's planet
shows by itself; one whose `generator` is not `generator_threaded` is not made ahead, so its table stays flat.

It happens in the old level, high over the ground: `world.in_flight()` says on both sides whether it is on,
`world.flight.stage` on the server is `none`, `flying` or `jumping`, and `player.place` puts players into it with the
reason `"flight"`. `world.flight.jump()` opens the hatch now. The console has `flight`, which takes the players aboard
from anywhere on a planet, and aboard opens the hatch.

```gdscript
api.on("flight.start", func(ctx):                       # server: where to, how long, or not at all
	ctx.wanted.planet = "ice"                           # as for world.change_level
	ctx.rules.jump_time = 60.0)                         # ctx.cancel = true: straight to the next planet
api.on("flight.boards", func(ctx):                      # server: more lines on the walls
	for entry in ctx.players:
		entry.lines.append(["MY_MOD_COMBO", best_combo(entry.peer_id)]))
api.on("flight.look", func(ctx):                        # client: ShipBayView.LOOK
	ctx.look.light_color = Color(0.5, 1.0, 0.7)
	ctx.look.model = "res://mods/my_mod/bay.glb")       # to the measures of ShipBay; see tools/blender/ship_bay.py
```

A model of your own needs the mesh nodes named in `ShipBayView.LOOK`; one that is missing is left out. Since API 1.26 the
hall is round and larger (`ShipBay.RADIUS`, `TERRACE`; `ShipBay.floor_at(position)` is the height of its floor), its hatch
is made of `blade_0`, `blade_1`.. instead of two doors, and the surface `ship_window` of the model itself shows space: a
room built to the measures before that has to be built anew.

The route's keys are `route` (`false` leaves the gyroscope empty), `route_color`, `route_burning` and `route_burned`.

The chart table's keys are `chart` (`false` leaves the table bare), `chart_land`, `chart_high`, `chart_water`,
`chart_landing` (colours) and `chart_rise` (how many times higher than usual the land stands).

Since API 1.35 the same hook shows what is in the glass at the end of the way home: `window` is a shader of your own for
the surface `ship_window` (it is given the float `dying`, 0 to 1 as the ending goes on, and `glass_color`),
`window_params` are values for its other uniforms, and the light the window throws on those in the hall goes from
`ending_light` at `ending_light_from` to `ending_light_to`. Ask for `ctx.from`, the id of the planet that is left, and
an empty `ctx.to` to do it for your planet only. The hook is also asked about every planet as a match loads, so that no
window's shader is compiled as a flight begins.

The flight to your planet (since API 1.35) is told apart by `ctx.to`, its id (`ctx.from` is the planet that burns). Put
something ahead in the glass with a shader of your own that includes `res://src/client/ship_window.gdshaderinc`: it has
the ship's stars (`ship_sky(dir)`) and the burning planet with the panes over whatever you give as the far sky
(`ship_glass(dir, behind, aslant)`, `aslant` 0 to 1 how aslant the pane is seen); `ship_window.gdshader` is the three
lines to copy. `window_approach` changes uniforms of your window as the ship comes near (uniform name -> [at the start,
once there]; about two thirds of the way are gone after `approach_time` seconds), and `ahead_color`, `ahead_energy` and
`ahead_dir` are a second light through the glass that comes up late in the flight.

```gdscript
api.on("flight.look", func(ctx):
	if ctx.to != "my_planet":
		return
	ctx.look.window = "res://mods/my_mod/ahead.gdshader"
	ctx.look.window_approach = {"moon_radius": [0.02, 0.3]}
	ctx.look.ahead_color = Color(0.4, 0.8, 1.0)
	ctx.look.ahead_energy = 4.0)
```

### Options on the lobby's card

Since API 1.18. `"options"` names settings of the mod (or `"other_mod.setting"`) that stand on the lobby's card while
the mode is chosen: the host changes them there, the others see them. They have to be `"server": true` and not keys,
and have texts as any setting does (`SETTING_<MOD>_<ID>`, see [Settings of your own](#settings-of-your-own)).
`"friendly_fire": true` or `false` makes that the mode's own rule, whatever the lobby's switch says.

```gdscript
api.setting({"id": "rounds", "type": "number", "min": 1, "max": 9, "default": 3, "server": true})
api.mode({"id": "duel", "options": ["rounds"], "friendly_fire": true})
```

`api.set_setting(id, value)` changes a setting from code: on the server a server setting's value in the match, told to
every client; on a client the player's own. The hook `lobby.changed` (server) tells of every change of the mode, the
difficulty, the mode's options and the players, with `host` marked; `world.host_peer()` is the host's peer id, 0 when a
server has none.

```gdscript
api.on("lobby.changed", func(ctx: Dictionary) -> void:
	if ctx.mode == "duel" and ctx.players.size() > 2:
		for p: Dictionary in ctx.players:
			if p.host:
				api.send_to_client(p.peer, "crowded", ctx.players.size()))
```

## Difficulty and run modifiers

The host picks a difficulty in the lobby (since API 1.11) and, in a trial, may switch on any number of modifiers. A
chapter of the story takes none: the server plays it without them however they are asked for, and keeps the choice for
the next trial. A dedicated server takes them from `server.cfg` or the command line:

```json
{"settings": {"mode": "trial", "difficulty": "hard", "modifiers": ["no_jump", "volatile"]}}
```

`--mode=trial --difficulty=hard --modifiers=no_jump,volatile`

Since API 1.24 every player picks **packs of cards** for themself in the lobby, host or not, in every mode (before, from
1.20, the host picked them for everybody). What a player opens or trades for gives no card of a pack they have switched
off; what the whole group shares, enemies' cards and a trader's stock, is drawn from the packs that at least one player
has on. A card lying in the world can be taken by anyone. Every pack is in unless it is left out, so a mod's own pack is
there and has its switch in the lobby by itself; one with `always` cannot be left out. A player's choice is kept in their
profile, and in a saved run, which gives it back to them as it gives their character.

A server can still leave packs out for everybody, from its start: `"packs_off": ["vows"]` in the settings or
`--packs-off=vows`. `RunOptions.has_pack(id)` says on both sides whether the server has a pack in at all.

A mod that draws cards itself should draw them for somebody: `world.objects.roll_item(tier, rarities, [], player)` uses
that player's packs, and without `player` those of the group. For its own draw it has the weights,
`Content.pack_weights(player.packs_off)` for a player and `Content.pack_weights(world.shared_packs_off())` for what
everybody shares (the argument since API 1.24; without it only what the server leaves out is 0). `player.packs_off` is the
list itself. The hook `chest.roll` gets in `packs` the weights of whom the draw is for. Items given by code
(`world.give_item`, starting kits) do not ask.

The difficulties of the game are `calm`, `normal` (what is played unless another is chosen), `hard` (the game with no
dial turned), `merciless` and `suffering`; the modifiers `no_jump`,
`volatile`, `bloodthirst`, `ambush`, `melting_gold`, `hunted`, `last_life`, `rough_land` and `mindless` (all in
`mods/core/run_options.gd`; `mindless` takes the enemies' [heads](#squads-and-heads) away and brings four times as many). The
end screen shows them and the profile counts runs and wins by each. What `ambush` and `hunted` call in is picked from
the enemies the difficulty and the [alarms](#factions-shields-auras-and-alarms) allow by then, so neither brings the
army early. A mod adds its own in a both-side mod:

```gdscript
# "order" places it in the list: calm 0, normal 1, hard 2, merciless 3, suffering 4.
api.difficulty({"id": "nightmare", "order": 5, "color": Color(0.6, 0.45, 0.85), "symbol": "skull",
    "dials": {"enemy_damage": 2.0}, "rules": {"elite_chance_max": 0.6}})

api.modifier({"id": "moon", "dials": {"gravity": 0.4},
    "hooks": {"run.started": func(ctx: Dictionary) -> void: print("low gravity")}})
```

The lobby shows each difficulty as a card, one under another. Since API 1.36 the text `DIFFICULTY_<ID>_MOTTO` is
written under its name, `DIFFICULTY_<ID>_STAMP` is stamped across it, and `grave = true` makes it a black card with a
mourning band; all three may be left out. `color` is its colour, `symbol` its sign: `"wave"`, `"diamond"` (the
default), `"chevrons"`, `"skull"`, `"note"`, `"seal"`, `"hourglass"`, `"torn"` (the last four since API 1.36), or the name of a picture in the mod's `icons` folder. The line under the cards, about the chosen one, is made of
the numbers themselves, «урон врагов +50% · рост угрозы +70%»: a dial's words are the text `TIER_<ID>` with `%s` for the
change, a rule's `TIER_RULE_<ID>` with `%s` for the value (one between 0 and 1 is written as a percentage). The game has
words for `spawn_rate`, `enemy_damage`, `enemy_health`, `difficulty_growth` and `revive_health`; when one of a difficulty's dials or
rules has none, that line is the description instead.

Their names are `DIFFICULTY_<ID>` and `MODIFIER_<ID>`, their descriptions the same with `_DESC` (say what changes, with
the numbers). `dials` and `rules` are as for a mode; several that turn one dial are multiplied, of one rule the last by
id counts. `land` (a modifier's, since API 1.30) makes the land rougher where the planet has the
[relief](level-blocks.md#relief-levelrelief) of the run: `{"rise": 2.0, "often": 1.5}` is twice as high and half as often again.
A modifier's `no_growth` (since API 1.32) lists inborn items whose levels are not offered in such a run, like a
character's `no_growth`. A modifier's `hooks` run only while it is on, on the server and on every client: a handler that changes what
a body can do (`stats.compute`, `move.before`) must do the same on both, anything that changes the match belongs to the
server's hooks. What the run is played with: `RunOptions.difficulty`, `RunOptions.modifiers`, `RunOptions.has(id)`;
`level.rules` gets it as `options`.

### Stages of threat

The HUD does not show the difficulty as a number but as a named stage, its name in its colour and a stroke that fills
towards the next one; pointing at it (with the sheet open or the cursor's key held) says what the stage does and what
the next one will, and about how long until it. The stages are data, a `both` mod's:

```gdscript
api.threat({"id": "doom", "from": 6.0, "color": Color(0.7, 0.36, 0.55)})     # moves one of the game's
api.threat({"id": "the_end", "from": 8.0, "color": Color(0.9, 0.2, 0.3)})    # a new one, name THREAT_THE_END
```

The game's (`mods/core/threats.gd`): `quiet` 1.0, `wary` 1.5, `danger` 2.2, `hunt` 3.0, `onslaught` 4.0, `doom` 5.5.
A stage only names and colours a range of difficulty. The tip also says the threat in the unit of the cards,
`Threat.power(difficulty, players)`: how many cards' worth a hero would need to stand against it as he stood against the
first planet, by a planet's first wave (the growth of the waves is left out). It goes by the rules and the dials `spawn_rate`,
`enemy_health` and `enemy_damage`, and counts the cards enemies carry at what the game's own give on average: a mod's
cards change the game, not this number. The numbers the tip
shows are worked out from what the game goes by: the rules `enemy_health_*`, `enemy_damage_*`, `director_rate_*`, `elite_chance_*`, `enemy_item_*`, `kill_gold_exponent`,
`alarm_difficulty_scale`, the dials `enemy_health`, `enemy_damage`, `difficulty_growth`, `EnemyDef.min_difficulty`,
`EliteDef.min_difficulty`, `Fauna` and `AlarmDef`. What a mod does in a hook (`difficulty.compute`, `director.rate`,
`level.fauna`) is not in the tip, except that the time to the next stage follows the growth actually seen.

## Achievements and unlocks

Only unlocks last between runs: nothing earned makes a hero stronger, it only gives something else to play with
(since API 1.12). An achievement says what to count and what it opens. Its progress is read from the player's own
profile; what it names among its rewards stays closed until it is earned, and everything no achievement names is open
from the start.

```gdscript
func _mod_init() -> void:
    # A way to play to open: another starting set for a character, and colours for one.
    api.kit({"id": "my_mod_thrower", "character": "navij", "items": {"spear": 1, "ghost_hand": 1, "ghostliness": 1}})
    api.skin({"id": "my_mod_red", "character": "navij", "colors": {"tank": Color(0.3, 0.05, 0.05)},
        "neon": Color(1.0, 0.3, 0.2)})
    api.achievement({"id": "my_mod_slayer", "fact": "kill:golem", "goal": 10, "rewards": [["kit", "my_mod_thrower"],
        ["skin", "my_mod_red"]]})
    # A fact of your own, counted on the server.
    api.achievement({"id": "my_mod_jumper", "fact": "my_mod:pits", "goal": 3, "rewards": []})
    api.on("player.died", func(ctx: Dictionary) -> void: api.count(ctx.player.id, "my_mod:pits"))
```

All of it belongs in a both-side mod: the server has to know what is closed.

**Rewards** are `[kind, id]`, the kind one of `item` (a card, from chests and on enemies), `modifier` (a run modifier),
`kit` (`api.kit`: the items a character starts with instead of its own, the inborn moves staying) and `skin`
(`api.skin`: `colors` by the name of a surface of the character's model, `neon` for the glowing parts, and `surfaces` —
`{surface name: {shader parameter: value}}` — for what one colour cannot say: the `albedo` and `emission` of a glowing
surface, or `tone`, `brightness`, `shine`, `glow_low`/`glow_mid`/`glow_high` and the rest of a textured one
(`CharacterDef.surfaces`). The turrets on a `WalkerRig` model's back are painted with it.
The surfaces of the game's heroes: Navij — `skin`, `jeans`, `tank`, `shoe`, `sole`, `grip`, `steel`, `belt`, `hair`,
`gold`, `blade`; Hex — `robot_plate`, `robot_frame`, `robot_glow`; Ruda — `ruda_cloth`, `ruda_steel`.

**What is counted** (`fact`, against `goal`):

- statistics of the profile: `runs`, `wins`, `planets`, `deaths`, `kills`, `damage`, `play_time`, `items_found`,
  `kinds_killed`, `characters_won`, `bosses`, `win:<character>`, `win_difficulty:<id>` (that one or harder),
  `win_modifier:<id>`, `kill:<enemy>`, `boss:<boss>`;
- facts of the runs, added up over all of them: `revives`, `chests`, `altars`, `elites`, `camps`, `camp:<id>`,
  `dry_planets` (a planet with a tide cleared without being hurt in the water), `team_win`, `deathless_win`, and your
  own, counted with `api.count(peer, fact, amount)`;
- with `"per_run": true`, the most of a fact in one run: `stage` (1 the first planet), `planets_run`,
  `items_carried`, `win_modifiers`, or any fact above.

`"check": func(profile: Dictionary) -> float` gives the progress in place of `fact`. `"secret": true` lists it only
once earned; `"order"` places it. `"needs": {"planets": ["my_planet"], "camps": ["outpost"]}` names content it is
about (a registry of `Content` and ids): while that is missing (or is a character nobody can pick), the achievement is
not listed, never counted and closes nothing. Names are `ACHIEVEMENT_<ID>_NAME` and `_DESC` (say what to do), `KIT_<ID>_NAME` and `_DESC`,
`SKIN_<ID>_NAME`.

**In a match** unlocks belong to each player's profile. The client tells the server what it has open and chosen; the
server takes only ids that exist and are locked, and does not try to prove the claim. A closed card or modifier is in
the match as long as one player has it open; a kit and a skin are each player's own. A card closed to everybody is
simply not drawn, and a pack with no open card has no chance in a chest.

Hooks: `achievement.earned` and `achievements.page` on the client, `planet.cleared` on the server, `unlocks.changed`.
For testing, the console command `unlocks open|close|reset|list` opens or closes everything for as long as the game
runs, without touching the profile.

## Journal

The journal (main menu and pause) lists creatures, cards, places and records. Every `api.enemy` is in it by itself,
with `<name_key>_LORE` as its lines when the mod has that translation; every card is in its item browser; every
`api.planet` is a place, with `<name_key>_DESC`. A mod adds records and other places:

```gdscript
api.record({"id": "drowned_bell", "order": 100, "found_by": "object:mymod_bell"})
api.place({"id": "bell_tower", "order": 100, "found_by": "object:mymod_bell"})
```

The chosen line is shown on a small stage, with no code of the mod's: a creature's `model` in its `idle`, or its
`view`, which is then called with `world` null; for a place found by `object:<id>` that map object, by `camp:<id>`
the camp's `core`, by `planet:<id>` a globe in the planet's `fog_color`. What has not been met stands as a dark shape.

Names are `RECORD_<ID>_TITLE` and `_TEXT`, `PLACE_<ID>_NAME` and `_DESC`. `"needs"` works as for achievements: while
the content is missing the entry is not listed.

`found_by` is a **deed**, a short string the server tells a player: `planet:<id>` (`planet:first` for the first one),
`seen:<enemy>` (within 35 m), `carried:<enemy>:<item>`, `object:<map object>` (used by anyone in the team),
`camp:<camp>`, `boss:<boss>`, `cleared:<planets cleared in this run>`, `died`, `revived` (stood up by another
player), `won`. A mod tells its own from the server with `api.deed(peer, "mymod:rang_the_bell")`. When several
records name one deed, each time it happens finds the next of them by `order`: the base game's stone of the ancients
(`object:record_stone`) gives its records this way, and a mod's records may join that queue.

Records, deeds and places are the player's own (`journal` in the profile: `deeds` and `records`), and change nothing
in a run. Hooks: `record.found` and `journal.page` on the client.

## Weather

The base game has `clear`, `rain`, `storm` and `ash`, which only a mood of the Ashen Coast calls up
(`mods/core/weather.gd`). A level keeps the weather
it begins with; with a chance of 20 % it turns once into another (`weather_change` of the planet).
Which one comes follows from the level's seed and the time of the run, so everybody sees the same and nothing is sent.
It changes looks and sound only; a mod that wants more asks `world.level.weather.at(world.run_time)`, on the server too.

```gdscript
api.weather({"id": "snow", "weight": 2.0, "cover": 0.9, "cover_color": Color(0.8, 0.84, 0.9), "wind": 0.7,
	"air": {"sun_energy": 0.6, "fog_end": 0.3},
	"fall": {"count": 14000, "width": 0.04, "length": 0.04, "speed": 1.6, "sway": 0.4, "color": Color(0.9, 0.93, 1.0, 0.9)}})
```

| Field | Meaning |
| --- | --- |
| `weight` | Its chance against the others, unless the planet has its own; 0: only when `weather.choose` names it |
| `min_time`, `max_time` | If a level begins with it and its weather changes: after how many seconds, between these two |
| `air` | `LevelAtmosphere.DEFAULTS` key -> what the planet's own value is multiplied by, a number or a `Color`. It fits every planet; the sun stays where it is |
| `fall` | What comes down, the keys of `WeatherDef.FALL`: `count`, `color`, `width`, `length` (as long as wide: a flake that tumbles), `speed`, `wind`, `sway`, `vary`, `splashes`, `embers` (share that glows), `ember_color`. Without it nothing falls |
| `wet` | 0 to 1: the ground darkens, shines and gets puddles |
| `cover`, `cover_color` | 0 to 1: how much of the ground is covered little by little, and the colour (ash, snow) |
| `wind` | How hard the grass is blown about, 1 is usual |
| `lightning` | Seconds between two strokes on average; 0: none |
| `sound`, `thunder_sound` | A loop heard everywhere; the thunder |

Neither is heard once the party has left the planet (aboard the ship, until the next planet stands): the loop dies
away in a second, the thunder with it, and no stroke is made (`weather.strike` is not called). The same goes for the
place's own layers (`api.ambience`) and the tide's horn. A mod that plays a sound of the planet of its own can ask
`world.planet_left()` (client).

**On command** (since API 1.21). `world.set_weather(id)` (server) brings a weather over the level whatever its clock
says, turning into it as any other change does, and keeps it until another call, the next level or the next run; `""`
gives the level its own weather back. Players who join later get it too.

```gdscript
api.on("boss.phase", func(ctx: Dictionary) -> void:
	if ctx.phase == 2:
		ctx.world.set_weather("snow"))
```

`weather.choose` may change every choice, and with `seconds` make the weather change more often; it runs on every computer, so the mod has to be `both` and go by what is in the
context only. On clients `weather.changed` and `weather.strike` tell what goes on. A shader of a mod can include
`res://src/client/weather_surface.gdshaderinc` (after `meadow.gdshaderinc`) to get wet and covered like the ground.
`--weather=rain` keeps one kind all the time, for a look at it.

## Planet moods

The same planet does not look the same in every run. The level's seed picks one of the planet's moods: its light, fog,
sky, the tint of its ground and the odds of its weather. The server names it in the level's info (`mood`), so every
player and a saved run have the same one. Only looks and weather change: the layout and what walks on it do not.
The base game gives each planet three (`mods/core/planet_moods.gd`): `plains_cold_day`, `plains_low_sun`,
`plains_mist`; `coast_overcast`, `coast_storm`, `coast_ash`; `city_moon`, `city_eclipse`, `city_fires`.

```gdscript
api.planet_mood({"id": "my_red_evening", "planet": "ashen_coast", "weight": 1.0, "weather": {"clear": 1.0},
	"air": {"sun_pitch": -8.0, "sky_horizon": Color(0.6, 0.4, 0.45), "sky_glow": Color(0.9, 0.5, 0.4, 0.7)}})
```

| Field | Meaning |
| --- | --- |
| `planet` | A `PlanetDef` id, `""` (the default) is the first planet |
| `weight` | Its chance against the planet's other moods; 0: only when named |
| `air` | `LevelAtmosphere.DEFAULTS` key -> value, over the planet's own. The weather and `level.atmosphere` come on top |
| `weather` | Weather id -> chance, in place of the planet's `weather`; left out: the planet's odds |
| `name_key`, `line_key` | Its name and a line about it, shown on the chart table of the ship: `MOOD_<ID>` and `<name_key>_LINE` by default. Without the texts the mood goes unnamed and the planet's line stands |

A `level.choose` hook (or the choices given to `world.change_level`) may name one in `mood`; an id of another planet or
of none leaves the choice to the seed. `--mood=ID` does the same from the command line, for a look at it. A mod that adds
a mood or a key has to be `both`. Keep enemies, marks on the ground and things lying on it easy to see.

Atmosphere keys made for moods (a planet may use them too): `sky_glow` (a `Color`, its alpha how strong) lights the
horizon, `sky_glow_height` is how high, `sky_glow_toward` (0 to 1) gathers it on the side the sea is on (the sun's where
there is no sea), `sky_glow_broken` (0 to 1) breaks it into far fires with smoke over them; `sky_front` (0 to 1) stands
a dark cloud front on that side; `planet_ring` (a `Color`) draws a thin ring round the great planet, for an eclipse;
`low_mist` (0 to 1), `low_mist_top` (metres) and `low_mist_color` lay a mist in the low ground that only what is tall
stands out of (the land, the water and what is built sink into it; enemies and marks on the ground do not). A world
shader of a mod gets it with `low_mist_at` of `res://src/client/meadow.gdshaderinc`.

## Marks on the ground

Prints, scorched earth and cracks. Every client lays its own from what it draws anyway: nothing is sent and nothing in the
game depends on them. They lie on the terrain, not on rocks and ruins. The base game's are in `mods/core/ground_marks.gd`:
`footprint` (the players'), `spider_track`, `golem_track`, `treant_track`, `scorch`, `singe`, `ashes`, `crater`.

```gdscript
api.ground_mark({"id": "frost", "color": Color(0.7, 0.85, 1.0, 0.6), "size": 2.5, "life": 20.0})
api.projectile({"id": "ice_ball", "mark": "frost"})
```

Who leaves one: `mark` of a projectile (as wide as its splash), of an enemy attack (as wide as the blow), of an effect (a
trail behind the body) and of a beam weapon; `tracks` (steps) and `remains` (where the body burns away) of an enemy.
Explosions leave `scorch`. Projectiles and explosions that hit one place again and again leave one mark there, which
glows anew, not a pile. A client mod calls `world.tracks.leave("frost", position)`, and `ground.mark` sees, changes or
cancels every one.

| Field | Meaning |
| --- | --- |
| `shape` | `foot`, `block` (a heavy foot), `pricks` (thin legs), `burn`, `crack`, or `picture`: the image `texture`, its colour and alpha |
| `color`, `size` | Its colour (alpha: how strong); metres across and along the way, a number or a `Vector2` |
| `life`, `fade` | Seconds it stays, and over what share of them it fades at the end |
| `wash` | How much sooner rain washes it away: 2 is three times as fast |
| `dry` | How much of it shows on dry, clean ground (0 to 1); wet ground and ash take the whole print |
| `glow_time`, `glow` | Seconds it glows at first, and that colour (`burn` only) |
| `press`, `burn` | The grass in it is pressed down for a moment, or burns to stubble and grows back |
| `stride`, `side` | Steps of enemies: metres between two, and how far beside the way they lie |
| `count` | At most so many at once, the oldest go first; the setting "particle amount" lowers it |

## Pings

A player points at something with the ping key (middle mouse, D-pad right) and everybody sees a mark on it: through
walls, with the distance, at the edge of the screen when it is out of view, and on the minimap. The server decides
what was marked from the definitions of the kinds (`mods/core/pings.gd`), limits how often one may press, keeps at
most three marks a player, and takes a mark away when its time is over or the thing is gone. A second press on a
marked thing takes it back (its owner) or says "mine" (anybody else). Kinds of a mod's own: since API 1.12.

The game's kinds, in the order they are asked: `boss`, `enemy`, `fallen` (a dead teammate), `item`, `object` (and
`chest`, `terminal`), `boss_point` and `place`. Of what several find, the nearest is marked; `place` speaks only
when nothing else does. A mod adds a kind, or replaces one by registering its id:

```gdscript
api.ping_kind({
	"id": "my_egg", "order": 25, "icon": "ring", "color": Color(0.6, 0.9, 0.5), "seconds": 30.0,
	# On the server: what of this kind lies under the crosshair, or {}.
	"find": func(world: World, player: Player, origin: Vector3, dir: Vector3, reach: float) -> Dictionary:
		var at: Vector3 = eggs.position_in(world)
		var t := Pings.along(origin, dir, at, 0.8)
		return {} if t <= 0.0 else {"ref": "egg", "position": at, "distance": t, "radius": 0.8},
	# On the server and on clients: where the thing is now, or null once it is gone.
	"where": func(world: World, mark: Dictionary) -> Variant: return eggs.position_in(world),
	"label": func(world: World, mark: Dictionary) -> String: return world.tr("MY_EGG")})
```

| Field | Meaning |
| --- | --- |
| `order` | Kinds are asked from low to high; from 1000 on only when nothing else found anything |
| `find` | `func(world, player, origin, dir, reach) -> Dictionary` (server): `ref` (tells one thing from another, so a second press finds its mark), `position` (where the sign hangs), `distance` along the ray, `radius`, and optionally `data` (goes to every client with the mark) and `kind` (mark it as another kind). Something behind a wall is dropped |
| `where` | `func(world, mark) -> Variant`, both sides: the sign's place now, or `null` when the thing is gone. Without it the mark stays where it was put. Nothing about it goes over the network: each side follows the thing it already knows |
| `label` | `func(world, mark) -> String`, clients: the words under the sign; without it the text of `name_key` (default `PING_<ID>`) |
| `icon` | `diamond`, `cross`, `circle`, `triangle`, `square` or `ring` |
| `color` | Left out: the colour of the player who marked |
| `sound` | A sound id played when the mark arrives (`""`: none) |
| `seconds` | How long it stays |

A map object chooses its kind with its `ping` field. The server can put a mark of its own with
`world.pings.mark(kind, position, ref, data, by, seconds)` and take it away with `world.pings.remove(id)`; the
other members of `world.pings` are in [stable-api.md](stable-api.md). The hook `ping.place` (server) changes or
cancels a player's mark, `ping.shown` (client) can hide one on this computer. A kind needs a `both` mod.

## Chat

Players talk in the lobby and in the run: Enter opens the chat (the match goes on, the hero stands still), and holding
T or D-pad left opens a wheel of quick phrases. The server strips control characters and formatting from what a
player types, limits the length (200) and how often lines come, and adds its own notices: who joined, left, died,
was revived, or took a card of a rarity with `announce` (red). A player can mute another on their own computer.
The setting "Chat and quick phrases" hides it all.

A quick phrase travels as its id, so everyone reads it in their own language (since API 1.12):

```gdscript
api.phrase({"id": "my_cheese", "order": 65, "text_key": "MY_PHRASE_CHEESE"})  # default key PHRASE_<ID>
```

`order` places it on the wheel (the game's own are `come` 10, `help` 20, ... `nice` 100), `sound` is a sound id heard
instead of the chat's usual one. A rarity of a mod's with `"announce": true` is told of in the chat too.

`world.chat` (on the server and on clients; null in a world without a chat) sends lines: `system(key, values)` to
everyone and `tell(peer, key, values)` to one, where each `%s` of the text is filled by a string or by
`{"tr": key}`; `note(text)` on a client writes a line only that computer sees. Its other members are in
[stable-api.md](stable-api.md). The hook `chat.message` (server) changes or cancels what a player says, `chat.line`
(client) changes or hides a line about to show.

A line that starts with `/` is a command of the console. A command with `"everyone": true` may be given by anybody on
any server, so a mod can offer its own to the chat:

```gdscript
api.command({"id": "roll", "everyone": true, "run": func(ctx: Dictionary) -> Variant:
	ctx.world.chat.system("MY_ROLL", [ctx.player.player_name, str(ctx.world.rng.randi_range(1, 100))])
	return null})
```

## Hooks

These run on the server (client hooks are further down). Handlers receive one dictionary and may change it; `ctx.cancel = true` stops `.before` events.
Bodies are referenced as `{"kind": "player" | "enemy", "id": int}` (an attacker or effect source may also
be `{"kind": "none"}`); use `World.ref_stats/ref_stacks/ref_pos/ref_heal`.

A dead player spectates until the next run unless something revives them. A living teammate does by standing next
to the body and holding the interact key for 4 s (`src/server/revival.gd`; letting go starts over; [rules](#rules)). From a mod,
`world.revive_player(target, by, health_fraction)` brings the player `target` back with that share of its health (the rule `revive_health`, half by default), next to
`by` if that is a player, at a spawn point otherwise. It returns `false` if the target is alive or the run
is over, and emits `player.revived`. The run ends when the last living player dies, after the `player.died`
handlers, so one of them can still revive.

`player.spectating` tells when a player starts to watch. Someone who joins a run late spectates the same way
(no body, `Player.waiting` is true) and `revive_player` brings them in too. Meanwhile the HUD is the watched player's:
health, purse, items, effects and abilities (`world.hud.seen_player()`), while `hud.update` still tells of the local one.
The sheet can be turned to any other player (`world.hud.sheet_player()`, see [Stats and item texts](#stats-and-item-texts); since API 1.30). Spectators are not counted as
players by the director. The `players` of `difficulty.compute`, and boss health and summons, count everyone
taking part in the run, dead ones included, but not late joiners who only watch; its `value` never falls
during a run unless a handler lowers it.

<!-- hooks:begin -->
| Event | Context |
| --- | --- |
| `revive.compute` | `world, player` (the reviver), `target, time, health` (both mutable): a tick of holding the key at a body; `time` is the seconds it takes as a whole, `health` the share the revived one gets |
| `xp.gain` | `world, player` (body reference), `amount` (mutable), `reason` ("kill", "give" or a mod's own): a hero is about to get experience, his part of a kill already (since API 1.29) |
| `level.gained` | `world, player` (body reference), `level` (the new one), `gained` (how many at once): a hero has reached a new level (since API 1.29) |
| `level.offer` | `world, player` (body reference), `level`, `items` (mutable: up to three item ids), `rarities` (mutable, since API 1.32: the rarity of each card in the same order, `white`, `green`, `epic`, `red`, or nothing for a card without one): a new level is about to offer these to choose from; an item of any kind may be put there (since API 1.29) |
| `ability.vary` | `world, player` (body reference), `item` (the inborn item or the variation he has), `root` (the inborn one), `pool` (the variations it may become) and mutable `to, cancel`: a shard of a dead star is about to offer another variation of an ability, or `variations.vary` to make it one; `cancel` leaves the ability out (since API 1.29) |
| `gold.share` | `world, amount` (mutable): gold from a kill or an object is about to be shared among the living; `team`: the team that earned it and alone is paid, "" everybody |
| `entity.spawned` | `world, entity`: an entity (world.entities.spawn) has appeared |
| `entity.hurt` | `world, entity, attacker, amount, type, tags`: an entity has taken damage |
| `entity.died` | `world, entity, attacker`: an entity's health ran out; it is removed after, unless a handler gives it health |
| `server.settings` | `max_players, friendly_fire, max_enemies` (all mutable): at the server's start and after every change by the host |
| `boss.choose` | `world, enemy, def_id, last` (the attack before) and mutable `scores` (attack id -> what it is worth now) and `targets` (attack id -> whom it is meant for: a peer id, or below 0 for another body): a boss is about to attack with the one that is worth most; erase one to forbid it, all of them and it waits (since API 1.31) |
| `boss.phase_started` | `world, enemy, def_id, phase, fight`: the "immune" time of a boss phase is over and it can be hurt again |
| `objective.done` | `world, id, objective`: an objective was marked done |
| `currency.gain` | `world, player, id, reason` and mutable `amount, cancel`: a player is being paid a mod's currency (world.currencies.add) |
| `object.pay` | `world, player, object, def_id, currency, price` and mutable `payers` ([{peer, amount}]), `cancel`: an object is being paid for; name others to share the price |
| `item.before_take` | `world, player` (body reference), `item, reason` ("give": world.give_item, "pickup": off the ground, "pass": from another player, "check": world.take_refusal) and mutable `count, cancel, why` (translation key the player is told when refused): a player is about to get copies of an item. Also asked only to see, so do not count here: use "items.changed" |
| `items.changed` | `world, player` (body reference), `item, before, after`: what a player has of an item changed, however: found, passed, dropped, taken, a new character |
| `item.passed` | `world, from, to, item, count`: one player handed items to another (world.pass_item) |
| `run.record` | `world, player, over` and mutable `record`: what a player's profile is about to be given; put what your mod keeps under `record.mods[your id]` |
| `damage.before` | `world, attacker, target, amount, type ("physical"/"magical"/"pure"), proc, tags, crits, cancel` |
| `damage.crit` | `world, attacker, target, amount` (before crits), `type, proc, tags` and mutable `chance` (of a crit: 1 is one for sure, 1.5 one and maybe a second), `mult, cancel` (no crit): an attack (`proc` above 0) is about to roll for a critical hit |
| `damage.apply` | as "damage.before", after evasion, armor and resistances: mutable `amount` is what barriers and health are about to take; `cancel` and nothing happens |
| `heal.before` | `world, target, source` (bodies; `source` may be `none`), `reason` ("heal", "regen": health coming back by itself, every tick, only while somebody listens; "lifesteal", or a mod's own) and mutable `amount, cancel`: a body is about to get health |
| `damage.after` | same, plus `killed`, `evaded`, `absorbed` (taken by barriers); `amount` is final, barriers' part included |
| `enemy.push` | `world, enemy (slot), attacker, dir, push, lift` (m/s, before the body's mass), `force` (0-2), `interrupt, tags, cancel`: a direct hit is about to push and interrupt an enemy; change or cancel it |
| `enemy.spawned` | `world, enemy (slot), def_id, items, elite` (id, empty for an ordinary one) |
| `enemy.mood` | `world, enemy` (slot), `was` (mood id, empty for none), `mood` (mutable id), `seconds` (mutable): a lone enemy takes up a mood (EnemyTactics) |
| `enemy.swarm` | `world, peer, count, lull` (mutable), `seconds` (mutable): the swarm round a player changes its mind: a wave of attack or a lull (also when it forms) |
| `enemy.flock` | `world, swarm` (id), `peer, count, horde` and mutable `decision` ("rush", "come", "surge", "circle", "scatter", "gather"), `seconds`: a swarm with one mind changes what it does (SwarmMind) |
| `enemy.killed` | `world, attacker, enemy, def_id, tags, position, elite` (id or empty) |
| `enemy.target` | `world, enemy (slot)` and mutable `target` (body reference, kind "none" for nobody): an enemy picks whom to go for, about five times a second, only while somebody listens |
| `ally.died` | `world, attacker, enemy (slot), def_id, position, owner` (body reference): an ally of the players fell; no gold, no kill, no `enemy.killed` |
| `player.joined` | `world, player, name, returning` (true: gets back what they left with): a player entered the match, its client is ready for `api.send_to_client(ctx.player.id, ...)` |
| `player.left` | `world, player, name, on_purpose` (false: the connection was lost): a player is about to go, its body is still there |
| `player.dying` | `world, player, attacker, hp, cancel`: a player has run out of health; cancel and he lives on with `hp` (1) |
| `player.died` | `world, player, attacker` |
| `player.swallowed` | `world, player, position` (where they were) and mutable `to, share`: a player has dropped into a level's void (Layout.abyss); they are put at `to`, and pay `share` of their full health (0.2), which never kills (since API 1.35) |
| `player.revived` | `world, player, by` (the reviver, may be `none`) |
| `player.killed` | `world, player, attacker` (the other player who brought them down, or whose ally did), `tags` (of the blow; `ally`: the slot), `effects` (id -> stacks they died with): after `player.died` (since API 1.18) |
| `player.place` | `world, player, reason` ("start": a run begins, "respawn", "level": the next level, "flight": aboard the ship between two planets, "joined": into a run under way) and mutable `position, yaw`: a player is about to appear (since API 1.18) |
| `player.spectating` | `world, player, reason` ("died", "joined": too late into the run, "rejoined": came back dead): the player starts to watch; not emitted when the death ends the run |
| `server.announce` | `world`, mutable `info` (`name`, `mode`, `difficulty` and the rest of the answer): a server is asked who it is, by somebody looking for servers |
| `chat.message` | `world` (null on a server without a match), `peer, name` and mutable `text, cancel`, `team` ("" to everybody, else heard by that team alone): a player says something; `phrase` is its id when it is a quick phrase (PhraseDef), else "" |
| `ping.place` | `world, player, ref` and mutable `kind, position, data, cancel`: a player is about to mark something (Pings) |
| `item.picked` | `world, player, item, count`: a player got a new item; one from a chest counts when it is taken off the ground |
| `ability.used` | `world, caster, ability` (id), `stacks`; after its `use`, aim: `world.ref_aim(caster)` |
| `action.pressed` | `world, player, action` (id): a player pressed a key of a `both` mod (`api.action`, not a `hold` one) |
| `difficulty.compute` | `world, time, players, value` |
| `director.rate` | `world, rate` |
| `director.wave` | `world, wave` (1: the first of this level), `credits` (mutable; 0: no wave): a wave of enemies begins, the director is about to get what it buys it with (SpawnWaves) |
| `server.load` | `level, spawn_scale, far, lod_every, flock` (all but `level` mutable): the server's ticks run over budget (or no longer do) and it changes how much it eases off (see LoadControl.LEVELS) |
| `director.spawn` | `world, enemy, elite, position, items, hp_mult, cancel`: `elite` is the chosen EliteDef id (empty: ordinary); change it to change the choice (the price is already paid), its items and health come on top of `items` and `hp_mult` |
| `level.fauna` | `world, planet` (its id, empty: the first), `stage` (0: the first of a run), `weights` (enemy id -> weight, mutable): who the director may buy on this level, made once for it (`api.fauna`, a planet's `fauna`) |
| `chest.roll` | `world, tier, player` (whom it is for; kind "none" when not known), `packs` and `rarities` (weights, mutable; the pack is drawn first), `item` (set to force) |
| `object.spawn` | `world, def_id, position, rng, cancel`: a map object is about to be placed; change `def_id` or `position`, drawing from `rng` |
| `object.use` | `world, player, id, def_id, position, cancel` and mutable `cost, gold, rarities, health` (share of health), `chance, item_chance`: a player uses a map object |
| `object.used` | same, plus `won` (false: a paid try that gave nothing) and `item` (the id it threw out, may be empty; whoever takes it fires `item.picked`); for a deferred object, when it is completed |
| `item.trigger` | `world, owner, item, trigger, stacks, cancel`: an item's behaviour is about to act (ItemDef.triggers); cancel to stop it |
| `object.choose` | `world, player, id, def_id, position, key` (mutable), `cancel`: a player has picked a row of a map object's panel of choices; a use that goes through fires `object.used` |
| `trade.offers` | `world, id, def_id, offers` (mutable): a terminal has drawn what it sells, `[item id, price at difficulty 1, buyer's name or empty]` each |
| `item.drop` | `world, player, item, cancel`: a player is about to drop one copy |
| `item.dropped` | `world, player, item, position` |
| `item.taken` | `world, player, item`: a dropped item was picked up (not `item.picked`, which is for new items) |
| `effect.apply` | `world, source, target, effect, duration, power, stacks, item` (the item behind it, may be empty), `cancel` |
| `effect.tick` | `world, target, effect, stacks, damage, cancel` (damage over time) |
| `effect.expire` | `world, target, effect`; not emitted when the body dies |
| `run.summary` | `world, won`, mutable `title` (a translation key instead of the won or lost one), `facts` (beside the time), `lines` (for the team), `players` (`name, peer_id` (0: left), `lines`): add to the end screen; a line is a text or translation key, or `[key, values...]` for `{0}`, `{1}` |
| `barrier.add` | `world, target, type ("physical"/"magical"/"any"), amount, duration, cancel` |
| `level.rules` | `rules, seed, stage, planet, data, mode`: the level's generation rules (see LevelGenerator.DEFAULT_RULES), change them before the level is built, going only by what is in here; emitted on the server and on every client, so the mod has to be `both` |
| `projectile.launch` | every projectile hook has `world, id` (-1: a thrown weapon), `projectile` (its type), `thrown, owner, by_player` (it hurts enemies), `data` (a dictionary of your own that stays with this projectile), `returning`; here also `position, velocity, damage, gravity, life, size` (1: as its type; all mutable), `cancel` |
| `projectile.fly` | every tick of the flight, before the projectile moves: `position, velocity, damage, gravity, life` (all mutable), `age, dt, stop` (set it to end the flight here); clients are not told, see `projectile.draw` |
| `projectile.hit` | at every contact, before the damage: `target` (body or `{kind: "none"}` for the ground), `position, velocity, normal, damage, splash, fly_on` (set it to go on with `velocity`: pierce or bounce), `cancel` (no damage) |
| `projectile.end` | the flight out is over, after the damage; also when a returning one is lost: `reason` ("hit", "expired", "stopped", "lost", "recalled": a thrown weapon called back in the air), `target, position, velocity, damage, comes_back` (mutable: turn back to the owner or vanish) |
| `projectile.back` | a returning projectile reached its owner: `position, damage` |
| `boss.activate` | `world, player, def_id, position, cancel, fight` (0), `group` (mutable): a player activated the boss point; change `def_id` to bring another boss, `group` to share its bar and finale with fights you call |
| `boss.spawned` | `world, enemy (slot), def_id, fight`: a boss is on the map (`fight` 0: the main one; else one called, or a mini-boss) |
| `boss.phase` | `world, enemy, def_id, phase` (1 = the first), `fight` and mutable `items` (what the phase gives), `tide` (where the phase calls the sea), `immune` (seconds nothing hurts it) and `attacks` (EnemyAttackDef ids that replace what its items give; null: those) |
| `boss.killed` | `world, enemy, def_id, fight` |
| `finale.start` | `world, finale` (the boss's, default `victory`; empty: nothing follows but the reward), `def_id, fight, cancel`: the boss fell, and with it all of its group; `victory` wins the run at once, `evacuation` brings the landing zone and the void fog; cancel to stage your own ending, and end the run yourself with `world.finish_run(true)` |
| `evacuation.hold` | `world, player, holding`: somebody took the boss point's place (rule `hold_radius`), or let go of it |
| `evacuation.view` | clients, every frame of an evacuation: `world, state` (`World.evacuation_state()`), `time_left, share` (0 to 1: how far the way off has gone, to 0.8 with the countdown, to 1 as the ship leaves); once more with share 0 when it is gone |
| `evacuation.start` | `world, position, rules` (mutable: the rules `evacuation_*` and what the boss changed): the boss is dead and the ship aims |
| `evacuation.open` | `world, position, radius`: the ship has locked on, the landing zone is open |
| `evacuation.leave` | `world, player, time` (mutable: seconds until departure), `cancel`: a player in the zone wants to leave, the void fog is about to come |
| `evacuation.vote` | `world, player, home`: on a journey, a player in the zone gave their vote to fly home (`home` true) or took it back |
| `evacuation.end` | `world, saved, lost` (peer ids of the living in the zone and outside): the countdown is over, those in the zone are gone; the ship burns the sector, then the run ends or, on a journey, goes on. `home` (mutable, a journey only): true ends the run as won, false flies to the next planet |
| `flight.start` | `world, planet` (the one that burns) and mutable `wanted` (the next level, as for `world.change_level`), `rules` (`jump_time`, `ready_time`: the rules `flight_*`), `cancel` (no flight: the next level follows at once): the ship has the players aboard (since API 1.19) |
| `flight.boards` | `world, players` (`name, peer_id`, mutable `lines`): what the walls of the ship say of each player; a line is one of `run.summary`'s (since API 1.19) |
| `flight.jump` | `world`, mutable `wanted`: the hatch of the ship opens, the next level is about to follow (since API 1.19) |
| `enemy.telegraph` | `world, enemy` (slot, -1 for none), `attack` (id), `telegraph` (mutable: what the players are shown and what will be hit), `cancel` |
| `enemy.guard` | `world, enemy` (the shield bearer's slot), `target` (slot), `attacker, reduction` (mutable), `cancel`: a shield weakens a hit (EnemyDef.guard) |
| `enemy.aura` | `world, enemy` (slot), `targets` (mutable: the slots it reaches), `cancel`: an aura pulses (EnemyDef.aura) |
| `warband.hero` | `world, player` (body reference), `character` and mutable `profile`: what the enemies know of a hero (`mods/core/warband/heroes.gd` names every key); asked once a hero (since API 1.31, before in the mod Warband) |
| `alarm.raise` | `world, alarm` (id), `squad` (mutable: enemy id -> how many come at once), `cancel`: the planet is about to raise an alarm (AlarmDef) |
| `camp.place` | `world, camp` (id, mutable), `position` (mutable), `cancel`: a camp is about to be put on a new level (CampDef) |
| `camp.call` | `world, id, camp`, `squad` (mutable: enemy id -> how many), `cancel`: a camp's core is about to call reinforcements |
| `camp.cleared` | `world, id, camp, position`: every guard and the core of a camp are dead, its cache is open |
| `alarm.raised` | `world, alarm` (id): the alarm is up, the director buys what it woke |
| `enemy.strike` | `world, enemy, attack, telegraph, cancel`: a telegraphed attack lands |
| `run.started` | `world, seed, resumed`: the first tick of a run, its players and map objects are there: drop what you kept of the last run and start your timers (`world.after`). `resumed`: a saved run goes on; give out nothing a run is given once, "run.load" follows |
| `run.save` | `world, data`: the run is being saved, as everybody has arrived on a planet: put what your mod keeps of the run into `data[api.id]`, plain values only (no objects, text keys) |
| `run.load` | `world, data`: a saved run goes on: take `data.get(api.id)` back. Numbers come back as floats. After "run.started" |
| `lobby.changed` | `world, mode, difficulty, options` ("mod.id" -> value, the mode's `options`), `players` (`peer, name, character, ready, host, team`): in the lobby, whenever one of these has changed (since API 1.18) |
| `run.tick` | `world, delta, time` (seconds of the run): 60 times a second while the run goes on, not while it is paused, over or in the lobby |
| `run.ending` | `world, won, cancel`, `winners` (peers, or null) and `team` (the winning one, or ""): the run is about to end; cancel and it goes on |
| `level.choose` | `world, reason, stage, seed, planet, mood, data, mode`: which level comes, for a run (`reason` "run": by default its first planet with a new seed) or after `world.change_level` ("next"); `stage`, `seed`, `planet`, `mood` ("": the seed picks) and `data` are mutable, the clients get them too |
| `run.migrate` | `world, mod, from, to, data, save`: a saved run made with an older version of `mod` is gone on with (its mod.json says `save_from`), before "run.load". `data` is what the mod kept in "run.save" under its id (mutable, plain values); `save` the whole save (mutable), to rename what its players hold |
| `level.changed` | `world, stage, seed, planet, data`: everybody has built the next level of the run and it goes on: the place for its enemies, timers, and reviving the dead |
| `planet.cleared` | `world, planet` (id, "" the first one), `stage` (0 the first): the players have got the better of a planet, once per level |
| `run.ended` | `world, won, time` (seconds), `winners` (peers, or null), `team` |
<!-- hooks:end -->

`proc > 0` marks a real attack (can crit and trigger on-hit items). Deal extra damage from item effects with
`Combat.deal(world, attacker, target, amount, type, 0.0)` so effects don't trigger each other forever.

### Client hooks

They run on each client (never on a server), for the visuals, sounds and interface of `client` and `both`
mods.

<!-- client-hooks:begin -->
| Event | Context |
| --- | --- |
| `menu.ready` | `menu, box` (the main menu's column of buttons: add your own, move or remove the game's, which are its children by name) |
| `menu.stage` | `menu, stage` (MenuStage), mutable `scene` (a Node3D of the mod's to stand behind the menu instead of the game's sky and pedestal), `hero` (false: without the hero) and `camera` (Transform3D or null): the main menu's background is built, anew each time the menu comes back (since API 1.18) |
| `hud.ready` | `world, hud` (a CanvasLayer: add your own Controls) |
| `lobby.ready` | `screen, box` (the column of the lobby's card of server mods: add your own) |
| `ui.theme` | `theme` (Godot's default theme, in the game's look): change styleboxes, fonts, sizes and icons of all controls; the type `InkPanel` with a stylebox `panel` replaces the slabs of ink. Emitted at start and when UiStyle changes |
| `hud.toast` | `world, hud, text, color, cancel`: a message is about to show at the top; change it or cancel it to show your own |
| `hud.pickup` | `world, hud, item` (ItemDef), `cancel`: the band about an item just picked up is about to show |
| `spectator.changed` | `world, panel, box, player` (the watched Player or null): the panel of a dead player appears or watches another; `box` stays between calls |
| `select.ready` | `screen, box` (the column of characters), `info` (the panel on the right): the character selection is built |
| `select.picked` | `screen, character` (CharacterDef), `box`: the panel on the right was filled anew for a character; add your own Controls to `box` |
| `pause.ready` | `menu, box` (the column of buttons of the in-game menu, Esc) |
| `settings.page` | `screen, box, buttons`: the settings page was filled, anew after "Defaults" or a preset; `buttons` stay between calls |
| `mods.page` | `screen, box, buttons`: the mods page was filled, anew after every change; `buttons` stay between calls |
| `mods.details` | `screen, info` (ModInfo), `box` (a column): a mod's details were opened on the mods page; add lines to `box` |
| `summary.shown` | `screen, summary` (RunStats.summary), `box` (lines for the team), `cards` (one per player, in the order of `summary.players`), `footer` (the buttons `Again`, `Lobby`, `Menu`): the end screen is filled; `box` and `cards` are anew every time, `footer` stays |
| `level.dressed` | `level, environment` (Environment), `sun` (DirectionalLight3D), `materials` (`{sky, terrain, water, border_fog}`, each replaceable): a level has been built |
| `telegraph.draw` | `world, id, attack` (EnemyAttackDef id), `shape, data, node, color, cancel`: the ground marks of an enemy's attack were made; recolour, hide with `cancel` or add to `node` |
| `minimap.marks` | `world, marks` (`{kind, position, color, size, inset, edge, icon}`), `enemies` (false: no dots or zones): every frame the map is drawn; add, change or remove marks |
| `nameplate.show` | `world, player, label` (Label3D), `text, color, visible`: every frame, before the text over a teammate's head |
| `pickup.show` | `world, item, node` (PickupView), `color, name, body, glow, light, particles, cancel`: an item appears on the ground; switch off any part |
| `player.dressed` | `world, player, local, character, visual, figure, skeleton, nameplate, worn` (false: no placeholders of items): a hero's body has been built |
| `client.event` | `world, kind, args, cancel`: an event from the server, see below; `cancel` skips the game's own effect |
| `vfx.play` | `id, parent, args, cancel`: an effect is about to be drawn (Fx); change `id` or `args` (position, color, size, duration, shine...), or cancel it |
| `client.run_started` | `world, joined` (true: this client just entered the match, maybe in the middle of a run; false: the next run of the same match): drop what you kept of the last run |
| `client.stats` | `world, lines`: the F3 overlay writes its text (twice a second); add lines of your own |
| `client.tick` | `world, delta`: every frame of a match, also while it is paused (`world.paused`; `delta` is 0 then) |
| `ambience.update` | `world, places` (name -> 0..1, see AmbienceDef.PLACES), `toll` (0..1, how much of the planet is spent), `fight` (0..1), `volume` (AmbienceDef id -> a factor, empty: fill it in), `planet, own, weather, difficulty`, all mutable: a few times a second, before the sound of the place is mixed |
| `ambient_life.update` | `world, places, toll` (as in ambience.update), `share` (LifeDef id -> a factor of its number, empty: fill it in), `planet, own, weather, difficulty`, all mutable: a few times a second, before the life round the player is counted out |
| `ambience.call` | `world, id` (AmbienceDef), `sound, position` (both mutable), `cancel`: a call is about to be heard from far away |
| `blow.felt` | `world, slot, ability` (AbilityDef or null), `force` (0 light, 1 normal, 2 heavy), `dir, crit, killed, melee, mine` (the watched player's own), `flinch` (how hard the body flinches), `hit_stop` (seconds), `throw` (of a killed one: how hard it is thrown): a blow is about to be felt; change the last three, 0 for none |
| `music.update` | `world` (null in the menu), `track, intensity` (0..1): both may be changed; every frame |
| `profile.recorded` | `profile` (a copy), `run` (the record just credited): the local profile changed at a run's end, on leaving one, or as something is earned in it |
| `profile.page` | `screen, box, profile` (a copy): the statistics page; add your own Controls to `box` |
| `achievement.earned` | `id`, `def` (AchievementDef): the player's profile has just earned an achievement |
| `achievements.page` | `screen, box, profile` (a copy): the achievements page; add your own Controls to `box` |
| `unlocks.changed` | nothing: what is open for this player, or for somebody in the match, is other than it was |
| `record.found` | `id`, `def` (RecordDef): a record of the journal has just been found |
| `journal.page` | `screen, tab` ("creatures", "places", "records"), `list, details`: a tab of the journal is filled; add your own Controls |
| `pad.rumble` | `kind` (`hurt`, `blow`, `quake`, `warning`, `roar`, or a mod's own), `weak, strong, seconds, cancel`: the gamepad is about to shake |
| `pad.aim_assist` | `player, target` (position), `scale` (of the turning), `pull` (yaw and pitch of this frame), `strength, cancel`: the help in aiming is about to turn the camera |
| `chat.line` | `line` (`kind`: `say`, `phrase`, `system`, `note` or `error`; `name, text, key, values`), mutable `cancel`: a line is about to show in this computer's chat |
| `ping.shown` | `world, mark` (the Pings entry), `cancel`: a mark of a player's (or the game's) arrived; cancel not to show it here |
| `hint.show` | `world, id, text, cancel`: a hint for a newcomer is about to show; change its `text` or cancel it |
| `caption.show` | `world, id, text, cancel`: a subtitle for a sound (SoundDef.subtitle) is about to show; change its `text` or cancel it |
| `sheet.tip` | `player, tip`: the character sheet (Tab) or the HUD (Alt) tells about what the cursor is on. Change `tip`: `title`, `color`, `level`, `icon` (a texture), `badge` (a text in the level's place), `kind` (the line under the title), `time` (`[seconds left, of how many]`), `about` (BBCode), `stats` (lines of numbers), `effects` (what it puts on enemies: `{title, color, icon, text}` each), `upgrades` (lines), `cost` (mana), `cooldown` (seconds), `lore`, `foot` |
| `items.page` | `screen, item` (its ItemDef), `known` (always true: the browser hides no item), `box`: the item browser shows an item; add your own Controls to `box` |
| `enemy.bars` | `world, bars`: every frame, before the health bars over enemies are drawn. Change, add or remove entries of `bars`: `key` (tells one bar from the others), `slots` (one enemy, or a crowd of ordinary ones of any types), `count, name, color, share` (0..1), `text` (on the bar), `effects` ([effect index, number] each), `position` (above the head), `wide` |
| `projectile.draw` | `world` (the client's), `projectile` (its type), `thrown, owner, data, returning, age, dt, position, velocity` (the last two mutable): every frame of a drawn flight, looks only; to show what `projectile.fly` does on the server, register the same handler for both in a `both` mod |
| `client.loading` | `world, screen, stage, planet, data, work_ms`: a level starts to load behind `screen` (LoadingScreen, a CanvasLayer): add your own Controls, or change its `caption` or `plan`. `work_ms` (mutable, 6): milliseconds of each frame the loading may work; more loads sooner and moves the screen less smoothly |
| `planet.title` | `world, planet` (id), `title, line, stage_line` (which stage of the journey, "" without one), `cancel`: a level begins and the name of its planet is about to show, with a line under it; change them, or cancel to show your own |
| `border.words` | `world, planet` (id), `text, cancel`: the player is lost in the fog past the border of the map and words are about to show; change them, or cancel to show none |
| `client.level_changed` | `world, stage, planet, data`: this client has built the next level (`world.level` is a new node): drop what you kept of the last one |
| `level.atmosphere` | `level, air, seed, stage, planet, mood, data`: the air and light of the level being built (`air`, mutable: LevelAtmosphere.DEFAULTS) |
| `weather.changed` | `world, weather, before` (WeatherDef ids), `seconds` (until the next one): another weather sets in |
| `weather.strike` | `world, position, seed, cancel`: lightning strikes (looks only; it is the same on every client, and the server can ask `world.level.weather.strikes(after, until)`) |
| `ground.mark` | `world, mark` (GroundMarkDef id), `position, size` (metres, zero: the mark's own), `yaw`, all mutable, `source` (`step`, `projectile`, `burst`, `attack`, `effect`, `beam`, `remains` or a mod's own), `cancel`: something leaves a mark on the ground; looks only |
| `camera.update` | `world, player` (the one the camera follows), `camera, distance, fov, delta`: every frame; `distance` (metres behind the shoulder, reached smoothly) and `fov` are mutable. Since API 1.18 also mutable `transform` (Transform3D or null: where the camera stands and looks, applied last), `hide_hero`, `aim` (Vector3 point or null), `aim_dir` (Vector3 or null), `aim_cursor` (aim at the ground under the cursor, or where a gamepad's right stick points), `aim_height` (metres above that ground), `move_yaw` (float or null: which way the movement keys call forward), and read-only `at` (the followed hero as drawn), `eye` (where it aims from), `yaw`, `pitch`, `pad`, `stick`, `placing` |
| `platform.draw` | `world, platform` (the Platforms entry), `node` (at the middle of the platform, moves with it), `cancel`: a moving platform appears; add your own meshes to `node` and set `cancel` to leave out the box or model |
| `solid.draw` | `world, solid` (the Solids entry), `node` (at the middle of the box, turned), `cancel`: a runtime solid appears; add your own meshes to `node` and set `cancel` to leave out the box or model |
| `solid.changed` | `world, solid, node, open, cancel`: a door has opened or closed; `cancel` leaves out the sinking or rising |
| `entity.view` | `world, entity` (the Entities entry), `node` (on its position, turned), `cancel`: an entity appears; add your own meshes to `node` and set `cancel` to leave out its view or model |
| `boss.changed` | `world, stage, def_id, phase, phases, fight` (0: the main one): a boss fight moved on, as this computer learns it |
| `currency.changed` | `world, player, id, amount, before`: what a player has of a mod's currency changed |
| `hud.update` | `world, player, vitals, abilities, items, effects, boss, bosses, hint, center, run_time, difficulty, threat`: every frame, what the HUD shows of the player, for a HUD of a mod's own; `boss` is the main fight's, else the nearest boss's, or {}, and `bosses` every boss being fought |
| `finale.look` | `part, look` (mutable): the looks of the finale as they are made, `sight` (the gun's sight: `OrbitalSight.LOOK`) or `fire` (the burning land: `Hellfire.LOOK`); change colours, pictures or the model in `look` |
| `flight.look` | `look` (mutable): the looks of the ship's hall and of the planet in its glass (`ShipBayView.LOOK`) as they are made; change colours, the model or the shader (since API 1.19; the hall is the round one, with a route in its gyroscope, since 1.26). `from`, `to` (since API 1.35): the planet that burns and the one flown to, `to` "" on the way home |
| `ending.hold` | `level` and mutable `at` (the middle of the row on the floor), `toward` (the way they face; what they hold runs that way, and up as far as it points up), `edge` (metres from them to the drop), `settle` (func(quiet), 0 as it starts, 1 once all is quiet, below 0 once the picture is gone): the picture of those who stayed to hold is set up (`EndingHold`; since API 1.35) |
<!-- client-hooks:end -->

`client.event` gets everything the server shows players, as `kind` and `args`. Events are sent unreliably
and may be lost, so use them for effects, not for game state.

| `kind` | `args` |
| --- | --- |
| `dmg` | position, amount, crits, attacker's peer id (0: not a player), enemy slot (-1: a player was hit), damage type or `"dot"`, peer id of the player hit (0: an enemy), then for a blow with weight its code (`Impact.force_of`, `Impact.ability_of`, flags `INTERRUPTED`, `LAUNCHED`, `MELEE`) |
| `evade` | position |
| `kill` | position of the enemy, enemy id, killer's peer id (0: not a player), its slot, its generation (tells it from others that had the slot); cancelled, the enemy just disappears |
| `died` | player name |
| `pickup` | peer id, item id |
| `shot` | peer id, from, to (every player's shots, the local player's too) |
| `pellets` | peer id, from, ends (a shotgun's shot) |
| `beam` | peer id, ability index, end: one pulse of a beam |
| `throw` | peer id, type index, position, velocity: a throwing weapon left the hand |
| `pierce` | peer id, position, direction (a thrown weapon hit a body and flies on) |
| `stick` | peer id, position, direction, body (`World.encode_ref`), whether it fell out of the air |
| `unthrow` | peer id, position: a throw was cancelled |
| `knife` | peer id |
| `msg` | peer id, text key |
| `gain` | currency id ("" gold), position, amount each got, peer ids: a container, a camp or a currency with a place has paid |
| `ability` | peer id, ability index, position |
| `vfx` | effect id, position, args (optional): a mod's own, see [Effects](#effects) |
| `arcs` | from, ends (lightning) |
| `chain` | points: ghost lightning running from each to the next |
| `grasp` | position, radius, seconds, middle: the giant ghost hand falls at the position and holds whom it caught within the radius of the middle |
| `seized` | position, points: the hand there drags in the enemies at these points (a part of them, if there are many) |
| `fx` | name, position |
| `proj` | id, type index, position, velocity, gravity, life, shooter (`World.encode_ref`): a projectile was fired |
| `phit` | id, position, splash radius, new velocity: it hit something and flies on or turns back |
| `pback` | id, position: it turned back to its shooter |
| `pend` | id, position, splash radius: it ended there |
| `pgone` | id: caught by its shooter, or lost on the way back |
| `burst` | position, radius, color (`explode`) |
| `efx` | effects of enemies: records, from slot, to slot (a range they replace), see `EnemyWorld.encode_effects`. The game sends what changed (`EnemyWorld.effect_changes`): an empty range, 0 and 0, and each record replaces its own slot; a record without effects clears it |
| `ehp` | full health of enemies: records, see `EnemyWorld.health_events` |

A `both` mod can send its own: `world.push_event(["my_mod_boom", position])` on the server reaches
`client.event` with `kind == "my_mod_boom"`.

```gdscript
extends ModBase
## A client mod: shows the team's kills and turns damage numbers off.

var _kills := 0
var _label: Label


func _mod_init() -> void:
	api.on("hud.ready", _on_hud_ready)
	api.on("client.event", _on_event)


func _on_hud_ready(ctx: Dictionary) -> void:
	_label = Label.new()
	_label.position = Vector2(24, 140)
	ctx.hud.add_child(_label)


func _on_event(ctx: Dictionary) -> void:
	match ctx.kind:
		"kill":
			_kills += 1
			if _label:
				_label.text = "Kills: %d" % _kills
		"dmg":
			ctx.cancel = true
```

The tables are generated from the `Hooks.declare(...)` calls (`src/shared/hook_list.gd`):
`godot --headless --path . --script res://tools/gen_hook_docs.gd`.

## Changing the interface

What is already on screen is changed without replacing scripts, in three places. Each is for `client` and `both` mods.

**Colours and fonts, the whole interface at once.** `api.ui_theme` takes `colors` and `fonts`, both optional:

```gdscript
api.ui_theme({
	"colors": {"bone": Color("#ffd9a0"), "mana": Color("#66aaff")},
	"fonts": {"display": "fonts/heading.ttf"},  # a file of the mod
})
```

| Colour | What it paints |
| --- | --- |
| `ink` | slabs, and text on a light slab |
| `bone` | text, icons, health |
| `spirit` | the accent: what is chosen, ready or in focus (the logo's yellow) |
| `blood` | danger |
| `gold`, `raised` | notices; fields, buttons and cards |
| `text`, `text_dim`, `dim`, `track`, `hp`, `hp_trail` | follow `bone` or `blood` unless set |
| `barrier`, `mana` | follow `spirit` when a mod sets it, else ghostly teal |

The fonts are `regular`, `semibold`, `bold` (running text) and `display` (headings, buttons, numbers). Of two mods
that set the same colour the later one wins.

**Shapes of the controls.** The hook `ui.theme` gets Godot's default theme with the game's look in it: change any
stylebox, font size or icon. A stylebox `panel` of the type `InkPanel` replaces the slabs of ink of the HUD.

**Parts of the HUD.** In `hud.ready`, `ctx.hud.part(name)` returns a `HudPart`:

- `hide()`, `show()`;
- `place(preset, offset)`: pins it elsewhere, `offset` pixels from that point of the screen;
- `replace(control)`: your Control stands in its place, sized by its `custom_minimum_size`; updating it is up to you
  (`client.tick`, `client.event`);
- `control`: the game's own Control, to restyle (`modulate`, theme overrides).

The game goes on updating a part that is hidden or replaced, and a replacement or a moved part is shown and dimmed
when the original would be (not while dead, under the sheet, without a boss). Parts don't depend on each other, so
mods that change different ones work together; of two that replace the same one the later wins.

| Name | |
| --- | --- |
| `vitals` | the block bottom left; inside it `health_number`, `health_max`, `health_bar`, `barrier`, `effects`, `mana`, `experience` |
| `abilities` | the ability bar bottom right; inside it `movement`, the slots of movement skills |
| `gold`, `items` | money and the item strip |
| `timer` | the block top right; inside it `difficulty` and `time` |
| `minimap`, `team` | the map; the other players |
| `boss_bar`, `evacuation_bar`, `flight_bar`, `elite_tag`, `enemy_bars` | the boss's health; the way off the planet; the flight to the next one; the aimed elite's name; bars over enemies |
| `crosshair`, `charge`, `hit_marker`, `damage_indicator` | the crosshair's lines, the charge round it, the mark of a hit, the side a hit came from |
| `danger_vignette` | the red edges of the screen while the health is low or a heavy hit lands |
| `pickup`, `toasts`, `hint`, `center` | the picked up item's band; messages on top; the interact prompt; big messages |
| `spectator` | the panel of a dead player |
| `first_hints` | the newcomer's hint at the bottom |
| `pings` | the signs of the marks over the world and at the screen's edge |
| `captions` | the subtitles of sounds |

`hud.toast` and `hud.pickup` let a mod show messages and picked up items its own way (`ctx.cancel`).

```gdscript
extends ModBase
## A plain health bar at the top of the screen instead of the game's, and no minimap.

var _bar := ProgressBar.new()


func _mod_init() -> void:
	api.on("hud.ready", _on_hud_ready)
	api.on("client.tick", _on_tick)


func _on_hud_ready(ctx: Dictionary) -> void:
	_bar = ProgressBar.new()
	_bar.custom_minimum_size = Vector2(320, 18)
	ctx.hud.part("health_bar").replace(_bar)
	ctx.hud.part("health_bar").place(Control.PRESET_CENTER_TOP, Vector2(0, 8))
	ctx.hud.part("minimap").hide()


func _on_tick(ctx: Dictionary) -> void:
	var p: Player = ctx.world.local_player
	if p and is_instance_valid(_bar):
		_bar.max_value = p.stats["max_health"]
		_bar.value = p.hp
```

**Screens** have their own hooks, each with the boxes to add to: `menu.ready`, `lobby.ready`, `select.ready` and
`select.picked`, `pause.ready`, `settings.page`, `mods.page`, `profile.page`, `items.page`, `summary.shown`,
`spectator.changed`, `client.loading`. Buttons can be found by name, to hide or restyle them:
`ctx.box.get_node("Quit").hide()`. The main menu has `Play`, `Connect`, `Items`, `Stats`, `Mods`, `Settings`, `Quit`;
the in-game menu `Resume`, `Items`, `Settings`, `Leave`; the lobby (`ctx.screen.find_child(name, true, false)`) `Leave`,
`Settings`, `Character`, `Ready`; the end screen's `footer` `Again`, `Lobby`, `Menu`.

## State and timers of a mod

A mod's script lives as long as the game, a run does not, and several runs may follow each other. Reset what
belongs to a run in `run.started` (server) or `client.run_started` (client). A new run also drops everything
scheduled with `world.after`, so start repeating timers there again:

```gdscript
var _kills: Dictionary = {}

func _mod_init() -> void:
	api.on("run.started", func(ctx: Dictionary) -> void:
		_kills.clear()
		_rain(ctx.world))

func _rain(world: World) -> void:
	world.push_event(["my_mod_rain"])
	world.after(30.0, _rain.bind(world))  # every 30 s of match time
```

`run.tick` runs 60 times a second: keep it cheap, and prefer a timer for anything rarer.

**Timers** (since API 1.18) work on server and clients, and you do not start them again for each run:

```gdscript
func _mod_init() -> void:
	api.on("run.started", func(ctx: Dictionary) -> void:
		api.after(30.0, func() -> void: ctx.world.push_event(["my_mod_rain"]), true))  # every 30 s
```

`api.after(seconds, func, repeat := false)` calls `func()` by the run's clock, which stands still in a pause and while
a level loads. It returns a `ModTimer`: `cancel()`, `is_active()`. A timer goes with the run's end, with leaving the
match, when your mod is reloaded and with the object the function belongs to; a level change keeps it. One made outside
a match (in `_mod_init`) counts from the next one, once. A repeating one is called at most once a tick. `world.after`
works as before, on the server.

### Keeping it with a saved run

A run is saved as everybody arrives on a planet, and may be gone on with after the game was closed. Put what your mod
keeps of the run into `run.save` and take it back in `run.load` (since API 1.16):

```gdscript
func _mod_init() -> void:
	api.on("run.save", func(ctx: Dictionary) -> void:
		ctx.data[api.id] = {"kills": _kills})
	api.on("run.load", func(ctx: Dictionary) -> void:
		var kept: Dictionary = ctx.data.get(api.id, {})
		var kills: Dictionary = kept.get("kills", {})
		for name: String in kills:
			_kills[name] = int(kills[name]))
```

Plain values only: nothing, yes or no, numbers, text, arrays and dictionaries with text keys. Hand over anything else
and nothing of your mod is saved (the log says so). The file is JSON: numbers come back as floats, a whole number
too, and the file may have been edited by hand, so check what you read. Keep players by name, not by peer id.

Going on, `run.started` comes first, with `resumed` true: reset and start your timers as ever, but give out nothing
a run is given once, the players have it already. `run.load` follows. A rule or dial your mod turned during the run
(`world.set_rule`, `world.set_dial`) is turned again there.

The save names the mods of the server with their versions, and is refused with other mods, and with another version of
one unless that mod says how far back it reaches (since API 1.18): `"save_from": "1.2"` in `mod.json` takes saves of
versions 1.2 up to its own. Raise your `version` when what you keep changes its shape, and bring old saves up to date in
`run.migrate`, which runs before anything of the save is used:

```gdscript
func _mod_init() -> void:
	api.on("run.migrate", func(ctx: Dictionary) -> void:
		if ctx.mod != api.id:
			return  # it is asked once for each mod that changed
		if ctx.from.begins_with("1.") and ctx.data.has("kills"):
			ctx.data["score"] = ctx.data.kills  # ctx.data: what 1.x kept in "run.save"
			ctx.data.erase("kills")
		for player: Dictionary in ctx.save.players.values():
			if player.items.has("old_id"):  # renamed an item
				player.items["new_id"] = player.items.old_id
				player.items.erase("old_id"))
```

`ctx`: `world, mod, from, to` (versions), `data` (plain values, what `run.load` will get) and `save`, the whole saved
run. What a newer version no longer has is left out of the players' belongings, as is removed content.

## Kept on the server

Since API 1.18: a dictionary of each mod that stays between runs and restarts of the server, for a leaderboard, progress
across runs or a hub.

```gdscript
func _mod_init() -> void:
	api.on("run.ended", func(ctx: Dictionary) -> void:
		var data := api.server_data()
		data["runs"] = int(data.get("runs", 0)) + 1
		api.set_server_data(data))
```

It is one JSON file a mod, `user://server_data/<mod id>.json` (`--server-data=folder` for another place; a dedicated and
a local server of one computer share the default). Server only. Plain values with text keys, at most 1 MiB, numbers come
back as floats; `set_server_data` returns false and keeps the old file if it may not be written. It is written beside and
renamed over, and a file that cannot be read is renamed to `….broken-<time>`, reported and left to you. Keep what you use
often in a variable: each call of `server_data` reads the file.

## Synced state

Since API 1.18: a dictionary the server writes and every client reads, shared or one per player, instead of sending it
again by hand when somebody joins. Declare it in `_mod_init` of a `both` mod:

```gdscript
var _score: SyncedState

func _mod_init() -> void:
	_score = api.synced("score", {"goal": 100, "team": 0})
	_score.changed.connect(func(key: String, value: Variant, player: int) -> void:
		print(key, " is now ", value))  # server and clients
	api.on("enemy.killed", func(ctx: Dictionary) -> void:
		if ctx.attacker.kind == "player":
			var peer: int = ctx.attacker.id
			_score.set_value("kills", _score.value("kills", 0, peer) + 1, peer)
			_score.set_value("team", _score.value("team") + 1))
```

`value(key, fallback, player := 0)`, `values(player := 0)`, `players()` read; the server writes with `set_value(key,
value, player := 0)`, `erase(key, player)` and `clear(player)`. `player` is a peer id, 0 the shared table. What changed
goes out once a tick; who joins, and everybody after a level change, gets all of it; `changed` says `null` for a key
that is gone. A player's table goes when the player leaves (keep by name what has to last). The state lives as long as
the server's process, not one run: reset it in `run.started`. A client forgets it on leaving the match and has only the
defaults until it is told. A value may take 8 KiB, a state 64 KiB and 1024 keys, a mod 32 states; `set_value` returns
false beyond that. Values are copies: change one and set it again.

## Messages between server and clients

`world.push_event` is for effects: it goes from the server to everybody and may be lost. Game state of your mod and
requests of its players go as messages, which always arrive, in the order they were sent. Both ends are your mod,
so it has to be `both`:

```gdscript
func _mod_init() -> void:
	api.receive_on_server("buy", _on_buy)
	api.receive_on_client("points", func(ctx: Dictionary) -> void: _show_points(int(ctx.data)))
	api.on("player.joined", func(ctx: Dictionary) -> void:
		api.send_to_client(ctx.player.id, "points", _points.get(ctx.player.id, 0)))

func _on_button() -> void:  # client
	api.send_to_server("buy", {"item": "leg_servos"})

func _on_buy(ctx: Dictionary) -> void:  # server; ctx.player is the sender's body reference
	if ctx.world == null or typeof(ctx.data) != TYPE_DICTIONARY or not ctx.data.get("item") in PRICES:
		return
	# ... check the price, then ctx.world.give_item(ctx.world.players[ctx.player.id], ctx.data.item)
	api.send_to_all("points", _points.get(ctx.player.id, 0))
```

| Call | Runs on | |
| --- | --- | --- |
| `api.send_to_server(name, data)` | client | false if it could not be sent |
| `api.send_to_client(peer, name, data)` | server | to one player, also in the lobby |
| `api.send_to_all(name, data)` | server | to everybody in the match; those who join later need it again (`player.joined`) |
| `api.receive_on_server(name, handler)` | server | `ctx`: `world, player, data` |
| `api.receive_on_client(name, handler)` | client | `ctx`: `world` (null in the lobby), `data` |

`data` is any value without objects, up to 16 KiB; a client may send 60 messages a second. A player can change what
their game sends, so the server's handler has to check the type of `data` and whether the player may do this: that the
sender is alive and in the match (`ctx.world.players.has(ctx.player.id)`), has the money, is near enough.

## Console commands

`api.command` adds a command to the game's console (since API 1.4). One with the id of the game's own replaces it.

```gdscript
api.command({
	"id": "rain", "args": "item:item count:int=5 player:player=me",
	"run": func(ctx: Dictionary) -> Variant:
		for player: Player in ctx.args.player:
			ctx.world.give_item(player, ctx.args.item, ctx.args.count)
		return "%s x%d" % [ctx.args.item, ctx.args.count]})
# lang/ru.json: "COMMAND_RAIN": "дождь из предметов"
```

| Field | |
|---|---|
| `id` | What is typed |
| `args` | Arguments separated by spaces, each `name:kind`; `=value` gives a default, `name?:kind` may be left out and is null then |
| `side` | `server` (default): runs on the server, only for those who may command it. `client`: in the player's own game |
| `host_only` | true: refused to everybody but the host, also on a server with `--cheats` |
| `desc_key` | Its description for `help`, `COMMAND_<ID>` by default |
| `run` | `func(ctx)`, `ctx`: `world, player, peer, args, console`. Returns the answer: a String, `[translation key, values...]`, null for none, or `Commands.error(key, values...)` for a refusal |

| Kind of argument | What `ctx.args` gets |
|---|---|
| `word`, `text` | String; `text` takes the rest of the line |
| `int`, `float` | A number |
| `amount` | String: a number, `+N`, `-N` or `full`; `Commands.amount(text, now, full)` works it out |
| `toggle` | bool, null when left out |
| `player` | Array of players: `me`, `all` or the beginning of a name |
| `target` | Array of body references: as `player`, or `enemies`, `aim` |
| `a\|b\|c` | One of these words |
| `item`, `enemy`, `elite`, `effect`, `stat` and the other kinds of `list` | An id of that kind |

## The intro

Before a player's first run the menu plays a short opening over its stage (mods replace it since API 1.11): a few lines, about 15 seconds, skipped by any
key or button. It plays on that computer only, before anything is connected. The menu's "intro" button shows it again,
the setting `intro` turns the automatic showing off, `--intro` forces it. A client or both-side mod replaces it:

```gdscript
# [translation key, seconds on screen]; an empty list removes the opening's words.
api.intro({"lines": [["MYMOD_INTRO_1", 4.0], ["MYMOD_INTRO_2", 5.0]]})

# Or draw your own: `build` gets the IntroScreen, a full-screen Control that ends itself after `length` seconds.
api.intro({"length": 12.0, "build": func(screen: IntroScreen) -> void:
    var picture := TextureRect.new()
    picture.texture = ModFiles.texture(api.mod.dir.path_join("intro.png"))
    screen.add_child(picture)})
```

No opening lasts longer than 20 seconds. `screen.time` is how far it is, `screen.finish()` ends it.

## The endings

Since API 1.22. Between the end of a run and its table of results each player sees a short ending: a few lines over a
picture, skipped by any key or button, for that player only. The chapter's own end (since API 1.35) is told with
priority 10. Besides it the game has `home` (a won journey: the party aboard
the ship, the burned planet going dark in the window) and `lost` (the camera rises over the last to fall, after a few
seconds beside those whose death is worth a look, while the enemies walk off). Nothing waits for it: records, statistics and the vote for the next run start as the run ends. One
who joins after the end gets the results at once.

An ending is data, like the intro. A client or both-side mod adds one, or replaces the game's by giving its id:

```gdscript
api.ending({"id": "home_alone", "won": true, "priority": 1,
    "when": {"journey": true, "players_max": 1},
    "picture": "ship",  # "ship", "world", "hold" or "" for none of the game's
    "lines": [["MYMOD_END_1", 4.0], ["MYMOD_END_2", 4.0]]})
```

Of the endings for that outcome whose `when` holds, the one with the highest `priority` is shown, the later registered
of two equals. None: the results come at once.

`when` is a `func(facts) -> bool` or a table, all of which has to hold:

| Key | Holds when |
|---|---|
| `journey`, `teams` | the run was a journey; it was teams against each other |
| `mode`, `planet` | the id of the mode; of the planet the run ended on (`""`: the first) |
| `burned` | that planet was burned on the way |
| `planets_min`, `planets_max` | so many planets were cleared |
| `lost_min`, `lost_max` | so many of the party did not come back |
| `held_min`, `held_max` | since API 1.35: so many stayed to hold the boss point (they are not among the lost) |
| `players_min`, `players_max` | so many set out |
| `time_min`, `time_max` | the run took so many seconds |

`lines` are `[translation key, seconds, when?]`. A group `[line, line, ...]` in their place says the first of its lines
whose `when` holds, so that one ending speaks of many runs:

```gdscript
"lines": [
    [["MYMOD_CITY", 4.0, {"burned": "native_city"}], ["MYMOD_ELSE", 4.0]],
    ["MYMOD_NAMES", 4.0, {"lost_min": 1}],  # "{names} stayed."
]
```

A line's words may hold `{names}` (who did not come back), `{held}` (who stayed to hold, since API 1.35), `{planets}`
and `{minutes}`.

`"picture"` may also be `"hold"` (since API 1.35): the place as it was left, with those who stayed to hold it (the class
`EndingHold`), shown after the screen has gone dark. An ending of `"ship"` or `"hold"` may take up to 30 s.

`build` is a `func(screen: EndingScreen)` that draws on the screen over the picture, or all of it with `"picture": ""`.
`length` sets the seconds; no ending lasts longer than 30. `screen.facts` are the facts above, `screen.time` how far
it is, `screen.finish()` ends it.

Since API 1.35 the picture of those who stayed behind (`EndingHold`, a row of heroes) is placed by the client hook `ending.hold`: `level`, and, mutable, `at` (the middle of the row, on the floor),
`toward` (the way they face; what they hold runs that way, and up as far as it points up), `edge` (metres from them to the drop) and `settle`, a `func(quiet: float)` called every
frame with 0 as the picture starts, 1 once all is quiet and a value below 0 once the picture is gone.

The game's endings are changed and removed like other content:
`api.patch("ending", "lost", func(def): def.lines = [["MYMOD_LOST", 3.0]])`, `api.remove("ending", "home")`.

## Gamepad

A mod needs no code to work with a gamepad.

- **Buttons.** An ability (`api.ability`) and an action (`api.action`) may name their default button in `pad`: `a`,
  `b`, `x`, `y`, `lb`, `rb`, `lt`, `rt`, `l3`, `r3`, `view`, `dpad_up`, `dpad_down`, `dpad_left`, `dpad_right`.
  Without it an ability goes by what it is (`bind` `mouse_left`: `rt`; `mouse_right`: `lt`; `movement`: `rb`;
  `special`: `y`). The triggers are shared, as the mouse buttons are; a button that is taken gives way to another
  free one, and what is left without one is on the **wheel** (held with `lb`), so there is no limit on abilities.
  The player moves them about in the settings or on the wheel itself.
- **Menus.** Buttons, sliders, lists, switches and text fields a mod adds to a page are reached with the d-pad like
  the game's. A `Control` that shows something only under the mouse gets `focus_mode = Control.FOCUS_ALL` and a
  `tooltip_text`, or the meta `"pad_tip"` (`func() -> Dictionary`, a `HoverTip`). A full-screen page of a mod's
  own joins the group `"focus_screen"` (a `Modal` is in it already); it may have `pad_back()`, `pad_tab(step)`
  (LB and RB), `pad_focus() -> Control`, `pad_look(stick, zoom, delta)` and `pad_reset()`.
- **Hints.** Name a key with `Binds.hint(action)` (abilities: `AbilityBinds.key_text(id)`), not with a fixed
  letter: it gives the key or the pad's button, whichever the player used last. `Gamepad.active` says which.
- **Rumble and aim.** The client hooks `pad.rumble` and `pad.aim_assist` (see "Client hooks") change or cancel
  them. A client mod shakes the pad with `Rumble.play(kind, scale)` and adds kinds to `Rumble.kinds`
(`[weak, strong, seconds]`); the player's switch and strength hold for them too.

## Hints for a newcomer

`api.hint` adds a short hint at the bottom of the screen: it shows the first time it is needed, one at a time,
goes once the thing was done, and is not shown to that player again (the local profile keeps the id). The player
can turn hints off in the settings. The game's own are `move`, `abilities`, `chest`, `sheet` and `boss`
(`mods/core/hints.gd`); a mod replaces one by adding a hint with its id.

```gdscript
api.hint({
	"id": "mymod_shrine",  # kept in the profile: give it your mod's name
	"order": 60,           # asked for first when several are due (the game's: 10 to 50)
	"text_key": "HINT_MYMOD_SHRINE",  # "%s — помолиться"
	"actions": ["interact"],          # their keys or gamepad buttons fill the "%s"
	"when": func(world: World, p: Player, state: Dictionary) -> bool: return near_shrine(world, p),
	"done": func(world: World, p: Player, state: Dictionary) -> bool: return p.effects.has("mymod_blessed"),
})
```

`text` (`func(world, p) -> String`) instead of `text_key` words it anew every frame. `state` is the hint's own
dictionary through a match. The hook `hint.show` changes or cancels any hint. For the conditions there are
`FirstHints.enemy_near(world, p, metres)`, `boss_waiting(world)`, `boss_woken(world)` and `boss_distance(world, p)`.

## Settings of your own

A mod declares a setting in one call (since API 1.16); it is listed on the settings page under the mod's name, kept
with the player's settings and reached by gamepad like the game's own.

```gdscript
func _mod_init() -> void:
	api.setting({"id": "shout", "type": "switch", "default": true})
	api.setting({"id": "hold_time", "type": "number", "default": 20.0, "min": 5.0, "max": 60.0, "step": 5.0,
		"server": true})
	api.setting({"id": "style", "type": "choice", "choices": ["calm", "wild"]})
	api.setting({"id": "call", "type": "key", "bind": "K", "pad": "dpad_up"})

# anywhere later
if api.setting_value("shout") and Input.is_action_just_pressed(api.setting_value("call")):
```

| Field | Meaning |
| --- | --- |
| `type` | `switch` (bool), `number` (float), `choice` (one of `choices`), `key` (a rebindable key; its value is the input action's name) |
| `server` | The server's: the host's value counts for everybody and reaches the server as they join or change it. A dedicated server takes it from `"mod_settings": {"my_mod": {"hold_time": 30}}` in its config, or `--mod-setting=my_mod.hold_time=30` |
| `changed` | `func(value)`, when what counts changes |
| `shared` | A key the server has to know is down, like `"shared"` of `api.action` (a `both` mod) |

The texts are `SETTING_<MOD>_<ID>`, for a choice `SETTING_<MOD>_<ID>_<CHOICE>` too, and `SETTING_<MOD>_<ID>_DESC` as an
optional tooltip.

## Player settings

Client code can follow the player's settings in `Settings.values`: `damage_numbers`, `hit_marker`,
`hit_flash` and `camera_shake` are booleans, `camera_kick`, `hit_stop`, `thrown_bodies` and `effects_intensity` go from 0 to 1 (skip a decorative effect when
`randf() >= intensity`). Play sounds through `Sfx` (see Sounds): they go to the `SFX` or `Music` bus, so the
volume sliders reach them.

Graphics settings (`grass_density`, `scatter_density`, `detail_distance`, `far_scenery`, `bloom`, ...) apply to a
mod's scatter and vista models as to the core ones; nothing to do in the mod. A mod that draws its own
particles can scale their number with `Graphics.particles(count)`. A mod's own decorative effect can join the
thinning of crowded fights with `EffectLoad.roll([position], Settings.values.effects_intensity)` (true: show
it) and `EffectLoad.shine([position])` (0.5 to 1); effects near the watched player always pass. Never use them
for a danger warning. A shader that reads the depth or screen texture must also work in the Mobile renderer
(no normal and roughness texture there).

Abilities need nothing: each one is listed on the settings page, with its key, once the player has met it.

## Accessibility

The player sets the size of the interface and of texts, a colour-blind palette, the danger colour, subtitles,
"fewer flashes and motion", hold or switch for held buttons, the crosshair and outlines (the section
"Доступность" of the settings). Most of it reaches a mod by itself: its controls scale with the interface, its
theme font sizes and `Label3D`s with the text, its items take rarity colours and shapes, its items on the ground and
enemies get the outlines. What a mod still does (since API 1.16):

```gdscript
# A sound that tells something: a subtitle, with its direction, for who can't hear it.
api.sound({"id": "my_horn", "files": ["sounds/horn.wav"], "max_distance": 120.0, "subtitle": "MY_HORN_HEARD"})

# A rarity: a shape that tells it apart without colour, and other colours for colour blindness.
api.rarity({"id": "cyan", "color": Color(0.3, 0.9, 0.95), "weight": 1.0, "mark": "hexagon",
	"blind_colors": {"protan": Color("#60e0ff"), "deutan": Color("#60e0ff"), "tritan": Color("#40d0c0")}})

# A preset of settings, listed with the game's (in the settings and at the first start). The same id replaces one.
api.access_preset({"id": "my_preset", "name_key": "MY_PRESET", "values": {"subtitles": true, "text_scale": 1.3}})
```

- `mark`: `circle`, `triangle`, `diamond`, `star`, `square` (default), `hexagon` or `cross`.
- Colour that carries meaning needs a second sign: a word, a shape or an icon. `Access.draw_mark(canvas_item, at,
  radius, shape, color)` draws one, `Access.marks()` says whether the player wants them.
- `Access.danger(normal)` is the colour of danger now (`Palette.DANGER` and the theme's `blood` follow it),
  `Access.color(normal, blind_colors)` picks a colour for the player's sight, `Access.player_color(i)` one of eight
  players' colours that stay apart.
- Multiply the energy of a sudden light by `Access.flash()`; follow `Settings.values.distortions` for a screen
  effect that bends the picture, `menu_motion` for motion in menus, `camera_shake` for shakes.
- Text drawn by hand takes `TextScale.px(size)` for its font size.
- A held button of the mod's own reads `HeldInput.down(action, toggles)`, so it can be switched by a press.
- The hook `caption.show` `{world, id, text, cancel}` changes or stops a subtitle.
