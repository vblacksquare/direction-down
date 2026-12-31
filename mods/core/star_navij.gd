extends RefCounted
## What a dead star makes of the abilities of Navij, the spearman, and of the movement everybody has: five variations of
## each (dead_star.gd). Everything ghostly is of his ghost's liquid light; what is thrown and swung is steel.

const CardKit := preload("card_kit.gd")
const Star := preload("star_tools.gd")
const InnatePack := preload("innate_pack.gd")
const Trigger := ItemTriggers.Trigger  # gdlint: ignore=constant-name

const GHOST := Color(0.35, 0.85, 1.0)
const GOLD := Color(0.95, 0.75, 0.3)
const COLD := Color(0.6, 0.88, 1.0)
const FIRE := Color(1.0, 0.45, 0.1)
const BLOOD := Color(0.85, 0.08, 0.12)

const SPEAR_MANA := 6.0
## The level of it (main.gd SPEAR_HIT_MANA_LEVELS), for the spears that keep it.
const MANA_HIT := {"upgrades": {"mana_hit": [SPEAR_MANA, 0.625]}, "facts": [{"name": "mana_hit", "value": SPEAR_MANA}]}
## What every strafe keeps of its levels besides the distance (InnatePack.DASH_UPGRADES).
const DASH_KEPT := {"upgrades": InnatePack.DASH_UPGRADES, "facts": [{"name": "dash_shield", "value": 0.0},
	{"name": "dash_speed", "value": 0.0, "unit": "%"}]}
const GRASP_KEPT := {"upgrades": {"mana_cost": InnatePack.GRASP_MANA_LEVELS}}
## Whom the ghost army and the hand out of the ground raise when nobody of note has died yet.
const SERVANT := "spider"
const MARKS := 3
## More damage to those a working of ghostliness has marked, percent: nothing until raised.
const MARKED_SHARE := [0.0, 1.5, "%", 9.0]
## A step this long after the last one is a step of the same run, metres a second and up.
const RUNNING := 6.0
const GLIDE := 2.4

var api: ModApi
var core: Object


func _init(p_api: ModApi, p_core: Object) -> void:
	api = p_api
	core = p_core
	_spear()
	_hand()
	_grasp()
	_dash()
	_tide()
	_ghostliness()
	_sprint()
	_jump()
	_slide()
	api.on("move.velocity", _on_velocity)


# --- The spear ---------------------------------------------------------------

func _spear() -> void:
	# It crawls through the air, and whoever comes near is shot at; stuck in the ground it goes on until it is called back.
	api.projectile({"id": "spear_sentry", "speed": 9.0, "gravity": 0.0, "radius": 0.35, "life": 6.0, "damage_type": "physical",
		"color": GHOST, "hit_sound": "spear_hit"})
	Star.ability("spear", "spear_sentry", {"damage": [40.0, 4.0], "shot": [9.0, 0.5], "radius": [13.0, 0.0, "UNIT_METRES", 22.0],
		"reload": [4.5, -0.15, "UNIT_SECONDS", 3.0]},
		{"color": GHOST, "use": _spear_sentry, "weapon": {"projectile": "spear_sentry", "charge_time": 0.0, "on_hit": _feed}}
			.merged(MANA_HIT))
	# Light spears of ghost light in a fan, one swing after another: nothing to call back.
	api.projectile({"id": "ghost_spear", "speed": 42.0, "gravity": 0.0, "radius": 0.22, "life": 0.9, "damage_type": "physical",
		"color": GHOST, "hit_sound": "hit", "glow": 5.0})
	Star.ability("spear", "spear_storm", {"damage": [6.0, 0.25], "count": [5.0, 0.25, "#", 11.0], "cooldown": [0.9, -0.015, "UNIT_SECONDS", 0.55]},
		{"weapon": null, "attack": true, "hold": true, "color": GHOST, "use": _spear_storm, "play": _swing})
	# A harpoon: what it hits is torn to him; what is too heavy tears him to itself.
	api.projectile({"id": "spear_harpoon", "speed": 60.0, "gravity": 0.0, "radius": 0.35, "life": 1.0, "damage_type": "physical",
		"color": GOLD, "hit_sound": "spear_hit"})
	Star.ability("spear", "spear_tether", {"damage": [50.0, 3.0], "radius": [3.0, 0.0, "UNIT_METRES", 6.0], "stun_time": [1.0, 0.0, "UNIT_SECONDS", 2.0],
		"reload": [2.6, -0.05, "UNIT_SECONDS", 1.8]},
		{"weapon": {"projectile": "spear_harpoon", "charge_time": 0.0, "knock": 0.0, "lift": 0.0, "on_hit": _harpoon}}
			.merged(MANA_HIT))
	# Thrown at the sky, it comes down as many.
	Star.ability("spear", "spear_rain", {"damage": [10.0, 0.5], "count": [4.0, 0.5, "#", 18.0], "radius": [2.3, 0.0, "UNIT_METRES", 7.0],
		"cooldown": [2.2, -0.04, "UNIT_SECONDS", 1.4]},
		{"weapon": null, "attack": true, "hold": true, "reach": 60.0, "use": _spear_rain, "play": _swing_hard})
	# Each click sets one more spear circling round him; the click at a full wheel throws them all.
	Star.ability("spear", "spear_orbit", {"damage": [1.0, 0.1], "blast": [18.0, 1.5], "count": [4.0, 0.25, "#", 8.0],
		"time": [10.0, 0.0, "UNIT_SECONDS", 15.0], "cooldown": [0.8, 0.0, "UNIT_SECONDS"]},
		{"weapon": null, "attack": true, "hold": true, "color": GHOST, "use": _spear_orbit, "play": _swing})


func _feed(world: World, caster: Dictionary, body: Dictionary, _hit: Dictionary) -> void:
	if body.kind == "enemy":
		var spear: AbilityDef = Content.abilities.get(world.ref_variation(caster, "spear"))
		world.restore_mana(caster, spear.at("mana_hit", world.ref_level(caster, spear.id, "mana_hit"), SPEAR_MANA) if spear else SPEAR_MANA)


func _swing(p: Player) -> void:
	p.play_attack(false)


func _swing_hard(p: Player) -> void:
	p.play_attack(true)


func _spear_sentry(t: Trigger) -> void:
	Weapons.use(t.world, t.owner, Content.abilities[t.item.id], t.stacks)
	if t.notes().get("guard", false):
		return
	t.notes()["guard"] = true
	var peer: int = t.owner.id
	Star.going(t, 0.3, 4000, func(k: int) -> bool:
		var out: Array = t.world.thrown.flights.get(peer, []) + t.world.thrown.landed.get(peer, [])
		var on := false
		for f: ThrownWeapons.Flight in out:
			if f.ability != t.item.id:
				continue
			on = true
			var near := CardKit.nearest(t, f.pos, t.value("radius"), 1)
			if not near.is_empty():
				Star.dart(t, f.pos, near[0], t.value("shot"), GHOST, "physical", 0.15)
		# A few beats' grace: the spear leaves his hand a moment after the click.
		if not on and k > 3:
			t.notes()["guard"] = false
		return on or k <= 3)


func _spear_storm(t: Trigger) -> void:
	var aim := t.world.ref_aim(t.owner)
	var count := int(t.value("count"))
	t.world.counters.shots += 1
	for k in count:
		var turn := deg_to_rad(5.0) * (k - (count - 1) * 0.5)
		t.world.projectiles.spawn("ghost_spear", t.owner, aim.origin, (aim.dir as Vector3).rotated(Vector3.UP, turn) * 42.0, t.value("damage"),
			{"pierce": 2, "proc": 0.25, "tags": {"source": t.item.id}})
	t.world.restore_mana(t.owner, 2.0)


func _harpoon(world: World, caster: Dictionary, body: Dictionary, hit: Dictionary) -> void:
	var t := world.ref_trigger(caster, "spear_tether")
	_feed(world, caster, body, hit)
	var p := CardKit.player(t)
	if p == null:
		return
	var at: Vector3 = world.ref_pos(body) if world.ref_alive(body) else hit.position
	Star.line(t, Star.me(t), at, GOLD, 0.05, 0.5)
	if world.ref_alive(body) and (body.kind != "enemy" or not world.enemies.movable(body.id)):
		var way := at - p.middle()
		p.knock(way.normalized() * clampf(way.length() * 1.7, 8.0, 34.0) + Vector3.UP * 5.0)
		return
	var end := p.position + Star.ahead(t) * 2.6
	for other in t.foes(at, t.value("radius"), 8):
		if other.kind == "enemy" and world.enemies.throw_at(other.id, Star.ground(world, end), 0.4):
			Star.stun(t, other, 0.4 + t.value("stun_time"))


func _spear_rain(t: Trigger) -> void:
	var at := t.world.zone_point(t.owner, 60.0)
	var radius := t.value("radius")
	Star.show(t, "star_zone", at, {"radius": radius, "seconds": 1.3, "color": GOLD})
	for k in int(t.value("count")):
		var a := k * 2.4
		var spot := Star.ground(t.world, at + Vector3(cos(a), 0.0, sin(a)) * radius * sqrt((k + 0.3) / t.value("count")))
		var wait := 0.35 + 0.06 * k
		Star.show(t, "star_drop", spot, {"radius": 1.2, "color": GOLD, "wait": wait - 0.18})
		Star.later(t, wait, func() -> void: Star.blow(t, spot, 1.9, t.value("damage"), "physical", 0.5, 8))
	t.world.restore_mana(t.owner, SPEAR_MANA)


func _spear_orbit(t: Trigger) -> void:
	var notes := t.notes()
	var most := int(t.value("count"))
	var have := int(notes.get("spears", 0))
	var until := t.world.run_time + t.value("time")
	if have >= most:
		notes["spears"] = 0
		var aim := Star.aimed(t, 70.0, 1.0)
		for k in have:
			Star.later(t, 0.07 * k, func() -> void:
				var a := TAU * k / have
				Star.line(t, Star.me(t) + Vector3(cos(a), 0.3, sin(a)) * 2.6, aim.at, GHOST, 0.09)
				if t.world.ref_alive(aim.body):
					Star.hit(t, aim.body, t.value("blast"), "physical", 0.6)
				else:
					Star.blow(t, aim.at, 2.5, t.value("blast"), "physical", 0.5, 6))
	else:
		notes["spears"] = have + 1
		notes["until"] = until
		t.world.restore_mana(t.owner, 2.0)
	var now := int(notes.spears)
	Star.show(t, "star_orbit", Star.me(t), {"peer": t.owner.id, "count": now, "radius": 2.6, "seconds": t.value("time") if now > 0 else 0.1,
		"kind": "spear", "color": GHOST})
	if notes.get("turning", false):
		return
	notes["turning"] = true
	Star.going(t, 0.3, 4000, func(_k: int) -> bool:
		var count := int(notes.get("spears", 0))
		if count == 0 or t.world.run_time > float(notes.until):
			notes["spears"] = 0
			notes["turning"] = false
			return false
		for body in t.foes(Star.me(t), 3.4, 16):
			Star.hit(t, body, t.value("damage") * count, "physical", 0.2)
		return true)


# --- The ghost hand ----------------------------------------------------------

func _hand() -> void:
	# A slow ball of lightning that goes through everything and strikes whom it passes.
	Star.ability("ghost_hand", "hand_orb", {"shot": [16.0, 1.0], "radius": [7.0, 0.2, "UNIT_METRES", 12.0], "count": [3.0, 0.25, "#", 7.0],
		"cooldown": [1.6, 0.0, "UNIT_SECONDS", 1.0]}, {"mana_cost": 14.0, "upgrades": _cheaper(14.0), "use": _hand_orb, "play": _cast})
	# Life drawn out of one body for as long as the hand is held out.
	Star.ability("ghost_hand", "hand_drain", {"damage": [14.0, 0.9], "heal": [1.6, 0.25], "range": [22.0, 0.0, "UNIT_METRES", 32.0], "cooldown": [0.18, 0.0, "UNIT_SECONDS"]},
		{"mana_cost": 1.6, "upgrades": _cheaper(1.6), "use": _hand_drain, "play": _cast, "sound": ""})
	# Hands that lie in wait under the ground.
	Star.ability("ghost_hand", "hand_mine", {"damage": [25.0, 3.0], "radius": [2.5, 0.25, "UNIT_METRES", 5.5], "stun_time": [1.5, 0.0, "UNIT_SECONDS", 3.0],
		"count": [5.0, 0.0, "#", 10.0], "cooldown": [1.0, 0.0, "UNIT_SECONDS", 0.6]}, {"mana_cost": 10.0, "upgrades": _cheaper(10.0), "use": _hand_mine, "play": _cast})
	# A cloud over a place, that strikes whoever is under it.
	Star.ability("ghost_hand", "hand_storm", {"shot": [17.0, 1.0], "radius": [7.0, 0.0, "UNIT_METRES", 12.0], "time": [5.0, 0.15, "UNIT_SECONDS", 8.0],
		"cooldown": [4.0, 0.0, "UNIT_SECONDS", 2.5]}, {"mana_cost": 20.0, "upgrades": _cheaper(20.0), "use": _hand_storm, "play": _cast})
	# Enemies bound to one another: what hurts one hurts them all.
	Star.ability("ghost_hand", "hand_leash", {"damage": [40.0, 2.0], "share": [40.0, 5.0, "%", 90.0], "count": [5.0, 0.25, "#", 10.0],
		"time": [6.0, 0.0, "UNIT_SECONDS", 10.0], "cooldown": [2.5, 0.0, "UNIT_SECONDS", 1.5]},
		{"mana_cost": 15.0, "upgrades": _cheaper(15.0), "use": _hand_leash, "play": _cast}, {"triggers": {"hit": _leash_hit}})


func _cast(p: Player) -> void:
	p.play_cast()


## At the cast's release: fn.
func _release(t: Trigger, fn: Callable) -> void:
	Star.later(t, CastLayer.RELEASE, fn)


func _hand_orb(t: Trigger) -> void:
	_release(t, func() -> void:
		var from: Vector3 = t.world.ref_aim(t.owner).origin
		var to := Star.way_end(t, 34.0)
		var seconds := maxf(from.distance_to(to) / 7.0, 0.3)
		Star.show(t, "star_drift", from, {"to": to, "seconds": seconds, "color": GHOST, "size": 0.55})
		Star.going(t, 0.35, int(seconds / 0.35) + 1, func(k: int) -> bool:
			var at := from.lerp(to, minf(k * 0.35 / seconds, 1.0))
			var met := CardKit.nearest(t, at, t.value("radius"), int(t.value("count")))
			if not met.is_empty():
				t.world.push_event(["arcs", at, met.map(func(b: Dictionary) -> Vector3: return t.world.ref_pos(b))])
			for body in met:
				Star.hit(t, body, t.value("shot"), "magical", 0.35)
			return true))


func _hand_drain(t: Trigger) -> void:
	var aim := Star.aimed(t, t.value("range"), 1.2)
	if aim.body.kind == "none":
		return
	Star.line(t, aim.at, Star.me(t), GHOST, 0.07, 0.2)
	var hit := Star.hit(t, aim.body, t.value("damage"), "magical", 0.35)
	if not hit.is_empty() and not hit.evaded:
		t.heal(t.value("heal"))


func _hand_mine(t: Trigger) -> void:
	_release(t, func() -> void:
		var at := t.world.zone_point(t.owner, 30.0)
		Star.trap(t, at, 3.0, 25.0, int(t.value("count")), {"kind": "claw", "color": GHOST}, func(where: Vector3) -> void:
			Star.show(t, "star_claw", where, {"radius": t.value("radius") * 0.5, "seconds": 0.9, "color": GHOST})
			for body in Star.blow(t, where, t.value("radius"), t.value("damage"), "magical", 0.7):
				Star.stun(t, body, t.value("stun_time"))))


func _hand_storm(t: Trigger) -> void:
	_release(t, func() -> void:
		var at := t.world.zone_point(t.owner, 45.0)
		Star.show(t, "star_zone", at, {"radius": t.value("radius"), "seconds": t.value("time"), "color": GHOST, "cloud": true})
		Star.going(t, 0.3, int(t.value("time") / 0.3), func(_k: int) -> bool:
			var under := t.foes(at, t.value("radius"), 40)
			if not under.is_empty():
				var body: Dictionary = under[t.world.rng.randi() % under.size()]
				var there := t.world.ref_pos(body)
				t.world.push_event(["arcs", there + Vector3.UP * 9.0, [there]])
				Star.hit(t, body, t.value("shot"), "magical", 0.5)
			return true))


func _hand_leash(t: Trigger) -> void:
	_release(t, func() -> void:
		var aim := Star.aimed(t, 60.0, 1.0)
		if aim.body.kind == "none":
			return
		var tied := CardKit.nearest(t, aim.at, 9.0, int(t.value("count")))
		var points: Array = tied.map(func(b: Dictionary) -> Vector3: return t.world.ref_pos(b))
		if points.size() > 1:
			t.world.push_event(["chain", points])
		t.notes()["tied"] = tied.map(func(b: Dictionary) -> int: return t.world.encode_ref(b))
		t.notes()["until"] = t.world.run_time + t.value("time")
		for body in tied:
			t.apply(body, "star_mark", 1.0, 1, t.value("time"))
			Star.hit(t, body, t.value("damage"), "magical", 0.6))


func _leash_hit(t: Trigger) -> void:
	var tied: Array = t.notes().get("tied", [])
	var code := t.world.encode_ref(t.target)
	if code not in tied or t.world.run_time > float(t.notes().get("until", 0.0)):
		return
	var others: Array[Dictionary] = []
	for other: int in tied:
		var body := t.world.decode_ref(other)
		if other != code and t.world.ref_alive(body):
			others.append(body)
			t.deal_share(body, t.value("share") / 100.0)
	t.arcs(t.world.ref_pos(t.target) if t.world.ref_alive(t.target) else t.position, others)


## The cost of a use as its levels cheapen it: a twentieth a copy, down to three fifths.
static func _cheaper(cost: float) -> Dictionary:
	return {"mana_cost": [cost, snappedf(-cost * 0.05, 0.001), "", snappedf(cost * 0.6, 0.001)]}


# --- The ghost grasp ---------------------------------------------------------

func _grasp() -> void:
	# A fist: it does not hold, it hits.
	Star.ability("ghost_grasp", "grasp_slam", {"damage": [70.0, 5.0], "radius": [9.0, 1.0, "UNIT_METRES", 15.0], "stun_time": [1.5, 0.0, "UNIT_SECONDS", 3.0],
		"cooldown": [14.0, -0.4, "UNIT_SECONDS", 8.0]}, {"zone": 9.0, "use": _grasp_slam, "play": _cast}.merged(GRASP_KEPT))
	# The hand opens and there is nothing in it, and everything falls in.
	Star.ability("ghost_grasp", "grasp_black_hole", {"shot": [8.0, 1.0], "blast": [40.0, 7.0], "radius": [13.0, 2.0, "UNIT_METRES", 25.0],
		"time": [4.0, 0.25, "UNIT_SECONDS", 7.0], "cooldown": [22.0, -0.6, "UNIT_SECONDS", 13.0]}, {"zone": 13.0, "use": _grasp_hole, "play": _cast}.merged(GRASP_KEPT))
	# The dead, pulled out of the ground to fight for him.
	Star.ability("ghost_grasp", "grasp_army", {"count": [4.0, 0.25, "#", 10.0], "time": [20.0, 0.75, "UNIT_SECONDS", 35.0], "radius": [6.0, 0.0, "UNIT_METRES"],
		"cooldown": [30.0, -0.75, "UNIT_SECONDS", 18.0]}, {"zone": 6.0, "use": _grasp_army, "play": _cast}.merged(GRASP_KEPT), {"triggers": {"kill": _army_kill}})
	# He takes a handful of them and throws it where he looks.
	Star.ability("ghost_grasp", "grasp_throw", {"damage": [70.0, 5.0], "radius": [10.0, 1.0, "UNIT_METRES", 16.0], "count": [10.0, 0.5, "#", 24.0],
		"cooldown": [12.0, -0.3, "UNIT_SECONDS", 7.0]}, {"zone": 0.0, "reach": 40.0, "use": _grasp_throw, "play": _cast}.merged(GRASP_KEPT))
	# The strongest of them has the hand inside his head.
	Star.ability("ghost_grasp", "grasp_possess", {"time": [18.0, 1.5, "UNIT_SECONDS", 35.0], "radius": [8.0, 2.0, "UNIT_METRES", 20.0], "count": [1.0, 0.25, "#", 4.0],
		"stun_time": [1.5, 0.0, "UNIT_SECONDS", 3.0], "cooldown": [20.0, -0.5, "UNIT_SECONDS", 12.0]}, {"zone": 8.0, "use": _grasp_possess, "play": _cast}.merged(GRASP_KEPT))


func _grasp_slam(t: Trigger) -> void:
	var at := t.world.zone_point(t.owner, 40.0)
	var radius := t.value("radius")
	t.world.push_event(["grasp", at, radius, 0.1, at])
	Star.later(t, GhostGrasp.FALL + 0.1, func() -> void:
		t.show("blast", at, Star.SEEN.merged({"radius": radius, "color": GHOST}))
		var met := Star.blow(t, at, radius, t.value("damage"), "physical", 1.0)
		Star.toss(t, met, at, 7.0, 9.0)
		for body in met:
			Star.stun(t, body, t.value("stun_time"))
			core.haunt(t.world, t.owner, body, MARKS))


func _grasp_hole(t: Trigger) -> void:
	var at := t.world.zone_point(t.owner, 40.0)
	var radius := t.value("radius")
	var beats := int(t.value("time") / 0.5)
	Star.show(t, "black_hole", at + Vector3.UP * 1.6, {"radius": radius, "seconds": t.value("time"), "color": GHOST})
	Star.show(t, "star_zone", at, {"radius": radius, "seconds": t.value("time"), "color": GHOST, "kind": "wave"})
	Star.going(t, 0.5, beats + 1, func(k: int) -> bool:
		var met := t.foes(at, radius if k < beats else radius * 0.5, 40)
		if k == beats:
			t.show("blast", at, Star.SEEN.merged({"radius": radius * 0.5, "color": GHOST}))
			for body in met:
				Star.hit(t, body, t.value("blast"), "magical", 0.7, {"explosion": true})
			Star.toss(t, met, at, 9.0, 6.0)
			return false
		CardKit.gather(t, met, at, 0.6)
		for body in met:
			Star.hit(t, body, t.value("shot"), "magical", 0.2)
			core.haunt(t.world, t.owner, body, 1)
		return true)


## Remembers who has fallen: those are who get up.
func _army_kill(t: Trigger) -> void:
	var def: EnemyDef = Content.enemies.get(t.victim)
	if def and def.boss.is_empty() and def.speed > 0.0:
		t.notes()["fallen"] = t.victim


func _grasp_army(t: Trigger) -> void:
	var at := t.world.zone_point(t.owner, 40.0)
	var count := int(t.value("count"))
	Star.show(t, "star_claw", at, {"radius": 3.0, "seconds": 1.2, "color": GHOST})
	for k in count:
		Star.later(t, 0.3 + 0.12 * k, func() -> void:
			var a := TAU * k / count
			Star.raise(t, str(t.notes().get("fallen", SERVANT)), Star.ground(t.world, at + Vector3(cos(a), 0.0, sin(a)) * 3.0), t.value("time"), count))


func _grasp_throw(t: Trigger) -> void:
	var taken: Array = []
	for body in CardKit.nearest(t, Star.me(t), t.value("radius"), int(t.value("count"))):
		var here := t.world.ref_pos(body)
		if body.kind == "enemy" and t.world.enemies.hold(body.id, Star.me(t) + (here - Star.me(t)) * 0.5 + Vector3.UP * 5.0, 1.0, 0.5):
			taken.append(t.world.encode_ref(body))
	if taken.is_empty():
		return
	Star.show(t, "star_claw", Star.ground(t.world, Star.me(t)), {"radius": 4.0, "seconds": 1.1, "color": GHOST})
	Star.later(t, 0.85, func() -> void:
		var at := t.world.zone_point(t.owner, 45.0)
		for code: int in taken:
			var body := t.world.decode_ref(code)
			if t.world.ref_alive(body):
				t.world.enemies.throw_at(body.id, at + Vector3(t.world.rng.randf_range(-1.5, 1.5), 0.0, t.world.rng.randf_range(-1.5, 1.5)), 0.6)
		Star.later(t, 0.65, func() -> void:
			t.show("blast", at, Star.SEEN.merged({"radius": 5.0, "color": GHOST}))
			for body in Star.blow(t, at, 5.0, t.value("damage"), "physical", 0.8):
				core.haunt(t.world, t.owner, body, MARKS)))


func _grasp_possess(t: Trigger) -> void:
	var at := t.world.zone_point(t.owner, 40.0)
	var met := t.foes(at, t.value("radius"), 40)
	met.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return t.world.ref_max_health(a) > t.world.ref_max_health(b))
	Star.show(t, "star_claw", at, {"radius": 2.0, "seconds": 1.0, "color": GHOST})
	var most := int(t.value("count"))
	var taken := 0
	for body in met:
		if taken < most and Star.turn(t, body, t.value("time"), most):
			taken += 1
			Star.line(t, Star.me(t), t.world.ref_pos(body), GHOST, 0.12, 0.6)
		else:
			Star.stun(t, body, t.value("stun_time"))


# --- The strafe --------------------------------------------------------------

func _dash() -> void:
	# Gone here and there at once; both places blow up.
	Star.ability("skill_dash", "dash_blink", {"distance": [10.0, 1.0, "UNIT_METRES", 16.0], "blast": [14.0, 1.5], "radius": [3.5, 0.5, "UNIT_METRES", 6.0],
		"cooldown": [4.0, 0.0, "UNIT_SECONDS", 2.2]}, {"color": GHOST, "predict": _predict_blink, "use": _dash_blink, "play": _dashed}.merged(DASH_KEPT))
	# Back, away from what he looks at; what stays behind goes off.
	Star.ability("skill_dash", "dash_back", {"distance": [9.0, 1.0, "UNIT_METRES", 15.0], "blast": [18.0, 2.0], "radius": [5.0, 0.0, "UNIT_METRES", 8.0],
		"cooldown": [4.0, 0.0, "UNIT_SECONDS", 2.2]}, {"color": GHOST, "predict": _predict_back, "use": _dash_back, "play": _dashed}.merged(DASH_KEPT))
	# Up, and down like a hammer.
	Star.ability("skill_dash", "dash_slam", {"distance": [7.0, 1.0, "UNIT_METRES", 11.0], "blast": [10.0, 2.5], "radius": [3.0, 0.25, "UNIT_METRES", 6.0],
		"stun_time": [0.2, 0.04, "UNIT_SECONDS", 1.6], "cooldown": [4.5, 0.0, "UNIT_SECONDS", 2.7]},
		{"color": GOLD, "predict": _predict_slam, "use": _dash_slam, "play": _dashed}.merged(DASH_KEPT))
	# Shoulder first: whoever is in the way is carried along.
	Star.ability("skill_dash", "dash_charge", {"distance": [12.0, 1.0, "UNIT_METRES", 18.0], "blast": [8.0, 3.0], "stun_time": [0.2, 0.03, "UNIT_SECONDS", 1.6],
		"cooldown": [5.0, 0.0, "UNIT_SECONDS", 3.0]}, {"color": GOLD, "predict": _predict_charge, "use": _dash_charge, "play": _dashed}.merged(DASH_KEPT))
	# A wake of cold fire that stays.
	Star.ability("skill_dash", "dash_trail", {"distance": [7.0, 1.0, "UNIT_METRES", 13.0], "shot": [4.0, 0.4], "time": [4.0, 0.2, "UNIT_SECONDS", 7.0],
		"cooldown": [3.0, 0.0, "UNIT_SECONDS", 1.8]}, {"color": GHOST, "predict": _predict_trail, "use": _dash_trail, "play": _dashed}.merged(DASH_KEPT))
	api.motor_state({"star_slam": 0.0})


func _dashed(p: Player) -> void:
	p.play_dash(GHOST)


static func _far(id: String, level: int) -> float:
	return (Content.abilities[id] as AbilityDef).upgrade("distance", Abilities.predicted_level(id, "distance", level))


func _predict_blink(motor: Dictionary, frame: Array, _stats: Dictionary, level: int) -> void:
	PlayerMotor.burst(motor, PlayerMotor.move_direction(frame), _far("dash_blink", level) / 0.07, 0.07, true)
	InnatePack.predict_dash_haste(motor, "dash_blink", level)


func _predict_back(motor: Dictionary, frame: Array, _stats: Dictionary, level: int) -> void:
	PlayerMotor.burst(motor, -PlayerMotor.aim_dir(float(frame[3]), 0.0), _far("dash_back", level) / 0.25, 0.25, true)
	InnatePack.predict_dash_haste(motor, "dash_back", level)


func _predict_slam(motor: Dictionary, frame: Array, _stats: Dictionary, level: int) -> void:
	PlayerMotor.burst(motor, PlayerMotor.move_direction(frame), _far("dash_slam", level) / 0.45, 0.45)
	InnatePack.predict_dash_haste(motor, "dash_slam", level)
	motor["star_slam"] = 0.45


func _predict_charge(motor: Dictionary, frame: Array, _stats: Dictionary, level: int) -> void:
	PlayerMotor.burst(motor, PlayerMotor.aim_dir(float(frame[3]), 0.0), _far("dash_charge", level) / 0.45, 0.45)
	InnatePack.predict_dash_haste(motor, "dash_charge", level)


func _predict_trail(motor: Dictionary, frame: Array, _stats: Dictionary, level: int) -> void:
	PlayerMotor.burst(motor, PlayerMotor.move_direction(frame), _far("dash_trail", level) / 0.2, 0.2, true)
	InnatePack.predict_dash_haste(motor, "dash_trail", level)


func _burst(t: Trigger, at: Vector3, color: Color) -> Array[Dictionary]:
	t.show("blast", at, Star.SEEN.merged({"radius": t.value("radius"), "color": color}))
	return Star.blow(t, at, t.value("radius"), t.value("blast"), "magical", 0.5)


func _dash_blink(t: Trigger) -> void:
	_burst(t, Star.me(t), GHOST)
	Star.later(t, 0.1, func() -> void: _burst(t, Star.me(t), GHOST))


func _dash_back(t: Trigger) -> void:
	var at := Star.ground(t.world, Star.me(t))
	Star.show(t, "star_totem", at, {"kind": "echo", "seconds": 0.8, "color": GHOST})
	Star.hide(t, true)
	Star.later(t, 0.8, func() -> void:
		_burst(t, at + Vector3.UP, GHOST)
		Star.hide(t, false))


func _dash_slam(t: Trigger) -> void:
	Star.later(t, 0.47, func() -> void:
		var at := Star.me(t)
		for body in _burst(t, at, GOLD):
			Star.stun(t, body, t.value("stun_time"))
		t.show("shockwave", Star.ground(t.world, at), {"radius": t.value("radius"), "color": GOLD}))


func _dash_charge(t: Trigger) -> void:
	var met := {}
	Star.going(t, 0.05, 10, func(_k: int) -> bool:
		var ahead := Star.ahead(t)
		for body in t.foes(Star.me(t) + ahead * 1.2, 2.2, 12):
			var code := t.world.encode_ref(body)
			if not met.has(code):
				met[code] = true
				Star.hit(t, body, t.value("blast"), "physical", 0.7)
				Star.stun(t, body, t.value("stun_time"))
			if body.kind == "enemy" and t.world.ref_alive(body):
				t.world.enemies.hold(body.id, Star.ground(t.world, Star.me(t) + ahead * 2.6), 0.12, 0.05)
		return true)


func _dash_trail(t: Trigger) -> void:
	Star.going(t, 0.05, 5, func(_k: int) -> bool:
		_fire(t, Star.ground(t.world, Star.me(t)), 1.8, t.value("time"), t.value("shot") * 0.5, GHOST)
		return true)


## Burning ground: `amount` every half a second.
func _fire(t: Trigger, at: Vector3, radius: float, seconds: float, amount: float, color: Color) -> void:
	Star.patch(t, at, radius, seconds, 0.5, color, func(body: Dictionary) -> void: t.deal(body, amount), "fire")


# --- The ghost's tide --------------------------------------------------------

func _tide() -> void:
	# The emptier the ghost arm, the wilder he is.
	Star.passive("ghost_tide", "tide_ebb", {"speed": [30.0, 10.0, "%"], "haste": [65.0, 7.5, "%"], "crit": [45.0, 7.5, "%"]},
		_tided({"tick": _tide_ebb}))
	# Every ability is paid for with blood, and the blood strengthens him.
	Star.passive("ghost_tide", "tide_blood", {"cost": [6.0, 0.0, "%"], "share": [10.0, 1.0, "%"], "count": [5.0, 0.0], "time": [6.0, 0.5, "UNIT_SECONDS", 10.0]},
		_tided({"ability": _tide_blood}))
	# Mana spent gathers into a wave.
	Star.passive("ghost_tide", "tide_storm", {"mana": [40.0, 0.0], "damage": [60.0, 6.0], "radius": [9.0, 0.75, "UNIT_METRES", 15.0]},
		_tided({"ability": _tide_storm}))
	# Still water: standing he gathers strength.
	Star.passive("ghost_tide", "tide_still", {"share": [100.0, 7.5, "%"], "crit": [70.0, 7.5, "%"], "time": [1.5, 0.0, "UNIT_SECONDS"]},
		_tided({"tick": _tide_still}))
	# Each ability drags them in to him.
	Star.passive("ghost_tide", "tide_undertow", {"radius": [8.0, 0.0, "UNIT_METRES", 14.0], "damage": [12.0, 1.2], "slow_time": [1.2, 0.1, "UNIT_SECONDS", 4.0]},
		_tided({"ability": _tide_undertow}))


## A working of the tide: the full mana its levels bring stays with it.
static func _tided(triggers: Dictionary) -> Dictionary:
	return {"growth": {"max_mana": 10.0}, "triggers": triggers}


func _tide_ebb(t: Trigger) -> void:
	var p := CardKit.player(t)
	if p:
		Star.lean(t, {"move_speed_pct": t.value("speed"), "attack_speed_pct": t.value("haste"), "crit_chance": t.value("crit")},
			1.0 - p.mana / maxf(float(p.stats.max_mana), 1.0))


func _tide_blood(t: Trigger) -> void:
	var p := CardKit.player(t)
	if p == null or CardKit.is_primary(t):
		return
	p.hp = maxf(p.hp - float(p.stats.max_health) * t.value("cost") / 100.0, 1.0)
	var fresh := t.world.run_time < float(t.notes().get("until", 0.0))
	var stacks := mini((int(t.notes().get("stacks", 0)) if fresh else 0) + 1, int(t.value("count")))
	t.notes()["stacks"] = stacks
	Star.boost(t, {"damage_pct": t.value("share") * stacks, "attack_speed_pct": t.value("share") * stacks * 0.5}, t.value("time"))
	t.show("star_cone", Star.me(t), {"dir": Vector3.UP, "radius": 2.0, "angle": 50.0, "color": BLOOD})


func _tide_storm(t: Trigger) -> void:
	var def: AbilityDef = Content.abilities.get(t.ability)
	if def == null or def.mana_cost <= 0.0:
		return
	var spent := float(t.notes().get("spent", 0.0)) + def.at("mana_cost", t.world.ref_level(t.owner, def.id, "mana_cost"), def.mana_cost)
	if spent >= t.value("mana"):
		spent = fmod(spent, t.value("mana"))
		var at := Star.me(t)
		t.show("shockwave", at, Star.SEEN.merged({"radius": t.value("radius"), "color": GHOST}))
		var met := t.area(at, t.value("radius"), t.value("damage"), "magical", 32)
		t.arcs(at, met.slice(0, 8))
		Star.toss(t, met, at, 6.0, 4.0)
	t.notes()["spent"] = spent


func _tide_still(t: Trigger) -> void:
	Star.lean(t, {"damage_pct": t.value("share"), "crit_chance": t.value("crit")}, t.still_for() / t.value("time"))


func _tide_undertow(t: Trigger) -> void:
	if CardKit.is_dash(t) or not CardKit.rested(t, "pull", 0.6):
		return
	var at := Star.me(t)
	var met := t.area(at, t.value("radius"), t.value("damage"), "magical", 24)
	if met.is_empty():
		return
	Star.show(t, "star_zone", Star.ground(t.world, at), {"radius": t.value("radius"), "seconds": 0.8, "color": GHOST, "kind": "wave"})
	for body in met:
		if body.kind == "enemy" and t.world.ref_alive(body):
			t.world.enemies.knock(body.id, (at - t.world.enemies.pos[body.id]).normalized() * 16.0)
			t.apply(body, "slow", 1.0, 2, t.value("slow_time"))


# --- Ghostliness -------------------------------------------------------------

func _ghostliness() -> void:
	# The third mark calls a skull down.
	Star.passive("ghostliness", "ghost_doom", {"count": [MARKS, 0.0], "damage": [45.0, 3.0], "radius": [2.5, 0.25, "UNIT_METRES", 5.0],
		"share": MARKED_SHARE}, {"triggers": {"damage_bonus": _marked_blow}})
	# What is marked leaks: every blow at it is a sip.
	Star.passive("ghostliness", "ghost_leak", {"heal": [6.0, 0.75], "mana": [4.0, 0.375], "share": MARKED_SHARE},
		{"triggers": {"hit": _leak_hit, "damage_bonus": _marked_blow}})
	# Marks weigh: slower with each, and at the last one the ground has him.
	Star.passive("ghostliness", "ghost_weight", {"count": [MARKS, 0.0], "stun_time": [1.6, 0.075, "UNIT_SECONDS", 3.0], "slow_time": [2.5, 0.25, "UNIT_SECONDS", 5.0],
		"share": MARKED_SHARE}, {"triggers": {"damage_bonus": _marked_blow}})
	# A marked one's death goes over to the next.
	Star.passive("ghostliness", "ghost_plague", {"damage": [20.0, 1.5], "count": [3.0, 0.25, "#", 7.0], "radius": [9.0, 0.75, "UNIT_METRES", 15.0]},
		{"triggers": {"kill": _plague_kill}})
	# Some of the marked get up again, on his side.
	Star.passive("ghostliness", "ghost_army", {"chance": [35.0, 1.5, "%", 60.0], "time": [10.0, 0.5, "UNIT_SECONDS", 20.0], "count": [3.0, 0.5, "#", 8.0]},
		{"triggers": {"kill": _army_rises}})


## Called for a body of his that a blow has marked, when his ghostliness is one of these (main.gd haunt).
func marked(world: World, source: Dictionary, target: Dictionary, stacks: int, id: String) -> void:
	var t := world.ref_trigger(source, id)
	t.apply(target, "star_mark", 1.0, stacks)
	if id not in ["ghost_doom", "ghost_weight"]:
		return
	if id == "ghost_weight":
		t.apply(target, "slow", 1.0, 1, t.value("slow_time"))
	if Effects.stacks(world, target, "star_mark") < MARKS or not _again(t, target, 3.0):
		return
	# On the next tick: this is told in the middle of a blow.
	var code := world.encode_ref(target)
	world.after(0.0, func() -> void:
		var body := world.decode_ref(code)
		if not world.ref_alive(body):
			return
		if id == "ghost_weight":
			Star.stun(t, body, t.value("stun_time"))
			Star.show(t, "star_claw", Star.ground(world, world.ref_pos(body)), {"radius": 0.9, "seconds": t.value("stun_time"), "color": GHOST})
			return
		var at := world.ref_pos(body)
		t.seek("seeker_skull", at + Vector3.UP * 8.0, body, 0.4, func(there: Vector3, _body: Dictionary) -> void:
			t.show("blast", there, {"radius": t.value("radius"), "color": GHOST})
			t.area(there, t.value("radius"), t.value("damage"))))


## Whether the same body may be struck by its marks again.
static func _again(t: Trigger, body: Dictionary, seconds: float) -> bool:
	return CardKit.rested(t, "at%d" % t.world.encode_ref(body), seconds)


## What levels add to the damage the marked take.
func _marked_blow(t: Trigger) -> float:
	var share := t.value("share") / 100.0
	# The working's own blow (doom's blast) is the number its text tells: no share on top of it.
	if share <= 0.0 or t.source == t.item.id:
		return 0.0
	return share if Effects.stacks(t.world, t.target, "star_mark") > 0 else 0.0


func _leak_hit(t: Trigger) -> void:
	if Effects.stacks(t.world, t.target, "star_mark") > 0 and CardKit.rested(t, "sip", 0.12):
		t.heal(t.value("heal"))
		t.world.restore_mana(t.owner, t.value("mana"))


func _plague_kill(t: Trigger) -> void:
	if int(t.victim_effects.get("star_mark", 0)) <= 0:
		return
	var met := CardKit.nearest(t, t.position, t.value("radius"), int(t.value("count")))
	t.arcs(t.position, met)
	for body in met:
		t.deal(body, t.value("damage"))
		if t.world.ref_alive(body):
			t.apply(body, "star_mark", 1.0, MARKS)


func _army_rises(t: Trigger) -> void:
	if int(t.victim_effects.get("star_mark", 0)) > 0 and t.times(t.value("chance") / 100.0) > 0:
		var def: EnemyDef = Content.enemies.get(t.victim)
		if def and def.boss.is_empty() and def.speed > 0.0:
			Star.raise(t, t.victim, Star.ground(t.world, t.position), t.value("time"), int(t.value("count")))


# --- Running -----------------------------------------------------------------

func _sprint() -> void:
	var stats := {"stats": {"sprint": 1.0}, "growth": {"sprint": 0.0, "sprint_pct": 5.0}, "ends": InnatePack.SPRINT_ENDS.duplicate()}
	var run := InnatePack.RUN_VALUES
	# The longer he runs, the faster.
	Star.passive("skill_sprint", "sprint_rush", {"speed": [90.0, 5.0, "%", 150.0], "time": [3.0, -0.1, "UNIT_SECONDS", 2.0]}.merged(run), stats.merged({"triggers": {"tick": _sprint_rush}}))
	# The ground burns behind him.
	Star.passive("skill_sprint", "sprint_fire", {"shot": [11.0, 0.9], "time": [3.0, 0.15, "UNIT_SECONDS", 6.0]}.merged(run), stats.merged({"triggers": {"tick": _sprint_fire}}))
	# Nobody sees him run; the first blow out of it is a heavy one.
	Star.passive("skill_sprint", "sprint_ghost", {"delay": [1.2, 0.0, "UNIT_SECONDS"], "share": [90.0, 6.0, "%"]}.merged(run),
		stats.merged({"triggers": {"tick": _sprint_ghost, "damage_bonus": _ghost_blow, "hit": _ghost_struck}}))
	# He runs them down.
	Star.passive("skill_sprint", "sprint_ram", {"damage": [15.0, 3.0], "slow_time": [1.5, 0.15, "UNIT_SECONDS", 3.0]}.merged(run), stats.merged({"triggers": {"tick": _sprint_ram}}))
	# Every step charges him.
	Star.passive("skill_sprint", "sprint_battery", {"distance": [20.0, 0.0, "UNIT_METRES"], "damage": [55.0, 5.5], "count": [4.0, 0.25, "#", 8.0]}.merged(run),
		stats.merged({"triggers": {"tick": _sprint_battery, "hit": _battery_hit}}))


func _running(t: Trigger) -> bool:
	var p := CardKit.player(t)
	return p != null and bool(p.motor.grounded) and Vector2(p.velocity.x, p.velocity.z).length() > RUNNING and not t.sliding()


## Seconds he has run without a stop (short ones aside).
func _run_for(t: Trigger) -> float:
	var ran := float(t.notes().get("ran", 0.0))
	ran = ran + ItemTriggers.TICK if _running(t) else (ran if t.moving_fast() else maxf(ran - 4.0 * ItemTriggers.TICK, 0.0))
	t.notes()["ran"] = minf(ran, 60.0)
	return t.notes().ran


func _sprint_rush(t: Trigger) -> void:
	var share := _run_for(t) / t.value("time")
	if share > 1.0:
		t.notes()["ran"] = t.value("time")
	Star.lean(t, {"move_speed_pct": t.value("speed")}, share)


func _sprint_fire(t: Trigger) -> void:
	if _running(t):
		_fire(t, Star.ground(t.world, Star.me(t)), 1.5, t.value("time"), t.value("shot"), FIRE)


func _sprint_ghost(t: Trigger) -> void:
	var unseen := _run_for(t) >= t.value("delay")
	Star.hide(t, unseen)
	if unseen:
		t.notes()["blow"] = t.world.run_time + 1.5
		t.show("star_cone", Star.me(t), {"dir": Vector3.UP, "radius": 1.0, "angle": 40.0, "color": Color(GHOST, 0.4)})


func _ghost_blow(t: Trigger) -> float:
	return t.value("share") / 100.0 if not t.dot and t.world.run_time < float(t.notes().get("blow", 0.0)) else 0.0


func _ghost_struck(t: Trigger) -> void:
	t.notes()["blow"] = 0.0
	t.notes()["ran"] = 0.0
	Star.hide(t, false)


func _sprint_ram(t: Trigger) -> void:
	if not _running(t):
		return
	var at := Star.me(t)
	var met: Array[Dictionary] = []
	for body in t.foes(at + Star.ahead(t) * 0.6, 2.2, 12):
		if _again(t, body, 1.0):
			t.deal(body, t.value("damage"), "physical")
			t.apply(body, "slow", 1.0, 2, t.value("slow_time"))
			met.append(body)
	Star.toss(t, met, at, 9.0, 5.0)


func _sprint_battery(t: Trigger) -> void:
	var p := CardKit.player(t)
	if _running(t) and p:
		var gone := minf(float(t.notes().get("gone", 0.0)) + p.velocity.length() * ItemTriggers.TICK, t.value("distance"))
		if gone >= t.value("distance") and float(t.notes().get("gone", 0.0)) < gone:
			t.show("star_line", Star.me(t), {"to": Star.me(t) + Vector3.UP * 1.5, "color": GHOST})
		t.notes()["gone"] = gone


func _battery_hit(t: Trigger) -> void:
	if float(t.notes().get("gone", 0.0)) < t.value("distance"):
		return
	t.notes()["gone"] = 0.0
	var at := t.world.ref_pos(t.target)
	var met := CardKit.nearest(t, at, 9.0, int(t.value("count")))
	t.arcs(Star.me(t), met)
	for body in met:
		t.deal(body, t.value("damage"))


# --- Jumping -----------------------------------------------------------------

func _jump() -> void:
	var height := _jumps(PlayerMotor.DEFAULT_JUMP_HEIGHT)
	# Once more off the air.
	var double := _jumps(PlayerMotor.DEFAULT_JUMP_HEIGHT)
	double.stats["extra_jumps"] = 2.0
	double.growth["extra_jumps"] = 0.25
	double.ends["extra_jumps"] = 5.0
	Star.passive("skill_jump", "jump_double", {"count": [2.0, 0.25, "#", 5.0]}, double)
	# What goes up comes down on them.
	Star.passive("skill_jump", "jump_slam", {"damage": [10.0, 2.0], "radius": [3.0, 0.3, "UNIT_METRES", 6.0], "stun_time": [0.2, 0.03, "UNIT_SECONDS", 1.4]},
		_jumps(PlayerMotor.DEFAULT_JUMP_HEIGHT * 1.6).merged({"triggers": {"land": _jump_slam}}))
	# The jump key held in the air is a sail.
	Star.passive("skill_jump", "jump_glide", {"share": [60.0, 7.5, "%", 150.0]},
		_jumps(PlayerMotor.DEFAULT_JUMP_HEIGHT * 1.8).merged({"triggers": {"damage_bonus": _jump_glide}}))
	# Off a blast of his own.
	Star.passive("skill_jump", "jump_rocket", {"damage": [15.0, 3.0], "radius": [4.0, 0.0, "UNIT_METRES", 7.0], "height": [5.0, 0.6, "UNIT_METRES", 5.0 + InnatePack.JUMP_END]},
		_jumps(5.0).merged({"triggers": {"tick": _jump_rocket}}))
	# In the air there is nobody.
	Star.passive("skill_jump", "jump_ghost", {"share": [40.0, 0.0, "%", 75.0], "barrier": [20.0, 1.5]}, height.merged({"triggers": {"tick": _jump_ghost, "guard": _ghost_guard, "land": _ghost_land}}))


## The jump of a working whose first copy lifts him `height` metres: what its levels raise, and where that ends.
static func _jumps(height: float) -> Dictionary:
	return {"stats": {"jump_height": height}, "growth": InnatePack.JUMP_GROWTH.duplicate(), "ends": InnatePack.jump_ends(height),
		"whole": ["extra_jumps"]}


func _jump_slam(t: Trigger) -> void:
	var at := Star.me(t)
	var power := clampf(t.air_time, 1.0, 2.5)
	t.show("shockwave", Star.ground(t.world, at), Star.SEEN.merged({"radius": t.value("radius"), "color": GOLD}))
	for body in t.area(at, t.value("radius"), t.value("damage") * power, "physical", 24):
		Star.stun(t, body, t.value("stun_time"))


func _jump_glide(t: Trigger) -> float:
	return t.value("share") / 100.0 if t.airborne() else 0.0


func _jump_rocket(t: Trigger) -> void:
	var p := CardKit.player(t)
	var up: bool = p != null and not p.motor.grounded
	if up and not t.notes().get("up", false) and p.velocity.y > 2.0:
		var at := Star.ground(t.world, p.position)
		t.show("blast", at, Star.SEEN.merged({"radius": t.value("radius"), "color": FIRE}))
		Star.toss(t, t.area(at, t.value("radius"), t.value("damage"), "physical", 24), at, 6.0, 5.0)
	t.notes()["up"] = up


func _jump_ghost(t: Trigger) -> void:
	Star.hide(t, t.airborne())


func _ghost_guard(t: Trigger) -> float:
	return t.value("share") / 100.0 if t.airborne() else 0.0


func _ghost_land(t: Trigger) -> void:
	t.barrier(t.value("barrier"), 4.0, t.value("barrier") * 3.0)


# --- Sliding -----------------------------------------------------------------

func _slide() -> void:
	var slide := _slides()
	var down := InnatePack.SLIDE_VALUES
	# Ice under him, and under them.
	Star.passive("skill_slide", "slide_ice", {"time": [4.0, 0.6, "UNIT_SECONDS", 8.0], "stun_time": [0.8, 0.08, "UNIT_SECONDS", 1.6]}.merged(down),
		_slides({"slide_duration_pct": 80.0}).merged({"triggers": {"tick": _slide_ice}}))
	# Knives out to both sides.
	Star.passive("skill_slide", "slide_blades", {"damage": [28.0, 2.8], "radius": [3.2, 0.0, "UNIT_METRES", 5.0]}.merged(down), slide.merged({"triggers": {"tick": _slide_blades}}))
	# Nothing touches him on his back, and he gets up with a shield.
	Star.passive("skill_slide", "slide_shield", {"barrier": [12.0, 1.5]}.merged(down),
		_slides({"slide_invulnerable": 1.0}).merged({"triggers": {"tick": _slide_shield}}))
	# Everything is ready again when he is up.
	Star.passive("skill_slide", "slide_reload", {"mana": [12.0, 2.0], "delay": [6.0, -0.5, "UNIT_SECONDS", 3.0]}.merged(down), slide.merged({"triggers": {"tick": _slide_reload}}))
	# They are dragged along behind him.
	Star.passive("skill_slide", "slide_magnet", {"radius": [8.0, 1.0, "UNIT_METRES", 14.0], "count": [8.0, 1.0, "#", 18.0]}.merged(down), slide.merged({"triggers": {"tick": _slide_magnet}}))


## The slide of a working, with the speed and the length its levels bring. stats: what it has of its own from the start.
static func _slides(stats: Dictionary = {}) -> Dictionary:
	return {"stats": {"slide": 1.0, "slide_speed": PlayerMotor.SLIDE_MIN_SPEED}.merged(stats),
		"growth": {"slide": 0.0, "slide_duration_pct": 35.0, "slide_speed": InnatePack.SLIDE_SPEED_STEP},
		"ends": {"slide_speed": InnatePack.SLIDE_SPEED_END,
			"slide_duration_pct": InnatePack.SLIDE_LENGTH_END + float(stats.get("slide_duration_pct", 0.0))}}


func _down(t: Trigger) -> bool:
	var p := CardKit.player(t)
	return p != null and p.motor.slide_vel != Vector3.ZERO


func _slide_ice(t: Trigger) -> void:
	if not _down(t):
		return
	Star.patch(t, Star.ground(t.world, Star.me(t)), 2.2, t.value("time"), 0.5, COLD, func(body: Dictionary) -> void:
		t.apply(body, "slow", 1.0, 1, 1.5)
		if Effects.stacks(t.world, body, "slow") >= 3 and _again(t, body, 5.0):
			t.apply(body, "freeze", 1.0, 1, t.value("stun_time")), "frost")


func _slide_blades(t: Trigger) -> void:
	if not _down(t):
		return
	Star.show(t, "star_orbit", Star.me(t), {"peer": t.owner.id, "count": 3, "radius": t.value("radius") * 0.6, "seconds": 0.5, "kind": "blade", "color": COLD})
	for body in t.area(Star.me(t), t.value("radius"), t.value("damage"), "physical", 16):
		t.apply(body, "bleed", 1.0, 1)


func _slide_shield(t: Trigger) -> void:
	if _down(t):
		t.barrier(t.value("barrier"), 5.0, t.value("barrier") * 5.0)


func _slide_reload(t: Trigger) -> void:
	var p := CardKit.player(t)
	if not _down(t) or p == null or not CardKit.rested(t, "back", t.value("delay")):
		return
	CardKit.give_back(p, true)
	for id: String in p.ability_state:
		var w: WeaponDef = (Content.abilities[id] as AbilityDef).weapon
		var s: Array = p.ability_state[id]
		if w and w.kind != "throwing" and w.magazine > 0:
			s[WeaponDef.ROUNDS] = s[WeaponDef.TOP]
	t.world.restore_mana(t.owner, t.value("mana"))
	t.show("star_line", Star.me(t), {"to": Star.me(t) + Vector3.UP * 1.4, "color": GOLD})


func _slide_magnet(t: Trigger) -> void:
	if not _down(t):
		return
	var at := Star.me(t)
	for body in CardKit.nearest(t, at, t.value("radius"), int(t.value("count"))):
		if body.kind == "enemy":
			t.world.enemies.knock(body.id, (at - t.world.enemies.pos[body.id]).normalized() * 18.0)
	Star.show(t, "star_zone", Star.ground(t.world, at), {"radius": t.value("radius"), "seconds": 0.5, "color": GHOST, "kind": "wave"})


# --- What moves another way ----------------------------------------------------

## Server and the owner's prediction: a dash that goes up and comes down, and the sail of a glide.
func _on_velocity(ctx: Dictionary) -> void:
	var motor: Dictionary = ctx.motor
	var left := float(motor.star_slam)
	if left > 0.0:
		left -= float(ctx.delta)
		motor["star_slam"] = maxf(left, 0.0)
		ctx.velocity.y = 9.0 if left > 0.24 else -26.0
		return
	if ctx.velocity.y < -GLIDE and not motor.grounded and ctx.body is Player and (ctx.body as Player).items.has("jump_glide") \
			and PlayerMotor.down(ctx.frame, "jump"):
		ctx.velocity.y = -GLIDE
