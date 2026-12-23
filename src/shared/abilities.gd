class_name Abilities
## Ability charges, cooldowns and activation. Used by the server and by the owning client
## (prediction), so both must reach the same result from the same state and input frames.
##
## Frames name abilities by their index in table(), identical wherever the same mods are loaded.

## Most activations accepted from one input frame.
const MAX_PER_FRAME := 8

## Test switches, on the server and on the client alike so prediction agrees.
## --no-cooldowns: abilities never use up a charge, except weapon attacks and held abilities, whose cooldown
## is their rate of fire (the swing's length, the time between bolts).
static var no_cooldowns := false
## --infinite-mana: abilities cost no mana.
static var infinite_mana := false


static func table() -> Array[AbilityDef]:
	var out: Array[AbilityDef] = []
	for def: AbilityDef in Content.abilities.values():
		out.append(def)
	return out


static func index_of(id: String) -> int:
	return Content.abilities.keys().find(id)


## Abilities granted by these items: ability id -> copies.
static func owned(items: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for item_id in items:
		var def: ItemDef = Content.items.get(item_id)
		if def and def.ability != "" and Content.abilities.has(def.ability):
			out[def.ability] = int(out.get(def.ability, 0)) + int(items[item_id])
	return out


## Brings `state` (ability id -> [charges, recharge time left, max charges], of a weapon two more: see
## WeaponDef) in line with the items.
## New abilities and new charges arrive ready to use.
static func sync(state: Dictionary, items: Dictionary) -> void:
	var have := owned(items)
	for id in state.keys():
		if not have.has(id):
			state.erase(id)
	for id in have:
		var def: AbilityDef = Content.abilities[id]
		var top := def.max_charges(have[id])
		if not state.has(id):
			state[id] = def.new_state(top)
			continue
		var s: Array = state[id]
		s[0] = clampi(int(s[0]) + top - int(s[2]), 0, top)
		s[2] = top


## Whether the hand has nothing to strike with: a throwing weapon is being thrown, taken or reloaded.
static func weapon_out(state: Dictionary) -> bool:
	for id: String in state:
		var w := (Content.abilities[id] as AbilityDef).weapon
		if w and w.kind == "throwing" and not w.ready(state[id]):
			return true
	return false


## Whether the hand is seen empty: the throwing weapon has left it and the next one is not in it yet.
static func hand_empty(state: Dictionary) -> bool:
	for id: String in state:
		var w := (Content.abilities[id] as AbilityDef).weapon
		if w and w.kind == "throwing" and not w.in_hand(state[id]):
			return true
	return false


## Whether a throwing weapon is held back for a throw: the body is busy with it, and so is what needs the weapon.
static func winding(state: Dictionary) -> bool:
	for id: String in state:
		var w := (Content.abilities[id] as AbilityDef).weapon
		if w and w.winding(state[id]):
			return true
	return false


## The share of its walking speed the body keeps while its weapon is drawn (WeaponDef.charge_move).
static func move_mult(state: Dictionary) -> float:
	var mult := 1.0
	for id: String in state:
		var w := (Content.abilities[id] as AbilityDef).weapon
		if w and w.charge_time > 0.0 and float(state[id][WeaponDef.GAUGE]) > 0.0:
			mult = minf(mult, w.charge_move)
	return mult


## Lets drawn bows, and what is held back for a throw, down without a shot.
static func let_down(state: Dictionary) -> void:
	for id: String in state:
		var w := (Content.abilities[id] as AbilityDef).weapon
		if w and w.charge_time > 0.0:
			state[id][WeaponDef.GAUGE] = 0.0


## Of the abilities a frame named, the ones that stay held when the server has to repeat it: a late packet must
## not let go of a drawn bow.
static func kept(wanted: Array) -> Array:
	var defs := table()
	return wanted.filter(func(index: Variant) -> bool:
		return typeof(index) == TYPE_INT and index >= 0 and index < defs.size() \
			and defs[index].weapon != null and defs[index].weapon.charge_time > 0.0)


## attack_speed: multiplier of how fast weapon attacks (AbilityDef.attack) come back.
static func recharge(state: Dictionary, delta: float, attack_speed: float = 1.0) -> void:
	for id in state:
		var s: Array = state[id]
		var def: AbilityDef = Content.abilities[id]
		if def.weapon:
			def.weapon.recharge(s, delta * attack_speed)
			continue
		if s[0] >= s[2]:
			s[1] = 0.0
			continue
		s[1] = float(s[1]) - delta * (attack_speed if def.attack else Dials.of("cooldown_speed"))
		if s[1] <= 0.0:
			s[0] += 1
			s[1] = def.cooldown if s[0] < s[2] else 0.0


## Whether the key of ability `id` is down in this input frame: for mods, in "move.velocity" and the like.
static func held(frame: Array, id: String) -> bool:
	return (frame[NetConst.F_ABILITIES] as Array).has(index_of(id))


## Handles the activations of one input frame for `p` and returns the used ability ids.
## Only the predicted part runs here; the caller runs AbilityDef.use on the server.
static func activate(p: Player, frame: Array) -> Array[String]:
	var used: Array[String] = []
	var wanted: Array = frame[NetConst.F_ABILITIES]
	var stunned := float(p.motor.get("stun_time", 0.0)) > 0.0
	# Crouched, the weapons stay quiet (the polearm is carried at the side).
	var crouched := PlayerMotor.crouching(p.motor, frame, p.stats)
	_tend_weapons(p, frame, stunned or crouched, used)
	if wanted.is_empty() or stunned:
		return used
	var defs := table()
	var have := owned(p.items)
	for index: Variant in wanted:
		if typeof(index) != TYPE_INT or index < 0 or index >= defs.size():
			continue
		var def := defs[index]
		if def.attack and crouched or def.swing and PlayerMotor.carried(p.motor):
			continue
		if not p.ability_state.has(def.id) or def.armed and weapon_out(p.ability_state):
			continue
		var w := def.weapon
		if def.armed and w == null and winding(p.ability_state):
			continue
		if w and w.charge_time > 0.0:
			continue  # _tend_weapons draws and shoots it
		var s: Array = p.ability_state[def.id]
		if not (w.ready(s) if w else int(s[0]) > 0) or (p.mana < def.mana_cost and not infinite_mana):
			continue
		if w:
			w.spend(s)
			if w.recoil > 0.0:
				p.velocity -= PlayerMotor.aim_dir(float(frame[3]), float(frame[4])) * w.recoil
		elif not (no_cooldowns and not def.attack and not def.hold):
			s[0] -= 1
			if s[1] <= 0.0:
				s[1] = def.cooldown
		if not infinite_mana:
			p.mana -= def.mana_cost
		if def.predict.is_valid():
			def.predict.call(p.motor, frame, p.stats, int(have.get(def.id, 1)))
		used.append(def.id)
	return used


## The parts of the weapons that go on whether or not they are pressed: the reload key, and those with a charge (bows,
## some throwing weapons), which are drawn while held and shoot when let go. `quiet`: stunned or crouched, they are let
## down without a shot. A dash or a slide holds a throw (AbilityDef.swing) as it is until it is over.
static func _tend_weapons(p: Player, frame: Array, quiet: bool, used: Array[String]) -> void:
	var wanted: Array = frame[NetConst.F_ABILITIES]
	for id: String in p.ability_state:
		var def: AbilityDef = Content.abilities[id]
		var w := def.weapon
		if def.tick.is_valid():
			def.tick.call(p.motor, frame, wanted.has(index_of(id)) and not quiet,
				NetConst.PHYS_DT * MatchClock.speed() * p.time_rate(), p)
		if w == null:
			continue
		var s: Array = p.ability_state[id]
		if int(frame[5]) & NetConst.BTN_RELOAD and not quiet:
			w.start_reload(s)
		if w.charge_time <= 0.0:
			continue
		if def.swing and PlayerMotor.carried(p.motor) and not quiet:
			continue
		var drawn := float(s[WeaponDef.GAUGE])
		if quiet or def.armed and weapon_out(p.ability_state):
			s[WeaponDef.GAUGE] = 0.0
		elif wanted.has(index_of(id)):
			if w.ready(s) and (drawn > 0.0 or p.mana >= def.mana_cost or infinite_mana):
				s[WeaponDef.GAUGE] = minf(drawn + NetConst.PHYS_DT * MatchClock.speed() * p.time_rate() * p.attack_speed() / w.charge_time, 1.0)
		elif drawn > 0.0:
			s[WeaponDef.GAUGE] = 0.0
			w.spend(s, drawn)
			if not infinite_mana:
				p.mana = maxf(p.mana - def.mana_cost, 0.0)
			p.drawn[id] = w.charge_of(drawn) if w.kind == "throwing" else drawn
			used.append(id)
