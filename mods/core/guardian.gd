extends RefCounted
## The third boss, the Guardian of the planet (Страж): an old beast the natives kept chained under the square of their
## last city for so long that the city grew over it. Its attacks, the items that carry them, the enemy itself and the item
## it leaves behind. Its model is tools/blender/guardian.py, its visuals are guardian_fx.gd.
##
## Three phases by health, and the body changes with them (bearings). "On the chain": fists, the chain of its wrist,
## cracks that run at the players, a leap, and a block of its own back hurled at those who fly or keep far off. "The
## alarm": it tears its chains out, the bells ring and what the city breeds answers, blocks of its own back rain down,
## and it spins with the torn chains. "The furnace" (below 30 %): it tears open the doors in its chest; faster; beams
## sweep the whole square, low ones that slabs of paving rise against, and high ones and burning coals against those who
## fly; the ground bursts under everybody.
## Health and blows are counted in docs/rebalance/bosses.md; tools/tests/perf/boss_balance.gd measures bosses.

const GuardianFx := preload("guardian_fx.gd")
const GuardianSleep := preload("guardian_sleep.gd")

const ID := "guardian"
## The yellow item every living player gets when it falls.
const DROP := "guardian_clapper"
## The third planet of the base game (planet_native_city.gd): the Guardian waits there and nowhere else.
const PLANET := "native_city"

## Health shares where the second and third phase begin; the model's bearings too.
const SECOND := 0.65
const THIRD := 0.3

## The cracks of the fissure, metres long and wide, and where they start from the Guardian's middle, for one of its
## ordinary size.
const CRACK_LENGTH := 34.0
const CRACK_WIDTH := 3.2
const CRACK_FROM := 3.0
## How far round the Guardian the wave of its blows runs.
const HAMMER_REACH := 27.0
## Blocks that come down and the ground that bursts: each circle this wide.
const BLOCK_RADIUS := 3.2
const BURST_RADIUS := 3.4
## Blocks come down from the sky: they catch whoever flies over the circle too, up to this high.
const BLOCK_HEIGHT := 40.0
## The slabs of paving that rise against the low beams: how many, how far out, and their size (wide, tall, thick).
const SLABS := 5
const SLAB_RING := Vector2(11.0, 17.0)
const SLAB_SIZE := Vector3(4.2, 2.3, 1.3)
## Metres from its feet: where its hand is as it tears a block off its back and as it lets go of it (the clip "hurl"), and
## the furnace in its chest.
const BACK := Vector3(2.5, 8.8, 1.4)
const HURLED := Vector3(2.4, 7.6, -6.2)
const FURNACE := Vector3(0.0, 3.4, -4.4)
## The high beams come only when somebody is this far above the ground.
const HIGH_UP := 2.6

var api: ModApi
## Telegraph id -> the solids raised for it (server).
var _slabs: Dictionary = {}


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	_sounds()
	GuardianFx.register(api)
	GuardianSleep.register(api, ID, PLANET)
	_shapes()
	_attacks()
	_items()
	_guardian()
	api.on("boss.phase", _turned)
	api.on("enemy.telegraph", _telegraphed)
	api.on("damage.after", _on_hit)
	api.on("run.started", func(_ctx: Dictionary) -> void: _slabs.clear())
	api.on("level.changed", func(_ctx: Dictionary) -> void: _slabs.clear())


## Made by tools/sounds/make_sounds.py.
func _sounds() -> void:
	var take := func(id: String, count: int) -> Array:
		var out: Array = []
		for i in count:
			out.append("sounds/guardian/%s_%02d.wav" % [id, i + 1])
		return out
	var made := func(id: String, count: int, volume: float, extra: Dictionary) -> void:
		var d := {"id": id, "files": take.call(id, count), "volume_db": volume, "pitch_random": 0.03, "priority": 1,
			"max_voices": 2, "min_interval": 0.1, "max_distance": 110.0}
		d.merge(extra, true)
		api.sound(d)
	made.call("guardian_roar", 2, -1.5, {"subtitle": "CAPTION_GUARDIAN_ROAR", "max_distance": 200.0})
	made.call("guardian_call", 1, 0.5, {"subtitle": "CAPTION_GUARDIAN_CALL", "pitch_random": 0.0, "max_voices": 1,
		"max_distance": 220.0})
	made.call("guardian_warn_blow", 3, -1.5, {"subtitle": "CAPTION_GUARDIAN_WARN_BLOW"})
	made.call("guardian_warn_crack", 2, -0.5, {"subtitle": "CAPTION_GUARDIAN_WARN_CRACK"})
	made.call("guardian_warn_fall", 2, -1.0, {"subtitle": "CAPTION_GUARDIAN_WARN_FALL"})
	made.call("guardian_warn_hurl", 2, -1.0, {"subtitle": "CAPTION_GUARDIAN_WARN_HURL", "max_distance": 130.0})
	made.call("guardian_hurl", 3, -1.0, {"max_distance": 130.0})
	made.call("guardian_warn_coals", 2, -2.0, {"subtitle": "CAPTION_GUARDIAN_WARN_COALS", "max_distance": 130.0})
	made.call("guardian_coals", 3, -2.0, {"max_voices": 3, "max_distance": 130.0})
	made.call("guardian_warn_fire", 1, -3.5, {"subtitle": "CAPTION_GUARDIAN_WARN_FIRE", "max_distance": 160.0})
	made.call("guardian_bell", 3, -1.0, {"subtitle": "CAPTION_GUARDIAN_BELL", "pitch_random": 0.0, "max_voices": 3,
		"max_distance": 260.0})
	made.call("guardian_slam", 3, 1.0, {"subtitle": "CAPTION_GUARDIAN_SLAM", "max_voices": 3, "max_distance": 130.0})
	made.call("guardian_chain", 3, -1.0, {"subtitle": "CAPTION_GUARDIAN_CHAIN", "max_voices": 3})
	made.call("guardian_snap", 1, 0.0, {"subtitle": "CAPTION_GUARDIAN_SNAP", "pitch_random": 0.0})
	made.call("guardian_burst", 3, -0.5, {"subtitle": "CAPTION_GUARDIAN_BURST", "max_voices": 4, "min_interval": 0.06})
	made.call("guardian_fire", 1, -1.5, {"subtitle": "CAPTION_GUARDIAN_FIRE", "max_distance": 160.0})
	made.call("guardian_death", 1, -0.5, {"pitch_random": 0.0, "max_distance": 260.0})
	# Its own theme (tools/music/compose.py).
	api.music({"id": "music_boss_guardian", "track": "boss_guardian", "file": "sounds/music/boss_guardian.ogg",
		"bpm": 90.0, "beats": 256, "volume_db": -6.0})


## Shapes of its own. `aim` runs on the server before the telegraph is shown: it chooses where the blow falls.
func _shapes() -> void:
	api.attack_shape({"id": "guardian_cracks", "outline": _cracks, "aim": _aim_cracks})
	api.attack_shape({"id": "guardian_blocks", "outline": _disc, "aim": _aim_blocks, "strike": _blocks_land})
	api.attack_shape({"id": "guardian_bursts", "outline": _disc, "aim": _aim_bursts})


func _attacks() -> void:
	api.projectile({"id": "guardian_block", "speed": 25.0, "gravity": 8.0, "radius": 1.0, "life": 7.0, "splash_radius": 3.0,
		"color": Color(0.36, 0.36, 0.4), "shape": "rock", "glow": 0.0, "hit_sound": "guardian_burst", "mark": "crater"})
	api.projectile({"id": "guardian_coal", "speed": 26.0, "gravity": 5.0, "radius": 0.42, "life": 6.0, "damage_type": "magical",
		"color": Color(1.0, 0.45, 0.12), "hit_sound": "fireball_impact", "mark": "scorch"})
	var attack := func(d: Dictionary) -> void:
		d.merge({"warn_sound": "guardian_warn_blow", "hit_sound": "guardian_slam", "shove": true})
		api.enemy_attack(d)
	# The square swells and breaks, and it comes up.
	attack.call({"id": "guardian_arrival", "anim": "arrival", "shape": "circle", "radius": 11.0, "damage": 28.0,
		"windup": 5.2, "recover": 1.4, "knock": 16.0, "knock_up": 11.0, "warn_sound": "guardian_call",
		"warn_view": GuardianFx.emerge, "strike_view": GuardianFx.arrival})

	# --- On the chain ------------------------------------------------------------------------------------------------
	attack.call({"id": "guardian_lash", "anim": "lash", "shape": "cone", "reach": 14.5, "angle": 100.0, "height": 1.8,
		"damage": 30.0, "windup": 1.45, "recover": 0.8, "cooldown": 3.5, "max_range": 12.5, "knock": 15.0,
		"knock_up": 6.0, "hit_sound": "guardian_chain", "warn_view": GuardianFx.gather,
		"strike_view": GuardianFx.lash})
	attack.call({"id": "guardian_hammer", "anim": "hammer", "shape": "wave", "radius": 5.5, "reach": 7.0,
		"length": HAMMER_REACH, "width": 1.8, "duration": 1.7, "height": 1.0, "damage": 32.0, "wave_damage": 18.0,
		"windup": 1.65, "recover": 0.9, "cooldown": 8.0, "max_range": 22.0, "knock": 7.0, "knock_up": 10.0,
		"warn_view": GuardianFx.gather, "strike_view": GuardianFx.slam, "wave_view": GuardianFx.paving})
	attack.call({"id": "guardian_fissure", "anim": "fissure", "shape": "guardian_cracks", "damage": 28.0,
		"windup": 1.85, "recover": 0.9, "cooldown": 9.0, "min_range": 3.0, "max_range": 45.0, "knock": 2.0,
		"knock_up": 13.0, "warn_sound": "guardian_warn_crack", "hit_sound": "guardian_burst", "shove": false,
		"warn_view": GuardianFx.cracking, "strike_view": GuardianFx.fissure})
	# Its two leaps come down on a player, who has only the windup to run out of the circle: 7.5 and 8 m, which is what
	# these grow to with its body.
	attack.call({"id": "guardian_leap", "anim": "leap", "shape": "leap", "radius": 5.0, "damage": 32.0,
		"windup": 1.55, "recover": 0.9, "cooldown": 12.0, "min_range": 13.0, "max_range": 70.0, "knock": 13.0,
		"knock_up": 9.0, "warn_view": GuardianFx.gather, "strike_view": GuardianFx.landing})
	# For whoever is up in the air or far off: a block of its own back, hurled ahead of one who moves.
	attack.call({"id": "guardian_hurl", "anim": "hurl", "shape": "volley", "projectile": "guardian_block", "pickup": BACK,
		"muzzle": HURLED, "damage": 32.0, "windup": 1.55, "recover": 0.8, "cooldown": 6.5, "min_range": 12.0, "max_range": 75.0,
		"knock": 12.0, "knock_up": 6.0, "warn_sound": "guardian_warn_hurl", "hit_sound": "guardian_hurl", "shove": false,
		"warn_view": GuardianFx.gather})
	# It tears its chains out.
	attack.call({"id": "guardian_unchain", "anim": "unchain", "shape": "circle", "radius": 11.0, "damage": 22.0,
		"windup": 2.4, "recover": 1.2, "knock": 18.0, "knock_up": 10.0, "warn_sound": "guardian_roar",
		"hit_sound": "guardian_snap", "warn_view": GuardianFx.straining, "strike_view": GuardianFx.unchained})

	# --- The alarm ----------------------------------------------------------------------------------------------------
	attack.call({"id": "guardian_toll", "anim": "toll", "shape": "summon", "summon": {"spider": 4},
		"per_player": 0.35, "windup": 1.8, "recover": 0.9, "cooldown": 19.0, "max_range": 90.0,
		"warn_sound": "guardian_bell", "hit_sound": "", "shove": false, "warn_view": GuardianFx.tolling,
		"strike_view": GuardianFx.tolled})
	attack.call({"id": "guardian_masonry", "anim": "heave", "shape": "guardian_blocks", "damage": 30.0,
		"windup": 1.55, "recover": 0.8, "cooldown": 7.0, "max_range": 80.0, "knock": 5.0, "knock_up": 7.0, "air": true,
		"values": {"radius": BLOCK_RADIUS}, "warn_sound": "guardian_warn_fall", "hit_sound": "guardian_burst",
		"shove": false, "warn_view": GuardianFx.falling, "strike_view": GuardianFx.fallen})
	attack.call({"id": "guardian_flail", "anim": "flail", "shape": "wave", "radius": 9.5, "reach": 0.0,
		"length": 30.0, "width": 2.0, "duration": 1.7, "height": 1.1, "damage": 30.0, "wave_damage": 18.0,
		"windup": 1.45, "recover": 0.8, "cooldown": 7.5, "max_range": 14.0, "knock": 15.0, "knock_up": 7.0,
		"warn_view": GuardianFx.gather, "strike_view": GuardianFx.flail, "wave_view": GuardianFx.paving})
	attack.call({"id": "guardian_vault", "anim": "vault", "shape": "leap", "radius": 5.3, "damage": 32.0,
		"windup": 1.55, "recover": 0.9, "cooldown": 9.0, "min_range": 11.0, "max_range": 70.0, "knock": 13.0,
		"knock_up": 10.0, "warn_view": GuardianFx.gather, "strike_view": GuardianFx.landing})
	# It tears open the furnace in its chest.
	attack.call({"id": "guardian_ignite", "anim": "ignite", "shape": "circle", "radius": 12.0, "damage": 24.0,
		"damage_type": "magical", "windup": 2.2, "recover": 1.0, "knock": 19.0, "knock_up": 10.0,
		"warn_sound": "guardian_warn_fire", "hit_sound": "guardian_fire", "warn_view": GuardianFx.straining,
		"strike_view": GuardianFx.ignited})

	# --- The furnace --------------------------------------------------------------------------------------------------
	attack.call({"id": "guardian_gaze", "anim": "gaze", "shape": "beams", "count": 3, "length": 48.0, "width": 1.5,
		"spin": 24.0, "duration": 6.0, "beam_height": 1.1, "damage": 16.0, "damage_type": "magical", "windup": 1.7,
		"recover": 0.8, "cooldown": 17.0, "max_range": 90.0, "warn_sound": "guardian_warn_fire",
		"hit_sound": "guardian_fire", "shove": false, "warn_view": GuardianFx.furnace_beams})
	attack.call({"id": "guardian_crown", "anim": "crown", "shape": "beams", "count": 4, "length": 48.0, "width": 2.2,
		"spin": 40.0, "duration": 4.5, "beam_height": 5.0, "damage": 16.0, "damage_type": "magical", "windup": 1.7,
		"recover": 0.8, "cooldown": 9.0, "max_range": 90.0, "warn_sound": "guardian_bell",
		"hit_sound": "guardian_fire", "shove": false, "warn_view": GuardianFx.bell_beams})
	# Coals out of the furnace, three times three, at whoever is up in the air or far off: a handful is as wide as a few
	# metres where it gets to, so the way out is to turn back between two of them.
	attack.call({"id": "guardian_coals", "anim": "gaze", "shape": "volley", "projectile": "guardian_coal", "salvos": [3, 3, 3],
		"duration": 1.4, "spread": 11.0, "muzzle": FURNACE, "damage": 10.0, "windup": 1.7, "recover": 0.8,
		"cooldown": 6.5, "min_range": 9.0, "max_range": 80.0, "knock": 3.0, "knock_up": 2.0,
		"warn_sound": "guardian_warn_coals", "hit_sound": "guardian_coals", "shove": false})
	attack.call({"id": "guardian_quake", "anim": "quake", "shape": "wave", "radius": 6.5, "reach": 6.0,
		"length": 36.0, "width": 2.0, "duration": 1.6, "height": 1.2, "damage": 32.0, "wave_damage": 22.0,
		"windup": 1.65, "recover": 0.8, "cooldown": 7.0, "max_range": 26.0, "knock": 9.0, "knock_up": 11.0,
		"warn_view": GuardianFx.gather, "strike_view": GuardianFx.slam, "wave_view": GuardianFx.paving})
	attack.call({"id": "guardian_erupt", "anim": "erupt", "shape": "guardian_bursts", "damage": 32.0,
		"windup": 1.55, "recover": 0.8, "cooldown": 5.5, "max_range": 70.0, "knock": 3.0, "knock_up": 14.0,
		"values": {"radius": BURST_RADIUS}, "warn_sound": "guardian_warn_crack", "hit_sound": "guardian_burst",
		"shove": false, "warn_view": GuardianFx.cracking, "strike_view": GuardianFx.bursts})


## The phases are its unique items: whoever else holds one strikes as the Guardian did in that phase.
func _items() -> void:
	var item := func(d: Dictionary) -> void:
		d.merge({"rarity": "yellow", "hidden": true})
		api.item(d)
	item.call({"id": "guardian_fetters",
		"enemy_attacks": ["guardian_lash", "guardian_hammer", "guardian_fissure", "guardian_leap", "guardian_hurl"]})
	item.call({"id": "guardian_bells",
		"enemy_attacks": ["guardian_toll", "guardian_masonry", "guardian_flail", "guardian_vault"],
		"stats": {"attack_speed_pct": 8.0, "move_speed_pct": 12.0}})
	item.call({"id": "guardian_furnace", "enemy_attacks": ["guardian_gaze", "guardian_crown", "guardian_coals",
		"guardian_quake", "guardian_erupt", "guardian_vault"], "stats": {"attack_speed_pct": 20.0, "move_speed_pct": 30.0}})
	# What it leaves behind: the one of its items a player ever holds. The clapper of its great bell.
	# "power" by the ruler (docs/balance-units.md): 5 tolls a minute of 70 over 7 m.
	api.item({"id": DROP, "rarity": "yellow", "power": 8.1, "enemy_allowed": false, "chest_allowed": false,
		"values": {"hits": [12.0, -1.0, ""], "damage": [70.0, 55.0, ""], "radius": [7.0, 1.0, "UNIT_METRES"]}})


func _guardian() -> void:
	api.enemy({
		"id": ID,
		"health": 3700.0,
		"speed": 2.4,
		"behavior": _walk,
		"attack_range": 7.0,
		"radius": 4.2,
		"height": 16.4,  # GuardianFx.SCALE times as modelled (guardian.anim.json)
		"stats": {"size_pct": 50.0, "damage_pct": 30.0},  # half as large again, its blows with it
		"cost": 0.0,
		"weight": 0.0,
		"gold": 240.0,
		"control_resist": 85.0,
		"color": Color(0.42, 0.34, 0.3),
		"model": "models/guardian.glb",
		"tracks": "treant_track",
		"bearings": [SECOND, THIRD],
		"charge": {"rest": [0.5, 1.2, 3.6], "peak": 4.5},
		"death_sound": "guardian_death",
		"death_view": GuardianFx.dies,
		"boss": {
			# It closes in by leaps and lands on what it has shaken loose.
			"nature": {"extra": ["warband_trail", "warband_fire"], "stance": 8.0,
				"chains": {"guardian_fissure": ["guardian_leap", "guardian_hammer"], "guardian_leap": ["guardian_lash", "guardian_hammer"],
					"guardian_masonry": ["guardian_vault"], "guardian_vault": ["guardian_flail", "guardian_quake", "warband_trail"],
					"guardian_erupt": ["guardian_vault", "guardian_quake"], "warband_trail": ["guardian_vault", "guardian_leap"],
					"guardian_quake": ["guardian_erupt"], "guardian_hammer": ["guardian_fissure", "guardian_quake"]},
				"against": {
					"navij": {"guardian_leap": 1.2, "guardian_vault": 1.2},
					"hex": {"guardian_leap": 1.35, "guardian_vault": 1.35, "warband_trail": 1.2},
					"ruda": {"guardian_crown": 1.5, "guardian_masonry": 1.5, "warband_fire": 1.3, "guardian_gaze": 0.5}}},
			"planets": [PLANET],
			# It lies under the point before it is called (guardian_sleep.gd).
			"sleeps": {"planet": PLANET, "clip": "sleep", "wake": "wake", "every": GuardianSleep.BELL_EVERY},
			"phases": [
				{"below": 1.0, "items": {"guardian_fetters": 1}, "name_key": "PHASE_GUARDIAN_CHAINED",
					"attacks": ["guardian_lash", "guardian_hammer", "guardian_fissure", "guardian_leap", "guardian_hurl"]},
				{"below": SECOND, "items": {"guardian_bells": 1}, "name_key": "PHASE_GUARDIAN_ALARM",
					"immune": 3.6, "gate": true,
					"attacks": ["guardian_toll", "guardian_masonry", "guardian_flail", "guardian_vault",
						"guardian_hammer"]},
				{"below": THIRD, "items": {"guardian_furnace": 1}, "name_key": "PHASE_GUARDIAN_FURNACE",
					"immune": 3.2, "gate": true,
					"attacks": ["guardian_gaze", "guardian_crown", "guardian_coals", "guardian_quake",
						"guardian_erupt", "guardian_vault"]},
			],
			"health_per_player": 0.8,
			"health_per_difficulty": 2.15,
			"health_difficulty_power": 1.3,
			# What it goes on with after an attack (BossMind).
			"chains": {
				"guardian_fissure": ["guardian_leap", "guardian_hammer"],
				"guardian_leap": ["guardian_lash"],
				"guardian_hurl": ["guardian_fissure", "guardian_leap"],
				"guardian_toll": ["guardian_masonry"],
				"guardian_masonry": ["guardian_vault"],
				"guardian_vault": ["guardian_flail", "guardian_quake"],
				"guardian_coals": ["guardian_erupt", "guardian_vault"],
				"guardian_erupt": ["guardian_vault", "guardian_quake"],
				"guardian_quake": ["guardian_erupt"],
			},
			"arrival": "guardian_arrival",
			"roar": "guardian_roar",
			"music": "boss_guardian",
			"line_key": "ENEMY_GUARDIAN_LINE",
			"director_rate": 0.2,
			"drops": {DROP: 1},
			"finale": "evacuation",
		},
	})


## It only walks up to its target: every blow of its is one of the attacks above, shown before it lands.
static func _walk(turn: EnemyTurn) -> bool:
	turn.facing = turn.to_target()
	if turn.distance > turn.world.enemies.attack_range_of(turn.enemy):
		turn.direction = turn.way()
	return true


# --- The turns of the fight (server) ----------------------------------------------------------------------------------

## A new phase is not only a number: it stops what it was doing, and the change of its body is a blow of its own, shown
## as long as nothing can hurt it.
func _turned(ctx: Dictionary) -> void:
	if ctx.def_id != ID or int(ctx.phase) < 2:
		return
	var world: World = ctx.world
	var slot: int = ctx.enemy
	var id := "guardian_unchain" if int(ctx.phase) == 2 else "guardian_ignite"
	world.enemy_attacks.end_casts_of(slot)
	world.enemy_attacks.cast(Content.enemy_attacks[id], slot, world.enemies.pos[slot])


## The low beams come with slabs of paving that rise against them; the high ones only for those who are up there.
func _telegraphed(ctx: Dictionary) -> void:
	var world: World = ctx.world
	match ctx.attack:
		"guardian_gaze":
			_raise_cover(world, ctx.telegraph)
		"guardian_crown":
			if not world.alive_player_targets().any(func(target: Array) -> bool:
					var feet: Vector3 = target[1]
					return feet.y - world.level.height_at(feet.x, feet.z) > HIGH_UP):
				ctx.cancel = true


## Slabs round it, spread so that everybody has one within reach; they stop its low beams and sink after them.
func _raise_cover(world: World, t: Dictionary) -> void:
	var from: Vector3 = t.points[0]
	var turn := world.rng.randf() * TAU
	var cover: Array = []
	var made: Array = []
	for i in SLABS:
		var a := turn + TAU * i / SLABS + world.rng.randf_range(-0.2, 0.2)
		var away := Vector3(sin(a), 0.0, cos(a))
		var p := from + away * world.rng.randf_range(SLAB_RING.x, SLAB_RING.y)
		if world.level.distance_outside(p) > 0.0 or world.level.is_water(p.x, p.z):
			continue
		p.y = world.level.height_at(p.x, p.z)
		if absf(p.y - from.y) > 2.0:
			continue
		var yaw := atan2(away.x, away.z)
		var center := p + Vector3(0.0, SLAB_SIZE.y * 0.5 - 0.15, 0.0)
		cover.append([center, SLAB_SIZE, yaw])
		var id := world.solids.add({"center": center, "size": SLAB_SIZE, "yaw": yaw, "color": Color(0.26, 0.24, 0.22),
			"data": {"guardian": "slab"}})
		if id >= 0:
			made.append(id)
	t.cover = cover
	_slabs[t.id] = made
	var telegraph: int = t.id
	api.after(float(t.windup) + float(t.active) + 0.8, func() -> void:
		for id: int in _slabs.get(telegraph, []):
			world.solids.remove(id)
		_slabs.erase(telegraph))


# --- Where its blows fall ---------------------------------------------------------------------------------------------

## A flat circle of `values.radius`, or of the attack's radius.
static func _disc(telegraph: Dictionary) -> PackedVector2Array:
	var radius := float(telegraph.values.get("radius", telegraph.radius))
	var out := PackedVector2Array()
	for i in 28:
		out.append(Vector2.from_angle(TAU * i / 28.0) * radius)
	return out


## A strip per angle of `values.angles` (radians off the way it faces), from under it outwards, widening.
static func _cracks(telegraph: Dictionary) -> Array:
	var size := float(telegraph.size)
	var out: Array = []
	for angle: float in telegraph.values.get("angles", [0.0]):
		var polygon := PackedVector2Array()
		for p: Vector2 in [Vector2(-CRACK_WIDTH * 0.3, CRACK_FROM), Vector2(CRACK_WIDTH * 0.3, CRACK_FROM),
				Vector2(CRACK_WIDTH * 0.5, CRACK_LENGTH), Vector2(-CRACK_WIDTH * 0.5, CRACK_LENGTH)]:
			polygon.append(Vector2(p.x * cos(angle) + p.y * sin(angle), -p.x * sin(angle) + p.y * cos(angle)) * size)
		out.append(polygon)
	return out


## A crack towards each of the players, up to five, and more to the sides until there are three.
static func _aim_cracks(world: World, t: Dictionary) -> void:
	var from: Vector3 = t.points[0]
	var targets := world.enemy_attacks.aims_at()
	targets.sort_custom(func(a: Array, b: Array) -> bool:
		return from.distance_squared_to(a[1]) < from.distance_squared_to(b[1]))
	var back := Basis(Vector3.UP, float(t.yaw)).inverse()
	var angles: Array = []
	var apart := func(angle: float) -> bool:
		return not angles.any(func(a: float) -> bool: return absf(angle_difference(a, angle)) < 0.42)
	for target: Array in targets:
		if angles.size() >= 5:
			break
		var d: Vector3 = back * ((target[1] as Vector3) - from)
		var angle := atan2(d.x, -d.z)
		if apart.call(angle):
			angles.append(angle)
	var first: float = angles[0] if not angles.is_empty() else 0.0
	for off: float in [0.85, -0.85, 1.9, -1.9, 2.8]:
		if angles.size() >= 3:
			break
		if apart.call(first + off):
			angles.append(first + off)
	t.values.angles = angles


## One block over every player, and a few more round them.
static func _aim_blocks(world: World, t: Dictionary) -> void:
	var from: Vector3 = t.points[0]
	var points: Array = []
	var targets := world.enemy_attacks.aims_at()
	for target: Array in targets:
		points.append(_ground(world, target[1]))
	for i in 3 + targets.size() / 2:
		var p := from + Vector3.FORWARD.rotated(Vector3.UP, world.rng.randf() * TAU) \
			* world.rng.randf_range(6.0 * float(t.size), 20.0)
		points.append(_ground(world, world.level.clamp_inside(p)))
	t.points = points


## The ground bursts under every player and ahead of those who run, and round the Guardian.
static func _aim_bursts(world: World, t: Dictionary) -> void:
	var from: Vector3 = t.points[0]
	var points: Array = []
	var targets := world.enemy_attacks.aims_at()
	for target: Array in targets:
		points.append(_ground(world, target[1]))
	for i in 5:
		var a := TAU * i / 5.0 + world.rng.randf_range(-0.3, 0.3)
		var p := from + Vector3(sin(a), 0.0, cos(a)) * world.rng.randf_range(7.5, 9.5) * float(t.size)
		points.append(_ground(world, world.level.clamp_inside(p)))
	t.points = points


static func _ground(world: World, p: Vector3) -> Vector3:
	return Vector3(p.x, world.level.height_at(p.x, p.z), p.z)


## A block falls from the sky: it takes whoever flies over its circle too (those near the ground were hit as for any
## blow).
static func _blocks_land(world: World, t: Dictionary, enemy: int) -> void:
	var def: EnemyAttackDef = Content.enemy_attacks[t.attack]
	var sides := world.enemies.sides
	var by := {"kind": "enemy", "id": enemy} if enemy >= 0 else {"kind": "none", "id": 0}
	var radius := float(t.values.radius)
	for target: Array in sides.victims(enemy, world.alive_player_targets()):
		var feet: Vector3 = target[1]
		for point: Vector3 in t.points:
			var rise := feet.y - point.y
			if rise > EnemyAttacks.REACH_Y and rise <= BLOCK_HEIGHT \
					and Vector2(feet.x - point.x, feet.z - point.z).length() <= radius + sides.width_of(target[0]):
				Combat.deal(world, by, sides.body(target[0]), def.damage, def.damage_type, 1.0, {"enemy_attack": def.id})
				break


# --- What it leaves behind --------------------------------------------------------------------------------------------

## The clapper (yellow): every so many blows the great bell answers, round whoever was struck.
func _on_hit(ctx: Dictionary) -> void:
	if ctx.proc <= 0.0 or ctx.target.get("kind", "") != "enemy" or ctx.attacker.get("kind", "") != "player":
		return
	var world: World = ctx.world
	var stacks := world.ref_stacks(ctx.attacker, DROP)
	if stacks <= 0:
		return
	var p: Player = world.players.get(ctx.attacker.id)
	if p == null:
		return
	var def: ItemDef = Content.items[DROP]
	var count := int(p.get_meta("guardian_hits", 0)) + 1
	if count < maxi(int(def.value("hits", stacks)), 4):
		p.set_meta("guardian_hits", count)
		return
	p.set_meta("guardian_hits", 0)
	var e := world.enemies
	var target: int = ctx.target.id
	var at: Vector3 = e.pos[target]
	var radius := def.value("radius", stacks)
	var damage := def.value("damage", stacks)
	var struck := e.nearest(at, radius, 12, [target])
	struck.append(target)
	for i in struck:
		if e.alive[i] == 0:
			continue
		if i != target:
			e.toss(i, Vector3(0.0, 4.0, 0.0))
		Combat.deal(world, ctx.attacker, {"kind": "enemy", "id": i}, damage, "physical", 0.0, {"source": DROP})
	world.push_event(["bosssfx", "guardian_bell", at])
	world.push_event(["vfx", "guardian_ring", at, {"radius": radius}])
