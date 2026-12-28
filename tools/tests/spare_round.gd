extends Node
## The card "spare_round" and its stat "extra_rounds": one more spear for the spearman, a weaker shot that follows by
## itself for the others, whose hits set off less, and about the same gain for every character.
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/spare_round.gd

const Hex := preload("res://mods/core/hex.gd")
const SKY := Vector3(0.0, 300.0, 0.0)
const DT := 1.0 / 60.0
const HEALTH := 100000.0
## Seconds of steady fire that the gain is measured over.
const FIGHT := 40.0
const PRIMARY := {"navij": "spear_throw", "cyborg": "shotgun_blast", "archer": "bow_shot", "hex": "twin_guns"}

var _world: World
var _frames := 0
var _failed := 0
var _peers := 1


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("client")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)
	_world.ready_peers[1] = true  # events are only kept for someone


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	for check: Callable in [_check_spear, _check_repeat, _check_projectile, _check_limits, _check_texts, _check_gain, _check_look]:
		await check.call()
		_world.enemies.clear()
		_world.projectiles.clear()
		_world.events.clear()
	print("[test] spare_round: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_spear() -> void:
	var p := _player("navij")
	_check("the spearman has one spear", p.ability_state["spear_throw"].slice(0, 3), [1, 0.0, 1])
	_give(p, 2)
	_check("two cards are two more, ready", p.ability_state["spear_throw"].slice(0, 3), [3, 0.0, 3])
	_check("... and nothing repeats", Abilities.repeats(Content.abilities.spear_throw, p.stats), [] as Array[float])
	_check("... nor holds the ghost hand more", p.ability_state["hand_bolt"][2], 1)
	p.items.erase("spare_round")
	p.recompute_stats()
	_check("... gone with the cards", p.ability_state["spear_throw"].slice(0, 3), [1, 0.0, 1])


func _check_repeat() -> void:
	var p := _player("hex")
	_give(p, 1)
	var target := _enemy(p, 10.0)
	_tick(p, ["twin_guns"])
	_check("the first shot is at once", _lost(target), 5.0)
	_run(p, 0.12)
	_check("the second follows before the next could, weaker", is_equal_approx(_lost(target), 7.0), true)
	_check("the others see both", _world.events.filter(func(e: Array) -> bool: return e[0] == "shot").size(), 2)
	var procs := []
	var count := func(ctx: Dictionary) -> void: procs.append([snappedf(ctx.proc, 0.001), ctx.attacker])
	Hooks.on("damage.after", count)
	_run(p, 0.2)
	_tick(p, ["twin_guns"])
	_run(p, 0.12)
	Hooks.off("damage.after", count)
	_check("its hit sets off less, and is its owner's like any other", procs, [[snappedf(Hex.GUN_PROC, 0.001), _ref(p)], [snappedf(Hex.GUN_PROC * 0.4, 0.001), _ref(p)]])
	_tick(p, ["rail_shot"])
	_world.events.clear()
	_run(p, 1.0)
	_check("the other abilities do not repeat",
		_world.events.filter(func(e: Array) -> bool: return e[0] == "shot").size(), 1)
	_run(p, 0.3)
	var before := _lost(target)
	_tick(p, ["twin_guns"])
	Effects.apply(_world, {"kind": "none", "id": 0}, _ref(p), "stun", 1.0)
	_run(p, 0.12)
	_check("a stunned hand does not go on", snappedf(_lost(target) - before, 0.1), 5.0)


## What a spell throws (the mage's orb is one) carries the share with it.
func _check_projectile() -> void:
	var p := _player("hex")
	var ref := _ref(p).merged({"share": 0.5})
	_world.projectiles.spawn("fireball", ref, p.eye(), Vector3.FORWARD, 40.0, {"proc": 0.8})
	var last: int = _world.projectiles.count - 1
	_check("a projectile keeps the share", [_world.projectiles.damage[last], _world.projectiles.data[last].proc], [20.0, 0.4])
	_check("... and is its owner's", _world.projectiles.owner[last], _world.encode_ref(_ref(p)))


func _check_limits() -> void:
	var stats := {"extra_rounds": 3.0}
	var guns: AbilityDef = Content.abilities.twin_guns
	for speed: float in [1.0, 4.0]:
		var waits := Abilities.repeats(guns, stats, speed)
		_check("three repeats end before the next shot at speed %d" % speed,
			[waits.size(), waits[2] < guns.cooldown / speed], [3, true])
	_check("slow weapons repeat quickly too", Abilities.repeats(Content.abilities.shotgun_blast, stats)[0], Abilities.REPEAT_DELAY)
	_check("there is an end to it", Abilities.repeats(guns, {"extra_rounds": 99.0}).size(), Abilities.MAX_REPEATS)
	_check("no cards, no repeats", Abilities.repeats(guns, {}).size(), 0)


func _check_texts() -> void:
	var def: ItemDef = Content.items.spare_round
	_check("the short text has the numbers", Describe.short(def, 1),
		"Ещё одно копьё, а у остальных повторный выстрел на 40% урона.\nЗаряды основной атаки +1 · Регенерация маны +0.3/с")
	_check("the spear's tip counts it", "Обойма 3" in Describe.ability_stats(Content.abilities.spear_throw, 1, 1.0, 2), true)
	_check("the guns' tip tells of it", "Повторные выстрелы: 2 по 40% урона"
		in Describe.ability_stats(Content.abilities.twin_guns, 1, 1.0, 2), true)


## A client draws the shot that follows too, and tells its look apart.
func _check_look() -> void:
	var p := _player("hex")
	_give(p, 2)
	var guns: AbilityDef = Content.abilities.twin_guns
	var usual := guns.play
	var shown: Array[bool] = []
	guns.play = func(q: Player) -> void: shown.append(q.repeating)
	p.show_ability(guns)
	await get_tree().create_timer(0.4).timeout
	guns.play = usual
	_check("a shot and the two that follow are drawn", shown, [false, true, true] as Array[bool])


## Holds the button on one body and compares the damage. "About the same" for the first copies.
func _check_gain() -> void:
	for character: String in PRIMARY:
		var gains: Array[float] = []
		var plain := 0.0
		for copies: int in 4:
			var dealt := _fight(character, copies)
			if copies == 0:
				plain = dealt
			else:
				gains.append(snappedf((dealt / plain - 1.0) * 100.0, 1.0))
		print("  %s: %.1f a second, with 1, 2, 3 cards +%s%%" % [character, plain / FIGHT, gains])
		_check("%s gains 30 to 60%% from the first" % character, gains[0] >= 30.0 and gains[0] <= 60.0, true)
		_check("... and more from each further", gains[0] < gains[1] and gains[1] < gains[2], true)


func _fight(character: String, copies: int) -> float:
	_world.enemies.clear()
	var p := _player(character)
	_give(p, copies)
	var target := _enemy(p, 6.0)
	var place: Vector3 = _world.enemies.pos[target]
	var def: AbilityDef = Content.abilities[PRIMARY[character]]
	for i in roundi(FIGHT / DT):
		# A drawn weapon shoots when let go: the bow at full draw, the spear after an ordinary wind-up.
		var s: Array = p.ability_state[def.id]
		var let_go := def.weapon != null and def.weapon.charge_time > 0.0 and float(s[WeaponDef.GAUGE]) >= (
			0.999 if def.weapon.kind == "bow" else 0.05)
		_tick(p, [] if let_go else [def.id])
		_world.enemies.pos[target] = place
		_world.enemies.vel[target] = Vector3.ZERO
	return HEALTH - _world.enemies.hp[target]


func _player(character: String) -> Player:
	_peers += 1
	var p := _world._create_player(_peers, "T%d" % _peers, false, SKY + Vector3(_peers % 5 * 40.0, 0.0, 0.0))
	_world.set_character(p, character)
	p.recompute_stats()
	p.stats["crit_chance"] = 0.0
	return p


func _give(p: Player, copies: int) -> void:
	if copies > 0:
		p.items["spare_round"] = copies
	p.recompute_stats()
	p.stats["crit_chance"] = 0.0


func _ref(p: Player) -> Dictionary:
	return {"kind": "player", "id": p.peer_id}


func _enemy(p: Player, dist: float) -> int:
	var slot := _world.enemies.spawn("spider", p.position, {}, 100.0)
	_world.enemies.max_hp[slot] = HEALTH
	_world.enemies.hp[slot] = HEALTH
	_world.enemies.pos[slot] = p.eye() + Vector3(0.0, -0.35, -dist)
	_world.enemies.vel[slot] = Vector3.ZERO
	return slot


func _lost(slot: int) -> float:
	return snappedf(HEALTH - _world.enemies.hp[slot], 0.1)


## A tick of the server; the player stays where it is.
func _tick(p: Player, pressed: Array) -> void:
	var at := p.position
	p.last_received_seq += 1
	p.input_queue.append([p.last_received_seq, 0.0, 0.0, p.yaw, p.pitch, 0,
		pressed.map(func(id: String) -> int: return Abilities.index_of(id)), 0])
	p.server_tick(DT)
	p.stats["crit_chance"] = 0.0
	p.mana = float(p.stats.max_mana)
	_world.run_time += DT
	_world._run_delayed(DT)
	_world.projectiles.step(DT)
	_world.thrown.step(DT)
	p.position = at
	p.velocity = Vector3.ZERO


func _run(p: Player, seconds: float, pressed: Array = []) -> void:
	for i in roundi(seconds / DT):
		_tick(p, pressed)


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
