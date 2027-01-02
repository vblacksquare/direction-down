# gdlint: disable=max-file-lines, max-public-methods
class_name Player
extends CharacterBody3D
## A player character.
## - Server: authoritative; World calls server_tick() every physics tick with queued client input.
## - Owning client: predicted locally (same PlayerMotor), then reconciled with server snapshots:
##   rewind to the server state and replay the inputs the server has not processed yet.
## - Other clients: drawn between two received snapshots (interpolation).

## Attack rate multiplier cap (a shot needs at least one physics tick anyway).
const MAX_ATTACK_SPEED := 10.0
const MOUSE_SENSITIVITY := 0.0025
## The camera hangs this far behind the shoulder, metres; further in a slide, or the trail of the blade, dragged
## 1.5 m behind the hero, would be below the picture. CAMERA_FOLLOW: how fast it goes from one to the other, 1/s.
const CAMERA_DISTANCE := 3.5
const CAMERA_DISTANCE_SLIDE := 5.0
const CAMERA_FOLLOW := 5.0
## The share of a character's own size (CharacterDef.size) the camera's distance follows: a small one is seen somewhat
## closer, but still looks smaller, unless the character says how far (CharacterDef.camera). What it has grown (growth)
## the camera follows in full.
const CAMERA_OF_SIZE := 0.5
## A dash widens the view by this many degrees.
const RUSH_FOV := 9.0
## How fast the model turns to the way of a dash and back to where the player looks, 1/s.
const DASH_TURN_IN := 45.0
const DASH_TURN_OUT := 16.0
## Each input packet repeats the last N frames, so a lost packet loses nothing.
const SEND_REDUNDANCY := 4
const MAX_INPUT_QUEUE := 10
## A weapon clicked while its last attack is still going on attacks as soon as it can, if that is this soon, seconds.
const CLICK_BUFFER := 0.45
## Another player's arm held back for a throw comes down after this many seconds without a word of the throw.
const LET_DOWN_AFTER := 0.2
## The spring that brings the camera back after a kick, 1/s^2 and 1/s: over in about a third of a second.
const KICK_STIFFNESS := 420.0
const KICK_DAMPING := 22.0
## The camera turned away during a pause swings back behind the player in the last seconds of the countdown.
const ORBIT_RETURN_TIME := 0.5
## The name over a teammate's head; a dead hero laid on its back: how high the body and the name over it are, metres.
const TAG_HEIGHT := 2.2
const LYING_HEIGHT := 0.25
const LYING_TAG_HEIGHT := 0.9
## Server: the ticks kept of where it was (_past), and over how many a carrier's speed is measured.
const PAST := 32
const VELOCITY_TICKS := 4
## How see-through one who holds on to the body the camera is behind is drawn.
const RIDER_FADE := 0.65
## How thick a body that walks on its legs is to one that holds on to it, metres at its full size.
const LEGS_RADIUS := 0.7

var peer_id := 0
var player_name := ""
## CharacterDef id.
var character := ""
## Client: the skin the model was built with.
var _skin_id := ""
var world: World
var is_local := false
var items: Dictionary = {}
## What owned_abilities() was last asked about, and what it answered.
var _owned_from := {}
var _owned := {}
var stats: Dictionary = {}
var hp := 100.0
var mana := 50.0
var gold := 0.0
## Object group (or id) -> how many of it this player has paid gold for in this run (MapObjects.bought_key). Kept by
## the server; the clients are told at every change (World.send_bought).
var bought: Dictionary = {}
## The hero's own level in this run and the experience towards the next one (Experience).
var hero_level := 1
## Server: the levels gained on the planet of stage `planet_stage`, which its limit counts (Experience).
var planet_levels := 0
var planet_stage := 0
var xp := 0.0
## Server: levels and variations of the inborn items of a character the player is not just now (Builds.set_character):
## item id -> copies.
var put_aside: Dictionary = {}
## Item id -> {stat: times}: the levels of inborn items that raised one number alone (StatLevels). Every other copy of
## them raises all their numbers.
var raised: Dictionary = {}
## Server: beside `offer`, the one stat each of its items would raise, "" for all of them.
var offer_stats: Array = []
## Server: beside `offer`, the rarity of each card (StatLevels.RARITIES), "" for none.
var offer_rarities: Array = []
## Item id -> [copies, stat, gained]: the one stat the card that made that many raised and the copies it gave, for the
## notice that tells of it.
var last_raised: Dictionary = {}
## Server: {item id: copies} a boss has left that are not handed out yet (Variations), and the stage they were earned on.
var owed: Dictionary = {}
var owed_stage := 0
## The variations of his abilities a shard of a dead star offers, on the server and for the owner.
var star_offer: Array[String] = []
## The inborn items that are another variation now: root id -> the id he has. Kept by recompute_stats.
var _varied: Dictionary = {}
## Server: the levels gained and not yet used, the items the next of them is chosen from ([] for none), and that offer's
## number.
var choices := 0
var offer: Array = []
var offer_number := 0
var alive := true
## Server: nothing hurts it (the console's "god").
var god := false
## Above 0 it flies through everything at this speed, m/s, and these stats hold whatever its items say (Cheats).
var fly_speed := 0.0
var stat_overrides: Dictionary = {}
## What mods set on top of its items (World.set_modifier), source -> {stat id: value}; clients have a copy.
## Server: the last character of theirs that can be picked (CharacterDef.selectable), to go back to from a form.
var picked := ""
## The packs of cards this player leaves out for themself (PackDef ids): nothing they open or trade for gives a card of
## theirs. The server's word (Lobby.packs_of); a client has its own player's only. What the server leaves out for
## everybody is not in it (RunOptions.packs_off).
var packs_off: Array = []
var modifiers: Dictionary = {}
## The effects whose stats are in `stats` (Effects.stat_key).
var _effect_stats: Array = []
## Multipliers of its size and of how fast its own time runs, set by World.set_body on top of its stats and the dials.
var own_size := 1.0
var own_time := 1.0
## Not alive because it joined a run under way (Spectators): there is no body.
var waiting := false
## While dead: how far a teammate has come with reviving it, 0 to 1 (Revival).
var revive_progress := 0.0
## Server: peer id of the player this spectator watches (0: not said yet).
var watching := 0
var yaw := 0.0
var pitch := 0.0
var motor := PlayerMotor.new_state()
## Ability id -> [charges, recharge time left, max charges], of a weapon two more (WeaponDef). See Abilities.
var ability_state: Dictionary = {}
## Ability id -> the number of its last choice (AbilityDef.choices), on the server and on the owning client.
var last_choice: Dictionary = {}
## Clients: AbilityDef.play is called for an attack that goes off again by itself ("extra_rounds"), not for a new one.
var repeating := false
## Ability id -> how far its bow was drawn for the last shot, 0 to 1.
var drawn: Dictionary = {}
## Server: what this player's beam is on: World.encode_ref of the body, pulses on it so far, World.run_time of the last.
var beam_target: Array = [0, 0, -1.0]
## Status effects, effect index -> [time left, stacks, power, source code]. Owning client: a copy.
var effects: Dictionary = {}
## Barrier left per Barriers.TYPES entry (clients get the amounts), and seconds until each runs out.
var barrier: Array[float] = [0.0, 0.0, 0.0]
var barrier_time: Array[float] = [0.0, 0.0, 0.0]
var _dot_timer := 0.0
## The stats that follow the mana (ItemDef.mana_stats) as they are without its part: stat id -> value.
var _mana_free: Dictionary = {}
## The items that have such stats, in the order of `items`: [id, ItemDef]. Kept by recompute_stats, because
## _follow_mana runs for every input frame and a full hand is sixty items.
var _mana_items: Array = []

# Server side.
var input_queue: Array = []
var last_received_seq := 0
var last_processed_seq := 0
var last_frame: Array = [0, 0.0, 0.0, 0.0, 0.0, 0, [], 0]
## The server tick of the enemies its client was drawing at the last frame run (LagCompensation), 0: unknown.
var view_tick := 0
## The frame being simulated, and on the predicting client the backs round the body at each (see _backs).
var _frame_seq := 0
var _backs_then := {}  # seq -> BackField
var _mates_then := {}  # seq -> {peer: mate()}
var _past: Array = []  # server: [tick, position, yaw]
var _held_at := 0  # server: the carrier's teleports when it was taken hold of
## How far round the body those are kept, metres past a back's reach.
const BACKS_KEPT := 2.0

# Owning client.
var seq := 0
var history: Array = []
var pending_state: Array = []
var render_prev := Vector3.ZERO
var render_cur := Vector3.ZERO
## How far server corrections moved the predicted player (test report).
var max_correction := 0.0
var corrections := 0
## Server: how many times teleport() moved the player, sent with every snapshot.
var teleports := 0
## Owning client: the count of the last snapshot taken.
var _teleports_seen := -1

# Remote client: [time, position, yaw, pitch]
var snaps: Array = []
var _stepped_at := 0
## Where another player is seen to aim.
var _seen_aim := Vector3.FORWARD
var _mount := {}  # client: the drawn body of the teammate held on to (mate()), {} on nobody
var _mount_normal := Vector3.UP  # and which way is up where it sits on them
var _faded := false

var visual: Node3D
## Plays the model's animations (client only; null without the model).
var animator: PlayerAnimator
## Moves a model that has legs but no clips (client only; null without: CharacterDef.rig).
var rig: WalkerRig
## Client: how the body carries itself, for PlayerAnimator.update(): "" or, set by a mod, "fly" (in the air it takes
## off, climbs, sinks and hovers instead of jumping and falling). Looks only.
var stance := ""
var _air_jumps_shown := 0
## Client: he is about to come into being (arrive()), and for how long he has been.
var _arriving := false
var _arriving_for := 0.0
## A dead body keeps the way it faced when the player died.
var _lying := false
## Client: what there is to see of its death, null for nothing special. Looks only.
var farewell: Farewell
var _farewell_seen := false
var _farewell_view := Transform3D.IDENTITY
var _lies_facing := Basis.IDENTITY
## The sign of invulnerability round the hero (client only).
var _ward: SlideWard
## A mod's own look (CharacterDef.aura) knows by itself that nothing can hurt him now: the ward closes on every screen,
## not only where his motor is known.
var warded := false
## What a dash leaves behind it (client only; null without a skeleton).
var _dash_trail: DashTrail
var _charge: ThrowCharge  # on the weapon held back for a throw
var _unwound := 0.0  # seconds since nothing is held back
## Client: how far the model is turned away from where the player looks, to face the way of a dash, radians.
var _dash_turn := 0.0
## Owning client: how much a dash widens the view, 0 to 1.
var _rush := 0.0
var camera_rig: CameraArm
## The name and health over a teammate's head.
var _tag: Label3D
var _skeleton: Skeleton3D
## The drawn body, as big as size_scale() says; what hangs round it (the name) stands beside it.
var _figure: Node3D
var _capsule: CapsuleShape3D
var _capsule_node: CollisionShape3D
var _fitted := 1.0
var _fitted_low := false  # as low as whoever runs on walls has to be
## The items it carries, shown on the model.
var accessories: Accessories
## Presence of the ghostly parts last set on the model (it follows the mana, see _show_mana_on_ghost).
var _ghost_shown := -1.0
var camera: Camera3D
var underwater: UnderwaterView
## Owning client: camera shake, 0..1. Damage taken adds to it; it fades out.
var shake := 0.0
## Owning client: the camera thrown off by the player's own blows, degrees (pitch, yaw, roll), on a spring.
var _kick := Vector3.ZERO
var _kick_speed := Vector3.ZERO
## The combo blow under way: what play_swing was called with, for the moment it lands.
var _blow: Dictionary = {}
## Owning client: the cursor is free, for the open character sheet or by its own key. The hero still walks and
## attacks; the mouse points instead of turning him.
var sheet_open := false
## Server, over a void: where it last had firm ground under its feet, and the level that was on (its instance id).
var firm_at := Vector3.ZERO
var firm_level := 0
## Owning client: weapons clicked but not used yet: ability id -> seconds the click still counts (CLICK_BUFFER).
var _clicked: Dictionary = {}
## Held buttons the player may have set to switch by a press.
var _held := HeldInput.new()
## Owning client: the place being chosen for an ability with a zone.
var zone_aim: ZoneAim
## And the wheel of an ability with choices, made when one is first used.
var choice_wheel: ChoiceWheel
## A test drives this hero (tools/tests/perf/first_times.gd): returns the frame of input in place of the devices.
var scripted_input := Callable()
## Owning client: how far the camera is turned away from the aim (yaw, pitch). Only a pause lets it.
var orbit := Vector2.ZERO
## Owning client: the way the movement keys call forward while a mod's camera has it its own way (ViewControl), else NAN.
var move_yaw := NAN
## Client: a mod's camera hides this body (first person).
var camera_hidden := false
var _camera_hides: Player
## Owning client: what "camera.update" left this frame.
var _view: Dictionary = {}
var _sounds: PlayerSounds
## Client: his splashes as he falls into water.
var water_entry := WaterEntry.new()

var _bot_timer := 0.0
var _bot_move := Vector2.ZERO
var _bot_interact_cd := 0.0
var _bot_crouched := false
var _bot_crouch_left := 0.0  # seconds until it stands up or crouches again


func setup(p_world: World, p_peer_id: int, p_name: String, p_local: bool, with_visuals: bool) -> void:
	world = p_world
	peer_id = p_peer_id
	player_name = p_name
	is_local = p_local
	name = "P%d" % peer_id
	# Players collide with the level only (not with each other or enemies).
	collision_layer = 2
	collision_mask = 1
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	shape.shape = capsule
	shape.position.y = 0.9
	add_child(shape)
	_capsule = capsule
	_capsule_node = shape
	set_physics_process(false)
	if is_local:
		zone_aim = ZoneAim.new()
		add_child(zone_aim)
		Gamepad.player = self
	recompute_stats()
	hp = stats["max_health"]
	mana = stats["max_mana"]
	_follow_mana()
	if with_visuals:
		_build_visual()
		if is_local:
			_build_camera()
			_sounds = PlayerSounds.new(self)
			add_child(_sounds)


## Abilities granted by the items now held (Abilities.owned): asked for every tick a button is down, so kept until the
## items differ. Not to be written to.
func owned_abilities() -> Dictionary:
	if _owned_from != items:
		_owned_from = items.duplicate()
		_owned = Abilities.owned(items)
	return _owned


## The level of an ability it has: the copies of what grants it. With `stat`, a name of its `upgrades`, the level that
## number stands at, which is less if levels raised others alone.
func level_of(ability: String, stat: String = "") -> int:
	var copies := maxi(int(owned_abilities().get(ability, 1)), 1)
	if stat == "" or raised.is_empty():
		return copies
	return StatLevels.of_stat(ability, stat, copies, items, raised)


## Which of its AbilityDef.choices the ability was used as last, from 0 on; before the first use the first one. The other
## clients are not told.
func choice_of(ability: String) -> int:
	return int(last_choice.get(ability, 0))


## The same of an item it has: its copies, or the level of one stat of it (StatLevels).
func item_level(item_id: String, stat: String = "") -> int:
	var copies := int(items.get(item_id, 0))
	if stat == "" or not raised.has(item_id):
		return copies
	return StatLevels.level(copies, raised[item_id], StatLevels.stat_of(Content.items[item_id], stat))


## The levels its weapons reload at, by ability id.
func reload_levels() -> Dictionary:
	if raised.is_empty():
		return owned_abilities()
	var out := {}
	for id: String in owned_abilities():
		out[id] = level_of(id, "reload")
	return out


## Which of an inborn item and its variations (ItemDef.variant_of) the player has: its id, "" for none of them.
func variation_of(root: String) -> String:
	return root if items.has(root) else str(_varied.get(root, ""))


func recompute_stats() -> void:
	_varied.clear()
	for id: String in items:
		var root := Content.root_of(id)
		if root != id:
			_varied[root] = id
	var old_max := float(stats.get("max_health", 0.0))
	var hero: CharacterDef = Content.characters.get(character)
	var extra := {}
	for source: String in modifiers:
		StatBlock.add(extra, modifiers[source])
	if Effects.any_stats:
		_effect_stats = Effects.stat_key(effects)
		for i in range(0, _effect_stats.size(), 2):
			StatBlock.add(extra, Effects.defs()[_effect_stats[i]].stats, int(_effect_stats[i + 1]))
	stats = StatBlock.compute(hero.stats if hero else {}, items, false, extra, {"kind": "player", "id": peer_id}, world,
		raised)
	stats["max_health"] = float(stats["max_health"]) * Dials.of("player_health")
	stats.merge(stat_overrides, true)
	if old_max > 0.0:
		hp = clampf(hp + stats["max_health"] - old_max, 1.0, stats["max_health"])
	mana = minf(mana, stats["max_mana"])
	_mana_free.clear()
	_mana_items.clear()
	for id: String in items:
		var def: ItemDef = Content.items.get(id)
		if def and not def.mana_stats.is_empty():
			_mana_items.append([id, def])
			for stat_id: String in def.mana_stats:
				_mana_free[stat_id] = float(stats.get(stat_id, 0.0))
	_follow_mana()
	Abilities.sync(ability_state, items, int(stats.get("extra_rounds", 0.0)), raised)
	if accessories:
		accessories.show_items(items)
		PlayerDress.items_changed(self)


## Computes the stats anew after an effect or a modifier changed them. The share of health stays, so what comes and
## goes neither heals nor hurts; a client keeps what the server told.
func restat() -> void:
	var health := hp
	var share := hp / maxf(float(stats.get("max_health", 0.0)), 0.001)
	recompute_stats()
	hp = minf(share, 1.0) * float(stats["max_health"]) if alive and world.is_server else health


## How big its body is next to an ordinary one: what its character is built to (CharacterDef.size), times growth().
## For whatever goes by the body itself: what it collides with, where it is hit, what is drawn on and round it.
func size_scale() -> float:
	return growth() * built_size()


## What its character is built to (CharacterDef.size).
func built_size() -> float:
	var hero: CharacterDef = Content.characters.get(character)
	return hero.size if hero else 1.0


## How many times as big as usual it is: its "size_pct" stat, World.set_body and the dial. For what reaches farther as
## it grows: a character built small is not weaker for it.
func growth() -> float:
	return EnemyCodec.fit(maxf(1.0 + float(stats.get("size_pct", 0.0)) / 100.0, 0.0) * own_size) * Dials.of("player_size")


## Where it aims from: the shoulder the camera turns round. It leaves a wall or ceiling the body runs on. at, toward: of
## the body and the view, where they are drawn; by default where they are.
func eye(at: Vector3 = position, toward: float = yaw) -> Vector3:
	var hero: CharacterDef = Content.characters.get(character)
	var lift := hero.camera_height * growth() if hero else 0.0
	return SurfaceWalk.eye(at, toward, size_scale(), motor, lift)


## The middle of the body.
func middle() -> Vector3:
	var hangs := SurfaceWalk.normal(motor)
	return position + (Vector3(0.0, 1.2, 0.0) if hangs == Vector3.ZERO \
		else Vector3.UP * SurfaceWalk.RIDE + hangs * 0.3) * size_scale()


## How fast its own time runs next to the match's: its moves, abilities, effects and animations.
func time_rate() -> float:
	return EnemyCodec.fit(maxf(1.0 + float(stats.get("time_pct", 0.0)) / 100.0, 0.0) * own_time) * Dials.of("player_time")


## Makes the body what it collides with as big as it is.
func _fit_body() -> void:
	var size := size_scale()
	var low := SurfaceWalk.can(stats)
	if size == _fitted and low == _fitted_low or _capsule == null:
		return
	_fitted = size
	_fitted_low = low
	var height := SurfaceWalk.BODY_HEIGHT if low else 1.8
	_capsule.radius = 0.4 * size
	_capsule.height = height * size
	_capsule_node.position.y = height * 0.5 * size


## Brings the stats that depend on the mana (ItemDef.mana_stats) up to date with it. The server and the predicting
## client both do it at the start of every input frame, from the same mana.
func _follow_mana() -> void:
	if _mana_free.is_empty():
		return
	var full := mana / maxf(float(stats["max_mana"]), 0.001)
	for stat_id: String in _mana_free:
		var v: float = _mana_free[stat_id]
		for entry: Array in _mana_items:
			var def: ItemDef = entry[1]
			if def.mana_stats.has(stat_id):
				v += def.mana_gain(stat_id, item_level(entry[0], stat_id)) \
					* def.mana_share(full, item_level(entry[0], "mana_neutral"))
		var stat: StatDef = Content.stats.get(stat_id)
		stats[stat_id] = clampf(v, stat.min_value, stat.max_value) if stat else v


## Forgets effects, barriers, ability cooldowns and forced movement (new run, respawn).
func reset_status() -> void:
	effects.clear()
	clear_barriers()
	ability_state.clear()
	motor = PlayerMotor.new_state()
	_dot_timer = 0.0


func teleport(pos: Vector3) -> void:
	position = pos
	velocity = Vector3.ZERO
	render_prev = pos
	render_cur = pos
	snaps.clear()
	teleports += 1
	_past.clear()
	SurfaceWalk.let_go(motor)  # a wall it held on to, or a leap, stays where it was
	motor["on_back"] = false  # and so does an enemy it rode
	motor["ride"] = []


# --- Server ----------------------------------------------------------------

## What a player who reconnects gets back.
func save_state() -> Dictionary:
	return {"character": character, "items": items.duplicate(), "gold": gold, "hp": hp, "mana": mana,
		"alive": alive, "waiting": waiting, "position": position, "velocity": velocity, "yaw": yaw, "pitch": pitch,
		"motor": motor.duplicate(), "barrier": barrier.duplicate(), "barrier_time": barrier_time.duplicate(),
		"own_size": own_size, "own_time": own_time, "modifiers": modifiers.duplicate(true),
		"packs_off": packs_off.duplicate(), "picked": picked, "peer": peer_id,
		"hero_level": hero_level, "xp": xp, "choices": choices, "offer": offer.duplicate(), "put_aside": put_aside.duplicate(),
		"raised": raised.duplicate(true), "offer_stats": offer_stats.duplicate(), "offer_rarities": offer_rarities.duplicate(),
		"owed": owed.duplicate(), "owed_stage": owed_stage, "star_offer": star_offer.duplicate(),
		"planet_levels": planet_levels, "planet_stage": planet_stage, "bought": bought.duplicate(),
		"looks": world.looks_of({"kind": "player", "id": peer_id})}


func restore_state(state: Dictionary) -> void:
	character = state.character
	items = state.items.duplicate()
	raised = state.get("raised", {}).duplicate(true)
	modifiers = state.get("modifiers", {}).duplicate(true)
	picked = state.get("picked", picked)
	packs_off = state.get("packs_off", packs_off).duplicate()
	recompute_stats()
	gold = state.gold
	hero_level = state.get("hero_level", 1)
	xp = state.get("xp", 0.0)
	choices = state.get("choices", 0)
	planet_levels = state.get("planet_levels", 0)
	bought = state.get("bought", {}).duplicate()
	planet_stage = state.get("planet_stage", 0)
	offer = state.get("offer", []).duplicate()
	put_aside = state.get("put_aside", {}).duplicate()
	offer_stats = state.get("offer_stats", []).duplicate()
	offer_rarities = state.get("offer_rarities", []).duplicate()
	owed = state.get("owed", {}).duplicate()
	owed_stage = int(state.get("owed_stage", 0))
	star_offer.assign(state.get("star_offer", []))
	alive = state.alive
	waiting = state.waiting
	hp = minf(state.hp, stats["max_health"])
	mana = minf(state.mana, stats["max_mana"])
	teleport(state.position)
	velocity = state.velocity
	yaw = state.yaw
	pitch = state.pitch
	motor = state.motor.duplicate()
	motor["ride"] = []  # what they stood or sat on has gone on
	own_size = state.get("own_size", 1.0)
	own_time = state.get("own_time", 1.0)
	barrier = state.barrier.duplicate()
	barrier_time = state.barrier_time.duplicate()
	last_frame = [0, 0.0, 0.0, yaw, pitch, 0, [], 0]


## While paused: input that arrives is dropped (and acknowledged), and nothing is held down on resume.
func discard_input() -> void:
	input_queue.clear()
	Abilities.let_down(ability_state)
	last_processed_seq = last_received_seq
	last_frame = [last_processed_seq, 0.0, 0.0, yaw, pitch, 0, [], 0]


func receive_input(frames: Array) -> void:
	# The game repeats SEND_REDUNDANCY frames a packet. A far longer one would only cost time: trimming the
	# queue below is quadratic.
	if frames.size() > MAX_INPUT_QUEUE:
		frames = frames.slice(-MAX_INPUT_QUEUE)
	for f: Variant in frames:
		if not _well_formed(f):
			continue
		var s := int(f[0])
		if s <= last_received_seq:
			continue
		last_received_seq = s
		var mv := Vector2(float(f[1]), float(f[2])).limit_length(1.0)
		input_queue.append([s, mv.x, mv.y, wrapf(float(f[3]), -PI, PI), clampf(float(f[4]), -1.5, 1.5), int(f[5]),
			(f[NetConst.F_ABILITIES] as Array).slice(0, Abilities.MAX_PER_FRAME), int(f[NetConst.F_VIEW])])
		if (f as Array).size() > NetConst.F_TIME:
			input_queue[-1].append(float(f[NetConst.F_TIME]))
	# Too far behind: drop the oldest frames but keep their "pressed" buttons.
	while input_queue.size() > MAX_INPUT_QUEUE:
		var dropped: Array = input_queue.pop_front()
		input_queue[0][5] = int(input_queue[0][5]) | (int(dropped[5]) & ActionDef.edge_bits())
		var pressed: Array = dropped[NetConst.F_ABILITIES] + input_queue[0][NetConst.F_ABILITIES]
		input_queue[0][NetConst.F_ABILITIES] = pressed.slice(0, Abilities.MAX_PER_FRAME)


## Whether an input frame from the network is what a game sends: the types and only finite numbers.
static func _well_formed(f: Variant) -> bool:
	if typeof(f) != TYPE_ARRAY or f.size() != NetConst.FRAME_SIZE and f.size() != NetConst.F_TIME + 1:
		return false
	for i in f.size():
		if i == NetConst.F_ABILITIES:
			if typeof(f[i]) != TYPE_ARRAY:
				return false
		elif typeof(f[i]) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(f[i]):
			return false
	return true


func server_tick(delta: float) -> void:
	var own := delta * time_rate()
	if alive:
		_step_effects(own)
		_step_barriers(own)
	_sync_motor_effects()
	for i in _steps_due():
		var frame := _next_frame()
		if alive:
			_apply_frame(frame, delta)
	if _body_falls():
		_fall(delta)
	if alive:
		var healed := float(stats["health_regen"]) * regen_from_effects() * own
		if healed != 0.0 and Hooks.has_handlers("heal.before"):
			var me := {"kind": "player", "id": peer_id}
			world.ref_heal(me, healed, me, "regen")
		else:
			hp = minf(hp + healed, stats["max_health"])
	if world.level.layout.has_abyss():
		_mind_the_void()
	_keep_past()


## Server, over a void (LevelGenerator.Layout.abyss): keeps the last place where there was firm ground under its feet
## (or under a body in flight), and gives whoever has dropped under the void's line to the world (World.swallow).
func _mind_the_void() -> void:
	var layout := world.level.layout
	if waiting:
		return
	if position.y < layout.abyss:
		world.swallow(self)
		return
	if not layout.is_firm(position.x, position.z, Level.EDGE_CLEAR) or bool(motor["on_back"]) \
			or not (motor["ride"] as Array).is_empty():
		return
	var ground := layout.terrain_at(position.x, position.z)
	if bool(motor["grounded"]) or (PlayerMotor.flies(stats) and position.y > ground - 0.1):
		firm_at = position if bool(motor["grounded"]) else Vector3(position.x, ground, position.z)
		firm_level = world.level.get_instance_id()


func _body_falls() -> bool:
	return not alive and not waiting and (not bool(motor["grounded"]) or SurfaceWalk.normal(motor) != Vector3.ZERO
		or TeammateHold.holding(motor)
		or not (motor["ride"] as Array).is_empty())  # a moving platform takes the body along


## A body killed in the air comes down, or nobody could reach it to revive it.
func _fall(delta: float) -> void:
	_fit_body()
	motor["time_rate"] = time_rate()
	delta *= float(motor["time_rate"])
	motor["time"] = world.run_time
	_move([0, 0.0, 0.0, yaw, pitch, 0, [], 0], delta, Callable())
	if bool(motor["grounded"]):
		velocity = Vector3.ZERO


## Server: the interact key is down and the player is able to do something with it.
func holds_interact() -> bool:
	return alive and int(last_frame[5]) & NetConst.BTN_INTERACT_HELD != 0 and float(motor["stun_time"]) <= 0.0


## Client: the interact key is down in the last frame sent (holds_interact reads what has reached the server).
func presses_interact() -> bool:
	return alive and not history.is_empty() and int(history.back()[5]) & NetConst.BTN_INTERACT_HELD != 0 \
		and float(motor["stun_time"]) <= 0.0


## On the end screen input only moves the body: what was under way when the run ended plays out the way the
## client predicts it, and nothing is used or touched. The last to die may have died in the air: that body comes down.
func end_screen_tick(delta: float) -> void:
	for i in _steps_due():
		var frame := _next_frame()
		if alive:
			_simulate(frame, delta)
	if _body_falls():
		_fall(delta)
	if world.level.layout.has_abyss():
		_mind_the_void()
	_keep_past()


## Server: where it was at the last ticks, for those who hold on to it (mate).
func _keep_past() -> void:
	_past.append([world.tick, position, yaw])
	if _past.size() > PAST:
		_past.pop_front()


## The teammates this body could take hold of (TeammateHold).
func mates() -> Array:
	var out: Array = []
	for peer: int in world.players:
		if peer != peer_id and world.players[peer].alive and not world.players[peer].waiting:
			out.append(peer)
	return out


## The body of the teammate `peer` as this one finds it, or {} (TeammateHold). The server takes it where this player
## sees it: where it was at the view tick of the frame under way, as long ago as this link can explain. The predicting
## client takes the one it draws, and keeps what it took at each frame not yet answered for.
func mate(peer: int) -> Dictionary:
	var other: Player = world.players.get(peer)
	if other == null or other == self or not other.alive or other.waiting \
			or TeammateHold.rides(world.players, peer, peer_id):
		return {}
	if world.is_server:
		# One who was moved to another place since it was taken hold of is let go.
		if TeammateHold.carrier(motor) != peer:
			_held_at = other.teleports
		elif _held_at != other.teleports:
			return {}
		var age := 0
		if view_tick > 0:
			age = mini(maxi(world.tick - view_tick, 0), world.lag_comp.plausible_lag(peer_id, input_queue.size())) \
				+ roundi(NetConst.INTERP_DELAY / NetConst.PHYS_DT)
		var now := other._past_at(world.tick - age)
		var before := other._past_at(world.tick - age - VELOCITY_TICKS)
		return other._body(now[0], now[1], (now[0] - before[0]) / (VELOCITY_TICKS * NetConst.PHYS_DT))
	var kept: Dictionary = _mates_then.get_or_add(_frame_seq, {})
	if not kept.has(peer):
		var t := Time.get_ticks_msec() / 1000.0 - NetConst.INTERP_DELAY
		var now := other._seen_at(t)
		var before := other._seen_at(t - VELOCITY_TICKS * NetConst.PHYS_DT)
		kept[peer] = other._body(now[0], now[1], (now[0] - before[0]) / (VELOCITY_TICKS * NetConst.PHYS_DT))
	return kept[peer]


## Its body at a place, as TeammateHold takes it.
func _body(at: Vector3, facing: float, speed: Vector3) -> Dictionary:
	var size := size_scale()
	var low := SurfaceWalk.can(stats)
	# A body on legs is wider than what it collides with: it is held by its legs as well.
	return {"position": at, "yaw": facing, "velocity": speed, "radius": (LEGS_RADIUS if low else 0.4) * size,
		"height": (SurfaceWalk.BODY_HEIGHT if low else 1.8) * size}


## Server: [position, yaw] at `tick`, the nearest kept.
func _past_at(tick: int) -> Array:
	for i in range(_past.size() - 1, -1, -1):
		if _past[i][0] <= tick:
			return [_past[i][1], _past[i][2]]
	return [position, yaw] if _past.is_empty() else [_past[0][1], _past[0][2]]


## Input frames to run this tick: more than one to catch up when input piles up (jitter, clock drift).
func _steps_due() -> int:
	return 2 if input_queue.size() > 4 else 1


func _next_frame() -> Array:
	if input_queue.is_empty():
		# The client's view moves on while its next frame is late.
		if int(last_frame[NetConst.F_VIEW]) > 0:
			last_frame[NetConst.F_VIEW] += 1
		if last_frame.size() > NetConst.F_TIME:
			last_frame[NetConst.F_TIME] += NetConst.PHYS_DT * MatchClock.speed()
		var repeat: Array = last_frame.duplicate()
		repeat[5] = int(repeat[5]) & ~ActionDef.edge_bits()
		repeat[NetConst.F_ABILITIES] = Abilities.kept(repeat[NetConst.F_ABILITIES])
		return repeat
	var f: Array = input_queue.pop_front()
	last_processed_seq = int(f[0])
	last_frame = f
	return f


func _apply_frame(frame: Array, delta: float) -> void:
	var stunned := float(motor["stun_time"]) > 0.0
	if PlayerMotor.crouching(motor, frame, stats):
		_count_crouch(frame, delta)
	view_tick = int(frame[NetConst.F_VIEW])
	var used := _simulate(frame, delta)
	if not world.platforms.list.is_empty():
		world.platforms.vehicles.server_drive(self, frame, delta * time_rate())
	yaw = float(frame[3])
	pitch = float(frame[4])
	# yaw and pitch are this frame's now, so use() and the hook get the aim it was used with (World.ref_aim).
	world.lag_comp.shooter = peer_id
	for id in used:
		var def: AbilityDef = Content.abilities[id]
		var me := {"kind": "player", "id": peer_id}
		var stacks := level_of(id)
		if def.use.is_valid():
			def.use.call(world, me, stacks)
			for wait in Abilities.repeats(def, stats, attack_speed(), level_of(id, "cooldown")):
				world.after(wait, _use_again.bind(def, stacks))
		world.counters.abilities[id] = int(world.counters.abilities.get(id, 0)) + 1
		world.push_event(["ability", peer_id, Abilities.index_of(id), position,
			int(motor["combo"])])
		Hooks.emit("ability.used", {"world": world, "caster": me, "ability": id, "stacks": stacks})
	if Hooks.has_handlers("action.pressed"):
		for id in Content.shared_actions:
			if not (Content.actions[id] as ActionDef).hold and ActionDef.pressed(frame, id):
				Hooks.emit("action.pressed", {"world": world, "player": {"kind": "player", "id": peer_id}, "action": id})
	world.lag_comp.shooter = 0
	if not stunned and not motor.get("holding", false) and int(frame[5]) & NetConst.BTN_INTERACT:
		world.player_interact(self)


## Server: the ability goes off again by itself, weaker and free ("extra_rounds").
func _use_again(def: AbilityDef, stacks: int) -> void:
	if alive and float(motor["stun_time"]) <= 0.0:
		def.use.call(world, {"kind": "player", "id": peer_id, "share": Abilities.REPEAT_SHARE}, stacks)


## Test report: time spent crouched and the weapon attacks pressed meanwhile (Abilities.activate refuses them).
func _count_crouch(frame: Array, delta: float) -> void:
	world.counters.crouch_time += delta
	var defs := Abilities.table()
	for index: Variant in frame[NetConst.F_ABILITIES]:
		if typeof(index) == TYPE_INT and index >= 0 and index < defs.size() and defs[index].attack:
			world.counters.crouch_attack_presses += 1


## The part of a frame both the server and the predicting client run. Mana comes back here, per input
## frame like cooldowns: the server sometimes runs two frames in one tick to catch up, and per tick the
## client would count more mana than the server and predict abilities the server then refuses.
func _simulate(frame: Array, delta: float) -> Array[String]:
	_follow_mana()
	_fit_body()
	motor["time_rate"] = time_rate()
	delta *= float(motor["time_rate"])
	Abilities.recharge(ability_state, delta, attack_speed(), reload_levels())
	var used := Abilities.activate(self, frame)
	motor["aim_mult"] = Abilities.move_mult(ability_state)
	motor["ground_mult"] = world.level.ground_mult(position)
	motor["land_top"] = world.level.layout.land_top if world.level.layout else 0.0
	motor["drift"] = world.current_at(position)
	_frame_seq = int(frame[0])
	motor["time"] = world.platforms.input_time(frame)
	_move(frame, delta, _backs)
	var regen := float(stats["mana_regen"]) * delta
	if regen != 0.0 and Hooks.has_handlers("mana.before"):
		var me := {"kind": "player", "id": peer_id}
		regen = world.builds.gain("mana.before", me, me, "regen", regen)
	mana = minf(mana + regen, stats["max_mana"])
	return used


## The motor's step, on moving platforms too (PlatformRide) while there are any.
func _move(frame: Array, delta: float, backs: Callable) -> void:
	if world.platforms.list.is_empty() and (motor["ride"] as Array).is_empty():
		PlayerMotor.step(self, frame, stats, motor, delta, backs, world.level.map_half, world.level.fog_depth())
	else:
		PlatformRide.step(world.platforms, self, frame, stats, motor, delta, backs, world.level.map_half,
			world.level.fog_depth())


## The enemies' backs round this body, for its step. The server takes them where its player sees them. The predicting
## client keeps what it took at each frame not yet answered for: a replay stands on what the first run stood on.
func _backs() -> BackField:
	if world.enemies:
		return world.enemies.backs_near(position, peer_id)
	var kept: BackField = _backs_then.get(_frame_seq)
	if kept == null:
		var field := world.enemy_backs()
		if field == null:
			return null
		kept = field.near(position.x, position.z, BACKS_KEPT)
		_backs_then[_frame_seq] = kept
	return kept


func snapshot() -> Array:
	var abilities: Array = []
	for id in ability_state:
		abilities.append([Abilities.index_of(id)] + ability_state[id])
	var fx: Array = []
	for e in effects:
		fx.append([e, effects[e][1], effects[e][0]])
	return [peer_id, position, velocity, yaw, pitch, PlayerMotor.pack_state(motor), abilities,
		last_processed_seq, hp, mana, gold, alive, fx, barrier, waiting, teleports, revive_progress, own_size, own_time,
		hero_level, xp]


## Server: a blow flings the hero (m/s): he leaves the ground and flies on with that speed, whatever he was doing; a dash
## catches him. The owner's prediction follows with the next snapshot.
func knock(push: Vector3) -> void:
	push *= Dials.of("knockback")
	if not alive or push.is_zero_approx():
		return
	velocity = push
	SurfaceWalk.let_go(motor)
	motor["grounded"] = false
	motor["carry"] = true
	for timer: String in ["coyote_time", "jump_buffer", "burst_time", "burst_wait", "cap_time", "hop_time"]:
		motor[timer] = 0.0
	motor["slide_vel"] = Vector3.ZERO
	motor["slide_push"] = 0.0


# --- Status effects (server) -------------------------------------------------

func add_effect(e: int, time: float, stacks: int, power: float, source: int) -> void:
	var def := Effects.defs()[e]
	var s: Array = effects.get(e, [0.0, 0, 0.0, 0])
	if def.hurts() and _dot_timer <= 0.0:
		_dot_timer = Effects.TICK
	if Effects.lasts(def, s[1], s[2], stacks, power):
		s[0] = maxf(s[0], time)
	s[2] = Effects.piled(def, s[1], s[2], stacks, power)
	s[1] += mini(stacks, def.max_stacks - int(s[1]))
	s[3] = source
	effects[e] = s
	_sync_motor_effects()


## Server: the effect is over before its time.
func end_effect(e: int) -> void:
	if effects.erase(e):
		_sync_motor_effects()
		Effects.expired(world, {"kind": "player", "id": peer_id}, e)


func _step_effects(delta: float) -> void:
	if effects.is_empty():
		return
	_dot_timer -= delta
	var tick := _dot_timer <= 0.0
	if tick:
		_dot_timer += Effects.TICK
	for e: int in effects.keys():
		if not alive or not effects.has(e):
			return
		var s: Array = effects[e]
		if tick and Effects.defs()[e].hurts():
			Effects.tick_damage(world, s[3], {"kind": "player", "id": peer_id}, e, s[1], s[2], Effects.TICK)
		s[0] -= delta
		if s[0] <= 0.0 and alive:
			effects.erase(e)
			Effects.expired(world, {"kind": "player", "id": peer_id}, e)


## Turns the active effects into the movement state the client also predicts with.
func _sync_motor_effects() -> void:
	var stun := 0.0
	var move := 0.0
	var move_time := INF
	for e in effects:
		var def := Effects.defs()[e]
		if def.stuns:
			stun = maxf(stun, effects[e][0])
		if def.move_speed_pct != 0.0:
			move += def.move_speed_pct * int(effects[e][1])
			move_time = minf(move_time, effects[e][0])
	# Off the planet: what is left here of who has gone neither walks nor fights.
	if world.evacuation and world.evacuation.saved.has(peer_id):
		stun = 1.0
	motor["stun_time"] = stun
	motor["slow_mult"] = clampf(1.0 + move / 100.0, 0.1, 3.0)
	motor["slow_time"] = 0.0 if move_time == INF else move_time
	_sync_effect_stats()


## The server after its effects changed, a client after a snapshot: the stats that come from them.
func _sync_effect_stats() -> void:
	if Effects.any_stats and Effects.stat_key(effects) != _effect_stats:
		restat()


# --- Barriers (server; see Barriers) ----------------------------------------------

func add_barrier(k: int, amount: float, duration: float) -> void:
	barrier[k] += amount
	barrier_time[k] = maxf(barrier_time[k], duration)


## Takes `amount` out of the pools in `order`; returns how much they soaked up.
func absorb_barrier(order: Array[int], amount: float) -> float:
	var left := amount
	for k in order:
		var take := minf(barrier[k], left)
		barrier[k] -= take
		left -= take
	return amount - left


func clear_barriers() -> void:
	barrier = [0.0, 0.0, 0.0]
	barrier_time = [0.0, 0.0, 0.0]


func _step_barriers(delta: float) -> void:
	for k in barrier.size():
		if barrier[k] > 0.0:
			barrier_time[k] -= delta
			if barrier_time[k] <= 0.0:
				barrier[k] = 0.0


func armor_from_effects() -> float:
	var armor := 0.0
	for e in effects:
		armor += Effects.defs()[e].armor * int(effects[e][1])
	return armor


func resist_from_effects() -> float:
	var resist := 0.0
	for e in effects:
		resist += Effects.defs()[e].physical_resist * float(effects[e][2])
	return resist


func magic_resist_from_effects() -> float:
	var resist := 0.0
	for e in effects:
		resist += Effects.defs()[e].magic_resist * float(effects[e][2])
	return resist


## How much of the healing over time the status effects leave, 0 for none.
func regen_from_effects() -> float:
	var pct := 100.0
	for e in effects:
		pct += Effects.defs()[e].health_regen_pct * int(effects[e][1])
	return maxf(pct, 0.0) / 100.0


## Attack rate multiplier from the stat and status effects. Owning client: the same from its copy.
func attack_speed() -> float:
	var pct := float(stats.get("attack_speed_pct", 0.0))
	for e in effects:
		pct += Effects.defs()[e].attack_speed_pct * int(effects[e][1])
	return clampf(1.0 + pct / 100.0, 0.1, MAX_ATTACK_SPEED) * Dials.of("player_attack_speed")


# --- Client ----------------------------------------------------------------

func on_snapshot(s: Array, now: float) -> void:
	if is_local and float(s[8]) < hp:
		shake = minf(shake + (hp - float(s[8])) / maxf(float(stats["max_health"]), 1.0) * 4.0, 1.0)
		Rumble.play("hurt", clampf(0.6 + (hp - float(s[8])) / maxf(float(stats["max_health"]), 1.0) * 4.0, 0.6, 1.5))
	hp = s[8]
	gold = s[10]
	alive = s[11]
	waiting = s[14]
	revive_progress = s[16]
	if s.size() > 18:
		own_size = s[17]
		own_time = s[18]
		hero_level = s[19]
		xp = s[20]
	effects.clear()
	for entry: Array in s[12]:
		effects[entry[0]] = [entry[2], entry[1], 0.0, 0]
	_sync_effect_stats()
	barrier.assign(s[13])
	if is_local:
		pending_state = s
	else:
		mana = s[9]
		_follow_mana()
		# Another's motor and abilities come with some snapshots only (PlayerFeed).
		if s[6] != null:
			_take_abilities(s[6])
		if s[5] != null:
			PlayerMotor.unpack_state(motor, s[5])
		position = s[1]
		snaps.append([now, s[1], s[3], s[4]])
		if snaps.size() > 30:
			snaps.pop_front()


## Owning client: forget unacknowledged input, the server is not going to run it.
func stop_prediction() -> void:
	history.clear()
	_backs_then.clear()
	_mates_then.clear()
	render_prev = position
	render_cur = position


## Owning client, every physics tick.
func client_tick(delta: float) -> void:
	var shown := render_cur
	if not pending_state.is_empty():
		_reconcile(pending_state)
		pending_state = []
	if world.paused:
		render_prev = position
		render_cur = position
		return
	var frame := _sample_input(delta)
	world.platforms.client_frame(self, frame)
	yaw = frame[3]
	pitch = frame[4]
	history.append(frame)
	if history.size() > 120:
		var old := int(history.pop_front()[0])
		_backs_then.erase(old)
		_mates_then.erase(old)
	world.send_input(history.slice(maxi(0, history.size() - SEND_REDUNDANCY)))
	if alive:
		# Only this first run of the frame shows anything: replays after a correction stay silent.
		for id in _predict(frame, delta):
			_clicked.erase(id)
			var def: AbilityDef = Content.abilities[id]
			show_ability(def)
			if def.sound != "":
				Sfx.play(def.sound)
	render_prev = shown
	render_cur = position


func _reconcile(s: Array) -> void:
	var acked := int(s[7])
	# The server moved the player on purpose (a new run, a revival): no prediction could have known.
	var teleported: bool = s[15] != _teleports_seen
	_teleports_seen = s[15]
	for f: Array in history:
		if int(f[0]) == acked:
			world.platforms.synced(f)
			break
	while not history.is_empty() and int(history[0][0]) <= acked:
		history.pop_front()
	for kept: Dictionary in [_backs_then, _mates_then]:
		for old: int in kept.keys():
			if old <= acked:
				kept.erase(old)
	var predicted := position
	position = s[1]
	velocity = s[2]
	PlayerMotor.unpack_state(motor, s[5])
	mana = s[9]
	_take_abilities(s[6])
	if alive:
		for f in history:
			_predict(f, NetConst.PHYS_DT * MatchClock.speed())
		var off := predicted.distance_to(position)
		if off > 0.05 and acked > 0 and not teleported:
			corrections += 1
			max_correction = maxf(max_correction, off)
	# How far the server's answer moved us from where we had predicted to be.
	if not teleported:
		Perf.value("prediction_error_cm", predicted.distance_to(position) * 100.0)


func _take_abilities(entries: Array) -> void:
	var defs := Abilities.table()
	ability_state.clear()
	for entry: Array in entries:
		ability_state[defs[entry[0]].id] = entry.slice(1)


## Returns the abilities used.
func _predict(frame: Array, delta: float) -> Array[String]:
	return _simulate(frame, delta)


func _sample_input(delta: float) -> Array:
	seq += 1
	# The dead, and everybody on the end screen, send frames that ask for nothing.
	if not alive or world.run_over:
		_clicked.clear()
		_held.drop()
		zone_aim.stop()
		_drop_choice()
		return [seq, 0.0, 0.0, yaw, pitch, 0, [], 0]
	if scripted_input.is_valid():
		return scripted_input.call()
	if world.is_bot or world.autoplay:
		return _bot_input(delta)
	var mv := Vector2.ZERO
	var buttons := 0
	var pressed: Array = []
	for id: String in _clicked.keys():
		_clicked[id] -= delta
		if _clicked[id] <= 0.0:
			_clicked.erase(id)
	# A spectator's keys and buttons do nothing (the buttons switch who is watched, see _unhandled_input).
	if not alive:
		_clicked.clear()
	elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or sheet_open or Gamepad.controls_hero() \
			or InputCapture.holds("cursor") and not InputCapture.menu_over(world):
		if InputCapture.holds("move"):
			_held.drop("sprint")
			_held.drop("crouch")
		else:
			mv = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		if Gamepad.just_pressed("jump"):
			buttons |= NetConst.BTN_JUMP
		if Gamepad.pressed("jump"):
			buttons |= NetConst.BTN_JUMP_HELD
		# Switched on by a press, a run ends where the walking does, and a jump stands him up.
		if mv == Vector2.ZERO:
			_held.drop("sprint")
		if buttons & NetConst.BTN_JUMP:
			_held.drop("crouch")
		var toggles: bool = Settings.values.toggle_sprint
		if _held.down("sprint", toggles) or (not toggles and Gamepad.sprint_latched and not InputCapture.holds("move")):
			buttons |= NetConst.BTN_SPRINT
		if _held.down("crouch", Settings.values.toggle_crouch):
			buttons |= NetConst.BTN_CROUCH
		if Gamepad.just_pressed("interact"):
			buttons |= NetConst.BTN_INTERACT
		if Gamepad.just_pressed("reload"):
			buttons |= NetConst.BTN_RELOAD
		if Gamepad.pressed("interact"):
			buttons |= NetConst.BTN_INTERACT_HELD
		for id in Content.shared_actions:
			var key: ActionDef = Content.actions[id]
			if Gamepad.pressed(key.action()) if key.hold else Gamepad.just_pressed(key.action()):
				buttons |= ActionDef.bit(id)
		var placed := zone_aim.read_buttons()
		var put_away := choice_wheel != null and choice_wheel.was_put_away()
		if zone_aim.active() and not ability_state.has(zone_aim.ability):
			zone_aim.stop()
		for id: String in ability_state:
			if zone_aim.takes(id) or put_away and AbilityBinds.just_pressed(id):
				continue
			var def: AbilityDef = Content.abilities[id]
			if def.zone > 0.0:
				if _choose_zone(def, placed):
					pressed.append(Abilities.index_of(id))
				continue
			if not def.choices.is_empty():
				var choice := _choose_use(def)
				if choice >= 0:
					pressed.append(Abilities.chosen(id, choice))
				continue
			# The click is answered: from here on the throw goes by the button.
			if def.weapon and def.weapon.winding(ability_state[id]):
				_clicked.erase(id)
			var click := AbilityBinds.just_pressed(id)
			if def.attack and click and not (def.weapon and def.weapon.follows_button()):
				_clicked[id] = CLICK_BUFFER
				# A weapon that a mod holds back says so; one that only lacks mana stays silent.
				if Abilities.check(self, def, level_of(id)).cancel:
					Sfx.play("ability_denied")
			elif click and _refused(def):
				Sfx.play("ability_denied")
			# A charged or heating shot may be switched: one press starts to draw it, the next lets it go.
			if Settings.values.toggle_aim and def.weapon and def.weapon.charges_by_holding():
				_clicked.erase(id)
				if _held.down(AbilityBinds.action(id), true):
					pressed.append(Abilities.index_of(id))
			elif click or _clicked.has(id) or (def.hold and AbilityBinds.pressed(id)):
				pressed.append(Abilities.index_of(id))
	else:
		_held.drop()
		zone_aim.stop()
		_drop_choice()
	if InputCapture.holds("actions"):
		_clicked.clear()
	if not is_nan(move_yaw):
		mv = mv.rotated(yaw - move_yaw)
	return [seq, mv.x, mv.y, yaw, pitch, buttons, pressed, _view_tick()]


## An ability with a zone: its key shows the circle or puts it away. True once the place is chosen (`placed`) and the
## ability goes off there; if it can't just now, the circle stays.
func _choose_zone(def: AbilityDef, placed: bool) -> bool:
	var chosen := placed and zone_aim.ability == def.id
	if not chosen and not AbilityBinds.just_pressed(def.id):
		return false
	if not chosen and zone_aim.ability == def.id:
		zone_aim.stop()
	elif _refused(def) or chosen and float(motor["stun_time"]) > 0.0:
		Sfx.play("ability_denied")
	elif chosen:
		zone_aim.stop()
		return true
	else:
		zone_aim.begin(def.id)
	return false


func _drop_choice() -> void:
	if choice_wheel:
		choice_wheel.close()


## An ability with choices: which of them it is used as now, -1 for none. A short press is its last one again; held, its
## key opens the wheel, and letting it go takes what was pointed at.
func _choose_use(def: AbilityDef) -> int:
	if choice_wheel == null:
		choice_wheel = ChoiceWheel.new()
		add_child(choice_wheel)
	var mine := choice_wheel.ability == def.id
	if mine and (AbilityBinds.just_pressed(def.id) if Settings.values.toggle_wheel else not AbilityBinds.pressed(def.id)):
		return choice_wheel.let_go()
	if not mine and AbilityBinds.just_pressed(def.id):
		if _refused(def):
			Sfx.play("ability_denied")
		else:
			choice_wheel.press(def, choice_of(def.id))
	return -1


## Whether a press of the ability just now does nothing: not allowed, no mana, or no charge left. A held ability is only
## waiting for its next turn.
func _refused(def: AbilityDef) -> bool:
	if not def.hold and int(ability_state[def.id][0]) < 1:
		return true
	var terms := Abilities.check(self, def, level_of(def.id))
	return terms.cancel or (mana < terms.mana and not Abilities.infinite_mana)


## The server tick of the enemies on screen, for the server's lag compensation.
func _view_tick() -> int:
	return world.enemy_view.view_tick(Time.get_ticks_msec() / 1000.0) if world.enemy_view else 0


## Test bot: it goes for the landing zone, and once the countdown runs it fights on near its middle.
func _bot_leaves() -> bool:
	var zone: Dictionary = world.evacuation_view.state
	return zone.stage == "open" or (zone.stage == "leaving" and position.distance_to(zone.center) > zone.radius * 0.5)


## Test bot: walks to chests, barrels and pickups it can use, otherwise attacks the nearest enemy with whatever reaches it.
func _bot_input(delta: float) -> Array:
	var buttons := NetConst.BTN_SPRINT
	var mv := Vector2.ZERO
	var b_yaw := yaw
	var b_pitch := 0.0
	_bot_timer -= delta
	_bot_interact_cd -= delta
	if _bot_timer <= 0.0:
		_bot_timer = randf_range(1.0, 3.0)
		_bot_move = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0))
	# Once the boss point is activated it stays with the fight and the way off.
	var chest: Variant = null
	if world.boss_view == null or world.boss_view.state.stage == "idle":
		chest = world.bot_find_loot(self)
	var target: Variant = world.bot_find_enemy(position)
	var pressed: Array = []
	var fallen := world.bot_find_fallen(self)
	if world.in_flight():
		# Aboard the ship: to the hatch.
		var hatch := ShipBay.ORIGIN + ShipBay.HATCH
		b_yaw = PlayerMotor.yaw_to(position, hatch)
		if Vector2(hatch.x - position.x, hatch.z - position.z).length() > ShipBay.HATCH_HALF * 0.5:
			mv = Vector2(0.0, -1.0)
	elif fallen:
		b_yaw = PlayerMotor.yaw_to(position, fallen.position)
		if Revival.in_reach(self, fallen):
			buttons |= NetConst.BTN_INTERACT_HELD
		else:
			mv = Vector2(0.0, -1.0)
	elif world.evacuation_view and _bot_leaves():
		var zone: Dictionary = world.evacuation_view.state
		b_yaw = PlayerMotor.yaw_to(position, zone.center)
		mv = Vector2(0.0, -1.0)
		if zone.stage == "open" and _bot_interact_cd <= 0.0:
			buttons |= NetConst.BTN_INTERACT
			_bot_interact_cd = 0.5
	elif chest != null:
		b_yaw = PlayerMotor.yaw_to(position, chest)
		mv = Vector2(0.0, -1.0)
		if position.distance_to(chest) < 2.5 and _bot_interact_cd <= 0.0:
			buttons |= NetConst.BTN_INTERACT
			_bot_interact_cd = 0.5
	elif target != null:
		var aim_from := eye()
		var aim_at: Vector3 = target + Vector3(0.0, 0.3, 0.0)
		b_yaw = PlayerMotor.yaw_to(aim_from, aim_at)
		var d := aim_at - aim_from
		b_pitch = atan2(d.y, Vector2(d.x, d.z).length())
		var dist := position.distance_to(target)
		for id: String in ability_state:
			var def: AbilityDef = Content.abilities[id]
			var full := def.weapon != null and def.weapon.charge_time > 0.0 \
				and float(ability_state[id][WeaponDef.GAUGE]) >= 1.0
			if def.reach > 0.0 and dist <= def.reach and not full:  # a drawn bow is let go
				pressed.append(Abilities.index_of(id) if def.choices.is_empty() else Abilities.chosen(id, randi() % def.choices.size()))
		mv = _bot_move * 0.6
	else:
		mv = _bot_move
		b_yaw += delta
	if randf() < 0.01:
		buttons |= NetConst.BTN_JUMP
	if PlayerMotor.flies(stats) and fmod(position.x + position.z, 8.0) < 3.0:
		buttons |= NetConst.BTN_JUMP_HELD
	# In about half of its wandering spells it holds crouch in the air and through the slide that follows.
	if _bot_move.x > 0.0 and (not bool(motor["grounded"]) or motor["slide_vel"] != Vector3.ZERO):
		buttons |= NetConst.BTN_CROUCH
	# Now and then it crouches on the ground for a while, whatever it is doing (its weapons are refused).
	_bot_crouch_left -= delta
	if _bot_crouch_left <= 0.0:
		_bot_crouched = not _bot_crouched
		_bot_crouch_left = randf_range(1.5, 3.0) if _bot_crouched else randf_range(3.0, 6.0)
	if _bot_crouched and bool(motor["grounded"]):
		buttons = (buttons & ~(NetConst.BTN_SPRINT | NetConst.BTN_JUMP)) | NetConst.BTN_CROUCH
	for id: String in ability_state:
		if (Content.abilities[id] as AbilityDef).reach <= 0.0 and randf() < 0.02:
			pressed.append(Abilities.index_of(id))
	return [seq, mv.x, mv.y, wrapf(b_yaw, -PI, PI), b_pitch, buttons, pressed, _view_tick()]


func _unhandled_input(event: InputEvent) -> void:
	if not is_local or world == null or world.is_bot:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion: InputEventMouseMotion = event
		# The interface's size is no business of the mouse's: a move turns the camera the same at any.
		look(motion.relative * get_window().content_scale_factor)
	elif event is InputEventMouseButton and event.pressed and _spectating() \
			and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or sheet_open):
		var button := (event as InputEventMouseButton).button_index
		if button == MOUSE_BUTTON_LEFT:
			world.spectator.cycle(1)
		elif button == MOUSE_BUTTON_RIGHT:
			world.spectator.cycle(-1)
	# Esc (the in-game menu) is handled by main.gd.
	elif Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and InputCapture.catches(event, world):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Turns the aim by a mouse movement.
func look(relative: Vector2) -> void:
	var sens := MOUSE_SENSITIVITY * float(Settings.values.mouse_sensitivity)
	turn_by(-relative.x * sens, -relative.y * sens * (-1.0 if Settings.values.invert_y else 1.0))


## Turns the aim (radians). While paused only the camera turns, around the player who stands still.
func turn_by(turn: float, tilt: float) -> void:
	if InputCapture.holds("look"):
		return
	if _spectating():
		world.spectator.look(turn, tilt)
	elif world.paused:
		orbit.x = wrapf(orbit.x + turn, -PI, PI)
		orbit.y = clampf(pitch + orbit.y + tilt, -1.4, 1.3) - pitch
	else:
		yaw = wrapf(yaw + turn, -PI, PI)
		pitch = clampf(pitch + tilt, -1.4, 1.3)


func _spectating() -> bool:
	return world.spectator != null and world.spectator.active()


## Brings the camera back to the aim by the time the match runs again.
func _return_orbit(delta: float) -> void:
	if not world.paused:
		orbit = Vector2.ZERO
	elif world.resume_in > 0.0 and world.resume_in <= ORBIT_RETURN_TIME:
		orbit -= orbit * minf(delta / world.resume_in, 1.0)


func _process(delta: float) -> void:
	if world == null or world.is_server or visual == null:
		return
	if animator:
		if _arriving and alive and _can_arrive(delta):
			_arriving = false
			animator.revive()
			animator.appear()
			if is_local:
				Sfx.play("player_revived")
		if alive:
			animator.revive()
		else:
			animator.die()
	# The body stays for teammates to revive; one who joined late has none.
	visual.visible = (not _arriving if alive else not waiting) \
		and not (world.evacuation_view and world.evacuation_view.took(self)) and not camera_hidden
	if rig:
		if _arriving and alive and _can_arrive(delta):
			_arriving = false
			rig.arrive()
			if is_local:
				Sfx.play("player_revived")
	else:
		_figure.scale = Vector3.ONE * size_scale()  # a rig draws itself as big as it is
	if _tag:
		TeammateInfo.show_tag(_tag, self)
	_show_mana_on_ghost()
	if is_local:
		# Draw between the last two physics positions so motion is smooth at any frame rate.
		var p: Vector3 = drawn_place()[0]
		visual.global_transform = Transform3D(Basis(Vector3.UP, yaw), p)
		_follow_mount()
		_pose()
		_meet_water(p, delta)
		_sounds.advance(p, delta)
		if camera_rig:
			var real_delta := MatchClock.real_delta(delta)
			_return_orbit(real_delta)
			var cam_yaw := yaw + orbit.x
			var own := Transform3D(Basis.from_euler(Vector3(pitch + orbit.y, cam_yaw, 0.0)),
				eye(p, cam_yaw))
			if world.spectator:
				world.spectator.place(camera_rig, own, real_delta)
			else:
				camera_rig.global_transform = own
			if world.evacuation_view:
				camera_rig.global_transform = world.evacuation_view.camera_from(camera_rig.global_transform, world.view_player())
			_update_camera(delta)
			# While paused too: the camera can be turned then.
			var parting := farewell != null and not farewell.over()
			if _farewell_seen and not parting:
				camera.global_transform = _farewell_view
				camera_rig.come_from(camera)
			camera_rig.update(world.level.layout if world.level else null, real_delta)
			_farewell_seen = parting
			if parting:
				_farewell_view = farewell.view(camera.global_transform, not Settings.values.menu_motion)
				camera.global_transform = _farewell_view
			# Over everything: a mod's or a cutscene's camera.
			ViewControl.apply(self, world.view_player() if _spectating() else self, _view)
			underwater.update(world.level, camera)
		zone_aim.follow(world, peer_id, p - position)
	else:
		_interpolate_remote()
		_meet_water(visual.global_position, delta)
		_follow_mount()
		_pose()
	_lie(delta)


func _meet_water(feet: Vector3, delta: float) -> void:
	if _arriving or waiting or (not is_local and snaps.is_empty()):
		water_entry.forget()
	else:
		water_entry.follow(self, feet, delta)


## Client: he enters the world, or a new run begins: he comes into being out of a cloud (PlayerAnimator.appear) as soon
## as he is alive and known where.
func arrive() -> void:
	if animator or rig:
		_arriving = true
		_arriving_for = 0.0


## The first frames after loading are long ones: nobody would see it begin.
func _can_arrive(delta: float) -> bool:
	_arriving_for += delta
	return (is_local or not snaps.is_empty()) and (delta < 0.1 or _arriving_for > 1.0)


## A dead body lies the way it fell, wherever its owner looks now; the server says where, and brings one that died in
## the air down to the ground. A model with no death to play is laid on its back. The tag comes down over the body.
func _lie(delta: float) -> void:
	var flat := not alive and rig == null and not (animator != null and animator.shows_death())
	if _tag:
		var height := move_toward(_tag.position.length(), (TAG_HEIGHT if alive else LYING_TAG_HEIGHT) * size_scale(),
			delta * 1.5 * size_scale())
		_tag.position = Vector3(0.0, 0.0, -height) if flat else Vector3(0.0, height, 0.0)
	if alive or (not is_local and snaps.is_empty()):  # else it was not stood up this frame
		_lying = false
		return
	if not _lying:
		_lying = true
		_lies_facing = visual.global_transform.basis
	visual.global_transform.basis = _lies_facing
	if flat:
		visual.global_transform *= Transform3D(Basis(Vector3.RIGHT, PI * 0.5),
			Vector3(0.0, LYING_HEIGHT * built_size(), 0.0))


## Field of view, shake and the length of the camera's arm.
func _update_camera(delta: float) -> void:
	var fov := float(Settings.values.fov) + (RUSH_FOV * _rush if Settings.values.camera_shake else 0.0)
	var followed := world.view_player() if _spectating() else self
	var back := followed.camera_back()
	_view = {}
	if Hooks.has_handlers("camera.update"):
		_view = Hooks.emit("camera.update", ViewControl.offer({"world": world, "player": followed, "camera": camera,
			"distance": back, "fov": fov, "delta": delta}, self, followed))
		back = _view.distance
		fov = _view.fov
	camera.fov = clampf(fov, 1.0, 179.0)
	camera_rig.length = lerpf(camera_rig.length, back, 1.0 - exp(-CAMERA_FOLLOW * delta))
	camera.rotation_degrees = _kick
	if delta <= 0.0:
		return  # paused: a shake stands still too
	_rush = lerpf(_rush, 1.0 if _dashing() else 0.0, 1.0 - exp(-delta * (30.0 if _dashing() else 7.0)))
	shake = move_toward(shake, 0.0, delta * 2.5)
	var amount := shake * shake * 0.25 if Settings.values.camera_shake else 0.0
	camera.h_offset = randf_range(-amount, amount)
	camera.v_offset = randf_range(-amount, amount)
	var left := minf(delta, 0.1)
	while left > 0.0:  # small steps: the spring is stiff
		var dt := minf(left, 1.0 / 120.0)
		left -= dt
		_kick_speed += (_kick * -KICK_STIFFNESS - _kick_speed * KICK_DAMPING) * dt
		_kick += _kick_speed * dt
	camera.rotation_degrees = _kick


## How far behind it the camera wants to hang now, metres.
func camera_back() -> float:
	var hero: CharacterDef = Content.characters.get(character)
	var back := hero.camera if hero and hero.camera > 0.0 else CAMERA_DISTANCE * lerpf(1.0, built_size(), CAMERA_OF_SIZE)
	if motor["slide_vel"] != Vector3.ZERO:
		back *= CAMERA_DISTANCE_SLIDE / CAMERA_DISTANCE
	return back * growth()


## Owning client: hides `body` for the camera (ViewControl), and shows again the one hidden before.
func hide_for_camera(body: Player) -> void:
	if is_instance_valid(_camera_hides) and _camera_hides != body:
		_camera_hides.camera_hidden = false
		if _camera_hides.visual:
			_camera_hides.visual.visible = true
	_camera_hides = body
	if body:
		body.camera_hidden = true
		if body.visual:
			body.visual.visible = false


## Throws the camera off: degrees per second of pitch, yaw and roll; it swings back by itself.
func kick_camera(speed: Vector3) -> void:
	if is_local and Settings.values.camera_shake:
		_kick_speed += speed * float(Settings.values.camera_kick)


## Animates the model from how it moves. In a dash or a slide it faces where it is carried.
func _pose(delta: float = get_process_delta_time()) -> void:
	var burst := ""
	var way := Vector3.ZERO
	if float(motor["burst_time"]) > 0.0 and bool(motor["burst_hover"]):
		burst = "dash"
		way = motor["burst_vel"]
	elif motor["slide_vel"] != Vector3.ZERO:
		burst = "slide"
		way = motor["slide_vel"]
	if burst == "slide":
		_dash_turn = 0.0
		visual.global_transform.basis = Basis(Vector3.UP, PlayerMotor.yaw_to(Vector3.ZERO, way))
	else:
		_turn_to_dash(delta, way)
	if _dash_trail:
		_dash_trail.advance(delta, _dashing(), way, bool(motor["grounded"]))
	if _ward:
		if rig:  # not a child of a scaled figure
			_ward.fit(size_scale())
		_ward.advance(delta, alive and (warded or float(motor["invuln_time"]) > 0.0), rig == null and burst == "")
	if rig:
		_move_rig(delta)
	if animator:
		var t := visual.global_transform
		animator.set_empty(world.thrown_view != null and Abilities.hand_empty(ability_state))
		animator.set_stock(world.thrown_view.stock(self) if world.thrown_view else -1)
		animator.weak = _is_weak(animator.weak)
		animator.look = pitch if is_local else asin(clampf(_seen_aim.y, -1.0, 1.0))
		_show_windup(delta)
		animator.update(delta * time_rate(), t.origin, -t.basis.z, bool(motor["grounded"]), burst,
			bool(motor.get("crouching", false)), "stunned" if float(motor["stun_time"]) > 0.0 else _stance())
		var air_jumps := int(motor["air_jumps"])
		if air_jumps > _air_jumps_shown:
			animator.air_jump()
		_air_jumps_shown = air_jumps


## The stance a mod or the console gave the body; one that can fly does so by itself.
func _stance() -> String:
	return "fly" if stance == "" and PlayerMotor.flies(stats) else stance


func _move_rig(delta: float) -> void:
	var hangs := SurfaceWalk.normal(motor) if _mount.is_empty() else _mount_normal
	rig.alive = alive
	rig.stunned = alive and float(motor["stun_time"]) > 0.0
	rig.weak = _is_weak(rig.weak)
	rig.update(delta * time_rate(), visual.global_position + Vector3.UP * SurfaceWalk.RIDE * size_scale(),
		hangs if hangs != Vector3.ZERO else Vector3.UP, PlayerMotor.aim_dir(yaw, pitch) if is_local else _seen_aim,
		bool(motor["grounded"]), size_scale(), SurfaceWalk.leaping(motor))


## Fires the turret this ability has on the player's rig (CharacterDef.rig), if there is one; it comes up first if another
## is. delay: seconds until the shot. Clients only: for AbilityDef.play.
func fire_turret(ability: String, power: float = 1.0, delay: float = 0.0) -> void:
	if rig:
		rig.fire(ability, power, delay, repeating)


## Where a shot leaves the gun the player is drawn with, or `fallback` without a rig.
func muzzle(fallback: Vector3) -> Vector3:
	return rig.muzzle(fallback) if rig else fallback


func _on_stepped(at: Vector3, strength: float) -> void:
	if not alive or world.is_bot:
		return
	# Three feet come down nearly together: one sound for them.
	var now := Time.get_ticks_msec()
	if now - _stepped_at < 60:
		return
	_stepped_at = now
	if is_local:
		Sfx.play(rig.step_sound, linear_to_db(strength))
	else:
		Sfx.play_at(rig.step_sound, at, linear_to_db(strength))


## A weapon held back for a throw: the arm is drawn back and the charge gathers on the shaft.
func _show_windup(delta: float) -> void:
	var weapon: WeaponDef = null
	var now := 0.0
	for id: String in ability_state:
		var def: AbilityDef = Content.abilities[id]
		var w := def.weapon
		if alive and w and w.winding(ability_state[id]):
			weapon = w
			now = w.charge_of(float(ability_state[id][WeaponDef.GAUGE]), def.charge_at(level_of(id, "charge_time")))
	if weapon:
		_unwound = 0.0
		animator.wind_up(weapon.throw_time / attack_speed() / maxf(time_rate(), 0.01), now)
	else:
		# Of another player the snapshot may come before the word that he has thrown.
		_unwound += delta
		if is_local or _unwound > LET_DOWN_AFTER:
			animator.let_down()
	if _charge == null:
		if now <= 0.0 or world.is_bot or not visual.is_inside_tree():
			return
		_charge = ThrowCharge.new()
		_charge.splashes = world.fx_root()
		visual.add_child(_charge)
	if _charge.advance(delta, weapon_pose(), now, weapon != null) and weapon.charged_sound != "":
		if is_local:
			Sfx.play(weapon.charged_sound)
		else:
			Sfx.play_at(weapon.charged_sound, _charge.global_position)


## Whether a dash carries him right now: the push-off before it is over.
func _dashing() -> bool:
	return float(motor["burst_time"]) > 0.0 and float(motor["burst_wait"]) <= 0.0 and bool(motor["burst_hover"])


## The model whips round to the way of a dash and comes back to where the player looks after it. way: zero without one.
func _turn_to_dash(delta: float, way: Vector3) -> void:
	if way == Vector3.ZERO and _dash_turn == 0.0:
		return
	var looks := visual.global_transform.basis.get_euler().y
	var goal := wrapf(PlayerMotor.yaw_to(Vector3.ZERO, way) - looks, -PI, PI) if way != Vector3.ZERO else 0.0
	var pace := DASH_TURN_IN if way != Vector3.ZERO else DASH_TURN_OUT
	_dash_turn = lerp_angle(_dash_turn, goal, 1.0 - exp(-delta * pace))
	if goal == 0.0 and absf(wrapf(_dash_turn, -PI, PI)) < 0.01:
		_dash_turn = 0.0
	visual.global_transform.basis = Basis(Vector3.UP, looks + _dash_turn)


## Nearly dead: from the health the heartbeat starts at, until a little more than that is back.
func _is_weak(was: bool) -> bool:
	return alive and hp < float(stats.get("max_health", 100.0)) * (PlayerSounds.LOW_HEALTH + (0.05 if was else 0.0))


## The look of an ability that was used: its `play`, the "use" effect and the animation it names. Clients only.
## Without a `play` the ring (or the "use" effect in its place) is drawn by the world.
func show_ability(def: AbilityDef) -> void:
	# A weapon's recoil goes with the weapon (WeaponFx); of anything else it comes as it is used.
	if def.weapon == null and def.impact.has("kick"):
		kick_camera(def.impact.kick)
	if def.play.is_valid():
		def.play.call(self)
		for wait in Abilities.repeats(def, stats, attack_speed(), level_of(def.id, "cooldown")):
			_show_again(def, wait)
		if def.vfx.has("use") and not world.is_bot and world.fx_root():
			var at := position + Vector3(0.0, 0.9 * size_scale(), 0.0)
			Fx.play(def.vfx.use, world.fx_root(), {"position": at, "color": def.color, "player": self, "important": is_local})
	if def.animation != "":
		play_animation(def.animation)


## The look and sound of an attack that goes off again by itself (Abilities.repeats).
func _show_again(def: AbilityDef, wait: float) -> void:
	# A tween of the player's own, not a timer: it goes with the player when the world is left.
	var again := create_tween()
	again.tween_interval(wait)
	again.tween_callback(func() -> void:
		if not alive or float(motor["stun_time"]) > 0.0:
			return
		# A blow of the whole body is under way already: it can't begin anew.
		if not def.swing:
			repeating = true
			def.play.call(self)
			repeating = false
		if def.sound != "":
			if is_local:
				Sfx.play(def.sound)
			else:
				Sfx.play_at(def.sound, middle()))


## Plays a mod's animation (AnimationDef id) once, over the whole body or from the waist up. Clients only, looks only.
func play_animation(id: String) -> bool:
	return animator != null and animator.play_action(id)


## The effect drawn for this player in place of the game's `slot`: the ability's, else its character's, else it.
func vfx_id(slot: String, def: AbilityDef = null) -> String:
	if def and def.vfx.has(slot):
		return def.vfx[slot]
	var own: CharacterDef = Content.characters.get(character)
	return own.vfx.get(slot, slot) if own else slot


## Fx "dash_trail": the next push of a dash leaves its trail.
func arm_dash_trail(color: Color, size: float, duration: float) -> void:
	if _dash_trail:
		_dash_trail.arm(color, size, duration)


## Plays a polearm attack on the model.
func play_attack(heavy: bool) -> void:
	if animator:
		animator.attack(heavy, attack_speed())


## Plays the next blow of the polearm combo (PlayerMotor.next_blow counts it) and, on the owning client, makes
## it felt when the blade lands: what it meets is jolted and sparks, the blade bites, the camera is thrown the
## way it goes. period: the attack's cooldown; reach, half_angle: as in World.melee_targets; hit_sound: SoundDef
## id. The server should deal the damage SwingLayer.hit_delay() seconds after the ability is used.
func play_swing(period: float, reach: float, half_angle: float, hit_sound: String) -> void:
	if animator == null:
		return
	_blow = {"step": int(motor["combo"]), "reach": reach, "angle": half_angle, "sound": hit_sound}
	animator.attack(false, attack_speed(), _blow.step, period)


## The push of a dash (PlayerMotor.burst with `hover`) leaves a trail of this colour, and the owner's camera is thrown
## back by it. Clients only: for AbilityDef.play. The animation goes by the movement itself.
func play_dash(color: Color = GroundRibbon.COLOR) -> void:
	if world.fx_root():
		Fx.show(vfx_id("dash_trail"), world.fx_root(), {"position": position, "color": color, "player": self})
	kick_camera(Vector3(-14.0, 0.0, 0.0))


## Throws the weapon from the left hand (the animation only). throw_time: seconds until it leaves the hand.
func play_throw(throw_time: float = ThrowLayer.RELEASE) -> void:
	if animator:
		animator.throw_weapon(-1, throw_time)
	kick_camera(Vector3(-8.0, -8.0, -6.0))


## Where the polearm is in the left hand, or would be while it is away, in global space.
func weapon_pose() -> Transform3D:
	var pose := animator.weapon_pose() if animator else Transform3D.IDENTITY
	if pose == Transform3D.IDENTITY:
		var stand := visual.global_transform if visual else global_transform
		return stand * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(-0.4, 1.2, -0.2))
	return pose


## The way the blade of a combo blow moves in front of the player: right, left, right.
func blow_side(step: int) -> Vector3:
	return Basis(Vector3.UP, yaw) * (Vector3.LEFT if step == 1 else Vector3.RIGHT)


func _on_struck() -> void:
	if _blow.is_empty() or not alive:
		return
	var step: int = _blow.step
	var finisher := step == 2
	if finisher and bool(motor["grounded"]):
		world.fx_stamp(self, 2.2)
	if not is_local:
		return
	var way := -1.0 if step != 1 else 1.0  # yaw: + to the left
	var power := 1.5 if finisher else 1.0
	var hits := world.fx_melee(self, _blow.reach, _blow.angle, blow_side(step), power, _blow.sound)
	# The weight of the swing itself pulls the view a little; meeting a body jars it.
	kick_camera(Vector3(-8.0, 14.0 * way, 16.0 * way) * power)
	if hits > 0:
		animator.hold((0.11 if finisher else 0.065) * float(Settings.values.hit_stop))
		kick_camera(Vector3(-26.0, 22.0 * way, 30.0 * way) * power)
		shake = maxf(shake, 0.55 if finisher else 0.35)
		if finisher:
			Rumble.play("blow")


## Took a hit of this much damage: the body is jolted, the harder the more of its health that is.
func play_hurt(damage: float = INF) -> void:
	if rig:
		rig.jolt(Vector3(randf_range(-1.0, 1.0), -0.3, randf_range(-1.0, 1.0)),
			clampf(0.5 + 3.0 * damage / maxf(float(stats.get("max_health", 100.0)), 1.0), 0.5, 1.5))
	if animator:
		animator.hurt(clampf(0.5 + 3.0 * damage / maxf(float(stats.get("max_health", 100.0)), 1.0), 0.5, 1.25))


## Throws a bolt with the right hand (the animation only: animator.cast_released says when to spawn it).
func play_cast() -> bool:
	return animator != null and animator.cast()


## How solid the ghostly parts of the body are, 0 to 1: 1 solid, 0 barely visible.
func set_ghost_presence(presence: float) -> void:
	if visual:
		Models.set_ghost_presence(visual, presence)


## How solid they are drawn now.
func ghost_presence() -> float:
	return clampf(_ghost_shown, 0.0, 1.0)


## The light of his ward, for a mod's own look.
func tint_ward(color: Color) -> void:
	if _ward:
		_ward.tint(color)


## The ghostly parts of the body are as solid as the mana is full (in percent of max mana); they go out in death.
func _show_mana_on_ghost() -> void:
	var full := float(stats.get("max_mana", 0.0))
	var presence := clampf(mana / full, 0.0, 1.0) if full > 0.0 else 0.0
	if animator:
		presence = animator.ghost_presence(presence)
	if absf(presence - _ghost_shown) >= 0.005:
		_ghost_shown = presence
		set_ghost_presence(presence)


## Where the right palm is on the model now, or `fallback` without the model.
func hand_position(fallback: Vector3) -> Vector3:
	return CastLayer.palm_of(_skeleton, fallback)


func _interpolate_remote() -> void:
	if snaps.is_empty():
		return
	var seen := _seen_at(Time.get_ticks_msec() / 1000.0 - NetConst.INTERP_DELAY)
	var p: Vector3 = drawn_place()[0] if TeammateHold.carrier(motor) != 0 and alive else _on_mover(seen[0])
	visual.global_transform = Transform3D(Basis(Vector3.UP, seen[1]), p)
	_seen_aim = PlayerMotor.aim_dir(seen[1], seen[2])


## Client: [position, yaw, pitch] of another's body at the time `t`, from its snapshots.
func _seen_at(t: float) -> Array:
	if snaps.is_empty():
		return [position, yaw, 0.0]
	for i in range(snaps.size() - 1, 0, -1):
		var a: Array = snaps[i - 1]
		var b: Array = snaps[i]
		if a[0] <= t and t <= b[0]:
			var k: float = (t - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.0001)
			return [(a[1] as Vector3).lerp(b[1], k), lerp_angle(a[2], b[2], k), lerpf(a[3], b[3], k)]
	return [snaps[-1][1], snaps[-1][2], snaps[-1][3]]


## Client: [position, yaw] the body is drawn at this frame. One that holds on to a teammate is drawn on them as they are
## drawn, not where its own snapshots put it.
func drawn_place(depth: int = 0) -> Array:
	var own: Array
	if is_local:
		own = [render_prev.lerp(render_cur, Engine.get_physics_interpolation_fraction()), yaw]
	else:
		own = _seen_at(Time.get_ticks_msec() / 1000.0 - NetConst.INTERP_DELAY)
		own[0] = _on_mover(own[0])
	var on := TeammateHold.carrier(motor) if alive else 0
	var under: Player = world.players.get(on) if on != 0 else null
	if under == null or depth >= world.players.size():
		return own
	var at := under.drawn_place(depth + 1)
	var spot := TeammateHold.spot(under._body(at[0], at[1], Vector3.ZERO), motor["grip"][TeammateHold.HOLD],
		SurfaceWalk.RIDE * size_scale())
	return [spot.position, own[1]]


## Client: where another's body is drawn while there are platforms.
func _on_mover(at: Vector3) -> Vector3:
	if world.level.movers == null:
		return at
	var ride: Array = motor["ride"]
	# One sitting is on its seat of the platform as drawn; one standing on it goes with it.
	if ride.size() == 4 and world.level.movers.list.has(ride[0]) and world.level.movers.list[ride[0]].has("drawn"):
		return (world.level.movers.list[ride[0]].drawn as Transform3D) * (ride[2] as Vector3)
	return world.level.movers.shown(at)


## Client, every frame: a rig on a teammate goes along with them and feels them under its feet, and one who holds on to
## the body the camera is behind is drawn see-through, so as not to fill the screen.
func _follow_mount() -> void:
	var on := TeammateHold.carrier(motor) if alive else 0
	var under: Player = world.players.get(on) if on != 0 else null
	var was := _mount
	_mount = {}
	if under:
		var at := under.drawn_place()
		_mount = under._body(at[0], at[1], Vector3.ZERO)
		_mount_normal = TeammateHold.spot(_mount, motor["grip"][TeammateHold.HOLD], 0.0).normal
	if rig:
		if _mount.is_empty():
			if not was.is_empty():
				rig.probe = Callable()
		else:
			rig.probe = _feel_mount
			if not was.is_empty():
				rig.carried(Transform3D(Basis(Vector3.UP, _mount.yaw), _mount.position)
					* Transform3D(Basis(Vector3.UP, was.yaw), was.position).affine_inverse())
	var seen_through: Player = world.view_player()
	var fade := under != null and seen_through != null and seen_through != self \
		and TeammateHold.rides(world.players, peer_id, seen_through.peer_id)
	if fade != _faded:
		_faded = fade
		for mesh: GeometryInstance3D in visual.find_children("*", "GeometryInstance3D", true, false):
			mesh.transparency = RIDER_FADE if fade else 0.0
	if _tag and fade:
		_tag.visible = false


func _feel_mount(from: Vector3, to: Vector3) -> Dictionary:
	return TeammateHold.ray(_mount, from, to)


## Client: the bones of the drawn model, null without any.
func skeleton() -> Skeleton3D:
	return _skeleton


func _build_visual() -> void:
	visual = Node3D.new()
	visual.top_level = true
	add_child(visual)
	_figure = Node3D.new()
	visual.add_child(_figure)
	var path := Models.path_of(character)
	_skin_id = str(Unlocks.skins.get(peer_id, ""))
	var skin: SkinDef = Content.skins.get(_skin_id)
	var model := Models.player(Palette.solid(Palette.PLAYER_BODY), Skins.neon(skin), path)
	if model:
		_figure.add_child(model)
		Skins.paint(model, skin)
		var skeletons := model.find_children("*", "Skeleton3D", true, false)
		_skeleton = skeletons[0] as Skeleton3D if not skeletons.is_empty() else null
		if _skeleton:
			CastLayer.watch_palm(_skeleton)
			_dash_trail = DashTrail.new()
			_skeleton.add_child(_dash_trail)
			_dash_trail.setup(_skeleton, self)
		accessories = Accessories.dress(model, path)
		accessories.world = world
		accessories.show_items(items)
		var anim := Models.animation_player(model)
		if anim:
			animator = PlayerAnimator.new(anim, character)
			animator.struck.connect(_on_struck)
		var def: CharacterDef = Content.characters.get(character)
		rig = WalkerRig.make(model, def.rig) if def else null
		if rig:
			rig.stepped.connect(_on_stepped)
		if def and def.aura != "":
			Fx.show(def.aura, visual, {"player": self})
	else:
		_build_plain_body()
	_ward = SlideWard.new()
	_figure.add_child(_ward)
	if not is_local:
		var label := Label3D.new()
		_tag = label
		label.text = player_name.to_upper()
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true
		label.pixel_size = 0.004
		label.font = HudStyle.font(600)
		label.font_size = 40
		label.outline_size = 7
		label.outline_modulate = Color(0.01, 0.02, 0.06, 0.85)
		label.modulate = Palette.PLAYER_NEON.lightened(0.4)
		label.position.y = TAG_HEIGHT
		visual.add_child(label)
	PlayerDress.built(self)


## It becomes another character while it is in the match: on a client its model changes.
func change_character(id: String) -> void:
	if id == character:
		return
	character = id
	recompute_stats()  # a character may have a body of its own (CharacterDef.stats)
	_rebuild_visual()


## The skin the server says this player wears has changed.
func refresh_skin() -> void:
	if str(Unlocks.skins.get(peer_id, "")) != _skin_id:
		_rebuild_visual()


func _rebuild_visual() -> void:
	if visual == null:
		return
	remove_child(visual)
	visual.queue_free()
	_skeleton = null
	accessories = null
	_dash_trail = null
	_charge = null
	animator = null
	rig = null
	_figure = null
	_tag = null
	_blow = {}
	_ghost_shown = -1.0
	_lying = false
	_mount = {}
	_faded = false
	_build_visual()


## Primitive stand-in for when the player model is missing.
func _build_plain_body() -> void:
	var body := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.32
	capsule.height = 1.8
	body.mesh = capsule
	body.position.y = 0.9
	body.material_override = Palette.solid(Palette.PLAYER_BODY)
	_figure.add_child(body)
	var visor := MeshInstance3D.new()
	var visor_mesh := BoxMesh.new()
	visor_mesh.size = Vector3(0.42, 0.1, 0.12)
	visor.mesh = visor_mesh
	visor.position = Vector3(0.0, 1.55, -0.27)
	visor.material_override = Palette.glow(Palette.PLAYER_NEON, 3.0)
	_figure.add_child(visor)
	var stripe := MeshInstance3D.new()
	var stripe_mesh := BoxMesh.new()
	stripe_mesh.size = Vector3(0.05, 1.1, 0.05)
	stripe.mesh = stripe_mesh
	stripe.position = Vector3(0.0, 0.95, 0.31)
	stripe.material_override = Palette.glow(Palette.PLAYER_NEON, 2.0)
	_figure.add_child(stripe)


func _build_camera() -> void:
	camera = Camera3D.new()
	camera.fov = 80.0
	# Far enough for the vista beyond the world (kilometres); the haze hides the rest.
	camera.far = Level.CAMERA_FAR
	camera_rig = CameraArm.new(camera, CAMERA_DISTANCE, [get_rid()])
	add_child(camera_rig)
	underwater = UnderwaterView.new()
	camera.add_child(underwater)
	camera.current = true
