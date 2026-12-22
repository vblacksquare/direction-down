class_name Abilities
## Ability charges, cooldowns and activation. Used by the server and by the owning client
## (prediction), so both must reach the same result from the same state and input frames.
##
## Frames name abilities by their index in table(), identical wherever the same mods are loaded.

## Most activations accepted from one input frame.
const MAX_PER_FRAME := 8
## The recharge time of a thrown weapon that has not landed yet: nobody knows when it will be back.
const OUT := 3600.0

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


## Brings `state` (ability id -> [charges, recharge time left, max charges]) in line with the items.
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
			state[id] = [top, 0.0, top]
			continue
		var s: Array = state[id]
		s[0] = clampi(int(s[0]) + top - int(s[2]), 0, top)
		s[2] = top


## Whether a thrown weapon (AbilityDef.thrown) is away: from the throw until it is back in the hand.
static func weapon_out(state: Dictionary) -> bool:
	for id: String in state:
		if (Content.abilities[id] as AbilityDef).thrown and int(state[id][0]) < 1:
			return true
	return false


## attack_speed: multiplier of how fast weapon attacks (AbilityDef.attack) come back. A thrown weapon's way
## back already has it (ThrownWeapons).
static func recharge(state: Dictionary, delta: float, attack_speed: float = 1.0) -> void:
	for id in state:
		var s: Array = state[id]
		if s[0] >= s[2]:
			s[1] = 0.0
			continue
		var def: AbilityDef = Content.abilities[id]
		if def.thrown and float(s[1]) >= OUT:
			continue
		s[1] = float(s[1]) - (delta * attack_speed if def.attack and not def.thrown else delta)
		if s[1] <= 0.0:
			s[0] += 1
			s[1] = def.cooldown if s[0] < s[2] else 0.0


## Handles the activations of one input frame for `p` and returns the used ability ids.
## Only the predicted part runs here; the caller runs AbilityDef.use on the server.
static func activate(p: Player, frame: Array) -> Array[String]:
	var used: Array[String] = []
	var wanted: Array = frame[NetConst.F_ABILITIES]
	if wanted.is_empty() or float(p.motor.get("stun_time", 0.0)) > 0.0:
		return used
	var defs := table()
	var have := owned(p.items)
	# Crouched, the weapons stay quiet (the polearm is carried at the side).
	var crouched := PlayerMotor.crouching(p.motor, frame)
	for index: Variant in wanted:
		if typeof(index) != TYPE_INT or index < 0 or index >= defs.size():
			continue
		var def := defs[index]
		if def.attack and crouched or def.swing and PlayerMotor.carried(p.motor):
			continue
		if not p.ability_state.has(def.id) or def.armed and weapon_out(p.ability_state):
			continue
		var s: Array = p.ability_state[def.id]
		if s[0] < 1 or (p.mana < def.mana_cost and not infinite_mana):
			continue
		if not (no_cooldowns and not def.attack and not def.hold):
			s[0] -= 1
			if def.thrown:
				s[1] = OUT
			elif s[1] <= 0.0:
				s[1] = def.cooldown
		if not infinite_mana:
			p.mana -= def.mana_cost
		if def.predict.is_valid():
			def.predict.call(p.motor, frame, p.stats, int(have.get(def.id, 1)))
		used.append(def.id)
	return used
