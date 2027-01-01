extends RefCounted
## What a dead star makes of the abilities of Hex, the six-legged machine: five variations of each (dead_star.gd).
## Whatever its guns have become, the turret its ultimate brings up takes their place (hex.gd, "The turret that is up").

const CardKit := preload("card_kit.gd")
const Star := preload("star_tools.gd")
const Hex := preload("hex.gd")
const HexFx := preload("res://src/client/hex_fx.gd")
const Trigger := ItemTriggers.Trigger  # gdlint: ignore=constant-name

const STEEL := Hex.STEEL
const LIGHT := Hex.LIGHT
const FIRE := Color(1.0, 0.45, 0.1)
const COLD := Color(0.6, 0.88, 1.0)
## As many enemies as "stomp_shield" counts.
const SHIELDED := 5

var api: ModApi
var hex: Object


func _init(p_api: ModApi, p_hex: Object) -> void:
	api = p_api
	hex = p_hex
	_guns()
	_stomp()
	_leap()
	_grip()
	_overrun()


# --- Playing ----------------------------------------------------------------

func _play_guns(p: Player) -> void:
	p.fire_turret("twin_guns", 0.7)
	if p.rig:
		p.rig.warm("twin_guns", 0.05)
	p.kick_camera(Vector3(4.0, 0.0, randf_range(-1.5, 1.5)))
	hex.sound(p, "hex_shot")


func _play_flame(p: Player) -> void:
	p.fire_turret("twin_guns", 0.7)
	if p.rig:
		p.rig.warm("twin_guns", 0.05)
	p.kick_camera(Vector3(4.0, 0.0, randf_range(-1.5, 1.5)))


func _play_slam(p: Player) -> void:
	if p.rig:
		p.rig.slam("overrun")
		p.rig.spin_for = 2.0
	p.kick_camera(Vector3(-30.0, 0.0, 8.0))


## The muzzle of whatever is up, as the server knows it.
static func _muzzle(t: Trigger) -> Vector3:
	var p := CardKit.player(t)
	return p.middle() + SurfaceWalk.up(p.motor) * 0.7 * p.size_scale() if p else Star.me(t)


# --- The guns ----------------------------------------------------------------

func _guns() -> void:
	# Rockets, one by one.
	api.projectile({"id": "hex_rocket", "speed": 36.0, "gravity": 0.0, "radius": 0.2, "life": 2.5, "damage_type": "physical", "splash_radius": 2.6,
		"color": FIRE, "hit_sound": "rocket_blast", "impact_vfx": "blast", "glow": 6.0, "trail_vfx": "hex_shell_trail"})
	Star.ability("hex_guns", "guns_rocket", {"damage": [11.0, 0.4], "radius": [2.6, 0.1, "UNIT_METRES", 5.0], "cooldown": [0.6, 0.0, "UNIT_SECONDS"],
		# Three rounds' worth, once for every rocket that hurts somebody (_rocket_hit).
		"mana_hit": [Hex.GUN_MANA * 3.0, 0.075]},
		_gun(_guns_rocket), {"triggers": {"hit": _rocket_hit}})
	# Every round goes on to the next.
	Star.ability("hex_guns", "guns_ricochet", {"damage": [Hex.GUN_DAMAGE * 1.4, 0.25], "jumps": [2.0, 0.25, "#", 6.0], "chain_reach": [9.0, 0.0, "UNIT_METRES"], "cooldown": [0.2, 0.0, "UNIT_SECONDS"],
		"mana_hit": Hex.GUN_LEVELS.mana_hit},
		_gun(_guns_ricochet))
	# Fire out of both barrels.
	Star.ability("hex_guns", "guns_flame", {"damage": [2.2, 0.1], "range": [7.0, 0.3, "UNIT_METRES", 13.0], "cooldown": [0.15, 0.0, "UNIT_SECONDS"],
		"mana_hit": Hex.GUN_LEVELS.mana_hit},
		_gun(_guns_flame, {"color": FIRE}, _play_flame))
	# All of it at once and close.
	Star.ability("hex_guns", "guns_shotgun", {"damage": [3.0, 0.1], "count": [10.0, 0.25, "#", 16.0], "range": [32.0, 0.0, "UNIT_METRES"], "cooldown": [0.7, 0.0, "UNIT_SECONDS"],
		"mana_hit": Hex.GUN_LEVELS.mana_hit},
		_gun(_guns_shotgun, {"impact": {"force": "heavy", "push": 8.0, "lift": 3.0}}))
	# It does not shoot any more, it lets shoot.
	Star.ability("hex_guns", "guns_drone", {"shot": [5.5, 0.15], "count": [3.0, 0.0], "range": [24.0, 0.0, "UNIT_METRES"], "time": [12.0, 0.0, "UNIT_SECONDS"],
		"cooldown": [1.0, 0.0, "UNIT_SECONDS"], "through": Hex.GUN_LEVELS.through, "mana_hit": [0.0, 0.02]},
		_gun(_guns_drone))


## A weapon in the place of the guns: on their button the turret that is up fires instead of it.
func _gun(use: Callable, d: Dictionary = {}, play: Callable = _play_guns) -> Dictionary:
	return {"use": func(t: Trigger) -> void:
			var arm: String = Hex.armed(CardKit.player(t))
			if arm == "":
				use.call(t)
			else:
				hex.fire_arm(t.world, t.owner, arm),
		"play": func(p: Player) -> void:
			var arm: String = Hex.armed(p)
			if arm == "":
				play.call(p)
			else:
				hex.play_arm(p, arm)}.merged(d)


func _feed(t: Trigger, share := 1.0) -> void:
	var mana := t.value("mana_hit") * share
	if mana > 0.0:
		t.world.restore_mana(t.owner, mana)


func _guns_rocket(t: Trigger) -> void:
	var aim := t.world.ref_aim(t.owner)
	t.world.counters.shots += 1
	t.world.projectiles.spawn("hex_rocket", t.owner, aim.origin, (aim.dir as Vector3) * 36.0, t.value("damage"),
		{"tags": {"source": t.item.id}, "splash": t.value("radius"), "proc": 0.5})


func _rocket_hit(t: Trigger) -> void:
	# Once a rocket, however many its blast takes: they are all hurt in one tick.
	if t.source == t.item.id and int(t.notes().get("fed", -1)) != t.world.tick:
		t.notes()["fed"] = t.world.tick
		_feed(t)


func _guns_ricochet(t: Trigger) -> void:
	var aim := Star.aimed(t, Hex.GUN_REACH, 0.0)
	Star.line(t, Star.me(t), aim.at, STEEL, 0.03, 0.12)
	if aim.body.kind == "none":
		return
	var from: Vector3 = aim.at
	var chain := t.world.chain_bodies(t.owner, from, t.value("chain_reach"), int(t.value("jumps")), [aim.body])
	# A round every 0.2 s, and each one goes on: it sets off items twice as surely as the guns' own.
	Star.hit(t, aim.body, t.value("damage"), "physical", Hex.GUN_PROC * 2.0)
	_feed(t)
	for body in chain:
		if t.world.ref_alive(body):
			var to := t.world.ref_pos(body)
			t.show("star_line", from, {"to": to, "color": LIGHT, "width": 0.03})
			Star.hit(t, body, t.value("damage") * 0.8, "physical", Hex.GUN_PROC)
			from = to


func _guns_flame(t: Trigger) -> void:
	var aim := t.world.ref_aim(t.owner)
	Star.show(t, "star_cone", aim.origin, {"dir": aim.dir, "radius": t.value("range"), "angle": 16.0, "color": FIRE})
	var met := 0
	for body in Star.in_jet(t, aim.origin, aim.dir, acos(0.9), t.value("range")):
		met += 1
		Star.hit(t, body, t.value("damage"), "magical", Hex.GUN_PROC)
		# A weak burn: it is on everybody in the jet at once.
		if CardKit.rested(t, "at%d" % t.world.encode_ref(body), 0.6):
			Star.burn(t, body, 1, 0.25)
	if met > 0:
		_feed(t)


func _guns_shotgun(t: Trigger) -> void:
	var aim := t.world.ref_aim(t.owner)
	t.world.counters.shots += 1
	var count := int(t.value("count"))
	var met := {}
	for dir in Weapons.cone(aim.dir, 7.0, count, t.world.rng.randf() * TAU):
		var ray := t.world.shot_ray(t.owner, aim.origin, dir, t.value("range"))
		t.world.objects.strike_ray(CardKit.player(t), aim.origin, ray.position)
		Star.line(t, Star.me(t), ray.position, STEEL, 0.025, 0.12)
		if ray.body.kind != "none":
			var code := t.world.encode_ref(ray.body)
			met[code] = [ray.body, int(met.get(code, [0, 0])[1]) + 1]
	for entry: Array in met.values():
		Star.hit(t, entry[0], t.value("damage") * int(entry[1]), "physical", 0.5, {"push_share": float(entry[1]) / count})
	_feed(t, float(met.size()))


func _guns_drone(t: Trigger) -> void:
	var out: Array = t.notes().get_or_add("drones", [])
	out.append(t.world.run_time + t.value("time"))
	while out.size() > int(t.value("count")):
		out.pop_front()
	_show_drones(t, out.size())
	if t.notes().get("flying", false):
		return
	t.notes()["flying"] = true
	Star.going(t, 0.2, 100000, func(k: int) -> bool:
		var before := out.size()
		while not out.is_empty() and float(out[0]) < t.world.run_time:
			out.pop_front()
		if out.size() != before:
			_show_drones(t, out.size())
		if out.is_empty():
			t.notes()["flying"] = false
			return false
		if k % 2 == 1:
			return true
		var me := Star.me(t) + Vector3.UP * 0.8
		var near := CardKit.nearest(t, me, t.value("range"), out.size())
		for i in out.size() if not near.is_empty() else 0:
			var a := TAU * i / out.size() + t.world.run_time * 4.0
			_drone_shot(t, me + Vector3(cos(a), 0.0, sin(a)) * 1.5, near[i % near.size()])
		return true)


func _drone_shot(t: Trigger, from: Vector3, body: Dictionary) -> void:
	var at := t.world.ref_pos(body)
	var through := t.value("through") / 100.0
	Star.dart(t, from, body, t.value("shot"), LIGHT, "physical", Hex.GUN_PROC)
	_feed(t)
	if through > 0.0:
		hex.pierce(t.world, t.owner, from, from.direction_to(at), t.value("range"), body, from.distance_to(at),
			t.value("shot") * through, t.item.id)


func _show_drones(t: Trigger, count: int) -> void:
	Star.show(t, "star_orbit", Star.me(t), {"peer": t.owner.id, "count": count, "radius": 1.5, "seconds": t.value("time") if count > 0 else 0.1,
		"kind": "drone", "color": LIGHT})


# --- The stomp ---------------------------------------------------------------

func _stomp() -> void:
	var cooldown: Array = Hex.STOMP_LEVELS.cooldown
	# Far out, and what they have shot goes out with it.
	_stomper("stomp_pulse", {"damage": [35.0, 3.0], "radius": [12.0, 0.75, "UNIT_METRES", 16.0], "stun_time": [1.0, 0.1, "UNIT_SECONDS", 2.0],
		"cooldown": [10.0, -0.3, "UNIT_SECONDS", 6.5]}, _stomp_pulse)
	# Cold: it stops them, and the ground stays frozen.
	_stomper("stomp_frost", {"damage": Hex.STOMP_LEVELS.damage, "radius": [Hex.STOMP_RADIUS, 0.75, "UNIT_METRES", 11.0], "stun_time": [2.0, 0.1, "UNIT_SECONDS", 3.0],
		"time": [3.0, 0.3, "UNIT_SECONDS", 6.0], "cooldown": cooldown}, _stomp_frost, {"color": COLD, "effects": {"freeze": 1}})
	# While it rears up everything falls in under it.
	_stomper("stomp_well", {"damage": [35.0, 2.5], "radius": [10.0, 0.75, "UNIT_METRES", 14.0], "stun_time": [1.0, 0.1, "UNIT_SECONDS", 2.0], "cooldown": cooldown}, _stomp_well)
	# The blow runs away from it along the ground.
	_stomper("stomp_wave", {"blast": [40.0, 2.5], "count": [8.0, 0.25, "#", 14.0], "radius": [3.5, 0.1, "UNIT_METRES", 5.0], "stun_time": [1.0, 0.1, "UNIT_SECONDS", 2.0],
		"cooldown": cooldown}, _stomp_wave)
	# Each one it strikes is a plate of its shield.
	_stomper("stomp_shield", {"damage": Hex.STOMP_LEVELS.damage, "radius": Hex.STOMP_LEVELS.radius, "stun_time": Hex.STOMP_LEVELS.stun_time, "barrier": [20.0, 1.5],
		"count": [float(SHIELDED), 0.0, "#"], "cooldown": cooldown}, _stomp_shield)


## use: func(t), when the legs come down.
func _stomper(id: String, numbers: Dictionary, use: Callable, d: Dictionary = {}) -> void:
	Star.ability("hex_stomp", id, numbers, {"effects": {"stun": 1}, "use": func(t: Trigger) -> void:
			if id == "stomp_well":
				CardKit.gather(t, t.foes(Star.me(t), t.value("radius"), 40), Star.me(t), WalkerRig.SLAM_AT)
			_up(t, func() -> void: use.call(t)),
		"play": func(p: Player) -> void: hex.show_stomp(p, (Content.abilities[id] as AbilityDef).upgrade("radius", p.level_of(id, "radius")))}.merged(d, true))


func _stomp_pulse(t: Trigger) -> void:
	var me := Star.me(t)
	t.show("shockwave", me, Star.SEEN.merged({"radius": t.value("radius"), "color": LIGHT}))
	for id in t.world.projectiles.hostile_near(t.owner, me, t.value("radius"), 64):
		t.world.projectiles.shoot_down(id)
	_stun_all(t, Star.blow(t, me, t.value("radius"), t.value("damage"), "physical", 0.5))


func _stomp_frost(t: Trigger) -> void:
	var me := Star.me(t)
	var radius := t.value("radius")
	t.show("shockwave", me, Star.SEEN.merged({"radius": radius, "color": COLD}))
	for body in Star.blow(t, me, radius, t.value("damage"), "magical", 0.5):
		t.apply(body, "freeze", 1.0, 1, t.value("stun_time"))
	Star.patch(t, Star.ground(t.world, me), radius, t.value("time"), 0.5, COLD, func(body: Dictionary) -> void: t.apply(body, "slow", 1.0, 2, 1.2), "frost")


func _stomp_well(t: Trigger) -> void:
	_stun_all(t, Star.blow(t, Star.me(t), t.value("radius"), t.value("damage"), "physical", 0.5))


func _stomp_wave(t: Trigger) -> void:
	var from := Star.me(t)
	var way := Star.ahead(t)
	for k in int(t.value("count")):
		var spot := Star.ground(t.world, from + way * (3.0 + 3.4 * k))
		Star.later(t, 0.09 * k, func() -> void:
			t.show("blast", spot, Star.SEEN.merged({"radius": t.value("radius"), "color": LIGHT}))
			_stun_all(t, Star.blow(t, spot, t.value("radius"), t.value("blast"), "physical", 0.5, 16)))


func _stomp_shield(t: Trigger) -> void:
	var met := Star.blow(t, Star.me(t), t.value("radius"), t.value("damage"), "physical", 0.5)
	_stun_all(t, met)
	if not met.is_empty():
		t.barrier(t.value("barrier") * mini(met.size(), SHIELDED), 5.0, t.value("barrier") * SHIELDED)


func _stun_all(t: Trigger, bodies: Array[Dictionary]) -> void:
	for body in bodies:
		Star.stun(t, body, t.value("stun_time"))


# --- The leap ----------------------------------------------------------------

func _leap() -> void:
	# Something is left ticking where it stood.
	_leaper("leap_bomb", [14.4, 1.2, "UNIT_METRES", 26.4], {"blast": [20.0, 2.5], "radius": [4.0, 0.0, "UNIT_METRES"], "cooldown": [4.5, 0.0, "UNIT_SECONDS"]}, _leap_bomb)
	# Six legs first, through everybody.
	_leaper("leap_ram", [18.0, 1.5, "UNIT_METRES", 33.0], {"damage": [20.0, 2.5], "cooldown": [5.0, 0.0, "UNIT_SECONDS"]}, _leap_ram)
	# Short hops, three in a row.
	_leaper("leap_short", [8.0, 0.7, "UNIT_METRES", 15.0], {"barrier": [8.0, 0.75], "cooldown": [2.6, 0.0, "UNIT_SECONDS"],
		"mana_cost": [Hex.LEAP_MANA * 0.5, -0.5, "", 2.0]}, _leap_short, {"charges": 3})
	# They go for what is not there.
	_leaper("leap_decoy", [14.4, 1.2, "UNIT_METRES", 26.4], {"time": [3.0, 0.2, "UNIT_SECONDS", 5.0], "share": [60.0, 6.0, "%"], "cooldown": [7.0, 0.0, "UNIT_SECONDS"]}, _leap_decoy,
		{}, {"triggers": {"damage_bonus": _decoy_bonus}})
	# It comes down with all its weight.
	_leaper("leap_slam", [12.0, 1.0, "UNIT_METRES", 22.0], {"blast": [10.0, 2.5], "radius": [3.0, 0.4, "UNIT_METRES", 7.0], "stun_time": [0.2, 0.0, "UNIT_SECONDS"],
		"cooldown": [5.0, 0.0, "UNIT_SECONDS"]}, _leap_slam)


func _leaper(id: String, distance: Array, numbers: Dictionary, use: Callable, d: Dictionary = {}, item: Dictionary = {}) -> void:
	var own := {"distance": distance, "mana_cost": Hex.LEAP_LEVELS.mana_cost}
	own.merge(numbers, true)
	Star.ability("hex_leap", id, own, {"use": use, "play": hex._play_leap, "predict": func(motor: Dictionary, frame: Array, _stats: Dictionary, level: int) -> void:
		SurfaceWalk.leap(motor, PlayerMotor.aim_dir(float(frame[3]), float(frame[4])), Hex.LEAP_SPEED,
			(Content.abilities[id] as AbilityDef).upgrade("distance",
				Abilities.predicted_level(id, "distance", level)) / Hex.LEAP_SPEED)}.merged(d), item)


func _leap_bomb(t: Trigger) -> void:
	var at := Star.me(t)
	Star.show(t, "star_totem", at + Vector3.DOWN * 0.4, {"kind": "mine", "seconds": 0.9, "color": FIRE, "radius": t.value("radius")})
	Star.later(t, 0.8, func() -> void:
		t.show("blast", at, Star.SEEN.merged({"radius": t.value("radius"), "color": FIRE}))
		Star.toss(t, Star.blow(t, at, t.value("radius"), t.value("blast"), "physical", 0.6), at, 6.0, 6.0))


func _leap_ram(t: Trigger) -> void:
	var met := {}
	Star.going(t, 0.05, int(t.value("distance") / Hex.LEAP_SPEED / 0.05) + 2, func(_k: int) -> bool:
		var struck: Array[Dictionary] = []
		for body in t.foes(Star.me(t), 2.6, 12):
			var code := t.world.encode_ref(body)
			if not met.has(code):
				met[code] = true
				Star.hit(t, body, t.value("damage"), "physical", 0.8)
				struck.append(body)
		Star.toss(t, struck, Star.me(t), 9.0, 6.0)
		return true)


func _leap_short(t: Trigger) -> void:
	t.barrier(t.value("barrier"), 3.0, t.value("barrier") * 3.0)


func _leap_decoy(t: Trigger) -> void:
	Star.show(t, "star_totem", Star.me(t) + Vector3.DOWN * 0.4, {"kind": "echo", "seconds": t.value("time"), "color": LIGHT, "radius": 1.0})
	var until := t.world.run_time + t.value("time")
	t.notes()["gone"] = until
	Star.hide(t, true)
	Star.later(t, t.value("time"), func() -> void:
		if float(t.notes().get("gone", 0.0)) <= until:
			Star.hide(t, false))


func _decoy_bonus(t: Trigger) -> float:
	return t.value("share") / 100.0 if not t.dot and t.world.run_time < float(t.notes().get("gone", 0.0)) else 0.0


func _leap_slam(t: Trigger) -> void:
	# Where it comes down, as the wall leap's own blow: at the end of its push it is still metres up.
	hex.after_leap(t.world, t.owner, func(_p: Player) -> void:
		var at := Star.me(t)
		t.show("shockwave", at, Star.SEEN.merged({"radius": t.value("radius"), "color": LIGHT}))
		for body in Star.blow(t, at, t.value("radius"), t.value("blast"), "physical", 0.6):
			Star.stun(t, body, t.value("stun_time")))


# --- The grip ----------------------------------------------------------------

func _grip() -> void:
	# A spider waits.
	_gripper("grip_ambush", Hex.PACE, {"delay": [1.0, 0.0, "UNIT_SECONDS"], "share": [140.0, 9.0, "%"]}, {"tick": _grip_ambush, "damage_bonus": _ambush_bonus, "hit": _ambush_hit})
	# Its threads hang down wherever it hangs.
	_gripper("grip_web", Hex.PACE, {"damage": [2.0, 0.25], "radius": [4.0, 0.5, "UNIT_METRES", 9.0], "slow_time": [1.5, 0.0, "UNIT_SECONDS"]}, {"tick": _grip_web})
	# Slow, heavy, and up there nothing gets it down.
	_gripper("grip_heavy", 6.0, {"armor": [18.0, 1.5], "share": [55.0, 5.0, "%"]}, {"damage_bonus": _heavy_bonus}, {"armor": 18.0}, {"armor": 1.5})
	# The longer the wall, the faster the guns.
	_gripper("grip_sprinter", 65.0, {"haste": [70.0, 5.0, "%"], "time": [4.0, 0.0, "UNIT_SECONDS"]}, {"tick": _grip_sprinter})
	# Its feet are magnets: what is shot at it is caught.
	_gripper("grip_magnet", Hex.PACE, {"count": [2.0, 0.0], "radius": [9.0, 0.0, "UNIT_METRES"], "barrier": [4.0, 1.25]}, {"tick": _grip_magnet})


func _gripper(id: String, pace: float, numbers: Dictionary, triggers: Dictionary, stats: Dictionary = {}, growth: Dictionary = {}) -> void:
	# Each also keeps the mana a second up there of the grip.
	var own: Callable = triggers.get("tick", Callable())
	var all := triggers.merged({"tick": func(t: Trigger) -> void:
		hex.up_there(t)
		if own.is_valid():
			own.call(t)}, true)
	var most := pace + Hex.PACE_STEP * Hex.PACE_STEPS
	Star.passive("surface_grip", id, {"speed": [pace, Hex.PACE_STEP, "%", most], "mana_up": Hex.UP_MANA_LEVELS}.merged(numbers), {"triggers": all,
		"ends": {"move_speed_pct": most},
		"stats": {"surface_walk": 1.0, "move_speed_pct": pace}.merged(stats), "growth": {"surface_walk": 0.0, "move_speed_pct": Hex.PACE_STEP}.merged(growth)})


static func _hangs(t: Trigger) -> bool:
	var p := CardKit.player(t)
	return p != null and SurfaceWalk.normal(p.motor) != Vector3.ZERO and SurfaceWalk.normal(p.motor).y < 0.7


func _grip_ambush(t: Trigger) -> void:
	var waits := _hangs(t) and t.still_for() >= t.value("delay")
	if waits:
		t.notes()["blow"] = t.world.run_time + 1.0
	Star.hide(t, waits)


func _ambush_bonus(t: Trigger) -> float:
	return t.value("share") / 100.0 if not t.dot and t.world.run_time < float(t.notes().get("blow", 0.0)) else 0.0


func _ambush_hit(t: Trigger) -> void:
	t.notes()["blow"] = 0.0
	Star.hide(t, false)


func _grip_web(t: Trigger) -> void:
	if not _hangs(t) or not CardKit.rested(t, "web", 0.5):
		return
	var under := Star.ground(t.world, Star.me(t))
	var met := CardKit.nearest(t, under, t.value("radius"), 10)
	for k in met.size():
		if k < 4:
			t.show("star_line", Star.me(t), {"to": t.world.ref_pos(met[k]), "color": Color(0.8, 0.86, 0.95), "width": 0.02, "seconds": 0.5})
		t.deal(met[k], t.value("damage"), "physical")
		t.apply(met[k], "slow", 1.0, 1, t.value("slow_time"))


func _heavy_bonus(t: Trigger) -> float:
	return t.value("share") / 100.0 if _hangs(t) else 0.0


func _grip_sprinter(t: Trigger) -> void:
	var p := CardKit.player(t)
	var runs := _hangs(t) and p.velocity.length() > 2.0
	var share := clampf(float(t.notes().get("ran", 0.0)) + (ItemTriggers.TICK / t.value("time") if runs else -0.05), 0.0, 1.0)
	t.notes()["ran"] = share
	Star.lean(t, {"attack_speed_pct": t.value("haste")}, share)


func _grip_magnet(t: Trigger) -> void:
	if not _hangs(t):
		return
	var me := Star.me(t)
	for id in t.world.projectiles.hostile_near(t.owner, me, t.value("radius"), int(t.value("count"))):
		var at := t.world.projectiles.shoot_down(id)
		if at.is_finite():
			Star.line(t, at, me, LIGHT, 0.04, 0.2)
			t.barrier(t.value("barrier"), 5.0, t.value("barrier") * 8.0)


# --- The ultimate ------------------------------------------------------------

func _overrun() -> void:
	# Only the last of them still asks for a turret.
	var slam := {"play": _play_slam, "sound": "hex_overrun", "choices": []}
	# It digs in, and it is a gun.
	Star.ability("hex_overrun", "overrun_siege", {"blast": [24.0, 1.2], "radius": [3.0, 0.2, "UNIT_METRES", 6.0], "time": [6.0, 0.25, "UNIT_SECONDS", 11.0], "armor": [30.0, 5.0],
		"cooldown": [30.0, -0.75, "UNIT_SECONDS", 18.0]}, slam.merged({"use": _overrun_siege}))
	# Every hatch open.
	Star.ability("hex_overrun", "overrun_swarm", {"damage": [16.0, 0.55], "count": [24.0, 1.0, "#", 50.0], "range": [45.0, 0.0, "UNIT_METRES"],
		"cooldown": [28.0, -0.75, "UNIT_SECONDS", 16.0]}, slam.merged({"use": _overrun_swarm}))
	# Three lines of light turn round it.
	Star.ability("hex_overrun", "overrun_laser", {"damage": [25.0, 1.25], "range": [20.0, 0.0, "UNIT_METRES"], "time": [7.0, 0.25, "UNIT_SECONDS", 12.0],
		"cooldown": [30.0, -0.75, "UNIT_SECONDS", 18.0]}, slam.merged({"use": _overrun_laser}))
	# The core past the red line; at the end it lets go.
	Star.ability("hex_overrun", "overrun_overload", {"haste": [60.0, 0.0, "%"], "share": [40.0, 0.0, "%"], "time": [8.0, 0.6, "UNIT_SECONDS", 14.0], "blast": [140.0, 9.0], "radius": [9.0, 1.0, "UNIT_METRES", 15.0],
		"cooldown": [32.0, -0.75, "UNIT_SECONDS", 20.0]}, slam.merged({"use": _overrun_overload}))
	# Any of the three, and each shot of it once more.
	var arms: Dictionary = Hex.OVERRUN_LEVELS.duplicate()
	arms.erase("armor")
	Star.ability("hex_overrun", "overrun_double", arms.merged({"share": [45.0, 5.0, "%", 100.0]}),
		{"use": func(t: Trigger) -> void: hex.raise_arm(t.world, t.owner, t.item.ability, t.item.id, t.value("time")),
			"play": hex.play_arms, "choices": Hex.arm_choices()}, {"triggers": {"hit": hex.shell_hit}})


func _up(t: Trigger, fn: Callable) -> void:
	Star.later(t, WalkerRig.SLAM_AT, fn)


func _overrun_siege(t: Trigger) -> void:
	_up(t, func() -> void:
		Star.boost(t, {"move_speed_pct": -70.0, "armor": t.value("armor")}, t.value("time"))
		Star.show(t, "star_zone", Star.ground(t.world, Star.me(t)), {"peer": t.owner.id, "radius": 2.0, "seconds": t.value("time"), "color": LIGHT})
		Star.going(t, 0.45, int(t.value("time") / 0.45), func(_k: int) -> bool:
			var at: Vector3 = Star.aimed(t, 90.0, 0.4).at
			Star.line(t, _muzzle(t), at, LIGHT, 0.14, 0.25)
			t.show("blast", at, Star.SEEN.merged({"radius": t.value("radius"), "color": FIRE}))
			Star.toss(t, Star.blow(t, at, t.value("radius"), t.value("blast"), "physical", 0.6), at, 4.0, 5.0)
			return true))


func _overrun_swarm(t: Trigger) -> void:
	_up(t, func() -> void:
		Star.going(t, 0.08, int(t.value("count")), func(k: int) -> bool:
			var near := CardKit.nearest(t, Star.me(t), t.value("range"), 12)
			if not near.is_empty():
				t.seek("seeker_rocket", _muzzle(t), near[k % near.size()], 0.7, func(at: Vector3, _body: Dictionary) -> void:
					Star.blow(t, at, 2.2, t.value("damage"), "physical", 0.35, 8), Star.SEEN.merged({"radius": 1.8, "color": FIRE}))
			return true))


func _overrun_laser(t: Trigger) -> void:
	_up(t, func() -> void:
		var turn := 2.2
		var far := t.value("range")
		for k in 3:
			Star.show(t, "star_sweep", Star.me(t), {"peer": t.owner.id, "radius": far, "turn": turn, "begin": TAU * k / 3.0, "seconds": t.value("time"), "color": LIGHT})
		Star.going(t, 0.1, int(t.value("time") / 0.1), func(n: int) -> bool:
			var me := Star.me(t)
			for body in t.foes(me, far, 48):
				var way := t.world.ref_pos(body) - me
				var off := absf(wrapf(atan2(way.x, way.z) - turn * n * 0.1, -PI / 3.0, PI / 3.0))
				if off < 0.17 + 0.6 / maxf(way.length(), 0.6) and CardKit.rested(t, "at%d" % t.world.encode_ref(body), 0.35):
					Star.hit(t, body, t.value("damage"), "magical", 0.4)
			return true))


func _overrun_overload(t: Trigger) -> void:
	_up(t, func() -> void:
		Star.boost(t, {"attack_speed_pct": t.value("haste"), "damage_pct": t.value("share"), "cooldown_pct": -35.0, "mana_cost_pct": -50.0}, t.value("time"))
		Star.show(t, "star_zone", Star.ground(t.world, Star.me(t)), {"peer": t.owner.id, "radius": 1.8, "seconds": t.value("time"), "color": FIRE, "kind": "fire"})
		Star.later(t, t.value("time"), func() -> void:
			var me := Star.me(t)
			t.show("blast", me, Star.SEEN.merged({"radius": t.value("radius"), "color": FIRE}))
			Star.toss(t, Star.blow(t, me, t.value("radius"), t.value("blast"), "physical", 0.8), me, 9.0, 8.0)))
