extends Node
## Nests and outposts on a real server-side World: where they stand, that their guards stay with them until somebody
## comes, what the core calls, what clearing one opens and pays, and what a client marks on its map. Exits with code 1
## if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/camps.gd

const DT := 1.0 / 30.0

var _world: World
var _p: Player
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("server")
	_world = World.new()
	_world.name = "World"
	add_child(_world)
	_world.setup_server(7)
	_world.set_physics_process(false)
	_world.set_process(false)
	_world.invulnerable = true


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	set_physics_process(false)
	_check("the base game has no problems", Mods.problems, [])
	_p = _world._create_player(1, "T1", false, Vector3(0.0, 0.1, 0.0))
	_p.set_process(false)
	_p.set_physics_process(false)
	_check_plan()
	_check_limit()
	_check_sleep()
	_check_fight()
	_check_clear()
	_check_fire()
	_check_client()
	_check_new_run()
	_check_crowds()
	print("[test] camps: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## However many play, every camp is guarded and the camps keep to their share of the enemy limit.
func _check_crowds() -> void:
	var limit := _world.director.max_enemies
	var players := 1
	# [players, enemy limit]
	for crowd: Array in [[1, 300], [4, 300], [8, 300], [16, 300], [64, 300], [8, 150], [16, 80]]:
		while players < crowd[0]:
			players += 1
			var p := _world._create_player(players, "T%d" % players, false, Vector3(0.0, 0.1, 0.0))
			p.set_process(false)
			p.set_physics_process(false)
		while players > crowd[0]:
			_world.players[players].free()
			_world.players.erase(players)
			players -= 1
		_world.director.max_enemies = crowd[1]
		_world._reset_run()
		_world.camps.step(DT)
		var camps := _world.camps.list
		var standing := 0
		for c: Dictionary in camps:
			standing += c.members.size()
		var what := "%d players, limit %d" % crowd
		_check("%s: every camp has its core and guards" % what, camps.all(func(c: Dictionary) -> bool:
			var cores: Array = c.members.filter(func(m: Dictionary) -> bool: return m.core)
			return c.manned and c.members.size() >= 1 + Camps.MIN_GUARDS and cores.size() == 1), true)
		var share := int(crowd[1] * Camps.LIMIT_SHARE)
		_check("... within their share of the limit (%d of %d)" % [standing, share], standing <= share, true)
		if crowd == [1, 300]:
			_check("... one alone meets the full camps", standing, 25)
		elif crowd[0] >= 8:
			_check("... and a crowd fills most of the share", standing > share * 0.8, true)
	var guards := {"a": 6, "b": 2}
	_check("a smaller camp keeps its mix", [Camps._cut(guards, 8).count("b"), Camps._cut(guards, 4).count("a"),
		Camps._cut(guards, 4).count("b")], [2, 3, 1])
	_world.director.max_enemies = limit


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _camps_of(kind: String) -> Array:
	return _world.camps.list.filter(func(c: Dictionary) -> bool: return c.kind == kind)


func _check_plan() -> void:
	var camps := _world.camps.list
	_check("two nests and one outpost", [_camps_of("nest").size(), _camps_of("outpost").size()], [2, 1])
	var far := camps.all(func(c: Dictionary) -> bool:
		return _flat(c.center, Vector3.ZERO) >= Content.camps[c.kind].min_from_start)
	_check("all away from the start", far, true)
	var apart := true
	for a: Dictionary in camps:
		for b: Dictionary in camps:
			if a.id < b.id and _flat(a.center, b.center) < Content.camps.nest.spacing:
				apart = false
	_check("... and from each other", apart, true)
	var caches := camps.map(func(c: Dictionary) -> Dictionary: return _world.objects.list[c.cache])
	_check("each has a locked cache", caches.all(func(o: Dictionary) -> bool:
		return o.kind.ends_with("_cache") and not o.used and not o.state.open), true)
	_check("... a player can walk to", caches.all(func(o: Dictionary) -> bool:
		return Reachability.from_ground(_world.level, o.pos)), true)
	_check("no guards before the run begins", _world.enemies.alive_count, 0)


## Steps the camps and the enemies, as a tick of the server does.
func _step(seconds: float) -> void:
	for k in int(seconds / DT):
		_world.run_time += DT
		_world.camps.step(DT)
		_world.enemies.step(DT)
		_world.enemy_roles.step(DT)
		_world.enemy_attacks.step(DT)
		_world.projectiles.step(DT)
	_world.events.clear()


func _guards(camp: Dictionary) -> Array:
	return camp.members.filter(func(m: Dictionary) -> bool: return not m.core)


func _farthest(camp: Dictionary) -> float:
	var out := 0.0
	for m: Dictionary in camp.members:
		out = maxf(out, _flat(_world.enemies.pos[m.slot], camp.center))
	return out


func _check_limit() -> void:
	var limit := _world.director.max_enemies
	# Room for one of the camps' share, a core and no guards: no camp can be manned.
	_world.director.max_enemies = 5
	_step(1.0)
	_check("with no room under the enemy limit a camp waits, not counted as cleared",
		[_world.enemies.alive_count, _world.camps.list.any(func(c: Dictionary) -> bool: return c.cleared or c.manned)],
		[0, false])
	_world.director.max_enemies = limit


func _check_sleep() -> void:
	_p.position = Vector3.ZERO
	_step(8.0)
	var nest: Dictionary = _camps_of("nest")[0]
	var outpost: Dictionary = _camps_of("outpost")[0]
	_check("a nest has its clutch and guards", [nest.members.size(), _guards(nest).size()], [9, 8])
	_check("an outpost its beacon and guards", [outpost.members.size(), _guards(outpost).size()], [7, 6])
	_check("nobody wanders off while nobody comes",
		_world.camps.list.all(func(c: Dictionary) -> bool: return _farthest(c) < 8.5 and not c.awake), true)
	var pulses: Array = []
	Hooks.on("enemy.aura", func(ctx: Dictionary) -> void: pulses.append(ctx.enemy))
	_step(10.0)
	_check("a sleeping banner does not beat", pulses, [])
	_check("the director never buys a core", [Content.enemies["nest_heart"].weight,
		Content.enemies["army_beacon"].weight], [0.0, 0.0])


func _check_fight() -> void:
	var camp: Dictionary = _camps_of("nest")[0]
	_world.difficulty = 2.0
	_p.position = camp.center + Vector3(15.0, 0.0, 0.0)
	_p.position.y = _world.level.height_at(_p.position.x, _p.position.z)
	_step(1.0)
	_check("coming near wakes the camp", camp.awake, true)
	_check("... its guards are free to fight", _guards(camp).filter(func(m: Dictionary) -> bool:
		return _world.enemies.posts.has(m.slot)).size(), 0)
	var m: Dictionary = _guards(camp)[0]
	_check("... and as strong as the run is by now", _world.enemies.hp_mults[m.slot], 1.0 + Dials.of("enemy_health_per_difficulty"))
	_step(20.0)
	var called := _guards(camp).filter(func(g: Dictionary) -> bool: return g.called).size()
	_check("the clutch calls more, up to its limit", [camp.waves > 0, called > 0 and called <= 6], [true, true])
	_check("... on posts of the same camp", _farthest(camp) < 34.0, true)
	_step(60.0)
	_check("... and only so many times", camp.waves <= 4, true)

	# Away past the leash: they go home and stay.
	_p.position = camp.center + Vector3(-90.0, 0.0, 0.0)
	_p.position.x = clampf(_p.position.x, -_world.level.map_half, _world.level.map_half)
	_p.position.y = _world.level.height_at(_p.position.x, _p.position.z)
	if _flat(_p.position, camp.center) < 45.0:
		_p.position = camp.center + Vector3(90.0, 0.0, 0.0)
	_step(30.0)
	_check("left alone, the camp sleeps again", camp.awake, false)
	_check("... and its guards are back", _farthest(camp) < 9.0, true)

	# A shot from far off wakes them, but they stop at the leash.
	var slot: int = _guards(camp)[0].slot
	_world.enemies.hp[slot] -= 5.0
	_step(3.0)
	_check("a hurt guard wakes the camp", camp.awake, true)
	_p.position = camp.center + Vector3(0.0, 0.0, 60.0 if camp.center.z < 0.0 else -60.0)
	_p.position.y = _world.level.height_at(_p.position.x, _p.position.z)
	_world.enemies.hp[slot] -= 5.0
	_step(4.0)
	_check("guards chase no farther than the leash", _farthest(camp) < 34.0, true)


func _check_clear() -> void:
	var camp: Dictionary = _camps_of("outpost")[0]
	_p.position = camp.center + Vector3(0.0, 0.0, 10.0)
	_step(1.0)
	var chest: Dictionary = _world.objects.list[camp.cache]
	var refused := Content.map_objects[chest.kind].can_use.call(_world, _p, chest) as String
	_check("the cache is locked while the camp stands", refused, "HUD_CAMP_LOCKED")
	_p.position = chest.pos
	_world.objects.use(_p, chest)
	_check("... and using it gives nothing", chest.used, false)
	var cleared: Array = []
	Hooks.on("camp.cleared", func(ctx: Dictionary) -> void: cleared.append(ctx.camp))
	var gold := _p.gold
	for member: Dictionary in camp.members:
		if not member.core:
			_world.enemies.kill(member.slot)
	_step(0.5)
	_check("the core alone keeps it standing", [camp.cleared, chest.state.open], [false, false])
	for member: Dictionary in camp.members.duplicate():
		_world.enemies.kill(member.slot)
	_step(0.5)
	_check("with everything dead it is cleared", [camp.cleared, chest.state.open, cleared], [true, true, ["outpost"]])
	_check("... gold is paid at once", _p.gold > gold, true)
	var thrown := _world.pickups.list.size()
	var items := _items_of(_p)
	_world.objects.use(_p, chest)
	_check("... and the cache gives an item", [chest.used, _world.pickups.list.size() > thrown or _items_of(_p) > items],
		[true, true])
	_step(2.0)
	_check("a cleared camp stays empty", camp.members.size(), 0)


func _items_of(p: Player) -> int:
	var n := 0
	for id: String in p.items:
		n += int(p.items[id])
	return n


func _check_client() -> void:
	var client := World.new()
	client.name = "Client"
	add_child(client)
	client.hud = Hud.new()
	client.add_child(client.hud)
	var view := CampView.new()
	client.add_child(view)
	view.setup(client)
	client.camp_view = view
	client._s_camps(_world.camps.pack())
	_check("a client knows every camp", view.camps.size(), 3)
	_check("... but marks none before it is seen", view.marks(), [])
	var camp: Dictionary = _camps_of("nest")[1]
	var eyes := client._create_player(1, "T1", false, camp.center + Vector3(30.0, 0.0, 0.0))
	view.look()
	_check("a camp seen is marked", [view.marks().size(), view.marks()[0].mark], [1, "nest"])
	eyes.position = camp.center + Vector3(300.0, 0.0, 0.0)
	view.look()
	_check("... and stays on the map", view.marks().size(), 1)
	client._client_event(["camp", camp.id])
	_check("clearing is told and dims the mark", [client.hud._toasts.get_child_count(), view.marks()[0].cleared], [1, true])
	client._s_camps(_world.camps.pack())
	_check("what was seen is remembered when told again", view.marks().size(), 1)


## The fire that ends a level takes the guards: nobody earned their camps, neither while it burns nor once it is out.
func _check_fire() -> void:
	var camp: Dictionary = _camps_of("nest")[0]
	_p.position = camp.center + Vector3(0.0, 0.0, 10.0)
	_step(1.0)
	var paid: Array = []
	var count := func(ctx: Dictionary) -> void: paid.append(ctx.camp)
	Hooks.on("camp.cleared", count)
	var evacuation := _world.evacuation
	var zone := _world.boss_fight.point()
	# Straight on without the flight: this looks at the old level as the fire has left it.
	_world.set_rule("flight_allowed", 0.0, "test")
	evacuation.start(zone)
	_world.run_time = evacuation.opens_at
	evacuation.step(DT)
	_p.teleport(Vector3(zone.x, _world.level.height_at(zone.x, zone.z), zone.z))
	var gold := _p.gold
	_check("the ship leaves with the hero", [camp.manned and not camp.cleared, evacuation.try_leave(_p)], [true, true])
	_world.run_time = evacuation.ends_at - DT
	for i in int(60.0 / DT):
		if evacuation.stage == "over":
			break
		_world.run_time += DT
		evacuation.step(DT)
		_world.camps.step(DT)
	_step(0.5)
	_check("the fire has gone out over the whole map", [evacuation.stage, camp.members.size()], ["over", 0])
	# The gold is not for the camp: what was in the purse became experience on the way (GoldExchange).
	_check("... and no camp is cleared or paid for by it", [paid, camp.cleared, _p.gold, gold > 0.0], [[], false, 0.0, true])
	Hooks.off("camp.cleared", count)
	evacuation.reset()
	_world.stages.forget_request()


func _check_new_run() -> void:
	var before := _world.camps.list.map(func(c: Dictionary) -> Vector3: return c.center)
	_world._reset_run()
	_check("a new run plans its camps again", [_world.camps.list.size(), _world.enemies.alive_count], [3, 0])
	_check("... where the level says", _world.camps.list.map(func(c: Dictionary) -> Vector3: return c.center)[0] == before[0], true)
	_world.objects.spawn()
	_world.camps.stock()
	_check("placing the objects anew keeps the caches", _world.camps.list.all(func(c: Dictionary) -> bool:
		return _world.objects.list[c.cache].kind.ends_with("_cache")), true)
	Dials.set_rule("camp_count_scale", 0.0)
	_world.objects.spawn()
	_world.camps.plan()
	_check("the rule can take the camps away", _world.camps.list.size(), 0)
	Dials.set_rule("camp_count_scale", 1.0)


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok := false
	if typeof(got) == TYPE_FLOAT or typeof(want) == TYPE_FLOAT:
		ok = is_equal_approx(float(got), float(want))
	else:
		ok = typeof(got) == typeof(want) and got == want
	if not ok:
		_failed += 1
		print("[test] FAILED %s (got %s, want %s)" % [what, got, want])
