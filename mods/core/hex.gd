extends RefCounted
## The six-legged machine: runs on walls and ceilings at one brisk pace, stuns whoever comes close with its legs, and for
## a while changes the guns on its back for a heavier turret of its player's choice. Its movement is SurfaceWalk (the
## "surface_walk" stat), its animation WalkerRig (CharacterDef.rig).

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

## What the ultimate puts in the place of the guns. All three fire on the guns' button, cost no mana, and are worth the
## same by docs/balance-units.md (10.1 to 10.3 for the 20 s of a minute they are up): the rotary on one enemy, the rail on
## a line, the mortar on a crowd.
const ROTARY_ROUNDS := 3
const ROTARY_DAMAGE := 3.5
const RAIL_DAMAGE := 50.0
const RAIL_REACH := 120.0
## Metres beside its line at which the rail still catches a body.
const RAIL_WIDE := 0.35
const MORTAR_DAMAGE := 25.0
const MORTAR_RADIUS := 5.0
const MORTAR_REACH := 45.0
const MORTAR_GRAVITY := 20.0
## Seconds between two shots of the rail and of the mortar.
const HEAVY_COOLDOWN := 1.0
## The rail has as many procs a second as the guns: one shot for their six. A shell reaches several at once.
const RAIL_PROC := 0.75
const MORTAR_PROC := 0.5
## Seconds after a shot at which the turret of "overrun_double" goes off again.
const DOUBLE_AFTER := 0.2
## The choices of the ultimate in their order, their turrets on the rig and the effects that say which is up.
const ARMS: Array[String] = ["rotary", "rail", "mortar"]
const ARM_TURRETS := {"rotary": "overrun", "rail": "rail_shot", "mortar": "mortar_shot"}
const ARM_EFFECTS := {"rotary": "rotary", "rail": "hex_rail_up", "mortar": "hex_mortar_up"}
const ARM_TIME := 10.0
const ULT_MANA := 20.0
const ULT_COOLDOWN := 30.0

const STOMP_DAMAGE := 30.0
const STOMP_RADIUS := 7.0
const STOMP_STUN := 1.5
const STOMP_MANA := 15.0
const STOMP_COOLDOWN := 8.0

const LEAP_SPEED := 32.0
const LEAP_TIME := 0.45
const LEAP_MANA := 10.0
const LEAP_COOLDOWN := 4.0

## The blow where a leap ends; only once raised.
const LEAP_BLOW_RADIUS := 3.0
const LEAP_BARRIER_TIME := 3.0
## How often a leap under way is looked at, and how long one is waited for to come down, seconds.
const LAND_STEP := 0.05
const LAND_WAIT := 6.0
## The source of what holds only on a wall or a ceiling (World.set_modifier).
const UP_THERE := "hex_up_there"
## And the armor of the turret that is up.
const PLATED := "hex_plated"

## What grows with a level of each ability and passive: [at level 1, each further level, unit, where it stops]. The
## ability and its card share them. A step is half a level, what the least card of a level gives (StatLevels.points): a
## level is worth about one card (docs/rebalance/levels.md). What starts at 0 does nothing until it is raised.
const GUN_LEVELS := {"damage": [GUN_DAMAGE, 0.2], "mana_hit": [GUN_MANA, 0.025], "through": [0.0, 7.5, "%", 60.0]}
const STOMP_LEVELS := {"damage": [STOMP_DAMAGE, 2.5], "radius": [STOMP_RADIUS, 1.0, "UNIT_METRES", 11.0],
	"stun_time": [STOMP_STUN, 0.1, "UNIT_SECONDS", 2.5], "cooldown": [STOMP_COOLDOWN, -0.3, "UNIT_SECONDS", 5.0]}
const LEAP_LEVELS := {"distance": [LEAP_SPEED * LEAP_TIME, 1.8, "UNIT_METRES", 25.2], "mana_cost": [LEAP_MANA, -1.0, "", 4.0],
	"barrier": [0.0, 5.0], "blast": [0.0, 3.0]}
## arms: percent more damage of all three turrets. armor: while one of them is up.
const OVERRUN_LEVELS := {"arms": [0.0, 5.0, "%"], "time": [ARM_TIME, 0.8, "UNIT_SECONDS", 14.0], "armor": [0.0, 6.0, "", 60.0],
	"cooldown": [ULT_COOLDOWN, -2.0, "UNIT_SECONDS", 18.0]}
const HIGH_GROUND_LEVELS := [HIGH_GROUND, 5.0, "%"]
const UP_ARMOR_LEVELS := [0.0, 2.0]
const UP_MANA_LEVELS := [0.0, 0.2]
## Percent of speed each further copy of the grip adds, and how many of them do: the speed has to have an end.
const PACE_STEP := 7.0
const PACE_STEPS := 20
## What each of its own is worth at its first level (ItemDef.power), and its body without the jump
## (CharacterDef.power): docs/balance-units.md, section 7.
const POWER := {"hex_guns": 12.0, "hex_stomp": 12.5, "hex_leap": 9.0, "surface_grip": 9.5, "hex_overrun": 6.2}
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
## The latest leap of each player that owes a blow: a new one in the air takes the place of the old.
var _leaps := {}


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	# Which turret is up, in the place of the guns (armed).
	for arm in ARMS:
		api.effect({"id": ARM_EFFECTS[arm], "color": LIGHT, "priority": 6, "duration": ARM_TIME, "buff": true})
	api.projectile({"id": "mortar_shell", "speed": 25.0, "gravity": MORTAR_GRAVITY, "radius": 0.22, "life": 6.0,
		"damage_type": "physical", "splash_radius": MORTAR_RADIUS, "color": STEEL, "hit_sound": "boulder_impact", "mark": "crater",
		"trail_vfx": "hex_shell_trail", "impact_vfx": "hex_mortar_blast", "glow": 0.0, "view": _shell_view})
	looks.register(api)
	_register_abilities()
	_register_items()
	api.character({"id": "hex", "power": BODY_POWER, "color": STEEL, "model": MODEL + ".glb", "size": SIZE, "camera": CAMERA, "camera_height": CAMERA_HEIGHT, "without": ["skill_sprint", "skill_slide", "skill_dash"],
		"items": {"hex_guns": 1, "hex_stomp": 1, "hex_leap": 1, "surface_grip": 1, "hex_overrun": 1},
		"vfx": {"tracer": "hex_tracer"},
		"rig": {"first": "twin_guns", "step_sound": "hex_step", "attach": looks.attach, "turrets": {"twin_guns": MODEL + "_turret_twin.glb",
			"rail_shot": MODEL + "_turret_rail.glb", "mortar_shot": MODEL + "_turret_mortar.glb",
			"overrun": MODEL + "_turret_rotary.glb"}}})
	api.on("damage.before", _on_damage_before)
	api.on("ability.check", _on_check)
	api.on("items.changed", _on_items)
	api.on("player.died", _on_died)
	api.on("enemy.killed", _on_kill, RunFacts.EARLY)  # before a handler that may end the run


func _register_abilities() -> void:
	api.ability({"id": "twin_guns", "attack": true, "hold": true, "bind": "mouse_left", "cooldown": GUN_COOLDOWN,
		"upgrades": GUN_LEVELS,
		"reach": GUN_REACH, "color": STEEL, "use": _use_guns, "play": _play_guns, "preview": "attack",
		"facts": [{"name": "damage", "value": GUN_DAMAGE}, {"name": "range", "value": GUN_REACH, "unit": "UNIT_METRES"},
			{"name": "mana_hit", "value": GUN_MANA}, {"name": "through", "value": 0.0, "unit": "%"}]})
	api.ability({"id": "stomp", "bind": "mouse_right", "mana_cost": STOMP_MANA, "cooldown": STOMP_COOLDOWN,
		"reach": STOMP_RADIUS, "color": LIGHT, "effects": {"stun": 1}, "upgrades": STOMP_LEVELS,
		"use": _use_stomp, "play": _play_stomp, "preview": "heavy", "sound": "hex_overrun",
		"facts": [{"name": "damage", "value": STOMP_DAMAGE},
			{"name": "radius", "value": STOMP_RADIUS, "unit": "UNIT_METRES"},
			{"name": "stun_time", "value": STOMP_STUN, "unit": "UNIT_SECONDS"}]})
	api.ability({"id": "wall_leap", "movement": true, "bind": "Q", "mana_cost": LEAP_MANA, "cooldown": LEAP_COOLDOWN,
		"upgrades": LEAP_LEVELS, "color": STEEL, "predict": _predict_leap, "use": _use_leap, "play": _play_leap,
		"sound": "hex_leap",
		"facts": [{"name": "distance", "value": LEAP_SPEED * LEAP_TIME, "unit": "UNIT_METRES"},
			{"name": "barrier", "value": 0.0}, {"name": "blast", "value": 0.0, "damage": true}]})
	api.ability({"id": "overrun", "special": true, "bind": "F", "mana_cost": ULT_MANA, "cooldown": ULT_COOLDOWN,
		"reach": MORTAR_REACH, "color": LIGHT, "use": _use_overrun, "play": play_arms, "preview": "cast",
		"sound": "hex_swap", "upgrades": OVERRUN_LEVELS, "choices": arm_choices(),
		"facts": [{"name": "time", "value": ARM_TIME, "unit": "UNIT_SECONDS"},
			{"name": "rotary", "value": ROTARY_DAMAGE, "count": ROTARY_ROUNDS, "damage": true},
			{"name": "rail", "value": RAIL_DAMAGE, "damage": true}, {"name": "mortar", "value": MORTAR_DAMAGE, "damage": true},
			{"name": "arms", "value": 0.0, "unit": "%"}, {"name": "armor", "value": 0.0}]})


## The turrets as the ultimate offers them (AbilityDef.choices); its variation that keeps them asks for them too.
static func arm_choices() -> Array:
	return ARMS.map(func(arm: String) -> Dictionary:
		return {"id": arm, "name_key": "ABILITY_OVERRUN_" + arm.to_upper() + "_NAME", "icon": "effect_" + ARM_EFFECTS[arm]})


func _register_items() -> void:
	_item("hex_guns", {"ability": "twin_guns", "values": {"damage": GUN_LEVELS.damage, "mana_hit": GUN_LEVELS.mana_hit}})
	_item("hex_stomp", {"ability": "stomp", "values": {"damage": STOMP_LEVELS.damage, "radius": STOMP_LEVELS.radius,
		"stun": STOMP_LEVELS.stun_time}})
	_item("hex_leap", {"ability": "wall_leap", "values": {"distance": LEAP_LEVELS.distance}})
	_item("surface_grip", {"stats": {"surface_walk": 1.0, "move_speed_pct": PACE},
		"growth": {"surface_walk": 0.0, "move_speed_pct": PACE_STEP}, "ends": {"move_speed_pct": PACE + PACE_STEP * PACE_STEPS},
		"values": {"speed": [PACE, PACE_STEP, "%", PACE + PACE_STEP * PACE_STEPS], "damage": HIGH_GROUND_LEVELS, "armor_up": UP_ARMOR_LEVELS,
			"mana_up": UP_MANA_LEVELS}, "triggers": {"tick": up_there}})
	_item("hex_overrun", {"ability": "overrun", "triggers": {"hit": shell_hit, "tick": plated}, "values": {"time": OVERRUN_LEVELS.time,
		"rounds": ROTARY_ROUNDS, "round": ROTARY_DAMAGE, "rail": RAIL_DAMAGE, "mortar": MORTAR_DAMAGE,
		"radius": [MORTAR_RADIUS, 0.0, "UNIT_METRES"], "arms": OVERRUN_LEVELS.arms, "armor": OVERRUN_LEVELS.armor}})


func _item(id: String, d: Dictionary) -> void:
	d.merge({"id": id, "pack": "innate", "rarity": "innate", "hidden": true, "levels": true, "power": POWER[id]})
	api.item(d)


# --- Passives ----------------------------------------------------------------

func _on_damage_before(ctx: Dictionary) -> void:
	var level: int = ctx.world.ref_stacks(ctx.attacker, "surface_grip", "damage") if _hanging(ctx.world, ctx.attacker) else 0
	if level > 0:
		ctx.amount *= 1.0 + (Content.items.surface_grip as ItemDef).value("damage", level) / 100.0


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
	ctx.world.set_modifier(ctx.player, PLATED, {})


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


# --- The turret that is up ---------------------------------------------------

## Which turret is up in the place of the guns: one of ARMS, "" for none. On the server and on every client.
static func armed(p: Player) -> String:
	for arm in ARMS:
		if p != null and p.effects.has(Effects.index_of(ARM_EFFECTS[arm])):
			return arm
	return ""


static func _caster(world: World, caster: Dictionary) -> Player:
	return world.players.get(caster.id) if caster.kind == "player" else null


## The rail and the mortar have a pace of their own on the guns' button, whatever the guns have become; attack speed
## quickens it like theirs.
func _on_check(ctx: Dictionary) -> void:
	if (Content.abilities[ctx.ability] as AbilityDef).root() != "twin_guns":
		return
	var arm := armed(ctx.body)
	if arm != "":
		ctx.cooldown = GUN_COOLDOWN if arm == "rotary" else HEAVY_COOLDOWN


## The ultimate this body has (it may be a variation) and a number of it, at its level.
func _ult_value(world: World, caster: Dictionary, what: String) -> float:
	var own := world.ref_variation(caster, "hex_overrun")
	return (Content.items[own] as ItemDef).value(what, world.ref_stacks(caster, own, what)) if own != "" else 0.0


## One shot of the turret that is up, in the place of a shot of the guns or of what a dead star has made of them.
func fire_arm(world: World, caster: Dictionary, arm: String) -> void:
	_fire(world, caster, arm)
	if caster.has("share") or world.ref_variation(caster, "hex_overrun") != "overrun_double":
		return
	# That variation's turret goes off once more by itself (star_hex.gd).
	var again := {"kind": caster.kind, "id": caster.id, "share": _ult_value(world, caster, "share") / 100.0}
	world.after(DOUBLE_AFTER, _fire.bind(world, again, arm))


func _fire(world: World, caster: Dictionary, arm: String) -> void:
	var more := 1.0 + _ult_value(world, caster, "arms") / 100.0
	var mana := 0.0 if caster.has("share") else _gun_mana(world, caster)
	match arm:
		"rotary":
			for i in ROTARY_ROUNDS:
				world.after(GUN_COOLDOWN * i / ROTARY_ROUNDS, _shoot.bind(world, caster, ROTARY_DAMAGE * more, true, mana * GUN_COOLDOWN))
		"rail":
			_shoot_rail(world, caster, RAIL_DAMAGE * more, mana * HEAVY_COOLDOWN)
		"mortar":
			_shoot_mortar(world, caster, MORTAR_DAMAGE * more)


## The mana the guns bring in a second of hits, whatever they are by now: any turret that is up brings as much.
func _gun_mana(world: World, caster: Dictionary) -> float:
	var guns := world.ref_variation(caster, "hex_guns")
	if guns == "":
		return 0.0
	var def: ItemDef = Content.items[guns]
	return def.value("mana_hit", world.ref_stacks(caster, guns, "mana_hit")) / (Content.abilities[def.ability] as AbilityDef).cooldown


## What its damage is told as: the ultimate it has.
static func _ult(world: World, caster: Dictionary) -> String:
	var own := world.ref_variation(caster, "hex_overrun")
	return own if own != "" else "hex_overrun"


## What a shot of it looks like to the one who fires it and to the others.
func play_arm(p: Player, arm: String) -> void:
	match arm:
		"rotary":
			_play_rotary(p)
		"rail":
			_play_rail(p)
		"mortar":
			_play_mortar(p)


## The sound of a shot is its turret's, so the guns' ability names none.
static func sound(p: Player, id: String) -> void:
	if p.is_local:
		Sfx.play(id)
	else:
		Sfx.play_at(id, p.middle())


## Armor while a turret is up.
func plated(t: ItemTriggers.Trigger) -> void:
	var p: Player = t.world.players.get(t.owner.id) if t.is_player() else null
	if p == null:
		return
	var armor := t.value("armor") if armed(p) != "" else 0.0
	t.world.set_modifier(t.owner, PLATED, {"armor": armor} if armor > 0.0 else {})


## A shell that hurts somebody gives the mana the guns would have brought meanwhile, once however many it takes.
func shell_hit(t: ItemTriggers.Trigger) -> void:
	if t.source == t.item.id and t.is_player() and armed(t.world.players.get(t.owner.id)) == "mortar" \
			and CardKit.rested(t, "shell", DOUBLE_AFTER * 2.0):
		t.world.restore_mana(t.owner, _gun_mana(t.world, t.owner) * HEAVY_COOLDOWN)


# --- Guns --------------------------------------------------------------------

func _use_guns(world: World, caster: Dictionary, level: int) -> void:
	var arm := armed(_caster(world, caster))
	if arm != "":
		fire_arm(world, caster, arm)
		return
	var mana := _number("twin_guns", "mana_hit", world.stat_level(caster, "twin_guns", "mana_hit", level))
	_shoot(world, caster, _number("twin_guns", "damage", world.stat_level(caster, "twin_guns", "damage", level)), false, mana,
		_number("twin_guns", "through", world.stat_level(caster, "twin_guns", "through", level)) / 100.0)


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
		Effects.apply(world, caster, hit.body, "armor_break", -1.0, 1.0, 1, _ult(world, caster))
	Combat.deal(world, caster, hit.body, damage, "physical", GUN_PROC if not rotary else GUN_PROC / ROTARY_ROUNDS,
		{"source": _ult(world, caster) if rotary else "hex_guns"})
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
	var arm := armed(p)
	if arm != "":
		play_arm(p, arm)
		return
	sound(p, "hex_shot")
	p.fire_turret("twin_guns", 0.55)
	if p.rig:
		p.rig.warm("twin_guns", 0.065)
	if p.is_local:  # the others draw the server's "shot"
		p.world.fx_shot(p, GUN_REACH)
		p.kick_camera(Vector3(3.0, 0.0, randf_range(-1.5, 1.5)))


func _play_rotary(p: Player) -> void:
	sound(p, "hex_shot")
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

func _shoot_rail(world: World, caster: Dictionary, damage: float, mana: float) -> void:
	var p := _caster(world, caster)
	if p == null or not p.alive:
		return
	world.counters.shots += 1
	var aim := world.ref_aim(caster)
	var from: Vector3 = aim.origin
	var way: Vector3 = aim.dir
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
	for body in hits:
		Combat.deal(world, caster, body, damage, "physical", RAIL_PROC, {"source": _ult(world, caster)})
	if not hits.is_empty() and mana > 0.0:
		world.restore_mana(caster, mana)


func _play_rail(p: Player) -> void:
	p.fire_turret("rail_shot", 2.2)
	if p.rig:
		p.rig.brace(1.2)
	if p.is_local:  # the others draw the server's "shot"
		p.world.fx_shot(p, RAIL_REACH, "rail_beam")
		p.kick_camera(Vector3(20.0, randf_range(-5.0, 5.0), 0.0))
	sound(p, "hex_rail")


## Runs fn unless the player is dead or gone by then.
func _later(p: Player, seconds: float, fn: Callable) -> void:
	var wait := p.create_tween()
	wait.tween_interval(seconds)
	wait.tween_callback(func() -> void:
		if p.alive:
			fn.call())


# --- The mortar --------------------------------------------------------------

func _shoot_mortar(world: World, caster: Dictionary, damage: float) -> void:
	var p := _caster(world, caster)
	if p == null or not p.alive:
		return
	world.counters.shots += 1
	var from := p.middle() + SurfaceWalk.up(p.motor) * 0.7 * p.size_scale()
	var way := world.zone_point(caster, MORTAR_REACH) - from
	var time := _shell_time(p, way)
	var velocity := way / time + Vector3.UP * MORTAR_GRAVITY * Dials.of("gravity") * time * 0.5
	world.projectiles.spawn("mortar_shell", caster, from, velocity, damage,
		{"tags": {"source": _ult(world, caster)}, "splash": MORTAR_RADIUS, "proc": MORTAR_PROC})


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
	p.fire_turret("mortar_shot", 2.4)
	if p.rig:
		p.rig.brace(0.9)
	sound(p, "hex_mortar")
	var root := HexFx.root(p)
	if root == null:
		return
	var up := SurfaceWalk.up(p.motor)
	var from := p.middle() + up * 0.7 * p.size_scale()
	if p.is_local:  # where it will come down, for the one who fires it
		var at := p.world.zone_point({"kind": "player", "id": p.peer_id}, MORTAR_REACH)
		Fx.show("hex_mortar_mark", root, {"position": at, "radius": MORTAR_RADIUS,
			"seconds": _shell_time(p, at - from) / maxf(Dials.of("projectile_time"), 0.05)})
	var muzzle := p.rig.muzzle_transform(from) if p.rig else Transform3D(Basis.IDENTITY, from)
	Fx.play("hex_mortar_fire", root, {"position": muzzle.origin, "dir": -muzzle.basis.z if p.rig else up,
		"ground": p.visual.global_position, "important": p.is_local})
	p.kick_camera(Vector3(14.0, 0.0, randf_range(-4.0, 4.0)))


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


# --- The stomp and the ultimate ----------------------------------------------

## It rears up and brings its front legs down on everyone round it.
func _use_stomp(world: World, caster: Dictionary, level: int) -> void:
	world.after(WalkerRig.SLAM_AT, func() -> void:
		var p := _caster(world, caster)
		if p == null or not p.alive:
			return
		for body in world.projectiles.explode(caster, true, p.middle(), _number("stomp", "radius", world.stat_level(caster, "stomp", "radius", level)),
				_number("stomp", "damage", world.stat_level(caster, "stomp", "damage", level)), "physical", 0.5, LIGHT, "hex_overrun_burst"):
			Effects.apply(world, caster, body, "stun", _number("stomp", "stun_time", world.stat_level(caster, "stomp", "stun_time", level)), 1.0, 1, "hex_stomp"))


func _play_stomp(p: Player) -> void:
	show_stomp(p, _number("stomp", "radius", p.level_of("stomp", "radius")))


## The legs come down in a circle of this radius.
func show_stomp(p: Player, radius: float) -> void:
	if p.rig:
		p.rig.slam()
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


func _use_overrun(world: World, caster: Dictionary, level: int) -> void:
	raise_arm(world, caster, "overrun", "hex_overrun", _number("overrun", "time", world.stat_level(caster, "overrun", "time", level)))


## The turret its player chose takes the place of the guns for so long. One at a time: what was up goes down.
func raise_arm(world: World, caster: Dictionary, ability: String, item: String, time: float) -> void:
	var p := _caster(world, caster)
	if p == null:
		return
	var arm := ARMS[p.choice_of(ability)]
	for other in ARMS:
		if other != arm:
			p.end_effect(Effects.index_of(ARM_EFFECTS[other]))
	Effects.apply(world, caster, caster, ARM_EFFECTS[arm], time, 1.0, 1, item)


func play_arms(p: Player) -> void:
	var ability := p.variation_of("hex_overrun")
	var def: ItemDef = Content.items.get(ability)
	var turret: String = ARM_TURRETS[ARMS[p.choice_of(def.ability if def else "overrun")]]
	# The others learn the choice with the effect, a moment later: then the rig changes by itself (hex_fx.gd).
	var gear := p.rig.get_node_or_null("WalkerGear") as HexFx.Gear if p.rig else null
	if gear and p.is_local:
		gear.raise(turret)
	p.kick_camera(Vector3(-8.0, 0.0, 3.0))
