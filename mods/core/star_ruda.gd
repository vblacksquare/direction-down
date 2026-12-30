extends RefCounted
## What a dead star makes of the abilities of Ruda, the mage: five variations of each (dead_star.gd). Her fire still burns,
## her blood still defiles; how they get to a body is another matter.

const CardKit := preload("card_kit.gd")
const Star := preload("star_tools.gd")
const Ruda := preload("ruda.gd")
const Trigger := ItemTriggers.Trigger  # gdlint: ignore=constant-name

const FIRE := Ruda.FIRE
const BLOOD := Ruda.BLOOD
const VEIN := Ruda.VEIN
const SEA_AT := Ruda.BURST_AT
const FIRE_AT := Ruda.FIRE_AT
## Falling faster than this, m/s, she is a comet.
const COMET := 14.0
## How much weaker blows on her are while her rebirth runs, percent. The same at every level.
const REBIRTH_LESS := 33.0

var api: ModApi
var ruda: Object


func _init(p_api: ModApi, p_ruda: Object) -> void:
	api = p_api
	ruda = p_ruda
	_beam()
	_fire()
	_sea()
	_levitation()
	_defilement()
	_hoard()
	_field()


## What a circle round her reaches from the air, the nearest first: enemies as her fire finds them (ruda.gd `_within`:
## flat, with their own size, REACH_UP up and down); other foes by the plain distance.
func _below(t: Trigger, radius: float) -> Array[Dictionary]:
	var me := Star.me(t)
	var peer: int = t.owner.id if t.is_player() else 0
	var out: Array[Dictionary] = ruda._around(t.world, me, radius)
	out = out.filter(func(body: Dictionary) -> bool: return not t.world.enemies.sides.spared(body.id, peer))
	out.append_array(t.foes(me, radius, Star.ANY).filter(func(body: Dictionary) -> bool: return body.kind != "enemy"))
	# By the side of the body, so that a boss she stands at comes before the small ones around him.
	var far := func(body: Dictionary) -> float:
		var way := t.world.ref_pos(body) - me
		return Vector2(way.x, way.z).length() - (t.world.enemies.radius_of(body.id) if body.kind == "enemy" else 0.0)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return far.call(a) < far.call(b))
	return out


# --- The beam ----------------------------------------------------------------

func _beam() -> void:
	var stream := {"weapon": null, "attack": true, "hold": true, "armed": false, "animation": "ruda_channel", "sound": "", "color": BLOOD}
	# A narrow spray that hits everyone in it.
	Star.ability("ruda_beam", "beam_scatter", {"damage": [5.5, 0.2], "range": [12.0, 0.0, "UNIT_METRES"], "cooldown": [0.15, 0.0, "UNIT_SECONDS"]}
		.merged(_beam_levels(1.8)), stream.merged({"mana_cost": 1.8, "use": _beam_scatter}))
	# It stays where she leaves it and goes on by itself.
	Star.ability("ruda_beam", "beam_anchor", {"shot": [3.0, 0.125], "range": [20.0, 0.0, "UNIT_METRES"], "time": [7.0, 0.25, "UNIT_SECONDS", 12.0],
		"count": [3.0, 0.0], "cooldown": [1.4, 0.0, "UNIT_SECONDS"]}.merged(_beam_levels(14.0)),
		stream.merged({"mana_cost": 14.0, "animation": "ruda_cast", "sound": "ruda_fire", "use": _beam_anchor}))
	# Two arteries turn round her like the hands of a clock.
	Star.ability("ruda_beam", "beam_orbit", {"damage": [22.0, 0.75], "range": [5.5, 0.0, "UNIT_METRES"], "count": [4.0, 0.0, "#"], "time": [4.0, 0.125, "UNIT_SECONDS", 6.0],
		"cooldown": [4.0, 0.0, "UNIT_SECONDS"]}.merged(_beam_levels(24.0)),
		stream.merged({"mana_cost": 24.0, "animation": "ruda_burst", "sound": "ruda_fire", "use": _beam_orbit}))
	# It rains out of nothing where she looks.
	Star.ability("ruda_beam", "beam_rain", {"damage": [9.0, 0.3], "radius": [3.0, 0.3, "UNIT_METRES", 7.0], "range": [40.0, 0.0, "UNIT_METRES"],
		"cooldown": [0.25, 0.0, "UNIT_SECONDS"]}.merged(_beam_levels(3.0)), stream.merged({"mana_cost": 3.0, "use": _beam_rain}))
	# All of it in one thrust through everybody.
	Star.ability("ruda_beam", "beam_lance", {"damage": [Ruda.BEAM_DAMAGE, 2.0], "range": [45.0, 0.0, "UNIT_METRES"], "cooldown": [0.95, 0.0, "UNIT_SECONDS"]}
		.merged(_beam_levels(11.0)), stream.merged({"mana_cost": 11.0, "animation": "ruda_cast", "sound": "ruda_fire", "use": _beam_lance,
		"impact": {"push": 4.0, "force": "heavy"}}))


## What levels raise of the beam itself, in its variations too: what a use costs and the share of full mana.
static func _beam_levels(cost: float) -> Dictionary:
	# The same part of the cost a level as the beam's own, and the same end.
	return {"mana_cost": [cost, cost * Ruda.MANA_STEP / Ruda.BEAM_MANA, "", cost * Ruda.MANA_END / Ruda.BEAM_MANA],
		"mana_share": Ruda.BEAM_LEVELS.mana_share}


## A number of her blood: stronger with all the mana she has, like the beam's own.
func _blood(t: Trigger, name: String) -> float:
	# The share of it is raised by levels of the beam's variations; the sea's keep the first.
	var share := t.value("mana_share") if t.item.variant_of == "ruda_beam" else Ruda.BEAM_SHARE
	return t.value(name) * (0.75 + 0.00025 * share * float(t.world.ref_stats(t.owner).get("max_mana", 50.0)))


func _bleed(t: Trigger, body: Dictionary, name: String, proc: float, share := 1.0) -> void:
	Star.hit(t, body, _blood(t, name) * share, "blood", proc)


func _beam_scatter(t: Trigger) -> void:
	var aim := t.world.ref_aim(t.owner)
	Star.show(t, "star_cone", aim.origin, {"dir": aim.dir, "radius": t.value("range"), "angle": 12.0, "color": BLOOD})
	for body in Star.in_jet(t, aim.origin, aim.dir, acos(0.98), t.value("range")):
		_bleed(t, body, "damage", 0.25)


func _beam_anchor(t: Trigger) -> void:
	Star.later(t, Ruda.RELEASE, func() -> void:
		var at := Star.me(t) + Star.ahead(t).rotated(Vector3.UP, -PI / 2.0) * 1.3
		var laid: Array = t.notes().get_or_add("beams", [])
		var mine := {"at": at}
		laid.append(mine)
		if laid.size() > int(t.value("count")):
			Star.show(t, "star_gone", laid.pop_front().at + Vector3.DOWN * 1.1)
		Star.show(t, "star_totem", at + Vector3.DOWN * 1.1, {"kind": "wound", "seconds": t.value("time"), "color": BLOOD, "radius": 1.0})
		var beats := int(t.value("time") / 0.2)
		Star.going(t, 0.2, beats, func(k: int) -> bool:
			if not laid.any(func(other: Dictionary) -> bool: return is_same(other, mine)):
				return false
			var near := CardKit.nearest(t, at, t.value("range"), 1)
			if not near.is_empty():
				Star.line(t, at, t.world.ref_pos(near[0]), BLOOD, 0.07, 0.22)
				_bleed(t, near[0], "shot", 0.08)
			if k == beats - 1:
				laid.erase(mine)
			return true))


func _beam_orbit(t: Trigger) -> void:
	var turn := 2.6
	var far := t.value("range")
	var from: float = t.world.players[t.owner.id].yaw + PI if t.is_player() else 0.0
	for k in 2:
		Star.show(t, "star_sweep", Star.me(t), {"peer": t.owner.id, "radius": far, "turn": turn, "begin": from + PI * k, "seconds": t.value("time"), "color": BLOOD})
	Star.going(t, 0.1, int(t.value("time") / 0.1), func(n: int) -> bool:
		_sweep(t, from + turn * n * 0.1, far, 2, int(t.value("count")))
		return true)


## Of the `most` bodies nearest to her, those `hands` lines through her are passing now, each met once in a while.
func _sweep(t: Trigger, angle: float, far: float, hands: int, most: int) -> void:
	var me := Star.me(t)
	for body in _below(t, far).slice(0, most):
		var way := t.world.ref_pos(body) - me
		var off := absf(wrapf(atan2(way.x, way.z) - angle, -PI / hands, PI / hands))
		if off < 0.2 + 0.6 / maxf(Vector2(way.x, way.z).length(), 0.6) and CardKit.rested(t, "at%d" % t.world.encode_ref(body), 0.35):
			_bleed(t, body, "damage", 1.0)


func _beam_rain(t: Trigger) -> void:
	var at := t.world.zone_point(t.owner, t.value("range"))
	Star.show(t, "star_zone", at, {"radius": t.value("radius"), "seconds": 0.75, "color": BLOOD, "kind": "blood"})
	for body in t.foes(at, t.value("radius"), 24):
		_bleed(t, body, "damage", 0.5)


func _beam_lance(t: Trigger) -> void:
	Star.later(t, Ruda.RELEASE, func() -> void:
		var from: Vector3 = t.world.ref_aim(t.owner).origin
		var to := Star.way_end(t, t.value("range"))
		t.world.counters.shots += 1
		Star.line(t, from, to, BLOOD, 0.22, 0.4)
		for body in Star.on_line(t, from, to, 0.6):
			_bleed(t, body, "damage", 2.0))


# --- The fire ----------------------------------------------------------------

func _fire() -> void:
	# From above, where she looks.
	Star.ability("ruda_fire", "fire_meteor", {"damage": [30.0, 2.0], "radius": [5.0, 0.5, "UNIT_METRES", 9.0], "power": [40.0, 5.0, "%"],
		"cooldown": [4.5, -0.1, "UNIT_SECONDS", 2.7]}, {"reach": 45.0, "use": _fire_meteor, "play": _call})
	# It creeps over the ground from one to the next.
	Star.ability("ruda_fire", "fire_snake", {"shot": [5.0, 0.3], "time": [6.0, 0.0, "UNIT_SECONDS"], "speed": [11.0, 0.0, "UNIT_METRES_PER_SECOND"], "power": [25.0, 2.0, "%"],
		"cooldown": [5.0, -0.25, "UNIT_SECONDS", 4.0]}, {"use": _fire_snake, "play": _call})
	# Embers that wait in the ground.
	Star.ability("ruda_fire", "fire_mines", {"blast": [12.0, 0.75], "radius": [3.0, 0.25, "UNIT_METRES", 5.0], "count": [3.0, 0.25, "#", 6.0], "power": [20.0, 0.0, "%"],
		"cooldown": [3.75, -0.075, "UNIT_SECONDS", 2.2]}, {"reach": 35.0, "use": _fire_mines, "play": _call})
	# A ring of fire that goes where she goes.
	Star.ability("ruda_fire", "fire_shield", {"shot": [2.5, 0.15], "radius": [5.0, 0.75, "UNIT_METRES", 9.0], "time": [4.5, 0.15, "UNIT_SECONDS", 7.0], "barrier": [18.0, 2.0], "power": [10.0, 0.0, "%"],
		"cooldown": [7.0, -0.125, "UNIT_SECONDS", 4.5]}, {"use": _fire_shield, "play": _call})
	# Small ones that know the way.
	Star.ability("ruda_fire", "fire_spirits", {"damage": [15.0, 0.75], "count": [6.0, 0.335, "#", 14.0], "range": [28.0, 0.0, "UNIT_METRES"], "power": [25.0, 0.0, "%"],
		"cooldown": [3.5, -0.075, "UNIT_SECONDS", 2.0]}, {"use": _fire_spirits, "play": _call})


## Fire is called out of the ground, the same for all of them.
func _call(p: Player) -> void:
	if p.world.fx_root():
		Fx.play("ruda_gather", p.world.fx_root(), {"position": p.position, "player": p, "seconds": FIRE_AT, "important": p.is_local})
		p.kick_camera(Vector3(-10.0, 0.0, 0.0))


func _scorch(t: Trigger, at: Vector3, radius: float, name: String, stacks: int, proc := 0.5) -> void:
	t.show("blast", at, Star.SEEN.merged({"radius": radius, "color": FIRE}))
	for body in Star.blow(t, at, radius, t.value(name), "magical", proc):
		Star.burn(t, body, stacks, t.value("power") / 100.0 if t.item.values.has("power") else 1.0)


func _fire_meteor(t: Trigger) -> void:
	Star.later(t, FIRE_AT, func() -> void:
		var at := t.world.zone_point(t.owner, 45.0)
		Star.show(t, "star_zone", at, {"radius": t.value("radius"), "seconds": 0.9, "color": FIRE})
		Star.show(t, "star_drop", at, {"radius": t.value("radius") * 0.6, "color": FIRE, "wait": 0.55})
		Star.later(t, 0.75, func() -> void:
			_scorch(t, at, t.value("radius"), "damage", 3, 1.0)
			Star.toss(t, t.foes(at, t.value("radius") * 0.6, 24), at, 5.0, 7.0)))


func _fire_snake(t: Trigger) -> void:
	Star.later(t, FIRE_AT, func() -> void:
		var head := [Star.ground(t.world, Star.me(t) + Star.ahead(t) * 1.5), Star.ahead(t)]
		Star.going(t, 0.2, int(t.value("time") / 0.2), func(k: int) -> bool:
			var near := CardKit.nearest(t, head[0], 26.0, 3)
			# Not the one it lies on: on to the next, if there is one.
			var goal: Vector3 = head[0] + head[1]
			for body in near:
				goal = t.world.ref_pos(body)
				if CardKit.rested(t, "at%d" % t.world.encode_ref(body), 0.0) or near.size() == 1:
					break
			head[1] = ((goal - head[0]) * Vector3(1.0, 0.0, 1.0)).normalized() if not near.is_empty() else head[1]
			head[0] = Star.ground(t.world, head[0] + head[1] * t.value("speed") * 0.2)
			if k % 2 == 0:
				Star.show(t, "star_zone", head[0], {"radius": 1.6, "seconds": 1.4, "color": FIRE, "kind": "fire"})
			for body in t.foes(head[0], 2.4, 12):
				if CardKit.rested(t, "at%d" % t.world.encode_ref(body), 0.6):
					Star.hit(t, body, t.value("shot"), "magical", 0.3)
					Star.burn(t, body, 1, t.value("power") / 100.0)
			return true))


func _fire_mines(t: Trigger) -> void:
	Star.later(t, FIRE_AT, func() -> void:
		var at := t.world.zone_point(t.owner, 35.0)
		var count := int(t.value("count"))
		for k in count:
			var a := TAU * k / count
			Star.trap(t, Star.ground(t.world, at + Vector3(cos(a), 0.0, sin(a)) * 2.6), 2.6, 25.0, count * 4, {"kind": "mine", "color": FIRE},
				func(where: Vector3) -> void: _scorch(t, where, t.value("radius"), "blast", 2)))


func _fire_shield(t: Trigger) -> void:
	Star.later(t, FIRE_AT, func() -> void:
		var radius := t.value("radius")
		Star.show(t, "star_zone", Star.ground(t.world, Star.me(t)), {"peer": t.owner.id, "radius": radius, "seconds": t.value("time"), "color": FIRE, "kind": "fire"})
		t.barrier(t.value("barrier"), t.value("time"), t.value("barrier") * 2.0)
		Star.going(t, 0.3, int(t.value("time") / 0.3), func(_k: int) -> bool:
			var under := Star.me(t)
			for body in t.foes(under, radius + 2.0, 24) if under.y - Star.ground(t.world, under).y < 4.0 else t.foes(Star.ground(t.world, under), radius, 24):
				Star.hit(t, body, t.value("shot"), "magical", 0.2)
				Star.burn(t, body, 1, t.value("power") / 100.0)
			return true))


func _fire_spirits(t: Trigger) -> void:
	Star.later(t, FIRE_AT, func() -> void:
		var from := Star.me(t) + Vector3.UP * 0.8
		var near := CardKit.nearest(t, from, t.value("range"), 12)
		if near.is_empty():
			return
		for k in int(t.value("count")):
			var body := near[k % near.size()]
			t.seek("seeker_magma", from, body, 0.5 + 0.05 * k, func(_at: Vector3, now: Dictionary) -> void:
				if t.world.ref_alive(now):
					Star.hit(t, now, t.value("damage"), "magical", 0.2)
					Star.burn(t, now, 1, t.value("power") / 100.0), Star.SEEN))


# --- The sea of blood --------------------------------------------------------

func _sea() -> void:
	# It goes with her.
	Star.ability("ruda_sea", "sea_tide", {"shot": [10.0, 0.4], "radius": [12.0, 0.0, "UNIT_METRES"], "time": [12.0, 0.5, "UNIT_SECONDS", 20.0],
		"cooldown": [40.0, -1.25, "UNIT_SECONDS", 24.0]}, {"color": VEIN, "use": _sea_tide, "play": _open})
	# A heart is left in the ground, and every beat of it is felt.
	Star.ability("ruda_sea", "sea_heart", {"damage": [16.0, 1.0], "radius": [15.0, 0.0, "UNIT_METRES"], "heal": [4.0, 1.0], "time": [12.0, 0.5, "UNIT_SECONDS", 20.0],
		"cooldown": [40.0, -1.25, "UNIT_SECONDS", 24.0]}, {"color": BLOOD, "use": _sea_heart, "play": _open})
	# While it runs blows on her are weaker, and part of her health comes back at the end.
	Star.ability("ruda_sea", "sea_rebirth", {"time": [8.0, 0.0, "UNIT_SECONDS"], "share": [40.0, 0.0, "%"], "less": [REBIRTH_LESS, 0.0, "%"],
		"heal": [40.0, 7.5, "%", 100.0], "blast": [180.0, 12.0], "radius": [10.0, 0.0, "UNIT_METRES"],
		"cooldown": [50.0, -1.25, "UNIT_SECONDS", 34.0]}, {"color": BLOOD, "use": _sea_rebirth, "play": _open}, {"triggers": {"guard": _rebirth_guard}})
	# Whatever is defiled gives its blood up at once.
	Star.ability("ruda_sea", "sea_harvest", {"damage": [45.0, 2.0], "range": [35.0, 0.0, "UNIT_METRES"], "heal": [3.0, 1.0], "mana": [3.0, 0.75],
		"cooldown": [24.0, -0.6, "UNIT_SECONDS", 15.0]}, {"color": VEIN, "use": _sea_harvest, "play": _open})
	# The light goes out, and it burns from above.
	Star.ability("ruda_sea", "sea_eclipse", {"damage": [12.0, 0.75], "range": [28.0, 0.0, "UNIT_METRES"], "time": [7.0, 0.25, "UNIT_SECONDS", 12.0], "power": [20.0, 0.0, "%"],
		"cooldown": [42.0, -1.25, "UNIT_SECONDS", 26.0]}, {"color": FIRE, "use": _sea_eclipse, "play": _open})


func _open(p: Player) -> void:
	if p.world.fx_root():
		Fx.play("ruda_gather", p.world.fx_root(), {"position": p.position, "player": p, "seconds": SEA_AT, "blood": true, "size": 1.7, "important": true})
		p.kick_camera(Vector3(-24.0, 0.0, 8.0))


func _sea_tide(t: Trigger) -> void:
	Star.later(t, SEA_AT, func() -> void:
		var radius := t.value("radius")
		Star.show(t, "star_zone", Star.ground(t.world, Star.me(t)), {"peer": t.owner.id, "radius": radius, "seconds": t.value("time"), "color": BLOOD, "kind": "blood"})
		Star.going(t, 0.5, int(t.value("time") / 0.5), func(_k: int) -> bool:
			for body in t.foes(Star.ground(t.world, Star.me(t)), radius, 48):
				_bleed(t, body, "shot", 0.2)
			return true))


func _sea_heart(t: Trigger) -> void:
	Star.later(t, SEA_AT, func() -> void:
		# Before her, so that it does not stand between her and the camera.
		var at := Star.ground(t.world, Star.me(t) + Star.ahead(t) * 3.0)
		var radius := t.value("radius")
		Star.show(t, "star_totem", at, {"kind": "heart", "radius": radius, "seconds": t.value("time"), "color": BLOOD})
		Star.going(t, 1.0, int(t.value("time")), func(_k: int) -> bool:
			t.show("shockwave", at + Vector3.UP * 0.3, Star.SEEN.merged({"radius": radius, "color": BLOOD}))
			var met := t.foes(at, radius, 48)
			for body in met:
				_bleed(t, body, "damage", 0.4)
			if not met.is_empty():
				t.heal(t.value("heal"))
			return true))


func _sea_rebirth(t: Trigger) -> void:
	Star.later(t, SEA_AT, func() -> void:
		t.notes()["alive"] = t.world.run_time + t.value("time")
		Star.show(t, "star_zone", Star.ground(t.world, Star.me(t)), {"peer": t.owner.id, "radius": 2.5, "seconds": t.value("time"), "color": BLOOD, "kind": "blood"})
		Star.boost(t, {"damage_pct": t.value("share")}, t.value("time"))
		Star.later(t, t.value("time"), func() -> void:
			t.heal(t.world.ref_max_health(t.owner) * t.value("heal") / 100.0)
			t.show("blast", Star.me(t), Star.SEEN.merged({"radius": t.value("radius"), "color": BLOOD}))
			for body in t.foes(Star.me(t), t.value("radius"), 40):
				_bleed(t, body, "blast", 0.7)))


func _rebirth_guard(t: Trigger) -> float:
	return t.value("less") / 100.0 if t.world.run_time < float(t.notes().get("alive", 0.0)) else 0.0


func _sea_harvest(t: Trigger) -> void:
	Star.later(t, SEA_AT, func() -> void:
		var me := Star.me(t)
		var seen := 0
		for body in t.foes(me, t.value("range"), 64):
			var stacks := Effects.stacks(t.world, body, "defiled")
			if stacks <= 0:
				_bleed(t, body, "damage", 0.2)
				continue
			if seen < 16:
				seen += 1
				Star.line(t, t.world.ref_pos(body), me, BLOOD, 0.05, 0.5)
			_bleed(t, body, "damage", 0.6, 1.0 + stacks)
			t.heal(t.value("heal"))
			t.world.restore_mana(t.owner, t.value("mana")))


func _sea_eclipse(t: Trigger) -> void:
	Star.later(t, SEA_AT, func() -> void:
		Star.show(t, "star_zone", Star.ground(t.world, Star.me(t)), {"peer": t.owner.id, "radius": t.value("range"), "seconds": t.value("time"), "color": VEIN, "kind": "blood"})
		Star.going(t, 0.25, int(t.value("time") / 0.25), func(_k: int) -> bool:
			var met := t.foes(Star.me(t), t.value("range"), 64)
			if not met.is_empty():
				var at := Star.ground(t.world, t.world.ref_pos(met[t.world.rng.randi() % met.size()]))
				Star.show(t, "star_drop", at, {"radius": 2.4, "color": FIRE})
				Star.later(t, 0.18, func() -> void: _scorch(t, at, 3.0, "damage", 1, 0.4))
			return true))


# --- Levitation --------------------------------------------------------------

func _levitation() -> void:
	var step := Ruda.FLIGHT_STEP
	var flight := {"flight": 1.0, "mana_regen": Ruda.MANA_REGEN}
	# Crouch, and she comes down like a stone out of the sky.
	Star.passive("ruda_levitation", "lev_comet", {"damage": [16.0, 2.5], "radius": [5.0, 0.75, "UNIT_METRES", 9.0], "power": [50.0, 0.0, "%"]},
		{"stats": flight.merged({"flight_sink": 20.0}), "growth": step.merged({"flight_sink": 10.0}),
			"ends": Ruda.FLIGHT_ENDS.merged({"flight_sink": 220.0}), "triggers": {"tick": _lev_comet}})
	# High up she is a storm.
	Star.passive("ruda_levitation", "lev_storm", {"height": [6.0, 0.0, "UNIT_METRES"], "damage": [9.0, 0.75], "radius": [14.0, 0.0, "UNIT_METRES"]},
		{"stats": flight, "growth": step, "ends": Ruda.FLIGHT_ENDS.duplicate(), "triggers": {"tick": _lev_storm}})
	# Never higher than a man, but nobody is faster.
	Star.passive("ruda_levitation", "lev_ground", {"speed": [55.0, 3.5, "%", 125.0], "share": [40.0, 2.5, "%"], "height": [2.0, 0.0, "UNIT_METRES"]},
		{"stats": flight.merged({"flight_ceiling": 2.0 - Ruda.BODY.flight_ceiling, "flight_over_land": -1.0, "move_speed_pct": 55.0, "damage_pct": 40.0}),
			"growth": {"flight": 0.0, "flight_ceiling": 0.0, "flight_over_land": 0.0, "mana_regen": step.mana_regen, "move_speed_pct": 3.5,
			"damage_pct": 2.5, "armor": step.armor, "max_mana": step.max_mana}, "ends": {"move_speed_pct": 125.0}})
	# On and on without a stop, faster and faster, and whom she passes is cut.
	Star.passive("ruda_levitation", "lev_wings", {"speed": [50.0, 5.0, "%", 130.0], "damage": [8.0, 1.25]},
		{"stats": flight, "growth": step, "ends": Ruda.FLIGHT_ENDS.duplicate(), "triggers": {"tick": _lev_wings}})
	# Hung on one point of the sky she is hard to reach and hits hard.
	Star.passive("ruda_levitation", "lev_anchor", {"share": [35.0, 6.0, "%"], "barrier": [4.0, 0.75], "haste": [30.0, 6.0, "%"]},
		{"stats": flight, "growth": step, "ends": Ruda.FLIGHT_ENDS.duplicate(), "triggers": {"tick": _lev_anchor}})


static func _height(t: Trigger) -> float:
	var p := CardKit.player(t)
	return p.position.y - t.world.level.height_at(p.position.x, p.position.z) if p else 0.0


func _lev_comet(t: Trigger) -> void:
	var p := CardKit.player(t)
	if p == null:
		return
	var fell := bool(t.notes().get("fell", false))
	if p.velocity.y < -COMET:
		t.notes()["fell"] = true
		t.show("star_cone", p.middle(), {"dir": Vector3.UP, "radius": 4.0, "angle": 14.0, "color": FIRE})
	elif fell:
		t.notes()["fell"] = false
		if _height(t) < 2.0:
			var at := Star.ground(t.world, p.position)
			t.show("blast", at, Star.SEEN.merged({"radius": t.value("radius"), "color": FIRE}))
			var met := t.area(at, t.value("radius"), t.value("damage"), "magical", 32)
			for body in met:
				t.apply(body, "burn", t.value("power") / 100.0, 2)
			Star.toss(t, met, at, 7.0, 7.0)


func _lev_storm(t: Trigger) -> void:
	if _height(t) < t.value("height") or not CardKit.rested(t, "strike", 0.5):
		return
	var met := CardKit.nearest(t, Star.ground(t.world, Star.me(t)), t.value("radius"), 2)
	t.arcs(Star.me(t), met)
	for body in met:
		t.deal(body, t.value("damage"))


func _lev_wings(t: Trigger) -> void:
	var p := CardKit.player(t)
	if p == null:
		return
	var fast := Vector2(p.velocity.x, p.velocity.z).length() > 4.0
	var share := clampf(float(t.notes().get("wind", 0.0)) + (0.06 if fast else -0.25), 0.0, 1.0)
	t.notes()["wind"] = share
	Star.lean(t, {"move_speed_pct": t.value("speed")}, share)
	if share > 0.3:
		for body in _below(t, 3.0).slice(0, 8):
			if CardKit.rested(t, "at%d" % t.world.encode_ref(body), 0.8):
				t.deal(body, t.value("damage"), "blood")


func _lev_anchor(t: Trigger) -> void:
	var held := t.still_for() / 1.5
	Star.lean(t, {"damage_pct": t.value("share"), "attack_speed_pct": t.value("haste")}, held)
	if held >= 1.0 and CardKit.rested(t, "shell", 1.0):
		t.barrier(t.value("barrier"), 6.0, t.value("barrier") * 6.0)


# --- Defilement --------------------------------------------------------------

func _defilement() -> void:
	# The stack itself grows as hers does, only it begins fainter.
	var magic: Array = Ruda.DEFILED_LEVELS.magic
	var faint := Ruda.DEFILED_MAGIC * Ruda.STAR_FAINT
	var stack := Ruda.DEFILED_LEVELS.merged({"magic": [faint, magic[1], "%", magic[3] - Ruda.DEFILED_MAGIC + faint]}, true)
	# Full to the brim they burst.
	Star.passive("ruda_defilement", "def_brittle", {"count": [Ruda.DEFILED_STACKS, 0.0], "damage": [90.0, 4.0], "radius": [4.0, 0.375, "UNIT_METRES", 7.0]}
		.merged(stack), {})
	# One blood in all of them: what one feels, all do.
	Star.passive("ruda_defilement", "def_link", {"share": [100.0, 4.0, "%", 150.0], "radius": [12.0, 0.0, "UNIT_METRES"], "count": [6.0, 0.0]}
		.merged(stack), {"triggers": {"hit": _link_hit}})
	# Set on fire, it boils over.
	Star.passive("ruda_defilement", "def_boil", {"damage": [28.0, 1.75], "delay": [1.5, 0.0, "UNIT_SECONDS"]}.merged(stack), {})
	# It goes to their heads: they fall on their own.
	Star.passive("ruda_defilement", "def_rage", {"stacks": [2.0, 0.0], "time": [10.0, 0.5, "UNIT_SECONDS", 15.0], "count": [3.0, 0.0]}.merged(stack), {})
	# Blood wants to be together.
	Star.passive("ruda_defilement", "def_pull", {"radius": [10.0, 0.0, "UNIT_METRES"], "damage": [50.0, 3.0]}.merged(stack), {})
	api.on("effect.apply", _on_effect, 101)


## Her blood has added a stack, and her defilement is one of these (ruda.gd). `stacks`: how many there are now.
func defiled(world: World, source: Dictionary, target: Dictionary, stacks: int, id: String) -> void:
	var t := world.ref_trigger(source, id)
	var code := world.encode_ref(target)
	# On the next tick: this is told in the middle of a blow.
	world.after(0.0, func() -> void: _defiled_now(t, world, code, stacks, id))


func _defiled_now(t: Trigger, world: World, code: int, stacks: int, id: String) -> void:
	var body := world.decode_ref(code)
	if not world.ref_alive(body):
		return
	var at := world.ref_pos(body)
	match id:
		"def_brittle":
			if stacks >= int(t.value("count")) and CardKit.rested(t, "at%d" % code, 4.0):
				t.show("blast", at, Star.SEEN.merged({"radius": t.value("radius"), "color": BLOOD}))
				t.area(at, t.value("radius"), t.value("damage"), "blood")
		"def_rage":
			if stacks >= int(t.value("stacks")):
				Star.turn(t, body, t.value("time"), int(t.value("count")))
		"def_pull":
			for other in t.foes(at, t.value("radius"), 12):
				if other.kind == "enemy" and Effects.stacks(world, other, "defiled") > 0:
					world.enemies.knock(other.id, (at - world.enemies.pos[other.id]).normalized() * 14.0)
					t.deal(other, t.value("damage"), "magical")


func _link_hit(t: Trigger) -> void:
	if Effects.stacks(t.world, t.target, "defiled") == 0 or not CardKit.rested(t, "link", 0.1):
		return
	var at := t.world.ref_pos(t.target) if t.world.ref_alive(t.target) else t.position
	var met := t.foes(at, t.value("radius"), 32, [t.target]).filter(func(body: Dictionary) -> bool:
		return Effects.stacks(t.world, body, "defiled") > 0).slice(0, int(t.value("count")))
	for body: Dictionary in met:
		t.deal_share(body, t.value("share") / 100.0)
		t.show("star_line", at, {"to": t.world.ref_pos(body), "color": BLOOD, "width": 0.035})


## Fire on a defiled body.
func _on_effect(ctx: Dictionary) -> void:
	if ctx.effect != "burn" or ctx.cancel or ctx.source.get("kind") != "player" or ctx.target.get("kind") != "enemy" or int(ctx.stacks) <= 0:
		return
	var world: World = ctx.world
	var level := world.ref_stacks(ctx.source, "def_boil")
	var stacks := Effects.stacks(world, ctx.target, "defiled") if level > 0 else 0
	if stacks == 0:
		return
	var t := world.ref_trigger(ctx.source, "def_boil", level)
	var code := world.encode_ref(ctx.target)
	if not CardKit.rested(t, "at%d" % code, t.value("delay")):
		return
	world.after(0.0, func() -> void:
		var body := world.decode_ref(code)
		if world.ref_alive(body):
			t.show("blast", world.ref_pos(body), {"radius": 1.8, "color": BLOOD})
			t.deal(body, t.value("damage") * stacks))


# --- The hoard ---------------------------------------------------------------

func _hoard() -> void:
	api.item({"id": "star_hoarded", "rarity": "innate", "hidden": true, "droppable": false, "stats": {"max_health": 1.0}})
	# What her hoard gives besides for an enemy dead defiled and burning, each of them gives too (Ruda._on_kill).
	var kill := Ruda.KILL_LEVELS
	# Life in place of mana.
	Star.passive("ruda_hoard", "hoard_life", {"health": [2.0, 0.25], "heal": [15.0, 0.0]}.merged(kill), {"triggers": {"kill": _hoard_life}})
	# Nothing is kept: the next spell takes it all.
	Star.passive("ruda_hoard", "hoard_spend", {"share": [100.0, 6.0, "%"], "count": [10.0, 0.0]}.merged(kill),
		{"triggers": {"kill": _hoard_spend, "ability": _spend_spell, "damage_bonus": _spend_bonus}})
	# What is left of them flies at the next.
	Star.passive("ruda_hoard", "hoard_shard", {"damage": [28.0, 3.5], "count": [2.0, 0.25, "#", 5.0], "radius": [16.0, 0.0, "UNIT_METRES"]}.merged(kill),
		{"triggers": {"kill": _hoard_shard}})
	# They get up again and are hers.
	Star.passive("ruda_hoard", "hoard_servants", {"chance": [30.0, 1.5, "%", 60.0], "time": [12.0, 0.5, "UNIT_SECONDS", 22.0], "count": [4.0, 0.0]}.merged(kill),
		{"triggers": {"kill": _hoard_servants}})
	# Blood is worth something.
	Star.passive("ruda_hoard", "hoard_gold", {"gold": [1.0, 0.1]}.merged(kill),
		{"triggers": {"kill": _hoard_gold}, "gold_values": ["gold"]})


static func _was_defiled(t: Trigger) -> bool:
	return int(t.victim_effects.get("defiled", 0)) > 0


func _hoard_life(t: Trigger) -> void:
	var p := CardKit.player(t)
	if not _was_defiled(t) or p == null:
		return
	t.heal(t.value("heal"))
	var won := float(t.notes().get("won", 0.0)) + t.value("health")
	# In whole points and together: a horde dies at once.
	if CardKit.rested(t, "give", 1.0) and won >= 1.0:
		t.world.give_item(p, "star_hoarded", floori(won))
		won = fmod(won, 1.0)
	t.notes()["won"] = won


func _hoard_spend(t: Trigger) -> void:
	if not _was_defiled(t):
		return
	var have := mini(int(t.notes().get("have", 0)) + 1, int(t.value("count")))
	t.notes()["have"] = have
	_show_hoard(t, have)


func _show_hoard(t: Trigger, have: int) -> void:
	Star.show(t, "star_orbit", Star.me(t), {"peer": t.owner.id, "count": have, "radius": 1.3, "seconds": 600.0 if have > 0 else 0.1, "kind": "shard", "color": BLOOD})


func _spend_spell(t: Trigger) -> void:
	var have := int(t.notes().get("have", 0))
	if have > 0 and not CardKit.is_primary(t) and not CardKit.is_dash(t):
		t.notes()["have"] = 0
		t.notes()["power"] = have
		t.notes()["until"] = t.world.run_time + 2.0
		_show_hoard(t, 0)


func _spend_bonus(t: Trigger) -> float:
	return int(t.notes().get("power", 0)) * t.value("share") / 100.0 if not t.dot and t.world.run_time < float(t.notes().get("until", 0.0)) else 0.0


func _hoard_shard(t: Trigger) -> void:
	if not _was_defiled(t):
		return
	for body in CardKit.nearest(t, t.position, t.value("radius"), int(t.value("count"))):
		t.seek("seeker_soul", t.position, body, 0.45, func(_at: Vector3, now: Dictionary) -> void:
			if t.world.ref_alive(now):
				t.deal(now, t.value("damage"), "blood"), {"color": BLOOD})


func _hoard_servants(t: Trigger) -> void:
	var def: EnemyDef = Content.enemies.get(t.victim)
	if _was_defiled(t) and def and def.boss.is_empty() and def.speed > 0.0 and t.times(t.value("chance") / 100.0) > 0:
		Star.raise(t, t.victim, Star.ground(t.world, t.position), t.value("time"), int(t.value("count")))


func _hoard_gold(t: Trigger) -> void:
	if _was_defiled(t):
		t.pay(t.value("gold"), t.position)


# --- The field ---------------------------------------------------------------

## What a level adds to the radius of the close field: it gets to its end with as many levels as the field itself, so
## that none is lost when a star turns one into the other.
const CLOSE_STEP := (9.0 - 5.0) / ((Ruda.FIELD_END - Ruda.FIELD) / Ruda.FIELD_LEVEL)
## Mana for a shot caught in it, from nothing: a level is 2.5, and some 12 shots a minute enter a field.
const CLOSE_MANA := 1.25


## Each keeps the field; its radius is the stat, so that the hoard widens it as ever.
func _field() -> void:
	var levels := Ruda.FIELD_LEVELS
	var radius: Array = levels.radius
	var slow: Array = levels.shot_field_slow
	var less: Array = levels.shot_field_less
	var wide := {"stats": {ProjectileWorld.FIELD: Ruda.FIELD},
		"growth": {ProjectileWorld.FIELD: Ruda.FIELD_LEVEL, ProjectileWorld.FIELD_SLOW: Ruda.SLOW_STEP, ProjectileWorld.FIELD_LESS: Ruda.LESS_STEP},
		"ends": {ProjectileWorld.FIELD: Ruda.FIELD_END, ProjectileWorld.FIELD_SLOW: Ruda.SLOW_END - Ruda.FIELD_SLOW,
			ProjectileWorld.FIELD_LESS: Ruda.LESS_END}}
	# What was meant for her finds the one who sent it.
	Star.passive("ruda_field", "field_return", {"radius": radius, "delay": [2.0, 0.0, "UNIT_SECONDS"], "damage": [60.0, 4.0],
		"shot_field_slow": slow, "shot_field_less": less}, wide.merged({"triggers": {"tick": _field_return}}))
	# It holds the enemies rather than their shots, and those only half as well to begin with.
	var held := 25.0 - Ruda.FIELD_SLOW
	Star.passive("ruda_field", "field_mire", {"radius": radius, "shot_field_slow": [25.0, Ruda.SLOW_STEP, "%", Ruda.FIELD_SLOW],
		"shot_field_less": less, "slow": [20.0, 0.0, "%"], "damage": [5.0, 0.6]},
		{"stats": wide.stats.merged({ProjectileWorld.FIELD_SLOW: held}), "growth": wide.growth,
			"ends": wide.ends.merged({ProjectileWorld.FIELD_SLOW: 0.0}, true), "triggers": {"tick": _field_mire}})
	# Whatever flies into it pays.
	Star.passive("ruda_field", "field_tithe", {"radius": radius, "mana": [6.0, 0.75], "barrier": [15.0, 1.25],
		"shot_field_slow": slow, "shot_field_less": less}, wide.merged({"triggers": {"tick": _field_tithe}}))
	# The limit: nothing gets any nearer, and it bursts.
	Star.passive("ruda_field", "field_limit", {"radius": radius, "delay": [7.0, 0.0, "UNIT_SECONDS"], "damage": [30.0, 3.0],
		"shot_field_slow": slow, "shot_field_less": less}, wide.merged({"triggers": {"tick": _field_limit}}))
	# Small, and next to nothing moves in it: it can be no slower.
	Star.passive("ruda_field", "field_close", {"radius": [5.0, CLOSE_STEP, "UNIT_METRES", 9.0], "slow": [90.0, 0.0, "%"],
		"shot_field_less": less, "mana": [0.0, CLOSE_MANA]},
		{"stats": {ProjectileWorld.FIELD: 5.0, ProjectileWorld.FIELD_SLOW: 90.0 - Ruda.FIELD_SLOW},
			"growth": {ProjectileWorld.FIELD: CLOSE_STEP, ProjectileWorld.FIELD_SLOW: 0.0, ProjectileWorld.FIELD_LESS: Ruda.LESS_STEP},
			"ends": {ProjectileWorld.FIELD: 9.0, ProjectileWorld.FIELD_LESS: Ruda.LESS_END}, "triggers": {"tick": _field_close}})


static func _wide(t: Trigger) -> float:
	return float(t.world.ref_stats(t.owner).get(ProjectileWorld.FIELD, 0.0))


func _field_return(t: Trigger) -> void:
	var shots := t.world.projectiles
	var met := shots.hostile_near(t.owner, Star.me(t), _wide(t))
	if met.is_empty() or not CardKit.rested(t, "back", t.value("delay")):
		return
	var sender := shots.shooter_of(met[0])
	var at := shots.shoot_down(met[0])
	if not t.world.ref_alive(sender):
		var others := CardKit.nearest(t, at, 25.0, 1)
		if others.is_empty():
			return
		sender = others[0]
	t.seek("seeker_soul", at, sender, 0.2 + at.distance_to(t.world.ref_pos(sender)) / 40.0, func(_at: Vector3, now: Dictionary) -> void:
		if t.world.ref_alive(now):
			t.deal(now, t.value("damage"), "blood"), {"color": BLOOD})


func _field_mire(t: Trigger) -> void:
	if not CardKit.rested(t, "mire", 1.0):
		return
	for body in t.foes(Star.me(t), _wide(t), 24):
		t.apply(body, "slow", 1.0, 1, 1.3)
		t.deal(body, t.value("damage"), "blood")


## How many enemy shots are in the field now that were not counted before.
func _caught(t: Trigger) -> int:
	var shots := t.world.projectiles
	var mark := "caught%d" % t.owner.id
	var met := 0
	for id in shots.hostile_near(t.owner, Star.me(t), _wide(t), 16):
		var notes := shots.notes_of(id)
		if not notes.has(mark):
			notes[mark] = true
			met += 1
	return met


func _field_tithe(t: Trigger) -> void:
	for i in _caught(t):
		t.world.restore_mana(t.owner, t.value("mana"), t.owner, "ruda_field")
		t.barrier(t.value("barrier"), 5.0, t.value("barrier") * 8.0)


func _field_close(t: Trigger) -> void:
	var met := _caught(t) if t.value("mana") > 0.0 else 0
	if met > 0:
		t.world.restore_mana(t.owner, met * t.value("mana"), t.owner, "ruda_field")


func _field_limit(t: Trigger) -> void:
	var shots := t.world.projectiles
	var me := Star.me(t)
	var wide := _wide(t)
	var met := shots.hostile_near(t.owner, me, wide, 64)
	if met.is_empty() or not CardKit.rested(t, "limit", t.value("delay")):
		return
	for id in met:
		shots.shoot_down(id)
	Star.show(t, "blast", me, {"radius": wide, "color": BLOOD})
	t.area(me, wide, t.value("damage"), "blood", 32)
