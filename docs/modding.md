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
| `api.item({...})` | Item: `id`, `rarity`, `stats` (value per copy), `enemy_allowed`, `ability` (id of the ability it grants) |
| `api.enemy({...})` | Enemy: `id`, `health`, `speed`, `damage`, `attack_range`, `attack_cooldown`, `radius`, `height`, `cost`, `gold`, `min_difficulty`, `weight`, `color`, `control_resist` |
| `api.effect({...})` | Status effect, see below |
| `api.ability({...})` | Active ability, see below |
| `api.on(event, callable, priority)` | Hook handler; lower priority runs first |
| `api.off(event, callable)` | Removes a handler |
| `api.declare(event, description)` | A hook of your own for other mods to subscribe to; emit it with `Hooks.emit(event, ctx)` |

Registering an existing id replaces it: that is how a mod changes base content, and the log says so
(`[content] item knee_pads from core replaced by my_mod`). To change a single value, edit the definition,
e.g. `Content.items["knee_pads"].stats["move_speed_pct"] = 10.0` (core is loaded before any mod); to change
behaviour, prefer a hook, so that several mods can change the same thing.

Once every mod is loaded, the game checks what they registered and warns in the log, starting with the
mod's id (`[mods] my_mod: item my_item: unknown field "rarty" (did you mean "rarity"?)`): fields a
definition doesn't have, an item's stat, rarity or ability nobody registered, an effect's damage type,
a hook nobody declared, and items, abilities and effects without a name text.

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

## Movement

The player moves by stats, read every physics step: `move_speed`, `move_speed_pct`, `sprint` (> 0 unlocks
sprinting), `jump_height` (metres the feet rise; 0 takes jumping away, e.g. for a difficulty modifier) and
`extra_jumps`. The owning client predicts its own movement with the same stats, so a `stats.compute`
handler that changes them belongs in a `both` mod: from a `server` mod the client would mispredict and
keep getting pulled back.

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

The server checks charges and mana, spends them and runs `predict` in the same input frame as the
owning client, so the client moves at once and the server agrees. Everything else goes into `use`.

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

There is no `ability.before`: the owning client has already moved by the time the server would ask,
so cancelling there would snap the player back. To block abilities, take the charges or mana away
(or stun the player) before the frame arrives.

## Hooks

These run on the server (client hooks are further down). Handlers receive one dictionary and may change it; `ctx.cancel = true` stops `.before` events.
Bodies are referenced as `{"kind": "player" | "enemy", "id": int}` (an attacker or effect source may also
be `{"kind": "none"}`); use `World.ref_stats/ref_stacks/ref_pos/ref_heal`.

A dead player spectates until the next run unless something revives them: `world.revive_player(target, by,
health_fraction)` brings the player `target` back with that share of its health (half by default), next to
`by` if that is a player, at a spawn point otherwise. It returns `false` if the target is alive or the run
is over, and emits `player.revived`. The run ends when the last living player dies, after the `player.died`
handlers, so one of them can still revive.

<!-- hooks:begin -->
| Event | Context |
| --- | --- |
| `damage.before` | `world, attacker, target, amount, type ("physical"/"magical"/"pure"), proc, tags, crits, cancel` |
| `damage.after` | same, plus `killed`, `evaded`; `amount` is final |
| `enemy.spawned` | `world, enemy (slot), def_id, items` |
| `enemy.killed` | `world, attacker, enemy, def_id, tags, position` |
| `player.died` | `world, player, attacker` |
| `player.revived` | `world, player, by` (the reviver, may be `none`) |
| `item.picked` | `world, player, item, count` |
| `ability.used` | `world, caster, ability` (id), `stacks`; after its `use`, aim: `world.ref_aim(caster)` |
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

### Client hooks

They run on each client (never on a server), for the visuals, sounds and interface of `client` and `both`
mods.

<!-- client-hooks:begin -->
| Event | Context |
| --- | --- |
| `menu.ready` | `menu, box` (the main menu's column of buttons: add your own) |
| `hud.ready` | `world, hud` (a CanvasLayer: add your own Controls) |
| `client.event` | `world, kind, args, cancel`: an event from the server, see below; `cancel` skips the game's own effect |
<!-- client-hooks:end -->

`client.event` gets everything the server shows players, as `kind` and `args`. Events are sent unreliably
and may be lost, so use them for effects, not for game state.

| `kind` | `args` |
| --- | --- |
| `dmg` | position, amount, crits, attacker's peer id (0: not a player), enemy slot (-1: a player was hit), damage type or `"dot"` |
| `evade` | position |
| `kill` | position of the enemy |
| `died` | player name |
| `pickup` | peer id, item id |
| `shot` | peer id, from, to (every player's shots, the local player's too) |
| `knife` | peer id |
| `msg` | peer id, text key |
| `ability` | peer id, ability index, position |
| `arcs` | from, ends (lightning) |
| `fx` | name, position |
| `efx` | effect tints of enemies |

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
