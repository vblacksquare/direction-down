class_name Weapons
## Server: what an attack with a weapon of a class does (WeaponDef). Used for every ability with a `weapon` that has
## no `use` of its own; a `use` of a mod can call these too. `level` everywhere: the copies of what grants the ability,
## which is what a `use` is told as its stacks (AbilityDef.weapon_damage).


static func use(world: World, caster: Dictionary, def: AbilityDef, level: int = 1) -> void:
	match def.weapon.kind:
		"throwing":
			_throw(world, caster, def, level)
		"shotgun":
			_blast(world, caster, def, level)
		"bow":
			_loose(world, caster, def, level)
		"beam":
			_burn(world, caster, def, level)


## It leaves the hand a moment after the click (or after the button is let go, with a charge), aimed where the player
## looks then. A dash or a stun in between does not stop it.
static func _throw(world: World, caster: Dictionary, def: AbilityDef, level: int) -> void:
	var p: Player = world.players.get(caster.id) if caster.kind == "player" else null
	if p == null:
		return
	var w := def.weapon
	var charge := float(p.drawn.get(def.id, 0.0)) if w.charge_time > 0.0 else 0.0
	var state: Array = p.ability_state.get(def.id, [])
	var release := w.throw_time if state.is_empty() or w.charge_time <= 0.0 else w.leaves_in(state)
	var met := [0]  # bodies hit so far; an array, for the function to count in
	world.after(release / p.attack_speed(), func() -> void:
		# Looked up again, not captured: the player may have left and its node be freed by then.
		if world.ref_alive(caster):
			world.thrown.launch(world.players[caster.id], def.id, w.projectile, func(body: Dictionary, dir: Vector3) -> Dictionary:
				var about := {"charge": charge, "nth": met[0], "position": world.ref_pos(body)}
				met[0] += 1
				return hit(world, caster, def, body, def.weapon_damage(world.stat_level(caster, def.id, "damage", level), world.ref_stats(caster)), dir, 1.0, about), charge))


## All pellets go at once. Those that meet the same body are one hit: one number, one roll for a crit.
static func _blast(world: World, caster: Dictionary, def: AbilityDef, level: int) -> void:
	var w := def.weapon
	world.counters.shots += 1
	var aim := world.ref_aim(caster)
	var ends: Array[Vector3] = []
	var met: Dictionary = {}  # World.encode_ref -> [body, pellets]
	for dir in cone(aim.dir, w.spread, w.pellets, world.rng.randf() * TAU):
		var ray := world.shot_ray(caster, aim.origin, dir, def.weapon_reach(level))
		ends.append(ray.position)
		world.objects.strike_ray(world.players.get(caster.id) if caster.kind == "player" else null, aim.origin, ray.position)
		if ray.body.kind != "none":
			var key := world.encode_ref(ray.body)
			if not met.has(key):
				met[key] = [ray.body, 0]
			met[key][1] += 1
	world.push_event(["pellets", caster.id, aim.origin, ends])
	for entry: Array in met.values():
		var share := float(entry[1]) / w.pellets
		hit(world, caster, def, entry[0], def.weapon_damage(world.stat_level(caster, def.id, "damage", level), world.ref_stats(caster)) * entry[1], aim.dir, share)


## Directions spread evenly over a cone, turned about its axis by `turn`: a shot is never all to one side.
static func cone(dir: Vector3, half_angle: float, count: int, turn: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var side := dir.cross(Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT).normalized()
	var up := side.cross(dir)
	for i in count:
		var r := tan(deg_to_rad(half_angle)) * sqrt((i + 0.5) / count)
		var a := turn + i * 2.399963  # the golden angle
		out.append((dir + (side * cos(a) + up * sin(a)) * r).normalized())
	return out


static func _loose(world: World, caster: Dictionary, def: AbilityDef, level: int) -> void:
	var w := def.weapon
	var p: Player = world.players.get(caster.id) if caster.kind == "player" else null
	var drawn := float(p.drawn.get(def.id, 1.0)) if p else 1.0
	var power := w.power(drawn)
	var aim := world.ref_aim(caster)
	var arrow: ProjectileDef = Content.projectiles[w.projectile]
	var target: Vector3 = world.shot_ray(caster, aim.origin, aim.dir, ThrownWeapons.AIM_RANGE).position
	world.counters.shots += 1
	world.projectiles.spawn(w.projectile, caster, aim.origin,
		ThrownWeapons.launch_velocity(aim.origin, target, arrow, arrow.speed * power), def.weapon_damage(world.stat_level(caster, def.id, "damage", level), world.ref_stats(caster)) * power,
		{"pierce": w.pierce if drawn >= 1.0 else 0, "proc": w.proc,
			"tags": {"source": def.id, "weapon": w.kind, "push_share": drawn}})


## One pulse of the beam.
static func _burn(world: World, caster: Dictionary, def: AbilityDef, level: int) -> void:
	var w := def.weapon
	var aim := world.ref_aim(caster)
	var ray := world.shot_ray(caster, aim.origin, aim.dir, def.weapon_reach(level))
	var p: Player = world.players.get(caster.id) if caster.kind == "player" else null
	world.objects.strike_ray(p, aim.origin, ray.position)
	world.push_event(["beam", caster.id, Abilities.index_of(def.id), ray.position])
	var pulses := 0
	if p:
		var target: int = world.encode_ref(ray.body) if ray.body.kind != "none" else 0
		var gap := world.run_time - float(p.beam_target[2])
		if target != 0 and target == p.beam_target[0] and gap <= w.interval / p.attack_speed() * 1.5 + 0.05:
			pulses = int(p.beam_target[1]) + 1
		p.beam_target = [target, pulses, world.run_time]
	if ray.body.kind != "none":
		hit(world, caster, def, ray.body, def.weapon_damage(world.stat_level(caster, def.id, "damage", level), world.ref_stats(caster)) * w.ramp(pulses), aim.dir)


## Deals a weapon's damage and what comes with it (its push too, EnemyShoves). push: the share of the weapon that met
## this body, for its knock and lift. about: what WeaponDef.on_hit
## is told besides Combat.deal's result, which this returns.
static func hit(world: World, caster: Dictionary, def: AbilityDef, body: Dictionary, amount: float, dir: Vector3,
		push: float = 1.0, about: Dictionary = {}) -> Dictionary:
	var w := def.weapon
	var tags := {"source": def.id, "weapon": w.kind, "dir": dir, "push_share": push}
	if about.has("charge"):
		tags["charge"] = about.charge
	var res := Combat.deal(world, caster, body, amount, w.damage_type, w.proc, tags)
	if res.is_empty() or res.evaded:
		return res
	res.merge(about)
	if w.on_hit.is_valid():
		w.on_hit.call(world, caster, body, res)
	return res
