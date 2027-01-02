extends Node
## The numbers in the tips of inborn abilities (AbilityDef.facts and the weapon's own). Every one is used on enemies, and
## every blow it deals has to be among the numbers its tip lists, so a damage nobody wrote down, or a stale one, fails
## here. Then the same numbers with a hero's damage bonus, as a run shows them. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/ability_numbers.gd

const SKY := Vector3(0.0, 300.0, 0.0)
const DT := 1.0 / 60.0
## Abilities without a zone that work on the ground under whoever uses them.
const ON_GROUND := ["ignition", "blood_sea"]

var _world: World
var _frames := 0
var _failed := 0
var _peers := 1
## What the player under test has dealt: the amounts before the target's defences.
var _dealt: Array[float] = []
## The stats of the last player that used an ability.
var _stats: Dictionary = {}


func _ready() -> void:
	# The tips name the keys, which reads the settings.
	Net.args["settings"] = "user://ability_numbers.cfg"
	Settings.load_file()
	Mods.load_all("server")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)
	_world.ready_peers[1] = true
	Hooks.on("damage.before", func(ctx: Dictionary) -> void:
		if ctx.attacker.kind == "player" and ctx.attacker.id == _peers:
			_dealt.append(ctx.amount), -100)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	var items := _inborn()
	_check("there are inborn abilities of every character", items.size() >= 13, true)
	for item: ItemDef in items:
		_check_ability(item)
		_world.enemies.clear()
		_world.projectiles.clear()
		_world.events.clear()
	_check_turrets()
	_check_bonus()
	print("[test] ability_numbers: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## The items a character starts with, and the other innate ones, that grant an ability.
func _inborn() -> Array[ItemDef]:
	var ids: Dictionary = {}
	for hero: CharacterDef in Content.characters.values():
		ids.merge(hero.items)
	for item: ItemDef in Content.items.values():
		if item.rarity == "innate":
			ids[item.id] = 1
	var out: Array[ItemDef] = []
	for id: String in ids:
		var item: ItemDef = Content.items.get(id)
		if item and item.ability != "" and item.variant_of == "":  # those are dead_star.gd's
			out.append(item)
	return out


func _check_ability(item: ItemDef) -> void:
	var def: AbilityDef = Content.abilities[item.ability]
	var listed := def.damages()
	var text := " ".join(Describe.ability_stats(def, 1))
	_check("%s: the tip tells its numbers" % def.id, text != "", true)
	if not def.choices.is_empty():
		return  # a turret for the guns' button: _check_turrets
	_dealt.clear()
	if def.weapon and def.weapon.charge_time > 0.0:
		_use(item, def, def.weapon.charge_time + 0.6)
		if def.weapon.kind == "throwing":
			_use(item, def, DT)
	else:
		_use(item, def, 0.6 if def.hold else DT)
	if _dealt.is_empty():
		_check("%s deals nothing and lists no damage" % def.id, listed, [] as Array[float])
		return
	var wrong: Array = []
	if def.weapon and def.weapon.kind == "beam":
		# It grows the longer it stays on one body: the first pulse is the number, with what the wielder's stats add.
		if not is_equal_approx(_dealt.min(), def.weapon.damage_of(_stats)):
			wrong.append(_dealt.min())
		listed = [def.weapon.damage / def.weapon.interval]
	else:
		for amount in _dealt:
			var known := listed.any(func(v: float) -> bool:
				# Several pellets in one body are one blow.
				var times := amount / v
				return is_equal_approx(times, 1.0) or def.weapon != null and def.weapon.pellets > 1 \
					and is_equal_approx(times, roundf(times)) and times <= def.weapon.pellets)
			if not known and amount not in wrong:
				wrong.append(amount)
	_check("%s: every blow is among %s" % [def.id, listed], wrong, [])
	for v: float in listed:
		_check("%s: %s is in the tip" % [def.id, Describe.number(v)], Describe.number(snappedf(v, 0.1)) in text, true)


## A fresh player with this item alone uses its ability on an enemy in front and one beside that one, holding the key
## for `seconds`.
func _use(item: ItemDef, def: AbilityDef, seconds: float) -> void:
	_world.enemies.clear()
	_world.projectiles.clear()
	_peers += 1
	var at := SKY + Vector3(_peers % 5 * 60.0, 0.0, 0.0)
	if def.zone > 0.0 or def.id in ON_GROUND:
		at = Vector3(0.0, _world.level.height_at(0.0, 0.0), 0.0)
	var p := _world._create_player(_peers, "T%d" % _peers, false, at)
	p.items = {item.id: 1}
	p.recompute_stats()
	p.stats["crit_chance"] = 0.0
	p.mana = float(p.stats.max_mana)
	_stats = p.stats.duplicate()
	var where := p.eye() + Vector3(0.0, -0.35, -2.2)
	if def.zone > 0.0:
		p.pitch = -0.25
		where = _world.zone_point({"kind": "player", "id": p.peer_id}, def.reach) + Vector3(1.0, 0.0, 0.0)
	var slots: Array[int] = []
	for offset: Vector3 in [Vector3.ZERO, Vector3(3.0, 0.0, -1.0)]:
		var slot := _world.enemies.spawn("spider", where + offset, {}, 100.0)
		_world.enemies.hp[slot] = 100000.0
		slots.append(slot)
	var held := roundi(seconds / DT)
	for tick in held + roundi(3.0 / DT):
		for i in slots.size():
			_world.enemies.pos[slots[i]] = where + [Vector3.ZERO, Vector3(3.0, 0.0, -1.0)][i]
			_world.enemies.vel[slots[i]] = Vector3.ZERO
		_tick(p, [def.id] if tick < held else [])


func _tick(p: Player, pressed: Array) -> void:
	var at := p.position
	p.last_received_seq += 1
	p.input_queue.append([p.last_received_seq, 0.0, 0.0, p.yaw, p.pitch, 0,
		pressed.map(func(id: String) -> int: return Abilities.index_of(id)), 0])
	p.server_tick(DT)
	p.stats["crit_chance"] = 0.0
	_world._run_delayed(DT)
	_world.run_time += DT
	_world.tick += 1
	if _world.tick % 2 == 0:
		_world.projectiles.step(DT * 2.0)
		_world.thrown.step(DT * 2.0)
	p.position = at
	p.velocity = Vector3.ZERO


## The ultimate changes what the guns deal: its tip has to tell the blow of every turret.
func _check_turrets() -> void:
	var def: AbilityDef = Content.abilities["overrun"]
	for choice in def.choices.size():
		_world.enemies.clear()
		_peers += 1
		var p := _world._create_player(_peers, "T%d" % _peers, false, SKY)
		p.items = {"hex_guns": 1, "hex_overrun": 1}
		p.recompute_stats()
		p.stats["crit_chance"] = 0.0
		p.mana = float(p.stats.max_mana)
		p.last_choice["overrun"] = choice
		_tick(p, ["overrun"])
		var slot := _world.enemies.spawn("spider", SKY, {}, 100.0)
		_world.enemies.hp[slot] = 100000.0
		_world.enemies.pos[slot] = p.eye() + Vector3(0.0, -0.35, -10.0)
		_dealt.clear()
		for i in roundi(0.5 / DT):
			_world.enemies.vel[slot] = Vector3.ZERO
			_tick(p, ["twin_guns"])
		var listed := def.damages()
		var flies: bool = def.choices[choice].id == "mortar"  # its shell is hex_kit.gd's
		_check("the blow of the %s is in the ultimate's tip (%d dealt)" % [def.choices[choice].id, _dealt.size()],
			[_dealt.size() > 0 or flies, _dealt.all(func(v: float) -> bool: return v in listed)], [true, true])


func _check_bonus() -> void:
	var def: AbilityDef = Content.abilities["spear_throw"]
	var hero := {"damage_pct": 10.0}
	var tip := HoverTip.of_ability(def, {"spear": 1}, hero)
	_check("a run adds the hero's bonus to every blow", ["66" in tip.stats[1], "44" in " ".join(tip.stats),
		"22" in " ".join(tip.stats)], [true, true, true])
	_check("the menu shows the blow as it is", "60" in " ".join(HoverTip.of_ability(def, {"spear": 1}).stats), true)
	Dials.set_value("player_damage", 2.0, "test")
	_check("and the dial counts", "120" in " ".join(HoverTip.of_item(Content.items["spear"], 1, "", {"damage_pct": 0.0}).stats), true)
	Dials.clear("test")


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
