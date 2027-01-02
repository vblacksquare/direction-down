class_name Abilities
## Ability charges, cooldowns and activation. Used by the server and by the owning client
## (prediction), so both must reach the same result from the same state and input frames.
##
## Frames name abilities by their index in table(), identical wherever the same mods are loaded.

## Most activations accepted from one input frame.
const MAX_PER_FRAME := 8
## The primary attack that goes off again by itself (repeats): seconds between them, the share of its damage and proc
## each deals, and the most of them.
const REPEAT_DELAY := 0.1
const REPEAT_SHARE := 0.4
const MAX_REPEATS := 10
## A frame names an ability with a choice (AbilityDef.choices) by its index and this many times the choice's place from 1
## on; the index alone is its last choice again.
const CHOICE_STEP := 1 << 16

## Test switches, on the server and on the client alike so prediction agrees.
## --no-cooldowns: abilities never use up a charge, except weapon attacks and held abilities, whose cooldown
## is their rate of fire (the swing's length, the time between bolts).
static var no_cooldowns := false
## --infinite-mana: abilities cost no mana.
static var infinite_mana := false
## The body whose AbilityDef.predict runs now: it is told the level of the ability, not who it is (predicted_level).
static var predicting: Player


## In a `predict`: the level of one stat of the ability (`upgrades`); `level`, the one it was told, outside of one.
static func predicted_level(ability: String, stat: String, level: int) -> int:
	return predicting.level_of(ability, stat) if predicting and not predicting.raised.is_empty() else level


static func table() -> Array[AbilityDef]:
	var out: Array[AbilityDef] = []
	for def: AbilityDef in Content.abilities.values():
		out.append(def)
	return out


static func index_of(id: String) -> int:
	return Content.abilities.keys().find(id)


## How a frame names the ability when it is used as its choice number `choice`.
static func chosen(id: String, choice: int) -> int:
	return index_of(id) + CHOICE_STEP * (choice + 1)


## Abilities granted by these items: ability id -> copies.
static func owned(items: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for item_id in items:
		var def: ItemDef = Content.items.get(item_id)
		if def and def.ability != "" and Content.abilities.has(def.ability):
			out[def.ability] = int(out.get(def.ability, 0)) + int(items[item_id])
	return out


## The charges these items add to an ability apart from its level (ItemDef.charges).
static func more_charges(items: Dictionary, ability_id: String) -> int:
	var n := 0
	var ability: AbilityDef = Content.abilities.get(ability_id)
	var root := ability.root() if ability else ability_id
	for item_id in items:
		var def: ItemDef = Content.items.get(item_id)
		if def and not def.charges.is_empty():
			n += int(def.charges.get(ability_id, def.charges.get(root, 0))) * int(items[item_id])
	return n


## The mana one use costs a body with these stats ("mana_cost_pct"), of a held beam one pulse. level: that of the
## ability's "mana_cost" (`upgrades`).
static func cost_of(def: AbilityDef, stats: Dictionary, level: int = 1) -> float:
	return maxf(def.at("mana_cost", level, def.mana_cost), 0.0) \
		* maxf(1.0 + float(stats.get("mana_cost_pct", 0.0)) / 100.0, 0.0)


## Seconds a charge takes to come back to a body with these stats ("cooldown_pct"). A weapon keeps its own pace: the
## time between its attacks is attack speed's. level: the copies of what grants it (owned).
static func cooldown_of(def: AbilityDef, stats: Dictionary, level: int = 1) -> float:
	if def.weapon:
		return def.cooldown
	var own := maxf(def.at("cooldown", level, def.cooldown), 0.05)
	if def.attack:
		return own
	return maxf(own * (1.0 + float(stats.get("cooldown_pct", 0.0)) / 100.0), 0.05)


## How long the recharge of an entry of Player.ability_state takes: what its last use set, else the ability's own.
static func recharge_length(s: Array, def: AbilityDef) -> float:
	return float(s[3]) if def.weapon == null and s.size() > 3 else def.cooldown


## What using an ability would take right now, after its `can_use` and the hook "ability.check": `cancel` (it may not be
## used), `mana` and `cooldown`. On the server and on the owning client, which have to come to the same.
static func check(p: Player, def: AbilityDef, stacks: int) -> Dictionary:
	var ctx := {"world": p.world, "body": p, "ability": def.id, "stacks": stacks,
		"mana": cost_of(def, p.stats, stacks if p.raised.is_empty() else p.level_of(def.id, "mana_cost")),
		"cooldown": cooldown_of(def, p.stats, stacks if p.raised.is_empty() else p.level_of(def.id, "cooldown")),
		"cancel": false}
	if def.can_use.is_valid() and not def.can_use.call(p, stacks):
		ctx.cancel = true
	elif Hooks.has_handlers("ability.check"):
		Hooks.emit("ability.check", ctx)
		ctx.mana = maxf(float(ctx.mana), 0.0)
		ctx.cooldown = maxf(float(ctx.cooldown), 0.05)
	return ctx


## Brings `state` (ability id -> [charges, recharge time left, max charges], of a weapon two more: see
## WeaponDef) in line with the items.
## New abilities and new charges arrive ready to use. rounds: the owner's stat "extra_rounds".
static func sync(state: Dictionary, items: Dictionary, rounds: int = 0, raised: Dictionary = {}) -> void:
	var have := owned(items)
	for id in state.keys():
		if not have.has(id):
			state.erase(id)
	for id in have:
		var def: AbilityDef = Content.abilities[id]
		var level := int(have[id]) if raised.is_empty() else StatLevels.of_stat(id, "charges", have[id], items, raised)
		var top := def.max_charges(level, rounds, more_charges(items, id))
		if not state.has(id):
			state[id] = def.new_state(top)
			continue
		var s: Array = state[id]
		s[0] = clampi(int(s[0]) + top - int(s[2]), 0, top)
		s[2] = top
	# In the order of the items: a variation stands where the ability was that it took the place of.
	if state.keys() != have.keys():
		var was := state.duplicate()
		state.clear()
		for id in have:
			state[id] = was[id]


## Seconds after each use of the ability at which it goes off again by itself, for a body with these stats: once for every
## one of "extra_rounds" (AbilityDef.extra_round). All of them are over before the next attack can come.
static func repeats(def: AbilityDef, stats: Dictionary, attack_speed: float = 1.0, level: int = 1) -> Array[float]:
	var out: Array[float] = []
	if def.extra_round() != "repeat":
		return out
	var n := mini(int(stats.get("extra_rounds", 0.0)), MAX_REPEATS)
	var period := cooldown_of(def, stats, level) / (maxf(attack_speed, 0.01) if def.attack else 1.0)
	for k in n:
		out.append(minf(REPEAT_DELAY, period / (n + 1)) * (k + 1))
	return out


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


## Whether the body is busy throwing: a throwing weapon is held back, or let go of and not out of the hand yet. The other
## hand is free again as soon as it flies.
static func throwing(state: Dictionary) -> bool:
	for id: String in state:
		var w := (Content.abilities[id] as AbilityDef).weapon
		if w and w.kind == "throwing" and (w.winding(state[id]) or w.leaves_in(state[id]) > 0.0):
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


## attack_speed: multiplier of how fast weapon attacks (AbilityDef.attack) come back. levels: the owner's abilities
## (owned), for the weapons whose reload a level shortens.
static func recharge(state: Dictionary, delta: float, attack_speed: float = 1.0, levels: Dictionary = {}) -> void:
	for id in state:
		var s: Array = state[id]
		var def: AbilityDef = Content.abilities[id]
		if def.weapon:
			def.weapon.recharge(s, delta * attack_speed, def.reload_at(int(levels.get(id, 1))))
			continue
		if s[0] >= s[2]:
			s[1] = 0.0
			continue
		s[1] = float(s[1]) - delta * (attack_speed if def.attack else Dials.of("cooldown_speed"))
		if s[1] <= 0.0:
			s[0] += 1
			s[1] = recharge_length(s, def) if s[0] < s[2] else 0.0


## Whether the key of ability `id` is down in this input frame: for mods, in "move.velocity" and the like.
static func held(frame: Array, id: String) -> bool:
	var own := index_of(id)
	return own >= 0 and (frame[NetConst.F_ABILITIES] as Array).any(func(named: Variant) -> bool:
		return typeof(named) == TYPE_INT and named >= 0 and named % CHOICE_STEP == own)


## Handles the activations of one input frame for `p` and returns the used ability ids.
## Only the predicted part runs here; the caller runs AbilityDef.use on the server.
static func activate(p: Player, frame: Array) -> Array[String]:
	var used: Array[String] = []
	var wanted: Array = frame[NetConst.F_ABILITIES]
	# Holding a place of the finale the hands are as busy as a stun makes them (Evacuation).
	var stunned: bool = float(p.motor.get("stun_time", 0.0)) > 0.0 or p.motor.get("holding", false)
	# Crouched, the weapons stay quiet (the polearm is carried at the side).
	var crouched := PlayerMotor.crouching(p.motor, frame, p.stats)
	_tend_weapons(p, frame, stunned or crouched, used)
	if wanted.is_empty() or stunned:
		return used
	var defs := table()
	var have := p.owned_abilities()
	for named: Variant in wanted:
		if typeof(named) != TYPE_INT or named < 0 or named % CHOICE_STEP >= defs.size():
			continue
		var def := defs[named % CHOICE_STEP]
		var choice: int = named / CHOICE_STEP - 1
		if choice >= def.choices.size():
			continue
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
		if not (w.ready(s) if w else int(s[0]) > 0):
			continue
		var terms := check(p, def, int(have.get(def.id, 1)))
		if terms.cancel or (p.mana < terms.mana and not infinite_mana):
			continue
		if w:
			w.spend(s)
			if w.recoil > 0.0:
				p.velocity -= PlayerMotor.aim_dir(float(frame[3]), float(frame[4])) * w.recoil
		elif not (no_cooldowns and not def.attack and not def.hold):
			s[0] -= 1
			_set_length(s, def, terms.cooldown)
			if s[1] <= 0.0:
				s[1] = terms.cooldown
		if not infinite_mana:
			p.mana -= terms.mana
		if choice >= 0:
			p.last_choice[def.id] = choice
		if def.predict.is_valid():
			predicting = p
			def.predict.call(p.motor, frame, p.stats, int(have.get(def.id, 1)))
			predicting = null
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
			w.start_reload(s, def.reload_at(p.level_of(id, "reload")))
		if w.charge_time <= 0.0:
			continue
		if def.swing and PlayerMotor.carried(p.motor) and not quiet:
			continue
		var drawn := float(s[WeaponDef.GAUGE])
		var full := def.charge_at(p.level_of(id, "charge_time"))
		if quiet or def.armed and weapon_out(p.ability_state):
			s[WeaponDef.GAUGE] = 0.0
		elif wanted.has(index_of(id)):
			if w.ready(s) and (drawn > 0.0 or _may_draw(p, def)):
				s[WeaponDef.GAUGE] = minf(drawn + NetConst.PHYS_DT * MatchClock.speed() * p.time_rate() * p.attack_speed() / full, 1.0)
		elif drawn > 0.0:
			s[WeaponDef.GAUGE] = 0.0
			var terms := check(p, def, p.level_of(id))
			if terms.cancel:
				continue
			w.spend(s, drawn, full)
			if not infinite_mana:
				p.mana = maxf(p.mana - terms.mana, 0.0)
			p.drawn[id] = w.charge_of(drawn, full) if w.kind == "throwing" else drawn
			used.append(id)


static func _may_draw(p: Player, def: AbilityDef) -> bool:
	var terms := check(p, def, p.level_of(def.id))
	return not terms.cancel and (infinite_mana or p.mana >= terms.mana)


## Keeps a cooldown other than the ability's own in the entry, for the charges that come back after this one. A weapon's
## entry holds other things there.
static func _set_length(s: Array, def: AbilityDef, cooldown: float) -> void:
	if def.weapon:
		return
	if not is_equal_approx(cooldown, def.cooldown):
		s.resize(4)
		s[3] = cooldown
	elif s.size() > 3:
		s.resize(3)
