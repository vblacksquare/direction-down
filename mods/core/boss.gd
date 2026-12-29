extends RefCounted
## The first planet's boss, the Rotten Tree: a treant four and a half golems tall. Its attacks, the items that carry them (so another
## enemy given one fights that way too) and the enemy itself. Registered like any mod's content.
## Whatever its arms and waves hit is flung far away; its own kind too, but that does not hurt them. It has a single phase.
## How it fights, and what answers it: docs/bosses/rotten_treant.md.

const TreantFx := preload("treant_fx.gd")
const RootsFx := preload("treant_roots_fx.gd")

const ID := "rotten_treant"
## The marked root of its signature, an enemy of its own: it crawls at a hero, and can be cut.
const ROOT := "treant_root"
## Its maw as it spits, metres from its feet (the socket "spit" of its model).
const SPIT_FROM := Vector3(0.0, 4.9, -3.9)

## The ring of roots (treant_thicket): how wide it stands up and how narrow it closes, metres, over how many seconds,
## how long it stands closed, and the gap left to run through, degrees.
const RING_FROM := 10.0
const RING_TO := 0.8
const RING_TIME := 5.0
const RING_STANDS := 0.6
const RING_GAP := 75.0
## Half the thickness of the wall of roots, metres, and how high it stands: no jump of a hero's clears it.
const RING_HALF := 0.7
const RING_HEIGHT := 2.3
## What the ring costs who runs into it, its 30% written in (a cast in nobody's name has none), and how it flings them:
## out over the wall, so that nobody is left inside with it.
const RING_DAMAGE := 31.0
const RING_KNOCK := Vector2(9.0, 8.0)

## The signature (treant_grove): seconds it keeps its arms in the ground.
const GROVE_TIME := 8.0
## A marked root comes up this far from its hero, lives this long, bursts when it has come this near, and what it
## leaves the tree with when it is cut: a share of its health, split between the roots of one call.
const ROOT_FROM := 13.0
const ROOT_LIFE := 7.0
const ROOT_NEAR := 2.0
const ROOT_BLEED := 0.04
## The lanes of roots that run at the tree: the first after this many seconds, one every so often, none after this.
const LANE_FIRST := 0.6
const LANE_EVERY := 2.2
const LANE_LAST := 5.5
const LANE_WIDTH := 2.6
## How far past its hero a lane begins, and the longest and shortest it gets.
const LANE_PAST := 12.0
const LANE_LENGTH := Vector2(18.0, 42.0)

## The signature is not the first thing a new player meets of it: not before this many seconds of the fight.
const GROVE_AFTER := 14.0

var api: ModApi
## What the next cast of the ring, and of a lane, is to be: the shape's `aim` reads it (nobody casts them). Static, as
## every function the game calls back here: the object that registered them is not kept (main.gd).
static var _ring_next: Dictionary = {}
static var _lane_next: Dictionary = {}


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	_sounds()
	_projectiles()
	_shapes()
	_attacks()
	_items()
	_treant()
	_root()
	TreantFx.register(api)
	api.on("boss.choose", _choose)
	api.on("enemy.killed", _root_cut)
	api.on("boss.killed", _fallen)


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
	api.sound({"id": "treant_warn_wave", "subtitle": "CAPTION_TREANT_WAVE", "files": ["sounds/boss/treant_warn_wave_01.wav",
		"sounds/boss/treant_warn_wave_02.wav"], "volume_db": 3.5, "pitch_random": 0.02, "max_voices": 2, "min_interval": 0.1,
		"priority": 1, "max_distance": 90.0})
	api.sound({"id": "treant_warn_vines", "subtitle": "CAPTION_TREANT_VINES", "files": ["sounds/boss/treant_warn_vines_01.wav",
		"sounds/boss/treant_warn_vines_02.wav"], "volume_db": 0.0, "pitch_random": 0.03, "max_voices": 2, "min_interval": 0.1,
		"priority": 1, "max_distance": 90.0})
	api.sound({"id": "treant_warn_spit", "subtitle": "CAPTION_TREANT_SPIT", "files": ["sounds/boss/treant_warn_spit_01.wav",
		"sounds/boss/treant_warn_spit_02.wav"], "volume_db": 1.0, "pitch_random": 0.03, "max_voices": 2, "min_interval": 0.1,
		"priority": 1, "max_distance": 110.0})
	api.sound({"id": "treant_warn_thicket", "subtitle": "CAPTION_TREANT_THICKET", "files": ["sounds/boss/treant_ridge_01.wav",
		"sounds/boss/treant_ridge_02.wav"], "volume_db": 4.0, "pitch_random": 0.02, "max_voices": 2, "min_interval": 0.1,
		"priority": 1, "max_distance": 90.0})
	api.sound({"id": "treant_warn_grove", "subtitle": "CAPTION_TREANT_GROVE", "files": ["sounds/boss/treant_roar_wounded_01.wav",
		"sounds/boss/treant_roar_wounded_02.wav"], "volume_db": 3.0, "pitch_random": 0.02, "max_voices": 1, "min_interval": 0.1,
		"priority": 1, "max_distance": 160.0})
	api.sound({"id": "treant_warn_root", "subtitle": "CAPTION_TREANT_ROOT", "files": ["sounds/boss/treant_creak_01.wav",
		"sounds/boss/treant_creak_02.wav", "sounds/boss/treant_creak_03.wav"], "volume_db": 5.0, "pitch_random": 0.04,
		"max_voices": 3, "min_interval": 0.1, "priority": 1, "max_distance": 60.0})
	api.sound({"id": "treant_spit", "files": ["sounds/boss/treant_spit_01.wav", "sounds/boss/treant_spit_02.wav",
		"sounds/boss/treant_spit_03.wav"], "volume_db": 0.0, "pitch_random": 0.05, "max_voices": 2, "min_interval": 0.1,
		"priority": 1, "max_distance": 110.0})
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
	for own: Array in [["step", 3, "", -1.0, 3, 90.0], ["creak", 3, "", 1.0, 2, 90.0],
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


## Rotten wood and wet earth out of its trunk: a lump of it bursts where it hits.
func _projectiles() -> void:
	api.projectile({"id": "treant_clod", "speed": 27.0, "gravity": 7.0, "radius": 0.55, "life": 6.0, "splash_radius": 1.6,
		"color": Color(0.3, 0.27, 0.2), "shape": "rock", "glow": 0.0, "hit_sound": "boulder_impact", "mark": "crater"})


## The ring of roots, the signature, its lanes and the burst of a marked root: what no shape of the game's does.
func _shapes() -> void:
	api.attack_shape({"id": "treant_ring", "outline": _ring_outline, "aim": _aim_ring, "strike": _close_ring})
	api.attack_shape({"id": "treant_closing", "outline": _nothing, "aim": _aim_closing, "hold": _closing})
	api.attack_shape({"id": "treant_grove", "outline": _nothing, "hold": _grove})
	api.attack_shape({"id": "treant_lane", "outline": _lane_outline, "aim": _aim_lane, "drape": true})
	api.attack_shape({"id": "treant_burst", "outline": _disc, "strike": _burst})


## Windups and recoveries are those of its clips (tools/blender/treant_anim.py).
func _attacks() -> void:
	var attack := func(d: Dictionary) -> void:
		d.merge({"warn_sound": "boss_warning", "hit_sound": "boss_slam", "mark": "crater", "shove": true})
		api.enemy_attack(d)
	# The blow it arrives with.
	attack.call({"id": "treant_arrival", "anim": "arrival", "shape": "circle", "radius": 6.0, "damage": 20.0,
		"windup": 3.6, "recover": 1.6, "knock": 14.0, "knock_up": 8.0, "warn_sound": "boss_call", "hit_sound": "treant_erupt",
		"warn_view": TreantFx.emerge, "strike_view": TreantFx.arrival})
	# The common blow: an arm swept wide in front of it, the right one or the left.
	for side: String in ["right", "left"]:
		attack.call({"id": "treant_swipe_" + side, "anim": "swipe_" + side, "shape": "cone", "reach": 8.5, "angle": 75.0,
			"damage": 25.0, "windup": 0.95, "recover": 0.75, "cooldown": 3.0, "max_range": 7.0, "knock": 14.0,
			"knock_up": 7.0, "hit_sound": "treant_swing", "mark": "", "warn_view": TreantFx.gather,
			"strike_view": TreantFx.swipe})
	# Both fists on the ground, and a wave running out from there, to be jumped over.
	attack.call({"id": "treant_slam", "anim": "slam", "shape": "wave", "reach": 4.2, "radius": 4.5, "damage": 32.0,
		"wave_damage": 22.0, "length": 20.0, "width": 1.2, "height": 0.8, "duration": 1.5, "windup": 1.35, "recover": 0.7,
		"cooldown": 8.0, "max_range": 14.0, "knock": 15.0, "knock_up": 8.0, "warn_sound": "treant_warn_wave",
		"warn_view": TreantFx.gather, "strike_view": TreantFx.slam, "wave_view": TreantFx.ridge})
	# Vines seize those of its kind that are near, or pull spiders out of the ground, and throw them one by one.
	attack.call({"id": "treant_vines", "anim": "vines", "shape": "vines", "radius": 24.0, "count": 3, "duration": 1.8,
		"summon": {"spider": 2}, "throws": "treant_throw", "windup": 1.5, "recover": 0.7, "cooldown": 14.0, "min_range": 5.0,
		"max_range": 60.0, "hit_sound": "treant_vines", "mark": "", "shove": false, "warn_sound": "treant_warn_vines",
		"warn_view": TreantFx.gather, "strike_view": TreantFx.rooting})
	# For whoever its arms do not reach, up in the air or far off: three lumps side by side out of its maw, thrown ahead of
	# one who moves.
	# It walks on while it chokes it up and spits, its clip stepping with it.
	attack.call({"id": "treant_spit", "anim": "spit", "shape": "volley", "projectile": "treant_clod", "salvos": [3],
		"spread": 7.0, "muzzle": SPIT_FROM, "damage": 10.0, "windup": 1.25, "recover": 0.95, "cooldown": 6.0, "min_range": 9.0,
		"max_range": 70.0, "knock": 11.0, "knock_up": 5.0, "hit_sound": "treant_spit", "mark": "", "shove": false,
		"moves": 0.75, "warn_sound": "treant_warn_spit", "warn_view": TreantFx.gather})
	attack.call({"id": "treant_throw", "shape": "circle", "radius": 3.0, "damage": 8.0, "windup": 0.9, "recover": 0.6,
		"knock": 12.0, "knock_up": 6.0, "warn_sound": ""})
	# Roots come up in a ring round a hero, with one gap, and close on them. The ring is nobody's: the tree goes on.
	attack.call({"id": "treant_thicket", "anim": "thicket", "shape": "treant_ring", "radius": RING_FROM, "damage": 22.0,
		"windup": 1.4, "recover": 0.7, "cooldown": 13.0, "max_range": 45.0, "knock": RING_KNOCK.x, "knock_up": RING_KNOCK.y,
		"grows": false, "shove": false, "hit_sound": "treant_erupt", "warn_sound": "treant_warn_thicket",
		"warn_view": TreantFx.gather, "strike_view": RootsFx.thicket})
	attack.call({"id": "treant_thicket_ring", "shape": "treant_closing", "damage": RING_DAMAGE, "windup": 0.0,
		"duration": RING_TIME + RING_STANDS, "knock": RING_KNOCK.x, "knock_up": RING_KNOCK.y, "grows": false, "shove": false,
		"warn_sound": "", "hit_sound": "", "mark": "", "warn_view": RootsFx.closing})
	# Its signature: both arms into the earth, and the forest comes at it. A marked root for every hero, to cut or to
	# outrun, and lanes of roots that run in at the tree, to step out of.
	attack.call({"id": "treant_grove", "anim": "grove", "shape": "treant_grove", "damage": 0.0, "windup": 2.4,
		"duration": GROVE_TIME, "recover": 1.2, "cooldown": 32.0, "max_range": 45.0, "grows": false, "shove": false,
		"knock": 0.0, "knock_up": 0.0, "mark": "", "hit_sound": "treant_erupt", "warn_sound": "treant_warn_grove",
		"warn_view": RootsFx.grove, "strike_view": TreantFx.rooting})
	attack.call({"id": "treant_lane", "shape": "treant_lane", "damage": 29.0, "windup": 1.2, "recover": 0.0, "grows": false,
		"shove": false, "knock": 6.0, "knock_up": 9.0, "warn_sound": "", "hit_sound": "treant_vines", "mark": "",
		"warn_view": RootsFx.lane_coming, "strike_view": RootsFx.lane})
	# What a marked root does once it has crawled up to somebody. Cut down in time, it never does it.
	attack.call({"id": "treant_root_burst", "shape": "treant_burst", "radius": 2.8, "damage": 29.0, "windup": 0.9,
		"recover": 0.3, "cooldown": 99.0, "grows": false, "shove": false, "knock": 3.0, "knock_up": 10.0,
		"warn_sound": "treant_warn_root", "hit_sound": "treant_erupt", "warn_view": RootsFx.swelling,
		"strike_view": RootsFx.burst})


func _items() -> void:
	var own := {"rarity": "yellow", "hidden": true}
	var item := func(d: Dictionary) -> void:
		d.merge(own)
		api.item(d)
	item.call({"id": "treant_limbs", "enemy_attacks": ["treant_swipe_right", "treant_swipe_left", "treant_slam", "treant_spit"]})
	item.call({"id": "treant_vines", "enemy_attacks": ["treant_vines"]})
	item.call({"id": "treant_deeproots", "enemy_attacks": ["treant_thicket", "treant_grove"]})


func _treant() -> void:
	api.enemy({
		"id": "rotten_treant",
		"tracks": "treant_track",
		"health": 3850.0,
		"speed": 2.7,
		"behavior": _walk,
		"attack_range": 4.0,  # how near it comes
		"radius": 2.4,
		"height": 10.6,
		"stats": {"size_pct": 50.0, "damage_pct": 30.0},  # half as large again, its blows with it
		"cost": 0.0,
		"weight": 0.0,
		"gold": 200.0,
		"control_resist": 80.0,
		"color": Color(0.35, 0.42, 0.36),
		# tools/blender/treant.py, made as tall as `height`.
		"model": "models/treant.glb",
		"death_sound": "boss_death",
		"death_view": TreantFx.dies,
		# Worn down it tears further open and stands worse (the "@2" and "@3" clips), and the light in it grows.
		"bearings": [0.66, 0.33],
		"charge": {"rest": [0.4, 1.2, 2.2], "peak": 3.2},
		"boss": {
			# Slow, long arms, and the forest obeys it: it shuts the hero in with roots and drives them out into its blows.
			"nature": {"stance": 5.0,
				"chains": {"treant_thicket": ["treant_spit", "treant_slam"], "treant_vines": ["treant_thicket", "treant_slam"],
					"treant_slam": ["treant_swipe_left", "treant_swipe_right"], "treant_swipe_right": ["treant_swipe_left", "treant_slam"],
					"treant_swipe_left": ["treant_slam", "treant_thicket"]},
				"against": {
					# The thrown ones come between him and his spear.
					"navij": {"treant_vines": 1.3, "treant_slam": 1.15},
					# Far off with their guns: shut them in.
					"hex": {"treant_thicket": 1.35, "treant_grove": 1.15},
					"ruda": {"treant_spit": 1.5},
					"toll": {"treant_vines": 1.2, "treant_slam": 1.15}}},
			# It stays the first planet's, though the last city borrows it.
			"default": true,
			"phases": [{"below": 1.0, "items": {"treant_limbs": 1, "treant_vines": 1, "treant_deeproots": 1}}],
			"health_per_player": 0.8,
			"health_per_difficulty": 2.15,
			"health_difficulty_power": 1.3,
			# What it goes on with after an attack (BossMind).
			"chains": {
				"treant_swipe_right": ["treant_swipe_left", "treant_slam"],
				"treant_swipe_left": ["treant_swipe_right", "treant_slam"],
				"treant_vines": ["treant_thicket", "treant_spit"],
				"treant_spit": ["treant_vines", "treant_slam"],
				"treant_thicket": ["treant_spit", "treant_slam"],
			},
			"arrival": "treant_arrival",
			"call": "boss_call",
			"roar": "treant_roar",
			"director_rate": 0.15,
			# The numbers of the way off the planet: the rules evacuation_*.
			"finale": "evacuation",
		},
	})


## It only walks up to its target: every blow of its is one of the attacks above, shown before it lands.
static func _walk(turn: EnemyTurn) -> bool:
	turn.facing = turn.to_target()
	if turn.distance > turn.world.enemies.attack_range_of(turn.enemy):
		turn.direction = turn.way()
	return true


## The marked root: a thick root that has broken out of the ground and crawls after a hero. It can be cut.
func _root() -> void:
	api.enemy({
		"id": ROOT,
		"health": 60.0,
		"speed": 4.2,  # slower than a hero walks: it can be outrun
		"behavior": _crawl,
		"attack_range": ROOT_NEAR,
		"radius": 0.9,
		"height": 2.6,
		"cost": 0.0,
		"weight": 0.0,
		"gold": 0.0,
		"xp": 0.0,
		"mass": 100.0,
		"control_resist": 100.0,  # rooted in the earth: nothing holds it up or slows it
		"color": Color(0.3, 0.72, 0.55),
		"view": RootsFx.root,
		"view_range": 250.0,
		"death": "none",
		"death_view": RootsFx.root_cut,
		"appear": {"time": 0.5, "effect": "", "sound": ""},
	})


# ---------------------------------------------------------------- how it chooses


## What each attack is worth now, on top of what BossMind and the warband already weigh: it reads where the hero is,
## how they move, and what they have just spent.
static func _choose(ctx: Dictionary) -> void:
	if ctx.def_id != ID:
		return
	var world: World = ctx.world
	var slot: int = ctx.enemy
	var memory: Dictionary = world.enemies.memories[slot]
	if not memory.has("treant_born"):
		memory.treant_born = world.run_time
	var scores: Dictionary = ctx.scores
	var from := world.enemies.pos[slot]
	for id: String in scores.keys():
		var p: Player = world.players.get(int((ctx.targets as Dictionary).get(id, 0)))
		if p == null or not p.alive:
			continue
		var up := world.enemy_attacks.is_up(p.position)
		var far := Vector2(p.position.x - from.x, p.position.z - from.z).length()
		var more := 1.0
		match id:
			"treant_thicket":
				if up:
					scores.erase(id)  # roots do not reach up there
					continue
				# Whoever circles it, keeps far off or has spent what gets them out of trouble is shut in.
				if _circling(world, p, from) > 3.0:
					more *= 1.8
				if far > 16.0:
					more *= 1.25
				if _spent(p):
					more *= 1.5
			"treant_grove":
				if up or world.run_time - float(memory.treant_born) < GROVE_AFTER:
					scores.erase(id)
					continue
				more = 2.5  # the one thing it does when it can
			"treant_slam":
				if far < 4.5 * world.enemies.scale_of(slot):
					more *= 1.35  # it hugs its legs
			"treant_vines":
				if not _seen(world, slot, p):
					more *= 1.6  # what it throws comes down over a wall
				if _spent(p):
					more *= 1.25
			"treant_spit":
				if up:
					more *= 1.6
				elif not _seen(world, slot, p):
					more *= 0.35  # a clod stops at the wall
		scores[id] = float(scores[id]) * more


## How fast a hero goes round a point, m/s.
static func _circling(world: World, p: Player, middle: Vector3) -> float:
	var arm := Vector3(p.position.x - middle.x, 0.0, p.position.z - middle.z)
	if arm.length() < 3.0:
		return 0.0
	var v := world.enemy_attacks.velocity_of(p.peer_id)
	return absf(v.dot(arm.normalized().cross(Vector3.UP)))


## Whether some ability of theirs, other than the weapon's own blow, has no charge left.
static func _spent(p: Player) -> bool:
	for id: String in p.ability_state:
		var def: AbilityDef = Content.abilities.get(id)
		if def and not def.attack and def.weapon == null and int((p.ability_state[id] as Array)[0]) <= 0:
			return true
	return false


## Whether its head can see the hero's middle past the walls and rocks of the level.
static func _seen(world: World, slot: int, p: Player) -> bool:
	var e := world.enemies
	var eye := e.pos[slot] + Vector3(0.0, e.height_of(slot) * 0.75, 0.0)
	var space := world.get_world_3d().direct_space_state
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, p.middle(), 1)).is_empty()


# ---------------------------------------------------------------- the ring of roots


static func _nothing(_telegraph: Dictionary) -> Array:
	return []


## A round blow, `radius` wide.
static func _disc(telegraph: Dictionary) -> Array:
	var r: float = telegraph.radius
	return [PackedVector2Array(range(24).map(func(k: int) -> Vector2: return Vector2.from_angle(TAU * k / 24.0) * r))]


## The ring as it stands up, but for its gap, which is ahead of the telegraph's yaw.
static func _ring_outline(telegraph: Dictionary) -> Array:
	var half := deg_to_rad(float(telegraph.values.get("gap", RING_GAP))) * 0.5
	var r: float = telegraph.radius
	var out := PackedVector2Array()
	var inner := PackedVector2Array()
	for k in 41:
		# Angles from ahead (y), to the right (x).
		var a := lerpf(half, TAU - half, k / 40.0)
		var way := Vector2(sin(a), cos(a))
		out.append(way * (r + RING_HALF))
		inner.append(way * (r - RING_HALF))
	inner.reverse()
	out.append_array(inner)
	return [out]


## Round the hero it is meant for (the one the cast has turned towards), its gap to one side of the tree: the way out
## is run for across its front, never straight into its arms.
static func _aim_ring(world: World, t: Dictionary) -> void:
	var from: Vector3 = t.points[0]
	var slot: int = t.enemy
	var ahead := Vector2(-sin(float(t.yaw)), -cos(float(t.yaw)))
	var best := INF
	var at := from
	for foe: Array in world.enemy_attacks.aims_at():
		var feet: Vector3 = foe[1]
		if world.enemy_attacks.is_up(feet):
			continue
		var off := absf(ahead.angle_to(Vector2(feet.x - from.x, feet.z - from.z)))
		if off < best:
			best = off
			at = feet
	at.y = world.level.height_at(at.x, at.z)
	t.points = [at]
	var away := Vector2(at.x - from.x, at.z - from.z)
	var out_yaw := atan2(-away.x, -away.y) if away.length_squared() > 0.01 else (world.enemies.yaw[slot] if slot >= 0 else 0.0)
	t.yaw = out_yaw + (1.0 if world.rng.randf() < 0.5 else -1.0) * world.rng.randf_range(0.9, 1.6)
	t.values.gap = RING_GAP


## The roots are up: from now on they are a thing of their own on the ground, and the tree is free of them.
static func _close_ring(world: World, t: Dictionary, slot: int) -> void:
	if slot < 0:
		return
	_ring_next = {"yaw": t.yaw, "from": t.radius, "boss": slot, "gen": world.enemies.gen[slot]}
	world.enemy_attacks.cast(Content.enemy_attacks["treant_thicket_ring"], -1, t.points[0])
	_ring_next = {}


static func _aim_closing(_world: World, t: Dictionary) -> void:
	if _ring_next.is_empty():
		return
	t.yaw = _ring_next.yaw
	t.values.merge({"from": _ring_next.from, "to": RING_TO, "time": RING_TIME, "gap": RING_GAP, "half": RING_HALF,
		"boss": _ring_next.boss,
		"gen": _ring_next.gen, "age": 0.0, "hit": {}}, true)


## How wide the ring is `age` seconds after it stood up.
static func ring_radius(values: Dictionary, age: float) -> float:
	return lerpf(float(values.from), float(values.to), clampf(age / maxf(float(values.time), 0.01), 0.0, 1.0))


## Whether feet, `away` and `side` radians off the gap's middle of a ring `radius` wide, are in the wall of roots. In
## the very middle there is no way out left: the closed ring catches who stayed there.
static func in_ring(away: float, side: float, radius: float, gap: float, width: float) -> bool:
	return absf(away - radius) <= RING_HALF + width and (away < 0.5 or absf(side) > deg_to_rad(gap) * 0.5)


## One tick of the ring: whoever it runs into is torn by it and flung out. It ends when it has closed and stood a
## moment, or with the tree.
static func _closing(world: World, t: Dictionary, _slot: int, dt: float) -> bool:
	var v: Dictionary = t.values
	if not v.has("boss") or not _lives(world, int(v.boss), int(v.gen)):
		return false
	v.age = float(v.age) + dt
	if float(v.age) > float(v.time) + RING_STANDS:
		return false
	var middle: Vector3 = t.points[0]
	var radius := ring_radius(v, float(v.age))
	var ahead := Vector2(-sin(float(t.yaw)), -cos(float(t.yaw)))
	var hit: Dictionary = v.hit
	for peer: int in hit.keys():
		hit[peer] = float(hit[peer]) - dt
		if float(hit[peer]) <= 0.0:
			hit.erase(peer)
	var sides := world.enemies.sides
	for target: Array in sides.victims(-1, world.alive_player_targets()):
		var feet: Vector3 = target[1]
		var d := Vector2(feet.x - middle.x, feet.z - middle.z)
		if hit.has(target[0]) or feet.y - world.level.height_at(feet.x, feet.z) > RING_HEIGHT:
			continue
		if not in_ring(d.length(), ahead.angle_to(d), radius, float(v.gap), sides.width_of(target[0])):
			continue
		hit[target[0]] = 1.0
		var out := Vector3(d.x, 0.0, d.y).normalized()
		_wound(world, int(target[0]), Content.enemy_attacks["treant_thicket_ring"], out * RING_KNOCK.x
			+ Vector3(0.0, RING_KNOCK.y, 0.0))
	return true


## A blow of nobody's on the hero or the ally of that code.
static func _wound(world: World, code: int, def: EnemyAttackDef, push: Vector3) -> void:
	var p: Player = world.players.get(code)
	var hit := Combat.deal(world, {"kind": "none", "id": 0}, world.enemies.sides.body(code), def.damage, def.damage_type,
		1.0, {"enemy_attack": def.id, "knock": push})
	if p and not hit.is_empty() and not hit.cancel and not hit.evaded and not hit.killed:
		p.knock(hit.tags.get("knock", Vector3.ZERO))


static func _lives(world: World, slot: int, gen: int) -> bool:
	var e := world.enemies
	return slot >= 0 and slot < e.size and e.alive[slot] == 1 and e.gen[slot] == gen


# ---------------------------------------------------------------- the signature


static func _living(world: World) -> Array:
	return world.players.values().filter(func(p: Player) -> bool: return p.alive)


## One tick of the arms in the ground. At first a marked root comes up for every hero; then lanes of roots run in. With
## every marked root cut, the lanes stop: it stands pinned and empty-handed until it tears itself free.
static func _grove(world: World, t: Dictionary, slot: int, dt: float) -> bool:
	if slot < 0:
		return false
	var v: Dictionary = t.values
	if not v.has("age"):
		v.merge({"age": 0.0, "lanes": 0, "roots": [], "cut": 0})
		_call_roots(world, slot, v)
	v.age = float(v.age) + dt
	var all_cut: bool = not (v.roots as Array).is_empty() and int(v.cut) >= (v.roots as Array).size()
	if not all_cut and float(v.age) <= LANE_LAST and float(v.age) >= LANE_FIRST + int(v.lanes) * LANE_EVERY:
		_run_lane(world, slot, int(v.lanes))
		v.lanes = int(v.lanes) + 1
	return true


static func _call_roots(world: World, slot: int, v: Dictionary) -> void:
	var e := world.enemies
	var gen := int(e.gen[slot])
	for p: Player in _living(world):
		# Ahead of them as they face the tree, and to one side: it is seen coming.
		var to := Vector2(e.pos[slot].x - p.position.x, e.pos[slot].z - p.position.z)
		var way := to.normalized() if to.length_squared() > 0.01 else Vector2.from_angle(world.rng.randf() * TAU)
		way = way.rotated((1.0 if world.rng.randf() < 0.5 else -1.0) * world.rng.randf_range(0.6, 0.9))
		var at := p.position + Vector3(way.x, 0.0, way.y) * ROOT_FROM
		at = world.level.clamp_inside(at)
		if Vector2(at.x - p.position.x, at.z - p.position.z).length() < ROOT_FROM * 0.5:
			at = world.level.clamp_inside(p.position - Vector3(way.x, 0.0, way.y) * ROOT_FROM)
		at.y = world.level.height_at(at.x, at.z)
		var root := e.spawn(ROOT, at, {}, Dials.enemy_health_growth(world.difficulty))
		if root < 0:
			continue
		e.memories[root]["treant_root"] = {"boss": slot, "gen": gen, "age": 0.0, "burst": false}
		(v.roots as Array).append([root, e.gen[root]])


## A lane of roots from beyond one hero in at the tree, by turns through each of them.
static func _run_lane(world: World, slot: int, count: int) -> void:
	var heroes := _living(world).filter(func(p: Player) -> bool: return not world.enemy_attacks.is_up(p.position))
	if heroes.is_empty():
		return
	var p: Player = heroes[count % heroes.size()]
	var tree := world.enemies.pos[slot]
	var away := Vector2(p.position.x - tree.x, p.position.z - tree.z)
	var far := away.length()
	var way := away / far if far > 0.1 else Vector2.from_angle(world.rng.randf() * TAU)
	var length := clampf(far + LANE_PAST, LANE_LENGTH.x, LANE_LENGTH.y)
	var from := tree + Vector3(way.x, 0.0, way.y) * length
	from = world.level.clamp_inside(from)
	_lane_next = {"yaw": atan2(way.x, way.y), "length": Vector2(from.x - tree.x, from.z - tree.z).length() - 3.0,
		"boss": slot, "gen": world.enemies.gen[slot]}
	if float(_lane_next.length) > 6.0:
		world.enemy_attacks.cast(Content.enemy_attacks["treant_lane"], -1, from)
	_lane_next = {}


static func _aim_lane(_world: World, t: Dictionary) -> void:
	if _lane_next.is_empty():
		return
	t.yaw = _lane_next.yaw
	t.values.merge({"length": _lane_next.length, "boss": _lane_next.boss, "gen": _lane_next.gen}, true)


static func _lane_outline(telegraph: Dictionary) -> Array:
	var half := LANE_WIDTH * 0.5
	var length := float(telegraph.values.get("length", LANE_LENGTH.x))
	return [PackedVector2Array([Vector2(-half, 0.0), Vector2(-half, length), Vector2(half, length), Vector2(half, 0.0)])]


# ---------------------------------------------------------------- the marked root


## It crawls at the nearest hero, and once there swells and bursts. It withers if it gets nowhere, or with the tree.
static func _crawl(turn: EnemyTurn) -> bool:
	var memory: Dictionary = turn.memory.get("treant_root", {})
	var e := turn.world.enemies
	if memory.is_empty():
		return false
	memory.age = float(memory.age) + turn.delta
	if memory.burst:
		return true
	if not _lives(turn.world, int(memory.boss), int(memory.gen)) or float(memory.age) > ROOT_LIFE:
		e.kill(turn.enemy)
		return true
	turn.facing = turn.to_target()
	if turn.distance <= ROOT_NEAR and not turn.world.enemy_attacks.is_up(turn.target_position):
		memory.burst = turn.cast("treant_root_burst")
	else:
		turn.direction = turn.way()
	return true


## It has burst: it is spent.
static func _burst(world: World, _t: Dictionary, slot: int) -> void:
	if slot >= 0:
		world.enemies.kill(slot)


## A marked root cut down by somebody: the tree bleeds for it, and with all of them cut it gets no more lanes.
static func _root_cut(ctx: Dictionary) -> void:
	if ctx.def_id != ROOT:
		return
	var world: World = ctx.world
	var root: int = ctx.enemy
	var memory: Dictionary = world.enemies.memories[root].get("treant_root", {})
	if memory.is_empty() or not _lives(world, int(memory.boss), int(memory.gen)):
		return
	var tree: int = memory.boss
	for c: Dictionary in world.enemy_attacks.casts:
		if c.slot != tree or c.def.id != "treant_grove" or not c.telegraph.values.has("roots"):
			continue
		var roots: Array = c.telegraph.values.roots
		if not roots.any(func(r: Array) -> bool: return r[0] == root):
			continue
		c.telegraph.values.cut = int(c.telegraph.values.cut) + 1
		var bled := world.enemies.max_hp[tree] * ROOT_BLEED / roots.size()
		Combat.deal(world, ctx.attacker, {"kind": "enemy", "id": tree}, bled, "pure", 0.0, {"treant_root": true})


## With the tree gone, so is what it had crawling about, and the lanes that were on their way.
static func _fallen(ctx: Dictionary) -> void:
	var world: World = ctx.world
	if str(ctx.get("def_id", "")) != ID:
		return
	var e := world.enemies
	for i in e.size:
		if e.alive[i] == 1 and e.def_of(i).id == ROOT:
			var memory: Dictionary = e.memories[i].get("treant_root", {})
			if not memory.is_empty() and not _lives(world, int(memory.boss), int(memory.gen)):
				e.kill(i)
	for c: Dictionary in world.enemy_attacks.casts.duplicate():
		var values: Dictionary = c.telegraph.values
		if c.def.id == "treant_lane" and not _lives(world, int(values.boss), int(values.gen)):
			world.enemy_attacks.end_casts_of(-1, c.telegraph.id)
