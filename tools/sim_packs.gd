extends Node
## Headless balance simulation of the item packs: how much damage a character does and how long they last as a run
## goes on, with the stat cards alone, with cards of every pack and with three times as many, and what each card of
## the harvest and the brink packs is worth by itself.
##
## A model, not a played game: the character hits the nearest enemies at its weapons' own pace (through Weapons.hit,
## so proc, attack speed and what a hit brings are real), casts and strafes when the cooldown lets it, slides and
## jumps after a strafe, and takes damage that grows with the difficulty. Items, effects, triggers, barriers and
## enemies are the game's own.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/sim_packs.gd [--all] [--only=id,id] [--why]
## --all adds the table of single cards (a few minutes); --why prints what dealt the damage in four heavy fights.

const DT := 1.0 / 60.0
const ALL_PACKS := ["base", "harvest", "brink", "arsenal", "requiem", "bastion", "relics", "vows", "chancery", "sideshow", "clockwork"]
const SECONDS := 30.0
const SEEDS := [11, 12, 13, 14, 15, 16, 17, 18]
const CHARACTERS := ["navij", "cyborg", "archer"]
## Minutes into a run, and the items somebody who opens what they can afford has by then.
const TIMES := {0: 0, 5: 7, 10: 14, 20: 28, 30: 42}
const EXTREME := 3
## Seconds between a weapon's attacks: the spear flies and comes back, the shotgun reloads, the bow is drawn.
const CADENCE := {"spear_throw": 1.6, "shotgun_blast": 1.1, "bow_shot": 1.15}
const PRIMARY := {"navij": "spear_throw", "cyborg": "shotgun_blast", "archer": "bow_shot"}
const SPELLS := {"navij": ["hand_bolt", "ghost_grasp"], "cyborg": [], "archer": ["hand_bolt"]}

var _world: World
var _frames := 0
var _dealt := 0.0
## Damage by what dealt it (the ability or the item), of the last fight.
var _by := {}


func _ready() -> void:
	Mods.load_all("client")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	Hooks.on("damage.after", func(ctx: Dictionary) -> void:
		if ctx.target.kind == "enemy":
			# What goes past a body's last health is no damage done.
			var done := maxf(float(ctx.amount) + minf(_world.enemies.hp[ctx.target.id], 0.0), 0.0)
			_dealt += done
			var source := str(ctx.tags.get("source", "?"))
			_by[source] = float(_by.get(source, 0.0)) + done)
	if "--why" in OS.get_cmdline_user_args():
		for minute: int in [10, 30]:
			for times: int in [1, EXTREME]:
				var items := _draw(["base", "harvest", "brink"], int(TIMES[minute]) * times, 11)
				var res := _fight("cyborg", minute, items, 11)
				var cards := items.keys().filter(func(id: String) -> bool: return Content.items[id].pack != "base")
				print("minute %d x%d: %s\n  dps %.0f, kills/min %.0f\n  %s" % [minute, times,
					cards.map(func(id: String) -> String: return "%s:%d" % [id, items[id]]), res.dps, res.kills, _by])
		get_tree().quit()
		return
	var only := ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
	if only == "":
		_over_a_run()
	if "--all" in OS.get_cmdline_user_args() or only != "":
		_each_card(only.split(",", false))
	get_tree().quit()


func _over_a_run() -> void:
	print("character | minute | items | stat cards: dps, kills/min, s alive | every pack: the same | three times as many")
	for character: String in CHARACTERS:
		for minute: int in TIMES:
			var n: int = TIMES[minute]
			var row := "%-8s | %2d | %2d" % [character, minute, n]
			for build: Array in [[["base"], n], [ALL_PACKS, n], [ALL_PACKS, n * EXTREME]]:
				var sum := {"dps": 0.0, "kills": 0.0, "alive": 0.0, "ms": 0.0}
				for s: int in SEEDS:
					var res := _fight(character, minute, _draw(build[0], build[1], s), s)
					for k: String in sum:
						sum[k] += float(res[k]) / SEEDS.size()
				row += " | %5.0f %4.0f %4.1f" % [sum.dps, sum.kills, sum.alive]
			print(row)


## Ten minutes in, on top of the same stat cards: what one copy and five copies of each card add.
func _each_card(only: PackedStringArray) -> void:
	print("\ncard | copies | for each character: damage, time alive, against the same items without it")
	var minute := 10
	var without := {}
	for character: String in CHARACTERS:
		without[character] = _average(character, minute, _draw(["base"], TIMES[minute], 1))
	for def: ItemDef in Content.items.values():
		if def.pack not in ["harvest", "brink"] or (not only.is_empty() and def.id not in only):
			continue
		for copies: int in [1, 5]:
			var row := "%-17s x%d" % [def.id, copies]
			for character: String in CHARACTERS:
				var items := _draw(["base"], TIMES[minute], 1)
				items[def.id] = copies
				var res := _average(character, minute, items)
				row += " | %s: %+4.0f%% %+4.0f%%" % [character,
					100.0 * (res.dps / maxf(without[character].dps, 1.0) - 1.0),
					100.0 * (res.alive / maxf(without[character].alive, 0.1) - 1.0)]
			print(row)


func _average(character: String, minute: int, items: Dictionary) -> Dictionary:
	var sum := {"dps": 0.0, "kills": 0.0, "alive": 0.0, "ms": 0.0}
	for s: int in SEEDS:
		var res := _fight(character, minute, items, s)
		for k: String in sum:
			sum[k] += float(res[k]) / SEEDS.size()
	return sum


## `count` cards out of chests: a pack by its chance, then a rarity by its weight (RarityDef.weight, the small chest's
## table) among those the pack has, then any card of it.
func _draw(packs: Array, count: int, seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 1000 + count
	var out := {}
	var weights := Content.pack_weights()
	var rarities: Dictionary = Content.map_objects.chest_small.rarities
	for i in count:
		var total := 0.0
		for pack: String in packs:
			total += float(weights[pack])
		var at := rng.randf() * total
		var chosen: String = packs[0]
		for pack: String in packs:
			at -= float(weights[pack])
			if at <= 0.0:
				chosen = pack
				break
		var by_rarity := {}
		for d: ItemDef in Content.items.values():
			if d.pack == chosen and d.chest_allowed and rarities.has(d.rarity):
				(by_rarity.get_or_add(d.rarity, []) as Array).append(d)
		var all := 0.0
		for id: String in by_rarity:
			all += float(rarities[id])
		var roll := rng.randf() * all
		var cards: Array = []
		for id: String in by_rarity:
			cards = by_rarity[id]
			roll -= float(rarities[id])
			if roll <= 0.0:
				break
		if not cards.is_empty():
			var id: String = (cards[rng.randi() % cards.size()] as ItemDef).id
			out[id] = int(out.get(id, 0)) + 1
	return out


func _fight(character: String, minute: int, items: Dictionary, seed_value: int) -> Dictionary:
	var p: Player = _world.players.get(1)
	if p == null:
		p = _world._create_player(1, "T1", false, Vector3.ZERO)
	_world.enemies.clear()
	_world.projectiles.clear()
	_world.item_triggers.clear()
	_world._delayed.clear()
	_world.events.clear()
	_world.rng.seed = seed_value
	p.alive = true
	p.effects.clear()
	p.clear_barriers()
	p.ability_state.clear()
	_world.set_character(p, character)
	for id: String in items:
		p.items[id] = int(p.items.get(id, 0)) + int(items[id])
	p.recompute_stats()
	p.hp = p.stats.max_health
	p.mana = float(p.stats.get("max_mana", 100.0))
	p.motor["grounded"] = true
	p.motor["slide_vel"] = Vector3.ZERO
	var ref := {"kind": "player", "id": 1}
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var difficulty := 1.0 + minute * 0.15
	var hp_mult := Dials.enemy_health_growth(difficulty)
	var crowd := 8 + minute / 2
	var attack := CADENCE[PRIMARY[character]] as float * 0.5
	var beam := 0.0
	var pulses := 0
	var hurt := 1.0
	var strafe := 2.0
	var casts := {}
	var lasted := SECONDS
	_dealt = 0.0
	_by.clear()
	var kills: int = _world.counters.kills
	var spent := 0
	var ticks := int(SECONDS / DT)
	for t in ticks:
		var now := t * DT
		# The crowd is made up twice a second: a blast that empties the ground is not followed by another at once.
		while t % 30 == 0 and _world.enemies.alive_count < crowd:
			var kind := "golem" if rng.randi() % 5 == 0 else "spider"
			var at := Vector3(rng.randf_range(-7.0, 7.0), 0.0, rng.randf_range(-14.0, -4.0))
			at.y = _world.level.height_at(at.x, at.z)
			_world.enemies.spawn(kind, at, {}, hp_mult)
		var near: Array = _world.enemies.nearest(p.position + Vector3(0, 0, -5.0), 40.0, 3)
		var cycle := fmod(now, 6.0)
		attack -= DT
		if character == "cyborg" and cycle < 4.0:
			# The beam until it is hot, then the shotgun.
			beam -= DT
			if beam <= 0.0 and not near.is_empty():
				var def: AbilityDef = Content.abilities.heat_beam
				beam = def.weapon.interval / p.attack_speed()
				_hit(ref, def, near[0], def.weapon.damage * def.weapon.ramp(pulses))
				pulses += 1
		elif attack <= 0.0 and not near.is_empty():
			pulses = 0
			var def: AbilityDef = Content.abilities[PRIMARY[character]]
			attack = float(CADENCE[def.id]) / p.attack_speed()
			var amount := def.weapon.damage * (def.weapon.pellets if def.weapon.kind == "shotgun" else 1)
			_hit(ref, def, near[0], amount * (0.7 if def.weapon.kind == "shotgun" else 1.0))
			# A spear goes through, an arrow pierces, the pellets spread.
			if near.size() > 1:
				_hit(ref, def, near[1], amount * (0.3 if def.weapon.kind == "shotgun" else 1.0))
		for id: String in SPELLS[character]:
			casts[id] = float(casts.get(id, 0.0)) - DT
			var spell: AbilityDef = Content.abilities[id]
			if casts[id] <= 0.0 and p.mana >= spell.mana_cost and not near.is_empty():
				casts[id] = maxf(spell.cooldown, 2.0)
				p.ability_state[id] = [0, casts[id], 1]
				p.mana -= spell.mana_cost
				_aim(p, _world.enemies.pos[near[0]] + Vector3.UP * 0.5)
				spell.use.call(_world, ref, 1)
				Hooks.emit("ability.used", {"world": _world, "caster": ref, "ability": id, "stacks": 1})
			elif p.ability_state.has(id):
				# What return_spring takes off the cooldown counts here too.
				casts[id] = minf(casts[id], float(p.ability_state[id][1]))
				p.ability_state[id][1] = casts[id]
		# A strafe, the slide out of it, a jump and the landing, every few seconds.
		strafe -= DT
		var dash: AbilityDef = Content.abilities.dash
		if p.ability_state.has("dash"):
			strafe = minf(strafe, float(p.ability_state.dash[1]) + 2.0)
		if strafe <= 0.0 and p.mana >= dash.mana_cost:
			strafe = 5.0
			p.ability_state["dash"] = [0, dash.cooldown, 1]
			p.mana -= dash.mana_cost
			Hooks.emit("ability.used", {"world": _world, "caster": ref, "ability": "dash", "stacks": 1})
		if p.ability_state.has("dash"):
			p.ability_state.dash[1] = float(p.ability_state.dash[1]) - DT
		var since := 5.0 - strafe
		p.motor["slide_vel"] = Vector3(6.0, 0.0, 0.0) if since < 1.0 else Vector3.ZERO
		p.motor["grounded"] = not (since >= 1.0 and since < 1.8)
		p.velocity = Vector3(10.0, 0.0, 0.0) if since < 1.0 else Vector3.ZERO
		p.mana = minf(p.mana + float(p.stats.get("mana_regen", 1.0)) * DT, float(p.stats.get("max_mana", 100.0)))
		# What the enemies round do to the player, twice a second.
		hurt -= DT
		if hurt <= 0.0 and not near.is_empty():
			hurt = 0.5
			p.motor["invuln_time"] = maxf(float(p.motor.get("invuln_time", 0.0)) - 0.5, 0.0)
			Combat.deal(_world, {"kind": "enemy", "id": near[0]}, ref, 5.0 * difficulty, "physical")
		if not p.alive:
			lasted = minf(lasted, now)
			p.alive = true
			p.hp = p.stats.max_health
		var start := Time.get_ticks_usec()
		_world.run_time += DT
		_world.tick += 1
		Hooks.emit("run.tick", {"world": _world, "delta": DT, "time": _world.run_time})
		p._step_effects(DT)
		p._step_barriers(DT)
		p.hp = minf(p.hp + float(p.stats["health_regen"]) * DT, p.stats["max_health"])
		_world._run_delayed(DT)
		if t % NetConst.ENEMY_TICK_EVERY == 0:
			_world.enemies.step(DT * NetConst.ENEMY_TICK_EVERY)
			_world.projectiles.step(DT * NetConst.ENEMY_TICK_EVERY)
		spent += Time.get_ticks_usec() - start
		_world.events.clear()
	return {"dps": _dealt / SECONDS, "kills": (_world.counters.kills - kills) * 60.0 / SECONDS, "alive": lasted,
		"ms": spent / 1000.0 / ticks}


func _hit(ref: Dictionary, def: AbilityDef, slot: int, amount: float) -> void:
	var body := {"kind": "enemy", "id": slot}
	if _world.ref_alive(body):
		Weapons.hit(_world, ref, def, body, amount, Vector3(0, 0, -1))


func _aim(p: Player, at: Vector3) -> void:
	var d: Vector3 = at - _world.ref_aim({"kind": "player", "id": p.peer_id}).origin
	p.yaw = atan2(-d.x, -d.z)
	p.pitch = atan2(d.y, Vector2(d.x, d.z).length())
