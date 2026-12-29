extends RefCounted
## The boss of the Barren Fields (planet `barren_fields`), the Last Sower (Последний сеятель): what came up out of the
## third sowing, a starved giant of dry stalks bent double over the beam of a plough. It is slow, and then not slow.
## Registered by fields_fauna.gd; its looks are fields_sower_fx.gd, its model tools/blender/fields_sower.py. Which planet
## ends with it is for the planet to say.
##
## Three phases by health. "The furrow": the beam swept low over a wide arc (jump it), a furrow torn towards its prey,
## and a handful of seed flung high, which reaches whoever flies; where a seed falls, stalks come up a moment later.
## "The sheaf": three furrows at once. "The reaping": it sets the share to the ground and walks a long furrow without
## stopping, and everything about it quickens. Health and blows: docs/rebalance/bosses.md.

const SowerFx := preload("fields_sower_fx.gd")

const ID := "fields_sower"
## The furrows: how long and wide, metres, and where they start from its middle, for one of its ordinary size. The three
## of the second phase fan out this far apart, radians.
const FURROW_LENGTH := 22.0
const FURROW_WIDTH := 2.6
const FURROW_FROM := 1.5
const FAN := 0.5
## The march: how far it walks at most, how wide its row is, how fast it goes and how far ahead of its middle the share
## cuts, all for one of its ordinary size.
const MARCH_LENGTH := 22.0
const MARCH_WIDTH := 4.8
const MARCH_SPEED := 4.9
const SHARE_AHEAD := 3.4
## Where its seed leaves its hand, metres from its feet (tools/blender/fields_sower_anim.py, the "seed" socket).
const MUZZLE := Vector3(1.73, 8.05, -3.16)
## The most clumps of stalks one volley of seed leaves, however many it was thrown at.
const SPROUTS_MOST := 18

var api: ModApi
## Slot of a caster -> its volley of seed under way: every how many-th seed to fall comes up ("step"), how many have
## fallen ("fell") and how many came up ("up").
var _volleys: Dictionary = {}


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	_sounds()
	SowerFx.register(api)
	_shapes()
	_attacks()
	_items()
	_sower()
	api.on("enemy.strike", _on_strike)
	api.on("projectile.end", _seed_fell)


## Made by tools/sounds/fields.py.
func _sounds() -> void:
	var sound := func(id: String, count: int, volume_db: float, extra: Dictionary) -> void:
		var files: Array = []
		for i in count:
			files.append("sounds/enemies/%s_%02d.wav" % [id, i + 1])
		var d := {"id": id, "files": files, "volume_db": volume_db, "priority": 1, "max_distance": 110.0}
		d.merge(extra, true)
		api.sound(d)
	sound.call("fields_sower_call", 1, 0.5, {"subtitle": "CAPTION_FIELDS_SOWER_CALL", "max_voices": 1,
		"pitch_random": 0.0, "max_distance": 200.0})
	sound.call("fields_sower_roar", 2, 0.0, {"subtitle": "CAPTION_FIELDS_SOWER_ROAR", "pitch_random": 0.03,
		"max_distance": 170.0})
	sound.call("fields_sower_warn", 2, -1.0, {"subtitle": "CAPTION_FIELDS_SOWER_WARN", "max_voices": 2,
		"min_interval": 0.1})
	sound.call("fields_sower_sweep", 2, 0.0, {"max_voices": 2, "pitch_random": 0.05})
	sound.call("fields_sower_tear", 3, 0.0, {"max_voices": 3, "min_interval": 0.12, "pitch_random": 0.06})
	sound.call("fields_sower_seed", 2, -3.0, {"max_voices": 3, "min_interval": 0.08, "pitch_random": 0.06})
	sound.call("fields_sower_sprout", 3, -5.0, {"subtitle": "CAPTION_FIELDS_SOWER_SPROUT", "max_voices": 4,
		"min_interval": 0.08, "pitch_random": 0.08})
	sound.call("fields_sower_death", 1, 0.5, {"pitch_random": 0.0, "max_distance": 180.0})


## Shapes of its own. `aim` runs on the server before the telegraph is shown.
func _shapes() -> void:
	api.attack_shape({"id": "fields_furrow", "outline": _furrows, "aim": _aim_furrows, "drape": true})
	api.attack_shape({"id": "fields_march", "outline": _row, "aim": _aim_march, "hold": _march, "drape": true})


## Windups and recoveries are those of its clips (tools/blender/fields_sower_anim.py).
func _attacks() -> void:
	api.projectile({"id": "fields_seed", "speed": 27.0, "gravity": 9.0, "radius": 0.3, "life": 5.0, "splash_radius": 1.5,
		"color": Color(0.33, 0.19, 0.09), "shape": "rock", "glow": 0.0, "hit_sound": "fields_sower_tear",
		"view": SowerFx.grain, "view_limit": 32})
	var attack := func(d: Dictionary) -> void:
		d.merge({"warn_sound": "fields_sower_warn", "hit_sound": "boss_slam", "mark": "", "shove": true,
			"warn_view": SowerFx.gather})
		api.enemy_attack(d)
	# It comes up out of the furrows, unbends, and for once stands tall.
	attack.call({"id": "fields_arrival", "anim": "arrival", "shape": "circle", "radius": 9.0, "damage": 22.0,
		"windup": 3.6, "recover": 1.2, "knock": 13.0, "knock_up": 8.0, "warn_sound": "fields_sower_call", "mark": "crater",
		"strike_view": SowerFx.arrival})
	# The beam, low over everything in front of it: jumped over.
	attack.call({"id": "fields_sweep", "anim": "sweep", "shape": "cone", "reach": 8.0, "angle": 80.0, "height": 1.2,
		"damage": 30.0, "windup": 1.5, "recover": 1.0, "cooldown": 4.5, "max_range": 8.5, "knock": 14.0,
		"knock_up": 6.0, "hit_sound": "fields_sower_sweep", "strike_view": SowerFx.sweep})
	# The share driven into the ground: a furrow runs out to where its prey stands.
	attack.call({"id": "fields_furrow", "anim": "furrow", "shape": "fields_furrow", "damage": 28.0, "windup": 1.4,
		"recover": 1.0, "cooldown": 6.5, "min_range": 5.0, "max_range": 21.0, "reach_up": 2.5, "knock": 4.0,
		"knock_up": 11.0, "shove": false, "hit_sound": "fields_sower_tear", "strike_view": SowerFx.furrow,
		"values": {"length": FURROW_LENGTH, "width": FURROW_WIDTH}})
	# For whoever flies or keeps far off: seed out of its own ribs, flung high.
	attack.call({"id": "fields_seed", "anim": "seed", "shape": "volley", "projectile": "fields_seed",
		"salvos": [3, 3, 3], "duration": 1.0, "spread": 9.0, "muzzle": MUZZLE, "damage": 10.0, "windup": 1.3,
		"recover": 0.7, "cooldown": 8.0, "min_range": 9.0, "max_range": 70.0, "knock": 6.0, "knock_up": 3.0,
		"shove": false, "hit_sound": "fields_sower_seed"})
	# What it sowed, where it fell. Nobody's blow: the field's.
	attack.call({"id": "fields_sprout", "shape": "circle", "radius": 1.5, "damage": 3.0, "windup": 1.2,
		"recover": 0.0, "knock": 2.0, "knock_up": 9.0, "warn_sound": "", "hit_sound": "fields_sower_sprout",
		"shove": false, "warn_view": Callable(), "strike_view": SowerFx.sprout})
	# It stands up straight, and three furrows run out at once.
	attack.call({"id": "fields_rows", "anim": "rows", "shape": "fields_furrow", "damage": 30.0, "windup": 1.8,
		"recover": 1.1, "cooldown": 11.0, "max_range": 24.0, "reach_up": 2.5, "knock": 4.0, "knock_up": 12.0,
		"shove": false, "hit_sound": "fields_sower_tear", "strike_view": SowerFx.furrow,
		"values": {"length": FURROW_LENGTH, "width": FURROW_WIDTH, "angles": [-FAN, 0.0, FAN]}})
	# It sets the share to the ground, and walks. Nobody is hurt as it starts off: the share is.
	attack.call({"id": "fields_march", "anim": "march", "shape": "fields_march", "damage": 32.0, "windup": 2.0,
		"recover": 1.0, "cooldown": 13.0, "duration": 8.0, "min_range": 6.0, "max_range": 22.0, "knock": 13.0,
		"knock_up": 8.0, "shove": false, "hit_sound": "fields_sower_tear",
		"values": {"length": MARCH_LENGTH, "width": MARCH_WIDTH}})


func _items() -> void:
	var item := func(d: Dictionary) -> void:
		d.merge({"rarity": "yellow", "hidden": true})
		api.item(d)
	item.call({"id": "fields_beam", "enemy_attacks": ["fields_sweep", "fields_furrow", "fields_seed"]})
	item.call({"id": "fields_sheaf", "enemy_attacks": ["fields_rows"], "stats": {"attack_speed_pct": 10.0}})
	item.call({"id": "fields_reaping", "enemy_attacks": ["fields_march"],
		"stats": {"attack_speed_pct": 15.0, "move_speed_pct": 35.0}})


func _sower() -> void:
	api.enemy({
		"id": ID,
		"health": 4000.0,
		"speed": 2.2,
		"behavior": _walk,
		"attack_range": 6.0,
		"radius": 2.6,
		"height": 10.0,
		"stats": {"size_pct": 50.0, "damage_pct": 30.0},  # half as large again, its blows with it
		"cost": 0.0,
		"weight": 0.0,
		"gold": 220.0,
		"control_resist": 80.0,
		"color": Color(0.62, 0.48, 0.2),
		# tools/blender/fields_sower.py, made as tall as `height`.
		"model": "models/fields_sower.glb",
		"tracks": "treant_track",
		"death_sound": "fields_sower_death",
		"death_view": SowerFx.dies,
		# Worn down it bends lower and hangs its head further (the "@2" and "@3" clips), and its eyes burn brighter.
		"bearings": [0.66, 0.33],
		"charge": {"rest": [0.5, 0.9, 1.4], "peak": 2.6},
		"boss": {
			"phases": [
				{"below": 1.0, "items": {"fields_beam": 1}, "name_key": "PHASE_FIELDS_FURROW"},
				{"below": 0.66, "items": {"fields_sheaf": 1}, "name_key": "PHASE_FIELDS_SHEAF"},
				{"below": 0.33, "items": {"fields_reaping": 1}, "name_key": "PHASE_FIELDS_REAPING"},
			],
			"health_per_player": 0.8,
			"health_per_difficulty": 2.15,
			"health_difficulty_power": 1.3,
			# What it goes on with after an attack (BossMind).
			"chains": {
				"fields_furrow": ["fields_sweep", "fields_seed"],
				"fields_seed": ["fields_furrow", "fields_march"],
				"fields_rows": ["fields_furrow", "fields_seed"],
				"fields_sweep": ["fields_rows"],
			},
			"arrival": "fields_arrival",
			"call": "fields_sower_call",
			"roar": "fields_sower_roar",
			"music": "boss",
			"line_key": "ENEMY_FIELDS_SOWER_LINE",
			"director_rate": 0.25,
			"finale": "evacuation",
			# Its own planet only: a boss that names none may come to any planet without one, the first included.
			"planets": ["barren_fields"],
		},
	})


## It only walks up to its target: every blow of its is one of the attacks above, shown before it lands.
static func _walk(turn: EnemyTurn) -> bool:
	turn.facing = turn.to_target()
	if turn.distance > turn.world.enemies.attack_range_of(turn.enemy):
		turn.direction = turn.way()
	return true


## A strip per angle of `values.angles` (radians off the way it faces), from just in front of it outwards. `values` are
## already as large as the Sower (_aim_furrows).
static func _furrows(telegraph: Dictionary) -> Array:
	var half := float(telegraph.values.width) * 0.5
	var near := FURROW_FROM * float(telegraph.size)
	var far := float(telegraph.values.length)
	var out: Array = []
	for angle: float in telegraph.values.get("angles", [0.0]):
		var polygon := PackedVector2Array()
		for p: Vector2 in [Vector2(-half, near), Vector2(half, near), Vector2(half, far), Vector2(-half, far)]:
			polygon.append(Vector2(p.x * cos(angle) + p.y * sin(angle), -p.x * sin(angle) + p.y * cos(angle)))
		out.append(polygon)
	return out


static func _aim_furrows(_world: World, t: Dictionary) -> void:
	t.values.length = float(t.values.length) * float(t.size)
	t.values.width = float(t.values.width) * float(t.size)


## The row it will walk: empty once it has set off (_on_strike), for the share hurts, not the ground.
static func _row(telegraph: Dictionary) -> Array:
	if telegraph.values.get("walked", false):
		return []
	var half := float(telegraph.values.width) * 0.5
	var far := float(telegraph.values.length)
	return [PackedVector2Array([Vector2(-half, 0.0), Vector2(half, 0.0), Vector2(half, far), Vector2(-half, far)])]


## The row ends where the ground does: at the edge of the level, or at a step it cannot take.
static func _aim_march(world: World, t: Dictionary) -> void:
	var size := float(t.size)
	var from: Vector3 = t.points[0]
	var way := PlayerMotor.aim_dir(float(t.yaw), 0.0)
	var most := float(t.values.length) * size
	var long := 0.0
	var height := from.y
	while long < most:
		var p := from + way * (long + 1.0)
		var inside := world.level.clamp_inside(p)
		var next := world.level.height_at(p.x, p.z)
		if Vector2(inside.x - p.x, inside.z - p.z).length() > 0.1 or absf(next - height) > 1.2:
			break
		height = next
		long += 1.0
	t.values.length = maxf(long, 4.0)
	t.values.width = float(t.values.width) * size
	t.values.gone = 0.0
	t.values.met = []
	# The share reaches this far past where it stops.
	t.active = maxf(long - SHARE_AHEAD * size, 1.0) / (MARCH_SPEED * size) + 0.1


func _on_strike(ctx: Dictionary) -> void:
	if ctx.attack == "fields_march":
		ctx.telegraph.values.walked = true
	elif ctx.attack == "fields_seed" and ctx.enemy >= 0:
		_sow(ctx.world, ctx.enemy)


## A volley leaves the hand: as many seeds as there are to throw at, of which only every so many-th will come up, so that
## the clumps stay few and fall round everyone.
func _sow(world: World, enemy: int) -> void:
	var seeds := 0
	for shots: int in Content.enemy_attacks["fields_seed"].salvos:
		seeds += shots
	seeds *= world.enemies.sides.aimed(enemy, world.alive_player_targets()).size()
	_volleys[enemy] = {"step": maxi(ceili(float(seeds) / SPROUTS_MOST), 1), "fell": 0, "up": 0}


## One tick of the march: it goes on along its row, and whoever the share meets is thrown out of the way, once.
func _march(world: World, t: Dictionary, enemy: int, dt: float) -> bool:
	var e := world.enemies
	if enemy < 0:
		return false
	var size := float(t.size)
	var from: Vector3 = t.points[0]
	var way := PlayerMotor.aim_dir(float(t.yaw), 0.0)
	var last := maxf(float(t.values.length) - SHARE_AHEAD * size, 1.0)
	var before := float(t.values.gone)
	var gone := minf(before + MARCH_SPEED * size * dt, last)
	t.values.gone = gone
	var at := from + way * gone
	at.y = world.level.height_at(at.x, at.z)
	e.pos[enemy] = at
	e.vel[enemy] = Vector3.ZERO
	e.yaw[enemy] = float(t.yaw)
	e.wake(enemy)
	_cut(world, t, enemy, at, way, size)
	# Dust and the sound of the earth giving, every few metres.
	if int(gone / 3.0) != int(before / 3.0):
		var share := at + way * SHARE_AHEAD * size
		share.y = world.level.height_at(share.x, share.z)
		world.push_event(["vfx", "fields_march_dust", share, {"radius": float(t.values.width) * 0.5}])
		world.push_event(["bosssfx", "fields_sower_tear", share])
	return gone < last


func _cut(world: World, t: Dictionary, enemy: int, at: Vector3, way: Vector3, size: float) -> void:
	var def: EnemyAttackDef = Content.enemy_attacks["fields_march"]
	var sides := world.enemies.sides
	var half := float(t.values.width) * 0.5
	for target: Array in sides.victims(enemy, world.alive_player_targets()):
		if target[0] in t.values.met:
			continue
		var feet: Vector3 = target[1]
		var rel := feet - at
		var ahead := rel.x * way.x + rel.z * way.z
		var across := rel.x * -way.z + rel.z * way.x
		if absf(across) > half + sides.width_of(target[0]) or ahead < -1.0 or ahead > (SHARE_AHEAD + 0.6) * size:
			continue
		# Only what stands in the row that was drawn: the share reaches past its end where the walk was cut short.
		var along := (feet - (t.points[0] as Vector3)).dot(way)
		if along > float(t.values.length):
			continue
		if feet.y - world.level.height_at(feet.x, feet.z) > 3.0:
			continue
		t.values.met.append(target[0])
		# Out of the row, to the side they were nearer.
		var side := Vector3(-way.z, 0.0, way.x) * (1.0 if across >= 0.0 else -1.0)
		var push := (side + way * 0.4).normalized() * def.knock + Vector3(0.0, def.knock_up, 0.0)
		var hit := Combat.deal(world, {"kind": "enemy", "id": enemy}, sides.body(target[0]), def.damage, def.damage_type,
			1.0, {"enemy_attack": def.id, "knock": push})
		var p: Player = world.players.get(target[0])
		if p and not hit.is_empty() and not hit.cancel and not hit.evaded and not hit.killed:
			p.knock(hit.tags.get("knock", Vector3.ZERO))


## A seed of its that fell on the ground comes up a moment later, where it fell.
func _seed_fell(ctx: Dictionary) -> void:
	if ctx.projectile != "fields_seed" or ctx.reason == "lost":
		return
	var world: World = ctx.world
	var owner: Dictionary = ctx.owner
	if owner.get("kind", "") != "enemy" or not world.ref_alive(owner):
		return
	var at: Vector3 = ctx.position
	var ground := world.level.height_at(at.x, at.z)
	if at.y - ground > 1.5:
		return  # it struck someone in the air
	var volley: Dictionary = _volleys.get(owner.id, {})
	if not volley.is_empty():
		volley.fell += 1
		if (volley.fell - 1) % int(volley.step) != 0 or volley.up >= SPROUTS_MOST:
			return
		volley.up += 1
	world.enemy_attacks.cast(Content.enemy_attacks["fields_sprout"], -1, Vector3(at.x, ground, at.z),
		world.enemies.scale_of(owner.id))
