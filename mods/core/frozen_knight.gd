extends RefCounted
## The boss of the Frozen Reach, the Rime Knight (Стылый рыцарь): something that stood at the pass until the ice and
## the black rock closed over it, crowned with thorns, with one long blade. The duellist among the bosses: few blows,
## each with a stance of its own held a clear moment and shown before it lands. A thrust down a lane, a wide sweep,
## thorns flung at those up in the air or far off; worn down it also steps through the ice and comes up where its target
## stands, and then drives its blade into the ground so that thorns burst up all round it. Registered like any mod's
## content; its bursts of ice are the planet's (frozen_fauna.gd, "frozen_crack_burst").
##
## It names its planet itself, so it comes nowhere else.
## Health and blows are counted in docs/rebalance/bosses.md; tools/tests/perf/boss_balance.gd measures bosses.

const Me := preload("frozen_knight.gd")

const ID := "frozen_knight"
const PLANET := "frozen_reach"
## Its two shapes.
const LANE := "frozen_knight_lane"
const THORNS := "frozen_knight_thorns"

## The thrust: how long and wide its lane is and where it starts, metres, for one of its ordinary size.
const LANE_LENGTH := 16.0
const LANE_WIDTH := 2.6
const LANE_FROM := 1.6
## The thorns: a round under its feet, then spokes out to the radius, so many and each so wide (half, radians); safe
## ground lies between the spokes.
const THORNS_RADIUS := 11.0
const THORNS_INNER := 3.0
const SPOKES := 8
const SPOKE_HALF := 0.19
## Where its thorns fly from, metres from its feet.
const BACK := Vector3(0.0, 7.6, 0.0)
## A step of the outlines, so that they can be draped over the ground.
const OUTLINE_STEP := 1.6

const ICE := Color(0.55, 0.68, 0.82)

var api: ModApi


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	_sounds()
	_shapes()
	_attacks()
	_items()
	_knight()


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
		"frozen_knight_warn_step": [["boss/treant_rumble_01", "boss/treant_rumble_02"], 0.0,
			"CAPTION_FROZEN_KNIGHT_STEP"],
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


## Shapes of its own. `aim` runs on the server before the telegraph is shown.
func _shapes() -> void:
	api.attack_shape({"id": LANE, "outline": Me._lane_outline, "aim": Me._aim_lane, "drape": true})
	api.attack_shape({"id": THORNS, "outline": Me._thorns_outline, "aim": Me._aim_thorns, "drape": true})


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
		"hit_sound": "boss_slam", "strike_view": Me._ring_burst})
	# Low and drawn back, the point level: then all of it down the lane. Step aside.
	attack.call({"id": "frozen_knight_thrust", "anim": "thrust", "shape": LANE, "damage": 25.0, "windup": 1.1,
		"recover": 0.8, "cooldown": 4.5, "max_range": 15.0, "knock": 13.0, "knock_up": 4.0,
		"values": {"length": LANE_LENGTH, "width": LANE_WIDTH, "from": LANE_FROM},
		"warn_sound": "frozen_knight_warn_thrust", "hit_sound": "frozen_knight_blade", "strike_view": Me._lane_burst})
	# The blade drawn far out behind it and carried across everything before it. Back off, or get behind.
	attack.call({"id": "frozen_knight_sweep", "anim": "sweep", "shape": "cone", "reach": 8.0, "angle": 130.0,
		"damage": 25.0, "windup": 1.0, "recover": 0.7, "cooldown": 3.5, "max_range": 7.0, "knock": 14.0,
		"knock_up": 6.0, "warn_sound": "frozen_knight_warn_sweep", "hit_sound": "frozen_knight_blade",
		"strike_view": Me._sweep_burst})
	# It goes down into the ice and comes up where its target stood.
	attack.call({"id": "frozen_knight_step", "anim": "step", "shape": "leap", "radius": 4.0, "damage": 32.0,
		"windup": 1.4, "recover": 0.9, "cooldown": 9.0, "min_range": 11.0, "max_range": 45.0, "knock": 10.0,
		"knock_up": 9.0, "warn_sound": "frozen_knight_warn_step", "hit_sound": "boss_slam",
		"strike_view": Me._ring_burst})
	# The blade driven into the ground: thorns burst up under it and in spokes round it.
	attack.call({"id": "frozen_knight_thorns", "anim": "thorns", "shape": THORNS, "damage": 32.0, "windup": 1.4,
		"recover": 0.7, "cooldown": 10.0, "max_range": 14.0, "knock": 4.0, "knock_up": 11.0,
		"values": {"radius": THORNS_RADIUS, "inner": THORNS_INNER}, "warn_sound": "frozen_knight_warn_thorns",
		"hit_sound": "frozen_knight_burst", "strike_view": Me._thorns_burst})
	# For whoever is up in the air or far off: the thorns of its back, three at a time, each ahead of one who moves.
	attack.call({"id": "frozen_knight_volley", "anim": "volley", "shape": "volley", "projectile": "frozen_thorn",
		"salvos": [3, 3, 3], "spread": 9.0, "duration": 1.2, "muzzle": BACK, "damage": 10.0, "windup": 1.2,
		"recover": 0.6, "cooldown": 7.0, "min_range": 9.0, "max_range": 75.0, "knock": 3.0, "knock_up": 2.0,
		"shove": false, "warn_sound": "frozen_knight_warn_volley", "hit_sound": "frozen_knight_burst"})


func _items() -> void:
	var item := func(d: Dictionary) -> void:
		d.merge({"rarity": "yellow", "hidden": true})
		api.item(d)
	item.call({"id": "frozen_knight_blade",
		"enemy_attacks": ["frozen_knight_thrust", "frozen_knight_sweep", "frozen_knight_volley"]})
	item.call({"id": "frozen_knight_pass", "enemy_attacks": ["frozen_knight_step"],
		"stats": {"attack_speed_pct": 10.0, "move_speed_pct": 15.0}})
	item.call({"id": "frozen_knight_crown", "enemy_attacks": ["frozen_knight_thorns"],
		"stats": {"attack_speed_pct": 20.0, "move_speed_pct": 30.0}})


func _knight() -> void:
	api.enemy({
		"id": ID,
		"health": 3850.0,
		"speed": 2.8,
		"behavior": Me._walk,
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
		# Worn down it stoops, drags its point and walks faster (the "@2" and "@3" clips), and the light behind its crown grows.
		"bearings": [0.66, 0.33],
		"charge": {"rest": [1.0, 1.7, 2.5], "peak": 3.2},
		"boss": {
			"planets": [PLANET],
			"phases": [
				{"below": 1.0, "items": {"frozen_knight_blade": 1}},
				{"below": 0.66, "items": {"frozen_knight_pass": 1}, "name_key": "PHASE_FROZEN_KNIGHT_PASS"},
				{"below": 0.33, "items": {"frozen_knight_crown": 1}, "name_key": "PHASE_FROZEN_KNIGHT_CROWN"},
			],
			"health_per_player": 0.8,
			"health_per_difficulty": 2.15,
			"health_difficulty_power": 1.3,
			# What it goes on with after an attack (BossMind).
			"chains": {
				"frozen_knight_step": ["frozen_knight_sweep", "frozen_knight_thorns"],
				"frozen_knight_thrust": ["frozen_knight_sweep", "frozen_knight_step"],
				"frozen_knight_volley": ["frozen_knight_step", "frozen_knight_thrust"],
				"frozen_knight_sweep": ["frozen_knight_thrust"],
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


## It only walks up to its target: every blow of its is one of the attacks above, shown before it lands.
static func _walk(turn: EnemyTurn) -> bool:
	turn.facing = turn.to_target()
	if turn.distance > turn.world.enemies.attack_range_of(turn.enemy):
		turn.direction = turn.way()
	return true


## The lane and the thorns grow with it, as its cone does of itself.
static func _aim_lane(_world: World, t: Dictionary) -> void:
	for key: String in ["length", "width", "from"]:
		t.values[key] = float(t.values[key]) * float(t.size)


static func _aim_thorns(_world: World, t: Dictionary) -> void:
	for key: String in ["radius", "inner"]:
		t.values[key] = float(t.values[key]) * float(t.size)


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


## The round under it, then the spokes, one of them straight ahead: a polygon each.
static func _thorns_outline(telegraph: Dictionary) -> Array:
	var radius := float(telegraph.values.radius)
	var inner := float(telegraph.values.inner)
	var disc := PackedVector2Array()
	for i in 32:
		disc.append(Vector2.from_angle(TAU * i / 32.0) * inner)
	var out: Array = [disc]
	var steps := maxi(ceili((radius - inner) / OUTLINE_STEP), 1)
	for k in SPOKES:
		var mid := TAU * k / SPOKES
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


## Client: ice bursts in a ring where it landed or came out.
static func _ring_burst(world: World, data: Dictionary) -> void:
	_burst(world, data.points[0], 0.0, 0.0, float(data.radius) * 0.8)
	_burst(world, data.points[0], 0.0, 0.0, float(data.radius) * 0.4)


static func _lane_burst(world: World, data: Dictionary) -> void:
	_burst(world, data.points[0], float(data.yaw), float(data.values.length), float(data.values.width) * 0.6)


static func _sweep_burst(world: World, data: Dictionary) -> void:
	for i in 3:
		_burst(world, data.points[0], float(data.yaw) + deg_to_rad(float(data.angle)) * (i - 1) / 3.0,
			float(data.reach) * 0.85, 1.2)


static func _thorns_burst(world: World, data: Dictionary) -> void:
	_burst(world, data.points[0], 0.0, 0.0, float(data.values.inner))
	for k in SPOKES:
		_burst(world, data.points[0], float(data.yaw) + TAU * k / SPOKES, float(data.values.radius) * 0.8, 1.6)


## Splinters along a line `length` metres from `at` towards `yaw`, and a round of them of `radius` at its end.
static func _burst(world: World, at: Vector3, yaw: float, length: float, radius: float) -> void:
	if world.fx_root() == null:
		return
	Fx.play("frozen_crack_burst", world.fx_root(), {"world": world, "position": at, "yaw": yaw, "length": length,
		"radius": radius, "important": true})
