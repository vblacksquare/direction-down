# Your first mod

From nothing to a packed mod with an item, an enemy, a hook, a setting and a patch. You need the installed game (since
API 1.18) and a text editor; Godot 4.8 is optional and gives completion. The full reference is
[modding.md](modding.md).

`<game>` below is the game's program: `direction-down.exe`, `./direction-down.x86_64`, or on macOS
`"Direction Down.app/Contents/MacOS/Direction Down"`.

## 1. Make the folder

```bash
<game> --headless -- --new-mod=my_mod --out=my_mod
```

`my_mod/` now holds `mod.json`, `main.gd`, the texts in `lang/`, a `README.md`, a release workflow for GitHub and the API
stubs. Open the folder as a project in Godot 4.8 if you like: the editor completes `api.` and shows the docs.

Check it and play it as it is:

```bash
<game> --headless -- --check-mod=my_mod      # "my_mod: no problems"
<game> -- --mod-dev=my_mod                   # play it straight from the folder
```

Under `--mod-dev`, open the console with `` ` `` and type `reload` after a change.

## 2. Say what is in it

`mod.json`. `side` is `both`: the server and every player run the mod. `patches` is for step 6, `tags` for step 10.

<!-- file: mod.json -->
```json
{
	"id": "my_mod",
	"name": "My Mod",
	"version": "1.0.0",
	"author": "you",
	"description": {"ru": "Призраки и пиявка", "en": "Wisps and a leech"},
	"api": "1.18",
	"side": "both",
	"tags": ["item", "enemy", "heal"],
	"entry": "main.gd",
	"languages": ["ru", "en"],
	"patches": {"res://src/server/combat.gd": "patches/combat.gd"}
}
```

## 3. An item and an enemy

Everything is registered in `_mod_init()` of `main.gd`. The item heals its owner when they kill; the enemy is bought by
the game's director from the first minute. Ids start with your mod's id, so that they clash with nobody's.

<!-- file: main.gd -->
```gdscript
extends ModBase
## A leech that heals on kills, a wisp that leaves health behind, and half the friendly fire.

const ITEM := "my_mod_leech"
const ENEMY := "my_mod_wisp"


func _mod_init() -> void:
	# Step 5: a number the host sets on the settings page.
	api.setting({"id": "wisp_heal", "type": "number", "default": 25.0, "min": 0.0, "max": 100.0, "step": 5.0,
		"server": true})
	# Step 3: the item and the enemy.
	api.item({"id": ITEM, "pack": "base", "rarity": "green", "values": {"heal": [3.0, 3.0]}, "enemy_allowed": false,
		"triggers": {"kill": func(t: ItemTriggers.Trigger) -> void: t.heal(t.value("heal"))}})
	api.enemy({"id": ENEMY, "health": 60.0, "speed": 6.5, "damage": 7.0, "attack_range": 1.8, "attack_cooldown": 1.2,
		"radius": 0.5, "height": 1.4, "cost": 14.0, "gold": 6.0, "weight": 0.6, "min_difficulty": 1.0,
		"color": Color(0.4, 0.8, 1.0)})
	# Step 4: a hook.
	api.on("enemy.killed", _on_enemy_killed)


## "enemy.killed" is raised on the server: whoever killed a wisp is healed.
func _on_enemy_killed(ctx: Dictionary) -> void:
	if ctx.def_id != ENEMY or ctx.attacker.get("kind") != "player":
		return
	var world: World = ctx.world
	world.ref_heal(ctx.attacker, api.setting_value("wisp_heal"))
```

The texts, in a file for each of the game's languages. The name is shown to players; `{heal}` is the item's number for
the copies they have. The game shows Russian when the player's language has no text, so one file is enough to begin with
(name only that one in `languages` then).

<!-- file: lang/ru.json -->
```json
{
	"ITEM_MY_MOD_LEECH_NAME": "Пиявка",
	"ITEM_MY_MOD_LEECH_DESC": "Убийство возвращает {heal} здоровья.",
	"ITEM_MY_MOD_LEECH_LORE": "Она тоже хочет жить.",
	"ENEMY_MY_MOD_WISP": "Блуждающий огонь",
	"SETTING_MY_MOD_WISP_HEAL": "Здоровье за блуждающий огонь"
}
```

<!-- file: lang/en.json -->
```json
{
	"ITEM_MY_MOD_LEECH_NAME": "Leech",
	"ITEM_MY_MOD_LEECH_DESC": "A kill gives back {heal} health.",
	"ITEM_MY_MOD_LEECH_LORE": "It wants to live as well.",
	"ENEMY_MY_MOD_WISP": "Will-o'-the-wisp",
	"SETTING_MY_MOD_WISP_HEAL": "Health for a will-o'-the-wisp"
}
```

The template's `my_mod_plating` item is gone with its `main.gd`: keep its texts in `lang/` only if you keep it.

## 4. The hook

`api.on(event, handler)` calls you when something happens; the handler gets one dictionary. Every event and what it
carries is in [the list of hooks](modding.md#hooks). Change the state of the match only on the server: `enemy.killed`
is raised there.

## 5. The setting

`api.setting` puts a number, a switch, a choice or a key on the settings page under your mod's name
([Settings of your own](modding.md#settings-of-your-own)). `"server": true` means the host's value counts for everybody.
Read it with `api.setting_value("wisp_heal")`.

## 6. A patch

No hook for what you want? Run code with one method of the game. This one halves the damage players do to each other,
by changing what `Combat.deal` is given ([Patching methods](modding.md#patching-methods)):

<!-- file: patches/combat.gd -->
```gdscript
extends RefCounted
## Combat.deal(world, attacker, target, amount, dtype, proc, tags): args holds these in order.


func before_deal(_self, args: Array) -> void:
	if args[1].get("kind") == "player" and args[2].get("kind") == "player":
		args[3] *= 0.5
```

## 7. Check and try

```bash
<game> --headless -- --check-mod=my_mod
<game> -- --mod-dev=my_mod
```

In a match of your own, type in the console: `give my_mod_leech`, then `spawn my_mod_wisp 3`, and kill them. A patch
changes only after the game is restarted; everything else after `reload`.

No need to play every change yourself. A server and a client that plays by itself need no window, and script errors go
to their output; run each in a terminal of its own:

```bash
<game> --headless -- --server --mod-dev=my_mod --no-lobby --invulnerable
<game> --headless -- --connect=127.0.0.1 --bot --name=A --mod-dev=my_mod --quit-after-sec=60
```

## 8. When it breaks, and what it costs

- A script that does not compile: the game starts without your mod and names the file and line, in the log and under
  the mod on the "Моды" page.
- An error while it runs: reported once, with your file and line; `mods` in the console counts them.
- An endless loop or a crash while the game starts: the next start comes up without mods and names yours.
- Too slow? F3 shows what your code takes of each frame and tick; `modcost` in the console says it for the server too.

More in [Making a mod](modding.md#making-a-mod). Two bigger mods to read, each with its own README:
a boss with attacks of her own (`mods_src/pawnbroker`) and a director from outside the game, over MCP
(`mods_src/claude_director`). Enemies that fight in squads are a part of the game, `mods/core/warband`.

## 9. Pack it

```bash
<game> --headless -- --pack-mod=my_mod       # makes my_mod/build/my_mod.pck
```

Copy `my_mod.pck` into the `mods/` folder beside the game (on macOS `Direction Down.app/Contents/MacOS/mods/`), start
the game and see it in the "Моды" menu. A server needs the same file in its own `mods/`.

## 10. Publish it

Players find a mod on GitHub: no server, no approval. Make a public repository out of the folder, then give it the
topic `direction-down-mod` (the gear beside **About**) and, as more topics, the `tags` of `mod.json`: here `item`,
`enemy`, `heal`.

```bash
cd my_mod
git init -b main && git add . && git commit -m "My Mod"
git remote add origin https://github.com/<you>/my_mod.git && git push -u origin main
tools/release.sh 1.0.0                       # commits, tags v1.0.0 and says what to push
```

Run the two pushes it prints, the branch first and the tag on its own: the workflow packs the mod and makes the
release. Within about 3 hours the mod is on the list, found by its name, your name and its tags. For the next version
change the mod, commit, and `tools/release.sh` again. What the list reads and how to take a mod off it:
[Publish your mod](modding.md#publish-your-mod-so-that-players-find-it).

## Next

- Pictures: put `icons/my_mod_leech.png` (256×256) in the folder ([Files](modding.md#files)).
- Sounds, models and scenes load with `load()` and `preload()` ([Build and install](modding.md#build-and-install)).
- Put it in a server's modpack ([Publish and share](modding.md#publish-and-share-with-a-server)).
