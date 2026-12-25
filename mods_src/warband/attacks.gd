extends RefCounted
## The few attacks the game's bosses have only in the warband: one that gets a hero who runs, one for a hero they cannot
## reach. Each is made of an attack the boss has already, with its clip, its sounds and its looks, so that they suit it.
## They are registered whether or not the modifier is on, for both sides count attacks alike; nobody else uses them.

const Bosses := preload("bosses.gd")
const Shots := preload("shots.gd")

## The shares of the hero's way ahead at which the shots of one throw are aimed.
const LEADS: Array[float] = [1.0, 0.4, 1.15, 0.0, 0.8]
## How high up its body it throws from, as a share of its height.
const HAND := 0.7

var api: ModApi


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	api.attack_shape({"id": Bosses.HURL, "outline": _nowhere, "strike": _hurl})
	# --- The Rotting Tree
	_like("treant_slam", {"id": "warband_roots", "shape": "circle", "at": "players", "count": 1, "radius": 2.6, "damage": 24.0,
		"windup": 1.35, "cooldown": 7.0, "min_range": 7.0, "max_range": 45.0, "knock": 3.0, "knock_up": 11.0, "shove": false,
		"height": 0.0, "duration": 0.0, "wave_view": Callable(), "strike_view": _roots_burst})
	_like("treant_slam", {"id": "warband_boulders", "shape": Bosses.HURL, "damage": 0.0, "cooldown": 5.0, "min_range": 0.0,
		"max_range": 70.0, "radius": 0.0, "duration": 0.0, "shove": false, "mark": "", "wave_view": Callable(),
		"strike_view": Callable(), "hit_sound": "golem_throw",
		"values": {"projectile": "boulder", "speed": 32.0, "damage": 16.0, "shots": 4, "every": 0.18}})
	# --- The Buoy Keeper
	_like("keeper_spout", {"id": "warband_cage", "radius": 2.5, "damage": 24.0, "windup": 1.5, "cooldown": 9.0, "min_range": 5.0,
		"max_range": 45.0, "values": {"radius": 2.5}})
	_like("keeper_spout", {"id": "warband_brine", "shape": Bosses.HURL, "damage": 0.0, "cooldown": 5.0, "max_range": 70.0,
		"strike_view": Callable(), "values": {"projectile": "coast_brine", "speed": 32.0, "damage": 15.0, "shots": 5, "every": 0.14}})
	# --- The Guardian
	_like("guardian_erupt", {"id": "warband_trail", "damage": 26.0, "cooldown": 9.0, "min_range": 6.0, "max_range": 60.0})
	_like("guardian_masonry", {"id": "warband_fire", "shape": Bosses.HURL, "damage": 0.0, "cooldown": 5.0, "max_range": 80.0,
		"warn_view": Callable(), "strike_view": Callable(), "shove": false,
		"values": {"projectile": "fireball", "speed": 30.0, "damage": 14.0, "shots": 5, "every": 0.14}})


## An attack like one that is there, but for `changes`. Nothing if another mod has taken that one out of the game.
func _like(id: String, changes: Dictionary) -> void:
	var from: EnemyAttackDef = Content.enemy_attacks.get(id)
	if from == null:
		return
	var d := {}
	for field in from.get_property_list():
		if field.usage & PROPERTY_USAGE_SCRIPT_VARIABLE != 0 and field.name != "mod_id":
			var value: Variant = from.get(field.name)
			d[field.name] = value.duplicate(true) if value is Dictionary or value is Array else value
	d.merge(changes, true)
	api.enemy_attack(d)


## Nothing on the ground is in danger: it flies.
static func _nowhere(_telegraph: Dictionary) -> Array:
	return []


## One shot after another at the hero it was meant for, some ahead of them and some where they are.
static func _hurl(world: World, t: Dictionary, slot: int) -> void:
	var values: Dictionary = t.values
	if slot < 0 or not Content.projectiles.has(values.projectile):
		return
	var gen := world.enemies.gen[slot]
	var was := {}
	for k in int(values.shots):
		world.after(float(values.every) * k, func() -> void:
			_throw(world, values, slot, gen, k, was))


static func _throw(world: World, values: Dictionary, slot: int, gen: int, k: int, was: Dictionary) -> void:
	var e := world.enemies
	var p: Player = world.players.get(int(values.get("peer", 0)))
	if p == null or not p.alive or e.alive[slot] == 0 or e.gen[slot] != gen or e.fx_stun[slot] == 1:
		return
	var def: ProjectileDef = Content.projectiles[values.projectile]
	var gravity := def.gravity * Dials.of("gravity")
	var from := e.pos[slot] + Vector3(0.0, e.height_of(slot) * HAND, 0.0) \
		+ PlayerMotor.aim_dir(e.yaw[slot], 0.0) * e.radius_of(slot)
	var speed := float(values.speed)
	var middle := p.middle()
	# Their speed as it was between two of the shots, else what they say of themselves.
	var velocity: Vector3 = p.velocity if was.is_empty() else (middle - (was.at as Vector3)) / maxf(world.run_time - float(was.time), 0.01)
	if was.is_empty() or world.run_time > float(was.time):
		was.at = middle
		was.time = world.run_time
	var time := from.distance_to(middle) / speed
	var goal := middle + velocity.limit_length(20.0) * time * LEADS[k % LEADS.size()]
	var v := ProjectileMotion.aim(from, goal, speed, gravity)
	if v == Vector3.ZERO:
		v = from.direction_to(goal) * speed
	world.projectiles.spawn(def.id, {"kind": "enemy", "id": slot}, from, v, float(values.damage), {Shots.AIMED: true})


## Every circle breaks open.
static func _roots_burst(world: World, t: Dictionary) -> void:
	for p: Vector3 in t.points:
		for vfx: Array in [["treant_eruption", {"position": p, "radius": float(t.radius), "force": 0.6}],
				["treant_cracks", {"position": p, "radius": float(t.radius) + 1.2, "grow": 0.18, "hold": 1.4}]]:
			Fx.play(vfx[0], world.fx_root(), (vfx[1] as Dictionary).merged({"world": world, "important": true}))
		world.leave_mark("crater", p, Vector2.ONE * float(t.radius) * 1.6, randf() * TAU)
	Sfx.play_at("treant_erupt", t.points[0])
