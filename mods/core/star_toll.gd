extends RefCounted
## What a dead star makes of the abilities of Toll, the dead knight (dead_star.gd): five variations of each. The blows, the
## chain, the ghost run, the debt and the duel stay toll.gd's; here is what is done with them. Steel and pale grave light.
## The numbers and what they are worth: docs/rebalance/stars.md.

const CardKit := preload("card_kit.gd")
const Star := preload("star_tools.gd")
const Toll := preload("toll.gd")
const Trigger := ItemTriggers.Trigger  # gdlint: ignore=constant-name

const SOUL := Toll.SOUL
const STEEL := Toll.STEEL
const BLOOD := Color(0.72, 0.16, 0.12)

## The wave off the blade: m/s, and how far to each side of its way it reaches.
const WAVE_SPEED := 28.0
const WAVE_WIDE := 1.5
## The blow that comes down: how far before him.
const SLAB_AHEAD := 3.0
## The wounds a blow leaves, of the five that a body can have, and the damage a second of the effect at power 1.
const WOUNDS := 2
const BLEED := 3.0
## Half the angle in which he looks for whom to leap at, and how much of the sword's reach has to be missing for it.
const LEAP_ANGLE := 45.0
const LEAP_FROM := 0.8
const ECHO_AFTER := 0.7
## Half the lash's angle, degrees.
const LASH := 90.0
const LANDED := 3.0
const TICK := 0.25
## Whom he runs through as a ghost: metres, and seconds until the same one is hurt again.
const THROUGH := 2.0
const THROUGH_AGAIN := 1.0
## Seconds after the ghost in which a blow is still one out of the run.
const OUT_OF_RUN := 1.2
## The debt at which the anger is whole.
const ANGER_FULL := 30.0
const SPARED := 2.0
## Enemies this far round a mass grave are thrown into it, metres beyond its fence.
const PIT_DRAW := 6.0
const HANDS_EVERY := 0.5
const HANDS_SEEN := 5
const VASSALS := 2
## Who has nothing to rise with rises as this.
const VASSAL := "spider"

var api: ModApi
var toll: Toll


func _init(p_api: ModApi, p_toll: Object) -> void:
	api = p_api
	toll = p_toll
	_sword()
	_chain()
	_run()
	_debt()
	_duel()


static func _trigger(world: World, p: Player, id: String) -> Trigger:
	return world.ref_trigger({"kind": "player", "id": p.peer_id}, id)


# --- The sword ---------------------------------------------------------------

func _sword() -> void:
	var reach := {"reach": Toll.BLADE_LEVELS.reach}
	# The wide blow comes after any two cuts and its light goes on without him.
	_blade("blade_wave", {"damage": [40.0, 1.25], "wide_damage": [70.0, 2.25], "shot": [42.0, 1.5], "range": [14.0, 0.0, "UNIT_METRES", 24.0]}.merged(reach),
		{"steady": true, "landed": _wave})
	# One blow, from above, into the ground.
	_blade("blade_slab", {"damage": [75.0, 2.0], "radius": [3.0, 0.05, "UNIT_METRES", 5.0], "stun_time": [0.5, 0.0, "UNIT_SECONDS", 1.5]},
		{"one": true, "from_above": true, "period": [1.9, 1.9, 1.9], "lands": [0.75, 0.75, 0.75], "pace": Toll.LANDS[Toll.Blow.CUT] / 0.75, "whom": _under_slab, "landed": _slab})
	# A notched edge: weaker blows that go on hurting after he has gone.
	_blade("blade_wounds", {"damage": [30.0, 1.0], "wide_damage": [50.0, 1.75], "bleed": [5.4, 0.2]}.merged(reach), {"landed": _wounds})
	# The sword finds its way itself: a blow that would not reach takes him along.
	_blade("blade_leap", {"damage": Toll.BLADE_LEVELS.damage, "wide_damage": Toll.BLADE_LEVELS.wide_damage, "range": [7.0, 0.25, "UNIT_METRES", 12.0]}
		.merged(reach), {"before": _leap})
	# Whoever he was a moment ago strikes once more.
	_blade("blade_echo", {"damage": [40.0, 1.25], "wide_damage": [68.0, 2.0], "share": [30.0, 1.0, "%", 70.0]}.merged(reach), {"landed": _echo})


func _blade(id: String, numbers: Dictionary, how: Dictionary) -> void:
	Star.ability("toll_blade", id, numbers, {"reach": Toll.REACH[Toll.Blow.CUT]}.merged(toll.sword(id, how)))


func _wave(world: World, p: Player, blow: int, _damage: float, _reach: float, _met: Array[Dictionary]) -> void:
	if blow != Toll.Blow.WIDE:
		return
	var t := _trigger(world, p, "blade_wave")
	var from := p.middle()
	var to := Star.way_end(t, t.value("range"))
	var seconds := maxf(from.distance_to(to) / WAVE_SPEED, 0.05)
	Star.show(t, "toll_wave", from, {"to": to, "seconds": seconds, "radius": WAVE_WIDE, "color": SOUL})
	var struck := {}
	var steps := ceili(seconds / 0.05)
	Star.going(t, 0.05, steps, func(k: int) -> bool:
		for body in Star.on_line(t, from.lerp(to, float(k) / steps), from.lerp(to, float(k + 1) / steps), WAVE_WIDE):
			var code := world.encode_ref(body)
			if not struck.has(code):
				struck[code] = true
				Star.hit(t, body, t.value("shot"), "physical", 0.5)
		return true)


static func _slab_at(p: Player) -> Vector3:
	return p.position + PlayerMotor.aim_dir(p.yaw, 0.0) * SLAB_AHEAD


func _under_slab(world: World, p: Player, reach: float) -> Array[Dictionary]:
	world.objects.strike_cone(p, reach * p.growth(), Toll.ANGLE[Toll.Blow.CUT])
	var t := _trigger(world, p, "blade_slab")
	return t.foes(_slab_at(p), t.value("radius"), 40)


func _slab(world: World, p: Player, _blow: int, _damage: float, _reach: float, met: Array[Dictionary]) -> void:
	var t := _trigger(world, p, "blade_slab")
	Star.show(t, "shockwave", _slab_at(p) + Vector3.UP * 0.1, {"radius": t.value("radius"), "color": STEEL})
	for body in met:
		Star.stun(t, body, t.value("stun_time"))


func _wounds(world: World, p: Player, _blow: int, _damage: float, _reach: float, met: Array[Dictionary]) -> void:
	var t := _trigger(world, p, "blade_wounds")
	for body in met:
		if world.ref_alive(body):
			t.apply(body, "bleed", t.value("bleed") / BLEED, WOUNDS)


## To the nearest one before him whom the sword does not reach from here.
func _leap(world: World, p: Player, reach: float) -> void:
	if float(p.motor["toll_pull"]) > 0.0 or float(p.motor["toll_hold"]) > 0.0:
		return
	var t := _trigger(world, p, "blade_leap")
	var best := -1
	var near := INF
	for i: int in world.enemies.in_cone(p.middle(), PlayerMotor.aim_dir(p.yaw, 0.0), reach + t.value("range"), cos(deg_to_rad(LEAP_ANGLE))):
		var far := p.position.distance_to(world.enemies.pos[i]) - world.enemies.radius_of(i)
		if far < near and world.enemies.appearing[i] <= 0.0:
			near = far
			best = i
	if best >= 0 and near > reach * LEAP_FROM:
		toll.go(world, p, {"kind": "enemy", "id": best})


func _echo(world: World, p: Player, _blow: int, damage: float, reach: float, _met: Array[Dictionary]) -> void:
	var t := _trigger(world, p, "blade_echo")
	var at := p.position
	var yaw := p.yaw
	var share := t.value("share") / 100.0
	Star.show(t, "toll_echo", at, {"yaw": yaw, "wait": ECHO_AFTER, "peer": p.peer_id, "radius": reach})
	Star.later(t, ECHO_AFTER, func() -> void:
		for i: int in world.enemies.in_cone(at + Vector3.UP * 0.9, PlayerMotor.aim_dir(yaw, 0.0), reach, 0.0):
			Star.hit(t, {"kind": "enemy", "id": i}, damage * share, "physical", 0.35))


# --- The chain ---------------------------------------------------------------

func _chain() -> void:
	var range := {"range": [Toll.CHAIN_REACH, 0.0, "UNIT_METRES", 40.0]}
	var again := {"cooldown": Toll.CHAIN_LEVELS.cooldown}
	# Brings them to him, all who stand together.
	_link("chain_net", {"damage": [20.0, 1.5], "radius": [3.0, 0.1, "UNIT_METRES", 6.0]}.merged(range).merged(again), {"use": _net})
	# Takes hold of anything, twice in a row.
	_link("chain_hook", {"blast": [15.0, 1.0], "radius": [LANDED, 0.1, "UNIT_METRES", 6.0]}.merged(range).merged(again), {"use": _hook, "charges": 2})
	# No way to anybody, but a whip.
	_link("chain_lash", {"damage": [38.0, 1.5], "range": [11.0, 0.15, "UNIT_METRES", 16.0], "cooldown": [4.0, -0.1, "UNIT_SECONDS", 2.5]},
		{"use": _lash, "mana_cost": 8.0})
	# There and, when it lets go, back to where he stood.
	_link("chain_return", {"damage": [Toll.CHAIN_DAMAGE, 1.0], "blast": [30.0, 2.0], "hold": [Toll.CHAIN_HOLD, 0.0, "UNIT_SECONDS"]}.merged(range).merged(again),
		{"use": _return})
	# Drinks from whom it holds.
	_link("chain_leech", {"damage": [Toll.CHAIN_DAMAGE, 1.0], "shot": [4.0, 0.4], "heal": [1.0, 0.1], "hold": [Toll.CHAIN_HOLD, 0.0, "UNIT_SECONDS"]}
		.merged(range).merged(again), {"use": _leech})


func _link(id: String, numbers: Dictionary, d: Dictionary) -> void:
	Star.ability("toll_chain", id, numbers, {"predict": toll.predict_chain, "play": Toll.thrown}.merged(d))


## The chain leaves his hand: fn(his figure, Star.aimed of what it met).
func _thrown(t: Trigger, fn: Callable) -> void:
	Star.later(t, Toll.CHAIN_OUT, func() -> void:
		var p := CardKit.player(t)
		if float(p.motor["stun_time"]) <= 0.0:
			fn.call(p, Star.aimed(t, t.value("range"), Toll.CHAIN_WIDE)))


static func _drawn(t: Trigger, p: Player, to: Vector3, met: bool, more: Dictionary = {}) -> void:
	Star.show(t, "toll_chain", p.middle(), {"to": to, "peer": p.peer_id, "met": met}.merged(more))


func _net(t: Trigger) -> void:
	_thrown(t, func(p: Player, aim: Dictionary) -> void:
		_drawn(t, p, aim.at, aim.body.kind != "none")
		if aim.body.kind == "none":
			return
		var caught := t.foes(aim.at, t.value("radius"), 12)
		if aim.body not in caught:
			caught.append(aim.body)
		Star.show(t, "star_claw", Star.ground(t.world, aim.at), {"radius": t.value("radius") * 0.6, "seconds": 0.5, "color": SOUL})
		var e := t.world.enemies
		for body in caught:
			# Who is too heavy to come has him come.
			if body.kind == "enemy" and e.movable(body.id) and e.shoves.light(body.id):
				toll.bring(t.world, body.id, Toll.before(t.world, p, e.pos[body.id]))
			elif body == aim.body:
				toll.go(t.world, p, body)
			Star.hit(t, body, t.value("damage"), "physical", 0.6))


func _hook(t: Trigger) -> void:
	_thrown(t, func(p: Player, aim: Dictionary) -> void:
		# The open sky holds no hook.
		var met: bool = aim.body.kind != "none" or p.eye().distance_to(aim.position) < t.value("range") - 0.5
		_drawn(t, p, aim.at, met)
		if not met:
			return
		var way := p.middle().direction_to(aim.at)
		var to: Vector3 = aim.at - way * 1.2 - Vector3.UP * 0.9
		p.motor["toll_to"] = to
		p.motor["toll_hold"] = 0.0
		p.motor["toll_pull"] = minf(p.position.distance_to(to) / Toll.PULL_SPEED + 0.05, Toll.PULL_MOST)
		Star.later(t, p.motor["toll_pull"], func() -> void:
			Star.show(t, "shockwave", p.position + Vector3.UP * 0.2, {"radius": t.value("radius"), "color": SOUL})
			Star.blow(t, p.position, t.value("radius"), t.value("blast"), "physical", 0.5)))


func _lash(t: Trigger) -> void:
	_thrown(t, func(p: Player, _aim: Dictionary) -> void:
		var far := t.value("range")
		_drawn(t, p, p.middle() + PlayerMotor.aim_dir(p.yaw, 0.0) * far, false)
		Star.show(t, "toll_arc", p.position, {"yaw": p.yaw, "radius": far, "color": SOUL})
		for body in t.world.melee_bodies(p, far, LASH):
			Star.hit(t, body, t.value("damage"), "physical", 0.6, {"impact": {"push": 6.0, "force": "heavy"}}))


## He flies to whom the chain meets and hangs there: then.call(his figure, the body), before the blow of the chain.
func _ride(t: Trigger, then: Callable) -> void:
	_thrown(t, func(p: Player, aim: Dictionary) -> void:
		var body: Dictionary = aim.body
		var holds: bool = body.kind not in ["none", "player"]
		var seen := {}
		if holds:
			toll.hook(t.world, p, body)
			seen = {"slot": int(body.id) if body.kind == "enemy" else -1, "seconds": float(p.motor["toll_pull"]) + Toll.CHAIN_HOLD, "holds": true}
		_drawn(t, p, aim.at, holds, seen)
		if holds:
			then.call(p, body)
			Star.hit(t, body, t.value("damage"), "physical"))


func _return(t: Trigger) -> void:
	_ride(t, func(p: Player, _body: Dictionary) -> void:
		var from := p.position
		var last := {"hold": Toll.CHAIN_HOLD, "alive": true}
		Star.going(t, 0.05, 80, func(_k: int) -> bool:
			var hold := float(p.motor["toll_hold"])
			if float(p.motor["toll_pull"]) > 0.0 or hold > 0.0:
				last.hold = hold
				return true
			# A jump has let go before the time was up, and the one it held him to still stands: he stays.
			if float(last.hold) > 0.12 and t.world.ref_alive(_body):
				return false
			_back(t, p, from)
			return false))


func _back(t: Trigger, p: Player, to: Vector3) -> void:
	var from := p.middle()
	var pull := minf(p.position.distance_to(to) / Toll.PULL_SPEED + 0.1, Toll.PULL_MOST)
	p.motor["toll_float"] = 0.0
	p.motor["toll_hold"] = 0.0
	p.motor["toll_to"] = to
	p.motor["toll_pull"] = pull
	p.motor["invuln_time"] = maxf(float(p.motor["invuln_time"]), pull)
	_drawn(t, p, to + Vector3.UP * 0.9, false)
	for body in Star.on_line(t, from, to + Vector3.UP * 0.9, 1.2):
		Star.hit(t, body, t.value("blast"), "physical", 0.6)


func _leech(t: Trigger) -> void:
	_ride(t, func(p: Player, body: Dictionary) -> void:
		Star.going(t, TICK, 16, func(k: int) -> bool:
			if k == 0 or float(p.motor["toll_pull"]) > 0.0:
				return true
			if float(p.motor["toll_hold"]) <= 0.0 or toll.held_to(t.world, p) != body:
				return false
			Star.line(t, t.world.ref_pos(body), Star.me(t), BLOOD, 0.05, 0.2)
			Star.hit(t, body, t.value("shot"), "physical", 0.1)
			t.heal(t.value("heal"))
			return true))


# --- The ghost run -----------------------------------------------------------

func _run() -> void:
	var stats := {"stats": {"sprint": 1.0}, "growth": {"sprint": 0.0, "sprint_pct": 5.0}, "ends": {"sprint_pct": 100.0}}
	var run := Toll.RUN_LEVELS
	# He runs through them, and it hurts.
	_passive("toll_run", "run_reap", {"damage": [25.0, 1.5]}.merged(run), stats.merged({"triggers": {"tick": _reap}}))
	# The bell tolls as his bones come back.
	_passive("toll_run", "run_bell", {"blast": [35.0, 2.0], "radius": [5.0, 0.1, "UNIT_METRES", 8.0], "stun_time": [0.7, 0.0, "UNIT_SECONDS", 1.5]}.merged(run),
		stats.merged({"triggers": {"tick": _knell}}))
	# Not only out of harm's way: out of sight, and faster.
	_passive("toll_run", "run_shroud", {"time": [5.0, 0.0, "UNIT_SECONDS"], "speed": [40.0, 2.0, "%", 80.0]}.merged(run), stats.merged({"triggers": {"tick": _unseen}}))
	# The blow that comes out of the run is the one they do not get up from.
	_passive("toll_run", "run_ambush", {"share": [110.0, 6.0, "%"]}.merged(run), stats.merged({"triggers": {"tick": _lurk, "damage_bonus": _ambush, "hit": _ambushed}}))
	# Being dead does him good.
	_passive("toll_run", "run_rest", {"heal": [8.0, 0.4], "rest": [4.5, -0.1, "UNIT_SECONDS", 3.5]}.merged(run), stats.merged({"triggers": {"tick": _mend}}))


func _passive(of: String, id: String, numbers: Dictionary, item: Dictionary) -> void:
	Star.passive(of, id, numbers, item)


static func _ghost(t: Trigger) -> bool:
	var p := CardKit.player(t)
	return p != null and Toll.haunts(p.motor)


func _reap(t: Trigger) -> void:
	if not _ghost(t):
		return
	for body in t.foes(Star.me(t), THROUGH, 12):
		if CardKit.rested(t, "at%d" % t.world.encode_ref(body), THROUGH_AGAIN):
			Star.line(t, Star.me(t), t.world.ref_pos(body), SOUL, 0.05, 0.2)
			t.deal(body, t.value("damage"), "physical")


func _knell(t: Trigger) -> void:
	var p := CardKit.player(t)
	# A jump only hides the ghost: the bell waits until it is over.
	var still := float(p.motor["toll_ghost"]) > 0.0
	var was := bool(t.notes().get("ghost", false))
	t.notes()["ghost"] = still
	if still or not was:
		return
	Star.show(t, "shockwave", p.position + Vector3.UP * 0.2, {"radius": t.value("radius"), "color": SOUL})
	for body in t.foes(p.position, t.value("radius"), 40):
		t.deal(body, t.value("blast"))
		Star.stun(t, body, t.value("stun_time"))


func _unseen(t: Trigger) -> void:
	var on := _ghost(t)
	Star.hide(t, on)
	Star.lean(t, {"move_speed_pct": t.value("speed")}, 1.0 if on else 0.0)


func _lurk(t: Trigger) -> void:
	if _ghost(t):
		t.notes()["blow"] = t.world.run_time + OUT_OF_RUN


func _ambush(t: Trigger) -> float:
	var sword := t.source != "" and Content.root_of(t.source) == "toll_blade"
	return t.value("share") / 100.0 if sword and not t.dot and t.world.run_time < float(t.notes().get("blow", 0.0)) else 0.0


## All whom that blow meets are in it, and nobody after them.
func _ambushed(t: Trigger) -> void:
	if t.source != "" and Content.root_of(t.source) == "toll_blade":
		t.notes()["blow"] = minf(float(t.notes().get("blow", 0.0)), t.world.run_time + 0.001)


func _mend(t: Trigger) -> void:
	if _ghost(t):
		t.heal(t.value("heal") * ItemTriggers.TICK)


# --- The debt and the levy ---------------------------------------------------

func _debt() -> void:
	var owes := {"hurt": toll.owe}
	var debt := {"share": Toll.DEBT_LEVELS.share, "amp": Toll.DEBT_LEVELS.amp, "drain": Toll.DEBT_LEVELS.drain}
	# Death itself has to wait.
	_passive("toll_debt", "debt_respite", {"heal": [25.0, 1.0, "%", 60.0], "delay": [90.0, -1.0, "UNIT_SECONDS", 60.0]}.merged(debt),
		{"triggers": owes.merged({"dying": _respite})})
	# The more he is owed, the faster he collects.
	_passive("toll_debt", "debt_anger", {"haste": [50.0, 2.0, "%", 100.0]}.merged(debt), {"triggers": owes.merged({"tick": _anger})})
	# More is written down.
	_passive("toll_debt", "debt_usury", {"share": [80.0, 1.0, "%", 100.0]}.merged(debt), {"triggers": owes})
	# What is put off burns slowly.
	_passive("toll_debt", "debt_install", {"drain": [Toll.DEBT_BURN / 2.0, -0.25, "%", 2.0]}.merged(debt), {"triggers": owes})
	# While he is owed, those near him burn.
	_passive("toll_debt", "debt_ash", {"damage": [14.0, 0.7], "radius": [4.0, 0.05, "UNIT_METRES", 6.0]}.merged(debt),
		{"triggers": owes.merged({"tick": _ash})})

	var back := {"back": Toll.LEVY_LEVELS.back, "gain": Toll.LEVY_LEVELS.gain}
	# An eye for an eye: what he is owed they get back.
	_passive("toll_levy", "debt_eye", {"damage": [14.0, 0.7]}, {})
	toll.debts["debt_eye"] = _an_eye
	# What he takes back stays on his bones as well.
	_passive("toll_levy", "debt_pledge", {"back": [12.0, 0.5, "%", 40.0], "barrier": [30.0, 1.5], "gain": Toll.LEVY_LEVELS.gain}, {})
	toll.debts["debt_pledge"] = _pledge
	# A life settles it all.
	_passive("toll_levy", "debt_collector", back, {"triggers": {"kill": _settled}})
	# Those beside him drink from the same cup.
	_passive("toll_levy", "levy_chalice", {"gift": [50.0, 2.0, "%", 100.0], "radius": [8.0, 0.1, "UNIT_METRES", 12.0]}.merged(back), {})
	toll.debts["levy_chalice"] = _chalice
	# What is taken back fills the well as well.
	_passive("toll_levy", "levy_toll", {"mana": [100.0, 5.0, "%", 200.0]}.merged(back), {})
	toll.debts["levy_toll"] = _toll_mana


func _an_eye(world: World, p: Player, owed: int, met: Array[Dictionary]) -> void:
	var t := _trigger(world, p, "debt_eye")
	var back := minf(owed, t.value("damage"))
	for body in met:
		if world.ref_alive(body):
			Star.line(t, p.middle(), world.ref_pos(body), BLOOD, 0.05, 0.2)
			t.deal(body, back, "physical")
	toll.write_off(world, p, ceilf(back))


func _pledge(world: World, p: Player, owed: int, _met: Array[Dictionary]) -> void:
	var t := _trigger(world, p, "debt_pledge")
	var back := Toll.won_back(owed, t.value("back"))
	var healed := toll.levy(world, p, back, t.value("gain"))
	t.barrier(back, 8.0, t.value("barrier"))
	# What there was no room for stays on him as barrier, and is paid as well.
	toll.write_off(world, p, back - healed)


func _chalice(world: World, p: Player, owed: int, _met: Array[Dictionary]) -> void:
	var t := _trigger(world, p, "levy_chalice")
	var back := Toll.won_back(owed, t.value("back"))
	var healed := toll.levy(world, p, back, t.value("gain"))
	for other: Player in world.players.values():
		if other != p and other.alive and other.position.distance_to(p.position) <= t.value("radius"):
			world.ref_heal({"kind": "player", "id": other.peer_id}, back * (1.0 + t.value("gain") / 100.0) * t.value("gift") / 100.0, {"kind": "player", "id": p.peer_id})
	# A whole one still pays for what the others drink.
	toll.write_off(world, p, back - healed)


func _toll_mana(world: World, p: Player, owed: int, _met: Array[Dictionary]) -> void:
	var t := _trigger(world, p, "levy_toll")
	var back := Toll.won_back(owed, t.value("back"))
	var healed := toll.levy(world, p, back, t.value("gain"))
	world.restore_mana({"kind": "player", "id": p.peer_id}, back * t.value("mana") / 100.0)
	toll.write_off(world, p, back - healed)


func _ash(t: Trigger) -> void:
	var p := CardKit.player(t)
	if p == null or Toll.owed_to(p) <= 0 or not CardKit.rested(t, "ash", 1.0):
		return
	Star.show(t, "shockwave", p.position + Vector3.UP * 0.2, {"radius": t.value("radius"), "color": BLOOD, "duration": 0.5})
	for body in t.foes(Star.me(t), t.value("radius"), 12):
		t.deal(body, t.value("damage"), "magic")


func _respite(t: Trigger) -> bool:
	if not t.triggers.ready(t, t.value("delay")):
		return false
	var p := CardKit.player(t)
	t.hp = float(p.stats["max_health"]) * t.value("heal") / 100.0
	t.world.after(0.0, func() -> void: p.motor["invuln_time"] = maxf(float(p.motor["invuln_time"]), SPARED))
	Star.show(t, "shockwave", p.position + Vector3.UP * 0.2, {"radius": 5.0, "color": SOUL, "duration": 1.6})
	return true


func _settled(t: Trigger) -> void:
	var p := CardKit.player(t)
	var owed := Toll.owed_to(p) if p else 0
	if owed > 0:
		Star.line(t, t.position + Vector3.UP * 0.8, Star.me(t), BLOOD, 0.07, 0.35)
		toll.levy(t.world, p, owed)


func _anger(t: Trigger) -> void:
	var p := CardKit.player(t)
	Star.lean(t, {"attack_speed_pct": t.value("haste")}, Toll.owed_to(p) / ANGER_FULL)


# --- The duel ----------------------------------------------------------------

func _duel() -> void:
	# Nobody is thrown out: they are all dragged in, and the fence is for them.
	_bout("duel_pit", {"time": [6.0, 0.0, "UNIT_SECONDS"], "field": [7.0, 0.0, "UNIT_METRES"], "blast": [90.0, 9.0]},
		{"open": true, "began": _pit, "each": _hold_in})
	# Judgement is passed when the time is up.
	_bout("duel_verdict", {"time": [6.0, 0.0, "UNIT_SECONDS"], "share": [50.0, 2.5, "%", 120.0], "blast": [250.0, 25.0]},
		{"over": _verdict}, {"triggers": {"damage_bonus": _judged}})
	# The dead of this graveyard hold whoever walks on it.
	_bout("duel_hands", {"field": [5.0, 0.0, "UNIT_METRES"], "shot": [14.0, 1.0]}, {"open": true, "each": _hands})
	# Shorter, and the winner calls the next one.
	_bout("duel_tourney", {"time": [7.0, 0.1, "UNIT_SECONDS", 10.0]}, {"won": _next})
	# The beaten one serves.
	_bout("duel_vassal", {"serve": [20.0, 1.0, "UNIT_SECONDS", 45.0]}, {"won": _serves})


## numbers: what is different from the duel he was born with. The prize stays the same and no level raises it.
func _bout(id: String, numbers: Dictionary, how: Dictionary, item: Dictionary = {}) -> void:
	var all := numbers.merged(Toll.DUEL_LEVELS)
	var told := all.merged({"prize": [Toll.DUEL_PRIZE, 0.0], "health": [Toll.DUEL_HEALTH, 0.0]})
	Star.ability("toll_duel", id, all, toll.bout(id, how), {"counts": "toll_won", "values": told}.merged(item))


func _pit(world: World, p: Player, duel: Dictionary) -> void:
	var t := _trigger(world, p, "duel_pit")
	var foes := world.enemies
	var inside: Array = []
	for body in t.foes(duel.at, duel.field + PIT_DRAW, 60):
		var i: int = body.id
		if body.kind != "enemy" or i == duel.slot or not foes.movable(i):
			continue
		inside.append([i, foes.gen[i]])
		var way: Vector3 = (foes.pos[i] - duel.at) * Vector3(1.0, 0.0, 1.0)
		var to: Vector3 = duel.at + way.limit_length(duel.field * 0.5)
		to.y = maxf(world.level.height_at(to.x, to.z), duel.at.y) if world.level else duel.at.y
		if way.length() > duel.field * 0.5:
			foes.throw_at(i, to, maxf(foes.pos[i].distance_to(to) / Toll.PULL_SPEED, 0.4))
	duel["inside"] = inside
	Star.later(t, 0.6, func() -> void:
		Star.show(t, "shockwave", duel.at + Vector3.UP * 0.2, {"radius": duel.field, "color": SOUL})
		Star.blow(t, duel.at, duel.field, t.value("blast"), "physical", 0.5))


## Who was thrown in stays in.
func _hold_in(world: World, _p: Player, duel: Dictionary) -> void:
	var foes := world.enemies
	for one: Array in duel.get("inside", []):
		var i: int = one[0]
		if foes.alive[i] == 0 or foes.gen[i] != one[1] or foes.tossed[i] != 0:
			continue
		var way: Vector3 = (foes.pos[i] - duel.at) * Vector3(1.0, 0.0, 1.0)
		if way.length() > duel.field - 0.3:
			foes.pos[i] -= way.normalized() * (way.length() - duel.field + 0.3)


func _judged(t: Trigger) -> float:
	var bound := Effects.stacks(t.world, t.target, "toll_bound") > 0 and toll.bound_to(t.world, t.owner.id) == t.target
	return t.value("share") / 100.0 if bound and not t.dot and t.source != t.item.id else 0.0


func _verdict(world: World, p: Player, duel: Dictionary) -> void:
	var t := _trigger(world, p, "duel_verdict")
	var foe := {"kind": "enemy", "id": duel.slot}
	Star.show(t, "star_drop", world.enemies.pos[duel.slot], {"radius": 3.0, "color": SOUL})
	Star.show(t, "toll_knell", world.enemies.pos[duel.slot])
	Star.hit(t, foe, t.value("blast"), "physical", 0.5)


func _hands(world: World, p: Player, duel: Dictionary) -> void:
	if world.run_time < float(duel.get("hands", 0.0)):
		return
	duel["hands"] = world.run_time + HANDS_EVERY
	var t := _trigger(world, p, "duel_hands")
	var seen := 0
	for body in t.foes(duel.at, duel.field, 40):
		if seen < HANDS_SEEN:
			seen += 1
			Star.show(t, "star_claw", Star.ground(world, world.ref_pos(body)), {"radius": 0.7, "seconds": 0.55, "color": SOUL})
		Star.hit(t, body, t.value("shot"), "physical", 0.2)
		t.apply(body, "slow", 1.0, 2)


func _next(_world: World, p: Player, _duel: Dictionary) -> void:
	var state: Array = p.ability_state.get("duel_tourney", [])
	if not state.is_empty():
		state[0] = int(state[2])
		state[1] = 0.0
	p.mana = minf(p.mana + Toll.DUEL_MANA, float(p.stats["max_mana"]))


func _serves(world: World, p: Player, duel: Dictionary) -> void:
	var t := _trigger(world, p, "duel_vassal")
	var enemy: String = duel.enemy
	var def: EnemyDef = Content.enemies.get(enemy)
	# No boss rises.
	if def == null or not def.boss.is_empty():
		enemy = VASSAL
	Star.later(t, 0.4, func() -> void: Star.raise(t, enemy, Star.ground(world, duel.at), t.value("serve"), VASSALS))
