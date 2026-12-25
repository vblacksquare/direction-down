class_name StableApi
## What mods may rely on besides ModApi, the hooks and the definitions: the members of the game's own classes that keep
## their names, arguments and meaning as long as the first number of ModRequirements.API_VERSION stays. A new entry raises
## the second number; taking one away or changing it raises the first. Everything not listed may change in any update.
##
## After editing run tools/gen_api_docs.gd: it writes the tables of docs/stable-api.md, which the test stable_api compares
## with the code.

## Class -> [script, how a mod gets at it, {member: what it is}].
const LIST := {
	"SyncedState": ["res://src/shared/mods/synced_state.gd", "`api.synced(name)`, on server and clients", {
		"changed": "A value changed (`null`: the key is gone), on the server and as it arrives on a client",
		"value": "A copy of a value, `fallback` if there is none; `player` 0: the shared ones",
		"values": "A copy of a whole table", "players": "Peer ids with a table of their own",
		"set_value": "Server: sets a value; false if it may not be or is too much",
		"erase": "Server: takes a key away", "clear": "Server: takes a whole table away",
	}],
	"ModTimer": ["res://src/shared/mods/mod_timer.gd", "What `api.after` returns", {
		"cancel": "Stops it", "is_active": "Whether it will still be called",
	}],
	"World": ["res://src/game/world.gd", "`ctx.world` of nearly every hook", {
		"is_server": "Whether this is the server's world",
		"rng": "The server's random numbers",
		"run_seed": "Seed of the match",
		"run_time": "Seconds of the run, without pauses",
		"run_over": "The run has ended, its result is on screen",
		"paused": "The match stands still",
		"difficulty": "Grows from 1 (`difficulty.compute`)",
		"friendly_fire": "Players hurt each other",
		"shared_packs_off": "Server, since 1.24: the card packs every player of the run leaves out; what they all share is drawn without them",
		"counters": "Totals of the run, by name",
		"players": "Peer id -> Player, on clients too",
		"local_player": "Client: this computer's Player, or null",
		"level": "The Level; another node after a change of level",
		"enemies": "Server: EnemyWorld",
		"director": "Server: Director, which spawns the enemies",
		"enemy_roles": "Server: EnemyRoles, the shields and auras of enemies",
		"camps": "Server: Camps",
		"projectiles": "Server: ProjectileWorld",
		"thrown": "Server: ThrownWeapons",
		"objects": "MapObjects",
		"solids": "Solids: walls, doors, roofs put up during the run",
		"platforms": "Platforms: moving platforms and vehicles",
		"entities": "Entities: turrets, payloads, totems and the like of mods",
		"pickups": "Pickups",
		"experience": "The heroes' levels: `gain`, `needed`, `choose` (since 1.29)",
		"pings": "Pings: the marks of the group",
		"chat": "Chat, or null in a world without one",
		"boss_fight": "Server: BossFight",
		"enemy_attacks": "Server: EnemyAttacks",
		"evacuation": "Server: Evacuation",
		"flight": "Server: ShipFlight, the time aboard the ship between two planets (since 1.19)",
		"in_flight": "Whether the players are aboard the ship between two planets (since 1.19)",
		"stages": "Server: Stages",
		"level_info": "Since 1.21: the level being played, on both sides: `{\"planet\", \"stage\", \"cleared\", \"seed\", \"time\", \"mode\", ...}`, `time` being the second of the run at which it began",
		"hud": "Client: the HUD, or null",
		"set_dial": "Server: turns a dial (Dials) for one source until the run ends; 1 takes it back",
		"set_rule": "Server: sets a rule (Dials) for one source until the run ends",
		"reset_rule": "Server: takes a source's value of a rule back",
		"set_body": "Server: the size and the pace of time of one body, as multipliers: `{\"size\": 2.0, \"time\": 0.5}`",
		"size_of_player": "How many times as big as usual a player's body is",
		"set_look": "Server: puts a look (`api.look`) on an enemy or a player, or takes it off (since 1.18)",
		"looks_of": "The ids of the looks a body wears (since 1.18)",
		"after": "Server: calls `fn` later in match time",
		"push_event": "Server: an effect for every client; may be lost",
		"finish_run": "Server: ends the run; since 1.18 `winners` (a team id or peers) when only some have won",
		"hostile": "Since 1.18: whether the attacks of one body go for another and reach it",
		"team_of": "Since 1.18: the team of a player, \"\" for none",
		"team_members": "Since 1.18: the peers of a team",
		"set_team": "Server, since 1.18: puts a player into a team, \"\" into none",
		"respawn": "Server, since 1.18: brings a dead player back after a countdown: `{\"delay\", \"position\", \"health\"}`",
		"chain_bodies": "Server, since 1.18: `chain_targets` as body references, through hostile players too",
		"change_level": "Server: goes on to another level",
		"revive_player": "Server: brings a dead player back",
		"currencies": "Currencies", "objectives": "Objectives",
		"pass_item": "Server: hands items from one player to another; not a find",
		"give_item": "Server: gives a player an item; since API 1.18 returns how many it took",
		"take_refusal": "Server, since API 1.18: why a player could not be given an item now (translation key), or \"\"",
		"spawn_ally": "Server: a new enemy that fights for the players, of an owner; its slot, or -1",
		"set_targeting": "Server: hides a body from the enemies, or has it draw them more (stealth, taunt, decoy)",
		"take_item": "Server: takes copies of an item away from a player; false if they do not have so many",
		"set_character": "Server: makes a player another character and tells every client; `keep_items` (since API 1.18): what it collected stays",
		"set_modifier": "Server, since API 1.18: stats a source adds to a player or enemy on top of its items",
		"alive_player_count": "Players alive",
		"alive_player_targets": "Server: `[peer, position]` of every living player",
		"call_tide": "Server: calls the sea to a height over some seconds; false on a level without a tide",
		"release_tide": "Server: gives a called sea back to its clock",
		"set_weather": "Server, since API 1.21: brings a weather over the level and keeps it; \"\" gives the level its own back",
		"current_at": "Metres a second the water and the attacks under way drag whoever stands there",
		"item_open": "Server: whether a card may be given: not locked, or somebody in the match has earned it",
		"evacuation_state": "The evacuation as this side knows it: its stage, landing zone and votes to fly home",
		"capture_input": "Client: takes the input from the game under an id: `{\"move\", \"look\", \"actions\", \"cursor\"}`",
		"release_input": "Client: gives it back",
		"set_pause": "Server: a source holds the match still, or lets it go",
		"play_scene": "A cutscene or a dialogue; on a client for that client alone",
		"stop_scene": "Ends one scene, or all",
		"host_peer": "The peer id of the host, 0 on a server that has none",
		"run_player_count": "Players taking part in the run, the dead too",
		"pick_enemy_spawn_point": "Server: a place out of the players' sight, or null",
		"encode_ref": "A body reference as one number, for an event",
		"decode_ref": "... and back",
		"ref_alive": "Of a body reference: whether it lives",
		"ref_invulnerable": "... whether nothing can hurt it now (since API 1.25)",
		"ref_stats": "... its stats",
		"ref_max_health": "... its full health (since 1.27)",
		"ref_stacks": "... how many of an item it has",
		"ref_level": "... the level of an ability it has (since 1.29)",
		"ref_pos": "... where its middle is",
		"ref_aim": "... from where and in what direction it aims",
		"ref_heal": "... heals it (\"heal.before\"; `source` and `reason` since API 1.18)",
		"restore_mana": "... gives it mana (\"mana.before\"; `source` and `reason` since API 1.18)",
		"zone_point": "The ground an ability with a `zone` goes off on",
		"aim_ray": "The first thing along a ray, level or enemy",
		"shot_ray": "The first thing a caster's shot hits",
		"chain_targets": "Server: the enemies a chain of lightning runs through",
		"melee_targets": "Enemies in front of a player; also breaks objects there",
		"melee_bodies": "The same as body references, players too with friendly fire",
		"view_player": "Client: the player the camera follows",
		"fx_shot": "Client: a shot from the crosshair",
		"fx_bolt": "Client: the ghost hand's bolt",
		"fx_melee": "Client: a blow and what it hits",
		"fx_throw": "Client: throws a projectile's model",
		"fx_root": "Client: the node effects hang on, for `Fx.play`",
		"drawn_enemy": "Client, since 1.19: an enemy as it is drawn now: `{\"def_id\", \"position\", \"yaw\", \"size\", \"health\"}`, or {}",
		"boss_state": "Client, since 1.19: what it knows of a boss fight: `stage`, `def_id`, `slot`, `phase`, `hp`, `max_hp`, or {}",
		"leave_mark": "Client, since 1.19: leaves a mark (`api.ground_mark`) on the ground",
	}],
	"Fx": ["res://src/client/fx.gd", "Client: visual effects by id, see `api.vfx`", {
		"play": "Draws an effect, thinned like the game's", "show": "The same, without the thinning",
		"draw_builtin": "The game's own drawing of an id", "color_of": "The colour a mod gave an id",
		"damage_number": "", "tracer": "", "burst": "", "arcs": "", "impact": "", "shockwave": "", "ability": "",
		"treasure": "",
	}],
	"Player": ["res://src/game/player.gd", "`world.players[id]`", {
		"peer_id": "Its id in `world.players`", "player_name": "", "character": "CharacterDef id",
		"alive": "", "hp": "", "mana": "", "gold": "",
		"items": "Item id -> count; change it with `world.give_item`",
		"packs_off": "Since API 1.24: the card packs this player leaves out for themself (ids); a client has its own player's only",
		"stats": "Stat id -> value, computed",
		"modifiers": "Since API 1.18: source -> {stat: value}, what `world.set_modifier` added; change it with that",
		"motor": "State of the movement, see Movement",
		"ability_state": "Ability id -> its charges and cooldown",
		"yaw": "Where it looks, radians", "pitch": "",
		"stance": "`\"fly\"`: the model flies instead of falling",
		"visual": "Client: the node of the model, or null",
		"recompute_stats": "Computes the stats anew (`stats.compute`)",
		"attack_speed": "Attacks per second relative to normal",
		"size_scale": "How big its body is next to an ordinary one: `growth()` times its character's `size`",
		"growth": "... without the character's `size`: what the reach of its attacks grows by",
		"time_rate": "How many times as fast as usual its own time runs",
		"teleport": "Server: puts it elsewhere, without a glide",
		"knock": "Server: flings it, m/s",
		"play_attack": "Client: animations of the hero", "play_swing": "", "play_throw": "", "play_cast": "",
		"play_animation": "Client: a mod's animation by id, see `api.animation`",
		"eye": "Where it aims from: the shoulder the camera turns round, on a wall too", "middle": "The middle of its body",
		"rig": "Client: the WalkerRig that moves a model with legs, or null", "fire_turret": "Client: fires a turret of the rig",
		"muzzle": "Client: where a shot leaves the rig's turret",
		"hand_position": "Client: where its hand is", "kick_camera": "Client: jolts the owner's camera",
	}],
	"EnemyWorld": ["res://src/server/enemy_world.gd", "`world.enemies`; an enemy is a slot, an index of the arrays", {
		"size": "Slots in use, the free ones between them too", "alive_count": "",
		"alive": "1: the slot holds a living enemy",
		"gen": "Changes when a slot is taken again: keep it with the slot",
		"etype": "Index in `defs`", "defs": "EnemyDef by type",
		"pos": "", "vel": "", "yaw": "", "hp": "", "max_hp": "", "items": "Item id -> count", "stats": "",
		"spawn": "Places one; returns its slot, -1 if there is no such enemy",
		"kill": "Removes one: no reward and no `enemy.killed`", "add_items": "", "elite_of": "Its EliteDef, or null",
		"center_of": "The middle of its body",
		"core_at": "Where a shot or a blow at a height meets its body, on its axis (since 1.19)",
		"scale_of": "How many times as big as its type it is", "time_of": "... and as fast its own time runs",
		"radius_of": "", "height_of": "", "knock": "Shoves it, m/s",
		"toss": "Flings it through the air, m/s, without hurting it; false for a boss or one still appearing",
		"throw_at": "Throws it to a place, where it lands after so many seconds; false for a boss or one still appearing",
		"hold": "Lifts it to a place in the air and holds it there for a time; false for a boss or one still appearing",
		"appearing": "Seconds until it has come into the world, 0: it is there (since 1.19)",
		"settle": "It is there at once, without appearing (since 1.19)",
		"wake": "Looks at it again at the next step, however deep in a horde it is: after writing its `pos` or `vel` (since 1.19)",
		"horde_after": "Whether so many are after this player that they are a horde (since 1.19)",
		"nearest": "Slots round a point, nearest first; allies of the players only with friendly fire or if asked",
		"set_side": "Says whom it fights for: \"\", \"players\" or a faction, and whose it is",
		"side_of": "Whom it fights for", "owner_of": "The body it belongs to",
		"spared": "Whether the players' attacks pass over it",
		"hostile_count": "Living enemies that are not allies of the players",
	}],
	"Alarms": ["res://src/server/alarms.gd", "`world.director.alarms`", {
		"raised": "Ids of the alarms that are up",
		"raise": "Raises an alarm now, whatever the difficulty",
		"allows": "Whether the director may buy an enemy",
	}],
	"EnemyRoles": ["res://src/server/enemy_roles.gd", "`world.enemy_roles`", {
		"guard_near": "The nearest living shield bearer within a distance, -1 for none",
		"covers": "Whether a shield bearer's shield stands between a hit and an enemy",
	}],
	"Camps": ["res://src/server/camps.gd", "`world.camps`", {
		"list": "The camps of the level",
		"add": "Puts one more camp, from a camp.place handler",
	}],
	"Level": ["res://src/game/level.gd", "`world.level`, on server and clients", {
		"rules": "What it was built by", "layout": "LevelGenerator.Layout",
		"map_half": "Half the side of the playable map, metres", "outer_half": "... and of the whole world",
		"spawn_rect": "Where players appear (x, z)", "target_rect": "The boss's site (x, z)",
		"target_center": "", "height_at": "The top of the ground and of what stands on it",
		"ground_along": "Since 1.25: the ground at (x, z) for a line that runs over it from a place: what is too high to step on does not count",
		"is_water": "", "ground_point": "A dry free spot; `room` (since 1.19): with as many metres of fairly level open ground round it", "chest_point": "... or, for a share of the calls, up on something",
		"high_points": "Tops that can be reached by jumping", "player_spawn_point": "",
		"clamp_inside": "", "distance_outside": "Metres past the border",
		"weather": "WeatherClock",
		"in_roof": "Whether a point is inside something overhead: a roof or another box that is not walkable",
		"ceiling": "Where the roof over (x, z) begins for a body so tall to stay under; `INF` with none",
	}],
	"Hud": ["res://src/client/hud.gd", "`world.hud` and `ctx.hud` of \"hud.ready\", on clients", {
		"part": "A named part (HudPart), to hide, move, restyle or replace",
		"part_names": "All the names", "toast": "Shows a message at the top",
		"add": "Adds a Control of a mod's own as a part, beside another or over the screen",
	}],
	"HudPart": ["res://src/client/hud_part.gd", "`world.hud.part(name)`", {
		"control": "The game's own Control, to restyle", "replacement": "What a mod put in its place, or null",
		"hidden": "", "hide": "", "show": "", "place": "Pins it to a point of the screen",
		"replace": "Shows a Control of the mod's own instead",
	}],
	"GroundTracks": ["res://src/client/ground_tracks.gd", "`world.tracks`, on clients that draw; null elsewhere", {
		"leave": "Leaves a mark (GroundMarkDef id) on the terrain; false if there is no ground near",
	}],
	"WeatherClock": ["res://src/shared/weather_clock.gd", "`world.level.weather`, on server and clients", {
		"at": "The weather at a time of the run (`world.run_time`): `weather`, `before`, `blend`, `from`, `to`, `n`",
		"strikes": "The lightning between two times: `time`, `position`, `seed`",
	}],
	"MapObjects": ["res://src/game/map_objects.gd", "`world.objects`", {
		"list": "Id -> {id, pos, kind, used}", "add": "Server: places one, at any time",
		"nearest": "The nearest unused one, or {}", "cost_of": "", "strike_ray": "Server: a player's hit breaks what is on the line",
		"health_share": "The share of current health the next try asks", "health_price": "... and the points of it",
		"complete": "Server: hands out the reward of a deferred deal", "refresh": "Server: sends an object's `state` to the clients",
		"tell": "Server: a short line on one player's screen, or everyone's",
		"remove": "Server: takes one off the map", "price_of": "`{currency, price}` for a player (\"object.price\")",
		"roll_item": "Server: draws an item as a chest would: from the packs of `player`, without one from those anybody has on",
		"move": "Server: moves one to a place over some seconds",
	}],
	"Pings": ["res://src/game/pings.gd", "`world.pings`, on server and clients", {
		"list": "Id -> {id, owner, name, color, kind, ref, position, data, claims, until}",
		"mark": "Server: a mark of the game's or a mod's own, seen by everyone; returns its id", "remove": "Server: takes one away",
		"press": "Server: what a player's press of the key does", "position_of": "Where a mark is now",
		"label_of": "Its words, on a client", "color_of": "The colour it is drawn with",
		"along": "For a kind's `find`: how far along the ray a point lies, -1 if the ray passes it by",
		"enemy_spot": "Where the feet of an enemy are, or null once it is gone",
		"boss_waits": "Whether the boss has not been called yet",
	}],
	"Chat": ["res://src/game/chat.gd", "`world.chat`, on server and clients", {
		"system": "Server: a notice to everyone, a translation key and what fills its \"%s\"", "tell": "... to one player",
		"say": "Server: a line as if the player had typed it (since 1.18 optionally for their team only)",
		"say_phrase": "Server: ... a quick phrase",
		"note": "Client: a line only this computer sees", "lines": "Client: what is in the chat, oldest first",
		"is_muted": "Client: whether this computer mutes a player", "clean": "A text without control and formatting characters",
	}],
	"Pickups": ["res://src/game/pickups.gd", "`world.pickups`", {
		"list": "Id -> {id, item, pos}", "nearest": "", "launch": "Server: throws an item out of something for `opener`",
		"can_drop": "Whether an item may be dropped or handed over",
		"place": "Server: puts an item on the ground, without a player; returns its id, -1 if there is no such item",
		"remove": "Server: takes one away",
	}],
	"Solids": ["res://src/game/solids.gd", "`world.solids`, on server and clients", {
		"list": "Id -> {id, center, size, yaw, color, model, walkable, players, open, data}",
		"add": "Server: puts a box into the level; returns its id", "remove": "Server: takes it away",
		"open": "Server: a door: opens it, or shuts it again", "is_open": "",
	}],
	"Platforms": ["res://src/game/platforms.gd", "`world.platforms`, on server and clients", {
		"list": "Id -> {id, size, shape, color, model, data, seats, exit_jump, turn_view, drive, driver, state}",
		"add": "Server: puts a moving platform into the level; returns its id", "remove": "Server: takes it away",
		"set_path": "Server: another way to go", "stop": "Server: stops it",
		"pose": "Where it is at a time of the run", "velocity_at": "How fast a point of it moves",
		"under": "The platform whose top is at a point, -1 for none",
		"sit": "Server: seats a player", "drive": "Server: gives a player the wheel of a vehicle; 0: nobody",
		"leave": "Server: gets a player off their seat", "driver_of": "Peer id of the driver, 0 for none",
	}],
	"Entities": ["res://src/game/entities.gd", "`world.entities`, on server and clients (since API 1.18)", {
		"list": "Id -> {id, def, position, yaw, side, team, owner, health, max_health, state, memory, left, keep, moving}",
		"spawn": "Server: a new one; returns its id, -1 for none", "remove": "Server: takes it away",
		"info": "The entity, {} for none", "near": "Ids within reach of a point, the nearest first",
		"move": "Server: takes it somewhere over a time", "turn": "Server: faces it",
		"set_state": "Server: replaces its state, which the clients get", "hurt": "Server: damages it; the health it took",
		"count": "How many there are", "ref": "Its body reference", "def_of": "Its EntityDef",
	}],
	"Currencies": ["res://src/game/currencies.gd", "`world.currencies`", {
		"of": "What a player has", "add": "Server: pays a player (\"currency.gain\")",
		"spend": "Server: takes it; false if they have less",
	}],
	"Objectives": ["res://src/game/objectives.gd", "`world.objectives`", {
		"list": "Id -> the objective's fields", "set_objective": "Server: adds or changes one",
		"remove": "Server", "sorted": "Ids in their order", "text_of": "One as words",
	}],
	"ModScreen": ["res://src/client/mod_screen.gd", "`ModScreen.open(id)` and the `screen` of its `build`", {
		"open": "Shows a page registered with `api.screen`", "find": "The open one, or null",
		"close_screen": "Closes one, or all", "close": "", "refresh": "Builds its body again with new data", "data": "",
		"kind": "\"modal\", \"panel\" or \"full\"",
	}],
	"Abilities": ["res://src/shared/abilities.gd", "static", {
		"held": "Whether an ability's key is down in an input frame", "index_of": "",
		"cost_of": "Since API 1.18: the mana a use costs a body with these stats",
		"cooldown_of": "Since API 1.18: the seconds a charge takes to come back to it",
		"recharge_length": "Since API 1.18: how long the recharge of an entry of `ability_state` takes",
	}],
	"ProjectileWorld": ["res://src/server/projectile_world.gd", "`world.projectiles`", {
		"spawn": "Fires one", "explode": "Damage to all in a radius",
		"hostile_near": "Since API 1.27: the ids of the shots in the air that could hurt a body, the nearest first",
		"shoot_down": "Since API 1.27: takes one out of the air; where it was",
	}],
	"ThrownWeapons": ["res://src/server/thrown_weapons.gd", "`world.thrown`", {
		"launch": "Throws a weapon that has to be fetched back", "out": "Whether something of a player's is out there",
	}],
	"BossFight": ["res://src/server/boss_fight.gd", "`world.boss_fight`", {
		"stage": "The main fight: `idle`, `arriving`, `fight` or `dead`", "point": "Where its boss arrives",
		"activate": "Calls the boss of the boss point", "rearm": "Makes the boss point usable again once its fight is over",
		"call_boss": "Starts one more fight anywhere; its id, or -1", "fights": "The ids of the fights that are on",
		"fight": "One fight as it stands, {} once it is over", "fight_of": "The id of the fight whose boss is in a slot",
		"end_fight": "Takes a fight's boss away with no reward", "is_boss": "Whether a slot holds a boss of any fight",
	}],
	"Evacuation": ["res://src/server/evacuation.gd", "`world.evacuation`", {
		"stage": "`none`, `charge`, `open`, `leaving`, `burning` or `over`", "start": "Brings the landing zone; `changes` to its `DEFAULTS`",
		"rules": "The numbers in use", "state": "What the static functions of the class take",
	}],
	"Stages": ["res://src/server/stages.gd", "`world.stages`", {
		"info": "The level being played: `seed`, `stage`, `planet`, `data`, `mode`, `options`",
	}],
	"Combat": ["res://src/server/combat.gd", "static, on the server", {
		"deal": "Damage with everything that belongs to it", "roll": "Whether a chance comes true, with the body's luck",
	}],
	"Effects": ["res://src/server/effects.gd", "static, on the server", {
		"apply": "", "stacks": "",
		"prolong": "Since API 1.27: lets the stacks an effect already has on a body last longer",
		"index_of": "Since API 1.27: the number an effect goes by in `Player.effects`",
	}],
	"Barriers": ["res://src/server/barriers.gd", "static, on the server", {"add": "", "amount": ""}],
	"EnemyAttacks": ["res://src/server/enemy_attacks.gd", "`world.enemy_attacks`", {
		"cast": "A telegraphed attack (EnemyAttackDef) from a place; `slot` -1: nobody's",
	}],
	"Director": ["res://src/server/director.gd", "`world.director`", {
		"max_enemies": "The most enemies alive at once", "credits": "What it has to spend",
		"alarms": "Its Alarms",
		"call_one": "Since API 1.27: spawns one of those it could buy now, for free; its slot, or -1",
	}],
	"Dials": ["res://src/shared/dials.gd", "static, on both sides; the server turns them", {
		"of": "What a dial stands at: the product of all who turn it, 1 by default",
		"set_value": "Turns one for one source; `world.set_dial` is the same", "limits": "Every dial -> [least, most]",
		"set_rule": "`world.set_rule` is the same", "reset_rule": "`world.reset_rule` is the same",
		"rules": "Every rule -> [default, least, most]",
	}],
	"RunOptions": ["res://src/shared/run_options.gd", "static, on both sides; the difficulty, modifiers and packs of the run", {
		"has": "Whether a modifier is on", "state": "`{difficulty, modifiers, packs_off}`: what was chosen; `packs_off`: the packs the server leaves out for everybody",
		"has_pack": "Whether this server has a pack in the run at all (since 1.20); a player may still leave it out",
	}],
	"IntroScreen": ["res://src/client/intro_screen.gd", "client; given to the `build` of `api.intro`", {
		"time": "Seconds gone", "length": "Seconds it lasts", "finish": "Ends it now",
	}],
	"EndingScreen": ["res://src/client/ending_screen.gd", "client; given to the `build` of `api.ending`, since API 1.22", {
		"time": "Seconds gone", "length": "Seconds it lasts", "finish": "Ends it now: the results come",
		"facts": "What happened in the run, as the `when` of `api.ending` is asked about",
	}],
	"SurfaceWalk": ["res://src/shared/surface_walk.gd", "static, on both sides; for a body with the stat `surface_walk`", {
		"normal": "Of the wall or ceiling it holds on to, or zero", "up": "Which way is up for the body",
		"leap": "Flies it straight on and onto what it meets, for `AbilityDef.predict`", "leaping": "Whether it does",
		"let_go": "Lets go of the surface",
	}],
	"WalkerRig": ["res://src/client/walker_rig.gd", "`player.rig`, on clients", {
		"fire": "Fires a turret, which takes the place of the one that is up", "muzzle": "Where the next shot leaves it",
		"slam": "Rears up and brings the front legs down", "jolt": "Shakes the body", "spin_for": "Seconds the barrels go on turning",
	}],
	"ModPatches": ["res://src/shared/mods/mod_patches.gd", "static, on both sides; the method patches of mods", {
		"of": "Which mods patch a method of a script, in load order",
	}],
	"PlayerMotor": ["res://src/shared/player_motor.gd", "static, on both sides", {
		"tuned": "One of `TUNING` for these stats", "burst": "A dash", "limit_speed": "Holds the speed down for a time",
		"next_blow": "The next blow of a combo", "carried": "Whether speed of a slide or jump carries the body",
		"move_direction": "Where the keys of a frame lead",
		"down": "Since API 1.21: whether a key of the game's (\"jump\", \"crouch\", \"sprint\"...) is down in a frame", "aim_origin": "The eye of the crosshair", "aim_dir": "Its direction",
	}],
}


## The declaration of `member` in `source`, on one line: "func after(seconds: float, fn: Callable) -> void"; "" if there
## is none. A variable is given without its value.
static func declaration(source: String, member: String) -> String:
	var told := RegEx.create_from_string("(?m)^(signal %s\\([^)]*\\))" % member).search(source)
	if told:
		return told.get_string(1)
	var re := RegEx.create_from_string("(?m)^((?:static )?func %s\\([^#]*?)\\s*:[ \\t]*(?:#.*)?$" % member)
	var m := re.search(source)
	if m:
		return RegEx.create_from_string("\\s+").sub(m.get_string(1), " ", true)
	m = RegEx.create_from_string("(?m)^var (%s)(?:\\s*:\\s*([A-Za-z][\\w\\[\\]]*))?(?:\\s*:?=\\s*([^#\\n]*))?" % member).search(source)
	if m == null:
		return ""
	return "var %s%s" % [member, ": " + m.get_string(2) if m.get_string(2) != "" else ""]


## The tables of docs/stable-api.md.
static func tables() -> String:
	var out := ""
	for type: String in LIST:
		var source := FileAccess.get_file_as_string(LIST[type][0])
		out += "\n### %s\n\n%s.\n\n| Member | |\n| --- | --- |\n" % [type, LIST[type][1].substr(0, 1).to_upper() + LIST[type][1].substr(1)]
		for member: String in LIST[type][2]:
			out += "| `%s` | %s |\n" % [declaration(source, member).replace("|", "\\|"), LIST[type][2][member]]
	return out
