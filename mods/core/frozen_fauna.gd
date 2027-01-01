extends RefCounted
## The creatures of the Frozen Reach (planet `frozen_reach`), who stood in its ice. The horned icebreaker strikes the
## ground and a crack runs from its sledge to where its target stands, shown first: step off the line. The gaunt
## rimeling stands as still as the planet's other figures until someone comes near or hurts it, then goes in short
## rushes with stillness between them: the stillness is when to hit it. They live only where Fauna names them, so
## their own weight is 0.

const Me := preload("frozen_fauna.gd")
const Knight := preload("frozen_knight.gd")

const HAMMER := "frozen_hammer"
const BLADES := "frozen_blades"
const CRACK := "frozen_crack"

## The icebreaker sends a crack at whoever is between these, metres; nearer, it swings the sledge itself.
const CRACK_NEAR := 3.6
const CRACK_FAR := 13.0
## The crack: how wide it is, how far it starts from the middle of its body, and how round the burst at its end is,
## metres; how far it can be followed up or down.
const CRACK_WIDTH := 1.2
const CRACK_FROM := 1.0
const BURST := 1.8
const CRACK_STEP := 1.6
const CRACK_RISE := 2.5

## The rimeling stands until someone is this near, or it is hurt, or (so that none is left standing far off for good)
## this many seconds have passed.
const WAKE := 11.0
const PATIENCE := 16.0
## Seconds it takes to stir, to stand between two rushes, and to stand after a blow; how long a rush may last.
const STIR := 0.5
const STILL := 0.9
const SPENT := 1.3
const RUSH := 0.75

## Old ice, and the snow it throws up.
const ICE := Color(0.55, 0.68, 0.82)
## Of flying splinters: little red, so that a planet's red sun does not turn them brown.
const SPLINTER := Color(0.1, 0.3, 0.55)
const SNOW := Color(0.78, 0.8, 0.9, 0.5)

var api: ModApi


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	_register_sounds()
	_register_looks()
	_register_attacks()
	_register_enemies()
	api.fauna("frozen_reach", {HAMMER: 0.3, BLADES: 0.4})
	# The planet's boss comes with its creatures, in a file of its own.
	Knight.new(api).register()


## The game's own recordings: ice gives way the way anything frozen through does.
func _register_sounds() -> void:
	_sound("frozen_crack_warn", ["effects/freeze_01", "effects/freeze_02"], 1.0,
		{"max_voices": 3, "min_interval": 0.12, "max_distance": 45.0, "priority": 1, "subtitle": "CAPTION_FROZEN_CRACK"})
	_sound("frozen_crack_burst", ["effects/armor_break_01", "effects/armor_break_02"], -1.0,
		{"max_voices": 3, "min_interval": 0.08, "max_distance": 50.0, "subtitle": "CAPTION_FROZEN_BURST"})
	_sound("frozen_hammer_blow", ["enemies/army_strike_01", "enemies/army_strike_02", "enemies/army_strike_03"], -2.0,
		{"max_voices": 3, "min_interval": 0.08, "max_distance": 35.0})
	_sound("frozen_blades_cut", ["enemies/grabber_snap_01", "enemies/grabber_snap_02", "enemies/grabber_snap_03"],
		-6.0, {"max_voices": 3, "min_interval": 0.08, "max_distance": 35.0, "subtitle": "CAPTION_FROZEN_BLADES"})
	_sound("frozen_death", ["effects/armor_break_01", "effects/armor_break_02"], -4.0,
		{"max_voices": 3, "min_interval": 0.06, "max_distance": 50.0, "pitch_random": 0.18})


func _sound(id: String, names: Array, volume_db: float, extra: Dictionary) -> void:
	var d := {"id": id, "files": names.map(func(n: String) -> String: return "sounds/%s.wav" % n),
		"volume_db": volume_db}
	d.merge(extra)
	api.sound(d)


func _register_looks() -> void:
	api.vfx({"id": "frozen_crack_burst", "color": ICE, "play": Me._burst})


func _register_attacks() -> void:
	api.attack_shape({"id": CRACK, "outline": Me._crack_outline, "aim": Me._aim_crack, "drape": true})
	api.enemy_attack({"id": CRACK, "shape": CRACK, "damage": 22.0, "windup": 1.1, "recover": 0.75, "cooldown": 7.0,
		"min_range": CRACK_NEAR, "max_range": CRACK_FAR, "knock": 3.0, "knock_up": 4.0, "anim": "slam",
		"warn_sound": "frozen_crack_warn", "hit_sound": "frozen_crack_burst", "strike_view": Me._break,
		"values": {"width": CRACK_WIDTH, "radius": BURST, "from": CRACK_FROM, "length": 8.0}})


func _register_enemies() -> void:
	api.enemy({
		"id": HAMMER,
		"faction": Fauna.FACTION,
		"health": 170.0,
		"speed": 2.9,
		"damage": 18.0,
		"attack_range": 2.2,
		"attack_cooldown": 2.0,
		"radius": 0.75,
		"height": 2.0,
		"cost": 20.0,
		"gold": 15.0,
		"min_difficulty": 1.6,
		"weight": 0.0,
		"control_resist": 30.0,
		"color": ICE,
		"model": "models/frozen_hammer.glb",
		"behavior": _hammer, "behavior_apart": true,
		"attack_sound": "frozen_hammer_blow",
		"death_sound": "frozen_death",
		"remains": "ashes",
	})
	api.enemy({
		"id": BLADES,
		"faction": Fauna.FACTION,
		"health": 80.0,
		"speed": 9.0,
		"damage": 15.0,
		"attack_range": 2.2,
		"attack_cooldown": 1.2,
		"radius": 0.6,
		"height": 2.1,
		"cost": 14.0,
		"gold": 11.0,
		"min_difficulty": 1.3,
		"weight": 0.0,
		"color": ICE,
		"model": "models/frozen_blades.glb",
		"behavior": _blades, "behavior_apart": true,
		"attack_sound": "frozen_blades_cut",
		"death_sound": "frozen_death",
		"remains": "ashes",
	})


## Plods up and swings its sledge, as any would; from farther off it sends the crack instead.
func _hammer(turn: EnemyTurn) -> bool:
	return turn.distance > CRACK_NEAR and turn.distance <= CRACK_FAR \
		and absf(turn.target_position.y - turn.position.y) < CRACK_RISE and turn.cast(CRACK)


## Still, then a rush, then still again. A blow at the end of a rush leaves it standing longer.
func _blades(turn: EnemyTurn) -> bool:
	var memory := turn.memory
	if not bool(memory.get("awake", false)):
		var e := turn.world.enemies
		memory.waited = float(memory.get("waited", 0.0)) + turn.delta
		if turn.distance > WAKE and e.hp[turn.enemy] >= e.max_hp[turn.enemy] and float(memory.waited) < PATIENCE:
			turn.facing = PlayerMotor.aim_dir(turn.yaw, 0.0)
			return true
		memory.awake = true
		memory.still = STIR
	memory.still = float(memory.get("still", 0.0)) - turn.delta
	if float(memory.still) > 0.0:
		turn.facing = turn.to_target()
		return true
	if turn.distance <= turn.reach * 0.9:
		turn.facing = turn.to_target()
		if turn.attack():
			memory.still = SPENT
			memory.rush = 0.0
		return true
	memory.rush = float(memory.get("rush", 0.0)) + turn.delta
	if float(memory.rush) >= RUSH:
		memory.still = STILL
		memory.rush = 0.0
		return true
	turn.direction = turn.way()
	return true


## The crack runs to where the nearest of those it goes for stands now.
static func _aim_crack(world: World, t: Dictionary) -> void:
	var from: Vector3 = t.points[0]
	var size := float(t.size)
	var length := CRACK_FAR
	var nearest := INF
	for target: Array in world.enemies.sides.aimed(int(t.enemy), world.alive_player_targets()):
		var to: Vector3 = (target[1] as Vector3) - from
		var far := Vector2(to.x, to.z).length()
		if far < nearest:
			nearest = far
			length = minf(far, CRACK_FAR)
	t.values.width = float(t.values.width) * size
	t.values.radius = float(t.values.radius) * size
	t.values.from = float(t.values.from) * size
	t.values.length = maxf(length, float(t.values.from) + float(t.values.radius) + 0.5)


## A broken line from the sledge and a ragged round at its end, as one outline.
static func _crack_outline(telegraph: Dictionary) -> PackedVector2Array:
	var half := float(telegraph.values.width) * 0.5
	var radius := float(telegraph.values.radius)
	var near := float(telegraph.values.from)
	var length := float(telegraph.values.length)
	# Where the sides of the line meet the round.
	var opening := asin(clampf(half / radius, 0.0, 0.9))
	var far := length - radius * cos(opening)
	var steps := maxi(int((far - near) / CRACK_STEP), 1)
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in steps + 1:
		var y := lerpf(near, far, float(i) / steps)
		# It zigzags, and settles before it reaches the round.
		var off := 0.0 if i == 0 or i == steps else (0.32 if i % 2 else -0.32) * half
		var wide := half * (0.55 if i == 0 else 1.0)
		left.append(Vector2(off - wide, y))
		right.append(Vector2(off + wide, y))
	var out := left
	for i in range(1, 24):
		var a := opening + (TAU - 2.0 * opening) * i / 24.0
		var r := radius * (1.0 if i % 2 else 0.86)
		out.append(Vector2(-sin(a) * r, length - cos(a) * r))
	right.reverse()
	out.append_array(right)
	return out


## Client: the ice bursts along the line and where it ends.
static func _break(world: World, data: Dictionary) -> void:
	if world.fx_root() == null:
		return
	Fx.play("frozen_crack_burst", world.fx_root(), {"world": world, "position": data.points[0],
		"yaw": float(data.yaw), "length": float(data.values.length), "radius": float(data.values.radius),
		"important": true})


static func _burst(parent: Node3D, args: Dictionary) -> Node:
	var motes := FxMotes.of(parent)
	var world: Variant = args.get("world")
	var from: Vector3 = args.get("position", Vector3.ZERO)
	var yaw := float(args.get("yaw", 0.0))
	var length := float(args.get("length", 8.0))
	var radius := float(args.get("radius", BURST))
	var color: Color = args.get("color", ICE)
	var ahead := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var across := Vector3(-ahead.z, 0.0, ahead.x)
	for i in FxMotes.some(length * 4.0, from):
		var p := from + ahead * randf_range(CRACK_FROM, length) + across * randf_range(-0.4, 0.4)
		_shard(motes, world, p, across * randf_range(-2.0, 2.0), randf_range(2.5, 5.0), color, randf_range(0.028, 0.048))
	var end := from + ahead * length
	for i in FxMotes.some(40.0, end):
		var out := Vector3(1.0, 0.0, 0.0).rotated(Vector3.UP, randf() * TAU)
		var p := end + out * radius * sqrt(randf())
		_shard(motes, world, p, out * randf_range(1.0, 3.5), randf_range(3.5, 7.0), color, randf_range(0.04, 0.075))
	for i in FxMotes.some(14.0, end):
		var out := Vector3(1.0, 0.0, 0.0).rotated(Vector3.UP, randf() * TAU)
		motes.puff(_floor(world, end + out * radius * randf()) + Vector3(0.0, 0.3, 0.0),
			out * randf_range(1.0, 3.5) + Vector3(0.0, randf_range(0.5, 2.0), 0.0), SNOW, randf_range(0.9, 1.7), 0.6,
			randf_range(1.8, 3.0), 2.4, 0.3)
	return motes


## One splinter of ice thrown up out of the ground.
static func _shard(motes: FxMotes, world: Variant, at: Vector3, away: Vector3, up: float, color: Color,
		size: float) -> void:
	var p := _floor(world, at)
	# A chip's alpha is how hot it leaves (the shader lights it orange), and ice leaves cold.
	var cold := SPLINTER.lerp(color, randf() * 0.25)
	cold.a = 0.0
	motes.bit(p + Vector3(0.0, 0.15, 0.0), away + Vector3(0.0, up, 0.0), cold,
		Vector3(size * 0.6, size * 0.6, size * randf_range(2.0, 3.6)), randf_range(0.9, 1.6), p.y)


static func _floor(world: Variant, p: Vector3) -> Vector3:
	if world is World and (world as World).level:
		p.y = (world as World).level.ground_along(p, p.x, p.z)
	return p
