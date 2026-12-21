# Modding

A mod is a folder `res://mods/<id>/` with a `mod.json` and an entry script. The base game is the mod
`mods/core` and works exactly the same way, so it is the best example.

## Files

```
my_mod/
  mod.json
  main.gd
  lang/ru.json
```

`mod.json`:

```json
{
	"id": "my_mod",
	"name": "My Mod",
	"version": "1.0.0",
	"author": "you",
	"side": "both",
	"entry": "main.gd",
	"languages": ["ru"]
}
```

- `id` must match the folder name and the pack name (`my_mod.pck`).
- `side`: `both` — gameplay content, must match exactly between server and clients;
  `server` — only the server loads it; `client` — only clients (visuals, UI), servers don't check it.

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
`ITEM_MY_ITEM_LORE`; put them into `lang/ru.json`.

## Build and install

```bash
godot --headless --path . --script res://tools/pack_mod.gd -- mods_src/example_shock build/mods
```

Packs go into the `mods/` folder next to the game executable (`build/mods/` when running from the project).
Files under `overrides/` in the mod folder replace game files (`overrides/src/x.gd` → `res://src/x.gd`).

Load order and disabled mods are set in the "Моды" menu and stored in `user://mods.cfg`
(`[mods] order=[...] disabled=[...]`); `core` always loads first, the mod lower in the order wins.
Changes apply on restart. The menu warns when two enabled packs contain the same file: it reads each
pack's file table without mounting it, so no manifest is needed.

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
| `api.stat({...})` | Stat: `id`, `default`, `min`, `max`, `percent` |
| `api.rarity({...})` | Rarity: `id`, `color`, `weight` |
| `api.item({...})` | Item: `id`, `rarity`, `stats` (value per copy), `enemy_allowed` |
| `api.enemy({...})` | Enemy: `id`, `health`, `speed`, `damage`, `attack_range`, `attack_cooldown`, `radius`, `height`, `cost`, `gold`, `min_difficulty`, `weight`, `color` |
| `api.on(event, callable, priority)` | Hook handler; lower priority runs first |

Registering an existing id replaces it.

## Hooks

All run on the server. Handlers receive one dictionary and may change it; `ctx.cancel = true` stops `.before` events.
Bodies are referenced as `{"kind": "player" | "enemy", "id": int}`; use `World.ref_stats/ref_stacks/ref_pos/ref_heal`.

<!-- hooks:begin -->
| Event | Context |
| --- | --- |
| `damage.before` | `world, attacker, target, amount, type ("physical"/"magical"/"pure"), proc, tags, crits, cancel` |
| `damage.after` | same, plus `killed`, `evaded`; `amount` is final |
| `enemy.spawned` | `world, enemy (slot), def_id, items` |
| `enemy.killed` | `world, attacker, enemy, def_id, tags, position` |
| `player.died` | `world, player, attacker` |
| `item.picked` | `world, player, item, count` |
| `stats.compute` | `stats` (mutable), `base`, `items` |
| `difficulty.compute` | `world, time, players, value` |
| `director.rate` | `world, rate` |
| `director.spawn` | `world, enemy, position, items, hp_mult, cancel` |
| `chest.roll` | `world, tier, rarities` (weights), `item` (set to force) |
<!-- hooks:end -->

`proc > 0` marks a real attack (can crit and trigger on-hit items). Deal extra damage from item effects with
`Combat.deal(world, attacker, target, amount, type, 0.0)` so effects don't trigger each other forever.

The table is generated from the `Hooks.declare(...)` calls (`src/shared/hook_list.gd`):
`godot --headless --path . --script res://tools/gen_hook_docs.gd`.
