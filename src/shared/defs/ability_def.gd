class_name AbilityDef
extends RefCounted
## An active ability. Players get it from items (ItemDef.ability); extra copies of the item
## can add charges or make it stronger. A character's weapons are abilities too (an attack: no mana,
## held down it repeats, its cooldown follows attack speed).

var id := ""
var name_key := ""
var desc_key := ""
var color := Color(0.2, 0.95, 1.0)
var mana_cost := 0.0
## Seconds to restore one charge.
var cooldown := 1.0
var charges := 1
var charges_per_extra_copy := 0
## What its level improves: name -> [at level 1, each further level, unit, the number it stops at]; the last one may be
## left out. The level is the number of copies of the items that grant it (Abilities.owned, `stacks` below) and has no
## top. The mod's code reads the numbers with upgrade() and the HUD's tip shows them, so both always agree. A fact
## (`facts`) of the same name is shown as it is at the player's level. The game itself reads some of them (at): "cooldown"
## of what is not a weapon, "mana_cost", "damage" and "reload" of a `weapon`, "charge_time" of a thrown one, "reach" of
## one that hits at once, "radius" of a `zone`.
var upgrades: Dictionary = {}
## The numbers its tip and the character selection tell, in this order, after those of its weapon:
## {"name": String, "value": float, "unit": String = "", "count": int = 1, "damage": bool = name == "damage"}.
## "damage" marks a blow: the tip of a run shows it with the hero's damage bonus. Fill them from the constants the
## ability's code uses, so that they cannot differ. The words are ABILITY_<ID>_<NAME>, else FACT_<NAME>, with a %s.
var facts: Array[Dictionary] = []
## Held down, it goes off again as soon as it is ready (weapons). Otherwise once per press.
var hold := false
## A weapon attack: attack speed shortens its cooldown.
var attack := false
## A blow made with the whole body (Player.play_swing). A dash or a slide has no room for one: it is refused until
## that is over, so a blow of the series is never spent unseen.
var swing := false
## How it works if it is a weapon of one of the classes, else null. Such an ability is an attack that repeats while
## held; the weapon has its own magazine, times and heat, and deals its damage and draws itself unless the
## ability brings its own `use` and `play`. `cooldown` is then the time between attacks.
var weapon: WeaponDef
## Needs the weapon in hand: refused while the player has no throwing weapon in it. By default every `attack` does.
var armed := false
## Key it gets when the player has not bound it: "mouse_left", "mouse_right", "mouse_middle" or a key
## name ("Q", "F"). Taken or empty: the first free key of AbilityBinds.DEFAULT_KEYS.
var bind := ""
## Default gamepad button, the same names as ActionDef.pad. "": by what it is (the primary attack RT, the
## secondary LT, a movement skill RB, the special Y), else a free one; without one it is on the ability wheel.
var pad := ""
## The primary attack, the one the stat "extra_rounds" is about (extra_round). By default what the left button does.
var primary := false
## A movement skill (the dash): the HUD shows it on its own, apart from the weapons and other abilities.
var movement := false
## The character's special: the HUD shows it last on the ability bar, after what works by itself.
var special := false
## Status effects it puts on whoever it hits: effect id -> stacks. Only described in its tip; `use` applies them.
var effects: Dictionary = {}
## How far it reaches, metres; 0 = not aimed at anything. The test bot uses it to pick what to press.
var reach := 0.0
## > 0: it goes off in a circle of this radius, metres, that the player lays on the ground within `reach` first: the key
## shows the circle, the left button uses the ability there (ZoneAim). `use` finds the place with World.zone_point.
var zone := 0.0
## What it can be used as, one of them at a time: {"id", "name_key", "icon"} each, `icon` being the name of a picture among
## the mod's icons (the id without one). Held, its key opens a wheel of them (ChoiceWheel) and letting it go uses the one
## pointed at; a short press uses the last one again. `use` and `play` find it with Player.choice_of (since API 1.38).
var choices: Array[Dictionary] = []
## > 0: an enemy that carries the item uses it on its cooldown, at the nearest player within this many metres
## (EnemyAttacks). `use` then gets an enemy as its caster; the rest here is for players.
var enemy_range := 0.0
## func(player: Player, stacks: int) -> bool: whether it may be used now, asked before a charge and mana are spent, on the
## server and in the owner's prediction, any number of times: only read what both have (stats, mana, effects, motor).
var can_use := Callable()
## func(motor: Dictionary, frame: Array, stats: Dictionary, stacks: int)
## Movement part. Runs on the server AND on the owning client (prediction), so it may only
## read its arguments and change `motor` (see PlayerMotor.burst).
var predict := Callable()
## func(motor: Dictionary, frame: Array, held: bool, delta: float, player: Player): every input frame while the player
## has the ability, on the server and in the owner's prediction, which may run it again: keep what it remembers in
## `motor` (ModApi.motor_state). `held`: its key is down now, and the player is neither stunned nor crouched.
var tick := Callable()
## Client: func(player: Player) -> {"value": 0 to 1, "color": Color, "text": String}: what its HUD slot shows filled
## along the bottom, like the draw of a bow or the heat of a beam; {} for nothing.
var gauge := Callable()
## Client: func(player: Player) -> Array of {"text": String, "color": Color}: what the ability has brought its owner by now
## (health, damage), a line each over its HUD slot and in its tip; [] for nothing yet. "short" with it: that stands on the
## icon itself instead of the line over it. "tip": true with it: only the tip has it, the slot shows nothing.
var tally := Callable()
## func(world: World, caster: Dictionary, stacks: int). Server only: damage, effects, spawns.
var use := Callable()
## func(player: Player). Clients only, looks only: animation, sound, effects. Runs on the owning client the
## moment it predicts the ability (not again when it replays input) and on the others when the server says
## it was used. Without it every client shows a ring where it was used.
var play := Callable()
## Sound id (SoundDef) played where it is used, at the same moments as `play`; "" for none.
var sound := ""
## What the hero does when the character selection shows the ability off: "attack" (the light polearm
## combo), "heavy", "throw", "cast" or "" (nothing to show). A weapon attack shows "attack" unless told otherwise.
var preview := ""
## Effects it has of its own, slot -> effect id (Content.vfx or Fx.BUILTIN): "use" (where it is used; without a
## `play` it stands for the ring), for a shotgun "tracer", for a beam "beam": its `play` returns a Node3D one metre
## long along Y round its origin, which is stretched from the hand to where the beam ends for as long as it is held (what
## else the node is told: BeamView._draw).
var vfx: Dictionary = {}
## AnimationDef id the hero plays when it is used; "" for none.
var animation := ""
## Id of the ability it is another working of (ModApi.variation), "" for none: it has that one's key and gamepad button, and
## what gives that one more charges (ItemDef.charges) gives them to it.
var variant_of := ""
## What it was described with: a variation says only what is different (ModApi.variation).
var raw: Dictionary = {}
## What its blows do besides damage and how they are felt: push, lift, force, stop, kick (see Impact).
var impact: Dictionary = {}
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	name_key = str(d.get("name_key", "ABILITY_" + id.to_upper() + "_NAME"))
	desc_key = str(d.get("desc_key", "ABILITY_" + id.to_upper() + "_DESC"))
	color = d.get("color", color)
	mana_cost = float(d.get("mana_cost", mana_cost))
	cooldown = maxf(float(d.get("cooldown", cooldown)), 0.05)
	charges = maxi(int(d.get("charges", charges)), 1)
	charges_per_extra_copy = int(d.get("charges_per_extra_copy", charges_per_extra_copy))
	if d.has("weapon"):
		weapon = WeaponDef.new(d.weapon)
		cooldown = weapon.interval
	hold = bool(d.get("hold", weapon != null))
	attack = bool(d.get("attack", weapon != null))
	swing = bool(d.get("swing", swing))
	armed = bool(d.get("armed", attack))
	bind = str(d.get("bind", bind))
	pad = str(d.get("pad", pad))
	primary = bool(d.get("primary", bind == "mouse_left"))
	movement = bool(d.get("movement", movement))
	special = bool(d.get("special", special))
	effects = d.get("effects", effects)
	for fact: Variant in d.get("facts", []):
		if fact is Dictionary and fact.has("name") and fact.has("value"):
			facts.append(fact)
		else:
			push_error("[abilities] '%s': a fact needs a name and a value: %s" % [id, fact])
	reach = float(d.get("reach", reach))
	zone = float(d.get("zone", zone))
	enemy_range = float(d.get("enemy_range", enemy_range))
	for choice: Variant in d.get("choices", []):
		if choice is Dictionary and str(choice.get("id", "")) != "":
			var own := str(choice.id)
			choices.append({"id": own, "name_key": str(choice.get("name_key", "ABILITY_%s_%s_NAME" % [id.to_upper(), own.to_upper()])),
				"icon": str(choice.get("icon", own))})
		else:
			push_error("[abilities] '%s': a choice needs an id: %s" % [id, choice])
	can_use = d.get("can_use", Callable())
	predict = d.get("predict", predict)
	tick = d.get("tick", Callable())
	gauge = d.get("gauge", Callable())
	tally = d.get("tally", Callable())
	use = d.get("use", use)
	play = d.get("play", play)
	sound = FormerIds.today(str(d.get("sound", sound)))
	preview = str(d.get("preview", "attack" if attack else ""))
	upgrades = ItemDef.read_values(d.get("upgrades", {}))
	vfx = d.get("vfx", vfx)
	animation = FormerIds.today(str(d.get("animation", animation)))
	impact = d.get("impact", impact)
	variant_of = str(d.get("variant_of", ""))
	raw = d
	mod_id = p_mod_id
	if weapon:
		# By id: a function that holds the definition itself would keep it alive for ever.
		var own := id
		if not use.is_valid():
			use = func(world: World, caster: Dictionary, stacks: int) -> void: Weapons.use(world, caster, Content.abilities[own], stacks)
		if not play.is_valid():
			play = func(p: Player) -> void: WeaponFx.play(p, Content.abilities[own])


## The lines of `tally` for this player.
func tallied(player: Player) -> Array:
	var found: Variant = tally.call(player) if tally.is_valid() and is_instance_valid(player) else []
	return found if found is Array else []


## What one blow of it can deal before the hero's bonuses, as its tip lists them: its weapon's damage (of one pellet, of
## one pulse of a beam) and every fact marked "damage".
func damages() -> Array[float]:
	var out: Array[float] = []
	if weapon:
		out.append(weapon.damage)
	for fact in facts:
		# A blow that only levels bring is none yet.
		if bool(fact.get("damage", fact.name == "damage")) and float(fact.value) != 0.0:
			out.append(float(fact.value))
	return out


## The ability its key and its charges belong to: itself, or the one it is a variation of.
func root() -> String:
	return variant_of if variant_of != "" else id


## A number of `upgrades` at this level.
func upgrade(name: String, level: int) -> float:
	return ItemDef.value_at(upgrades.get(name, [0.0, 0.0, ""]), level)


## Whether the level after this one makes any number of it better: `upgrades` have an end, charges do not.
func grows_at(level: int) -> bool:
	return charges_per_extra_copy > 0 or upgrades.keys().any(func(name: String) -> bool:
		return not is_equal_approx(upgrade(name, level), upgrade(name, level + 1)))


## The same for a number the ability has anyway: `own` when its level does not change it.
func at(name: String, level: int, own: float) -> float:
	return upgrade(name, level) if upgrades.has(name) else own


## Radius of its circle on the ground (`zone`) at this level.
func zone_at(level: int) -> float:
	return at("radius", level, zone)


## Seconds from the press to a full charge of its thrown weapon at this level (WeaponDef.charge_time); 0 stays 0.
func charge_at(level: int) -> float:
	if weapon.kind != "throwing" or weapon.charge_time <= 0.0:
		return weapon.charge_time
	return maxf(at("charge_time", level, weapon.charge_time), weapon.throw_time + 0.05)


## Its weapon's seconds of reload, its reach, and what one hit deals in the hands of a body with these stats.
func reload_at(level: int) -> float:
	return maxf(at("reload", level, weapon.reload_time), 0.05)


func weapon_reach(level: int) -> float:
	return at("reach", level, weapon.reach)


func weapon_damage(level: int, stats: Dictionary) -> float:
	return weapon.damage_of(stats, at("damage", level, weapon.damage))


## What one of "extra_rounds" is for it: "round", one more to throw (a throwing weapon: its magazine is its pace);
## "repeat", the attack goes off once more by itself (Abilities.repeats); "" for all but the primary attack.
func extra_round() -> String:
	if not primary or movement:
		return ""
	return "round" if weapon and weapon.kind == "throwing" else "repeat"


## `rounds`: the owner's "extra_rounds". `more`: what other items add (Abilities.more_charges).
func max_charges(stacks: int, rounds: int = 0, more: int = 0) -> int:
	var extra := charges_per_extra_copy * maxi(stacks - 1, 0) + (rounds if extra_round() == "round" else 0) + more
	return weapon.top(extra) if weapon else charges + extra


## Its entry in Player.ability_state when it is new, ready to use.
func new_state(top: int) -> Array:
	return [top, 0.0, top, 0.0, 0.0] if weapon else [top, 0.0, top]
