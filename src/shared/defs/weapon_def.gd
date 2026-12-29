class_name WeaponDef
extends RefCounted
## How a weapon works (AbilityDef.weapon). Its class says what the player pays for the damage with:
## - "throwing": a magazine of things to throw; each has to be taken in hand first, then thrown; one with a
##   `charge_time` is thrown when the button is let go, and flies the faster the longer it was held;
## - "shotgun": distance: a cone of pellets, a magazine filled one shell at a time;
## - "bow": time: held it is drawn, let go it shoots, the stronger the longer it was drawn;
## - "beam": heat instead of a magazine; the longer it stays on one body, the more it hurts. Without heat (`heat_time`
##   0) it runs as long as it is held and paid for: the ability's `mana_cost` is that of one pulse.
##
## Pure data and the state that both the server and the predicting client run (Abilities). Weapons deals the
## damage, WeaponFx draws. All times are at attack speed 1: a faster hand shortens every one of them.

const CLASSES: Array[String] = ["throwing", "shotgun", "bow", "beam"]

# The weapon's entry in Player.ability_state: rounds loaded (a bow, a beam: 1 ready, 0 overheated), seconds until
# the reload brings the next, rounds it holds, seconds until the next attack, how far a bow is drawn or how
# hot a beam is (0 to 1). The first three are those of every ability.
const ROUNDS := 0
const RELOAD := 1
const TOP := 2
const WAIT := 3
const GAUGE := 4
## Throwing: seconds what was thrown takes to come back and be put away (at attack speed 1).
const RETURN_TIME := 1.2
## ... and as little as a reload made shorter leaves it.
const QUICK_RETURN := 0.3
## Throwing with a charge: the share of throw_time the arm still needs from cocked to letting go.
const LET_GO := 0.35

var kind := ""
var damage := 10.0
## Stat id -> damage added per point of it the wielder has: {"max_mana": 0.02} is 2% of the full mana.
var scaling: Dictionary = {}
var damage_type := "physical"
## Combat.deal's proc: above 0 it crits, and the chances of on-hit items are this many times theirs. Weapons that hit
## many times a second have less than 1, slow and heavy ones more.
var proc := 1.0
## Metres, for what hits at once (shotgun, beam).
var reach := 30.0
## What flies (throwing, bow): its speed and drop are the projectile's own.
var projectile := ""
## How hard it shoves what it hits and lifts it off the ground, m/s, before the body's mass (EnemyShoves).
var knock := 0.0
var lift := 0.0
## Rounds it holds; 0: never reloads.
var magazine := 0
## Seconds the whole magazine takes, or each round if `reload_single`.
var reload_time := 1.5
## Rounds go in one by one, and a shot breaks the reload off.
var reload_single := false
## Seconds between attacks. Of a throwing weapon it is throw_time + draw_time.
var interval := 0.5
## Throwing: seconds from the click until it leaves the hand, and seconds to take the next one in hand.
var throw_time := 0.2
var draw_time := 0.4
## Shotgun: pellets of one shot (each deals `damage`), the half angle of their cone in degrees, and how hard the
## shot pushes the shooter back, m/s.
var pellets := 1
var spread := 0.0
var recoil := 0.0
## Bow: seconds to draw it fully (above 0 makes it a weapon that shoots when let go), the share of damage and of
## speed the weakest shot has, bodies a fully drawn one goes through, walking speed while drawing.
## Throwing: seconds from the press to a full charge, longer than throw_time, or 0 for a weapon that is thrown at the
## press. Let go within throw_time it is an ordinary throw, as quick as one without a charge.
var charge_time := 0.0
## Throwing: how many times its own speed a fully charged throw flies at; a part of the charge gives that part of it.
var charge_speed := 1.0
## Throwing: sound id heard when the charge is full; "" for none.
var charged_sound := ""
var min_power := 0.25
var pierce := 0
var charge_move := 1.0
## Beam: seconds of firing until it overheats (0: never), seconds it takes to cool
## down fully, seconds on one body until the damage is `ramp_damage` times the first.
var heat_time := 0.0
var cool_time := 2.0
var ramp_time := 2.0
var ramp_damage := 1.0
## Sound id (SoundDef, looped) heard while a beam is held; "" for none.
var loop_sound := ""
## Beam: what its end leaves on the ground (GroundMarkDef id).
var mark := ""
## func(world: World, caster: Dictionary, body: Dictionary, hit: Dictionary). Server: after each hit that was
## not evaded; `hit` is Combat.deal's result. Of a throwing weapon it also has "charge" (0 to 1), "nth" (which body of
## this throw it is, from 0) and "position" (the body's middle: a killed one can't be asked any more).
var on_hit := Callable()
## func(world: World, info: Dictionary) -> Node3D. Clients, looks only: the weapon in the hero's hand is this node
## instead of the polearm, and so is what is thrown, unless its projectile has a `view` of its own.
var view := Callable()
## The same for a beam: a node from the hand to where the beam ends (docs/modding.md, "A node of your own").
var beam_view := Callable()


func _init(d: Dictionary = {}) -> void:
	kind = str(d.get("class", ""))
	if kind not in CLASSES:
		push_error("[weapons] unknown weapon class '%s'" % kind)
	damage = float(d.get("damage", damage))
	scaling = d.get("scaling", scaling)
	damage_type = str(d.get("damage_type", damage_type))
	proc = float(d.get("proc", proc))
	reach = float(d.get("reach", reach))
	projectile = str(d.get("projectile", projectile))
	knock = float(d.get("knock", knock))
	lift = float(d.get("lift", lift))
	reload_time = maxf(float(d.get("reload_time", reload_time)), 0.05)
	on_hit = d.get("on_hit", on_hit)
	view = d.get("view", view)
	beam_view = d.get("beam_view", beam_view)
	interval = maxf(float(d.get("interval", 0.1 if kind == "beam" else interval)), 0.05)
	match kind:
		"throwing":
			magazine = maxi(int(d.get("magazine", 3)), 1)
			throw_time = maxf(float(d.get("throw_time", throw_time)), 0.05)
			draw_time = maxf(float(d.get("draw_time", draw_time)), 0.0)
			interval = throw_time + draw_time
			charge_time = maxf(float(d.get("charge_time", charge_time)), 0.0)
			if charge_time > 0.0:
				charge_time = maxf(charge_time, throw_time + 0.05)
			charge_speed = maxf(float(d.get("charge_speed", 2.0 if charge_time > 0.0 else 1.0)), 0.05)
			charge_move = clampf(float(d.get("charge_move", charge_move)), 0.0, 1.0)
			charged_sound = str(d.get("charged_sound", charged_sound))
		"shotgun":
			magazine = maxi(int(d.get("magazine", 4)), 1)
			reload_single = bool(d.get("reload_single", true))
			pellets = maxi(int(d.get("pellets", 8)), 1)
			spread = float(d.get("spread", 5.0))
			recoil = float(d.get("recoil", recoil))
		"bow":
			charge_time = maxf(float(d.get("charge_time", 1.0)), 0.05)
			min_power = clampf(float(d.get("min_power", min_power)), 0.0, 1.0)
			pierce = maxi(int(d.get("pierce", pierce)), 0)
			charge_move = clampf(float(d.get("charge_move", 0.6)), 0.0, 1.0)
		"beam":
			heat_time = float(d.get("heat_time", 4.0))
			if heat_time > 0.0:
				heat_time = maxf(heat_time, interval)
			cool_time = maxf(float(d.get("cool_time", cool_time)), 0.05)
			ramp_time = maxf(float(d.get("ramp_time", ramp_time)), 0.05)
			ramp_damage = float(d.get("ramp_damage", 3.0))
			loop_sound = str(d.get("loop_sound", loop_sound))
			mark = str(d.get("mark", mark))


## Rounds it holds with `extra` charges from more copies of its item.
func top(extra: int) -> int:
	return magazine + extra if magazine > 0 else 1


## What one hit deals in the hands of a body with these stats. own: its damage at the ability's level
## (AbilityDef.weapon_damage).
func damage_of(stats: Dictionary, own: float = damage) -> float:
	var out := own
	for stat: String in scaling:
		out += float(scaling[stat]) * float(stats.get(stat, 0.0))
	return out


## Holding the button does something a press doesn't: a charge builds, or a beam goes on.
func charges_by_holding() -> bool:
	return charge_time > 0.0 or kind == "beam"


## Held down it does not simply repeat: a click must not go on for longer than the button does.
func follows_button() -> bool:
	return (charge_time > 0.0 and kind != "throwing") or kind == "beam"


func ready(s: Array) -> bool:
	return int(s[ROUNDS]) > 0 and float(s[WAIT]) <= 0.0 and (float(s[RELOAD]) <= 0.0 or reload_single)


## Throwing: held back in the hand, on its way to a full charge.
func winding(s: Array) -> bool:
	return kind == "throwing" and charge_time > 0.0 and float(s[GAUGE]) > 0.0


## Throwing: the charge (0 to 1) of one held for this share of charge_time. The wind-up of an ordinary throw gives none.
## full: the charge_time at the ability's level (AbilityDef.charge_at), here and below.
func charge_of(gauge: float, full: float = charge_time) -> float:
	return clampf((gauge * full - throw_time) / (full - throw_time), 0.0, 1.0) if charge_time > 0.0 else 0.0


## Throwing: seconds from letting go of the button to letting go of the weapon, when it was held for this share of
## charge_time: what is left of the wind-up, and at least the swing of the arm.
func let_go_time(gauge: float, full: float = charge_time) -> float:
	return maxf(throw_time - gauge * full, throw_time * LET_GO)


## Throwing: seconds until what is being thrown leaves the hand.
func leaves_in(s: Array) -> float:
	return maxf(float(s[WAIT]) - draw_time, 0.0)


## Throwing: how many times its own speed it flies at with this charge (0 to 1).
func speed_mult(charge: float) -> float:
	return lerpf(1.0, charge_speed, charge)


## The attack is made: takes a round, or heats up. gauge: how far a weapon with a charge was drawn.
func spend(s: Array, gauge: float = 0.0, full: float = charge_time) -> void:
	s[WAIT] = draw_time + let_go_time(gauge, full) if kind == "throwing" and charge_time > 0.0 else interval
	if magazine > 0:
		s[ROUNDS] = int(s[ROUNDS]) - 1
		s[RELOAD] = 0.0
	elif heat_time > 0.0:
		s[GAUGE] = minf(float(s[GAUGE]) + interval / heat_time, 1.0)
		if s[GAUGE] > 0.999:
			s[GAUGE] = 1.0
			s[ROUNDS] = 0
			s[RELOAD] = cool_time


## The player asks for a reload before the magazine is empty. reload: its seconds at the ability's level
## (AbilityDef.reload_at), here and below.
func start_reload(s: Array, reload: float = reload_time) -> void:
	if magazine > 0 and int(s[ROUNDS]) < int(s[TOP]) and float(s[RELOAD]) <= 0.0 and float(s[WAIT]) <= 0.0 \
			and not winding(s):
		s[RELOAD] = reload


## `time`: seconds passed, times the attack speed.
func recharge(s: Array, time: float, reload: float = reload_time) -> void:
	# What is on its way out of the hand or the barrel first: nothing cools or reloads meanwhile.
	var idle := float(s[WAIT]) <= 0.0
	s[WAIT] = maxf(float(s[WAIT]) - time, 0.0)
	if kind == "beam" and heat_time <= 0.0 and s[WAIT] < 0.0001:
		s[WAIT] = 0.0  # six ticks are a tenth of a second: what rounding leaves of it must not cost a seventh
	if heat_time > 0.0:
		if idle:
			s[GAUGE] = maxf(float(s[GAUGE]) - time / cool_time, 0.0)
			if s[GAUGE] <= 0.0:
				s[ROUNDS] = 1
		s[RELOAD] = 0.0 if int(s[ROUNDS]) > 0 else float(s[GAUGE]) * cool_time
	elif magazine > 0:
		if int(s[ROUNDS]) >= int(s[TOP]):
			s[RELOAD] = 0.0
		elif float(s[RELOAD]) > 0.0:
			s[RELOAD] = float(s[RELOAD]) - time
			if s[RELOAD] <= 0.0:
				s[ROUNDS] = int(s[ROUNDS]) + 1 if reload_single else int(s[TOP])
				s[RELOAD] = reload if int(s[ROUNDS]) < int(s[TOP]) else 0.0
		elif int(s[ROUNDS]) < 1 and float(s[WAIT]) <= (draw_time if kind == "throwing" else 0.0):
			# The last one has left the hand: there is nothing to take, so the reload begins.
			s[WAIT] = 0.0
			s[RELOAD] = reload


## Throwing: seconds before the end of the reload when everything is back in the bundle: the rest of it the hand
## takes the first one out again.
func stowed_at(reload: float = reload_time) -> float:
	return minf(draw_time, reload * 0.5)


## Throwing: seconds before the end of the reload when what was thrown sets off back. What levels take off the reload
## comes out of the way back, not out of the throw: it still flies as far.
func recall_at(reload: float = reload_time) -> float:
	var flight := maxf(reload_time - stowed_at() - RETURN_TIME, 0.0)
	var stowed := stowed_at(reload)
	return minf(clampf(reload - flight, stowed + QUICK_RETURN, stowed + RETURN_TIME), reload)


## Throwing: whether one is in the hand, ready or on its way out of it.
func in_hand(s: Array) -> bool:
	return float(s[WAIT]) > draw_time or (float(s[WAIT]) <= 0.0 and int(s[ROUNDS]) > 0)


## Share of the damage a bow drawn this far (0 to 1) deals.
func power(drawn: float) -> float:
	return lerpf(min_power, 1.0, drawn) if charge_time > 0.0 else 1.0


## How many times the first pulse's damage a beam deals after this many pulses on one body.
func ramp(pulses: int) -> float:
	return lerpf(1.0, ramp_damage, clampf(pulses * interval / ramp_time, 0.0, 1.0))
