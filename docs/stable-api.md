# What a mod can rely on

`api` in `mod.json` is the version of the game's interface a mod was written for, `major.minor`. While the first number
stays the same, these keep working:

- everything in `ModApi` (`api.*`) and the fields of the definitions it takes;
- the hooks of [modding.md](modding.md#hooks) and the keys of their contexts;
- the members listed here.

Everything else in the game's classes is reachable too, GDScript hides nothing, but it may change or go in any update. A
mod that needs such a thing (or replaces a script of the game, see `overrides`) has to be checked against each new version.
If something you need is missing here, ask for it to be added.

New things raise the second number; a change that can break a mod raises the first. For the game's developers: the list
is `StableApi.LIST`, `tools/gen_api_docs.gd` writes the tables below, and the test `stable_api` fails when the code no
longer matches them.

Only the server decides: change the state of the match there, not on a client. A slot of `EnemyWorld` is taken by
another enemy after the first one's death: compare `gen` before using one you kept.

The members below are also the safe ones to [patch](modding.md#patching-methods): a patch of any other method
works, but an update may rename or change it.

<!-- api:begin -->

### SyncedState

`api.synced(name)`, on server and clients.

| Member | |
| --- | --- |
| `signal changed(key: String, value: Variant, player: int)` | A value changed (`null`: the key is gone), on the server and as it arrives on a client |
| `func value(key: String, fallback: Variant = null, player: int = 0) -> Variant` | A copy of a value, `fallback` if there is none; `player` 0: the shared ones |
| `func values(player: int = 0) -> Dictionary` | A copy of a whole table |
| `func players() -> Array` | Peer ids with a table of their own |
| `func set_value(key: String, v: Variant, player: int = 0) -> bool` | Server: sets a value; false if it may not be or is too much |
| `func erase(key: String, player: int = 0) -> void` | Server: takes a key away |
| `func clear(player: int = 0) -> void` | Server: takes a whole table away |

### ModTimer

What `api.after` returns.

| Member | |
| --- | --- |
| `func cancel() -> void` | Stops it |
| `func is_active() -> bool` | Whether it will still be called |

### World

`ctx.world` of nearly every hook.

| Member | |
| --- | --- |
| `var is_server` | Whether this is the server's world |
| `var rng` | The server's random numbers |
| `var run_seed` | Seed of the run; since 1.30 each new run of a match has its own, unless the server was given --seed |
| `var run_time` | Seconds of the run, without pauses |
| `var tick` | Since API 1.32: the number of the server's step, for what is to happen once in one |
| `var run_over` | The run has ended, its result is on screen |
| `var enemies_frozen` | Server: enemies stand still (the console's `freeze`): a power of yours should too (since 1.30) |
| `var paused` | The match stands still |
| `var difficulty` | Grows from 1 (`difficulty.compute`) |
| `func gold_paid(amount: float) -> float` | Since API 1.32: what an amount of plain gold brings the party on this planet, with the rules and dials |
| `var friendly_fire` | Players hurt each other |
| `func shared_packs_off() -> Array` | Server, since 1.24: the card packs every player of the run leaves out; what they all share is drawn without them |
| `var counters` | Totals of the run, by name |
| `var players: Dictionary` | Peer id -> Player, on clients too |
| `var local_player: Player` | Client: this computer's Player, or null |
| `var level: Level` | The Level; another node after a change of level |
| `var enemies: EnemyWorld` | Server: EnemyWorld |
| `var director: Director` | Server: Director, which spawns the enemies |
| `var enemy_roles: EnemyRoles` | Server: EnemyRoles, the shields and auras of enemies |
| `var camps: Camps` | Server: Camps |
| `var projectiles: ProjectileWorld` | Server: ProjectileWorld |
| `var thrown: ThrownWeapons` | Server: ThrownWeapons |
| `var objects: MapObjects` | MapObjects |
| `var solids: Solids` | Solids: walls, doors, roofs put up during the run |
| `var platforms: Platforms` | Platforms: moving platforms and vehicles |
| `var entities: Entities` | Entities: turrets, payloads, totems and the like of mods |
| `var pickups: Pickups` | Pickups |
| `var experience: Experience` | The heroes' levels: `gain`, `needed`, `choose` (since 1.29) |
| `var variations: Variations` | What shards of dead stars make of the inborn abilities: `vary`, `change`, `open_to` (since 1.29) |
| `var pings: Pings` | Pings: the marks of the group |
| `var chat: Chat` | Chat, or null in a world without one |
| `var boss_fight: BossFight` | Server: BossFight |
| `var enemy_attacks: EnemyAttacks` | Server: EnemyAttacks |
| `var evacuation: Evacuation` | Server: Evacuation |
| `var flight` | Server: ShipFlight, the time aboard the ship between two planets (since 1.19) |
| `func in_flight() -> bool` | Whether the players are aboard the ship between two planets (since 1.19) |
| `var stages: Stages` | Server: Stages |
| `var journey: Journey` | Server: Journey, the way from planet to planet (since API 1.37) |
| `func level_info() -> Dictionary` | Since 1.21: the level being played, on both sides: `{"planet", "stage", "cleared", "seed", "time", "mode", ...}`, `time` being the second of the run at which it began |
| `var hud: Hud` | Client: the HUD, or null |
| `func set_dial(id: String, value: float, source: String = "mod") -> bool` | Server: turns a dial (Dials) for one source until the run ends; 1 takes it back |
| `func set_rule(id: String, value: float, source: String = "mod") -> bool` | Server: sets a rule (Dials) for one source until the run ends |
| `func reset_rule(id: String, source: String = "mod") -> bool` | Server: takes a source's value of a rule back |
| `func set_body(r: Dictionary, body: Dictionary) -> bool` | Server: the size and the pace of time of one body, as multipliers: `{"size": 2.0, "time": 0.5}` |
| `func size_of_player(peer: int) -> float` | How many times as big as usual a player's body is |
| `func set_look(ref: Dictionary, look_id: String, on: bool = true) -> bool` | Server: puts a look (`api.look`) on an enemy or a player, or takes it off (since 1.18) |
| `func looks_of(ref: Dictionary) -> PackedStringArray` | The ids of the looks a body wears (since 1.18) |
| `func after(seconds: float, fn: Callable) -> void` | Server: calls `fn` later in match time |
| `func push_event(e: Array) -> void` | Server: an effect for every client; may be lost |
| `func finish_run(won: bool, winners: Variant = null) -> void` | Server: ends the run; since 1.18 `winners` (a team id or peers) when only some have won |
| `func hostile(a: Dictionary, b: Dictionary) -> bool` | Since 1.18: whether the attacks of one body go for another and reach it |
| `func team_of(peer: int) -> String` | Since 1.18: the team of a player, "" for none |
| `func team_members(id: String) -> Array[int]` | Since 1.18: the peers of a team |
| `func set_team(peer: int, team_id: String) -> bool` | Server, since 1.18: puts a player into a team, "" into none |
| `func respawn(target: Dictionary, options: Dictionary = {}) -> bool` | Server, since 1.18: brings a dead player back after a countdown: `{"delay", "position", "health"}` |
| `func chain_bodies(shooter: Dictionary, from: Vector3, reach: float, jumps: int, skip: Array = []) -> Array[Dictionary]` | Server, since 1.18: `chain_targets` as body references, through hostile players too |
| `func change_level(wanted: Dictionary = {}) -> void` | Server: goes on to another level |
| `func revive_player(target: Dictionary, by: Dictionary = {"kind": "none"}, health_fraction := -1.0, in_place := false) -> bool` | Server: brings a dead player back |
| `var currencies: Currencies` | Currencies |
| `var objectives: Objectives` | Objectives |
| `func pass_item(from: Player, to: Player, item_id: String, count: int = 1) -> bool` | Server: hands items from one player to another; not a find |
| `func give_item(p: Player, item_id: String, count: int = 1) -> int` | Server: gives a player an item; since API 1.18 returns how many it took |
| `func take_refusal(p: Player, item_id: String, count: int = 1) -> String` | Server, since API 1.18: why a player could not be given an item now (translation key), or "" |
| `func spawn_ally(def_id: String, position: Vector3, owner: Dictionary = {}, options: Dictionary = {}) -> int` | Server: a new enemy that fights for the players, of an owner; its slot, or -1 |
| `func set_targeting(target: Dictionary, data: Dictionary, source: String) -> bool` | Server: hides a body from the enemies, or has it draw them more (stealth, taunt, decoy) |
| `func take_item(p: Player, item_id: String, count: int = 1) -> bool` | Server: takes copies of an item away from a player; false if they do not have so many |
| `func set_character(p: Player, character_id: String, keep_items := false) -> void` | Server: makes a player another character and tells every client; `keep_items` (since API 1.18): what it collected stays |
| `func set_modifier(ref: Dictionary, source: String, stats: Dictionary) -> bool` | Server, since API 1.18: stats a source adds to a player or enemy on top of its items |
| `func alive_player_count() -> int` | Players alive |
| `func alive_player_targets() -> Array` | Server: `[peer, position]` of every living player |
| `func call_tide(height: float, seconds: float = 6.0) -> bool` | Server: calls the sea to a height over some seconds; false on a level without a tide |
| `func release_tide(seconds: float = 8.0) -> bool` | Server: gives a called sea back to its clock |
| `func set_weather(id: String) -> bool` | Server, since API 1.21: brings a weather over the level and keeps it; "" gives the level its own back |
| `func current_at(feet: Vector3) -> Vector3` | Metres a second the water and the attacks under way drag whoever stands there |
| `func item_open(id: String) -> bool` | Server: whether a card may be given: not locked, or somebody in the match has earned it |
| `func evacuation_state() -> Dictionary` | The evacuation as this side knows it: its stage, landing zone and votes to fly home; since API 1.35 also where the zone is (`at`), how it ends (`end`), the boss point and who holds it (`hold_at`, `hold_radius`, `holding`, `holders`) |
| `func capture_input(id: String, what: Dictionary) -> void` | Client: takes the input from the game under an id: `{"move", "look", "actions", "cursor"}` |
| `func release_input(id: String) -> void` | Client: gives it back |
| `func set_pause(source: String, on: bool, reason_key: String = "") -> bool` | Server: a source holds the match still, or lets it go |
| `func play_scene(steps: Array, who: Variant = null, options: Dictionary = {}) -> int` | A cutscene or a dialogue; on a client for that client alone |
| `func stop_scene(id: int = 0) -> void` | Ends one scene, or all |
| `func host_peer() -> int` | The peer id of the host, 0 on a server that has none |
| `func run_player_count() -> int` | Players taking part in the run, the dead too |
| `func pick_enemy_spawn_point() -> Variant` | Server: a place out of the players' sight, or null |
| `func encode_ref(r: Dictionary) -> int` | A body reference as one number, for an event |
| `func decode_ref(code: int) -> Dictionary` | ... and back |
| `func ref_alive(r: Dictionary) -> bool` | Of a body reference: whether it lives |
| `func ref_invulnerable(r: Dictionary) -> bool` | ... whether nothing can hurt it now (since API 1.25) |
| `func ref_stats(r: Dictionary) -> Dictionary` | ... its stats |
| `func ref_max_health(r: Dictionary) -> float` | ... its full health (since 1.27) |
| `func ref_stacks(r: Dictionary, item_id: String, stat: String = "") -> int` | ... how many of an item it has; of an inborn one the level of one stat of it, if named (since 1.30) |
| `func ref_variation(r: Dictionary, root: String) -> String` | ... which of an inborn item and its variations it has, "" for none (since 1.29) |
| `func ref_level(r: Dictionary, ability: String, stat: String = "") -> int` | ... the level of an ability it has (since 1.29), of one of its `upgrades` if named (since 1.30) |
| `func stat_level(caster: Dictionary, ability: String, stat: String, level: int) -> int` | ... the level a `use` reads one of them at, given the level it was told (since 1.30) |
| `func ref_trigger(r: Dictionary, item_id: String, level: int = 0) -> ItemTriggers.Trigger` | ... an item of its as a trigger gets it, for what an ability does (since 1.29) |
| `func ref_pos(r: Dictionary) -> Vector3` | ... where its middle is |
| `func ref_aim(r: Dictionary) -> Dictionary` | ... from where and in what direction it aims |
| `func ref_heal(r: Dictionary, amount: float, source: Dictionary = {}, reason := "heal") -> void` | ... heals it ("heal.before"; `source` and `reason` since API 1.18) |
| `func restore_mana(r: Dictionary, amount: float, source: Dictionary = {}, reason := "restore") -> void` | ... gives it mana ("mana.before"; `source` and `reason` since API 1.18) |
| `func zone_point(r: Dictionary, reach: float) -> Vector3` | The ground an ability with a `zone` goes off on |
| `func aim_ray(origin: Vector3, dir: Vector3, max_range: float, shooter: Dictionary = {}, wide := 0.0) -> Dictionary` | The first thing along a ray, level or enemy |
| `func shot_ray(shooter: Dictionary, origin: Vector3, dir: Vector3, max_range: float, wide := 0.0) -> Dictionary` | The first thing a caster's shot hits |
| `func chain_targets(from: Vector3, reach: float, jumps: int, skip: Array = []) -> Array[int]` | Server: the enemies a chain of lightning runs through |
| `func melee_targets(p: Player, reach: float, half_angle: float) -> Array` | Enemies in front of a player; also breaks objects there |
| `func melee_bodies(p: Player, reach: float, half_angle: float) -> Array[Dictionary]` | The same as body references, players too with friendly fire |
| `func view_player() -> Player` | Client: the player the camera follows |
| `func fx_shot(p: Player, reach: float, look: String = "") -> void` | Client: a shot from the crosshair |
| `func fx_bolt(p: Player, reach: float, wide := 0.0) -> void` | Client: the ghost hand's bolt |
| `func fx_melee(p: Player, reach: float, half_angle: float, dir: Vector3, power: float, sound: String) -> int` | Client: a blow and what it hits |
| `func fx_throw(p: Player, projectile_id: String, speed_mult: float = 1.0, charge: float = 0.0) -> void` | Client: throws a projectile's model |
| `func fx_root() -> Node3D` | Client: the node effects hang on, for `Fx.play` |
| `func drawn_enemy(slot: int) -> Dictionary` | Client, since 1.19: an enemy as it is drawn now: `{"def_id", "position", "yaw", "size", "health"}`, or {}. Since 1.38, while it lies stretched out, `lying` is the middle of its body |
| `func boss_state(fight: int = 0) -> Dictionary` | Client, since 1.19: what it knows of a boss fight: `stage`, `def_id`, `slot`, `phase`, `hp`, `max_hp`, or {} |
| `func lay_body(def_id: String, clip: String, at: Vector3, yaw: float, since: float = 0.0, size: float = 0.0) -> EnemyCasts.Figure` | Client, since 1.35: the model of an enemy type laid in the world as a body of no enemy (what stays where something fell): it plays `clip` once, from `since` seconds into it, and holds its end until the level or the fight's state is gone. Move it by its `at` and `yaw`. `size`: times its model, 0 for the definition's own (a death view's `scale` keeps the size it died at). Null while the model is not loaded: ask again on a later frame |
| `func body_lies(body: EnemyCasts.Figure) -> bool` | Client, since 1.35: whether a body of `lay_body` is still there |
| `func leave_mark(mark_id: String, at: Vector3, size := Vector2.ZERO, yaw := 0.0) -> bool` | Client, since 1.19: leaves a mark (`api.ground_mark`) on the ground |
| `func vary_enemy_clip(slot: int, suffix: String) -> void` | Client, since 1.34: the clip of the attack an enemy is at goes on as `<clip><suffix>`, of the same length |
| `func attack_shown(id: int) -> bool` | Client, since 1.34: whether an attack is still shown, by the `id` its views are given |
| `func in_safe_scene(peer: int) -> bool` | Server, since 1.34: whether a player watches a scene that keeps its watchers safe |

### Fx

Client: visual effects by id, see `api.vfx`.

| Member | |
| --- | --- |
| `static func play(id: String, parent: Node3D, args: Dictionary = {}) -> Node` | Draws an effect, thinned like the game's |
| `static func show(id: String, parent: Node3D, args: Dictionary = {}) -> Node` | The same, without the thinning |
| `static func draw_builtin(id: String, parent: Node3D, args: Dictionary) -> Node` | The game's own drawing of an id |
| `static func color_of(id: String, normal: Color) -> Color` | The colour a mod gave an id |
| `static func damage_number(parent: Node3D, pos: Vector3, amount: float, crits: int, on_player: bool, dtype: String) -> void` |  |
| `static func tracer(parent: Node3D, from: Vector3, to: Vector3, shine: float = 1.0, id: String = "tracer") -> void` |  |
| `static func burst(parent: Node3D, pos: Vector3, kind: String, shine: float = 1.0) -> void` |  |
| `static func arcs(parent: Node3D, from: Vector3, targets: Array, shine: float = 1.0) -> void` |  |
| `static func impact(parent: Node3D, pos: Vector3, dir: Vector3, power: float, sparks: bool = true, shine: float = 1.0, id: String = "impact") -> void` |  |
| `static func shockwave(parent: Node3D, pos: Vector3, radius: float, shine: float = 1.0, id: String = "shockwave") -> void` |  |
| `static func ability(parent: Node3D, pos: Vector3, color: Color, shine: float = 1.0) -> void` |  |
| `static func treasure(parent: Node3D, pos: Vector3, color: Color, shine: float = 1.0) -> void` |  |

### Player

`world.players[id]`.

| Member | |
| --- | --- |
| `var peer_id` | Its id in `world.players` |
| `var player_name` |  |
| `var character` | CharacterDef id |
| `var alive` |  |
| `var hp` |  |
| `var mana` |  |
| `var gold` |  |
| `var items: Dictionary` | Item id -> count; change it with `world.give_item` |
| `var packs_off: Array` | Since API 1.24: the card packs this player leaves out for themself (ids); a client has its own player's only |
| `var stats: Dictionary` | Stat id -> value, computed |
| `func choice_of(ability: String) -> int` | Since API 1.38: which of an ability's `choices` it was used as last, from 0 on; on the server and for a client's own player |
| `func end_effect(e: int) -> void` | Server, since API 1.38: takes an effect (`Effects.index_of(id)`) off before its time |
| `var modifiers: Dictionary` | Since API 1.18: source -> {stat: value}, what `world.set_modifier` added; change it with that |
| `var motor` | State of the movement, see Movement |
| `var ability_state: Dictionary` | Ability id -> its charges and cooldown |
| `var yaw` | Where it looks, radians |
| `var pitch` |  |
| `var stance` | `"fly"`: the model flies instead of falling |
| `var visual: Node3D` | Client: the node of the model, or null |
| `func recompute_stats() -> void` | Computes the stats anew (`stats.compute`) |
| `func attack_speed() -> float` | Attacks per second relative to normal |
| `func size_scale() -> float` | How big its body is next to an ordinary one: `growth()` times its character's `size` |
| `func growth() -> float` | ... without the character's `size`: what the reach of its attacks grows by |
| `func time_rate() -> float` | How many times as fast as usual its own time runs |
| `func teleport(pos: Vector3) -> void` | Server: puts it elsewhere, without a glide |
| `func knock(push: Vector3) -> void` | Server: flings it, m/s |
| `func play_attack(heavy: bool) -> void` | Client: animations of the hero |
| `func play_swing(period: float, reach: float, half_angle: float, hit_sound: String) -> void` |  |
| `func play_throw(throw_time: float = ThrowLayer.RELEASE) -> void` |  |
| `func play_cast() -> bool` |  |
| `func play_animation(id: String) -> bool` | Client: a mod's animation by id, see `api.animation` |
| `func eye(at: Vector3 = position, toward: float = yaw) -> Vector3` | Where it aims from: the shoulder the camera turns round, on a wall too |
| `func middle() -> Vector3` | The middle of its body |
| `var rig: WalkerRig` | Client: the WalkerRig that moves a model with legs, or null |
| `func fire_turret(ability: String, power: float = 1.0, delay: float = 0.0) -> void` | Client: fires a turret of the rig |
| `func muzzle(fallback: Vector3) -> Vector3` | Client: where a shot leaves the rig's turret |
| `func hand_position(fallback: Vector3) -> Vector3` | Client: where its hand is |
| `func kick_camera(speed: Vector3) -> void` | Client: jolts the owner's camera |

### EnemyWorld

`world.enemies`; an enemy is a slot, an index of the arrays.

| Member | |
| --- | --- |
| `var size` | Slots in use, the free ones between them too |
| `var alive_count` |  |
| `var alive` | 1: the slot holds a living enemy |
| `var gen` | Changes when a slot is taken again: keep it with the slot |
| `var etype` | Index in `defs` |
| `var defs: Array[EnemyDef]` | EnemyDef by type |
| `var pos` |  |
| `var vel` |  |
| `var yaw` |  |
| `var hp` |  |
| `var max_hp` |  |
| `var items: Array[Dictionary]` | Item id -> count |
| `var stats: Array[Dictionary]` |  |
| `func spawn(def_id: String, at: Vector3, item_stacks: Dictionary = {}, hp_mult: float = 1.0, elite_id: String = "") -> int` | Places one; returns its slot, -1 if there is no such enemy |
| `func kill(i: int) -> void` | Removes one: no reward and no `enemy.killed` |
| `func add_items(i: int, extra: Dictionary) -> void` |  |
| `func elite_of(i: int) -> EliteDef` | Its EliteDef, or null |
| `func center_of(i: int) -> Vector3` | The middle of its body |
| `func core_at(i: int, y: float) -> Vector3` | Where a shot or a blow at a height meets its body, on its axis (since 1.19) |
| `func scale_of(i: int) -> float` | How many times as big as its type it is |
| `func time_of(i: int) -> float` | ... and as fast its own time runs |
| `func radius_of(i: int) -> float` |  |
| `func height_of(i: int) -> float` |  |
| `func knock(i: int, push: Vector3) -> void` | Shoves it, m/s |
| `func toss(i: int, push: Vector3) -> bool` | Flings it through the air, m/s, without hurting it; false for a boss or one still appearing |
| `func throw_at(i: int, at: Vector3, seconds: float) -> bool` | Throws it to a place, where it lands after so many seconds; false for a boss or one still appearing |
| `func hold(i: int, at: Vector3, seconds: float, pull: float = 0.0) -> bool` | Lifts it to a place in the air and holds it there for a time; false for a boss or one still appearing |
| `var appearing` | Seconds until it has come into the world, 0: it is there (since 1.19) |
| `func settle(i: int) -> void` | It is there at once, without appearing (since 1.19) |
| `func wake(i: int) -> void` | Looks at it again at the next step, however deep in a horde it is: after writing its `pos` or `vel` (since 1.19) |
| `func horde_after(peer: int) -> bool` | Whether so many are after this player that they are a horde (since 1.19) |
| `func nearest(p: Vector3, radius: float, count: int, exclude: Array = [], with_allies := false) -> Array[int]` | Slots round a point, nearest first; allies of the players only with friendly fire or if asked |
| `func set_side(i: int, side: String, owner_ref: Dictionary = {}) -> bool` | Says whom it fights for: "", "players" or a faction, and whose it is |
| `func side_of(i: int) -> String` | Whom it fights for |
| `func owner_of(i: int) -> Dictionary` | The body it belongs to |
| `func spared(i: int) -> bool` | Whether the players' attacks pass over it |
| `func hostile_count() -> int` | Living enemies that are not allies of the players |

### Alarms

`world.director.alarms`.

| Member | |
| --- | --- |
| `var raised: Array[String]` | Ids of the alarms that are up |
| `func raise(id: String, quiet: bool = false) -> bool` | Raises an alarm now, whatever the difficulty |
| `func allows(def: EnemyDef) -> bool` | Whether the director may buy an enemy |

### EnemyRoles

`world.enemy_roles`.

| Member | |
| --- | --- |
| `func guard_near(p: Vector3, reach: float, but: int = -1) -> int` | The nearest living shield bearer within a distance, -1 for none |
| `func covers(slot: int, shield: Dictionary, from: Vector3, at: Vector3, own: bool) -> bool` | Whether a shield bearer's shield stands between a hit and an enemy |

### Camps

`world.camps`.

| Member | |
| --- | --- |
| `var list: Array[Dictionary]` | The camps of the level |
| `func add(kind: String, center: Vector3) -> int` | Puts one more camp, from a camp.place handler |

### Level

`world.level`, on server and clients.

| Member | |
| --- | --- |
| `var rules: Dictionary` | What it was built by |
| `var layout: LevelGenerator` | LevelGenerator.Layout |
| `var map_half` | Half the side of the playable map, metres |
| `var outer_half` | ... and of the whole world |
| `var spawn_rect` | Where players appear (x, z) |
| `var target_rect` | The boss's site (x, z) |
| `func target_center() -> Vector3` |  |
| `func height_at(x: float, z: float) -> float` | The top of the ground and of what stands on it |
| `func ground_along(from: Vector3, x: float, z: float) -> float` | Since 1.25: the ground at (x, z) for a line that runs over it from a place: what is too high to step on does not count |
| `func is_water(x: float, z: float, margin: float = 0.0) -> bool` |  |
| `func ground_point(r: RandomNumberGenerator, room: float = 0.0) -> Vector3` | A dry free spot; `room` (since 1.19): with as many metres of fairly level open ground round it |
| `func chest_point(r: RandomNumberGenerator, high_share: float = 0.35) -> Vector3` | ... or, for a share of the calls, up on something |
| `func high_points() -> Array[Vector3]` | Tops that can be reached by jumping |
| `func player_spawn_point(r: RandomNumberGenerator) -> Vector3` |  |
| `func clamp_inside(p: Vector3, margin: float = 3.0) -> Vector3` |  |
| `func distance_outside(p: Vector3) -> float` | Metres past the border |
| `func light_fog(times: float) -> void` | Since 1.37: client: the fog past the border and the haze so many times as light as the planet's own; 1 puts it back |
| `func tint_picture(color: Color) -> void` | Since 1.37: client: the picture of the scene, sky too, multiplied by a colour; white puts it back |
| `func clear_fog(share: float, at: Vector3 = Vector3.ZERO) -> void` | Since 1.37: client: so much of the fog, 0 to 1, gone for the player, and of that past the border round `at`; 0 puts it back |
| `var weather: WeatherClock` | WeatherClock |
| `func in_roof(p: Vector3) -> bool` | Whether a point is inside something overhead: a roof, another box that is not walkable, or the vault |
| `func ceiling(x: float, z: float, tall: float) -> float` | Where the roof or vault over (x, z) begins for a body so tall to stay under; `INF` with none |
| `func has_roofs() -> bool` | Since 1.31: whether anything at all is overhead on this level |
| `func has_vault() -> bool` | Since 1.31: whether the level lies under a vault, a second height field over the ground |
| `func room(x: float, z: float) -> float` | Since 1.31: metres between the ground and the vault at (x, z), 0 or less in the rock; `INF` without a vault |
| `func into_open(p: Vector3, tall: float) -> Vector3` | Since 1.31: `p`, or the nearest place with room for a body so tall under the vault |
| `func open_spots() -> PackedVector3Array` | Since 1.31: under a vault, the places walked to from the spawn, one every 2 m; else empty |
| `func is_open(x: float, z: float) -> bool` | Since 1.31: whether (x, z) is walked to from the spawn and back; true without a vault |

### Hud

`world.hud` and `ctx.hud` of "hud.ready", on clients.

| Member | |
| --- | --- |
| `func part(part_name: String) -> HudPart` | A named part (HudPart), to hide, move, restyle or replace |
| `func part_names() -> PackedStringArray` | All the names |
| `func toast(text: String, color: Color = UiStyle.bone) -> void` | Shows a message at the top |
| `func add(part_name: String, control: Control, after: String = "") -> HudPart` | Adds a Control of a mod's own as a part, beside another or over the screen |

### HudPart

`world.hud.part(name)`.

| Member | |
| --- | --- |
| `var control: Control` | The game's own Control, to restyle |
| `var replacement: Control` | What a mod put in its place, or null |
| `var hidden` |  |
| `func hide() -> void` |  |
| `func show() -> void` |  |
| `func place(preset: Control.LayoutPreset, offset: Vector2 = Vector2.ZERO) -> void` | Pins it to a point of the screen |
| `func replace(c: Control) -> void` | Shows a Control of the mod's own instead |

### GroundTracks

`world.tracks`, on clients that draw; null elsewhere.

| Member | |
| --- | --- |
| `func leave(id: String, at: Vector3, size := Vector2.ZERO, yaw := 0.0, source := "", delay := 0.0, mirror := false) -> bool` | Leaves a mark (GroundMarkDef id) on the terrain; false if there is no ground near |

### WeatherClock

`world.level.weather`, on server and clients.

| Member | |
| --- | --- |
| `func at(time: float) -> Dictionary` | The weather at a time of the run (`world.run_time`): `weather`, `before`, `blend`, `from`, `to`, `n` |
| `func strikes(after: float, until: float) -> Array[Dictionary]` | The lightning between two times: `time`, `position`, `seed` |

### MapObjects

`world.objects`.

| Member | |
| --- | --- |
| `var list: Dictionary` | Id -> {id, pos, kind, used} |
| `func add(kind: String, pos: Vector3) -> int` | Server: places one, at any time |
| `func nearest(pos: Vector3, max_dist: float = 0.0) -> Dictionary` | The nearest unused one, or {} |
| `func strike_ray(p: Player, from: Vector3, to: Vector3) -> void` | Server: a player's hit breaks what is on the line |
| `func cost_of(object: Dictionary, p: Player = null) -> int` | The price of an object, before hooks; since API 1.30 `cost_of(object, player)` is that player's |
| `static func health_share(object: Dictionary) -> float` | The share of current health the next try asks |
| `static func health_price(hp: float, share: float) -> float` | ... and the points of it |
| `func complete(object: Dictionary, p: Player = null) -> void` | Server: hands out the reward of a deferred deal |
| `func refresh(object: Dictionary) -> void` | Server: sends an object's `state` to the clients |
| `func tell(peer: int, object: Dictionary, key: String, values: Array = []) -> void` | Server: a short line on one player's screen, or everyone's |
| `func remove(id: int) -> void` | Server: takes one off the map |
| `func price_of(p: Player, object: Dictionary) -> Dictionary` | `{currency, price}` for a player ("object.price") |
| `func roll_item(tier: String, weights: Dictionary, without: Array = [], player: Player = null) -> String` | Server: draws an item as a chest would: from the packs of `player`, without one from those anybody has on |
| `func move(id: int, to: Vector3, seconds: float) -> void` | Server: moves one to a place over some seconds |

### Pings

`world.pings`, on server and clients.

| Member | |
| --- | --- |
| `var list: Dictionary` | Id -> {id, owner, name, color, kind, ref, position, data, claims, until} |
| `func mark(kind: String, position: Vector3, ref: String = "", data: Dictionary = {}, by: String = "", seconds: float = -1.0) -> int` | Server: a mark of the game's or a mod's own, seen by everyone; returns its id |
| `func remove(id: int) -> void` | Server: takes one away |
| `func press(peer: int, origin: Vector3, dir: Vector3) -> int` | Server: what a player's press of the key does |
| `func position_of(mark: Dictionary) -> Vector3` | Where a mark is now |
| `func label_of(mark: Dictionary) -> String` | Its words, on a client |
| `static func color_of(mark: Dictionary) -> Color` | The colour it is drawn with |
| `static func along(origin: Vector3, dir: Vector3, center: Vector3, radius: float) -> float` | For a kind's `find`: how far along the ray a point lies, -1 if the ray passes it by |
| `func enemy_spot(slot: int, gen: int) -> Variant` | Where the feet of an enemy are, or null once it is gone |
| `func boss_waits() -> bool` | Whether the boss has not been called yet |

### Chat

`world.chat`, on server and clients.

| Member | |
| --- | --- |
| `func system(key: String, values: Array = [], but: int = 0) -> void` | Server: a notice to everyone, a translation key and what fills its "%s" |
| `func tell(peer: int, key: String, values: Array = []) -> void` | ... to one player |
| `func say(peer: int, text: String, team_only: bool = false) -> bool` | Server: a line as if the player had typed it (since 1.18 optionally for their team only) |
| `func say_phrase(peer: int, id: String, team_only: bool = false) -> bool` | Server: ... a quick phrase |
| `func note(text: String, failed: bool = false) -> void` | Client: a line only this computer sees |
| `var lines: Array[Dictionary]` | Client: what is in the chat, oldest first |
| `func is_muted(player_name: String) -> bool` | Client: whether this computer mutes a player |
| `static func clean(text: String) -> String` | A text without control and formatting characters |

### Pickups

`world.pickups`.

| Member | |
| --- | --- |
| `var list: Dictionary` | Id -> {id, item, pos} |
| `func nearest(pos: Vector3, max_dist: float = MapObjects.RANGE) -> Dictionary` |  |
| `func launch(item_id: String, from: Vector3, opener: Player, clear: float = 0.0) -> void` | Server: throws an item out of something for `opener` |
| `static func can_drop(character_id: String, item_id: String) -> bool` | Whether an item may be dropped or handed over |
| `func place(item_id: String, at: Vector3) -> int` | Server: puts an item on the ground, without a player; returns its id, -1 if there is no such item |
| `func remove(id: int) -> void` | Server: takes one away |

### Solids

`world.solids`, on server and clients.

| Member | |
| --- | --- |
| `var list: Dictionary` | Id -> {id, center, size, yaw, color, model, walkable, players, open, data} |
| `func add(d: Dictionary) -> int` | Server: puts a box into the level; returns its id |
| `func remove(id: int) -> void` | Server: takes it away |
| `func open(id: int, is_open_now: bool = true) -> void` | Server: a door: opens it, or shuts it again |
| `func is_open(id: int) -> bool` |  |

### Platforms

`world.platforms`, on server and clients.

| Member | |
| --- | --- |
| `var list: Dictionary` | Id -> {id, size, shape, color, model, data, seats, exit_jump, turn_view, drive, driver, state} |
| `func add(d: Dictionary) -> int` | Server: puts a moving platform into the level; returns its id |
| `func remove(id: int) -> void` | Server: takes it away |
| `func set_path(id: int, path: Variant, options: Dictionary = {}) -> bool` | Server: another way to go |
| `func stop(id: int, at: float = -1.0) -> bool` | Server: stops it |
| `func pose(id: int, time: float = -1.0) -> Transform3D` | Where it is at a time of the run |
| `func velocity_at(id: int, at: Vector3, time: float = -1.0) -> Vector3` | How fast a point of it moves |
| `func under(at: Vector3, slack: float = 0.25, beyond: float = 0.3, time: float = -1.0) -> int` | The platform whose top is at a point, -1 for none |
| `func sit(id: int, who: Variant, seat: int = -1) -> bool` | Server: seats a player |
| `func drive(id: int, who: Variant) -> bool` | Server: gives a player the wheel of a vehicle; 0: nobody |
| `func leave(who: Variant) -> void` | Server: gets a player off their seat |
| `func driver_of(id: int) -> int` | Peer id of the driver, 0 for none |

### Entities

`world.entities`, on server and clients (since API 1.18).

| Member | |
| --- | --- |
| `var list: Dictionary` | Id -> {id, def, position, yaw, side, team, owner, health, max_health, state, memory, left, keep, moving} |
| `func spawn(def_id: String, position: Vector3, options: Dictionary = {}) -> int` | Server: a new one; returns its id, -1 for none |
| `func remove(id: int, reason: String = "removed") -> bool` | Server: takes it away |
| `func info(id: int) -> Dictionary` | The entity, {} for none |
| `func near(position: Vector3, reach: float, filter: Callable = Callable()) -> Array[int]` | Ids within reach of a point, the nearest first |
| `func move(id: int, to: Vector3, seconds: float = -1.0) -> bool` | Server: takes it somewhere over a time |
| `func turn(id: int, yaw: float) -> bool` | Server: faces it |
| `func set_state(id: int, state: Dictionary) -> bool` | Server: replaces its state, which the clients get |
| `func hurt(id: int, amount: float, attacker: Dictionary = {}, type: String = "pure") -> float` | Server: damages it; the health it took |
| `func count() -> int` | How many there are |
| `static func ref(id: int) -> Dictionary` | Its body reference |
| `static func def_of(entity: Dictionary) -> EntityDef` | Its EntityDef |

### Currencies

`world.currencies`.

| Member | |
| --- | --- |
| `func of(p: Player, id: String) -> float` | What a player has |
| `func add(p: Player, id: String, amount: float, reason: String = "", from: Vector3 = Vector3.INF) -> float` | Server: pays a player ("currency.gain") |
| `func spend(p: Player, id: String, amount: float) -> bool` | Server: takes it; false if they have less |

### Objectives

`world.objectives`.

| Member | |
| --- | --- |
| `var list: Dictionary` | Id -> the objective's fields |
| `func set_objective(id: String, fields: Dictionary) -> void` | Server: adds or changes one |
| `func remove(id: String) -> void` | Server |
| `func sorted() -> Array[String]` | Ids in their order |
| `func text_of(id: String) -> String` | One as words |

### ModScreen

`ModScreen.open(id)` and the `screen` of its `build`.

| Member | |
| --- | --- |
| `static func open(p_id: String, p_data: Dictionary = {}) -> ModScreen` | Shows a page registered with `api.screen` |
| `static func find(p_id: String) -> ModScreen` | The open one, or null |
| `static func close_screen(p_id: String = "") -> void` | Closes one, or all |
| `func close() -> void` |  |
| `func refresh(p_data: Dictionary) -> void` | Builds its body again with new data |
| `var data: Dictionary` |  |
| `var kind` | "modal", "panel" or "full" |

### Abilities

Static.

| Member | |
| --- | --- |
| `static func held(frame: Array, id: String) -> bool` | Whether an ability's key is down in an input frame |
| `static func index_of(id: String) -> int` |  |
| `static func cost_of(def: AbilityDef, stats: Dictionary, level: int = 1) -> float` | Since API 1.18: the mana a use costs a body with these stats; since API 1.32 at the `level` of the ability's `mana_cost`, if its `upgrades` name one |
| `static func cooldown_of(def: AbilityDef, stats: Dictionary, level: int = 1) -> float` | Since API 1.18: the seconds a charge takes to come back to it |
| `static func recharge_length(s: Array, def: AbilityDef) -> float` | Since API 1.18: how long the recharge of an entry of `ability_state` takes |

### ProjectileWorld

`world.projectiles`.

| Member | |
| --- | --- |
| `func spawn(def_id: String, shooter: Dictionary, from: Vector3, velocity: Vector3, p_damage: float, p_data: Dictionary = {}) -> int` | Fires one |
| `func explode(shooter: Dictionary, hits_enemies: bool, at: Vector3, radius: float, p_damage: float, damage_type: String = "physical", proc: float = 0.0, color: Color = Color(1.0, 0.5, 0.15), look: String = "") -> Array[Dictionary]` | Damage to all in a radius |
| `func hostile_near(body: Dictionary, at: Vector3, radius: float, most: int = 1) -> Array[int]` | Since API 1.27: the ids of the shots in the air that could hurt a body, the nearest first |
| `func shoot_down(id: int) -> Vector3` | Since API 1.27: takes one out of the air; where it was |

### ThrownWeapons

`world.thrown`.

| Member | |
| --- | --- |
| `func launch(p: Player, ability_id: String, projectile_id: String, on_hit: Callable, charge: float = 0.0) -> void` | Throws a weapon that has to be fetched back |
| `func out(peer: int) -> bool` | Whether something of a player's is out there |

### BossFight

`world.boss_fight`.

| Member | |
| --- | --- |
| `var stage: String` | The main fight: `idle`, `arriving`, `fight` or `dead` |
| `func point() -> Vector3` | Where its boss arrives |
| `func activate(by: Dictionary, who: String = "") -> bool` | Calls the boss of the boss point |
| `func rearm() -> bool` | Makes the boss point usable again once its fight is over |
| `func call_boss(p_def_id: String, at: Vector3, options: Dictionary = {}) -> int` | Starts one more fight anywhere; its id, or -1 |
| `func fights() -> Array[int]` | The ids of the fights that are on |
| `func fight(p_id: int) -> Dictionary` | One fight as it stands, {} once it is over |
| `func fight_of(p_slot: int) -> int` | The id of the fight whose boss is in a slot |
| `func end_fight(p_id: int) -> bool` | Takes a fight's boss away with no reward |
| `func is_boss(p_slot: int) -> bool` | Whether a slot holds a boss of any fight |

### Evacuation

`world.evacuation`.

| Member | |
| --- | --- |
| `var stage` | `none`, `charge`, `open`, `leaving`, `burning` or `over` |
| `func start(at: Vector3, changes: Dictionary = {}) -> void` | Brings the landing zone; `changes` to its `DEFAULTS` |
| `var rules: Dictionary` | The numbers in use |
| `func state() -> Dictionary` | What the static functions of the class take |

### Stages

`world.stages`.

| Member | |
| --- | --- |
| `var info: Dictionary` | The level being played: `seed`, `stage`, `planet`, `data`, `mode`, `options` |

### Journey

`world.journey`, since API 1.37.

| Member | |
| --- | --- |
| `func can_cross() -> bool` | Whether the party is still on the planet and may leave it by a way of its own |
| `func cross(planet: String) -> bool` | Takes everybody to `planet` as the next stage at once, without the ship: the planet left does not burn and does not count as cleared |
| `func expect(planet: String) -> void` | Begins to work out the planet of a `cross` that is soon to come, which then takes less time |

### Combat

Static, on the server.

| Member | |
| --- | --- |
| `static func deal(world: World, attacker: Dictionary, target: Dictionary, amount: float, dtype: String, proc: float = 1.0, tags: Dictionary = {}) -> Dictionary` | Damage with everything that belongs to it |
| `static func roll(world: World, attacker: Dictionary, chance: float) -> bool` | Whether a chance comes true, with the body's luck |
| `static func lifesteal_room(world: World, body: Dictionary, amount: float) -> float` | Since API 1.32: what of an amount of lifesteal the rule "lifesteal_cap" lets a body have now; it is used up |

### Effects

Static, on the server.

| Member | |
| --- | --- |
| `static func apply(world: World, source: Dictionary, target: Dictionary, id: String, duration: float = -1.0, power: float = 1.0, stacks: int = 1, item: String = "") -> bool` |  |
| `static func stacks(world: World, body: Dictionary, id: String) -> int` |  |
| `static func prolong(world: World, target: Dictionary, id: String, duration: float) -> void` | Since API 1.27: lets the stacks an effect already has on a body last longer |
| `static func index_of(id: String) -> int` | Since API 1.27: the number an effect goes by in `Player.effects` |
| `static func power_on(world: World, body: Dictionary, id: String) -> float` | Since API 1.32: the power summed over the stacks of an effect on a body, 0 without it |
| `static func lasting(world: World, target: Dictionary, id: String, duration: float) -> float` | Since API 1.32: how long that many seconds of an effect last on a body, its "control_resist" counted |
| `static func piled(def: EffectDef, had: int, sum: float, stacks: int, power: float) -> float` | Since API 1.32: the power of a pile of stacks after more of them |
| `static func lasts(def: EffectDef, had: int, sum: float, stacks: int, power: float) -> bool` | Since API 1.32: whether an application makes the pile last from now |

### Barriers

Static, on the server.

| Member | |
| --- | --- |
| `static func add(world: World, target: Dictionary, amount: float, type: String = "any", duration: float = DURATION) -> bool` |  |
| `static func amount(world: World, body: Dictionary, type: String = "") -> float` |  |

### EnemyAttacks

`world.enemy_attacks`.

| Member | |
| --- | --- |
| `func cast(def: EnemyAttackDef, slot: int, from: Vector3, size: float = 1.0, foe: int = 0) -> bool` | A telegraphed attack (EnemyAttackDef) from a place; `slot` -1: nobody's; with a target's code in `foe` it goes where they will be as it lands (since 1.31) |
| `func aims_at() -> Array` | For a shape's `aim`: the living players as [[peer, feet], ...], where they will be as the blow lands when a boss means it so (since 1.31) |

### Director

`world.director`.

| Member | |
| --- | --- |
| `var max_enemies` | The most enemies alive at once |
| `var credits` | What it has to spend |
| `var alarms: Alarms` | Its Alarms |
| `func call_one(at: Vector3, elite: bool = false) -> int` | Since API 1.27: spawns one of those it could buy now, for free; its slot, or -1 |

### Dials

Static, on both sides; the server turns them.

| Member | |
| --- | --- |
| `static func of(id: String) -> float` | What a dial stands at: the product of all who turn it, 1 by default |
| `static func set_value(id: String, value: float, source: String = "mod") -> bool` | Turns one for one source; `world.set_dial` is the same |
| `static func limits() -> Dictionary` | Every dial -> [least, most] |
| `static func set_rule(id: String, value: float, source: String = "mod") -> bool` | `world.set_rule` is the same |
| `static func reset_rule(id: String, source: String = "mod") -> bool` | `world.reset_rule` is the same |
| `static func rules() -> Dictionary` | Every rule -> [default, least, most] |

### RunOptions

Static, on both sides; the difficulty, modifiers and packs of the run.

| Member | |
| --- | --- |
| `static func has(modifier: String) -> bool` | Whether a modifier is on |
| `static func state() -> Dictionary` | `{difficulty, modifiers, packs_off}`: what was chosen; `packs_off`: the packs the server leaves out for everybody |
| `static func has_pack(pack: String) -> bool` | Whether this server has a pack in the run at all (since 1.20); a player may still leave it out |

### IntroScreen

Client; given to the `build` of `api.intro`.

| Member | |
| --- | --- |
| `var time` | Seconds gone |
| `var length` | Seconds it lasts |
| `func finish() -> void` | Ends it now |

### EndingScreen

Client; given to the `build` of `api.ending`, since API 1.22.

| Member | |
| --- | --- |
| `var time` | Seconds gone |
| `var length` | Seconds it lasts |
| `func finish() -> void` | Ends it now: the results come |
| `var facts: Dictionary` | What happened in the run, as the `when` of `api.ending` is asked about |

### SurfaceWalk

Static, on both sides; for a body with the stat `surface_walk`.

| Member | |
| --- | --- |
| `static func normal(motor: Dictionary) -> Vector3` | Of the wall or ceiling it holds on to, or zero |
| `static func up(motor: Dictionary) -> Vector3` | Which way is up for the body |
| `static func leap(motor: Dictionary, direction: Vector3, speed: float, time: float) -> void` | Flies it straight on and onto what it meets, for `AbilityDef.predict` |
| `static func leaping(motor: Dictionary) -> bool` | Whether it does |
| `static func let_go(motor: Dictionary) -> void` | Lets go of the surface |

### WalkerRig

`player.rig`, on clients.

| Member | |
| --- | --- |
| `func fire(ability: String, power: float = 1.0, delay: float = 0.0, any: bool = false) -> void` | Fires a turret, which takes the place of the one that is up |
| `func muzzle(fallback: Vector3) -> Vector3` | Where the next shot leaves it |
| `func slam(ability: String = "") -> void` | Rears up and brings the front legs down |
| `func jolt(way: Vector3, power: float) -> void` | Shakes the body |
| `var spin_for` | Seconds the barrels go on turning |

### ModPatches

Static, on both sides; the method patches of mods.

| Member | |
| --- | --- |
| `static func of(path: String, method: String) -> PackedStringArray` | Which mods patch a method of a script, in load order |

### PlayerMotor

Static, on both sides.

| Member | |
| --- | --- |
| `static func tuned(stats: Dictionary, key: String) -> float` | One of `TUNING` for these stats |
| `static func burst(state: Dictionary, direction: Vector3, speed: float, time: float, hover: bool = false, windup: float = 0.0) -> void` | A dash |
| `static func limit_speed(state: Dictionary, speed: float, time: float) -> void` | Holds the speed down for a time |
| `static func next_blow(state: Dictionary, blows: int) -> void` | The next blow of a combo |
| `static func carried(state: Dictionary) -> bool` | Whether speed of a slide or jump carries the body |
| `static func move_direction(frame: Array) -> Vector3` | Where the keys of a frame lead |
| `static func down(frame: Array, key: String) -> bool` | Since API 1.21: whether a key of the game's ("jump", "crouch", "sprint"...) is down in a frame |
| `static func aim_origin(pos: Vector3, yaw: float, size: float = 1.0) -> Vector3` | The eye of the crosshair |
| `static func aim_dir(yaw: float, pitch: float) -> Vector3` | Its direction |

<!-- api:end -->
