extends RefCounted
## The six-legged machine: runs on walls and ceilings at one brisk pace, and changes the turret on its back for every
## weapon. Its movement is SurfaceWalk (the "surface_walk" stat), its animation WalkerRig (CharacterDef.rig).

const MODEL := "models/spider_robot"
## Its body next to an ordinary one (CharacterDef.size); its strength is that of anyone.
const SIZE := 0.595
## How far behind it the camera hangs, metres: low and wide, it hides more of the way than a hero on two legs.
const CAMERA := 3.73
## How much higher than its size has it, metres: the camera and where it aims from.
const CAMERA_HEIGHT := 0.3
const HexFx := preload("res://src/client/hex_fx.gd")
const CardKit := preload("card_kit.gd")

## Faster than others walk, slower than they sprint: it has no sprint and no slide.
const PACE := 20.0
## More damage while it hangs on a wall or a ceiling, percent.
const HIGH_GROUND := 5.0
## A rail shot through this many is a deed (the achievement "hex_line").
const LINE := 4

const GUN_DAMAGE := 5.0
const GUN_REACH := 90.0
const GUN_COOLDOWN := 0.15
const GUN_MANA := 0.4
## Six shots a second: one of them sets off what items do on a hit an eighth as often as a single blow.
const GUN_PROC := 0.125
const RAIL_DAMAGE := 50.0
const RAIL_REACH := 120.0
const RAIL_MANA := 10.0
const RAIL_COOLDOWN := 1.6
## Metres beside its line at which the rail still catches a body.
const RAIL_WIDE := 0.35
const MORTAR_DAMAGE := 30.0
const MORTAR_RADIUS := 5.0
const MORTAR_REACH := 45.0
const MORTAR_MANA := 15.0
const MORTAR_COOLDOWN := 6.0
const MORTAR_GRAVITY := 20.0
const MORTAR_SLOW := 2
const MORTAR_SLOW_TIME := 1.2
## Seconds the next turret takes to come up before a heavy shot.
const SWAP := WalkerRig.SWAP_TIME

const LEAP_SPEED := 32.0
const LEAP_TIME := 0.45
const LEAP_MANA := 10.0
const LEAP_COOLDOWN := 4.0

const OVERDRIVE := 30.0
const OVERDRIVE_TIME := 2.0

## The rail's mark on a body, and the blow where a leap ends; both only once raised.
const MARK_TIME := 4.0
const LEAP_BLOW_RADIUS := 3.0
const LEAP_BARRIER_TIME := 3.0
## How often a leap under way is looked at, and how long one is waited for to come down, seconds.
const LAND_STEP := 0.05
const LAND_WAIT := 6.0
## The source of what holds only on a wall or a ceiling (World.set_modifier).
const UP_THERE := "hex_up_there"

const SLAM_DAMAGE := 30.0
const SLAM_RADIUS := 5.0
const SLAM_STUN := 1.5
const ROTARY_TIME := 5.0
const ROTARY_ROUNDS := 3
const ROTARY_DAMAGE := 2.0
const ULT_MANA := 20.0
const ULT_COOLDOWN := 30.0

## What grows with a level of each ability and passive: [at level 1, each further level, unit, where it stops]. The
## ability and its card share them. A step is half a level, what the least card of a level gives (StatLevels.points): a
## level is worth about one card (docs/rebalance/levels.md). What starts at 0 does nothing until it is raised.
const GUN_LEVELS := {"damage": [GUN_DAMAGE, 0.2], "mana_hit": [GUN_MANA, 0.025], "through": [0.0, 7.5, "%", 60.0]}
const RAIL_LEVELS := {"damage": [RAIL_DAMAGE, 4.5], "mana_cost": [RAIL_MANA, -0.75, "", 5.5],
	"pierce_bonus": [0.0, 17.5, "%"], "mark": [0.0, 4.0, "%"]}
const MORTAR_LEVELS := {"damage": [MORTAR_DAMAGE, 3.5], "radius": [MORTAR_RADIUS, 1.25, "UNIT_METRES", 10.0],
	"slow_time": [MORTAR_SLOW_TIME, 0.25, "UNIT_SECONDS", 4.2], "mana_cost": [MORTAR_MANA, -1.0, "", 9.0]}
const LEAP_LEVELS := {"distance": [LEAP_SPEED * LEAP_TIME, 1.8, "UNIT_METRES", 25.2], "mana_cost": [LEAP_MANA, -1.0, "", 4.0],
	"barrier": [0.0, 5.0], "blast": [0.0, 3.0]}
const SLAM_LEVELS := {"damage": [SLAM_DAMAGE, 12.5], "radius": [SLAM_RADIUS, 1.0, "UNIT_METRES", 9.0],
	"stun_time": [SLAM_STUN, 0.125, "UNIT_SECONDS", 3.0],
	"round_damage": [ROTARY_DAMAGE, 0.4], "cooldown": [ULT_COOLDOWN, -1.5, "UNIT_SECONDS", 18.0]}
const HIGH_GROUND_LEVELS := [HIGH_GROUND, 5.0, "%"]
const UP_ARMOR_LEVELS := [0.0, 2.0]
const UP_MANA_LEVELS := [0.0, 0.2]
const OVERDRIVE_LEVELS := [OVERDRIVE_TIME, 0.55, "UNIT_SECONDS", 3.1]
## What the hot swap gives while the guns are driven: attack speed, speed; and the mana of a heavy shot.
const HASTE_LEVELS := [OVERDRIVE, 7.5, "%"]
const SWAP_SPEED_LEVELS := [0.0, 11.0, "%"]
## No end of its own would let a cheap shot pay for itself; nor does more than this share of its cost come back.
const SHOT_MANA_LEVELS := [0.0, 0.5, "", 3.0]
const SHOT_MANA_MOST := 0.5
## Percent of speed each further copy of the grip adds, and how many of them do: the speed has to have an end.
const PACE_STEP := 7.0
const PACE_STEPS := 20
## What each of its own is worth at its first level (ItemDef.power), and its body without the jump
## (CharacterDef.power): docs/balance-units.md, section 7.
const POWER := {"hex_guns": 12.0, "hex_rail": 5.6, "hex_mortar": 6.8, "hex_leap": 9.0, "surface_grip": 9.5,
	"hot_swap": 1.8, "hex_overrun": 9.3}
const BODY_POWER := 13.5

const STEEL := Color(0.62, 0.76, 0.88)
const LIGHT := Color(0.55, 0.88, 1.0)
## radius -> _shell()
static var _shell_parts: Dictionary = {}

var api: ModApi
## What a dead star makes of its abilities: star_hex.gd, set by dead_star.gd.
var star: Object
## Everything it looks like: hex_fx.gd.
var looks := HexFx.new()
## Whether any rail of this session has marked a body: until then no blow asks for it.
var _marks := false
## The latest leap of each player that owes a blow: a new one in the air takes the place of the old.
var _leaps := {}


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	# What it gives goes by the level (_on_stats). The stat of 0 has the stats computed anew as it comes and goes.
	api.effect({"id": "overdrive", "color": STEEL, "priority": 4, "duration": OVERDRIVE_TIME, "buff": true,
		"stats": {"surface_walk": 0.0}})
	api.effect({"id": "hex_mark", "color": LIGHT, "priority": 3, "duration": MARK_TIME, "tint": 0.3, "buff": false})
	api.effect({"id": "rotary", "color": LIGHT, "priority": 6, "duration": ROTARY_TIME, "buff": true})
	api.projectile({"id": "mortar_shell", "speed": 25.0, "gravity": MORTAR_GRAVITY, "radius": 0.22, "life": 6.0,
		"damage_type": "physical", "effect": "slow", "effect_stacks": MORTAR_SLOW, "effect_duration": MORTAR_SLOW_TIME,
		"splash_radius": MORTAR_RADIUS, "color": STEEL, "hit_sound": "boulder_impact", "mark": "crater",
		"trail_vfx": "hex_shell_trail", "impact_vfx": "hex_mortar_blast", "glow": 0.0, "view": _shell_view})
	looks.register(api)
	_register_abilities()
	_register_items()
	api.character({"id": "hex", "power": BODY_POWER, "color": STEEL, "model": MODEL + ".glb", "size": SIZE, "camera": CAMERA, "camera_height": CAMERA_HEIGHT, "without": ["skill_sprint", "skill_slide", "skill_dash"],
		"items": {"hex_guns": 1, "hex_rail": 1, "hex_mortar": 1, "hex_leap": 1, "surface_grip": 1, "hot_swap": 1,
			"hex_overrun": 1},
		"vfx": {"tracer": "hex_tracer"},
		"rig": {"first": "twin_guns", "step_sound": "hex_step", "attach": looks.attach, "turrets": {"twin_guns": MODEL + "_turret_twin.glb",
			"rail_shot": MODEL + "_turret_rail.glb", "mortar_shot": MODEL + "_turret_mortar.glb",
			"overrun": MODEL + "_turret_rotary.glb"}}})
	api.on("damage.before", _on_damage_before)
	api.on("stats.compute", _on_stats)
	api.on("items.changed", _on_items)
	api.on("player.died", _on_died)
	api.on("enemy.killed", _on_kill, RunFacts.EARLY)  # before a handler that may end the run


func _register_abilities() -> void:
	api.ability({"id": "twin_guns", "attack": true, "hold": true, "bind": "mouse_left", "cooldown": GUN_COOLDOWN,
		"upgrades": GUN_LEVELS,
		"reach": GUN_REACH, "color": STEEL, "use": _use_guns, "play": _play_guns, "preview": "attack", "sound": "hex_shot",
		"facts": [{"name": "damage", "value": GUN_DAMAGE}, {"name": "range", "value": GUN_REACH, "unit": "UNIT_METRES"},
			{"name": "mana_hit", "value": GUN_MANA}, {"name": "through", "value": 0.0, "unit": "%"}]})
	api.ability({"id": "rail_shot", "bind": "mouse_right", "mana_cost": RAIL_MANA, "cooldown": RAIL_COOLDOWN,
		"upgrades": RAIL_LEVELS,
		"reach": RAIL_REACH, "color": LIGHT, "use": _use_rail, "play": _play_rail, "preview": "cast", "sound": "hex_rail",
		"facts": [{"name": "damage", "value": RAIL_DAMAGE}, {"name": "range", "value": RAIL_REACH, "unit": "UNIT_METRES"},
			{"name": "pierce_bonus", "value": 0.0, "unit": "%"}, {"name": "mark", "value": 0.0, "unit": "%"}]})
	api.ability({"id": "mortar_shot", "bind": "C", "mana_cost": MORTAR_MANA, "cooldown": MORTAR_COOLDOWN,
		"reach": MORTAR_REACH, "zone": MORTAR_RADIUS, "color": LIGHT, "effects": {"slow": MORTAR_SLOW},
		"upgrades": MORTAR_LEVELS,
		"use": _use_mortar, "play": _play_mortar, "preview": "cast", "sound": "hex_mortar",
		"facts": [{"name": "damage", "value": MORTAR_DAMAGE},
			{"name": "radius", "value": MORTAR_RADIUS, "unit": "UNIT_METRES"},
			{"name": "range", "value": MORTAR_REACH, "unit": "UNIT_METRES"},
			{"name": "slow_time", "value": MORTAR_SLOW_TIME, "unit": "UNIT_SECONDS"}]})
	api.ability({"id": "wall_leap", "movement": true, "bind": "Q", "mana_cost": LEAP_MANA, "cooldown": LEAP_COOLDOWN,
		"upgrades": LEAP_LEVELS, "color": STEEL, "predict": _predict_leap, "use": _use_leap, "play": _play_leap,
		"sound": "hex_leap",
		"facts": [{"name": "distance", "value": LEAP_SPEED * LEAP_TIME, "unit": "UNIT_METRES"},
			{"name": "barrier", "value": 0.0}, {"name": "blast", "value": 0.0, "damage": true}]})
	api.ability({"id": "overrun", "special": true, "bind": "F", "mana_cost": ULT_MANA, "cooldown": ULT_COOLDOWN,
		"reach": SLAM_RADIUS, "color": LIGHT, "effects": {"stun": 1}, "use": _use_overrun, "play": _play_overrun,
		"preview": "heavy", "sound": "hex_overrun", "upgrades": SLAM_LEVELS,
		"facts": [{"name": "damage", "value": SLAM_DAMAGE},
			{"name": "radius", "value": SLAM_RADIUS, "unit": "UNIT_METRES"},
			{"name": "stun_time", "value": SLAM_STUN, "unit": "UNIT_SECONDS"},
			{"name": "time", "value": ROTARY_TIME, "unit": "UNIT_SECONDS"},
			{"name": "round_damage", "value": ROTARY_DAMAGE, "count": ROTARY_ROUNDS, "damage": true}]})


func _register_items() -> void:
	_item("hex_guns", {"ability": "twin_guns", "values": {"damage": GUN_LEVELS.damage, "mana_hit": GUN_LEVELS.mana_hit}})
	_item("hex_rail", {"ability": "rail_shot", "values": {"damage": RAIL_LEVELS.damage}})
	_item("hex_mortar", {"ability": "mortar_shot", "values": {"damage": MORTAR_LEVELS.damage,
		"radius": MORTAR_LEVELS.radius, "slow": [20.0 * MORTAR_SLOW, 0.0, "%"]}})
	_item("hex_leap", {"ability": "wall_leap", "values": {"distance": LEAP_LEVELS.distance}})
	_item("surface_grip", {"stats": {"surface_walk": 1.0, "move_speed_pct": PACE},
		"growth": {"surface_walk": 0.0, "move_speed_pct": PACE_STEP}, "ends": {"move_speed_pct": PACE + PACE_STEP * PACE_STEPS},
		"values": {"speed": [PACE, PACE_STEP, "%", PACE + PACE_STEP * PACE_STEPS], "damage": HIGH_GROUND_LEVELS, "armor_up": UP_ARMOR_LEVELS,
			"mana_up": UP_MANA_LEVELS}, "triggers": {"tick": up_there}})
	_item("hot_swap", {"values": {"haste": HASTE_LEVELS, "time": OVERDRIVE_LEVELS, "speed": SWAP_SPEED_LEVELS,
		"shot_mana": SHOT_MANA_LEVELS}})
	_item("hex_overrun", {"ability": "overrun", "values": {"damage": SLAM_LEVELS.damage, "radius": SLAM_LEVELS.radius,
		"stun": SLAM_LEVELS.stun_time, "time": [ROTARY_TIME, 0.0, "UNIT_SECONDS"],
		"rounds": ROTARY_ROUNDS, "round": SLAM_LEVELS.round_damage}})


func _item(id: String, d: Dictionary) -> void:
	d.merge({"id": id, "pack": "innate", "rarity": "innate", "hidden": true, "levels": true, "power": POWER[id]})
	api.item(d)


# --- Passives ----------------------------------------------------------------

func _on_damage_before(ctx: Dictionary) -> void:
	var level: int = ctx.world.ref_stacks(ctx.attacker, "surface_grip", "damage") if _hanging(ctx.world, ctx.attacker) else 0
	if level > 0:
		ctx.amount *= 1.0 + (Content.items.surface_grip as ItemDef).value("damage", level) / 100.0
	if _marks:
		ctx.amount *= 1.0 + Effects.power_on(ctx.world, ctx.target, "hex_mark")


## Armor and mana that hold while it is on a wall or a ceiling; also for the variations of the grip (star_hex.gd).
func up_there(t: ItemTriggers.Trigger) -> void:
	var p: Player = t.world.players.get(t.owner.id) if t.is_player() else null
	if p == null:
		return
	var own := {}
	if SurfaceWalk.normal(p.motor) != Vector3.ZERO:
		var armor := t.value("armor_up")
		var mana := t.value("mana_up")
		if armor > 0.0:
			own["armor"] = armor
		if mana > 0.0:
			own["mana_regen"] = mana
	t.world.set_modifier(t.owner, UP_THERE, own)


## What held up there goes with the grip and with the life.
func _on_items(ctx: Dictionary) -> void:
	if int(ctx.after) == 0 and Content.root_of(str(ctx.item)) == "surface_grip":
		ctx.world.set_modifier(ctx.player, UP_THERE, {})


func _on_died(ctx: Dictionary) -> void:
	ctx.world.set_modifier(ctx.player, UP_THERE, {})


## While the hot swap drives it: the attack speed and the speed of its level, on the server and in the prediction.
func _on_stats(ctx: Dictionary) -> void:
	if ctx.enemy or ctx.world == null or ctx.body.get("kind") != "player":
		return
	var p: Player = ctx.world.players.get(ctx.body.id)
	if p == null or not p.effects.has(Effects.index_of("overdrive")):
		return
	var own := p.variation_of("hot_swap")
	if own == "":
		return
	var def: ItemDef = Content.items[own]
	ctx.stats["attack_speed_pct"] = float(ctx.stats.get("attack_speed_pct", 0.0)) + def.value("haste", p.item_level(own, "haste"))
	ctx.stats["move_speed_pct"] = float(ctx.stats.get("move_speed_pct", 0.0)) + def.value("speed", p.item_level(own, "speed"))


## Server: whether it is the machine, on a wall or a ceiling.
func _hanging(world: World, ref: Dictionary) -> bool:
	if ref.get("kind") != "player":
		return false
	var p: Player = world.players.get(ref.id)
	return p != null and SurfaceWalk.normal(p.motor) != Vector3.ZERO and world.ref_variation(ref, "surface_grip") != ""


## What it kills from up there counts for the achievement "hex_heights".
func _on_kill(ctx: Dictionary) -> void:
	if _hanging(ctx.world, ctx.attacker):
		api.count(ctx.attacker.id, "core:hex_high_kills")


## A heavy turret, the one of the item `shot`, fires: the guns come back faster. Told before it strikes.
func _swapped(world: World, caster: Dictionary, shot: String) -> void:
	var own := world.ref_variation(caster, "hot_swap")
	if own == "":
		return
	# A shot that goes off again by itself gives no mana.
	var mana := _swap_value(world, caster, own, "shot_mana")
	if mana > 0.0 and not caster.has("share"):
		world.restore_mana(caster, minf(mana, _shot_cost(world, caster, shot) * SHOT_MANA_MOST))
	if own != "hot_swap":
		star.swapped(world, caster, own, shot)
	var time := _swap_value(world, caster, own, "time")
	if time > 0.0 and (_swap_value(world, caster, own, "haste") > 0.0 or _swap_value(world, caster, own, "speed") > 0.0):
		Effects.apply(world, caster, caster, "overdrive", time, 1.0, 1, own)


## What a shot of this heavy turret costs this player.
func _shot_cost(world: World, caster: Dictionary, shot: String) -> float:
	var p: Player = world.players.get(caster.id)
	var item: ItemDef = Content.items.get(p.variation_of(shot)) if p else null
	if item == null:
		return 0.0
	var def: AbilityDef = Content.abilities[item.ability]
	return Abilities.cost_of(def, p.stats, p.level_of(def.id, "mana_cost"))


## A number of the hot swap in this body's hands, at its level; 0 if it has none of that name.
func _swap_value(world: World, caster: Dictionary, own: String, what: String) -> float:
	return (Content.items[own] as ItemDef).value(what, world.ref_stacks(caster, own, what))


func _rotary_up(p: Player) -> bool:
	return Effects.stacks(p.world, {"kind": "player", "id": p.peer_id}, "rotary") > 0


# --- Guns --------------------------------------------------------------------

func _use_guns(world: World, caster: Dictionary, level: int) -> void:
	var mana := _number("twin_guns", "mana_hit", world.stat_level(caster, "twin_guns", "mana_hit", level))
	if Effects.stacks(world, caster, "rotary") == 0:
		_shoot(world, caster, _number("twin_guns", "damage", world.stat_level(caster, "twin_guns", "damage", level)), false, mana,
			_number("twin_guns", "through", world.stat_level(caster, "twin_guns", "through", level)) / 100.0)
		return
	var damage := _number("overrun", "round_damage", world.ref_level(caster, "overrun", "round_damage"))
	for i in ROTARY_ROUNDS:
		world.after(GUN_COOLDOWN * i / ROTARY_ROUNDS, _shoot.bind(world, caster, damage, true, mana))


## What a number of an ability is at this level.
static func _number(ability: String, what: String, level: int) -> float:
	return (Content.abilities[ability] as AbilityDef).upgrade(what, level)


## through: the share of the damage that goes on to those behind.
func _shoot(world: World, caster: Dictionary, damage: float, rotary: bool, mana: float, through := 0.0) -> void:
	if not world.ref_alive(caster):
		return
	world.counters.shots += 1
	var aim := world.ref_aim(caster)
	var hit := world.shot_ray(caster, aim.origin, aim.dir, GUN_REACH)
	world.objects.strike_ray(world.players.get(caster.id), aim.origin, hit.position)
	# The rotary's rounds name their own look; the guns' is their character's "tracer".
	world.push_event(["shot", caster.id, aim.origin, hit.position] + (["hex_round"] if rotary else []))
	if hit.body.kind == "none":
		return
	if rotary:
		Effects.apply(world, caster, hit.body, "armor_break", -1.0, 1.0, 1, "hex_overrun")
	Combat.deal(world, caster, hit.body, damage, "physical", GUN_PROC if not rotary else GUN_PROC / ROTARY_ROUNDS,
		{"source": "hex_overrun" if rotary else "hex_guns"})
	world.restore_mana(caster, mana if not rotary else mana / ROTARY_ROUNDS)
	if through > 0.0:
		pierce(world, caster, aim.origin, aim.dir, GUN_REACH, hit.body, aim.origin.distance_to(hit.position), damage * through,
			"hex_guns")


## The shot goes on to the enemies behind `first`, which is `near` metres along it, up to a wall or `reach`. It sets
## nothing off.
func pierce(world: World, caster: Dictionary, from: Vector3, way: Vector3, reach: float, first: Dictionary, near: float,
		damage: float, source: String) -> void:
	var far := from.distance_to(CardKit.flight_end(world, from, way, reach))
	var e := world.enemies
	for i in e.size:
		if e.alive[i] == 0 or e.spared(i) or first.kind == "enemy" and first.id == i:
			continue
		if EnemyBody.along(from, way, far, e.pos[i], e.height_of(i), e.radius_of(i)) > near:
			Combat.deal(world, caster, {"kind": "enemy", "id": i}, damage, "physical", 0.0, {"source": source})


func _play_guns(p: Player) -> void:
	if not _rotary_up(p):
		p.fire_turret("twin_guns", 0.55)
		if p.rig:
			p.rig.warm("twin_guns", 0.065)
		if p.is_local:  # the others draw the server's "shot"
			p.world.fx_shot(p, GUN_REACH)
			p.kick_camera(Vector3(3.0, 0.0, randf_range(-1.5, 1.5)))
		return
	if p.rig:
		p.rig.spin_for = 0.5
	var burst := p.create_tween()
	for i in ROTARY_ROUNDS:
		burst.tween_callback(func() -> void:
			p.fire_turret("overrun", 0.4)
			if p.rig:
				p.rig.warm("overrun", 0.028)
			if p.is_local and p.alive:
				p.world.fx_shot(p, GUN_REACH, "hex_round"))
		burst.tween_interval(GUN_COOLDOWN / ROTARY_ROUNDS)


# --- The rail ----------------------------------------------------------------

func _use_rail(world: World, caster: Dictionary, level: int) -> void:
	world.after(SWAP, func() -> void:
		if not world.ref_alive(caster):
			return
		world.counters.shots += 1
		var aim := world.ref_aim(caster)
		var from: Vector3 = aim.origin
		var way: Vector3 = aim.dir
		var p: Player = world.players.get(caster.id)
		var wall := p.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(from, from + way * RAIL_REACH, 1))
		var far := RAIL_REACH if wall.is_empty() else from.distance_to(wall.position)
		world.objects.strike_ray(p, from, from + way * far)
		world.push_event(["shot", caster.id, from, from + way * far, "rail_beam"])
		# The first as the player saw it, the ones behind where they stand.
		var first := world.shot_ray(caster, from, way, far, RAIL_WIDE)
		var hits: Array[Dictionary] = []
		if first.body.kind != "none":
			hits.append(first.body)
		for i in world.enemies.size:
			if world.enemies.alive[i] == 0 or first.enemy == i:
				continue
			if EnemyBody.along(from, way, far, world.enemies.pos[i], world.enemies.height_of(i), world.enemies.radius_of(i),
					RAIL_WIDE) > 0.0:
				hits.append({"kind": "enemy", "id": i})
		# Players of other teams stand in its way like enemies.
		var team := world.team_of(caster.id)
		if team != "":
			for other: Player in world.players.values():
				var body := {"kind": "player", "id": other.peer_id}
				var to := other.middle() - from
				var along := to.dot(way)
				if other.alive and body != first.body and world.team_of(other.peer_id) not in ["", team] and along > 0.0 \
						and along < far and (to - way * along).length() < FriendlyFire.RADIUS * other.size_scale() + RAIL_WIDE:
					hits.append(body)
		if hits.size() >= LINE:
			api.count(caster.id, "core:hex_rail_line")
		_swapped(world, caster, "hex_rail")
		var damage := _number("rail_shot", "damage", world.stat_level(caster, "rail_shot", "damage", level))
		var bonus := _number("rail_shot", "pierce_bonus", world.stat_level(caster, "rail_shot", "pierce_bonus", level)) / 100.0
		var marked := _number("rail_shot", "mark", world.stat_level(caster, "rail_shot", "mark", level)) / 100.0
		if bonus > 0.0:  # the bonus counts from the nearest
			hits.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				return (world.ref_pos(a) - from).dot(way) < (world.ref_pos(b) - from).dot(way))
		var gone := 0
		for body in hits:
			if Combat.deal(world, caster, body, damage * (1.0 + bonus * gone), "physical", 1.0, {"source": "hex_rail"}).is_empty():
				continue
			gone += 1
			if marked > 0.0:
				mark(world, caster, body, marked, "hex_rail"))


## Everything deals `share` more to the body for a while. It does not add up: the stronger mark stands.
func mark(world: World, caster: Dictionary, body: Dictionary, share: float, item: String) -> void:
	if Effects.apply(world, caster, body, "hex_mark", -1.0, share, 1, item):
		_marks = true


func _play_rail(p: Player) -> void:
	p.fire_turret("rail_shot", 2.2, SWAP)
	if p.rig:
		p.rig.brace(1.6, SWAP)
	var root := HexFx.root(p)
	if root:
		Fx.play("hex_rail_charge", root, {"position": p.middle() + Vector3.UP * 0.6 * p.size_scale(), "rig": p.rig,
			"seconds": SWAP, "important": p.is_local})
	if p.is_local:  # the others draw the server's "shot"
		_later(p, SWAP, func() -> void:
			p.world.fx_shot(p, RAIL_REACH, "rail_beam")
			p.kick_camera(Vector3(28.0, randf_range(-6.0, 6.0), 0.0)))


## Runs fn unless the player is dead or gone by then.
func _later(p: Player, seconds: float, fn: Callable) -> void:
	var wait := p.create_tween()
	wait.tween_interval(seconds)
	wait.tween_callback(func() -> void:
		if p.alive:
			fn.call())


# --- The mortar --------------------------------------------------------------

func _use_mortar(world: World, caster: Dictionary, level: int) -> void:
	var at := world.zone_point(caster, MORTAR_REACH)
	world.after(SWAP, func() -> void:
		var p: Player = world.players.get(caster.id)
		if p == null or not p.alive:
			return
		var from := p.middle() + SurfaceWalk.up(p.motor) * 0.7 * p.size_scale()
		var way := at - from
		var time := _shell_time(p, way)
		var velocity := way / time + Vector3.UP * MORTAR_GRAVITY * Dials.of("gravity") * time * 0.5
		world.projectiles.spawn("mortar_shell", caster, from, velocity, _number("mortar_shot", "damage", world.stat_level(caster, "mortar_shot", "damage", level)),
			{"tags": {"source": "hex_mortar"}, "splash": _number("mortar_shot", "radius", world.stat_level(caster, "mortar_shot", "radius", level)),
				"effect_time": _number("mortar_shot", "slow_time", world.stat_level(caster, "mortar_shot", "slow_time", level))})
		_swapped(world, caster, "hex_mortar"))


## Seconds the shell is in the air: high from the ground; from under a ceiling nearly straight.
func _shell_time(p: Player, way: Vector3) -> float:
	return clampf(way.length() / 24.0, 0.8, 1.7) if SurfaceWalk.up(p.motor).y > -0.3 else maxf(way.length() / 40.0, 0.15)


## The shell in flight: a squat mine with a band, studs round it and a light above and below, tumbling.
static func _shell_view(_world: Object, info: Dictionary) -> Node3D:
	var root := Node3D.new()
	var spin := Node3D.new()
	root.add_child(spin)
	for part: Array in _shell(float(info.radius) * 1.5):
		var mi := MeshInstance3D.new()
		mi.mesh = part[0]
		mi.material_override = part[1]
		mi.transform = part[2]
		if part[3] and Settings.values.outlines:
			mi.material_overlay = Palette.outline(false)
		spin.add_child(mi)
	var axis := Vector3(1.0, 0.25, 0.35).normalized()
	spin.tree_entered.connect(func() -> void:
		spin.create_tween().set_loops().tween_method(
			func(turn: float) -> void: spin.basis = Basis(axis, turn), 0.0, TAU, 0.7), CONNECT_ONE_SHOT)
	return root


## [mesh, material, where, outlined] of each part of a shell of radius `r`, made once.
static func _shell(r: float) -> Array:
	if not _shell_parts.has(r):
		var body := SphereMesh.new()
		body.radius = r
		body.height = r * 1.3
		body.radial_segments = 10
		body.rings = 4
		var band := CylinderMesh.new()
		band.top_radius = r * 1.1
		band.bottom_radius = r * 1.1
		band.height = r * 0.24
		band.radial_segments = 10
		band.rings = 0
		var stud := CylinderMesh.new()
		stud.top_radius = r * 0.1
		stud.bottom_radius = r * 0.22
		stud.height = r * 0.5
		stud.radial_segments = 6
		stud.rings = 0
		var lamp := SphereMesh.new()
		lamp.radius = r * 0.26
		lamp.height = r * 0.4
		lamp.radial_segments = 8
		lamp.rings = 3
		var dark := Palette.solid(Color(0.22, 0.26, 0.32))
		var parts: Array = [[body, dark, Transform3D.IDENTITY, true],
			[band, Palette.solid(STEEL * 0.75), Transform3D.IDENTITY, true]]
		for k in 6:
			var out := Basis(Vector3.UP, TAU * k / 6.0) * Vector3.RIGHT
			var across := out.cross(Vector3.UP).normalized()
			var along := Basis(across, out, across.cross(out))
			parts.append([stud, dark, Transform3D(along, out * r * 1.25), true])
		for side: float in [-1.0, 1.0]:
			parts.append([lamp, Palette.glow(LIGHT, 1.6), Transform3D(Basis.IDENTITY, Vector3(0.0, r * 0.62 * side, 0.0)), false])
		_shell_parts[r] = parts
	return _shell_parts[r]


func _play_mortar(p: Player) -> void:
	p.fire_turret("mortar_shot", 2.4, SWAP)
	if p.rig:
		p.rig.brace(1.1, SWAP)
	var root := HexFx.root(p)
	if root == null:
		return
	if p.is_local:  # where it will come down, for the one who fires it
		var at := p.world.zone_point({"kind": "player", "id": p.peer_id}, MORTAR_REACH)
		var way := at - (p.middle() + SurfaceWalk.up(p.motor) * 0.7 * p.size_scale())
		Fx.show("hex_mortar_mark", root, {"position": at, "radius": _number("mortar_shot", "radius", p.level_of("mortar_shot", "radius")),
			"seconds": SWAP + _shell_time(p, way) / maxf(Dials.of("projectile_time"), 0.05)})
	_later(p, SWAP, func() -> void:
		var up := SurfaceWalk.up(p.motor)
		var fallback := p.middle() + up * 0.7 * p.size_scale()
		var muzzle := p.rig.muzzle_transform(fallback) if p.rig else Transform3D(Basis.IDENTITY, fallback)
		var dir := -muzzle.basis.z if p.rig else up
		Fx.play("hex_mortar_fire", root, {"position": muzzle.origin, "dir": dir,
			"ground": p.visual.global_position, "important": p.is_local})
		p.kick_camera(Vector3(20.0, 0.0, randf_range(-6.0, 6.0))))


# --- The leap and the ultimate -----------------------------------------------

## A level makes it longer, not faster: it has to meet every wall on its way.
func _predict_leap(motor: Dictionary, frame: Array, _stats: Dictionary, level: int) -> void:
	SurfaceWalk.leap(motor, PlayerMotor.aim_dir(float(frame[3]), float(frame[4])), LEAP_SPEED,
		_number("wall_leap", "distance", Abilities.predicted_level("wall_leap", "distance", level)) / LEAP_SPEED)


## Server: the shield of a leap, and the blow where it ends.
func _use_leap(world: World, caster: Dictionary, level: int) -> void:
	var shield := _number("wall_leap", "barrier", world.stat_level(caster, "wall_leap", "barrier", level))
	if shield > 0.0:
		# One leap's shield and no more: the next fills it up. One that finds no room adds nothing and renews nothing.
		var room := shield - Barriers.amount(world, caster, "any")
		if room > 0.0:
			Barriers.add(world, caster, room, "any", LEAP_BARRIER_TIME)
	var blow := _number("wall_leap", "blast", world.stat_level(caster, "wall_leap", "blast", level))
	if blow > 0.0:
		after_leap(world, caster, func(p: Player) -> void:
			world.projectiles.explode(caster, true, p.middle(), LEAP_BLOW_RADIUS, blow, "physical", 0.0, STEEL))


## fn.call(player) once, when the leap has come to a surface: a wall, a ceiling or the ground. One blow a landing.
func after_leap(world: World, caster: Dictionary, fn: Callable) -> void:
	_leaps[caster.id] = int(_leaps.get(caster.id, 0)) + 1
	_land(world, caster, fn, LAND_WAIT, _leaps[caster.id])


func _land(world: World, caster: Dictionary, fn: Callable, wait: float, leap: int) -> void:
	var p: Player = world.players.get(caster.id)
	if p == null or not p.alive or _leaps.get(caster.id) != leap:
		return
	if SurfaceWalk.leaping(p.motor) or not p.motor.grounded and SurfaceWalk.normal(p.motor) == Vector3.ZERO:
		if wait > 0.0:
			world.after(LAND_STEP, _land.bind(world, caster, fn, wait - LAND_STEP, leap))
		return
	fn.call(p)


## The legs press down as it goes; the dust, sparks and smear are the rig's to see (src/client/hex_fx.gd).
func _play_leap(p: Player) -> void:
	if p.rig:
		p.rig.jolt(-p.rig.up(), 1.6)


## It rears up, brings its front legs down on everyone round it, and the rotary turret is up.
func _use_overrun(world: World, caster: Dictionary, level: int) -> void:
	world.after(WalkerRig.SLAM_AT, func() -> void:
		var p: Player = world.players.get(caster.id)
		if p == null or not p.alive:
			return
		for body in world.projectiles.explode(caster, true, p.middle(), _number("overrun", "radius", world.stat_level(caster, "overrun", "radius", level)),
				_number("overrun", "damage", world.stat_level(caster, "overrun", "damage", level)), "physical", 0.0, LIGHT, "hex_overrun_burst"):
			Effects.apply(world, caster, body, "stun", _number("overrun", "stun_time", world.stat_level(caster, "overrun", "stun_time", level)), 1.0, 1, "hex_overrun")
		Effects.apply(world, caster, caster, "rotary", ROTARY_TIME, 1.0, 1, "hex_overrun"))


func _play_overrun(p: Player) -> void:
	var radius := _number("overrun", "radius", p.level_of("overrun", "radius"))
	if p.rig:
		p.rig.slam("overrun")
		p.rig.spin_for = ROTARY_TIME + WalkerRig.SLAM_AT
	_later(p, WalkerRig.SLAM_AT, func() -> void:
		var up := SurfaceWalk.normal(p.motor)
		if up == Vector3.ZERO:
			up = Vector3.UP
		var root := HexFx.root(p)
		if root:  # first: a bot has no body drawn to measure from
			var feet := p.visual.global_position + (Vector3.UP - up) * SurfaceWalk.RIDE * p.size_scale() + up * 0.1
			# Its own circle, as wide as what it hurts: it is never left out.
			Fx.show("hex_overrun", root, {"position": feet, "radius": radius, "up": up,
				"dir": PlayerMotor.aim_dir(p.yaw, 0.0), "claws": p.rig.feet(true) if p.rig else []})
		p.kick_camera(Vector3(-45.0, 0.0, 12.0)))
