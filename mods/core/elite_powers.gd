extends RefCounted
## What the elites added in API 1.30 do, each through an item of its own, so any modifier (a mod's too) that carries the
## item behaves the same way, with the numbers of the item (ItemDef.value). Every power changes what a player does:
## where they stand, whom they kill first, when they shoot. None takes away control: nothing stuns, and every blow is
## either shown on the ground before it lands or comes from the player's own shot into a raised mirror.

## Bodies a split leaves (split_core) are this far from where the first fell, metres.
const SPLIT_SPREAD := 0.9
## Mending reaches at most so many at once.
const MEND_MOST := 8
## Frost patches lying on the map at once, how soon one bites after it is laid, how often it is looked at, how far up
## from it feet still stand in it, and what it does while they do.
const RIME_MOST := 80
const RIME_STEP := 1.6
const RIME_ARM := 0.6
const RIME_EVERY := 0.5
const RIME_HIGH := 0.8
const RIME_DAMAGE := 2.0
const RIME_STACKS := 2
## A blink is taken only from this far off, to this near beside its target, metres.
const BLINK_FROM := 7.0
const BLINK_TO := 38.0
const BLINK_BESIDE := 2.4
## A mirror turns away what comes within this half angle of where it faces, degrees; what it sends back is at most this
## share of the shooter's full health, no more often than this.
const MIRROR_ANGLE := 70.0
const MIRROR_MOST := 0.06
const MIRROR_GAP := 0.5
## How often an enemy under an elite's power is looked at (ItemTriggers.TICK), and how often a tether is told of again.
const STEP := 0.25
const TETHER_EVERY := 1.0

var api: ModApi
## [position, born, until, radius] each.
var _patches: Array = []
var _rime_wait := 0.0


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	api.vfx({"id": "elite_rime", "play": EliteFeatures.play_rime})
	api.vfx({"id": "elite_step", "play": EliteFeatures.play_step})
	api.vfx({"id": "elite_mended", "play": EliteFeatures.play_mended})
	_attacks()
	_items()
	api.on("enemy.killed", _on_killed)
	api.on("damage.before", _on_blow)
	api.on("run.tick", _on_tick)
	api.on("level.changed", _on_left)
	api.on("run.started", _on_left)


func _attacks() -> void:
	api.enemy_attack({"id": "elite_grasp", "shape": "circle", "radius": 9.0, "damage": 6.0, "damage_type": "magical",
		"windup": 1.4, "recover": 0.5, "cooldown": 9.0, "min_range": 3.0, "max_range": 11.0, "knock": -15.0,
		"knock_up": 4.0, "grows": false, "reach_up": 9.0, "warn_sound": "grabber_warn", "hit_sound": "grabber_snap"})
	# Where an elite is about to step out: cast by hand, under the player it goes for.
	api.enemy_attack({"id": "elite_blink", "shape": "circle", "radius": 2.2, "damage": 14.0, "damage_type": "magical",
		"windup": 1.0, "recover": 0.3, "grows": false, "warn_sound": "guardian_warn_crack", "hit_sound": "keeper_flare"})
	# Cast by nobody where a bloated one fell; its size is that of the body.
	api.enemy_attack({"id": "elite_burst", "shape": "circle", "radius": 2.4, "damage": 30.0, "damage_type": "physical",
		"windup": 1.3, "knock": 9.0, "knock_up": 4.0, "shove": true, "warn_sound": "army_lob",
		"hit_sound": "rocket_blast"})


func _items() -> void:
	var item := func(d: Dictionary) -> void:
		d.merge({"rarity": "yellow", "hidden": true})
		api.item(d)
	item.call({"id": "split_core", "values": {"count": [3.0, 1.0, "#"], "health": [35.0, 0.0, "%"],
		"size": [60.0, 0.0, "%"]}})
	item.call({"id": "mend_gland", "values": {"every": [4.0, 0.0], "heal": [12.0, 4.0, "%"],
		"radius": [10.0, 0.0]}, "triggers": {"tick": _mend}})
	item.call({"id": "grasp_coil", "enemy_attacks": ["elite_grasp"]})
	item.call({"id": "rime_heart", "values": {"radius": [1.9, 0.0], "life": [6.0, 2.0]}, "triggers": {"tick": _rime}})
	item.call({"id": "flicker_shard", "values": {"every": [7.0, 0.0]}, "triggers": {"tick": _flicker}})
	item.call({"id": "mirror_shell", "values": {"up": [4.0, 0.0], "down": [3.0, 0.0], "cut": [65.0, 0.0, "%"],
		"back": [25.0, 0.0, "%"], "near": [5.0, 0.0]}, "triggers": {"tick": _mirror}})
	item.call({"id": "bloat_sac", "enemy_attacks": []})
	item.call({"id": "leech_maw", "values": {"reach": [11.0, 0.0], "drain": [10.0, 3.0], "heal": [2.0, 0.0, "%"]},
		"triggers": {"tick": _leech}})


## Whether the enemy in the slot may use a power now: there, in the world, not held by a stun, and against the players.
func _able(world: World, i: int) -> bool:
	var e := world.enemies
	return e.alive[i] == 1 and e.appearing[i] <= 0.0 and e.fx_stun[i] == 0 and not world.enemies_frozen \
		and not e.sides.is_ally(i)


## The living players the enemy may go for, [peer, position] each.
func _foes(world: World, i: int) -> Array:
	return world.enemies.sides.aimed(i, world.alive_player_targets())


func _on_left(_ctx: Dictionary) -> void:
	_patches.clear()
	_rime_wait = 0.0


# --- Splitting and bursting: what a death leaves ---

func _on_killed(ctx: Dictionary) -> void:
	var world: World = ctx.world
	var e := world.enemies
	var slot: int = ctx.enemy
	var held: Dictionary = e.items[slot]
	if held.has("split_core"):
		var core: ItemDef = Content.items["split_core"]
		var stacks := int(held["split_core"])
		var health := Dials.enemy_health_growth(world.difficulty) * core.value("health", stacks) / 100.0
		world.after(0.15, _split.bind(world, str(ctx.def_id), e.pos[slot], int(core.value("count", stacks)), health,
			core.value("size", stacks) / 100.0, e.paced.has(slot)))
	if held.has("bloat_sac"):
		world.after(0.05, _burst.bind(world, e.pos[slot], e.scale_of(slot)))


## `paced`: the one that split was sent by the waves, so its pieces pay as it did.
func _split(world: World, def_id: String, at: Vector3, count: int, health: float, size: float, paced: bool) -> void:
	var e := world.enemies
	var turn := world.rng.randf() * TAU
	for k in count:
		if world.run_over or e.hostile_count() >= world.director.max_enemies:
			return
		var spot := world.level.clamp_inside(at + Vector3(SPLIT_SPREAD, 0.0, 0.0).rotated(Vector3.UP,
			turn + TAU * k / count))
		var i := e.spawn(def_id, spot, {}, health)
		if i >= 0:
			e.set_body(i, size, 1.0)
			e.hp[i] = e.max_hp[i]
			if paced:
				e.paced[i] = true


func _burst(world: World, at: Vector3, size: float) -> void:
	if not world.run_over:
		# On the ground under it, also when it died in the air or up a wall.
		at.y = world.level.height_at(at.x, at.z)
		world.enemy_attacks.cast(Content.enemy_attacks["elite_burst"], -1, at, size)


# --- Mending ---

func _mend(t: ItemTriggers.Trigger) -> void:
	var world := t.world
	var e := world.enemies
	var i: int = t.owner.id
	var mem: Dictionary = e.memories[i]
	var due: float = mem.get_or_add("elite_mend", world.run_time + t.value("every"))
	if world.run_time < due or not _able(world, i):
		return
	mem["elite_mend"] = world.run_time + t.value("every")
	var healed := false
	for j in e.nearest(e.pos[i], t.value("radius"), MEND_MOST, [i], true):
		if e.sides.side[j] != e.sides.side[i] or e.hp[j] >= e.max_hp[j] or not e.def_of(j).boss.is_empty():
			continue
		world.ref_heal({"kind": "enemy", "id": j}, e.max_hp[j] * t.value("heal") / 100.0, t.owner, "elite_mend")
		world.push_event(["vfx", "elite_mended", e.center_of(j), {"radius": e.radius_of(j)}])
		healed = true
	if healed:
		e.tell_elite(i, "mend", t.value("radius"))


# --- Frost ---

func _rime(t: ItemTriggers.Trigger) -> void:
	var world := t.world
	var e := world.enemies
	var i: int = t.owner.id
	if not _able(world, i) or _patches.size() >= RIME_MOST:
		return
	var p := e.pos[i]
	var mem: Dictionary = e.memories[i]
	var last: Vector3 = mem.get("elite_rime", Vector3.INF)
	if last.is_finite() and Vector2(p.x - last.x, p.z - last.z).length() < RIME_STEP:
		return
	mem["elite_rime"] = p
	# It drips to the ground under one that is up in the air or on a wall.
	var at := Vector3(p.x, world.level.height_at(p.x, p.z), p.z)
	var radius := t.value("radius")
	var life := t.value("life")
	_patches.append([at, world.run_time, world.run_time + life, radius])
	world.push_event(["vfx", "elite_rime", at, {"radius": radius, "duration": life, "arm": RIME_ARM, "important": true}])


func _on_tick(ctx: Dictionary) -> void:
	if _patches.is_empty():
		return
	var world: World = ctx.world
	_rime_wait -= float(ctx.delta)
	if _rime_wait > 0.0:
		return
	_rime_wait = RIME_EVERY
	for k in range(_patches.size() - 1, -1, -1):
		if world.run_time >= _patches[k][2]:
			_patches.remove_at(k)
	for p: Player in world.players.values():
		if not p.alive or not _in_rime(world, p.position):
			continue
		var them := {"kind": "player", "id": p.peer_id}
		Effects.apply(world, {"kind": "none", "id": 0}, them, "slow", RIME_EVERY + 0.2, 1.0, RIME_STACKS)
		Combat.deal(world, {"kind": "none", "id": 0}, them, RIME_DAMAGE, "magical", 0.0, {"dot": true})


func _in_rime(world: World, feet: Vector3) -> bool:
	return _patches.any(func(patch: Array) -> bool:
		var at: Vector3 = patch[0]
		return world.run_time - float(patch[1]) >= RIME_ARM and absf(feet.y - at.y) < RIME_HIGH \
			and Vector2(feet.x - at.x, feet.z - at.z).length() < float(patch[3]))


# --- Blinking ---

func _flicker(t: ItemTriggers.Trigger) -> void:
	var world := t.world
	var e := world.enemies
	var i: int = t.owner.id
	var mem: Dictionary = e.memories[i]
	if mem.has("elite_step"):
		var step: Array = mem["elite_step"]  # [when, where]
		if world.run_time < float(step[0]):
			return
		mem.erase("elite_step")
		if e.alive[i] == 1 and e.tossed[i] == 0 and e.hold_time[i] <= 0.0:
			var to: Vector3 = step[1]
			to.y += e.def_of(i).fly_height
			world.push_event(["vfx", "elite_step", e.center_of(i), {"radius": e.radius_of(i)}])
			e.pos[i] = to
			e.vel[i] = Vector3.ZERO
			e.wake(i)
			world.push_event(["vfx", "elite_step", e.center_of(i), {"radius": e.radius_of(i)}])
		return
	var due: float = mem.get_or_add("elite_flicker", world.run_time + t.value("every") * 0.5)
	if world.run_time < due or not _able(world, i) or e.rooted[i] > 0.0:
		return
	var foes := _foes(world, i)
	var target := Vector3.INF
	var near := INF
	for foe: Array in foes:
		var d := Vector2(foe[1].x - e.pos[i].x, foe[1].z - e.pos[i].z).length()
		if d < near:
			near = d
			target = foe[1]
	if near < BLINK_FROM or near > BLINK_TO:
		return
	var level := world.level
	var spot := level.clamp_inside(target + Vector3(BLINK_BESIDE, 0.0, 0.0).rotated(Vector3.UP,
		world.rng.randf() * TAU))
	spot.y = level.height_at(spot.x, spot.z)
	# Not onto a roof over the player's head, nor into the water.
	if spot.y > target.y + EnemyWorld.STEP_UP or level.is_water(spot.x, spot.z, 0.6):
		return
	mem["elite_flicker"] = world.run_time + t.value("every")
	var attack: EnemyAttackDef = Content.enemy_attacks["elite_blink"]
	if world.enemy_attacks.cast(attack, i, spot):
		mem["elite_step"] = [world.run_time + attack.windup, spot]
		world.push_event(["vfx", "elite_step", e.center_of(i), {"radius": e.radius_of(i)}])


# --- The mirror ---

func _mirror(t: ItemTriggers.Trigger) -> void:
	var world := t.world
	var e := world.enemies
	var i: int = t.owner.id
	if e.appearing[i] > 0.0:
		return
	var mem: Dictionary = e.memories[i]
	var until: float = mem.get("elite_mirror_until", 0.0)
	var up: bool = mem.get("elite_mirror_up", false)
	if world.run_time >= until:
		up = not up
		until = world.run_time + t.value("up" if up else "down")
		mem["elite_mirror_until"] = until
		mem["elite_mirror_up"] = up
		e.tell_elite(i, "mirror", until - world.run_time if up else 0.0)
	elif up and world.run_time >= float(mem.get("elite_mirror_told", 0.0)):
		# Again now and then, for whoever has joined since.
		e.tell_elite(i, "mirror", until - world.run_time)
	else:
		return
	mem["elite_mirror_told"] = world.run_time + 1.0


func _on_blow(ctx: Dictionary) -> void:
	var target: Dictionary = ctx.target
	if target.kind != "enemy" or ctx.proc <= 0.0 or ctx.tags.get("dot", false) or ctx.attacker.get("kind") != "player":
		return
	var world: World = ctx.world
	var e := world.enemies
	var i: int = target.id
	var stacks := int(e.items[i].get("mirror_shell", 0))
	if stacks <= 0 or not bool(e.memories[i].get("elite_mirror_up", false)) or e.fx_stun[i] == 1:
		return
	var shell: ItemDef = Content.items["mirror_shell"]
	var from := world.ref_pos(ctx.attacker)
	var way := Vector2(from.x - e.pos[i].x, from.z - e.pos[i].z)
	# From close by the plate is in nobody's way, nor from the side or behind.
	if way.length() <= shell.value("near", stacks) + e.radius_of(i):
		return
	var front := Vector2(-sin(e.yaw[i]), -cos(e.yaw[i]))
	if absf(front.angle_to(way)) > deg_to_rad(MIRROR_ANGLE):
		return
	var whole: float = ctx.amount
	ctx.amount = whole * (1.0 - shell.value("cut", stacks) / 100.0)
	var mem: Dictionary = e.memories[i]
	if world.run_time < float(mem.get("elite_mirror_back", 0.0)):
		return
	mem["elite_mirror_back"] = world.run_time + MIRROR_GAP
	var back := minf(whole * shell.value("back", stacks) / 100.0, world.ref_max_health(ctx.attacker) * MIRROR_MOST)
	var middle := e.center_of(i)
	world.push_event(["vfx", "tracer", middle, {"from": middle, "to": from + Vector3(0.0, 1.0, 0.0),
		"important": true}])
	Combat.deal(world, {"kind": "enemy", "id": i}, ctx.attacker, back, "magical", 0.0)


# --- Draining ---

func _leech(t: ItemTriggers.Trigger) -> void:
	var world := t.world
	var e := world.enemies
	var i: int = t.owner.id
	var mem: Dictionary = e.memories[i]
	var held: int = mem.get("elite_leech", 0)
	var found: Player = null
	if _able(world, i):
		var near := t.value("reach") + e.radius_of(i)
		var middle := e.center_of(i)
		for foe: Array in _foes(world, i):
			var p: Player = world.players.get(foe[0])
			if p == null or p.mana <= 0.0:
				continue
			var d := middle.distance_to(p.position + Vector3(0.0, 1.0, 0.0))
			if d <= near:
				near = d
				found = p
	if found == null:
		if held != 0:
			mem["elite_leech"] = 0
			e.tell_elite(i, "tether", 0)
		return
	found.mana = maxf(found.mana - t.value("drain") * STEP, 0.0)
	world.ref_heal(t.owner, e.max_hp[i] * t.value("heal") / 100.0 * STEP, t.owner, "elite_leech")
	if held != found.peer_id or world.run_time >= float(mem.get("elite_leech_told", 0.0)):
		mem["elite_leech"] = found.peer_id
		mem["elite_leech_told"] = world.run_time + TETHER_EVERY
		e.tell_elite(i, "tether", found.peer_id)
