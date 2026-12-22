class_name WeaponDef
extends RefCounted
## How a weapon works (AbilityDef.weapon). Its class says what the player pays for the damage with:
## - "throwing": a magazine of things to throw; each has to be taken in hand first, then thrown;
## - "shotgun": distance: a cone of pellets, a magazine filled one shell at a time;
## - "bow": time: held it is drawn, let go it shoots, the stronger the longer it was drawn;
## - "beam": heat instead of a magazine; the longer it stays on one body, the more it hurts.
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

var kind := ""
var damage := 10.0
var damage_type := "physical"
## Combat.deal's proc: above 0 it crits. Weapons that hit many times a second have less.
var proc := 1.0
## Metres, for what hits at once (shotgun, beam).
var reach := 30.0
## What flies (throwing, bow): its speed and drop are the projectile's own.
var projectile := ""
## How hard it shoves what it hits, m/s.
var knock := 0.0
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
var charge_time := 0.0
var min_power := 0.25
var pierce := 0
var charge_move := 1.0
## Beam: seconds of firing until it overheats (above 0 makes it a weapon that heats), seconds it takes to cool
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
## not evaded; `hit` is Combat.deal's result.
var on_hit := Callable()


func _init(d: Dictionary = {}) -> void:
	kind = str(d.get("class", ""))
	if kind not in CLASSES:
		push_error("[weapons] unknown weapon class '%s'" % kind)
	damage = float(d.get("damage", damage))
	damage_type = str(d.get("damage_type", damage_type))
	proc = float(d.get("proc", proc))
	reach = float(d.get("reach", reach))
	projectile = str(d.get("projectile", projectile))
	knock = float(d.get("knock", knock))
	reload_time = maxf(float(d.get("reload_time", reload_time)), 0.05)
	on_hit = d.get("on_hit", on_hit)
	interval = maxf(float(d.get("interval", 0.1 if kind == "beam" else interval)), 0.05)
	match kind:
		"throwing":
			magazine = maxi(int(d.get("magazine", 3)), 1)
			throw_time = maxf(float(d.get("throw_time", throw_time)), 0.05)
			draw_time = maxf(float(d.get("draw_time", draw_time)), 0.0)
			interval = throw_time + draw_time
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
			heat_time = maxf(float(d.get("heat_time", 4.0)), interval)
			cool_time = maxf(float(d.get("cool_time", cool_time)), 0.05)
			ramp_time = maxf(float(d.get("ramp_time", ramp_time)), 0.05)
			ramp_damage = float(d.get("ramp_damage", 3.0))
			loop_sound = str(d.get("loop_sound", loop_sound))
			mark = str(d.get("mark", mark))


## Rounds it holds with `extra` charges from more copies of its item.
func top(extra: int) -> int:
	return magazine + extra if magazine > 0 else 1


## Held down it does not simply repeat: a click must not go on for longer than the button does.
func follows_button() -> bool:
	return charge_time > 0.0 or heat_time > 0.0


func ready(s: Array) -> bool:
	return int(s[ROUNDS]) > 0 and float(s[WAIT]) <= 0.0 and (float(s[RELOAD]) <= 0.0 or reload_single)


## The attack is made: takes a round, or heats up.
func spend(s: Array) -> void:
	s[WAIT] = interval
	if magazine > 0:
		s[ROUNDS] = int(s[ROUNDS]) - 1
		s[RELOAD] = 0.0
	elif heat_time > 0.0:
		s[GAUGE] = minf(float(s[GAUGE]) + interval / heat_time, 1.0)
		if s[GAUGE] > 0.999:
			s[GAUGE] = 1.0
			s[ROUNDS] = 0
			s[RELOAD] = cool_time


## The player asks for a reload before the magazine is empty.
func start_reload(s: Array) -> void:
	if magazine > 0 and int(s[ROUNDS]) < int(s[TOP]) and float(s[RELOAD]) <= 0.0 and float(s[WAIT]) <= 0.0:
		s[RELOAD] = reload_time


## `time`: seconds passed, times the attack speed.
func recharge(s: Array, time: float) -> void:
	# What is on its way out of the hand or the barrel first: nothing cools or reloads meanwhile.
	var idle := float(s[WAIT]) <= 0.0
	s[WAIT] = maxf(float(s[WAIT]) - time, 0.0)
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
				s[RELOAD] = reload_time if int(s[ROUNDS]) < int(s[TOP]) else 0.0
		elif int(s[ROUNDS]) < 1 and float(s[WAIT]) <= (draw_time if kind == "throwing" else 0.0):
			# The last one has left the hand: there is nothing to take, so the reload begins.
			s[WAIT] = 0.0
			s[RELOAD] = reload_time


## Throwing: seconds before the end of the reload when everything is back in the bundle: the rest of it the hand
## takes the first one out again.
func stowed_at() -> float:
	return minf(draw_time, reload_time * 0.5)


## Throwing: seconds before the end of the reload when what was thrown sets off back.
func recall_at() -> float:
	return minf(stowed_at() + RETURN_TIME, reload_time)


## Throwing: whether one is in the hand, ready or on its way out of it.
func in_hand(s: Array) -> bool:
	return float(s[WAIT]) > draw_time or (float(s[WAIT]) <= 0.0 and int(s[ROUNDS]) > 0)


## Share of the damage a bow drawn this far (0 to 1) deals.
func power(drawn: float) -> float:
	return lerpf(min_power, 1.0, drawn) if charge_time > 0.0 else 1.0


## How many times the first pulse's damage a beam deals after this many pulses on one body.
func ramp(pulses: int) -> float:
	return lerpf(1.0, ramp_damage, clampf(pulses * interval / ramp_time, 0.0, 1.0))
