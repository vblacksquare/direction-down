extends RefCounted
## The first planet's boss, the Rotten Tree: a dead tree that nobody could fell, grown into the ground and growing still.
## Two attacks that work together. It falls on a hero at its full length, and lies there a while to be beaten; and its
## roots come up in the hero's way, and stand. Fallen on enough of them, it runs itself through. Out of its
## reach nobody is for long: it goes under the ground and grows up again beneath them.
## How it fights, and what answers it: docs/bosses/rotten_treant.md.

const TreantFx := preload("treant_fx.gd")
const RootsFx := preload("treant_roots_fx.gd")

const ID := "rotten_treant"
## How fast it turns as it stands, radians a second. An attack turns it to its prey at once.
const TURNS := 0.5
## The mark of its roots among the solids (World.solids), in their "data".
const KEY := "treant_root"

## How many times as large it gets in a fight, and over how many seconds.
const GROWS_TO := 1.667
const GROWS_OVER := 120.0

## The fall, in metres of a tree of size 1 (its clips "fall", tools/blender/treant_anim.py): how long it lies, half the
## width of the trunk and of the crown, and where the crown begins.
const LENGTH := 13.4
const TRUNK := 1.7
const CROWN := 3.3
const CROWN_FROM := 6.0
## Seconds of its windup it leans back for; from there it comes down.
const TOPPLE := 1.75
const FALL := 2.4
## Its body as it lies: how high its axis is and how thick it is, metres of one of size 1.
const LIES_AT := 1.4
const THICK := 1.75
## Seconds it lies; and run through, by how many roots, and what share of its health that costs it.
const LIES := 2.0
const PINNED := 6.0
const PINNED_BY := 3
const PINNED_COSTS := 0.05

## The roots: how many come up after each hero, how often, how wide each breaks out, how large one is that stands, for how
## long it does, and how many of them there can be.
const ROOTS := 6
const ROOT_EVERY := 0.7
const ROOT_RADIUS := 2.6
const ROOT_SIZE := Vector3(1.9, 9.0, 1.9)
## Under one who flies over them they come up this tall.
const ROOT_HIGH := 17.0
const ROOT_STANDS := 20.0
const MOST_ROOTS := 26
## A root comes up ahead of one who runs, by this many seconds of their way: as long as it takes to break out. Every so
## many comes up right where they are instead, for one who doubles back.
const AHEAD := 0.8
const HERE_EACH := 3

## Under the ground: how deep it is then (all of it, at its largest), how fast it comes, m/s, how long at most, and how
## near it comes up.
const BESIDE := 17.0
const DEPTH := 60.0
const UNDER_SPEED := 24.0
const UNDER_MOST := 3.6
const ARRIVES := 1.0
## Seconds before it breaks out at which its clip is ready under the hero.
const READY := 0.8

var api: ModApi
## What the next root is told by who sends it: the shape's `aim` reads it (nobody casts it). Static, as every function
## the game calls back here: the object that registered them is not kept (main.gd).
static var _root_next: Dictionary = {}
## Those under the ground: slot -> {"gen", "age", "seen", "to" (where it goes), "up" (it is on its way out)}.
static var _under: Dictionary = {}


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	_sounds()
	_shapes()
	_attacks()
	_items()
	_treant()
	TreantFx.register(api)
	api.on("solid.draw", RootsFx.draw_root)
	api.on("boss.choose", _choose)
	api.on("run.tick", _on_tick)
	api.on("run.started", func(_ctx: Dictionary) -> void: _under.clear())
	api.on("damage.before", _on_blow)
	api.on("enemy.killed", _on_death)


## Made by tools/sounds/make_sounds.py.
func _sounds() -> void:
	var roars := ["sounds/boss/boss_roar_01.wav", "sounds/boss/boss_roar_02.wav", "sounds/boss/boss_roar_03.wav"]
	var slams := ["sounds/boss/boss_slam_01.wav", "sounds/boss/boss_slam_02.wav", "sounds/boss/boss_slam_03.wav"]
	# What is coming: the call of a boss, then a cue of its own for each kind of attack, so that it can be learnt.
	api.sound({"id": "boss_call", "subtitle": "CAPTION_BOSS_CALL", "files": ["sounds/boss/boss_call_01.wav", "sounds/boss/boss_call_02.wav"],
		"volume_db": -0.5, "pitch_random": 0.02, "max_voices": 1, "priority": 1, "max_distance": 200.0})
	var blows := ["sounds/boss/boss_warning_01.wav", "sounds/boss/boss_warning_02.wav", "sounds/boss/boss_warning_03.wav"]
	api.sound({"id": "boss_warning", "subtitle": "CAPTION_BOSS_WARNING", "files": blows, "volume_db": 1.5,
		"pitch_random": 0.03, "max_voices": 3, "min_interval": 0.1, "priority": 1, "max_distance": 80.0})
	# [id, caption, files, volume, voices, how far it carries]
	for cue: Array in [
			["fall", "CAPTION_TREANT_FALL", ["treant_warn_wave_01", "treant_warn_wave_02"], 4.5, 2, 130.0],
			["roots", "CAPTION_TREANT_ROOTS", ["treant_warn_vines_01", "treant_warn_vines_02"], 1.5, 2, 110.0],
			["root", "", ["treant_ridge_01", "treant_ridge_02"], -3.0, 4, 45.0],
			["sink", "CAPTION_TREANT_SINK", ["treant_rumble_01", "treant_rumble_02"], 3.0, 1, 160.0],
			["burst", "CAPTION_TREANT_BURST", ["treant_ridge_01", "treant_ridge_02"], 5.0, 2, 90.0]]:
		var warning := {"id": "treant_warn_" + str(cue[0]), "files": (cue[2] as Array).map(
			func(file: String) -> String: return "sounds/boss/%s.wav" % file), "volume_db": cue[3], "pitch_random": 0.03,
			"max_voices": cue[4], "min_interval": 0.1, "priority": 1, "max_distance": cue[5]}
		if cue[1] != "":
			warning.subtitle = cue[1]
		api.sound(warning)
	api.sound({"id": "boss_roar", "subtitle": "CAPTION_BOSS_ROAR", "files": roars, "volume_db": -1.0, "pitch_random": 0.05, "priority": 1})
	api.sound({"id": "boss_slam", "subtitle": "CAPTION_BOSS_SLAM", "files": slams, "volume_db": 1.0, "max_voices": 3,
		"min_interval": 0.1, "priority": 1, "max_distance": 80.0})
	api.sound({"id": "boss_death", "files": ["sounds/boss/boss_death_01.wav"], "volume_db": 0.0, "pitch_random": 0.0,
		"priority": 1, "max_distance": 150.0})
	var swings := ["sounds/boss/treant_swing_01.wav", "sounds/boss/treant_swing_02.wav", "sounds/boss/treant_swing_03.wav"]
	api.sound({"id": "treant_swing", "subtitle": "CAPTION_BOSS_SWING", "files": swings, "volume_db": 0.0, "pitch_random": 0.05, "max_voices": 2,
		"min_interval": 0.1, "priority": 1, "max_distance": 80.0})
	api.sound({"id": "treant_vines", "subtitle": "CAPTION_VINES", "files": ["sounds/boss/treant_vines_01.wav", "sounds/boss/treant_vines_02.wav"],
		"volume_db": 0.0, "pitch_random": 0.04, "max_voices": 2, "min_interval": 0.1, "priority": 1, "max_distance": 90.0})
	# The Rotten Tree itself (tools/sounds/recorded.py): [id, files, subtitle, volume, voices, how far it carries].
	for own: Array in [["creak", 3, "", 1.0, 2, 90.0],
			["rumble", 2, "CAPTION_TREANT_RUMBLE", 1.0, 2, 320.0], ["erupt", 3, "", 1.5, 4, 220.0],
			["ridge", 2, "", 0.5, 2, 110.0], ["roar", 3, "CAPTION_BOSS_ROAR", 0.5, 2, 320.0],
			["roar_wounded", 2, "CAPTION_BOSS_ROAR", 1.0, 2, 320.0]]:
		var files: Array = []
		for i in int(own[1]):
			files.append("sounds/boss/treant_%s_%02d.wav" % [own[0], i + 1])
		var sound := {"id": "treant_" + str(own[0]), "files": files, "volume_db": own[3], "pitch_random": 0.04,
			"max_voices": own[4], "min_interval": 0.06, "priority": 1, "max_distance": own[5]}
		if own[2] != "":
			sound.subtitle = own[2]
		api.sound(sound)


## The fall, the roots and what goes on under the ground: what no shape of the game's does.
func _shapes() -> void:
	api.attack_shape({"id": "treant_fall", "outline": _tree, "aim": _aim_fall, "strike": _felled, "hold": _lies,
		"drape": true})
	api.attack_shape({"id": "treant_roots", "outline": _nothing, "strike": _send_roots, "hold": _keeps})
	api.attack_shape({"id": "treant_hunt", "outline": _nothing, "hold": _hunt})
	api.attack_shape({"id": "treant_root", "outline": _disc, "aim": _aim_root, "strike": _root_stands})
	api.attack_shape({"id": "treant_under", "outline": _nothing, "strike": _go_under, "hold": _comes})


## Windups and recoveries are those of its clips (tools/blender/treant_anim.py).
func _attacks() -> void:
	var attack := func(d: Dictionary) -> void:
		d.merge({"warn_sound": "boss_warning", "hit_sound": "boss_slam", "mark": "crater", "shove": true, "air": true})
		api.enemy_attack(d)
	# The blow it arrives with.
	attack.call({"id": "treant_arrival", "anim": "arrival", "shape": "circle", "radius": 5.6, "damage": 20.0,
		"windup": 3.6, "recover": 1.6, "knock": 14.0, "knock_up": 8.0, "warn_sound": "boss_call", "hit_sound": "treant_erupt",
		"warn_view": TreantFx.emerge, "strike_view": TreantFx.arrival})
	# It leans back, and its shadow lies on the hero; then it comes down at full length, on whoever is in the air too.
	attack.call({"id": "treant_fall", "anim": "fall", "shape": "treant_fall", "length": LENGTH, "damage": 46.0,
		"windup": FALL, "duration": PINNED, "recover": 1.7, "cooldown": 4.0, "max_range": LENGTH - 0.8, "reach_up": 4.0,
		"knock": 15.0, "knock_up": 8.0, "warn_sound": "treant_warn_fall", "hit_sound": "treant_erupt", "mark": "",
		"warn_view": RootsFx.leans, "strike_view": RootsFx.falls})
	# Both arms into the ground, and the roots go after every hero. They are nobody's: the tree is free before they are done.
	attack.call({"id": "treant_roots", "anim": "roots", "shape": "treant_roots", "damage": 0.0, "windup": 1.4,
		"duration": 2.1, "recover": 0.9, "cooldown": 10.0, "max_range": 80.0, "grows": false, "shove": false, "knock": 0.0,
		"knock_up": 0.0, "mark": "", "hit_sound": "treant_erupt", "warn_sound": "treant_warn_roots",
		"warn_view": TreantFx.gather, "strike_view": TreantFx.rooting})
	attack.call({"id": "treant_hunt", "shape": "treant_hunt", "damage": 0.0, "windup": 0.0, "duration": ROOTS * ROOT_EVERY + 1.0,
		"recover": 0.0, "grows": false, "shove": false, "knock": 0.0, "knock_up": 0.0, "mark": "", "hit_sound": "", "warn_sound": ""})
	# (In nobody's name, so its 30% is written in.)
	for tall: float in [ROOT_SIZE.y, ROOT_HIGH]:
		attack.call({"id": "treant_root" if tall == ROOT_SIZE.y else "treant_root_high", "shape": "treant_root",
			"radius": ROOT_RADIUS, "damage": 20.0, "windup": 0.75, "recover": 0.0, "grows": false, "reach_up": tall - 1.0,
			"knock": 7.0, "knock_up": 11.0, "warn_sound": "treant_warn_root", "hit_sound": "treant_vines", "mark": "",
			"values": {"tall": tall}, "warn_view": RootsFx.mound, "strike_view": RootsFx.root_out})
	# Whoever keeps out of its reach is come for under the ground.
	attack.call({"id": "treant_sink", "anim": "sink", "shape": "treant_under", "damage": 0.0, "windup": 1.5,
		"duration": UNDER_MOST + 0.5, "recover": 1.0, "cooldown": 13.0, "min_range": LENGTH - 0.8, "max_range": 400.0,
		"shove": false, "knock": 0.0, "knock_up": 0.0, "mark": "", "hit_sound": "", "warn_sound": "treant_warn_sink",
		"warn_view": RootsFx.sinks})
	attack.call({"id": "treant_burst", "anim": "burst", "shape": "circle", "radius": 3.7, "damage": 31.0, "windup": 1.6,
		"recover": 1.2, "cooldown": 1.0, "reach_up": 9.0, "knock": 14.0, "knock_up": 13.0, "warn_sound": "treant_warn_burst",
		"hit_sound": "treant_erupt", "warn_view": RootsFx.breaks, "strike_view": TreantFx.arrival})


func _items() -> void:
	var own := {"rarity": "yellow", "hidden": true}
	var item := func(d: Dictionary) -> void:
		d.merge(own)
		api.item(d)
	item.call({"id": "treant_limbs", "enemy_attacks": ["treant_fall"]})
	item.call({"id": "treant_deeproots", "enemy_attacks": ["treant_roots", "treant_sink"]})


func _treant() -> void:
	api.enemy({
		"id": ID,
		"health": 3850.0,
		"speed": 0.0,
		"behavior": _stand,
		"attack_range": 4.0,
		"radius": 1.9,
		"height": 10.6,
		# 24 m to the claws it holds up; it grows to 40 in the fight (GROWS_TO).
		"stats": {"size_pct": 62.0, "damage_pct": 30.0},
		"cost": 0.0,
		"weight": 0.0,
		"gold": 200.0,
		"control_resist": 100.0,  # grown into the ground
		"color": Color(0.35, 0.42, 0.36),
		# tools/blender/treant.py, made as tall as `height`.
		"model": "models/treant.glb",
		"death_sound": "boss_death",
		"death_view": TreantFx.dies,
		# Worn down it tears further open and stands worse (the "@2" and "@3" clips), and the light in it grows.
		"bearings": [0.66, 0.33],
		"charge": {"rest": [0.4, 1.2, 2.2], "peak": 3.2},
		"boss": {
			# It stands where it stands (no "stance"): only what comes next is weighed.
			"nature": {"chains": {"treant_roots": ["treant_fall"], "treant_fall": ["treant_roots"]}},
			# It stays the first planet's, though the last city borrows it.
			"default": true,
			"phases": [{"below": 1.0, "items": {"treant_limbs": 1, "treant_deeproots": 1}}],
			"health_per_player": 0.8,
			"health_per_difficulty": 2.15,
			"health_difficulty_power": 1.3,
			# What it goes on with after an attack (BossMind).
			"chains": {"treant_roots": ["treant_fall"], "treant_fall": ["treant_roots"]},
			"arrival": "treant_arrival",
			# It cannot step aside from the beam at its point.
			"beside": BESIDE,
			"call": "boss_call",
			"roar": "treant_roar",
			"director_rate": 0.15,
			# The numbers of the way off the planet: the rules evacuation_*.
			"finale": "evacuation",
		},
	})


## It stands in the ground and only turns to its target, slowly, as something that heavy does.
static func _stand(turn: EnemyTurn) -> bool:
	var now := PlayerMotor.aim_dir(turn.yaw, 0.0)
	var left := now.signed_angle_to(turn.to_target(), Vector3.UP)
	turn.facing = now.rotated(Vector3.UP, clampf(left, -TURNS * turn.delta, TURNS * turn.delta))
	return true


# ---------------------------------------------------------------- how it chooses


## What each attack is worth now, on top of what BossMind and the warband already weigh.
static func _choose(ctx: Dictionary) -> void:
	if ctx.def_id != ID:
		return
	var world: World = ctx.world
	var slot: int = ctx.enemy
	var scores: Dictionary = ctx.scores
	var standing := roots(world).size()
	for id: String in scores.keys():
		var more := 1.0
		match id:
			"treant_sink":
				more = 2.5  # out of its reach there is little else
			"treant_roots":
				if ctx.last == "treant_roots":
					more = 0.3
				elif standing > MOST_ROOTS / 2:
					more = 0.5
			"treant_fall":
				# The roots are out after them, or the way back is full of what stands: now it falls.
				if ctx.last == "treant_roots" or _hunting(world, slot):
					more = 1.6
		scores[id] = float(scores[id]) * more


static func _hunting(world: World, slot: int) -> bool:
	return world.enemy_attacks.casts.any(func(c: Dictionary) -> bool:
		return c.def.id == "treant_hunt" and int(c.telegraph.values.get("boss", -1)) == slot)


static func _lives(world: World, slot: int, gen: int) -> bool:
	var e := world.enemies
	return slot >= 0 and slot < e.size and e.alive[slot] == 1 and e.gen[slot] == gen


static func _is_tree(world: World, slot: int) -> bool:
	return slot >= 0 and world.enemies.defs[world.enemies.etype[slot]].id == ID


static func _nothing(_telegraph: Dictionary) -> Array:
	return []


## A round blow, `radius` wide.
static func _disc(telegraph: Dictionary) -> Array:
	var r: float = telegraph.radius
	return [PackedVector2Array(range(24).map(func(k: int) -> Vector2: return Vector2.from_angle(TAU * k / 24.0) * r))]


# ---------------------------------------------------------------- the fall


## It falls where its prey is going to be, the whole windup ahead of them: further than a boss's own foresight
## (BossMind.MOST_AHEAD) goes, which one who runs outpaces before so long a lean is over. One who runs on, straight or
## round it, is under it; one who turns is not.
static func _aim_fall(world: World, t: Dictionary) -> void:
	var foot: Vector3 = t.points[0]
	var aimed := PlayerMotor.aim_dir(float(t.yaw), 0.0)
	var peer := 0
	var nearest := INF
	# Whom it was aimed at: the one its turn points closest to, as it was foreseen.
	for target: Array in world.enemy_attacks.aims_at():
		var way: Vector3 = target[1] - foot
		var off := Vector2(aimed.x, aimed.z).angle_to(Vector2(way.x, way.z))
		if target[0] > 0 and absf(off) < nearest:
			nearest = absf(off)
			peer = target[0]
	var p: Player = world.players.get(peer)
	# One who flies is left to the boss's own foresight: there is nowhere for them to learn that it leads them further.
	if p == null or world.enemy_attacks.is_up(p.position):
		return
	var arm := Vector3(p.position.x - foot.x, 0.0, p.position.z - foot.z)
	var run := Vector3(p.velocity.x, 0.0, p.velocity.z).limit_length(12.0) * float(t.windup)
	if run.length() < 1.0 or arm.length() < 2.0:
		return
	# So far out or in, and so far round: going round it is not going off on a straight line.
	var out := arm.normalized()
	var to := (out * maxf(arm.length() + run.dot(out), 2.0)).rotated(Vector3.UP, -run.dot(out.cross(Vector3.UP)) / arm.length())
	t.yaw = atan2(-to.x, -to.z)


## The tree as it lies: the trunk from its foot, and the crown with both arms thrown out.
static func _tree(telegraph: Dictionary) -> Array:
	return [PackedVector2Array(tree_outline(float(telegraph.length) / LENGTH))]


static func tree_outline(size: float) -> Array:
	var right: Array[Vector2] = [Vector2(TRUNK * 0.9, -1.2), Vector2(TRUNK, 0.5), Vector2(TRUNK * 0.85, CROWN_FROM - 1.0),
		Vector2(CROWN, CROWN_FROM + 1.0), Vector2(CROWN, LENGTH - 1.5), Vector2(CROWN * 0.7, LENGTH)]
	var out: Array = right.map(func(p: Vector2) -> Vector2: return p * size)
	for k in right.size():
		var p := right[right.size() - 1 - k]
		out.append(Vector2(-p.x, p.y) * size)
	return out


## How far it has tipped forward `time` seconds into its windup, radians from upright: as its clip "fall" has it.
static func tipped(time: float) -> float:
	var t := time - TOPPLE
	if t < 0.0:
		return -0.52 * clampf((time - 0.4) / 1.15, 0.0, 1.0)
	if t < 0.22:
		return lerpf(-0.52, 0.12, pow(t / 0.22, 2.0))
	return lerpf(0.12, 1.5, pow(minf((t - 0.22) / (FALL - TOPPLE - 0.22), 1.0), 2.2))


## On its way down it meets whoever is up in the air, as it passes them.
static func _sweep(world: World, c: Dictionary, dt: float) -> void:
	var t: Dictionary = c.telegraph
	var time := FALL - float(c.time) / maxf(float(t.windup), 0.01) * FALL
	if time < TOPPLE or c.slot < 0:
		return
	var before := PI * 0.5 - tipped(time - dt)
	var now := PI * 0.5 - tipped(time)
	var foot: Vector3 = t.points[0]
	var size := float(t.length) / LENGTH
	var shape: AttackShapeDef = Content.attack_shapes["treant_fall"]
	var sides := world.enemies.sides
	for target: Array in sides.victims(c.slot, world.alive_player_targets()):
		var feet: Vector3 = target[1]
		var high := feet.y + 0.9 - foot.y
		if c.hits.has(target[0]) or feet.y - world.level.height_at(feet.x, feet.z) <= (c.def as EnemyAttackDef).reach_up:
			continue  # on the ground it is the blow itself that lands on them
		var along := Vector2(feet.x - foot.x, feet.z - foot.z).length()
		var far := Vector2(along, high).length()
		if far > float(t.length) or not shape.touches(t, foot, feet, sides.width_of(target[0])):
			continue
		var at := atan2(high, along)
		var wide := atan2(THICK * size, maxf(far, 0.1))
		if now - wide <= at and at <= before + wide:
			world.enemy_attacks._hit(c, target[0])
			c.hits[target[0]] = INF


## It is down. The roots that stood there break under it, or hold, and it is run through.
static func _felled(world: World, t: Dictionary, slot: int) -> void:
	if slot < 0:
		return
	var e := world.enemies
	var foot: Vector3 = t.points[0]
	var size := float(t.length) / LENGTH
	var under: Array = []
	var shape: AttackShapeDef = Content.attack_shapes["treant_fall"]
	for s: Dictionary in roots(world):
		if shape.touches(t, foot, s.center, ROOT_SIZE.x * 0.5):
			under.append(s)
	var pinned := under.size() >= PINNED_BY
	t.values.age = 0.0
	t.values.lies = PINNED if pinned else LIES
	if _is_tree(world, slot):
		var head := foot + PlayerMotor.aim_dir(float(t.yaw), 0.0) * float(t.length) * 0.93
		head.y = world.level.ground_along(foot, head.x, head.z)
		var up := Vector3(0.0, LIES_AT * size, 0.0)
		e.lay(slot, foot + up, head + up, THICK * size)
	for s: Dictionary in under:
		if pinned:
			s.data.until = world.run_time + PINNED
			s.data.pins = true
		else:
			break_root(world, s)
	if not pinned:
		return
	world.push_event(["vfx", "treant_pinned", foot, {"yaw": t.yaw, "size": size, "seconds": PINNED,
		"roots": under.map(func(s: Dictionary) -> Vector3: return s.center)}])
	world.push_event(["bosssfx", "treant_roar_wounded", foot])
	Combat.deal(world, {"kind": "none", "id": 0}, {"kind": "enemy", "id": slot}, e.max_hp[slot] * PINNED_COSTS, "physical",
		0.0, {"source": "treant_pinned"})


static func _lies(world: World, t: Dictionary, slot: int, dt: float) -> bool:
	t.values.age = float(t.values.get("age", 0.0)) + dt
	if slot >= 0 and float(t.values.age) < float(t.values.get("lies", LIES)):
		return true
	if slot >= 0:
		world.enemies.stand_up(slot)
	return false


# ---------------------------------------------------------------- the roots


## The roots that stand: [solid, ...].
static func roots(world: World) -> Array:
	if world.solids == null:
		return []
	return world.solids.list.values().filter(func(s: Dictionary) -> bool: return (s.data as Dictionary).has(KEY))


static func break_root(world: World, s: Dictionary) -> void:
	var foot: Vector3 = s.center - Vector3(0.0, (s.size as Vector3).y * 0.5, 0.0)
	world.solids.remove(s.id)
	world.push_event(["vfx", "treant_root_breaks", foot, {}])


## Its arms are in the ground: from now on the roots go by themselves, some after every hero.
static func _send_roots(world: World, _t: Dictionary, slot: int) -> void:
	if slot < 0:
		return
	for p: Player in world.players.values():
		if p.alive:
			_root_next = {"boss": slot, "gen": world.enemies.gen[slot], "peer": p.peer_id, "from": world.enemies.pos[slot]}
			world.enemy_attacks.cast(Content.enemy_attacks["treant_hunt"], -1, world.enemies.pos[slot])
			if not world.enemy_attacks.casts.is_empty():
				world.enemy_attacks.casts[-1].telegraph.values.merge(_root_next, true)
			_root_next = {}


static func _keeps(_world: World, _t: Dictionary, slot: int, _dt: float) -> bool:
	return slot >= 0


## One tick of what runs under the ground after one hero: every so often a root comes up where they are, and the next time
## one comes up ahead of them.
static func _hunt(world: World, t: Dictionary, _slot: int, dt: float) -> bool:
	var v: Dictionary = t.values
	var p: Player = world.players.get(int(v.get("peer", 0)))
	if p == null or not p.alive or not _lives(world, int(v.boss), int(v.gen)):
		return false
	v.age = float(v.get("age", 0.0)) + dt
	var count := int(v.get("count", 0))
	if float(v.age) < count * ROOT_EVERY:
		return true
	if count >= ROOTS:
		return false
	v.count = count + 1
	var at := p.position
	# Under one who flies it is the other way round: only every third is ahead of them.
	if (count % HERE_EACH == HERE_EACH - 1) == world.enemy_attacks.is_up(at):
		var run := world.enemy_attacks.velocity_of(p.peer_id)
		at += Vector3(run.x, 0.0, run.z).limit_length(12.0) * AHEAD
	at = world.level.clamp_inside(at)
	at.y = world.level.height_at(at.x, at.z)
	_root_next = {"from": v.from, "boss": v.boss, "gen": v.gen}
	var high := p.position.y - world.level.height_at(p.position.x, p.position.z) > ROOT_SIZE.y - 1.0
	world.enemy_attacks.cast(Content.enemy_attacks["treant_root_high" if high else "treant_root"], -1, at)
	_root_next = {}
	v.from = at
	return true


static func _aim_root(_world: World, t: Dictionary) -> void:
	t.values.merge(_root_next, true)


## It has broken out: it stands there, in everybody's way. Under a hero who was not flung off it waits for them to go.
static func _root_stands(world: World, t: Dictionary, _slot: int) -> void:
	var tree := int(t.values.get("boss", -1))
	if world.solids == null or not _lives(world, tree, int(t.values.get("gen", -1))):
		return
	var at: Vector3 = t.points[0]
	var size := Vector3(ROOT_SIZE.x, float(t.values.get("tall", ROOT_SIZE.y)), ROOT_SIZE.z)
	if world.alive_player_targets().any(func(target: Array) -> bool:
			var feet: Vector3 = target[1]
			return _flat(feet - at) < size.x * 0.5 + 0.7 and feet.y - at.y < size.y):
		t.values.late = int(t.values.get("late", 0)) + 1
		if int(t.values.late) <= 10:
			world.after(0.2, _root_stands.bind(world, t, -1))
		return
	# None in its own trunk, nor in another root.
	var e := world.enemies
	if _flat(e.pos[tree] - at) < e.radius_of(tree) * 1.7 or (e.laid.has(tree) and
			e.laid[tree].core(at).distance_to(at) < e.laid[tree].thick + 2.0):
		return
	var there := roots(world)
	if there.any(func(s: Dictionary) -> bool: return _flat((s.center as Vector3) - at) < ROOT_SIZE.x):
		return
	there.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.data.until < b.data.until)
	for i in there.size() - MOST_ROOTS + 1:
		break_root(world, there[i])
	world.solids.add({"center": at + Vector3(0.0, size.y * 0.5, 0.0), "size": size, "yaw": world.rng.randf() * TAU,
		"color": TreantFx.BARK, "walkable": false, "data": {KEY: true, "until": world.run_time + ROOT_STANDS}})


static func _flat(way: Vector3) -> float:
	return Vector2(way.x, way.z).length()


# ---------------------------------------------------------------- under the ground


## Whether the enemy in `slot` is under the ground now.
static func is_under(world: World, slot: int) -> bool:
	var d: Dictionary = _under.get(slot, {})
	# Told apart by when it was last kept down: an attack that was called off leaves nothing behind it.
	return not d.is_empty() and d.gen == world.enemies.gen[slot] and world.run_time - float(d.seen) < 0.5


static func _go_under(world: World, _t: Dictionary, slot: int) -> void:
	if not _is_tree(world, slot):
		return
	_under[slot] = {"gen": world.enemies.gen[slot], "age": 0.0, "seen": world.run_time, "to": world.enemies.pos[slot]}
	_keep_down(world, slot, world.enemies.pos[slot])


## The body is held far under `over`, where no blow reaches it and it is in nobody's way.
static func _keep_down(world: World, slot: int, over: Vector3) -> void:
	var e := world.enemies
	var at := world.level.clamp_inside(over)
	at.y = world.level.height_at(at.x, at.z) - DEPTH
	e.pos[slot] = at
	e.vel[slot] = Vector3.ZERO
	e.hold_time[slot] = 0.5
	e.hold_at[slot] = at
	e.hold_pull[slot] = 0.0


## It comes under the ground at the nearest hero. There it breaks out (_surface).
static func _comes(world: World, _t: Dictionary, slot: int, dt: float) -> bool:
	var d: Dictionary = _under.get(slot, {})
	if slot < 0 or d.is_empty() or d.gen != world.enemies.gen[slot]:
		return false
	d.seen = world.run_time
	d.age = float(d.age) + dt
	var at := world.enemies.pos[slot]
	var near := Vector3.INF
	for target: Array in world.alive_player_targets():
		var feet: Vector3 = target[1]
		if near == Vector3.INF or Vector2(feet.x - at.x, feet.z - at.z).length() < Vector2(near.x - at.x, near.z - at.z).length():
			near = feet
	if near != Vector3.INF:
		var way := Vector3(near.x - at.x, 0.0, near.z - at.z)
		at += way.limit_length(UNDER_SPEED * dt)
		_keep_down(world, slot, at)
		if way.length() > ARRIVES + UNDER_SPEED * dt and float(d.age) < UNDER_MOST:
			return true
	d.up = true
	return false


## It is under somebody: it grows up out of the ground at once, as tall as it is.
static func _surface(world: World, slot: int, d: Dictionary) -> void:
	var e := world.enemies
	if not _lives(world, slot, int(d.gen)):
		_under.erase(slot)
		return
	d.seen = world.run_time
	if not d.has("cast"):
		var at := e.pos[slot]
		at = _off_the_point(world, at)
		d.to = at
		d.cast = world.enemy_attacks.cast(Content.enemy_attacks["treant_burst"], slot, at)
		if not d.cast:
			d.left = 0.0
	var left := 0.0
	for c: Dictionary in world.enemy_attacks.casts:
		if c.slot == slot and c.def.id == "treant_burst":
			left = float(c.time)
	if left > READY:
		_keep_down(world, slot, d.to)
		return
	e.pos[slot] = d.to
	e.hold_time[slot] = 0.0
	_under.erase(slot)


## `at` on the ground, but not where the beam of the boss's point would run through it.
static func _off_the_point(world: World, at: Vector3) -> Vector3:
	var from := world.boss_fight.point()
	var way := Vector3(at.x - from.x, 0.0, at.z - from.z)
	if BossFight.has_point() and way.length() < BESIDE * 0.7:
		at = world.level.clamp_inside(from + (way.normalized() if way.length() > 0.1 else Vector3.RIGHT) * BESIDE * 0.7)
	at.y = world.level.height_at(at.x, at.z)
	return at


## Under the ground nothing reaches it.
static func _on_blow(ctx: Dictionary) -> void:
	if not _under.is_empty() and ctx.target.get("kind", "") == "enemy" and is_under(ctx.world, ctx.target.id):
		ctx.cancel = true


# ---------------------------------------------------------------- every tick


static func _on_tick(ctx: Dictionary) -> void:
	var world: World = ctx.world
	var dt := float(ctx.get("delta", NetConst.PHYS_DT))
	var e := world.enemies
	for slot: int in _under.keys():
		if (_under[slot] as Dictionary).has("up"):
			_surface(world, slot, _under[slot])
	for c: Dictionary in world.enemy_attacks.casts:
		if c.def.id == "treant_fall" and not c.struck:
			_sweep(world, c, dt)
	# Called off as it lay, it stands again.
	for slot: int in e.laid.keys():
		if _is_tree(world, slot) and not world.enemy_attacks.casts.any(func(c: Dictionary) -> bool:
				return c.slot == slot and c.def.id == "treant_fall"):
			e.stand_up(slot)
	var trees: Array[int] = []
	for i in e.size:
		if e.alive[i] == 1 and e.etype[i] == e.type_of.get(ID, -1):
			trees.append(i)
	_keep_roots(world, trees)
	for i in trees:
		_grow(world, i, dt)


## The longer the fight, the taller it is: by steps too small to be seen one by one (the clients ease them).
static func _grow(world: World, slot: int, dt: float) -> void:
	var e := world.enemies
	if e.appearing[slot] > 0.0:
		return
	var memory: Dictionary = e.memories[slot]
	memory.treant_age = float(memory.get("treant_age", 0.0)) + dt * e.time_of(slot)
	# What it does is measured as it begins: it does not grow in the middle of a fall.
	if is_under(world, slot) or world.enemy_attacks.casts.any(func(c: Dictionary) -> bool:
			return c.slot == slot and c.def.id == "treant_fall"):
		return
	var was := float(memory.get("treant_grown", 1.0))
	var now := lerpf(1.0, GROWS_TO, minf(float(memory.treant_age) / GROWS_OVER, 1.0))
	if now > was * 1.02 or (now >= GROWS_TO and was < GROWS_TO):
		memory.treant_grown = now
		e.set_body(slot, e.own_size[slot] * now / was, e.own_time[slot])


## Old roots rot away, and it breaks those it has grown over or come up among. Those that run it through stay till it is up.
static func _keep_roots(world: World, trees: Array[int]) -> void:
	var there := roots(world)
	if there.is_empty():
		return
	var e := world.enemies
	for s: Dictionary in there:
		var at: Vector3 = s.center
		var over := func(i: int) -> bool:
			return not is_under(world, i) and _flat(e.pos[i] - at) < e.radius_of(i) * 1.5
		if world.run_time >= float(s.data.until) or (not s.data.has("pins") and trees.any(over)):
			break_root(world, s)


## With the last tree go its roots.
static func _on_death(ctx: Dictionary) -> void:
	if ctx.def_id != ID:
		return
	var world: World = ctx.world
	_under.erase(ctx.enemy)
	for s: Dictionary in roots(world):
		break_root(world, s)
