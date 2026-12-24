extends RefCounted
## The six-legged machine: runs on walls and ceilings at one brisk pace, and changes the turret on its back for every
## weapon. Its movement is SurfaceWalk (the "surface_walk" stat), its animation WalkerRig (CharacterDef.rig).

const MODEL := "models/spider_robot"
## Its body next to an ordinary one (CharacterDef.size); its strength is that of anyone.
const SIZE := 0.595
const WalkerFx := preload("res://src/client/walker_fx.gd")

## Faster than others walk, slower than they sprint: it has no sprint and no slide.
const PACE := 40.0
## More damage while it hangs on a wall or a ceiling, percent.
const HIGH_GROUND := 25.0
## A rail shot through this many is a deed (the achievement "walker_line").
const LINE := 4

const GUN_DAMAGE := 9.0
const GUN_REACH := 90.0
const GUN_COOLDOWN := 0.15
const GUN_MANA := 0.4
const RAIL_DAMAGE := 70.0
const RAIL_REACH := 120.0
const RAIL_MANA := 10.0
const RAIL_COOLDOWN := 1.6
## Metres beside its line at which the rail still catches a body.
const RAIL_WIDE := 0.35
const MORTAR_DAMAGE := 60.0
const MORTAR_RADIUS := 5.0
const MORTAR_REACH := 45.0
const MORTAR_MANA := 15.0
const MORTAR_COOLDOWN := 6.0
const MORTAR_GRAVITY := 20.0
const MORTAR_SLOW := 2
const MORTAR_SLOW_TIME := 3.0
## Seconds the next turret takes to come up before a heavy shot.
const SWAP := WalkerRig.SWAP_TIME

const LEAP_SPEED := 32.0
const LEAP_TIME := 0.45
const LEAP_MANA := 10.0
const LEAP_COOLDOWN := 4.0

const OVERDRIVE := 30.0
const OVERDRIVE_TIME := 3.0

const SLAM_DAMAGE := 60.0
const SLAM_RADIUS := 7.0
const SLAM_STUN := 1.5
const ROTARY_TIME := 7.0
const ROTARY_ROUNDS := 3
const ROTARY_DAMAGE := 7.0
const ULT_MANA := 20.0
const ULT_COOLDOWN := 30.0

const STEEL := Color(0.62, 0.76, 0.88)
const LIGHT := Color(0.55, 0.88, 1.0)
## radius -> _shell()
static var _shell_parts: Dictionary = {}

var api: ModApi
## Everything it looks like: walker_fx.gd.
var looks := WalkerFx.new()


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	api.effect({"id": "overdrive", "color": STEEL, "priority": 4, "duration": OVERDRIVE_TIME, "attack_speed_pct": OVERDRIVE})
	api.effect({"id": "rotary", "color": LIGHT, "priority": 6, "duration": ROTARY_TIME, "buff": true})
	api.projectile({"id": "mortar_shell", "speed": 25.0, "gravity": MORTAR_GRAVITY, "radius": 0.22, "life": 6.0,
		"damage_type": "physical", "effect": "slow", "effect_stacks": MORTAR_SLOW, "effect_duration": MORTAR_SLOW_TIME,
		"splash_radius": MORTAR_RADIUS, "color": STEEL, "hit_sound": "boulder_impact", "mark": "crater",
		"trail_vfx": "walker_shell_trail", "impact_vfx": "walker_mortar_blast", "glow": 0.0, "view": _shell_view})
	looks.register(api)
	_register_abilities()
	_register_items()
	api.character({"id": "walker", "color": STEEL, "model": MODEL + ".glb", "size": SIZE, "without": ["skill_sprint", "skill_slide", "skill_dash"],
		"items": {"walker_guns": 1, "walker_rail": 1, "walker_mortar": 1, "walker_leap": 1, "surface_grip": 1, "hot_swap": 1,
			"walker_overrun": 1},
		"vfx": {"tracer": "walker_tracer"},
		"rig": {"first": "twin_guns", "step_sound": "walker_step", "attach": looks.attach, "turrets": {"twin_guns": MODEL + "_turret_twin.glb",
			"rail_shot": MODEL + "_turret_rail.glb", "mortar_shot": MODEL + "_turret_mortar.glb",
			"overrun": MODEL + "_turret_rotary.glb"}}})
	api.on("damage.before", _on_damage_before)
	api.on("enemy.killed", _on_kill, RunFacts.EARLY)  # before a handler that may end the run


func _register_abilities() -> void:
	api.ability({"id": "twin_guns", "attack": true, "hold": true, "bind": "mouse_left", "cooldown": GUN_COOLDOWN,
		"reach": GUN_REACH, "color": STEEL, "use": _use_guns, "play": _play_guns, "preview": "attack", "sound": "walker_shot",
		"facts": [{"name": "damage", "value": GUN_DAMAGE}, {"name": "range", "value": GUN_REACH, "unit": "UNIT_METRES"},
			{"name": "mana_hit", "value": GUN_MANA}]})
	api.ability({"id": "rail_shot", "bind": "mouse_right", "mana_cost": RAIL_MANA, "cooldown": RAIL_COOLDOWN,
		"reach": RAIL_REACH, "color": LIGHT, "use": _use_rail, "play": _play_rail, "preview": "cast", "sound": "walker_rail",
		"facts": [{"name": "damage", "value": RAIL_DAMAGE}, {"name": "range", "value": RAIL_REACH, "unit": "UNIT_METRES"}]})
	api.ability({"id": "mortar_shot", "bind": "C", "mana_cost": MORTAR_MANA, "cooldown": MORTAR_COOLDOWN,
		"reach": MORTAR_REACH, "zone": MORTAR_RADIUS, "color": LIGHT, "effects": {"slow": MORTAR_SLOW},
		"use": _use_mortar, "play": _play_mortar, "preview": "cast", "sound": "walker_mortar",
		"facts": [{"name": "damage", "value": MORTAR_DAMAGE},
			{"name": "radius", "value": MORTAR_RADIUS, "unit": "UNIT_METRES"},
			{"name": "range", "value": MORTAR_REACH, "unit": "UNIT_METRES"},
			{"name": "slow_time", "value": MORTAR_SLOW_TIME, "unit": "UNIT_SECONDS"}]})
	api.ability({"id": "wall_leap", "movement": true, "bind": "Q", "mana_cost": LEAP_MANA, "cooldown": LEAP_COOLDOWN,
		"charges_per_extra_copy": 1, "color": STEEL, "predict": _predict_leap, "play": _play_leap, "sound": "walker_leap",
		"facts": [{"name": "distance", "value": LEAP_SPEED * LEAP_TIME, "unit": "UNIT_METRES"}]})
	api.ability({"id": "overrun", "special": true, "bind": "F", "mana_cost": ULT_MANA, "cooldown": ULT_COOLDOWN,
		"reach": SLAM_RADIUS, "color": LIGHT, "effects": {"stun": 1}, "use": _use_overrun, "play": _play_overrun,
		"preview": "heavy", "sound": "walker_overrun",
		"facts": [{"name": "damage", "value": SLAM_DAMAGE},
			{"name": "radius", "value": SLAM_RADIUS, "unit": "UNIT_METRES"},
			{"name": "stun_time", "value": SLAM_STUN, "unit": "UNIT_SECONDS"},
			{"name": "time", "value": ROTARY_TIME, "unit": "UNIT_SECONDS"},
			{"name": "round_damage", "value": ROTARY_DAMAGE, "count": ROTARY_ROUNDS, "damage": true}]})


func _register_items() -> void:
	_item("walker_guns", {"ability": "twin_guns", "values": {"damage": GUN_DAMAGE, "mana": GUN_MANA}})
	_item("walker_rail", {"ability": "rail_shot", "values": {"damage": RAIL_DAMAGE}})
	_item("walker_mortar", {"ability": "mortar_shot", "values": {"damage": MORTAR_DAMAGE,
		"radius": [MORTAR_RADIUS, 0.0, "UNIT_METRES"], "slow": [20.0 * MORTAR_SLOW, 0.0, "%"]}})
	_item("walker_leap", {"ability": "wall_leap", "values": {"distance": [LEAP_SPEED * LEAP_TIME, 0.0, "UNIT_METRES"]}})
	_item("surface_grip", {"stats": {"surface_walk": 1.0, "move_speed_pct": PACE},
		"values": {"speed": [PACE, 0.0, "%"], "damage": [HIGH_GROUND, 0.0, "%"]}})
	_item("hot_swap", {"values": {"speed": [OVERDRIVE, 0.0, "%"], "time": [OVERDRIVE_TIME, 0.0, "UNIT_SECONDS"]}})
	_item("walker_overrun", {"ability": "overrun", "values": {"damage": SLAM_DAMAGE, "radius": [SLAM_RADIUS, 0.0, "UNIT_METRES"],
		"stun": [SLAM_STUN, 0.0, "UNIT_SECONDS"], "time": [ROTARY_TIME, 0.0, "UNIT_SECONDS"],
		"rounds": ROTARY_ROUNDS, "round": ROTARY_DAMAGE}})


func _item(id: String, d: Dictionary) -> void:
	d.merge({"id": id, "pack": "innate", "rarity": "innate", "hidden": true})
	api.item(d)


# --- Passives ----------------------------------------------------------------

func _on_damage_before(ctx: Dictionary) -> void:
	if _hanging(ctx.world, ctx.attacker):
		ctx.amount *= 1.0 + HIGH_GROUND / 100.0


## Server: whether it is the machine, on a wall or a ceiling.
func _hanging(world: World, ref: Dictionary) -> bool:
	if ref.get("kind") != "player":
		return false
	var p: Player = world.players.get(ref.id)
	return p != null and SurfaceWalk.normal(p.motor) != Vector3.ZERO and world.ref_stacks(ref, "surface_grip") > 0


## What it kills from up there counts for the achievement "walker_heights".
func _on_kill(ctx: Dictionary) -> void:
	if _hanging(ctx.world, ctx.attacker):
		api.count(ctx.attacker.id, "core:walker_high_kills")


## A heavy turret has fired: the guns come back faster.
func _swapped(world: World, caster: Dictionary) -> void:
	if world.ref_stacks(caster, "hot_swap") > 0:
		Effects.apply(world, caster, caster, "overdrive", -1.0, 1.0, 1, "hot_swap")


func _rotary_up(p: Player) -> bool:
	return Effects.stacks(p.world, {"kind": "player", "id": p.peer_id}, "rotary") > 0


# --- Guns --------------------------------------------------------------------

func _use_guns(world: World, caster: Dictionary, _stacks: int) -> void:
	if Effects.stacks(world, caster, "rotary") == 0:
		_shoot(world, caster, GUN_DAMAGE, false)
		return
	for i in ROTARY_ROUNDS:
		world.after(GUN_COOLDOWN * i / ROTARY_ROUNDS, _shoot.bind(world, caster, ROTARY_DAMAGE, true))


func _shoot(world: World, caster: Dictionary, damage: float, rotary: bool) -> void:
	if not world.ref_alive(caster):
		return
	world.counters.shots += 1
	var aim := world.ref_aim(caster)
	var hit := world.shot_ray(caster, aim.origin, aim.dir, GUN_REACH)
	world.objects.strike_ray(world.players.get(caster.id), aim.origin, hit.position)
	# The rotary's rounds name their own look; the guns' is their character's "tracer".
	world.push_event(["shot", caster.id, aim.origin, hit.position] + (["walker_round"] if rotary else []))
	if hit.body.kind == "none":
		return
	if rotary:
		Effects.apply(world, caster, hit.body, "armor_break", -1.0, 1.0, 1, "walker_overrun")
	Combat.deal(world, caster, hit.body, damage, "physical", 1.0 if not rotary else 1.0 / ROTARY_ROUNDS,
		{"source": "walker_overrun" if rotary else "walker_guns"})
	world.restore_mana(caster, GUN_MANA if not rotary else GUN_MANA / ROTARY_ROUNDS)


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
				p.world.fx_shot(p, GUN_REACH, "walker_round"))
		burst.tween_interval(GUN_COOLDOWN / ROTARY_ROUNDS)


# --- The rail ----------------------------------------------------------------

func _use_rail(world: World, caster: Dictionary, _stacks: int) -> void:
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
			api.count(caster.id, "core:walker_rail_line")
		for body in hits:
			Combat.deal(world, caster, body, RAIL_DAMAGE, "physical", 1.0, {"source": "walker_rail"})
		_swapped(world, caster))


func _play_rail(p: Player) -> void:
	p.fire_turret("rail_shot", 2.2, SWAP)
	if p.rig:
		p.rig.brace(1.6, SWAP)
	var root := WalkerFx.root(p)
	if root:
		Fx.play("walker_rail_charge", root, {"position": p.middle() + Vector3.UP * 0.6 * p.size_scale(), "rig": p.rig,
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

func _use_mortar(world: World, caster: Dictionary, _stacks: int) -> void:
	var at := world.zone_point(caster, MORTAR_REACH)
	world.after(SWAP, func() -> void:
		var p: Player = world.players.get(caster.id)
		if p == null or not p.alive:
			return
		var from := p.middle() + SurfaceWalk.up(p.motor) * 0.7 * p.size_scale()
		var way := at - from
		var time := _shell_time(p, way)
		var velocity := way / time + Vector3.UP * MORTAR_GRAVITY * Dials.of("gravity") * time * 0.5
		world.projectiles.spawn("mortar_shell", caster, from, velocity, MORTAR_DAMAGE, {"tags": {"source": "walker_mortar"}})
		_swapped(world, caster))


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
	var root := WalkerFx.root(p)
	if root == null:
		return
	if p.is_local:  # where it will come down, for the one who fires it
		var at := p.world.zone_point({"kind": "player", "id": p.peer_id}, MORTAR_REACH)
		var way := at - (p.middle() + SurfaceWalk.up(p.motor) * 0.7 * p.size_scale())
		Fx.show("walker_mortar_mark", root, {"position": at, "radius": MORTAR_RADIUS,
			"seconds": SWAP + _shell_time(p, way) / maxf(Dials.of("projectile_time"), 0.05)})
	_later(p, SWAP, func() -> void:
		var up := SurfaceWalk.up(p.motor)
		var fallback := p.middle() + up * 0.7 * p.size_scale()
		var muzzle := p.rig.muzzle_transform(fallback) if p.rig else Transform3D(Basis.IDENTITY, fallback)
		var dir := -muzzle.basis.z if p.rig else up
		Fx.play("walker_mortar_fire", root, {"position": muzzle.origin, "dir": dir,
			"ground": p.visual.global_position, "important": p.is_local})
		p.kick_camera(Vector3(20.0, 0.0, randf_range(-6.0, 6.0))))


# --- The leap and the ultimate -----------------------------------------------

func _predict_leap(motor: Dictionary, frame: Array, _stats: Dictionary, _stacks: int) -> void:
	SurfaceWalk.leap(motor, PlayerMotor.aim_dir(float(frame[3]), float(frame[4])), LEAP_SPEED, LEAP_TIME)


## The legs press down as it goes; the dust, sparks and smear are the rig's to see (src/client/walker_fx.gd).
func _play_leap(p: Player) -> void:
	if p.rig:
		p.rig.jolt(-p.rig.up(), 1.6)


## It rears up, brings its front legs down on everyone round it, and the rotary turret is up.
func _use_overrun(world: World, caster: Dictionary, _stacks: int) -> void:
	world.after(WalkerRig.SLAM_AT, func() -> void:
		var p: Player = world.players.get(caster.id)
		if p == null or not p.alive:
			return
		for body in world.projectiles.explode(caster, true, p.middle(), SLAM_RADIUS, SLAM_DAMAGE, "physical", 0.0, LIGHT,
				"walker_overrun_burst"):
			Effects.apply(world, caster, body, "stun", SLAM_STUN, 1.0, 1, "walker_overrun")
		Effects.apply(world, caster, caster, "rotary", ROTARY_TIME, 1.0, 1, "walker_overrun"))


func _play_overrun(p: Player) -> void:
	if p.rig:
		p.rig.slam("overrun")
		p.rig.spin_for = ROTARY_TIME + WalkerRig.SLAM_AT
	_later(p, WalkerRig.SLAM_AT, func() -> void:
		var up := SurfaceWalk.normal(p.motor)
		if up == Vector3.ZERO:
			up = Vector3.UP
		var root := WalkerFx.root(p)
		if root:  # first: a bot has no body drawn to measure from
			var feet := p.visual.global_position + (Vector3.UP - up) * SurfaceWalk.RIDE * p.size_scale() + up * 0.1
			# Its own circle, as wide as what it hurts: it is never left out.
			Fx.show("walker_overrun", root, {"position": feet, "radius": SLAM_RADIUS, "up": up,
				"dir": PlayerMotor.aim_dir(p.yaw, 0.0), "claws": p.rig.feet(true) if p.rig else []})
		p.kick_camera(Vector3(-45.0, 0.0, 12.0)))
