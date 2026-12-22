class_name HookList
## Every hook the game emits, with its context keys (markdown). After editing run:
##   godot --headless --path . --script res://tools/gen_hook_docs.gd


static func declare_all() -> void:
	# On each client, for the visuals, sounds and interface of client and both mods.
	Hooks.declare("menu.ready", "`menu, box` (the main menu's column of buttons: add your own)", "client")
	Hooks.declare("hud.ready", "`world, hud` (a CanvasLayer: add your own Controls)", "client")
	Hooks.declare("lobby.ready", "`screen, box` (the lobby's column of server settings and mods: add your own)", "client")
	Hooks.declare("client.event", "`world, kind, args, cancel`: an event from the server, see below; `cancel` skips the game's own effect", "client")
	Hooks.declare("music.update", "`world` (null in the menu), `track, intensity` (0..1): both may be changed; every frame", "client")
	# On the server.
	Hooks.declare("server.settings", "`max_players, friendly_fire, max_enemies` (all mutable): at the server's start and after every change by the host")
	Hooks.declare("damage.before", '`world, attacker, target, amount, type ("physical"/"magical"/"pure"), proc, tags, crits, cancel`')
	Hooks.declare("damage.after", "same, plus `killed`, `evaded`, `absorbed` (taken by barriers); `amount` is final, barriers' part included")
	Hooks.declare("enemy.spawned", "`world, enemy (slot), def_id, items`")
	Hooks.declare("enemy.killed", "`world, attacker, enemy, def_id, tags, position`")
	Hooks.declare("player.died", '`world, player, attacker`')
	Hooks.declare("player.revived", "`world, player, by` (the reviver, may be `none`)")
	Hooks.declare("item.picked", "`world, player, item, count`")
	Hooks.declare("ability.used", "`world, caster, ability` (id), `stacks`; after its `use`, aim: `world.ref_aim(caster)`")
	Hooks.declare("stats.compute", "`stats` (mutable), `base`, `items`")
	Hooks.declare("difficulty.compute", "`world, time, players, value`")
	Hooks.declare("director.rate", "`world, rate`")
	Hooks.declare("director.spawn", "`world, enemy, position, items, hp_mult, cancel`")
	Hooks.declare("chest.roll", "`world, tier, rarities` (weights), `item` (set to force)")
	Hooks.declare("effect.apply", "`world, source, target, effect, duration, power, stacks, item` (the item behind it, may be empty), `cancel`")
	Hooks.declare("effect.tick", "`world, target, effect, stacks, damage, cancel` (damage over time)")
	Hooks.declare("effect.expire", "`world, target, effect`; not emitted when the body dies")
	Hooks.declare("run.summary", "`world, won, lines` (for the team), `players` (`name, peer_id` (0: left), `lines`): add lines to the end screen; a line is a text or translation key, or `[key, values...]` for `{0}`, `{1}`")
	Hooks.declare("barrier.add", '`world, target, type ("physical"/"magical"/"any"), amount, duration, cancel`')
	Hooks.declare("level.rules", "`rules`: the level's generation rules (see LevelGenerator.DEFAULT_RULES), change them before the level is built; emitted on the server and on every client, so the mod has to be `both`")
	Hooks.declare("projectile.hit", "`world, projectile` (id), `owner, target` (body or `{kind: \"none\"}` for the ground), `position, damage, splash, cancel`")
	Hooks.declare("boss.activate", "`world, player, def_id, position, cancel`: a player activated the boss point; change `def_id` to bring another boss")
	Hooks.declare("boss.spawned", "`world, enemy (slot), def_id`")
	Hooks.declare("boss.phase", "`world, enemy, def_id, phase` (1 = the first), `items` (mutable: what the phase gives)")
	Hooks.declare("boss.killed", "`world, enemy, def_id`")
	Hooks.declare("finale.start", "`world, finale` (the boss's, default `victory`), `def_id, cancel`: cancel to stage your own ending, and end the run yourself with `world.finish_run(true)`")
	Hooks.declare("enemy.telegraph", "`world, enemy` (slot, -1 for none), `attack` (id), `telegraph` (mutable: what the players are shown and what will be hit), `cancel`")
	Hooks.declare("enemy.strike", "`world, enemy, attack, telegraph, cancel`: a telegraphed attack lands")
	Hooks.declare("run.ended", "`world, won, time` (seconds)")
