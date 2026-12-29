class_name EnemyDef
extends RefCounted
## An enemy body. Its abilities beyond the basic attack come from items, like for players.

var id := ""
var name_key := ""
var health := 50.0
var speed := 5.0
var damage := 8.0
var attack_range := 1.6
var attack_cooldown := 1.0
## Collision/hit radius and height, metres.
var radius := 0.5
var height := 0.8
## Director credits needed to spawn one.
var cost := 8.0
## Currency dropped on death, before difficulty scaling.
var gold := 4.0
## Experience its death gives each hero (Experience). By default as much as its gold.
var xp := 4.0
## Director won't spawn it below this difficulty.
var min_difficulty := 1.0
var weight := 1.0
var color := Color(0.4, 1.0, 0.3)
## .glb built like tools/blender/build_models.py does (materials "body" and "neon"), scaled to height.
## A path relative to the mod folder; empty draws a plain prism. An animated model (<model>.anim.json
## beside it) also times the attack: the hit lands, or the projectile leaves from the attack clip's socket,
## at the socket's time (tools/blender/ANIMATION.md).
var model := ""
## Percent cut from the duration of control effects (bosses, elites). Damage over time is unaffected.
var control_resist := 0.0
## Stat id -> value it has of its own, on top of the stat's default: {"armor": 5, "frost_resist": 50}.
var stats: Dictionary = {}
## How hard it is to push, against a weapon's blow: 1 a spider. Up to EnemyShoves.LIGHT_MASS it can be lifted and
## its attack interrupted. 0: by the size of its body. Bosses are never moved.
var mass := 0.0
## Ranged attack: id of a ProjectileDef fired instead of hitting in melee ("" = melee).
var projectile := ""
## A ranged enemy tries to stay this far from its target, metres (0 = 70% of attack_range).
var preferred_range := 0.0
## Aim error, degrees.
var spread := 0.0
## A sea creature: the sea of a planet with a tide does not slow it.
var tide_proof := false
## > 0: flies this high above the ground and over walls.
var fly_height := 0.0
## Sound ids (SoundDef) played where it attacks (melee or a shot) and where it dies; "" for none.
var attack_sound := ""
var death_sound := ""
## What its steps leave on the ground, and its body where it burns away (GroundMarkDef ids).
var tracks := ""
var remains := ""
## How its body goes when it dies: "" plays the model's own `death` clip, or without one burns it away like paper;
## "burn" burns it even so; "none" removes it at once; anything else is the name of a clip to play instead.
var death := ""
## How it bears itself as it is worn down: shares of its full health, highest first ([0.66, 0.33]). Under the first of
## them its movement takes the clips "<state>@2" ("idle@2", "walk@2"), under the second "<state>@3", and so on; a clip
## the model lacks falls back to a lower bearing, then to "<state>". Each change for the worse plays its "roar", if it
## has one. Looks only.
var bearings: Array = []
## A light inside it that rises before its blows: how bright the "charge*" materials of its model are, as a share of
## the colour they are made with. {"rest": [0.35, 0.8, 1.3], "peak": 2.6}: at rest by bearing (the last stands for all
## further), and at the top of a telegraphed attack's windup or a roar. Empty: the materials are as made. Looks only.
var charge: Dictionary = {}
## func(world: World, death: Dictionary) -> bool. Clients, looks only: draws the death itself. True: nothing else is
## shown of the body. `death` holds "def_id", "position" (the feet), "yaw", "scale" and "elite" (id or empty).
var death_view := Callable()
## func(world: World, info: Dictionary) -> Node3D. Clients, looks only: the enemy is drawn as this node instead of
## `model` (docs/modding.md, "A node of your own"); a ready one is api.model_view.
var view := Callable()
## At most this many of the type are nodes of `view` at once, the nearest within `view_range` metres of the camera;
## the others are drawn from `model`.
var view_limit := 48
var view_range := 45.0
## Walks up and down walls of any height instead of being blocked by them (spiders). It also climbs over the
## enemies in its way, crowds and bigger bodies alike, and rides on their backs: a pressing horde piles up.
var climbs := false
## > 0: cannot climb but leaps, up to this many metres, onto a ledge or the back of an enemy in its way,
## and runs on over the crowd's backs towards its target.
var jump_height := 0.0
## > 0: it neither climbs nor leaps by nature, but held up by a body in its way it scrambles or hops over it, if that
## back is no higher than this above its feet, metres. 0 (and no `climbs` or `jump_height`): it steps round, or shoves a
## much lighter one aside.
var hop := 0.0
## A melee climber leaps this far (m) at a player hanging within it, or down onto one below. 0: never.
var pounce := 0.0
## Not empty: a boss, never rolled by the director (BossFight brings it when the boss point is activated).
## {"phases": [{"below": share of health the phase starts under, "items": {item id: copies}, "name_key"}],
## "health_per_player", "health_per_difficulty": extra health per further player / point of difficulty,
## "health_difficulty_power": those points above 1 are taken to this power first (1),
## "arrival": EnemyAttackDef id of the blow it arrives with, "director_rate": the director's pace meanwhile,
## "finale": what its death leads to, "victory" or "evacuation" (hook "finale.start"), "evacuation": changes to
## Evacuation.defaults, "line_key": the line shown as it arrives, "arrival_tide" and a phase's "tide": where it calls
## the sea (BossFight.tide_height), "drops": {item id: copies each living player gets when it dies},
## "chains": {attack id: [the attacks it goes on with after that one, almost without a rest]} (BossMind),
## "nature": how it fights with a head (mods/core/warband/bosses.gd),
## "mini": true for a mini-boss, "sleeps": {"planet", "clip", "wake", "every"}: at that planet's point, while a solid
## marked {"sleeper": id, "at": point} stands, its figure lies there (BossView), and the arrival begins with the clip "wake"}
## A mini-boss is bought by the director and guards camps like any enemy; wherever it appears it begins a fight of its
## own (BossFight) with its phases and a small bar, without boss point, announcement, music or finale.
var boss: Dictionary = {}
## Whose side it fights on, for the alarm (AlarmDef): the director buys a faction an alarm wakes only after that alarm.
## "" is never held back.
var faction := ""
## Whom it fights for as it spawns (EnemyWorld.set_side): "" against the players, "players" with them, anything else
## a faction of its own, hostile to all the rest. Not `faction`, which only the alarms read. A boss takes no side.
var side := ""
## Not empty: water matters to it. {"speed": share of its speed kept standing in water or the tide, instead of what the
## tide leaves everyone, "dry": share kept on dry ground, "effect": EffectDef id it is under while it stands in water,
## "tide": also under it wherever it is while the sea is coming or in}
var water: Dictionary = {}
## Not empty: it carries a shield (EnemyRoles). Direct hits of players that come from its front, at it or at enemies
## close behind it, are weakened. {"angle": half angle of the front, degrees, "width": of the shield, metres, "reach": how
## far behind it others are covered, metres, "reduction": share of the damage taken off, "sound", "vfx": effect id,
## "look": what that effect is told (color, size, duration)}
var guard: Dictionary = {}
## Not empty: now and then it helps the enemies round it (EnemyRoles). {"every": seconds, "radius": metres, "count":
## at most so many, "heal": share of their full health, "effect": EffectDef id, "duration": seconds, "sound", "vfx",
## "look", as for a guard}
var aura: Dictionary = {}
## How it goes about a player on its way and round them (EnemyTactics): {} for the game's way, "none" or false for none
## (straight at them, as a behaviour decides otherwise). "moods": {mood id: weight} instead of the moods' own weights,
## "time": how many times as long its moods last, "flee": chance to run off when charged (the rule "enemy_flee_chance"),
## "swarm": share of its kind that goes by a swarm's plan, "roles": {"press", "flank", "hold"} shares of those, "bend": how
## crooked its paths are (1 as usual, 0 straight).
var tactics: Variant = {}
## A swarming kind (SwarmMind): near others of such kinds after the same player it comes under one mind with them, and
## they move as a flock. false (the game's way for the rest), true, or how it flocks: {"cohesion": how strongly it keeps
## to its half of the swarm, "align": how much it goes the way the others go, "wander": its own weaving, "wings": how far
## the swarm opens to both sides as it closes in}, each 1 as usual.
var flock: Variant = false
## Whether it thinks like the rest of the game's enemies (mods/core/warband): in squads, dodging, leading its shots; a boss
## chooses its attacks. false: it goes by its own `behavior`, `flock` and `tactics` alone, and nobody counts on it. Unless
## said, it does if the definition names neither a `flock` nor `tactics`, which would mean nothing to it.
var warband := true
## func(turn: EnemyTurn) -> bool. Server only: decides where the enemy goes and what it does, at every update of it
## while a player lives. False leaves this update to the game's own behaviour.
var behavior := Callable()
## Whether `behavior` keeps to itself, so that a busy server may ask it on several processor cores at once: it only reads the
## match, writes nothing but the turn and its memory, throws no dice, calls no hooks and touches no nodes. What it does it
## does by the turn's attack(), cast() and use_ability(), which then answer whether it is ready, and it happens right after.
## One that breaks this can crash the server. Said of the `behavior` of that moment: another one put in its place later has
## promised nothing.
var behavior_apart := false:
	set(value):
		behavior_apart = value
		_apart = behavior
## How it comes into the world (EnemyAppear): {} for the game's way, {"time": seconds (0: simply there), "effect":
## effect id, "sound": sound id; "" for none}; "none" and false are read as {"time": 0}. A model with a one-shot clip
## "appear" plays it, and its length is the time unless one is given here. Bosses never appear this way.
var appear: Dictionary = {}
var mod_id := ""
## The behaviour that behavior_apart was said of.
var _apart := Callable()


## Whether it is a mini-boss (`boss` "mini").
func is_mini() -> bool:
	return bool(boss.get("mini", false))


## How many times as big as its numbers one of the type is as it comes: its own "size_pct" (`stats`) and the dial. One that
## stands in the world may have grown since: EnemyWorld.scale_of.
func size_scale() -> float:
	return EnemyCodec.fit(maxf(1.0 + float(stats.get("size_pct", 0.0)) / 100.0, 0.0)) * Dials.of("enemy_size")


## Whether the director may buy it: anything but a boss that waits for its boss point or a call.
func bought() -> bool:
	return boss.is_empty() or is_mini()


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	name_key = str(d.get("name_key", "ENEMY_" + id.to_upper()))
	health = float(d.get("health", health))
	speed = float(d.get("speed", speed))
	damage = float(d.get("damage", damage))
	attack_range = float(d.get("attack_range", attack_range))
	attack_cooldown = float(d.get("attack_cooldown", attack_cooldown))
	radius = float(d.get("radius", radius))
	height = float(d.get("height", height))
	cost = float(d.get("cost", cost))
	gold = float(d.get("gold", gold))
	xp = maxf(float(d.get("xp", gold)), 0.0)
	min_difficulty = float(d.get("min_difficulty", min_difficulty))
	weight = float(d.get("weight", weight))
	color = d.get("color", color)
	model = str(d.get("model", model))
	control_resist = float(d.get("control_resist", control_resist))
	stats = d.get("stats", {})
	mass = maxf(float(d.get("mass", mass)), 0.0)
	projectile = str(d.get("projectile", projectile))
	preferred_range = float(d.get("preferred_range", preferred_range))
	spread = float(d.get("spread", spread))
	tide_proof = bool(d.get("tide_proof", tide_proof))
	fly_height = float(d.get("fly_height", fly_height))
	attack_sound = str(d.get("attack_sound", attack_sound))
	death_sound = str(d.get("death_sound", death_sound))
	tracks = str(d.get("tracks", tracks))
	remains = str(d.get("remains", remains))
	death = str(d.get("death", death))
	death_view = d.get("death_view", death_view)
	view = d.get("view", view)
	view_limit = maxi(int(d.get("view_limit", view_limit)), 0)
	view_range = float(d.get("view_range", view_range))
	bearings = d.get("bearings", bearings)
	charge = d.get("charge", charge)
	climbs = bool(d.get("climbs", climbs))
	jump_height = float(d.get("jump_height", jump_height))
	hop = maxf(float(d.get("hop", hop)), 0.0)
	pounce = maxf(float(d.get("pounce", pounce)), 0.0)
	boss = d.get("boss", boss)
	behavior = d.get("behavior", behavior)
	behavior_apart = bool(d.get("behavior_apart", behavior_apart))
	tactics = d.get("tactics", tactics)
	flock = d.get("flock", flock)
	warband = bool(d.get("warband", not d.has("flock") and not d.has("tactics")))
	faction = str(d.get("faction", faction))
	side = str(d.get("side", side))
	water = d.get("water", water)
	guard = d.get("guard", guard)
	aura = d.get("aura", aura)
	appear = EnemyAppear.read(d.get("appear", appear))
	mod_id = p_mod_id


## Whether its behaviour may be asked on any thread. A method that some mod patches may not: the patch has promised nothing.
func thinks_apart() -> bool:
	if not behavior_apart or not behavior.is_valid() or behavior != _apart:
		return false
	var owner := behavior.get_object()
	var script: Script = owner if owner is Script else (owner.get_script() if owner else null)
	return script == null or not ModPatches.applied.has(script.resource_path)
