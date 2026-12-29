extends RefCounted
## The boss of the Frozen Reach, the Rime Knight (Стылый рыцарь): something that stood at the pass until the ice and
## the black rock closed over it, crowned with thorns, with one long blade. The duellist among the bosses: it circles
## its opponent with the blade held out, and each blow has a stance of its own, held a clear moment and shown before it
## lands. What it does is written down in docs/bosses/frozen_knight.md. Its looks are frozen_knight_fx.gd, its bursts of
## ice the planet's (frozen_fauna.gd, "frozen_crack_burst"). Registered like any mod's content.
##
## It names its planet itself, so it comes nowhere else.
## Health and blows are counted in docs/bosses/frozen_knight.md; tools/tests/perf/boss_balance.gd measures bosses.

const Me := preload("frozen_knight.gd")
const Looks := preload("frozen_knight_fx.gd")

const ID := "frozen_knight"
const PLANET := "frozen_reach"

## Its attacks. The head picks among the seven of "frozen_knight_blade"; the rest follow from them.
const THRUST := "frozen_knight_thrust"
const SWEEP := "frozen_knight_sweep"
const BACKHAND := "frozen_knight_backhand"
const HOLD := "frozen_knight_hold"
const CLEAVE := "frozen_knight_cleave"
const GUARD := "frozen_knight_guard"
const RIPOSTE := "frozen_knight_riposte"
const RIPOSTE_THORNS := "frozen_knight_riposte_thorns"
const STEP := "frozen_knight_step"
const VOLLEY := "frozen_knight_volley"
const SEEDS := "frozen_knight_seeds"
const CLUSTER := "frozen_knight_cluster"
const SHATTER := "frozen_knight_shatter"
const CROWN := "frozen_knight_thorns"
const ECHO := "frozen_knight_echo"

## Its shapes.
const LANE := "frozen_knight_lane"
const ARC := "frozen_knight_arc"
const SPOKES_SHAPE := "frozen_knight_thorns"
const STANCE_SHAPE := "frozen_knight_stance"
const SEEDS_SHAPE := "frozen_knight_seeds"
const CLUSTER_SHAPE := "frozen_knight_cluster"
const BLOT_SHAPE := "frozen_knight_blot"

## The blows of its blade: a thorn in the way of one shatters with it.
const BLADE_BLOWS := [THRUST, SWEEP, BACKHAND, CLEAVE, RIPOSTE, CROWN]

## The lanes: how long, how wide and where they start, metres, for one of its ordinary size.
const THRUST_LANE := {"length": 16.0, "width": 2.6, "from": 1.6}
const CLEAVE_LANE := {"length": 13.0, "width": 3.2, "from": 1.6}
const RIPOSTE_LANE := {"length": 20.0, "width": 2.6, "from": 1.6}
## The crown: a round under its feet, then spokes out to the radius, so many and each so wide (half, radians); safe
## ground lies between the spokes. The echo after it comes up in those gaps.
const CROWN_RADIUS := 14.0
const CROWN_INNER := 3.0
const SPOKES := 8
const SPOKE_HALF := 0.19
## A step of the outlines, so that they can be draped over the ground.
const OUTLINE_STEP := 1.6
## Where its thorns fly from, metres from its feet.
const BACK := Vector3(0.0, 7.6, 0.0)

## Metres it likes to stand from its opponent, for one of ordinary size, and how far off that before it walks in or
## backs away.
const STANCE := 7.0
const TOO_FAR := 2.5
const TOO_NEAR := 3.5
## Seconds it circles one way before it turns about, at least and at most.
const CIRCLES := Vector2(3.0, 6.5)
## Going round, it looks every so many seconds whether something holds it up.
const STUCK_AFTER := 0.5
## The share of the combinations that have a backhand between the sweep and the held blade.
const BACKHANDS := 0.65
## Seconds the held blade stays up after it is raised, at least and at most: nobody can count the blow out.
const HOLDS := Vector2(0.45, 1.3)
## A combination is let go when its opponent has got this far, metres, or after so many seconds.
const COMBO_REACH := 24.0
const COMBO_TIME := 6.0

## The guard: blows from within so many radians of its front lose all but this share. It turns this fast, radians a
## second, and answers a blow from the front only after being up this long.
const GUARD_HALF := 1.31  # 75 degrees
const GUARD_LETS := 0.15
const GUARD_TURN := 0.95
const GUARD_GRACE := 0.7
## Seconds it stands open when its guard has turned nothing.
const OPEN := 1.6
## The guard is thought of only while it is struck from the front: so many blows in so many seconds.
const STRUCK_BLOWS := 2
const STRUCK_WITHIN := 3.0
## Beyond this an answer to a blow is flung, not thrust, metres.
const ANSWER_FAR := 24.0

## Where it steps out beside its opponent, metres.
const STEP_BESIDE := 3.4
## The thorns it sows: how many under each hero, and beside the first of them, metres.
const SEED_SPREAD := 5.6
## Thorns standing at once, at most: the oldest go.
const MOST_CLUSTERS := 8
## A thorn pricks who stands in it so often, seconds, and reaches this high.
const PRICK_EVERY := 0.8
const PRICK_HEIGHT := 1.5

## Seconds before it first brings down its crown, and seconds an ability that was spent counts as missing.
const CROWN_FIRST := 12.0
const SPENT_FOR := 3.0

const ICE := Color(0.55, 0.68, 0.82)

## What the next cast of an attack of nobody's is to be told: {"windup", "yaw", "owner"}.
static var _next: Dictionary = {}

var api: ModApi


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	_sounds()
	_shapes()
	_attacks()
	_items()
	_knight()
	api.vfx({"id": "frozen_knight_ward", "color": ICE, "play": Looks.glance})
	api.on("enemy.telegraph", Me._on_telegraph, 950)  # after the head has said where its blows go
	api.on("enemy.strike", Me._on_strike)
	api.on("damage.before", Me._on_blow)
	api.on("damage.after", Me._on_blow_landed)
	api.on("ability.used", Me._on_ability)
	api.on("boss.choose", Me._on_choose)


## The game's own recordings: a cue of its own for each kind of blow, so that it can be learnt.
func _sounds() -> void:
	var sound := func(id: String, names: Array, volume_db: float, extra: Dictionary) -> void:
		var d := {"id": id, "files": names.map(func(n: String) -> String: return "sounds/%s.wav" % n),
			"volume_db": volume_db, "pitch_random": 0.03, "priority": 1, "max_distance": 90.0}
		d.merge(extra, true)
		api.sound(d)
	sound.call("frozen_knight_call", ["boss/boss_call_01"], -0.5,
		{"subtitle": "CAPTION_FROZEN_KNIGHT_CALL", "max_voices": 1, "max_distance": 200.0})
	sound.call("frozen_knight_roar", ["boss/boss_roar_01", "boss/boss_roar_02", "boss/boss_roar_03"], -1.0,
		{"subtitle": "CAPTION_FROZEN_KNIGHT_ROAR", "max_distance": 150.0})
	var warnings := {
		"frozen_knight_warn_thrust": [["effects/freeze_01", "effects/freeze_02"], 4.0, "CAPTION_FROZEN_KNIGHT_THRUST"],
		"frozen_knight_warn_sweep": [["boss/boss_warning_01", "boss/boss_warning_02", "boss/boss_warning_03"], 0.0,
			"CAPTION_FROZEN_KNIGHT_SWEEP"],
		"frozen_knight_warn_hold": [["boss/treant_creak_01", "boss/treant_creak_02", "boss/treant_creak_03"], 3.0,
			"CAPTION_FROZEN_KNIGHT_HOLD"],
		"frozen_knight_warn_guard": [["guardian/guardian_bell_01", "guardian/guardian_bell_02"], -2.0,
			"CAPTION_FROZEN_KNIGHT_GUARD"],
		"frozen_knight_warn_step": [["boss/treant_rumble_01", "boss/treant_rumble_02"], 0.0,
			"CAPTION_FROZEN_KNIGHT_STEP"],
		"frozen_knight_warn_seeds": [["boss/treant_ridge_01", "boss/treant_ridge_02"], 0.0,
			"CAPTION_FROZEN_KNIGHT_SEEDS"],
		"frozen_knight_warn_crown": [["guardian/guardian_call_01"], 0.0, "CAPTION_FROZEN_KNIGHT_CROWN"],
		"frozen_knight_warn_thorns": [["boss/treant_warn_vines_01", "boss/treant_warn_vines_02"], 0.0,
			"CAPTION_FROZEN_KNIGHT_THORNS"],
		"frozen_knight_warn_volley": [["boss/treant_warn_spit_01", "boss/treant_warn_spit_02"], 0.0,
			"CAPTION_FROZEN_KNIGHT_VOLLEY"],
	}
	for id: String in warnings:
		sound.call(id, warnings[id][0], warnings[id][1],
			{"subtitle": warnings[id][2], "max_voices": 2, "min_interval": 0.1})
	sound.call("frozen_knight_blade", ["boss/treant_swing_01", "boss/treant_swing_02", "boss/treant_swing_03"], 0.0,
		{"subtitle": "CAPTION_BOSS_SWING", "max_voices": 2, "min_interval": 0.1})
	sound.call("frozen_knight_burst", ["effects/armor_break_01", "effects/armor_break_02"], 2.0,
		{"subtitle": "CAPTION_FROZEN_BURST", "max_voices": 3, "min_interval": 0.08, "pitch_random": 0.12})
	sound.call("frozen_knight_clang", ["guardian/guardian_chain_01", "guardian/guardian_chain_02",
		"guardian/guardian_chain_03"], 1.0, {"subtitle": "CAPTION_FROZEN_KNIGHT_CLANG", "max_voices": 2,
		"min_interval": 0.2, "pitch_random": 0.08})


## Shapes of its own. `aim` runs on the server before the telegraph is shown.
func _shapes() -> void:
	api.attack_shape({"id": LANE, "outline": Me._lane_outline, "aim": Me._aim_lane, "drape": true})
	# The game's cone lies flat and sinks into the snow of this planet: the sweeps lie over the ground instead.
	api.attack_shape({"id": ARC, "outline": Me._arc_outline, "drape": true})
	api.attack_shape({"id": SPOKES_SHAPE, "outline": Me._spokes_outline, "aim": Me._aim_crown,
		"strike": Me._echo, "drape": true})
	# A stance with no blow in it: what the knight does next comes of it.
	api.attack_shape({"id": STANCE_SHAPE, "outline": Me._no_outline, "aim": Me._aim_stance, "hold": Me._stand})
	api.attack_shape({"id": SEEDS_SHAPE, "outline": Me._disc_outline, "aim": Me._aim_seeds, "strike": Me._sow})
	api.attack_shape({"id": CLUSTER_SHAPE, "outline": Me._no_outline, "hold": Me._prick, "draw": Looks.cluster,
		"aim": Me._aim_nobodys})
	api.attack_shape({"id": BLOT_SHAPE, "outline": Me._disc_outline, "aim": Me._aim_nobodys})


func _attacks() -> void:
	# A thorn of ice off its back: a faint glow draws it out along its flight, so that it reads as a splinter.
	api.projectile({"id": "frozen_thorn", "speed": 30.0, "radius": 0.36, "life": 3.6, "damage_type": "physical",
		"color": Color(0.4, 0.6, 0.82), "glow": 2.0, "hit_sound": "frozen_crack_burst"})
	var attack := func(d: Dictionary) -> void:
		d.merge({"shove": true, "mark": ""})
		api.enemy_attack(d)
	# It comes up out of the ice, crown first, kneels, rises and flings its arms out.
	attack.call({"id": "frozen_knight_arrival", "anim": "arrival", "shape": "circle", "radius": 6.0, "damage": 24.0,
		"windup": 3.6, "recover": 1.0, "knock": 12.0, "knock_up": 8.0, "warn_sound": "frozen_knight_call",
		"hit_sound": "boss_slam", "strike_view": Looks.ring_burst})

	# The lunge. Low and drawn back, the point level: then all of it down the lane. Step aside.
	attack.call({"id": THRUST, "anim": "thrust", "shape": LANE, "damage": 22.0, "windup": 1.1, "recover": 0.9,
		"cooldown": 6.0, "min_range": 5.0, "max_range": 15.0, "knock": 11.0, "knock_up": 4.0,
		"values": THRUST_LANE, "warn_sound": "frozen_knight_warn_thrust", "hit_sound": "frozen_knight_blade",
		"strike_view": Looks.lane_burst})

	# The combination: a sweep, a backhand (not always), the blade raised and held, and down it comes.
	# Back off, or get behind, and do not answer the held blade until the ground turns red.
	attack.call({"id": SWEEP, "anim": "sweep", "shape": ARC, "reach": 8.0, "angle": 100.0, "damage": 18.0,
		"windup": 1.0, "recover": 0.1, "cooldown": 8.0, "max_range": 7.5, "knock": 7.0, "knock_up": 4.0,
		"warn_sound": "frozen_knight_warn_sweep", "hit_sound": "frozen_knight_blade", "strike_view": Looks.sweep_burst})
	attack.call({"id": BACKHAND, "anim": "attack", "shape": ARC, "reach": 8.0, "angle": 100.0, "damage": 18.0,
		"windup": 0.75, "recover": 0.1, "cooldown": 0.0, "max_range": 12.0, "knock": 6.0, "knock_up": 3.0,
		"warn_sound": "frozen_knight_warn_sweep", "hit_sound": "frozen_knight_blade", "strike_view": Looks.sweep_burst})
	attack.call({"id": HOLD, "anim": "hold", "shape": STANCE_SHAPE, "damage": 0.0, "windup": 0.4, "recover": 0.0,
		"duration": HOLDS.y, "cooldown": 0.0, "max_range": 60.0, "shove": false,
		"warn_sound": "frozen_knight_warn_hold"})
	attack.call({"id": CLEAVE, "anim": "cleave", "shape": LANE, "damage": 25.0, "windup": 0.75, "recover": 2.0,
		"cooldown": 0.0, "max_range": 60.0, "knock": 13.0, "knock_up": 7.0, "values": CLEAVE_LANE,
		"warn_sound": "frozen_knight_warn_thrust", "hit_sound": "boss_slam", "strike_view": Looks.lane_burst})

	# The guard: the blade across it and a ward of ice before it. What comes from the front glances off, and is
	# answered. Wait it out, or go round.
	attack.call({"id": GUARD, "anim": "guard", "shape": STANCE_SHAPE, "damage": 0.0, "windup": 0.45, "recover": 0.05,
		"duration": 2.2, "cooldown": 14.0, "max_range": 60.0, "air": true, "shove": false,
		"warn_sound": "frozen_knight_warn_guard", "warn_view": Looks.ward})
	attack.call({"id": RIPOSTE, "anim": "thrust", "shape": LANE, "damage": 22.0, "windup": 0.7, "recover": 1.0,
		"cooldown": 0.0, "max_range": 30.0, "knock": 12.0, "knock_up": 5.0, "values": RIPOSTE_LANE,
		"warn_sound": "frozen_knight_warn_thrust", "hit_sound": "frozen_knight_blade", "strike_view": Looks.lane_burst})
	attack.call({"id": RIPOSTE_THORNS, "anim": "volley", "shape": "volley", "projectile": "frozen_thorn",
		"salvos": [3], "spread": 6.0, "muzzle": BACK, "damage": 10.0, "windup": 0.7, "recover": 0.7, "cooldown": 0.0,
		"max_range": 75.0, "knock": 3.0, "knock_up": 2.0, "shove": false, "warn_sound": "frozen_knight_warn_volley",
		"hit_sound": "frozen_knight_burst"})

	# It goes down into the ice and comes up beside where its target will be.
	attack.call({"id": STEP, "anim": "step", "shape": "leap", "radius": 4.2, "damage": 22.0, "windup": 1.3,
		"recover": 0.6, "cooldown": 10.0, "min_range": 13.0, "max_range": 50.0, "knock": 9.0, "knock_up": 7.0,
		"air": true, "warn_sound": "frozen_knight_warn_step", "hit_sound": "boss_slam", "strike_view": Looks.ring_burst})

	# Flung thorns. At who is up in the air or far off they fly, three at a time, each ahead of one who moves...
	attack.call({"id": VOLLEY, "anim": "volley", "shape": "volley", "projectile": "frozen_thorn",
		"salvos": [3, 3, 3], "spread": 9.0, "duration": 1.2, "muzzle": BACK, "damage": 10.0, "windup": 1.2,
		"recover": 0.6, "cooldown": 8.0, "min_range": 9.0, "max_range": 75.0, "knock": 3.0, "knock_up": 2.0,
		"moves": 0.6, "shove": false, "warn_sound": "frozen_knight_warn_volley", "hit_sound": "frozen_knight_burst"})
	# ... and on the ground they are sown, and stay standing.
	attack.call({"id": SEEDS, "anim": "volley", "shape": SEEDS_SHAPE, "at": "players", "count": 4, "damage": 16.0,
		"windup": 1.2, "recover": 0.6, "cooldown": 10.0, "max_range": 40.0, "knock": 3.0, "knock_up": 7.0,
		"moves": 0.5, "lob": "frozen_thorn", "values": {"radius": 2.3}, "warn_sound": "frozen_knight_warn_seeds",
		"hit_sound": "frozen_knight_burst", "warn_view": Looks.lobs, "strike_view": Looks.seeds_burst})
	# A standing thorn: it pricks who walks into it, until a blade passes over it, its time is up or the knight falls.
	# It is nobody's: its damage is written with the boss's 30% in it.
	attack.call({"id": CLUSTER, "shape": CLUSTER_SHAPE, "damage": 0.0, "windup": 0.05, "recover": 0.0,
		"duration": 14.0, "cooldown": 0.0, "shove": false, "values": {"radius": 2.3, "prick": 10.0}})
	# One that the blade passes over bursts: shown with the blow, and struck with it. Nobody's, its 30% in it.
	attack.call({"id": SHATTER, "shape": BLOT_SHAPE, "damage": 21.0, "windup": 1.0, "recover": 0.0, "cooldown": 0.0,
		"knock": 8.0, "knock_up": 6.0, "shove": false, "values": {"radius": 4.0}, "hit_sound": "frozen_knight_burst",
		"strike_view": Looks.seeds_burst})

	# The crown: the blade driven into the ground, thorns burst up under it and in spokes round it, as high as a flyer,
	# and then once more in the gaps between. Step into a gap, then into where a spoke was.
	attack.call({"id": CROWN, "anim": "thorns", "shape": SPOKES_SHAPE, "damage": 28.0, "windup": 2.2, "recover": 1.5,
		"cooldown": 28.0, "max_range": 24.0, "knock": 4.0, "knock_up": 11.0, "reach_up": 14.0, "air": true,
		"values": {"radius": CROWN_RADIUS, "inner": CROWN_INNER, "spokes": SPOKES, "disc": true},
		"warn_sound": "frozen_knight_warn_crown", "hit_sound": "frozen_knight_burst", "strike_view": Looks.crown_burst})
	# Nobody's, so its size and its 30% are in it.
	attack.call({"id": ECHO, "shape": SPOKES_SHAPE, "damage": 31.0, "windup": 1.2, "recover": 0.0, "cooldown": 0.0,
		"knock": 4.0, "knock_up": 11.0, "reach_up": 14.0, "air": true,
		"values": {"radius": CROWN_RADIUS * 1.5, "inner": CROWN_INNER * 1.5, "spokes": SPOKES, "disc": false},
		"warn_sound": "frozen_knight_warn_thorns", "hit_sound": "frozen_knight_burst", "strike_view": Looks.crown_burst})


func _items() -> void:
	api.item({"id": "frozen_knight_blade", "rarity": "yellow", "hidden": true,
		"enemy_attacks": [THRUST, SWEEP, GUARD, STEP, VOLLEY, SEEDS, CROWN]})


func _knight() -> void:
	api.enemy({
		"id": ID,
		"health": 3850.0,
		"speed": 3.2,
		"behavior": Me._duel,
		"attack_range": 6.0,  # how near it comes
		"radius": 2.2,
		"height": 9.35,
		"stats": {"size_pct": 50.0, "damage_pct": 30.0},  # half as large again, its blows with it
		"cost": 0.0,
		"weight": 0.0,
		"gold": 210.0,
		"control_resist": 80.0,
		"color": ICE,
		# tools/blender/frozen_knight.py and frozen_knight_anim.py.
		"model": "models/frozen_knight.glb",
		"death_sound": "boss_death",
		# Worn down it stoops, drags its point and walks faster (the "@2" and "@3" clips), and the light behind its crown
		# grows. Looks only: it fights the same from the first blow to the last.
		"bearings": [0.66, 0.33],
		"charge": {"rest": [1.0, 1.7, 2.5], "peak": 3.2},
		"boss": {
			"planets": [PLANET],
			"phases": [{"below": 1.0, "items": {"frozen_knight_blade": 1}}],
			"health_per_player": 0.8,
			"health_per_difficulty": 2.15,
			"health_difficulty_power": 1.3,
			# What it goes on with after an attack (BossMind).
			"chains": {
				STEP: [SWEEP],
				SEEDS: [THRUST],
				THRUST: [SWEEP],
				GUARD: [SWEEP],
				VOLLEY: [STEP],
			},
			# How its head weighs them against each hero (mods/core/warband/bosses.gd).
			"nature": {
				"against": {
					# Far guns and a beam from above: its guard and its thorns in the air.
					"hex": {GUARD: 1.4, STEP: 1.3},
					"ruda": {GUARD: 1.2, VOLLEY: 1.3},
					# A spear that keeps off, a sword that comes close.
					"navij": {SEEDS: 1.2, STEP: 1.2},
					"toll": {SEEDS: 1.3, SWEEP: 1.2, GUARD: 0.8},
				},
			},
			"arrival": "frozen_knight_arrival",
			"roar": "frozen_knight_roar",
			"music": "boss",
			"line_key": "ENEMY_FROZEN_KNIGHT_LINE",
			"director_rate": 0.25,
			"drops": {},
			"finale": "evacuation",
		},
	})


# --- The duellist ------------------------------------------------------------

## What it remembers: the next blow of a combination, the answer it owes, and which way it circles.
static func _mind(world: World, slot: int) -> Dictionary:
	var memory := world.enemies.memories[slot]
	if not memory.has(ID):
		memory[ID] = {"next": "", "until": 0.0, "riposte": 0, "open": 0.0, "side": 1.0, "turn_at": 0.0, "from": Vector3.ZERO,
			"looked": 0.0,
			"swirl": 0.0, "bearing": NAN, "struck": [], "clang": 0.0, "new": true}
	return memory[ID]


## It circles its opponent with the blade held out. What it strikes with is the head's choice, but for the blows that
## follow from one another: those are its own.
static func _duel(turn: EnemyTurn) -> bool:
	var world := turn.world
	var slot := turn.enemy
	var mind := _mind(world, slot)
	turn.facing = turn.to_target()
	if mind.new:
		mind.new = false
		_wait_for(world, slot, CROWN, CROWN_FIRST)
	_watch(world, turn, mind)
	var striding := world.enemy_attacks.is_striding(slot)
	if not striding and _follow(turn, mind):
		return true
	if float(mind.open) > 0.0:
		# Its guard turned nothing: it stands open.
		world.enemies.rooted[slot] = maxf(world.enemies.rooted[slot], float(mind.open))
		var carrier: Dictionary = world.enemy_attacks.carriers.get(slot, {})
		if not carrier.is_empty():
			carrier.wait = maxf(carrier.wait, float(mind.open))
		mind.open = 0.0
		return true
	_move(turn, mind)
	return true


static func _wait_for(world: World, slot: int, id: String, seconds: float) -> void:
	world.enemies.cool_down(slot, id, seconds)
	var carrier: Dictionary = world.enemy_attacks.carriers.get(slot, {})
	if not carrier.is_empty():
		carrier.cooldowns[id] = seconds


## How fast its opponent goes round it, radians a second.
static func _watch(world: World, turn: EnemyTurn, mind: Dictionary) -> void:
	var to := turn.target_position - turn.position
	var bearing := atan2(to.x, to.z)
	var last := float(mind.bearing)
	mind.bearing = bearing
	if is_nan(last) or turn.delta <= 0.0 or turn.distance < 5.0:
		return
	mind.swirl = lerpf(float(mind.swirl), angle_difference(last, bearing) / turn.delta, minf(turn.delta * 2.0, 1.0))


## The next blow of what it has begun. True if it has begun one now.
static func _follow(turn: EnemyTurn, mind: Dictionary) -> bool:
	var world := turn.world
	var id := str(mind.next)
	var peer := turn.target
	if int(mind.riposte) != 0:
		peer = int(mind.riposte)
		mind.riposte = 0
		mind.next = ""
		var feet: Variant = _feet_of(world, peer)
		if feet == null:
			return false
		var at: Vector3 = feet
		var far := Vector2(at.x - turn.position.x, at.z - turn.position.z).length()
		id = RIPOSTE_THORNS if far > ANSWER_FAR or world.enemy_attacks.is_up(at) else RIPOSTE
		return world.enemy_attacks.cast(Content.enemy_attacks[id], turn.enemy, turn.position, 1.0, peer)
	if id == "":
		return false
	mind.next = ""
	if world.run_time > float(mind.until) or turn.distance > COMBO_REACH:
		return false
	return world.enemy_attacks.cast(Content.enemy_attacks[id], turn.enemy, turn.position, 1.0, peer)


static func _feet_of(world: World, peer: int) -> Variant:
	for target: Array in world.alive_player_targets():
		if target[0] == peer:
			return target[1]
	return null


## Round its opponent at the reach of its blade; in if they are beyond it, back a little if they are under it.
static func _move(turn: EnemyTurn, mind: Dictionary) -> void:
	var world := turn.world
	var slot := turn.enemy
	var stance := STANCE * world.enemies.scale_of(slot)
	var to := turn.to_target()
	var up := world.enemy_attacks.is_up(turn.target_position)
	if turn.distance > stance + TOO_FAR:
		turn.direction = turn.way()
		return
	# Held up by something: it goes round the other way. Judged over a while, as it gathers speed from standing.
	var stuck := false
	var since := world.run_time - float(mind.looked)
	if since >= STUCK_AFTER:
		var from: Vector3 = mind.from
		stuck = since < STUCK_AFTER * 2.0 and Vector2(turn.position.x - from.x, turn.position.z - from.z).length() \
			< world.enemies.defs[world.enemies.etype[slot]].speed * STUCK_AFTER * 0.25
		mind.from = turn.position
		mind.looked = world.run_time
	if stuck or world.run_time >= float(mind.turn_at):
		mind.side = -float(mind.side)
		mind.turn_at = world.run_time + world.rng.randf_range(CIRCLES.x, CIRCLES.y)
	var round_it := Vector3(to.z, 0.0, -to.x) * float(mind.side)
	var way := round_it * 0.8 + to * clampf((turn.distance - stance) / 4.0, -0.3, 0.6)
	if turn.distance < stance - TOO_NEAR and not up:
		way = -to * 0.7 + round_it * 0.4
	turn.direction = way.limit_length(1.0)
	# It looks at its opponent, and turns a shoulder into the way it goes.
	var ahead := to + turn.direction * 0.45
	turn.facing = ahead.normalized() if turn.direction.dot(to) > -0.3 else to


# --- What it begins ----------------------------------------------------------

## A blow of its is under way: what comes after it, where its step comes out, and which thorns its blade passes over.
static func _on_telegraph(ctx: Dictionary) -> void:
	var world: World = ctx.world
	var slot := int(ctx.enemy)
	var attack := str(ctx.attack)
	if ctx.cancel or slot < 0 or world.enemies.def_of(slot).id != ID:
		return
	var t: Dictionary = ctx.telegraph
	var mind := _mind(world, slot)
	match attack:
		SWEEP:
			mind.next = BACKHAND if world.rng.randf() < BACKHANDS else HOLD
		BACKHAND:
			mind.next = HOLD
		HOLD:
			mind.next = CLEAVE
		_:
			mind.next = ""
	mind.until = world.run_time + COMBO_TIME
	if attack == STEP:
		_step_beside(world, slot, t)
	if attack in BLADE_BLOWS:
		_shatter(world, slot, Content.enemy_attacks[attack], t)


## Beside its opponent, where they will be, not under them: on whichever side lies more level.
static func _step_beside(world: World, slot: int, t: Dictionary) -> void:
	var meant: Vector3 = t.points[0]
	var best: Array = []
	for target: Array in world.alive_player_targets():
		if best.is_empty() or meant.distance_squared_to(target[1]) < meant.distance_squared_to(best[1]):
			best = target
	if best.is_empty():
		return
	var feet: Vector3 = best[1]
	var run := world.enemy_attacks.velocity_of(best[0])
	run.y = 0.0
	var spot := feet + (run * float(t.windup) * 0.5).limit_length(6.0)
	var from := world.enemies.pos[slot]
	var way := run if run.length() > 1.5 else Vector3(spot.x - from.x, 0.0, spot.z - from.z)
	var side := Vector3(way.z, 0.0, -way.x).normalized() if way.length_squared() > 0.01 else Vector3.RIGHT
	if world.rng.randf() < 0.5:
		side = -side
	var ground := world.level.height_at(spot.x, spot.z)
	var at := Vector3.ZERO
	var rise := INF
	for s: Vector3 in [side, -side]:
		var p := world.level.into_open(spot + s * STEP_BESIDE, 2.0)
		p.y = world.level.height_at(p.x, p.z)
		if absf(p.y - ground) < rise - 0.3:
			rise = absf(p.y - ground)
			at = p
	t.points = [at]
	var look := feet - at
	if Vector2(look.x, look.z).length_squared() > 0.01:
		t.yaw = atan2(-look.x, -look.z)


## Every standing thorn in the way of this blow of the blade bursts with it; the crown bursts all of them.
static func _shatter(world: World, slot: int, def: EnemyAttackDef, t: Dictionary) -> void:
	for c: Dictionary in _clusters(world, slot):
		var at: Vector3 = c.telegraph.points[0]
		if def.id != CROWN and not _passes_over(def, t, at, float(c.telegraph.values.radius) * 0.5):
			continue
		c.telegraph.values.spent = true
		_next = {"windup": t.windup, "owner": [slot, world.enemies.gen[slot]]}
		world.enemy_attacks.cast(Content.enemy_attacks[SHATTER], -1, at)
		_next = {}


static func _passes_over(def: EnemyAttackDef, t: Dictionary, at: Vector3, radius: float) -> bool:
	# Every blow of the blade is a shape of its own, so its outline says what it covers.
	var own: AttackShapeDef = Content.attack_shapes[def.shape]
	return (t.points as Array).any(func(point: Vector3) -> bool: return own.touches(t, point, at, radius))


## The thorns it has standing, the oldest first.
static func _clusters(world: World, slot: int) -> Array:
	var gen: int = world.enemies.gen[slot]
	return world.enemy_attacks.casts.filter(func(c: Dictionary) -> bool:
		return c.def.id == CLUSTER and c.telegraph.values.get("owner", []) == [slot, gen] \
			and not c.telegraph.values.get("spent", false))


static func _alive(world: World, owner: Array) -> bool:
	return owner.size() == 2 and world.enemies.alive[owner[0]] == 1 and world.enemies.gen[owner[0]] == owner[1]


## What is nobody's does not land once the knight is dead.
static func _on_strike(ctx: Dictionary) -> void:
	var values: Dictionary = (ctx.telegraph as Dictionary).get("values", {})
	if str(ctx.attack) in [SHATTER, ECHO] and not (values.get("owner", []) as Array).is_empty() \
			and not _alive(ctx.world, values.owner):
		ctx.cancel = true


# --- The guard ---------------------------------------------------------------

## The guard of the knight in `slot`, once it is up: its cast, or {}.
static func _guard_of(world: World, slot: int) -> Dictionary:
	for c: Dictionary in world.enemy_attacks.casts:
		if c.slot == slot and c.def.id == GUARD and c.time <= 0.0:
			return c
	return {}


## Whether a blow of the player `peer` comes at the knight in `slot` from before it.
static func _from_front(world: World, slot: int, peer: int) -> bool:
	var p: Player = world.players.get(peer)
	if p == null:
		return false
	var to := p.position - world.enemies.pos[slot]
	var yaw := world.enemies.yaw[slot]
	var flat := Vector2(to.x, to.z)
	return flat.length() < 0.5 or absf(Vector2(-sin(yaw), -cos(yaw)).angle_to(flat)) <= GUARD_HALF


static func _ours(ctx: Dictionary) -> bool:
	return ctx.target.kind == "enemy" and ctx.attacker.get("kind") == "player" \
		and (ctx.world as World).enemies.def_of(ctx.target.id).id == ID and not ctx.tags.get("dot", false)


## A blow from the front glances off its guard, and is to be answered.
static func _on_blow(ctx: Dictionary) -> void:
	if not _ours(ctx):
		return
	var world: World = ctx.world
	var slot: int = ctx.target.id
	var c := _guard_of(world, slot)
	if c.is_empty() or not _from_front(world, slot, ctx.attacker.id):
		return
	ctx.amount = float(ctx.amount) * GUARD_LETS
	if float(c.telegraph.active) - float(c.left) >= GUARD_GRACE:
		c.telegraph.values.struck = ctx.attacker.id
	var mind := _mind(world, slot)
	if world.run_time >= float(mind.clang):
		mind.clang = world.run_time + 0.2
		var feet := world.enemies.pos[slot]
		var p: Player = world.players[ctx.attacker.id]
		var to := Vector3(p.position.x - feet.x, 0.0, p.position.z - feet.z).normalized()
		var at := feet + to * Looks.WARD_OUT + Vector3(0.0, 3.0, 0.0)
		world.push_event(["vfx", "frozen_knight_ward", at, {}])
		world.push_event(["bosssfx", "frozen_knight_clang", at])


## It notes who strikes it from the front: that is what its guard is for.
static func _on_blow_landed(ctx: Dictionary) -> void:
	if not _ours(ctx):
		return
	var world: World = ctx.world
	var slot: int = ctx.target.id
	if not _from_front(world, slot, ctx.attacker.id):
		return
	var struck: Array = _mind(world, slot).struck
	struck.append(world.run_time)
	while struck.size() > 8 or (not struck.is_empty() and world.run_time - float(struck[0]) > STRUCK_WITHIN):
		struck.pop_front()


## A stance is aimed at nobody: the guard turns by itself, and the held blade waits.
static func _aim_stance(world: World, t: Dictionary) -> void:
	if str(t.attack) == HOLD:
		t.values.wait = world.rng.randf_range(HOLDS.x, HOLDS.y)


## One tick of a stance. The held blade comes down in its own time; the guard turns after its opponent and ends early
## on the blow it answers.
static func _stand(world: World, t: Dictionary, slot: int, dt: float) -> bool:
	t.values.held = float(t.values.get("held", 0.0)) + dt
	if str(t.attack) == HOLD:
		return float(t.values.held) < float(t.values.wait)
	if t.values.has("struck"):
		_mind(world, slot).riposte = int(t.values.struck)
		return false
	var from := world.enemies.pos[slot]
	var nearest := Vector3.ZERO
	var far := INF
	for target: Array in world.alive_player_targets():
		var to: Vector3 = (target[1] as Vector3) - from
		var length := Vector2(to.x, to.z).length()
		if length < far:
			far = length
			nearest = to
	if far < INF and far > 0.5:
		var want := atan2(-nearest.x, -nearest.z)
		var yaw := world.enemies.yaw[slot]
		world.enemies.yaw[slot] = yaw + clampf(angle_difference(yaw, want), -GUARD_TURN * dt, GUARD_TURN * dt)
	if float(t.values.held) < float(Content.enemy_attacks[GUARD].duration) - dt * 0.5:
		return true
	# Nothing was answered.
	_mind(world, slot).open = OPEN
	return false


# --- What it reads -----------------------------------------------------------

static func _on_ability(ctx: Dictionary) -> void:
	var world: World = ctx.world
	var def: AbilityDef = Content.abilities.get(ctx.ability)
	if not world.is_server or ctx.caster.kind != "player" or def == null or def.cooldown < 3.0:
		return
	var spent: Dictionary = world.get_meta(ID + "_spent", {})
	spent[ctx.caster.id] = world.run_time
	world.set_meta(ID + "_spent", spent)


## Whether nothing of the level stands between the knight's breast and a hero's.
static func _sees(world: World, from: Vector3, to: Vector3) -> bool:
	var a := from + Vector3(0.0, 8.0, 0.0)
	var b := to + Vector3(0.0, 1.2, 0.0)
	var n := ceili(a.distance_to(b) / 1.5)
	for k in range(1, n):
		var q := a.lerp(b, float(k) / n)
		if world.level.height_at(q.x, q.z) > q.y:
			return false
	return true


## What it sees of its opponent weighs in what it does next, whichever head picks.
static func _on_choose(ctx: Dictionary) -> void:
	var world: World = ctx.world
	var slot := int(ctx.enemy)
	if str(ctx.def_id) != ID:
		return
	var mind := _mind(world, slot)
	var scores: Dictionary = ctx.scores
	var from := world.enemies.pos[slot]
	var struck: Array = (mind.struck as Array).filter(func(at: float) -> bool: return world.run_time - at <= STRUCK_WITHIN)
	# A guard nobody strikes turns nothing.
	if scores.has(GUARD):
		if struck.size() < STRUCK_BLOWS:
			scores.erase(GUARD)
		else:
			scores[GUARD] = float(scores[GUARD]) + 0.9
	if scores.has(CROWN):
		scores[CROWN] = float(scores[CROWN]) + 2.0
	if scores.is_empty():
		return
	var peer := int(ctx.targets.values()[0])
	var p: Player = world.players.get(peer)
	if p == null:
		return
	var feet := p.position
	var far := Vector2(feet.x - from.x, feet.z - from.z).length()
	var add := {}
	if world.enemy_attacks.is_up(feet):
		add[VOLLEY] = 1.0
	if not _sees(world, from, feet):
		# Behind cover: it goes to them, or puts thorns where they are.
		add[STEP] = 1.5
		add[SEEDS] = 0.7
		add[VOLLEY] = float(add.get(VOLLEY, 0.0)) - 0.6
	if far < world.enemies.radius_of(slot) + 3.0:
		add[SWEEP] = 1.0
		add[CROWN] = 0.6
	if far > 20.0:
		add[STEP] = float(add.get(STEP, 0.0)) + 0.8
	# Round and round: thorns across the way, or out of the ice before them.
	if absf(float(mind.swirl)) > 0.3:
		add[SEEDS] = float(add.get(SEEDS, 0.0)) + 1.0
		add[STEP] = float(add.get(STEP, 0.0)) + 0.4
	var spent: Dictionary = world.get_meta(ID + "_spent", {})
	if world.run_time - float(spent.get(peer, -INF)) <= SPENT_FOR:
		for id: String in [THRUST, SWEEP, STEP]:
			add[id] = float(add.get(id, 0.0)) + 0.6
	for id: String in add:
		if scores.has(id):
			scores[id] = float(scores[id]) + float(add[id])


# --- Shapes ------------------------------------------------------------------

## The lanes and the crown grow with it, as its cone does of itself.
static func _aim_lane(_world: World, t: Dictionary) -> void:
	for key: String in ["length", "width", "from"]:
		t.values[key] = float(t.values[key]) * float(t.size)


static func _aim_crown(_world: World, t: Dictionary) -> void:
	if str(t.attack) == ECHO:
		# Nobody's: it takes what the crown left it.
		t.yaw = float(_next.get("yaw", t.yaw))
		t.values.owner = _next.get("owner", [])
		return
	for key: String in ["radius", "inner"]:
		t.values[key] = float(t.values[key]) * float(t.size)


## The thorns of the crown come up once more, in the gaps of the first.
static func _echo(world: World, t: Dictionary, slot: int) -> void:
	if str(t.attack) != CROWN or slot < 0:
		return
	_next = {"yaw": float(t.yaw) + PI / int(t.values.spokes), "owner": [slot, world.enemies.gen[slot]]}
	world.enemy_attacks.cast(Content.enemy_attacks[ECHO], -1, t.points[0])
	_next = {}


## A thorn that stands or bursts is told whose it is, and a burst when.
static func _aim_nobodys(_world: World, t: Dictionary) -> void:
	t.values.owner = _next.get("owner", [])
	if _next.has("windup"):
		t.windup = float(_next.windup)


## Under each of them a thorn, where they are going; and two more round the first, ahead and to a side.
static func _aim_seeds(world: World, t: Dictionary) -> void:
	var points: Array = t.points
	var targets := world.enemy_attacks.aims_at()
	var run := Vector3.ZERO
	for i in mini(points.size(), targets.size()):
		var velocity := world.enemy_attacks.velocity_of(targets[i][0])
		velocity.y = 0.0
		if i == 0:
			run = velocity
		points[i] = _ground(world, (points[i] as Vector3) + (velocity * float(t.windup) * 0.6).limit_length(6.0))
	var first: Vector3 = points[0]
	var ahead := run.normalized() if run.length() > 1.5 else PlayerMotor.aim_dir(float(t.yaw), 0.0)
	var aside := Vector3(ahead.z, 0.0, -ahead.x) * (1.0 if world.rng.randf() < 0.5 else -1.0)
	points.append(_ground(world, first + ahead * SEED_SPREAD))
	points.append(_ground(world, first + aside * SEED_SPREAD))


static func _ground(world: World, p: Vector3) -> Vector3:
	p = world.level.into_open(p, 2.0)
	p.y = world.level.height_at(p.x, p.z)
	return p


## The sown thorns come up and stay.
static func _sow(world: World, t: Dictionary, slot: int) -> void:
	if slot < 0:
		return
	for point: Vector3 in t.points:
		_next = {"owner": [slot, world.enemies.gen[slot]]}
		world.enemy_attacks.cast(Content.enemy_attacks[CLUSTER], -1, point)
		_next = {}
	var standing := _clusters(world, slot)
	for i in standing.size() - MOST_CLUSTERS:
		standing[i].telegraph.values.spent = true


## One tick of a standing thorn.
static func _prick(world: World, t: Dictionary, _slot: int, dt: float) -> bool:
	if t.values.get("spent", false) or not _alive(world, t.values.get("owner", [])):
		return false
	var at: Vector3 = t.points[0]
	var next: Dictionary = t.values.get("next", {})
	t.values.next = next
	for peer: int in next.keys():
		next[peer] -= dt
		if next[peer] <= 0.0:
			next.erase(peer)
	var sides := world.enemies.sides
	for target: Array in sides.victims(-1, world.alive_player_targets()):
		var feet: Vector3 = target[1]
		if next.has(target[0]) or feet.y - at.y > PRICK_HEIGHT or at.y - feet.y > EnemyAttacks.REACH_Y \
				or Vector2(feet.x - at.x, feet.z - at.z).length() > float(t.values.radius) + sides.width_of(target[0]):
			continue
		next[target[0]] = PRICK_EVERY
		Combat.deal(world, {"kind": "none", "id": 0}, sides.body(target[0]), float(t.values.prick), "physical", 1.0,
			{"enemy_attack": CLUSTER})
	return true


static func _no_outline(_telegraph: Dictionary) -> Array:
	return []


static func _disc_outline(telegraph: Dictionary) -> PackedVector2Array:
	var radius := float(telegraph.values.radius)
	var out := PackedVector2Array()
	for i in 24:
		out.append(Vector2.from_angle(TAU * i / 24.0) * radius)
	return out


## The swing of the blade: from its feet out to its reach, so many degrees either side of ahead.
static func _arc_outline(telegraph: Dictionary) -> PackedVector2Array:
	var reach := float(telegraph.reach)
	var half := deg_to_rad(float(telegraph.angle))
	var out := PackedVector2Array([Vector2.ZERO])
	var steps := maxi(ceili(half * 2.0 * reach / OUTLINE_STEP), 2)
	for i in steps + 1:
		out.append(_on_spoke(lerpf(-half, half, float(i) / steps), reach))
	return out


## A long blade's shape ahead of it: parallel sides and a point.
static func _lane_outline(telegraph: Dictionary) -> PackedVector2Array:
	var half := float(telegraph.values.width) * 0.5
	var near := float(telegraph.values.from)
	var far := float(telegraph.values.length)
	var shoulder := far - half * 2.0
	var steps := maxi(ceili((shoulder - near) / OUTLINE_STEP), 1)
	var out := PackedVector2Array()
	for i in steps + 1:
		out.append(Vector2(-half, lerpf(near, shoulder, float(i) / steps)))
	out.append(Vector2(0.0, far))
	for i in steps + 1:
		out.append(Vector2(half, lerpf(shoulder, near, float(i) / steps)))
	return out


## The spokes, one of them straight ahead, a polygon each, and under its feet a round (the echo has none).
static func _spokes_outline(telegraph: Dictionary) -> Array:
	var radius := float(telegraph.values.radius)
	var inner := float(telegraph.values.inner)
	var spokes := int(telegraph.values.spokes)
	var out: Array = []
	if telegraph.values.get("disc", true):
		var disc := PackedVector2Array()
		for i in 32:
			disc.append(Vector2.from_angle(TAU * i / 32.0) * inner)
		out.append(disc)
	var steps := maxi(ceili((radius - inner) / OUTLINE_STEP), 1)
	for k in spokes:
		var mid := TAU * k / spokes
		var spoke := PackedVector2Array()
		for i in steps:
			var at := float(i) / steps
			spoke.append(_on_spoke(mid - SPOKE_HALF * (1.0 - at * 0.35), lerpf(inner, radius, at)))
		# The point of the thorn.
		spoke.append(_on_spoke(mid, radius))
		for i in range(steps - 1, -1, -1):
			var at := float(i) / steps
			spoke.append(_on_spoke(mid + SPOKE_HALF * (1.0 - at * 0.35), lerpf(inner, radius, at)))
		out.append(spoke)
	return out


## A point `far` metres out, `angle` radians off straight ahead.
static func _on_spoke(angle: float, far: float) -> Vector2:
	return Vector2(sin(angle), cos(angle)) * far
