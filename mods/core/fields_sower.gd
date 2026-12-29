extends RefCounted
## The boss of the Barren Fields (planet `barren_fields`), the Last Sower (Последний сеятель): what came up out of the
## third sowing, a starved giant of dry stalks bent double over the beam of a plough. Its field is its weapon.
## Registered by fields_fauna.gd; its looks are fields_sower_fx.gd, its model tools/blender/fields_sower.py. Which planet
## ends with it is for the planet to say. The design and its numbers: docs/bosses/fields_sower.md.
##
## No phases: the beam swept low (jump it); the share turned underfoot (get away from its legs); three furrows torn
## towards its prey, which drag home whoever they catch and stay open, slowing; seed flung high, which reaches whoever
## flies and comes up as stalks that stay where it fell into an open furrow; and the reaping: it walks a long furrow,
## every standing stalk is mown and flings its chaff round it, and the more there were, the wider and heavier the last
## cut. It is slow only while somebody watches it: turned away from, it comes on fast.

const SowerFx := preload("fields_sower_fx.gd")

const ID := "fields_sower"
## The stalk that stays: an entity, broken by the heroes' blows, and nobody walks through it.
const STALK := "fields_stalk"
## The furrows: how long and wide, metres, and where they start from its middle, for one of its ordinary size. Three of
## them, this far apart, radians.
const FURROW_LENGTH := 22.0
const FURROW_WIDTH := 2.6
const FURROW_FROM := 1.5
const FAN := 0.5
## A furrow stays open this long, seconds, and whoever wades it is slowed; this high over it is over it.
const OPEN_TIME := 20.0
const WADING := 0.6
## The march: how far it walks at most, how wide its row is, how fast it goes and how far ahead of its middle the share
## cuts, all for one of its ordinary size.
const MARCH_LENGTH := 18.0
const MARCH_WIDTH := 4.8
const MARCH_SPEED := 4.9
const SHARE_AHEAD := 3.4
## Where its seed leaves its hand, metres from its feet (tools/blender/fields_sower_anim.py, the "seed" socket).
const MUZZLE := Vector3(1.73, 8.05, -3.16)
## The most clumps of stalks that come up and sink again of one volley, however many it was thrown at.
const SPROUTS_MOST := 18
## Seeds it sows into its open furrows with a volley: so many, one more for each further hero, and no more than this.
const SOWN := 4
const SOWN_MOST := 8
## Stalks: how many may stand at once, how far apart at least (so that a hero always gets between two), how long one
## stands, seconds, and its health as a share of the Sower's.
const STALKS_MOST := 10
const STALK_APART := 2.8
const STALK_LIFE := 30.0
const STALK_HEALTH := 0.012
## The reaping: the chaff of each mown stalk strikes this long after the one before, the nearest first.
const RIPPLE := 0.15
## One reaping's chaff reaches a hero this many times at most, however thick the stalks stood round them: nothing in
## the game gives a moment's grace after a blow.
const CHAFF_BLOWS_MOST := 2
## The last cut: how far it reaches and how hard it hits with nothing reaped, and what every mown stalk adds. Metres for
## one of its ordinary size; damage without the boss's own.
const HARVEST_RADIUS := 7.0
const HARVEST_PER := 1.2
const HARVEST_RADIUS_MOST := 17.0
const HARVEST_DAMAGE := 14.0
const HARVEST_DAMAGE_PER := 2.5
const HARVEST_DAMAGE_MOST := 32.0
## Unwatched: whoever it goes for is farther than this and looks this far away from it (cosine), for this long; then it
## moves this much faster, percent.
const UNWATCHED_FAR := 10.0
const UNWATCHED_LOOK := 0.25
const UNWATCHED_AFTER := 0.5
const UNWATCHED_SPEED := 170.0

var api: ModApi
## Slot of a caster -> its volley of seed under way: every how many-th seed to fall comes up ("step"), how many have
## fallen ("fell") and how many came up ("up").
var _volleys: Dictionary = {}
## Server: the furrows that are open, and the stalks that are coming up, each with whose they are.
var _furrows: Array[Dictionary] = []
var _rising: Array[Dictionary] = []
## Server: slot -> how many stalks the reaping under way has mown.
var _reaped: Dictionary = {}
## Server: whom the reaping's chaff has reached ("player 1") -> how many times.
var _chaffed: Dictionary = {}
## Server: handed to the telegraph that is about to be shown (the furrow that opens, the stalk about to be mown).
var _opening: Dictionary = {}
var _mowing := -1


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	_sounds()
	SowerFx.register(api)
	_shapes()
	_attacks()
	_stalk()
	_items()
	_sower()
	api.effect({"id": "fields_mired", "color": Color(0.36, 0.24, 0.12), "priority": 3, "duration": 0.45, "tint": 0.0,
		"move_speed_pct": -35.0})
	api.on("enemy.telegraph", _on_telegraph)
	api.on("enemy.strike", _on_strike)
	api.on("projectile.end", _seed_fell)
	api.on("damage.before", _on_blow)
	api.on("boss.choose", _on_choose)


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
	api.attack_shape({"id": "fields_furrow", "outline": _strips, "aim": _aim_furrows, "drape": true})
	api.attack_shape({"id": "fields_open", "outline": _no_ground, "aim": _aim_open, "hold": _wade})
	api.attack_shape({"id": "fields_march", "outline": _row, "aim": _aim_march, "hold": _march, "drape": true})
	api.attack_shape({"id": "fields_harvest", "outline": _ring, "aim": _aim_harvest, "drape": true})


## Windups and recoveries are those of its clips (tools/blender/fields_sower_anim.py), or those clips run faster.
func _attacks() -> void:
	api.projectile({"id": "fields_seed", "speed": 27.0, "gravity": 9.0, "radius": 0.3, "life": 5.0, "splash_radius": 1.5,
		"color": Color(0.33, 0.19, 0.09), "shape": "rock", "glow": 0.0, "hit_sound": "fields_sower_tear",
		"view": SowerFx.grain, "view_limit": 48})
	var attack := func(d: Dictionary) -> void:
		d.merge({"warn_sound": "fields_sower_warn", "hit_sound": "boss_slam", "mark": "", "shove": true,
			"warn_view": SowerFx.gather})
		api.enemy_attack(d)
	# It comes up out of the furrows, unbends, and for once stands tall.
	attack.call({"id": "fields_arrival", "anim": "arrival", "shape": "circle", "radius": 9.0, "damage": 22.0,
		"windup": 3.6, "recover": 1.2, "knock": 13.0, "knock_up": 8.0, "warn_sound": "fields_sower_call", "mark": "crater",
		"strike_view": SowerFx.arrival})
	# Pressure. The beam, low over everything in front of it: jumped over. It comes on as it swings.
	attack.call({"id": "fields_sweep", "anim": "sweep", "shape": "cone", "reach": 8.0, "angle": 80.0, "height": 1.2,
		"damage": 28.0, "windup": 1.4, "recover": 0.8, "cooldown": 5.0, "max_range": 8.5, "knock": 14.0,
		"knock_up": 6.0, "moves": 0.35, "hit_sound": "fields_sower_sweep", "strike_view": SowerFx.sweep})
	# For whoever hugs its legs or gets behind it: the share wrenched round in the earth under itself. Not jumped: left.
	attack.call({"id": "fields_tread", "anim": "rows", "shape": "circle", "radius": 4.6, "damage": 25.0, "windup": 1.1,
		"recover": 1.8, "cooldown": 9.0, "max_range": 5.0, "knock": 17.0, "knock_up": 7.0,
		"hit_sound": "fields_sower_tear", "strike_view": SowerFx.tread})
	# Ground and distance: three furrows run out, and the share comes back with whoever it caught.
	attack.call({"id": "fields_furrow", "anim": "furrow", "shape": "fields_furrow", "damage": 30.0, "windup": 1.5,
		"recover": 1.5, "cooldown": 8.0, "min_range": 6.0, "max_range": 22.0, "reach_up": 2.5, "knock": -16.0,
		"knock_up": 6.0, "shove": false, "hit_sound": "fields_sower_tear", "strike_view": SowerFx.furrow,
		"values": {"length": FURROW_LENGTH, "width": FURROW_WIDTH, "angles": [-FAN, 0.0, FAN]}})
	# What a furrow leaves behind it: torn ground that slows. Nobody's blow, and no blow at all.
	attack.call({"id": "fields_open", "shape": "fields_open", "damage": 0.0, "windup": 0.05, "duration": OPEN_TIME,
		"recover": 0.0, "warn_sound": "", "hit_sound": "", "shove": false, "warn_view": SowerFx.open_ground})
	# The air: seed out of its own ribs, flung high at all, and into the furrows. It walks on as it throws.
	attack.call({"id": "fields_seed", "anim": "seed", "shape": "volley", "projectile": "fields_seed",
		"salvos": [3, 3, 3], "duration": 1.0, "spread": 9.0, "muzzle": MUZZLE, "damage": 10.0, "windup": 1.3,
		"recover": 0.7, "cooldown": 9.0, "min_range": 7.0, "max_range": 70.0, "knock": 6.0, "knock_up": 3.0,
		"moves": 0.5, "shove": false, "hit_sound": "fields_sower_seed"})
	# What it sowed, where it fell on whole ground: up and down again. Nobody's blow: the field's.
	attack.call({"id": "fields_sprout", "shape": "circle", "radius": 1.5, "damage": 3.0, "windup": 1.2,
		"recover": 0.0, "knock": 2.0, "knock_up": 9.0, "warn_sound": "", "hit_sound": "fields_sower_sprout",
		"shove": false, "warn_view": Callable(), "strike_view": SowerFx.sprout})
	# ... and in an open furrow: what comes up there stays.
	attack.call({"id": "fields_take_root", "shape": "circle", "radius": 1.2, "damage": 3.0, "windup": 1.2,
		"recover": 0.0, "knock": 2.0, "knock_up": 9.0, "warn_sound": "", "hit_sound": "fields_sower_sprout",
		"shove": false, "warn_view": Callable(), "strike_view": SowerFx.sprout})
	# The signature: the long creak, the share set to the ground, and then it is not slow. Nobody is hurt as it starts
	# off: the share is. It may be begun at one who flies, for the chaff of its stalks reaches them.
	attack.call({"id": "fields_march", "anim": "march", "shape": "fields_march", "damage": 32.0, "windup": 3.0,
		"recover": 1.0, "cooldown": 30.0, "duration": 8.0, "max_range": 40.0, "knock": 13.0, "knock_up": 8.0,
		"shove": false, "air": true, "warn_sound": "fields_sower_call", "hit_sound": "fields_sower_tear",
		"values": {"length": MARCH_LENGTH, "width": MARCH_WIDTH}})
	# A stalk as it is mown: its chaff, high enough for whoever flies over it. Nobody's, so the boss's 30% is in it.
	attack.call({"id": "fields_chaff", "shape": "circle", "radius": 4.0, "damage": 18.0, "windup": 3.2,
		"recover": 0.0, "knock": 8.0, "knock_up": 7.0, "reach_up": 16.0, "shove": false, "warn_sound": "",
		"hit_sound": "fields_sower_sprout", "warn_view": SowerFx.rustle, "strike_view": SowerFx.chaff})
	# The last cut of the reaping, all round it and low: jumped over. It stands open after.
	attack.call({"id": "fields_harvest", "anim": "harvest", "shape": "fields_harvest", "damage": HARVEST_DAMAGE,
		"windup": 1.4, "recover": 3.0, "height": 1.2, "knock": 12.0, "knock_up": 7.0, "hit_sound": "fields_sower_sweep",
		"strike_view": SowerFx.harvest})


func _stalk() -> void:
	api.entity({"id": STALK, "radius": 0.6, "height": 3.2, "health": 100.0, "side": "", "solid": true,
		"lifetime": STALK_LIFE, "color": SowerFx.STRAW, "view": SowerFx.stalk, "tick": _stalk_tick,
		"on_death": _stalk_broken})


func _items() -> void:
	api.item({"id": "fields_beam", "rarity": "yellow", "hidden": true,
		"enemy_attacks": ["fields_sweep", "fields_tread", "fields_furrow", "fields_seed", "fields_march"]})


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
			"phases": [{"below": 1.0, "items": {"fields_beam": 1}}],
			"health_per_player": 0.8,
			"health_per_difficulty": 2.15,
			"health_difficulty_power": 1.3,
			# What it goes on with after an attack: furrows are sown, a sown field is reaped, the dragged are swept.
			"chains": {
				"fields_furrow": ["fields_seed", "fields_sweep"],
				"fields_seed": ["fields_furrow", "fields_march"],
				"fields_sweep": ["fields_tread", "fields_furrow"],
				"fields_tread": ["fields_seed", "fields_furrow"],
			},
			"nature": {
				"against": {
					"ruda": {"fields_seed": 1.4},
					"hex": {"fields_furrow": 1.3},
					"navij": {"fields_furrow": 1.2},
					"toll": {"fields_tread": 1.25},
				},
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


# --- How it goes and what it picks ------------------------------------------------------------------------------------

## It only walks up to its target: every blow of its is one of the attacks above, shown before it lands. Slow while it is
## watched; turned away from, it is suddenly not.
func _walk(turn: EnemyTurn) -> bool:
	turn.facing = turn.to_target()
	var world := turn.world
	if turn.distance > world.enemies.attack_range_of(turn.enemy):
		turn.direction = turn.way()
	var p: Player = world.players.get(turn.target) if turn.target > 0 else null
	var unwatched := false
	if p != null and turn.distance > UNWATCHED_FAR:
		var to := world.enemies.pos[turn.enemy] - p.position
		var look := PlayerMotor.aim_dir(p.yaw, 0.0)
		unwatched = Vector2(to.x, to.z).normalized().dot(Vector2(look.x, look.z).normalized()) < UNWATCHED_LOOK
	var since: float = turn.memory.get("unwatched", 0.0) + turn.delta if unwatched else 0.0
	turn.memory["unwatched"] = since
	var fast := since >= UNWATCHED_AFTER
	if fast != turn.memory.get("fast", false):
		turn.memory["fast"] = fast
		world.set_modifier({"kind": "enemy", "id": turn.enemy}, "fields_unwatched",
			{"move_speed_pct": UNWATCHED_SPEED} if fast else {})
		if fast and world.run_time >= float(turn.memory.get("creaked", 0.0)):
			turn.memory["creaked"] = world.run_time + 5.0
			var at: Vector3 = world.enemies.pos[turn.enemy]
			world.push_event(["bosssfx", "fields_sower_warn", at])
			world.push_event(["vfx", "fields_march_dust", at, {"radius": 4.0}])
	return true


## What the common head is weighing, moved by what the field and the hero are doing.
func _on_choose(ctx: Dictionary) -> void:
	if ctx.def_id != ID:
		return
	var world: World = ctx.world
	var slot: int = ctx.enemy
	var e := world.enemies
	var at := e.pos[slot]
	var standing := _stalks_of(world, slot).size()
	for id: String in ctx.scores:
		var p: Player = world.players.get(int(ctx.targets.get(id, 0)))
		if p == null:
			continue
		var to := p.position - at
		to.y = 0.0
		var near := to.length() < 7.0
		# Under its legs or at its back, where the beam does not go.
		var behind := near and PlayerMotor.aim_dir(e.yaw[slot], 0.0).dot(to.normalized()) < 0.0
		# Running round it.
		var across := Vector2(p.velocity.x, p.velocity.z).dot(Vector2(-to.z, to.x).normalized())
		var circles := absf(across) > 4.0
		var hidden := _hidden(world, slot, p)
		var spent := _spent(p)
		var worth := 1.0
		match id:
			"fields_sweep":
				worth = (0.7 if hidden or circles else 1.0) * (1.2 if near else 1.0)
			"fields_tread":
				worth = (1.5 if near else 1.0) * (1.6 if behind else 1.0)
			"fields_furrow":
				worth = (1.4 if hidden else 1.0) * (1.3 if circles else 1.0) * (1.25 if spent else 1.0)
			"fields_seed":
				worth = (1.4 if hidden else 1.0) * (1.3 if _open_of(world, slot) else 1.0)
			"fields_march":
				# Nothing to reap, little use; a full field, and it cannot wait. One in the air only the chaff reaches.
				worth = 0.35 + 0.3 * mini(standing, 6) + (0.25 if spent else 0.0)
				if standing == 0 and p.position.y - world.level.height_at(p.position.x, p.position.z) > 3.0:
					worth = 0.1
		ctx.scores[id] = float(ctx.scores[id]) * worth


## Whether something stands between its face and them.
func _hidden(world: World, slot: int, p: Player) -> bool:
	var from := world.enemies.center_of(slot) + Vector3(0.0, world.enemies.height_of(slot) * 0.25, 0.0)
	var query := PhysicsRayQueryParameters3D.create(from, p.position + Vector3(0.0, 1.0, 0.0), 1)
	return not world.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


## Whether they have just used something up: an ability with no charge left and a while to wait.
static func _spent(p: Player) -> bool:
	return p.ability_state.values().any(func(state: Array) -> bool:
		return state.size() > 1 and int(state[0]) == 0 and float(state[1]) > 3.0)


# --- Shapes -----------------------------------------------------------------------------------------------------------

## A strip per angle of `values.angles` (radians off the way it faces), from just in front of it outwards. `values` are
## already as large as the Sower (_aim_furrows).
static func _strips(telegraph: Dictionary) -> Array:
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


static func _no_ground(_telegraph: Dictionary) -> Array:
	return []


static func _aim_furrows(_world: World, t: Dictionary) -> void:
	t.values.length = float(t.values.length) * float(t.size)
	t.values.width = float(t.values.width) * float(t.size)


## The open furrows lie where the ones just torn do.
func _aim_open(_world: World, t: Dictionary) -> void:
	if _opening.is_empty():
		return
	t.yaw = _opening.yaw
	t.size = _opening.size
	t.values = _opening.values.duplicate(true)
	t.values.wait = 0.0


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


static func _ring(telegraph: Dictionary) -> Array:
	var radius := float(telegraph.values.get("radius", telegraph.radius))
	var out := PackedVector2Array()
	for i in 32:
		out.append(Vector2.from_angle(TAU * i / 32.0) * radius)
	return [out]


func _aim_harvest(_world: World, t: Dictionary) -> void:
	var reaped: int = _reaped.get(int(t.enemy), 0)
	t.values.reaped = reaped
	t.values.radius = minf(HARVEST_RADIUS + HARVEST_PER * reaped, HARVEST_RADIUS_MOST) * float(t.size)


## What the last cut hits with for what was mown, as a share of its attack's damage.
static func harvest_share(reaped: int) -> float:
	return minf(HARVEST_DAMAGE + HARVEST_DAMAGE_PER * reaped, HARVEST_DAMAGE_MOST) / HARVEST_DAMAGE


func _on_blow(ctx: Dictionary) -> void:
	var attack := str(ctx.tags.get("enemy_attack", ""))
	if ctx.attacker.kind == "enemy" and attack == "fields_harvest":
		ctx.amount *= harvest_share(_reaped.get(int(ctx.attacker.id), 0))
	elif attack == "fields_chaff":
		var who := "%s %d" % [ctx.target.kind, int(ctx.target.id)]
		_chaffed[who] = int(_chaffed.get(who, 0)) + 1
		if _chaffed[who] > CHAFF_BLOWS_MOST:
			ctx.cancel = true


# --- What happens as its blows are shown and land ---------------------------------------------------------------------

func _on_telegraph(ctx: Dictionary) -> void:
	if ctx.attack == "fields_march" and ctx.enemy >= 0:
		_mow(ctx.world, ctx.enemy, ctx.telegraph)
	elif ctx.attack == "fields_chaff" and _mowing >= 0:
		var t: Dictionary = ctx.telegraph
		var stalk: Dictionary = ctx.world.entities.info(_mowing)
		if stalk.is_empty():
			ctx.cancel = true
			return
		t.windup = float(t.windup) + float(stalk.memory.get("order", 0)) * RIPPLE
		t.values.stalk = _mowing
		t.values.owner = stalk.memory.owner
		t.values.gen = stalk.memory.gen
		stalk.memory["chaff"] = t.id


func _on_strike(ctx: Dictionary) -> void:
	var world: World = ctx.world
	var t: Dictionary = ctx.telegraph
	match ctx.attack:
		"fields_march":
			t.values.walked = true
		"fields_furrow":
			if ctx.enemy >= 0:
				_open(world, ctx.enemy, t)
		"fields_seed":
			if ctx.enemy >= 0:
				_sow(world, ctx.enemy, t)
		"fields_take_root":
			_root(world, t)
		"fields_chaff":
			var id := int(t.values.get("stalk", -1))
			if id < 0:
				return  # not of a stalk: a test's
			if world.entities.info(id).is_empty():
				ctx.cancel = true
				return
			world.entities.remove(id, "reaped")
			var slot: int = t.values.owner
			_reaped[slot] = int(_reaped.get(slot, 0)) + 1


static func _there(world: World, slot: int, gen: int) -> bool:
	return slot >= 0 and world.enemies.alive[slot] == 1 and world.enemies.gen[slot] == gen


# --- The furrows that stay open ---------------------------------------------------------------------------------------

func _open(world: World, slot: int, t: Dictionary) -> void:
	var values: Dictionary = (t.values as Dictionary).duplicate(true)
	values.owner = slot
	values.gen = int(world.enemies.gen[slot])
	_opening = {"yaw": t.yaw, "size": t.size, "values": values}
	world.enemy_attacks.cast(Content.enemy_attacks["fields_open"], -1, t.points[0])
	_opening = {}
	_furrows.append({"from": t.points[0], "yaw": float(t.yaw), "angles": values.angles, "near": FURROW_FROM * float(t.size),
		"far": float(values.length), "width": float(values.width), "until": world.run_time + OPEN_TIME,
		"owner": slot, "gen": values.gen})


## The open furrows of the Sower in `slot`; what has closed, or whose Sower is gone, is forgotten.
func _open_of(world: World, slot: int) -> bool:
	_prune(world)
	return _furrows.any(func(f: Dictionary) -> bool: return f.owner == slot)


func _prune(world: World) -> void:
	_furrows.assign(_furrows.filter(func(f: Dictionary) -> bool:
		return f.until > world.run_time and f.until <= world.run_time + OPEN_TIME and _there(world, f.owner, f.gen)))
	_rising.assign(_rising.filter(func(r: Dictionary) -> bool:
		return r.until > world.run_time and r.until <= world.run_time + 3.0 and _there(world, r.owner, r.gen)))


## Whether `at` lies in this open furrow.
static func _in_furrow(f: Dictionary, at: Vector3) -> bool:
	var rel: Vector3 = at - (f.from as Vector3)
	for angle: float in f.angles:
		var way := PlayerMotor.aim_dir(float(f.yaw) - angle, 0.0)
		var along := rel.x * way.x + rel.z * way.z
		if along >= float(f.near) and along <= float(f.far) and absf(rel.x * way.z - rel.z * way.x) <= float(f.width) * 0.5:
			return true
	return false


## One tick of an open furrow: whoever wades it is slowed, while its Sower stands.
func _wade(world: World, t: Dictionary, _enemy: int, dt: float) -> bool:
	if not _there(world, int(t.values.get("owner", -1)), int(t.values.get("gen", -1))):
		return false
	t.values.wait = float(t.values.wait) - dt
	if t.values.wait > 0.0:
		return true
	t.values.wait = 0.2
	var f := {"from": t.points[0], "yaw": t.yaw, "angles": t.values.angles, "near": FURROW_FROM * float(t.size),
		"far": t.values.length, "width": t.values.width}
	for target: Array in world.alive_player_targets():
		var feet: Vector3 = target[1]
		if target[0] > 0 and feet.y - world.level.height_at(feet.x, feet.z) <= WADING and _in_furrow(f, feet):
			Effects.apply(world, {"kind": "none", "id": 0}, {"kind": "player", "id": target[0]}, "fields_mired")
	return true


# --- The sowing and the stalks ----------------------------------------------------------------------------------------

## A volley leaves the hand: as many seeds as there are to throw at, of which only every so many-th will come up, so that
## the clumps stay few and fall round everyone. And a handful more into its own furrows.
func _sow(world: World, enemy: int, t: Dictionary) -> void:
	var seeds := 0
	for shots: int in Content.enemy_attacks["fields_seed"].salvos:
		seeds += shots
	seeds *= world.enemies.sides.aimed(enemy, world.alive_player_targets()).size()
	_volleys[enemy] = {"step": maxi(ceili(float(seeds) / SPROUTS_MOST), 1), "fell": 0, "up": 0}
	_sow_furrows(world, enemy, t.muzzle)


func _sow_furrows(world: World, enemy: int, muzzle: Vector3) -> void:
	_prune(world)
	var own := _furrows.filter(func(f: Dictionary) -> bool: return f.owner == enemy)
	if own.is_empty():
		return
	var count := mini(SOWN + world.alive_player_targets().size() - 1, SOWN_MOST)
	var def: EnemyAttackDef = Content.enemy_attacks["fields_seed"]
	var gravity: float = Content.projectiles["fields_seed"].gravity * Dials.of("gravity")
	var spots: Array[Vector3] = []
	for attempt in count * 6:
		if spots.size() >= count:
			break
		# The newest furrows first, then any.
		var f: Dictionary = own[own.size() - 1] if attempt < count * 3 else own[world.rng.randi() % own.size()]
		var way := PlayerMotor.aim_dir(float(f.yaw) - float(f.angles[world.rng.randi() % f.angles.size()]), 0.0)
		var at: Vector3 = (f.from as Vector3) + way * world.rng.randf_range(float(f.near) + 2.0, float(f.far) - 1.0)
		at.y = world.level.height_at(at.x, at.z)
		if world.level.distance_outside(at) > 0.0 \
				or spots.any(func(other: Vector3) -> bool: return at.distance_to(other) < STALK_APART):
			continue
		spots.append(at)
	for at: Vector3 in spots:
		var seconds := clampf(muzzle.distance_to(at) / 16.0, 1.1, 2.2)
		var velocity := (at - muzzle) / seconds + Vector3(0.0, 0.5 * gravity * seconds, 0.0)
		world.projectiles.spawn("fields_seed", {"kind": "enemy", "id": enemy}, muzzle, velocity, def.damage,
			{"knock": Vector2(def.knock, def.knock_up), "tags": {"enemy_attack": def.id}, "sown": true})


## A seed of its that fell on the ground comes up a moment later, where it fell: to stay if it fell into an open furrow.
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
	at.y = ground
	_prune(world)
	if _furrows.any(func(f: Dictionary) -> bool: return f.owner == owner.id and _in_furrow(f, at)) \
			and _room_for_stalk(world, owner.id, at):
		_rising.append({"at": at, "owner": owner.id, "gen": int(world.enemies.gen[owner.id]),
			"until": world.run_time + 3.0})
		world.enemy_attacks.cast(Content.enemy_attacks["fields_take_root"], -1, at)
		return
	if ctx.data.get("sown", false):
		return
	var volley: Dictionary = _volleys.get(owner.id, {})
	if not volley.is_empty():
		volley.fell += 1
		if (volley.fell - 1) % int(volley.step) != 0 or volley.up >= SPROUTS_MOST:
			return
		volley.up += 1
	world.enemy_attacks.cast(Content.enemy_attacks["fields_sprout"], -1, at, world.enemies.scale_of(owner.id))


func _room_for_stalk(world: World, slot: int, at: Vector3) -> bool:
	var e := world.enemies
	var taken: Array[Vector3] = []
	for r: Dictionary in _rising:
		if r.owner == slot:
			taken.append(r.at)
	for id: int in _stalks_of(world, slot):
		taken.append(world.entities.info(id).position)
	if taken.size() >= STALKS_MOST:
		return false
	if Vector2(at.x - e.pos[slot].x, at.z - e.pos[slot].z).length() < e.radius_of(slot) + 1.0:
		return false
	return not taken.any(func(other: Vector3) -> bool: return at.distance_to(other) < STALK_APART)


## The ids of the stalks of the Sower in `slot` that stand.
static func _stalks_of(world: World, slot: int) -> Array[int]:
	var out: Array[int] = []
	for e: Dictionary in world.entities.list.values():
		if e.def == STALK and e.memory.get("owner", -1) == slot and e.memory.get("gen", -1) == world.enemies.gen[slot]:
			out.append(e.id)
	return out


## The moment a stalk that stays is up.
func _root(world: World, t: Dictionary) -> void:
	var at: Vector3 = t.points[0]
	for i in range(_rising.size() - 1, -1, -1):
		var r: Dictionary = _rising[i]
		if (r.at as Vector3).distance_to(at) > 0.5:
			continue
		_rising.remove_at(i)
		if _there(world, r.owner, r.gen):
			plant(world, r.owner, at)
		return


## A stalk of the Sower in `slot` standing at `at`; its id, -1 if none could be.
func plant(world: World, slot: int, at: Vector3) -> int:
	var id := world.entities.spawn(STALK, at, {"health": world.enemies.max_hp[slot] * STALK_HEALTH,
		"yaw": world.rng.randf() * TAU})
	if id >= 0:
		var memory: Dictionary = world.entities.info(id).memory
		memory["owner"] = slot
		memory["gen"] = int(world.enemies.gen[slot])
	return id


## A stalk stands no longer than its Sower.
func _stalk_tick(world: World, stalk: Dictionary, _delta: float) -> void:
	if not _there(world, int(stalk.memory.get("owner", -1)), int(stalk.memory.get("gen", -1))):
		_call_off(world, stalk)
		world.push_event(["vfx", "fields_reaped", stalk.position, {}])
		world.entities.remove(stalk.id)


func _stalk_broken(world: World, stalk: Dictionary, _attacker: Dictionary) -> void:
	_call_off(world, stalk)
	world.push_event(["vfx", "fields_reaped", stalk.position, {}])
	world.push_event(["bosssfx", "fields_sower_sprout", stalk.position])


## Its chaff will not fly after all.
static func _call_off(world: World, stalk: Dictionary) -> void:
	if stalk.memory.has("chaff"):
		world.enemy_attacks.end_casts_of(-1, int(stalk.memory.chaff))
		stalk.memory.erase("chaff")


# --- The reaping ------------------------------------------------------------------------------------------------------

## The march has been shown: every stalk that stands shows where its chaff will fly, the nearest of them first.
func _mow(world: World, slot: int, t: Dictionary) -> void:
	_reaped[slot] = 0
	_chaffed.clear()
	var from: Vector3 = t.points[0]
	var standing := _stalks_of(world, slot)
	standing.sort_custom(func(a: int, b: int) -> bool:
		return from.distance_squared_to(world.entities.info(a).position) \
			< from.distance_squared_to(world.entities.info(b).position))
	for i in standing.size():
		var stalk: Dictionary = world.entities.info(standing[i])
		stalk.memory["order"] = i
		# It does not wither under the blade it waits for.
		stalk.left = 0.0
		_mowing = stalk.id
		world.enemy_attacks.cast(Content.enemy_attacks["fields_chaff"], -1, stalk.position)
		_mowing = -1


## One tick of the march: it goes on along its row, and whoever the share meets is thrown out of the way, once. At the
## end of it comes the last cut.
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
	if gone < last:
		return true
	var gen := int(e.gen[enemy])
	# Once the march has let it go, so that the cut holds it again.
	world.after(0.05, func() -> void:
		if _there(world, enemy, gen):
			world.enemy_attacks.cast(Content.enemy_attacks["fields_harvest"], enemy, world.enemies.pos[enemy]))
	return false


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
