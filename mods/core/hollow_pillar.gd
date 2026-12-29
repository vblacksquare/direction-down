extends RefCounted
## The boss of the Hollow, the Pillar (Столп): a hunched giant that has held the vault of its hall up on its back and one
## hand for longer than anyone remembers. Its attacks, the items that carry them, the enemy itself and the item it leaves
## behind. Registered like any mod's content, from hollow_fauna.gd; its visuals are hollow_pillar_fx.gd and its model
## tools/blender/hollow_pillar.py. The fight as a whole is written down in docs/bosses/hollow_pillar.md.
##
## One hand holds the ceiling: the other strikes a wave out of the floor and tears rock from its back, it shakes stones
## down that stay where they fall, bursts one that somebody hides behind, and draws the air of the hall into its mouth.
## Now and then it lets go. For some seconds it fights with both hands and the vault sinks, until somebody makes it take
## the vault up again (by hurting it enough, or with a stone on its back), or the vault comes down on all who are neither
## under it nor by a stone.

const PillarFx := preload("hollow_pillar_fx.gd")

const ID := "hollow_pillar"
## The yellow item every living player gets when it falls.
const DROP := "pillar_last_support"

## Its back, metres from its feet, where it tears its rock from (the socket "throw" of its model).
const THROW_FROM := Vector3(2.6, 7.5, -3.6)
## A stone of the ceiling: the circle it falls into, and the share of the Pillar's health it takes when it falls on it.
const STONE_RADIUS := 3.0
const OWN_HURT := 0.03
## What is left where one fell: a solid this big, for so many seconds, so many at once. One that falls on somebody
## (their feet nearer than STONE_ON) breaks over them.
const STONE_SIZE := Vector3(3.0, 2.3, 3.0)
const STONE_LIFE := 24.0
const MOST_STONES := 7
const STONE_ON := 1.9
## The mark of its solids.
const KEY := "pillar_stone"

## The vault sinks for so long; so much of its health (share) lost meanwhile makes it take the vault up again.
const SINKS := 10.0
const FORCE_SHARE := 0.04
## Its last seconds, when it reaches up to catch what is coming down.
const BRACES := 2.4
## No blow of the vault reaches whoever is this near under its back, or by a fallen stone, metres. Flyers too, no higher
## than UNDER_HIGH.
const UNDER := 9.0
const UNDER_HIGH := 14.0
const SHELTER := 4.6
## It does not let go before this many seconds of the fight.
const FIRST_LET_GO := 14.0
## Stones shed by the sinking vault: the first after so many seconds, then so often.
const CRUMB_FIRST := 1.4
const CRUMB_EVERY := 2.8
## The vault's blow and a crumb's. A cast in nobody's name has not the Pillar's 30%: these have it written in.
const CRUSH := 30.0 * 1.3
const CRUMB := 13.0 * 1.3

## A stone somebody hides behind is burst when a hero is no farther from it than this, and it no farther from the Pillar
## than BREAKS_AT. The shards fly on beyond it.
const BREAKS_NEAR := 8.0
const BREAKS_AT := 32.0

## What it can still do while the vault sinks, and what it does only then.
const BOTH_HANDS := ["pillar_smash", "pillar_hurl", "pillar_draw"]
const BREATHS := ["pillar_inhale", "pillar_draw"]
## A body no wider than this goes down its throat.
const SWALLOWS := 1.3
const CHOKE_HURT := 0.03
## The speed it has on both its hands.
const UNBURDENED := "pillar_unburdened"
## The stone the dropped item calls down: how high it comes from.
const DROP_HEIGHT := 12.0

var api: ModApi
## Server: what the cast about to be made is to be told (the aim of a shape takes it).
var _tell: Dictionary = {}


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	_sounds()
	_shapes()
	_attacks()
	_items()
	_pillar()
	api.effect({"id": UNBURDENED, "color": Color.WHITE, "tint": 0.0, "duration": 1.0, "buff": true,
		"move_speed_pct": 60.0})
	api.on("damage.after", _on_hit)
	api.on("boss.choose", _choose)
	api.on("enemy.strike", _striking)
	api.on("enemy.killed", _on_death)
	api.on("run.tick", _on_tick)
	api.on("solid.draw", PillarFx.draw_stone.bind(api.mod.dir))


## Sounds the game already has, under names and captions of their own.
func _sounds() -> void:
	var files := func(path: String, count: int) -> Array:
		var out: Array = []
		for i in count:
			out.append("sounds/%s_%02d.wav" % [path, i + 1])
		return out
	api.sound({"id": "pillar_call", "subtitle": "CAPTION_PILLAR_CALL", "files": files.call("boss/treant_rumble", 2),
		"volume_db": 2.0, "pitch_random": 0.02, "max_voices": 1, "priority": 1, "max_distance": 300.0})
	api.sound({"id": "pillar_roar", "subtitle": "CAPTION_PILLAR_ROAR", "files": files.call("boss/boss_roar", 3),
		"volume_db": 0.5, "pitch_random": 0.03, "priority": 1, "max_distance": 250.0})
	api.sound({"id": "pillar_fall", "subtitle": "CAPTION_PILLAR_FALL", "files": files.call("enemies/boulder_impact", 4),
		"volume_db": 1.0, "pitch_random": 0.08, "max_voices": 4, "min_interval": 0.07, "priority": 1, "max_distance": 110.0})
	api.sound({"id": "pillar_crack", "subtitle": "CAPTION_PILLAR_CRACK", "files": files.call("enemies/golem_death", 3),
		"volume_db": 2.0, "pitch_random": 0.04, "max_voices": 2, "min_interval": 0.2, "priority": 1, "max_distance": 130.0})
	api.sound({"id": "pillar_groan", "subtitle": "CAPTION_PILLAR_GROAN", "files": files.call("boss/treant_creak", 3),
		"volume_db": 5.0, "pitch_random": 0.05, "max_voices": 2, "min_interval": 0.4, "priority": 1, "max_distance": 200.0})


func _shapes() -> void:
	# Stones of the ceiling: `aim` chooses where they fall, `strike` lets them hit whoever flies over a circle too, and
	# the Pillar itself, and leaves what is left of them.
	api.attack_shape({"id": "hollow_fall", "outline": _disc, "aim": _aim_fall, "strike": _stones_land})
	api.attack_shape({"id": "hollow_breaker", "outline": _wedge, "aim": _aim_breaker, "strike": _burst_stone})
	# Nothing on the ground: what the Pillar does with itself, and the vault.
	api.attack_shape({"id": "hollow_none", "outline": _nothing, "aim": _aim_told})
	api.attack_shape({"id": "hollow_vault", "outline": _nothing, "aim": _aim_told, "strike": _crush})


func _attacks() -> void:
	api.projectile({"id": "pillar_boulder", "speed": 27.0, "gravity": 7.0, "radius": 0.7, "life": 6.0,
		"splash_radius": 2.2, "color": Color(0.26, 0.28, 0.3), "shape": "rock", "glow": 0.0, "hit_sound": "boulder_impact",
		"mark": "crater"})
	# The stone the dropped item calls down on an enemy.
	api.projectile({"id": "pillar_stone", "speed": 24.0, "radius": 0.6, "life": 2.0, "splash_radius": 3.5,
		"color": Color(0.4, 0.42, 0.44), "shape": "rock", "glow": 0.0, "hit_sound": "boulder_impact", "mark": "crater"})
	var attack := func(d: Dictionary) -> void:
		d.merge({"warn_sound": "boss_warning", "hit_sound": "boss_slam", "mark": "crater", "shove": true})
		api.enemy_attack(d)
	# What it does with its own body: nothing to stand out of.
	var own := func(d: Dictionary) -> void:
		d.merge({"shape": "hollow_none", "damage": 0.0, "cooldown": 1.0, "max_range": 200.0, "warn_sound": "",
			"hit_sound": "", "mark": "", "shove": false, "air": true})
		api.enemy_attack(d)
	# A heap of fallen rock heaves itself up.
	attack.call({"id": "pillar_arrival", "anim": "arrival", "shape": "circle", "radius": 8.0, "damage": 24.0,
		"windup": 3.0, "recover": 1.6, "knock": 13.0, "knock_up": 9.0, "warn_sound": "pillar_call",
		"warn_view": PillarFx.heaving, "strike_view": PillarFx.arrival})
	# Pressure. Its free hand flat on the floor, and a wave out of it, to be jumped over.
	attack.call({"id": "pillar_slam", "anim": "slam", "shape": "wave", "reach": 4.5, "radius": 4.5, "damage": 28.0,
		"wave_damage": 18.0, "length": 20.0, "width": 1.2, "height": 0.8, "duration": 1.5, "windup": 1.4, "recover": 1.0,
		"cooldown": 6.0, "max_range": 30.0, "knock": 14.0, "knock_up": 8.0, "strike_view": PillarFx.slam})
	# Distance and air. Rock torn out of its own back, three times, as it walks.
	var hurl := {"shape": "volley", "projectile": "pillar_boulder", "salvos": [1, 1, 1], "duration": 1.2,
		"muzzle": THROW_FROM, "damage": 10.0, "windup": 1.2, "recover": 0.8, "cooldown": 6.5, "min_range": 8.0,
		"max_range": 75.0, "knock": 10.0, "knock_up": 5.0, "moves": 0.5, "hit_sound": "golem_throw", "mark": "",
		"shove": false}
	attack.call(hurl.merged({"id": "pillar_throw", "anim": "throw"}))
	# Ground. It drives the slab up into the ceiling: stones fall under everybody and here and there, and stay.
	attack.call({"id": "pillar_shake", "anim": "shake", "shape": "hollow_fall", "damage": 22.0, "windup": 1.8,
		"recover": 1.0, "cooldown": 11.0, "max_range": 80.0, "knock": 4.0, "knock_up": 8.0, "air": true,
		"values": {"radius": STONE_RADIUS}, "warn_sound": "pillar_crack", "hit_sound": "pillar_fall", "shove": false,
		"warn_view": PillarFx.falling, "strike_view": PillarFx.fallen})
	# Cover. It strikes the floor, the crack runs to a fallen stone and the stone bursts into whoever is behind it.
	attack.call({"id": "pillar_breaker", "anim": "slam", "shape": "hollow_breaker", "damage": 26.0, "windup": 1.4,
		"recover": 0.9, "cooldown": 8.0, "max_range": 60.0, "knock": 12.0, "knock_up": 7.0, "air": false,
		"warn_sound": "pillar_crack", "hit_sound": "pillar_fall", "shove": false, "warn_view": PillarFx.cracking,
		"strike_view": PillarFx.shards})
	# Drag. Its mouth opens wide, draws in, and shuts on what it drew. A fallen stone in its way goes down its throat
	# first and chokes it.
	var draw := {"shape": "cone", "reach": 14.0, "angle": 35.0, "damage": 28.0, "windup": 2.6, "recover": 1.0,
		"cooldown": 12.0, "min_range": 3.0, "max_range": 14.0, "knock": -15.0, "knock_up": 5.0, "mark": "",
		"current": 4.5, "current_radius": 22.0, "warn_sound": "pillar_crack", "warn_view": PillarFx.drawing}
	attack.call(draw.merged({"id": "pillar_inhale", "anim": "inhale"}))
	# The signature. It lets go of the vault.
	own.call({"id": "pillar_let_go", "anim": "letgo", "windup": 1.5, "recover": 0.3, "cooldown": 32.0,
		"warn_sound": "pillar_call", "warn_view": PillarFx.letting_go})
	api.enemy_attack({"id": "pillar_vault", "shape": "hollow_vault", "damage": CRUSH, "windup": SINKS, "recover": 0.0,
		"knock_up": 6.0, "air": true, "grows": false, "warn_sound": "pillar_groan", "hit_sound": "pillar_fall",
		"warn_view": PillarFx.sinking, "strike_view": PillarFx.crushed})
	# Both hands: what it does while the vault sinks.
	attack.call({"id": "pillar_smash", "anim": "smash", "shape": "wave", "reach": 4.5, "radius": 6.0, "damage": 30.0,
		"wave_damage": 24.0, "length": 28.0, "width": 1.6, "height": 0.9, "duration": 1.8, "windup": 1.6, "recover": 0.8,
		"cooldown": 6.0, "max_range": 40.0, "knock": 16.0, "knock_up": 10.0, "strike_view": PillarFx.slam})
	attack.call(hurl.merged({"id": "pillar_hurl", "anim": "throw_free", "salvos": [1, 1, 1, 1],
		"duration": 1.8, "damage": 8.0, "cooldown": 5.0}, true))
	attack.call(draw.merged({"id": "pillar_draw", "anim": "inhale_free", "cooldown": 9.0}, true))
	# Under the sinking vault: stones shed by it (in nobody's name), and what the Pillar does to take it up again.
	api.enemy_attack({"id": "pillar_crumb", "shape": "hollow_fall", "damage": CRUMB, "windup": 1.5, "knock": 3.0,
		"knock_up": 6.0, "air": true, "grows": false, "values": {"radius": STONE_RADIUS}, "warn_sound": "pillar_crack",
		"hit_sound": "pillar_fall", "mark": "crater", "warn_view": PillarFx.falling, "strike_view": PillarFx.fallen})
	own.call({"id": "pillar_brace", "anim": "brace", "windup": BRACES, "recover": 0.2, "warn_sound": "pillar_groan"})
	own.call({"id": "pillar_catch", "anim": "catch", "windup": 0.6, "recover": 1.4, "warn_view": PillarFx.taken_up})
	# Made to take it up: its open moment.
	own.call({"id": "pillar_caught", "anim": "caught", "windup": 0.6, "recover": 2.6, "warn_sound": "pillar_roar",
		"warn_view": PillarFx.taken_up})
	# A stone in its throat.
	for both: Array in [["pillar_choke", "choke"], ["pillar_choke_free", "choke_free"]]:
		own.call({"id": both[0], "anim": both[1], "windup": 0.5, "recover": 2.5, "warn_sound": "pillar_crack",
			"warn_view": PillarFx.choking})


func _items() -> void:
	var own := {"rarity": "yellow", "hidden": true}
	var item := func(d: Dictionary) -> void:
		d.merge(own)
		api.item(d)
	item.call({"id": "pillar_fists", "enemy_attacks": ["pillar_slam", "pillar_throw", "pillar_smash", "pillar_hurl"]})
	item.call({"id": "pillar_cracks", "enemy_attacks": ["pillar_shake", "pillar_breaker", "pillar_inhale",
		"pillar_draw"]})
	item.call({"id": "pillar_letting_go", "enemy_attacks": ["pillar_let_go"]})
	# What it leaves behind: the one of its items a player ever holds.
	# "power" by the ruler (docs/balance-units.md): 6 stones a minute of 60 over 3.5 m.
	api.item({"id": DROP, "rarity": "yellow", "power": 6.6, "enemy_allowed": false, "chest_allowed": false,
		"values": {"chance": [10.0, 4.0, "%"], "damage": [60.0, 45.0, ""],
			"radius": [3.5, 0.0, "UNIT_METRES"]}})


func _pillar() -> void:
	api.enemy({
		"id": ID,
		"health": 4000.0,
		"speed": 2.3,
		"behavior": _walk,
		"attack_range": 5.0,
		"radius": 3.0,
		"height": 11.0,
		"stats": {"size_pct": 50.0, "damage_pct": 30.0},  # half as large again, its blows with it
		"cost": 0.0,
		"weight": 0.0,
		"gold": 220.0,
		"control_resist": 80.0,
		"color": Color(0.3, 0.32, 0.35),
		# tools/blender/hollow_pillar.py, made as tall as `height`.
		"model": "models/hollow_pillar.glb",
		"tracks": "treant_track",
		"death_sound": "boss_death",
		"death_view": PillarFx.dies,
		"charge": {"rest": [1.0], "peak": 2.4},
		"boss": {
			# The Hollow's and nobody else's.
			"planets": ["hollow"],
			"phases": [{"below": 1.0, "items": {"pillar_fists": 1, "pillar_cracks": 1, "pillar_letting_go": 1}}],
			"health_per_player": 0.8,
			"health_per_difficulty": 2.15,
			"health_difficulty_power": 1.3,
			# What it goes on with after an attack (BossMind and the thinking head).
			"chains": {
				"pillar_inhale": ["pillar_slam"],
				"pillar_shake": ["pillar_breaker", "pillar_throw"],
				"pillar_throw": ["pillar_shake", "pillar_inhale"],
				"pillar_breaker": ["pillar_slam"],
				"pillar_draw": ["pillar_smash"],
				"pillar_hurl": ["pillar_draw"],
				"pillar_smash": ["pillar_hurl"],
			},
			"nature": {
				"stance": 5.0,
				"against": {
					# She flies: rock and ceiling.
					"ruda": {"pillar_throw": 1.3, "pillar_hurl": 1.3, "pillar_shake": 1.25},
					# Keeps far behind things: drag him out, break what he hides behind.
					"hex": {"pillar_inhale": 1.3, "pillar_draw": 1.3, "pillar_breaker": 1.3},
					# They come to its legs: what is under its hands.
					"navij": {"pillar_slam": 1.2, "pillar_smash": 1.2},
					"toll": {"pillar_slam": 1.2, "pillar_smash": 1.2},
				},
			},
			"arrival": "pillar_arrival",
			"call": "pillar_call",
			"roar": "pillar_roar",
			"line_key": "ENEMY_HOLLOW_PILLAR_LINE",
			"director_rate": 0.25,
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


# --- What it chooses ----------------------------------------------------------

## What it reads of the hero it is about to strike, over what the heads weigh by themselves.
func _choose(ctx: Dictionary) -> void:
	if ctx.def_id != ID:
		return
	var world: World = ctx.world
	var slot: int = ctx.enemy
	var scores: Dictionary = ctx.scores
	var vault := vault_of(world, slot)
	if not vault.is_empty():
		# Both hands are its own, and it minds what comes down.
		for id: String in scores.keys():
			if id not in BOTH_HANDS or float(vault.time) <= BRACES + 0.6:
				scores.erase(id)
	else:
		for id: String in BOTH_HANDS:
			scores.erase(id)
	var memory := world.enemies.memories[slot]
	if not memory.has("pillar_since"):
		memory.pillar_since = world.run_time
	if scores.has("pillar_let_go"):
		if world.run_time - float(memory.pillar_since) < FIRST_LET_GO:
			scores.erase("pillar_let_go")
		else:
			scores["pillar_let_go"] = float(scores["pillar_let_go"]) + 6.0  # the fight turns on it: when it can, it does
	var at: Vector3 = world.enemies.pos[slot]
	var foes: Array = world.alive_player_targets()
	if scores.has("pillar_breaker"):
		var stone := stone_for(world, at, foes)
		if stone.is_empty():
			scores.erase("pillar_breaker")
		elif stone.hides:
			scores["pillar_breaker"] = float(scores["pillar_breaker"]) + 1.5
	for id: String in scores.keys():
		var peer: int = ctx.targets.get(id, 0)
		var p: Player = world.players.get(peer)
		if p == null:
			continue
		var out := Vector2(p.position.x - at.x, p.position.z - at.z)
		var high := p.position.y - world.level.height_at(p.position.x, p.position.z) > 3.0
		var more := 0.0
		if high:
			if id in ["pillar_throw", "pillar_hurl", "pillar_shake"]:
				more = 0.5
		elif out.length() < world.enemies.radius_of(slot) + 3.0:
			# At its legs: the hand.
			if id in ["pillar_slam", "pillar_smash"]:
				more = 0.6
		elif absf(out.normalized().cross(Vector2(p.velocity.x, p.velocity.z))) > 4.0:
			# Runs round it: a ring has no side to run to.
			if id in ["pillar_slam", "pillar_smash"]:
				more = 0.5
		scores[id] = float(scores[id]) + more


# --- Stones -------------------------------------------------------------------

## The fallen stones: [solid, ...].
static func stones(world: World) -> Array:
	if world.solids == null:
		return []
	return world.solids.list.values().filter(func(s: Dictionary) -> bool: return (s.data as Dictionary).has(KEY))


## The stone worth bursting for a Pillar at `from`: the one nearest to a hero, {"solid", "hides": it stands between
## them}, or {}.
static func stone_for(world: World, from: Vector3, foes: Array) -> Dictionary:
	var best: Dictionary = {}
	var least := BREAKS_NEAR
	for s: Dictionary in stones(world):
		var at: Vector3 = s.center
		if Vector2(at.x - from.x, at.z - from.z).length() > BREAKS_AT:
			continue
		for target: Array in foes:
			var feet: Vector3 = target[1]
			var near := Vector2(feet.x - at.x, feet.z - at.z).length()
			if near < least:
				least = near
				var way := Vector2(feet.x - from.x, feet.z - from.z)
				var to := Vector2(at.x - from.x, at.z - from.z)
				best = {"solid": s, "hides": to.length() < way.length()
					and absf(way.normalized().cross(to)) < STONE_SIZE.x * 0.7}
	return best


func _leave_stone(world: World, at: Vector3) -> void:
	if world.solids == null:
		return
	for target: Array in world.alive_player_targets():
		var feet: Vector3 = target[1]
		if Vector2(feet.x - at.x, feet.z - at.z).length() < STONE_ON and feet.y - at.y < STONE_SIZE.y:
			return  # it broke over them
	var there := stones(world)
	if there.any(func(s: Dictionary) -> bool: return Vector2(s.center.x - at.x, s.center.z - at.z).length() < 2.0):
		return
	there.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.data.until < b.data.until)
	for i in there.size() - MOST_STONES + 1:
		break_stone(world, there[i])
	world.solids.add({"center": at + Vector3(0.0, STONE_SIZE.y * 0.5 - 0.2, 0.0), "size": STONE_SIZE,
		"yaw": world.rng.randf() * TAU, "color": PillarFx.STONE, "data": {KEY: true, "until": world.run_time + STONE_LIFE}})


static func break_stone(world: World, s: Dictionary) -> void:
	var at: Vector3 = s.center
	world.solids.remove(s.id)
	world.push_event(["burst", at, 2.6, Color(0.36, 0.37, 0.4)])
	world.push_event(["bosssfx", "pillar_fall", at])


# --- Where its blows fall -----------------------------------------------------

## A flat circle of `values.radius`.
static func _disc(telegraph: Dictionary) -> PackedVector2Array:
	var radius := float(telegraph.values.radius)
	var out := PackedVector2Array()
	for i in 40:
		out.append(Vector2.from_angle(TAU * i / 40.0) * radius)
	return out


## Round the stone, and on beyond it, away from the Pillar, where its pieces fly.
static func _wedge(_telegraph: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array([Vector2(-2.6, -2.2), Vector2(0.0, -3.0), Vector2(2.6, -2.2)])
	out.append_array(PackedVector2Array([Vector2(5.2, 10.0), Vector2(2.0, 11.2), Vector2(-2.0, 11.2), Vector2(-5.2, 10.0)]))
	return out


static func _nothing(_telegraph: Dictionary) -> Array:
	return []


static func _ground(world: World, p: Vector3) -> Vector3:
	return Vector3(p.x, world.level.height_at(p.x, p.z), p.z)


## A place `least` to `most` metres from `from`, on the ground.
static func _round(world: World, from: Vector3, angle: float, least: float, most: float) -> Vector3:
	var p := from + Vector3.FORWARD.rotated(Vector3.UP, angle) * world.rng.randf_range(least, most)
	return _ground(world, world.level.clamp_inside(p))


## What was to be told to this cast.
func _aim_told(_world: World, t: Dictionary) -> void:
	(t.values as Dictionary).merge(_tell, true)
	_tell = {}


## Under every player, and a few more round the Pillar, none of those on it: only a stone under somebody who stands by it
## falls on it too. The vault's crumbs: under every player and nowhere else.
func _aim_fall(world: World, t: Dictionary) -> void:
	var from: Vector3 = t.points[0]
	var points: Array = []
	var targets := world.enemy_attacks.aims_at()
	for target: Array in targets:
		points.append(_ground(world, target[1]))
	if t.attack == "pillar_crumb":
		(t.values as Dictionary).merge(_tell, true)
		_tell = {}
	else:
		var more := 3 + targets.size() / 2
		for i in more:
			var angle := TAU * (i + world.rng.randf_range(-0.3, 0.3)) / more
			points.append(_round(world, from, angle, 9.0 * float(t.size), 22.0))
	t.points = points


## A stone falls from the ceiling: it takes whoever flies over its circle too (those near the ground were hit as for any
## blow), the Pillar when it comes down on it, and where it does neither it stays.
func _stones_land(world: World, t: Dictionary, enemy: int) -> void:
	var def: EnemyAttackDef = Content.enemy_attacks[t.attack]
	var sides := world.enemies.sides
	var by := {"kind": "enemy", "id": enemy} if enemy >= 0 else {"kind": "none", "id": 0}
	var radius := float(t.values.radius)
	for target: Array in sides.victims(enemy, world.alive_player_targets()):
		var feet: Vector3 = target[1]
		for point: Vector3 in t.points:
			# Those no higher than a blow on the ground reaches are its ordinary victims.
			if feet.y - point.y > def.reach_up and Vector2(feet.x - point.x, feet.z - point.z).length() <= radius + 0.4:
				var res := Combat.deal(world, by, {"kind": "player", "id": target[0]}, def.damage, def.damage_type,
					1.0, {"enemy_attack": def.id})
				if not res.is_empty() and not res.cancel and not res.evaded and not res.killed:
					(world.players[target[0]] as Player).knock(Vector3(0.0, -def.knock_up, 0.0))
				break
	var e := world.enemies
	var slot := enemy
	if slot < 0:
		slot = int(t.values.get("slot", -1))
		if slot < 0 or e.alive[slot] == 0 or e.gen[slot] != int(t.values.gen):
			return
	var at: Vector3 = e.pos[slot]
	var body := e.radius_of(slot)
	var struck := false
	for point: Vector3 in t.points:
		if Vector2(point.x - at.x, point.z - at.z).length() <= radius + body * 0.5:
			# Its own ceiling, once a cast, whatever it is shielded from.
			if not struck:
				struck = true
				Combat.deal(world, {"kind": "none", "id": 0}, {"kind": "enemy", "id": slot}, e.max_hp[slot] * OWN_HURT,
					"pure", 0.0)
				var vault := vault_of(world, slot)
				if not vault.is_empty():
					vault.telegraph.values.struck = true
		else:
			_leave_stone(world, point)


## The stone nearest to whoever is by one, and the way from the Pillar through it.
func _aim_breaker(world: World, t: Dictionary) -> void:
	var from: Vector3 = t.points[0]
	var found := stone_for(world, from, world.enemy_attacks.aims_at())
	var at: Vector3
	if found.is_empty():
		# None any more (a mod cast it so): at whoever it faces.
		at = from + PlayerMotor.aim_dir(t.yaw, 0.0) * 12.0
	else:
		at = found.solid.center
		t.values.solid = found.solid.id
	at = _ground(world, at)
	t.values.from = from
	t.points = [at]
	t.yaw = atan2(from.x - at.x, from.z - at.z)


func _burst_stone(world: World, t: Dictionary, _enemy: int) -> void:
	var id := int(t.values.get("solid", -1))
	if world.solids != null and world.solids.list.has(id):
		break_stone(world, world.solids.list[id])


# --- The vault ----------------------------------------------------------------

## The sinking vault of the Pillar in `slot`, as its cast, or {}.
static func vault_of(world: World, slot: int) -> Dictionary:
	for c: Dictionary in world.enemy_attacks.casts:
		if c.def.id == "pillar_vault" and int(c.telegraph.values.slot) == slot \
				and int(c.telegraph.values.gen) == world.enemies.gen[slot]:
			return c
	return {}


func _striking(ctx: Dictionary) -> void:
	var world: World = ctx.world
	var slot: int = ctx.enemy
	if slot < 0 or world.enemies.alive[slot] == 0:
		return
	if ctx.attack == "pillar_let_go":
		_tell = {"slot": slot, "gen": world.enemies.gen[slot], "hp": world.enemies.hp[slot],
			"need": world.enemies.max_hp[slot] * FORCE_SHARE, "under": UNDER, "shelter": SHELTER}
		world.enemy_attacks.cast(Content.enemy_attacks["pillar_vault"], -1, world.enemies.pos[slot])
		_tell = {}
	elif ctx.attack in BREATHS:
		ctx.cancel = _swallow(world, slot, ctx.telegraph)


## Whether it lies in the breath that `t` draws.
static func _in_breath(t: Dictionary, at: Vector3) -> bool:
	var from: Vector3 = t.points[0]
	var out := Vector2(at.x - from.x, at.z - from.z)
	var ahead := Vector2(-sin(t.yaw), -cos(t.yaw))
	return out.length() <= float(t.reach) + 1.0 and absf(ahead.angle_to(out)) <= deg_to_rad(float(t.angle))


## What the breath drew: small creatures are eaten; a stone sticks in its throat, and then nobody is bitten. Whether it
## choked.
func _swallow(world: World, slot: int, t: Dictionary) -> bool:
	var e := world.enemies
	for i in e.size:
		if e.alive[i] == 1 and i != slot and e.appearing[i] <= 0.0 and e.defs[e.etype[i]].boss.is_empty() \
				and e.radius_of(i) <= SWALLOWS and not e.sides.is_ally(i) and _in_breath(t, e.pos[i]):
			Combat.deal(world, {"kind": "none", "id": 0}, {"kind": "enemy", "id": i}, e.max_hp[i] * 10.0, "pure", 0.0)
	var drawn: Array = []
	for s: Dictionary in stones(world):
		if _in_breath(t, s.center):
			drawn.append(s.center)
			world.solids.remove(s.id)
	if drawn.is_empty():
		return false
	Combat.deal(world, {"kind": "none", "id": 0}, {"kind": "enemy", "id": slot}, e.max_hp[slot] * CHOKE_HURT, "pure", 0.0)
	if e.alive[slot] == 1:
		_tell = {"stones": drawn}
		world.enemy_attacks.cast(Content.enemy_attacks["pillar_choke_free" if t.attack == "pillar_draw" else
			"pillar_choke"], slot, e.pos[slot])
		_tell = {}
	return true


## No blow of the vault reaches there: under the Pillar's back, or by a fallen stone that holds it off.
static func sheltered(world: World, slot: int, feet: Vector3) -> bool:
	var e := world.enemies
	if e.alive[slot] == 1 and Vector2(feet.x - e.pos[slot].x, feet.z - e.pos[slot].z).length() <= UNDER \
			and feet.y - e.pos[slot].y <= UNDER_HIGH:
		return true
	for s: Dictionary in stones(world):
		var at: Vector3 = s.center
		if Vector2(feet.x - at.x, feet.z - at.z).length() <= SHELTER and feet.y - at.y <= SHELTER:
			return true
	return false


## The vault reaches the floor: everybody who is not sheltered, wherever they are; and the Pillar catches it.
func _crush(world: World, t: Dictionary, _enemy: int) -> void:
	var def: EnemyAttackDef = Content.enemy_attacks[t.attack]
	var slot := int(t.values.slot)
	var e := world.enemies
	if e.alive[slot] == 0 or e.gen[slot] != int(t.values.gen):
		return
	for target: Array in e.sides.victims(slot, world.alive_player_targets()):
		if sheltered(world, slot, target[1]):
			continue
		var res := Combat.deal(world, {"kind": "none", "id": 0}, {"kind": "player", "id": target[0]}, def.damage,
			def.damage_type, 1.0, {"enemy_attack": def.id})
		if not res.is_empty() and not res.cancel and not res.evaded and not res.killed:
			(world.players[target[0]] as Player).knock(Vector3(0.0, -def.knock_up, 0.0))
	world.enemy_attacks.cast(Content.enemy_attacks["pillar_catch"], slot, e.pos[slot])


func _on_tick(ctx: Dictionary) -> void:
	var world: World = ctx.world
	_keep_stones(world)
	for c: Dictionary in world.enemy_attacks.casts.filter(
			func(c: Dictionary) -> bool: return c.def.id == "pillar_vault"):
		_keep_vault(world, c)


## Old stones crumble, and the Pillar walks through whatever is in its way.
func _keep_stones(world: World) -> void:
	var there := stones(world)
	if there.is_empty():
		return
	var e := world.enemies
	var pillars: Array = []
	for i in e.size:
		if e.alive[i] == 1 and e.defs[e.etype[i]].id == ID and e.appearing[i] <= 0.0:
			pillars.append(i)
	for s: Dictionary in there:
		var at: Vector3 = s.center
		if world.run_time >= float(s.data.until) or pillars.any(func(i: int) -> bool:
				return Vector2(e.pos[i].x - at.x, e.pos[i].z - at.z).length() < e.radius_of(i) + 1.8):
			break_stone(world, s)


func _keep_vault(world: World, c: Dictionary) -> void:
	var values: Dictionary = c.telegraph.values
	var slot := int(values.slot)
	var e := world.enemies
	var attacks := world.enemy_attacks
	if e.alive[slot] == 0 or e.gen[slot] != int(values.gen):
		_call_off(world)
		return
	if values.get("struck", false) or float(values.hp) - e.hp[slot] >= float(values.need):
		attacks.end_casts_of(-1, c.telegraph.id)
		attacks.end_casts_of(slot)
		attacks.cast(Content.enemy_attacks["pillar_caught"], slot, e.pos[slot])
		return
	var gone := SINKS - float(c.time)
	# On both hands it goes faster.
	if gone >= float(values.get("quick", 0.0)):
		values.quick = gone + 0.5
		Effects.apply(world, {"kind": "enemy", "id": slot}, {"kind": "enemy", "id": slot}, UNBURDENED, 0.7)
	if float(c.time) <= BRACES:
		if not values.get("braced", false):
			values.braced = true
			attacks.end_casts_of(slot)
			attacks.cast(Content.enemy_attacks["pillar_brace"], slot, e.pos[slot])
		return
	var next := float(values.get("crumb", CRUMB_FIRST))
	# With nobody left to fall on, none falls: a cast aimed at no one has no place.
	if gone >= next and float(c.time) > BRACES + 0.5 and not world.alive_player_targets().is_empty():
		values.crumb = next + CRUMB_EVERY
		_tell = {"slot": slot, "gen": e.gen[slot]}
		attacks.cast(Content.enemy_attacks["pillar_crumb"], -1, e.pos[slot])
		_tell = {}


## The vault and what it sheds stop.
static func _call_off(world: World) -> void:
	for c: Dictionary in world.enemy_attacks.casts.duplicate():
		if c.def.id in ["pillar_vault", "pillar_crumb"]:
			world.enemy_attacks.end_casts_of(c.slot, c.telegraph.id)


## With the Pillar go its vault and its stones.
func _on_death(ctx: Dictionary) -> void:
	var world: World = ctx.world
	if ctx.def_id != ID:
		return
	_call_off(world)
	for s: Dictionary in stones(world):
		break_stone(world, s)


## The Last Support (yellow): a blow may bring a stone of the ceiling down on its target.
func _on_hit(ctx: Dictionary) -> void:
	if ctx.proc <= 0.0 or ctx.target.get("kind", "") != "enemy":
		return
	var world: World = ctx.world
	var stacks := world.ref_stacks(ctx.attacker, DROP)
	if stacks <= 0:
		return
	var def: ItemDef = Content.items[DROP]
	if world.rng.randf() >= def.value("chance", stacks) / 100.0 * float(ctx.proc):
		return
	var at: Vector3 = world.enemies.pos[ctx.target.id]
	# Its own hits set nothing off, so that one stone does not call the next.
	world.projectiles.spawn("pillar_stone", ctx.attacker, at + Vector3(0.0, DROP_HEIGHT, 0.0), Vector3(0.0, -24.0, 0.0),
		def.value("damage", stacks), {"proc": 0.0, "splash": def.value("radius", stacks), "tags": {"source": DROP}})
