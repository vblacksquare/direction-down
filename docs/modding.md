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
| `api.item({...})` | Item: `id`, `rarity`, `stats` (value per copy), `enemy_allowed`, `chest_allowed`, `ability` (id of the ability it grants) |
| `api.enemy({...})` | Enemy: `id`, `health`, `speed`, `damage`, `attack_range`, `attack_cooldown`, `radius`, `height`, `cost`, `gold`, `min_difficulty`, `weight`, `color`, `control_resist` |
| `api.effect({...})` | Status effect, see below |
| `api.ability({...})` | Active ability, see below |
| `api.character({...})` | Playable character, see below |
| `api.on(event, callable, priority)` | Hook handler; lower priority runs first |

Registering an existing id replaces it.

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
| `play` | `func(player)`, clients only, looks only (animation, effects). Runs on the owning client when it predicts the ability and on the others when the server reports it. Without it clients show a ring |
| `hold` | Held down, it goes off again whenever it is ready (weapons); otherwise once per press |
| `attack` | A weapon attack: attack speed shortens its cooldown |
| `bind` | Default key: `"mouse_left"`, `"mouse_right"`, `"mouse_middle"` or a key name (`"Q"`) |
| `reach` | Metres it reaches; 0 = not aimed. The test bot uses it |
| `color` | HUD frame and use effect |

`motor` offers `PlayerMotor.burst(motor, direction, speed, time, hover, windup)` for forced movement (`windup`
seconds of a slow step come first, for a push-off) and
`motor["invuln_time"]` for invulnerability. Texts: `ABILITY_<ID>_NAME`, `ABILITY_<ID>_DESC`.

Server helpers for weapons: `world.aim_hit(player, reach)` (what the aim hits: `origin`, `end`, `enemy`),
`world.melee_targets(player, reach, half_angle)`, `world.after(seconds, callable)` (match time, waits while
paused).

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

Texts: `CHARACTER_<ID>_NAME`, `CHARACTER_<ID>_DESC`.

## Hooks

All run on the server. Handlers receive one dictionary and may change it; `ctx.cancel = true` stops `.before` events.
Bodies are referenced as `{"kind": "player" | "enemy", "id": int}` (an attacker or effect source may also
be `{"kind": "none"}`); use `World.ref_stats/ref_stacks/ref_pos/ref_heal`.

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
| `effect.apply` | `world, source, target, effect, duration, power, stacks, cancel` |
| `effect.tick` | `world, target, effect, stacks, damage, cancel` (damage over time) |
| `effect.expire` | `world, target, effect`; not emitted when the body dies |
<!-- hooks:end -->

`proc > 0` marks a real attack (can crit and trigger on-hit items). Deal extra damage from item effects with
`Combat.deal(world, attacker, target, amount, type, 0.0)` so effects don't trigger each other forever.

The table is generated from the `Hooks.declare(...)` calls (`src/shared/hook_list.gd`):
`godot --headless --path . --script res://tools/gen_hook_docs.gd`.
