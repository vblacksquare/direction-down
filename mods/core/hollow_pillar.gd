extends RefCounted
## The boss of the Hollow, the Pillar (Столп): a hunched giant that has held the vault of its hall up on its back and one
## hand for longer than anyone remembers. Its attacks, the items that carry them, the enemy itself and the item it leaves
## behind. Registered like any mod's content, from hollow_fauna.gd; its visuals are hollow_pillar_fx.gd and its model
## tools/blender/hollow_pillar.py.
##
## Three phases by health. "Under the vault": one hand holds the ceiling, the other strikes a wave out of the floor or
## tears rock from its back and flings it. "Cracks": it shakes the ceiling, stones fall into marked circles (one that
## lands on the Pillar hurts it too, so standing by it pays) and it draws the hall's air into its mouth, with whoever is
## in the way. "Collapse": it lets go and fights with both hands, while the ceiling comes down round the edges of the hall.
## Health and blows are counted in docs/rebalance/bosses.md.

const PillarFx := preload("hollow_pillar_fx.gd")

const ID := "hollow_pillar"
## The yellow item every living player gets when it falls.
const DROP := "pillar_last_support"

## Its back, metres from its feet, where it tears its rock from (the socket "throw" of its model).
const THROW_FROM := Vector3(2.6, 7.5, -3.6)
## A stone of the ceiling: the circle it falls into, and the share of the Pillar's health it takes when it falls on it.
const STONE_RADIUS := 3.0
const EDGE_RADIUS := 4.0
const OWN_HURT := 0.03
## How far out from it the edges of its hall are, where the ceiling crumbles.
const EDGE_NEAR := 17.0
const EDGE_FAR := 25.0
## The stone the dropped item calls down: how high it comes from.
const DROP_HEIGHT := 12.0

var api: ModApi


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	_sounds()
	_shapes()
	_attacks()
	_items()
	_pillar()
	api.on("damage.after", _on_hit)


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


## Stones of the ceiling: `aim` chooses where they fall, `strike` lets them hit whoever flies over a circle too, and the
## Pillar itself.
func _shapes() -> void:
	api.attack_shape({"id": "hollow_fall", "outline": _disc, "aim": _aim_fall, "strike": _stones_land})
	api.attack_shape({"id": "hollow_edges", "outline": _disc, "aim": _aim_edges, "strike": _stones_land})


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
	# A heap of fallen rock heaves itself up.
	attack.call({"id": "pillar_arrival", "anim": "arrival", "shape": "circle", "radius": 8.0, "damage": 24.0,
		"windup": 3.0, "recover": 1.6, "knock": 13.0, "knock_up": 9.0, "warn_sound": "pillar_call",
		"warn_view": PillarFx.heaving, "strike_view": PillarFx.arrival})
	# Its free hand flat on the floor, and a wave out of it, to be jumped over.
	attack.call({"id": "pillar_slam", "anim": "slam", "shape": "wave", "reach": 4.5, "radius": 4.5, "damage": 32.0,
		"wave_damage": 22.0, "length": 20.0, "width": 1.2, "height": 0.8, "duration": 1.5, "windup": 1.5, "recover": 1.0,
		"cooldown": 6.0, "max_range": 30.0, "knock": 14.0, "knock_up": 8.0, "strike_view": PillarFx.slam})
	# Rock torn out of its own back, three times: for whoever is far off or up in the air.
	var hurl := {"shape": "volley", "projectile": "pillar_boulder", "salvos": [1, 1, 1], "duration": 1.2,
		"muzzle": THROW_FROM, "damage": 10.0, "windup": 1.2, "recover": 0.9, "cooldown": 6.5, "min_range": 8.0,
		"max_range": 75.0, "knock": 10.0, "knock_up": 5.0, "hit_sound": "golem_throw", "mark": "", "shove": false}
	attack.call(hurl.merged({"id": "pillar_throw", "anim": "throw"}))
	# It drives the slab up into the ceiling: stones fall under everybody, and here and there.
	attack.call({"id": "pillar_shake", "anim": "shake", "shape": "hollow_fall", "damage": 28.0, "windup": 1.8,
		"recover": 1.0, "cooldown": 9.0, "max_range": 80.0, "knock": 4.0, "knock_up": 8.0, "air": true,
		"values": {"radius": STONE_RADIUS}, "warn_sound": "pillar_crack", "hit_sound": "pillar_fall", "shove": false,
		"warn_view": PillarFx.falling, "strike_view": PillarFx.fallen})
	# Its mouth opens wide, draws in, and shuts on what it drew.
	var draw := {"shape": "cone", "reach": 15.0, "angle": 45.0, "damage": 32.0, "windup": 2.6, "recover": 1.0,
		"cooldown": 11.0, "min_range": 3.0, "max_range": 14.0, "knock": -15.0, "knock_up": 5.0, "mark": "",
		"warn_sound": "pillar_crack", "warn_view": PillarFx.drawing}
	attack.call(draw.merged({"id": "pillar_inhale", "anim": "inhale"}))
	# Let go of the vault: both fists, and a longer wave.
	attack.call({"id": "pillar_smash", "anim": "smash", "shape": "wave", "reach": 4.5, "radius": 6.0, "damage": 32.0,
		"wave_damage": 26.0, "length": 28.0, "width": 1.6, "height": 0.9, "duration": 1.8, "windup": 1.6, "recover": 1.2,
		"cooldown": 7.0, "max_range": 40.0, "knock": 16.0, "knock_up": 10.0, "strike_view": PillarFx.slam})
	# The ceiling crumbles round the edges of the hall, and light comes through where it did.
	attack.call({"id": "pillar_collapse", "anim": "collapse", "shape": "hollow_edges", "damage": 30.0, "windup": 1.8,
		"recover": 1.0, "cooldown": 10.0, "max_range": 80.0, "knock": 6.0, "knock_up": 9.0, "air": true,
		"values": {"radius": EDGE_RADIUS}, "warn_sound": "pillar_call", "hit_sound": "pillar_fall", "shove": false,
		"warn_view": PillarFx.falling, "strike_view": PillarFx.opened})
	attack.call(hurl.merged({"id": "pillar_hurl", "anim": "throw_free", "cooldown": 5.5}))
	attack.call(draw.merged({"id": "pillar_draw", "anim": "inhale_free", "cooldown": 10.0}))


func _items() -> void:
	var own := {"rarity": "yellow", "hidden": true}
	var item := func(d: Dictionary) -> void:
		d.merge(own)
		api.item(d)
	item.call({"id": "pillar_fists", "enemy_attacks": ["pillar_slam", "pillar_throw"]})
	item.call({"id": "pillar_cracks", "enemy_attacks": ["pillar_shake", "pillar_inhale"]})
	item.call({"id": "pillar_letting_go", "enemy_attacks": ["pillar_smash", "pillar_collapse", "pillar_hurl",
		"pillar_draw"], "stats": {"attack_speed_pct": 15.0, "move_speed_pct": 20.0}})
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
		# It lets go of the vault in the last third (the "@3" clips).
		"bearings": [0.66, 0.33],
		"charge": {"rest": [0.8, 1.1, 1.5], "peak": 2.4},
		"boss": {
			# The Hollow's and nobody else's.
			"planets": ["hollow"],
			"phases": [
				{"below": 1.0, "items": {"pillar_fists": 1}, "name_key": "PHASE_PILLAR_VAULT"},
				{"below": 0.66, "items": {"pillar_cracks": 1}, "name_key": "PHASE_PILLAR_CRACKS"},
				# Both hands are its own now: what it did with one of them it does not do any more.
				{"below": 0.33, "items": {"pillar_letting_go": 1}, "name_key": "PHASE_PILLAR_FALL",
					"attacks": ["pillar_smash", "pillar_collapse", "pillar_hurl", "pillar_draw"]},
			],
			"health_per_player": 0.8,
			"health_per_difficulty": 2.15,
			"health_difficulty_power": 1.3,
			# What it goes on with after an attack (BossMind).
			"chains": {
				"pillar_inhale": ["pillar_slam"],
				"pillar_shake": ["pillar_throw", "pillar_inhale"],
				"pillar_throw": ["pillar_shake", "pillar_slam"],
				"pillar_draw": ["pillar_smash"],
				"pillar_collapse": ["pillar_draw", "pillar_hurl"],
				"pillar_hurl": ["pillar_collapse", "pillar_smash"],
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


## A flat circle of `values.radius`.
static func _disc(telegraph: Dictionary) -> PackedVector2Array:
	var radius := float(telegraph.values.radius)
	var out := PackedVector2Array()
	for i in 40:
		out.append(Vector2.from_angle(TAU * i / 40.0) * radius)
	return out


static func _ground(world: World, p: Vector3) -> Vector3:
	return Vector3(p.x, world.level.height_at(p.x, p.z), p.z)


## A place `least` to `most` metres from `from`, on the ground.
static func _round(world: World, from: Vector3, angle: float, least: float, most: float) -> Vector3:
	var p := from + Vector3.FORWARD.rotated(Vector3.UP, angle) * world.rng.randf_range(least, most)
	return _ground(world, world.level.clamp_inside(p))


## Under every player, and a few more round the Pillar, none of those on it: only a stone under somebody who stands by it
## falls on it too.
static func _aim_fall(world: World, t: Dictionary) -> void:
	var from: Vector3 = t.points[0]
	var points: Array = []
	var targets := world.enemy_attacks.aims_at()
	for target: Array in targets:
		points.append(_ground(world, target[1]))
	var more := 4 + targets.size() / 2
	for i in more:
		var angle := TAU * (i + world.rng.randf_range(-0.3, 0.3)) / more
		points.append(_round(world, from, angle, 9.0 * float(t.size), 20.0))
	t.points = points


## A ring of stones round the edges of the hall, and under whoever keeps far from it.
static func _aim_edges(world: World, t: Dictionary) -> void:
	var from: Vector3 = t.points[0]
	var points: Array = []
	for target: Array in world.enemy_attacks.aims_at():
		var feet: Vector3 = target[1]
		if Vector2(feet.x - from.x, feet.z - from.z).length() > EDGE_NEAR - EDGE_RADIUS:
			points.append(_ground(world, feet))
	var turn := world.rng.randf() * TAU
	for i in 14:
		points.append(_round(world, from, turn + TAU * i / 14.0, EDGE_NEAR, EDGE_FAR))
	t.points = points


## A stone falls from the ceiling: it takes whoever flies over its circle too (those near the ground were hit as for any
## blow), and the Pillar when it comes down on it.
static func _stones_land(world: World, t: Dictionary, enemy: int) -> void:
	var def: EnemyAttackDef = Content.enemy_attacks[t.attack]
	var sides := world.enemies.sides
	var by := {"kind": "enemy", "id": enemy} if enemy >= 0 else {"kind": "none", "id": 0}
	var radius := float(t.values.radius)
	for target: Array in sides.victims(enemy, world.alive_player_targets()):
		var feet: Vector3 = target[1]
		for point: Vector3 in t.points:
			# Those no higher than a blow on the ground reaches are its ordinary victims.
			if feet.y - point.y > def.reach_up and Vector2(feet.x - point.x, feet.z - point.z).length() <= radius + 0.4:
				var res := Combat.deal(world, by, {"kind": "player", "id": target[0]}, def.damage, def.damage_type)
				if not res.is_empty() and not res.cancel and not res.evaded and not res.killed:
					(world.players[target[0]] as Player).knock(Vector3(0.0, -def.knock_up, 0.0))
				break
	if enemy < 0:
		return
	var e := world.enemies
	var at: Vector3 = e.pos[enemy]
	var body := (Content.enemies[ID] as EnemyDef).radius * e.scale_of(enemy)
	for point: Vector3 in t.points:
		if Vector2(point.x - at.x, point.z - at.z).length() <= radius + body * 0.5:
			# Its own ceiling, once a cast, whatever it is shielded from.
			Combat.deal(world, {"kind": "none", "id": 0}, {"kind": "enemy", "id": enemy}, e.max_hp[enemy] * OWN_HURT, "pure",
				0.0)
			return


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
