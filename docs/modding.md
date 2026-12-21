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
`ITEM_MY_ITEM_LORE`; put them into `lang/ru.json`. Its stat bonuses describe themselves (see
[Stats and item texts](#stats-and-item-texts)), so `DESC` only explains behaviour and may be left out.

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
| `api.stat({...})` | Stat: `id`, `default`, `min`, `max`, `percent`, `unit`, `flag` |
| `api.rarity({...})` | Rarity: `id`, `color`, `weight` |
| `api.item({...})` | Item: `id`, `rarity`, `stats` (value per copy), `values` (numbers of its behaviour), `enemy_allowed`, `ability` (id of the ability it grants) |
| `api.enemy({...})` | Enemy: `id`, `health`, `speed`, `damage`, `attack_range`, `attack_cooldown`, `radius`, `height`, `cost`, `gold`, `min_difficulty`, `weight`, `color`, `control_resist` |
| `api.effect({...})` | Status effect, see below |
| `api.ability({...})` | Active ability, see below |
| `api.on(event, callable, priority)` | Hook handler; lower priority runs first |

Registering an existing id replaces it.

## Stats and item texts

A body's stats are the stat defaults, then its own values (enemy definition), then the bonus of every
item copy, then `stats.compute` handlers, then each stat's `min`/`max`. Players and enemies use the same
stats. The base ones: `max_health`, `health_regen`, `max_mana`, `mana_regen`, `armor`, `magic_resist`,
`evasion`, `damage_pct`, `attack_speed_pct`, `crit_chance`, `crit_mult`, `lifesteal` (from attacks),
`spell_lifesteal` (from everything else), `move_speed`, `move_speed_pct`, `sprint`, `extra_jumps`,
`control_resist`.

A stat is named by `STAT_<ID>`. `percent: true` shows it with `%`; `unit` puts another suffix after the
number (a translation key such as `UNIT_PER_SECOND`, `UNIT_METRES_PER_SECOND`, `UNIT_SECONDS`, or plain
text); `flag: true` shows "yes" / "no" instead of a number and leaves the stat out of item texts.

Hold Tab in the game for the character sheet: every stat, every item with its full description for the
copies held, every ability. Item descriptions are built from data:

- each entry of `stats` becomes a line "Armor +30 (+10 per copy)";
- `DESC` explains behaviour, with `{name}` for each entry of `values`;
- `LORE` follows in italics.

`values` maps a name to `[first copy, each further copy, unit]`. The item's code reads the same numbers,
so the text and the behaviour cannot drift apart:

```gdscript
api.item({"id": "my_spikes", "rarity": "green", "values": {"chance": [10.0, 5.0, "%"], "damage": [8.0, 0.0]}})
# lang/ru.json: "ITEM_MY_SPIKES_DESC": "С шансом {chance} попадание наносит ещё {damage} урона."
# Two copies read: "С шансом 15% (+5% за копию) попадание наносит ещё 8 урона."

func _on_damage_after(ctx: Dictionary) -> void:
	var world: World = ctx.world
	var stacks := world.ref_stacks(ctx.attacker, "my_spikes")
	var def: ItemDef = Content.items["my_spikes"]
	if stacks > 0 and world.rng.randf() * 100.0 < def.value("chance", stacks):
		Combat.deal(world, ctx.attacker, ctx.target, def.value("damage", stacks), "physical", 0.0)
```

## Damage and barriers

`Combat.deal(world, attacker, target, amount, type, proc, tags)` runs every hit in this order:
`damage_pct` and crits (attacks only), `damage.before`, evasion (physical attacks only), armor or
`magic_resist` (`pure` ignores both), barriers, health, lifesteal (`lifesteal` for attacks,
`spell_lifesteal` for any other damage), `damage.after`.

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

## Status effects

```gdscript
api.effect({"id": "frostbite", "color": Color(0.6, 0.9, 1.0), "duration": 4.0, "max_stacks": 3,
	"control": true, "move_speed_pct": -15.0, "damage_per_second": 1.0, "damage_type": "magical"})
```

| Field | Meaning (strengths are per stack) |
| --- | --- |
| `duration` | Default duration, seconds. Applying again adds a stack and refreshes the timer |
| `max_stacks` | Stack cap, up to 255 |
| `control` | Crowd control: the target's `control_resist` stat (percent) shortens it |
| `damage_per_second`, `damage_type` | Damage over time, ticked twice a second |
| `move_speed_pct`, `attack_speed_pct` | Negative slows down |
| `armor` | Added armor; negative breaks it |
| `stuns` | No movement, attacks or abilities |
| `color`, `priority` | Tint of an affected enemy; the highest priority wins |

The name is `EFFECT_<ID>_NAME`. Apply from a hook on the server:

```gdscript
Effects.apply(world, attacker, target, "frostbite")  # optional: duration, power, stacks
Effects.stacks(world, target, "frostbite")
```

`power` multiplies damage over time. Base effects: `burn`, `poison`, `bleed`, `slow`, `freeze`,
`stun`, `armor_break`. At most 63 effects can be registered.

## Abilities

An ability comes from an item; players bind each one to a key (defaults: Q, F, C, V, 1–9).
Enemies don't use abilities yet, so give such items `"enemy_allowed": false`.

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
| `charges`, `charges_per_extra_copy` | Base charges and extra ones per item copy after the first |
| `predict` | `func(motor, frame, stats, stacks)`. Runs on both sides, so it may only read its arguments and change `motor` |
| `use` | `func(world, caster, stacks)`, server only |
| `color` | HUD frame and use effect |

`motor` offers `PlayerMotor.burst(motor, direction, speed, time, hover)` for forced movement and
`motor["invuln_time"]` for invulnerability. Texts: `ABILITY_<ID>_NAME`, `ABILITY_<ID>_DESC`.

## Hooks

All run on the server. Handlers receive one dictionary and may change it; `ctx.cancel = true` stops `.before` events.
Bodies are referenced as `{"kind": "player" | "enemy", "id": int}` (an attacker or effect source may also
be `{"kind": "none"}`); use `World.ref_stats/ref_stacks/ref_pos/ref_heal`.

<!-- hooks:begin -->
| Event | Context |
| --- | --- |
| `damage.before` | `world, attacker, target, amount, type ("physical"/"magical"/"pure"), proc, tags, crits, cancel` |
| `damage.after` | same, plus `killed`, `evaded`, `absorbed` (taken by barriers); `amount` is final, barriers' part included |
| `enemy.spawned` | `world, enemy (slot), def_id, items` |
| `enemy.killed` | `world, attacker, enemy, def_id, tags, position` |
| `player.died` | `world, player, attacker` |
| `item.picked` | `world, player, item, count` |
| `stats.compute` | `stats` (mutable), `base`, `items` |
| `difficulty.compute` | `world, time, players, value` |
| `director.rate` | `world, rate` |
| `director.spawn` | `world, enemy, position, items, hp_mult, cancel` |
| `chest.roll` | `world, tier, rarities` (weights), `item` (set to force) |
| `effect.apply` | `world, source, target, effect, duration, power, stacks, cancel` |
| `effect.tick` | `world, target, effect, stacks, damage, cancel` (damage over time) |
| `effect.expire` | `world, target, effect`; not emitted when the body dies |
| `barrier.add` | `world, target, type ("physical"/"magical"/"any"), amount, duration, cancel` |
<!-- hooks:end -->

`proc > 0` marks a real attack (can crit and trigger on-hit items). Deal extra damage from item effects with
`Combat.deal(world, attacker, target, amount, type, 0.0)` so effects don't trigger each other forever.

The table is generated from the `Hooks.declare(...)` calls (`src/shared/hook_list.gd`):
`godot --headless --path . --script res://tools/gen_hook_docs.gd`.
