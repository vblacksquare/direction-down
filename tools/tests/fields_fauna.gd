extends Node
## The fauna of the Barren Fields: what a model and a mod have to bring for them, where they live, and what each does on
## the server: the locusts come in company and leap one after another, the leap can be stepped out of; the cockerel
## crows those round it into a hurry, unless a heavy blow stops it. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/fields_fauna.gd

const PLANET := "barren_fields"
const CLIPS := {"fields_locust": ["idle", "move", "attack", "pounce", "appear"],
	"fields_cockerel": ["idle", "move", "attack", "crow", "stagger", "appear"]}
const SOCKETS := {"fields_locust": ["strike", "land"], "fields_cockerel": ["strike", "crow"]}
const SEED := 2
const DT := 1.0 / 30.0

var _world: World
var _p: Player
var _flat := Vector3.ZERO
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("client")
	_world = World.new()
	_world.name = "World"
	add_child(_world)
	_world.setup_server(SEED)
	_world.set_physics_process(false)
	_world.set_process(false)
	# About these two: no moods taking them round first (tools/tests/enemy_tactics.gd).
	_world.set_rule("enemy_mood_time", 0.0, "test")


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	set_physics_process(false)
	_check("the mods have no problems", Mods.check(), [] as Array[String])
	_p = _world._create_player(1, "T1", false, Vector3(0.0, 0.1, 0.0))
	_p.set_process(false)
	_p.set_physics_process(false)
	_check_registry()
	_find_ground()
	_check_company()
	_check_pounce()
	_check_one_after_another()
	_check_crow()
	print("[test] fields_fauna: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check(what: String, got: Variant, want: Variant) -> void:
	var same: bool = typeof(got) == typeof(want) and got == want
	if not same:
		_failed += 1
	print("[test] %s %s%s" % ["ok  " if same else "FAIL", what, "" if same else ": got %s, want %s" % [got, want]])


func _check_registry() -> void:
	for id: String in CLIPS:
		var def: EnemyDef = Content.enemies.get(id)
		_check(id + " is a creature with a model, a name and a line", [def != null and def.faction == "fauna",
			def != null and ResourceLoader.exists(def.model), tr("ENEMY_" + id.to_upper()) != "ENEMY_" + id.to_upper(),
			tr("ENEMY_%s_LORE" % id.to_upper()) != "ENEMY_%s_LORE" % id.to_upper()], [true, true, true, true])
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://mods/core/models/%s.anim.json" % id))
		_check(id + " has its clips", CLIPS[id].filter(func(c: String) -> bool: return not data.clips.has(c)), [])
		_check(id + " has its sockets", SOCKETS[id].filter(func(c: String) -> bool: return not data.sockets.has(c)), [])
		_check(id + " lives on the fields and nowhere else", [Fauna.of(PLANET).get(id, 0.0) > 0.0,
			Fauna.of("").has(id), Fauna.of("ashen_coast").has(id)], [true, false, false])
	_check("its sounds and its effect are named", ["CAPTION_FIELDS_CHIRR", "CAPTION_FIELDS_CROW",
		"EFFECT_FIELDS_CROWED_NAME", "EFFECT_FIELDS_CROWED_DESC"].filter(func(k: String) -> bool: return tr(k) == k), [])


## Open level ground, 16 m every way of it.
func _find_ground() -> void:
	var level := _world.level
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for k in 20000:
		var p := Vector3(rng.randf_range(-150.0, 150.0), 0.0, rng.randf_range(-150.0, 150.0))
		p.y = level.height_at(p.x, p.z)
		var open := not level.is_water(p.x, p.z)
		for way in 8:
			for far: float in [5.0, 11.0, 16.0]:
				var q := p + Vector3.FORWARD.rotated(Vector3.UP, TAU * way / 8.0) * far
				open = open and absf(level.height_at(q.x, q.z) - p.y) < 0.3
		if open:
			_flat = p
			break
	_check("there is open level ground to try them on", _flat != Vector3.ZERO, true)


func _clear() -> void:
	_world.enemies.clear()
	_world.enemy_roles.clear()
	_world.enemy_attacks.clear()
	_world.projectiles.clear()
	_world.events.clear()


## One already up out of the ground.
func _spawn(id: String, at: Vector3) -> int:
	var slot := _world.enemies.spawn(id, at, {}, 1.0)
	_world.enemies.appearing[slot] = 0.0
	return slot


func _place(p: Vector3) -> void:
	_p.position = p
	_p.velocity = Vector3.ZERO
	_p.effects.clear()
	_p.hp = float(_p.stats["max_health"])


## Steps the enemies, as a tick of the server does; `watch` is called after each step.
func _step(seconds: float, watch: Callable = Callable()) -> void:
	for k in int(seconds / DT):
		_world.tick += 1
		_world.run_time += DT
		_world.enemies.step(DT)
		_world.enemy_roles.step(DT)
		_world.enemy_attacks.step(DT)
		Hooks.emit("run.tick", {"world": _world, "delta": DT, "time": _world.run_time})
		_world.projectiles.step(DT)
		if watch.is_valid():
			watch.call()


func _casting(id: String) -> int:
	return _world.enemy_attacks.casts.filter(func(c: Dictionary) -> bool: return c.def.id == id).size()


func _alive(id: String) -> Array:
	var e := _world.enemies
	return range(e.size).filter(func(i: int) -> bool: return e.alive[i] == 1 and e.def_of(i).id == id)


## The director buys one locust in a tick of its own, at a place of its choosing.
func _buy_locust() -> void:
	_clear()
	_place(_flat)
	var director := _world.director
	director.forced_enemies = ["fields_locust"] as Array[String]
	director.credits = Content.enemies["fields_locust"].cost
	director.step(DT)
	director.forced_enemies = [] as Array[String]


func _check_company() -> void:
	var sizes := {}
	for k in 12:
		_buy_locust()
		sizes[_alive("fields_locust").size()] = true
	var seen := sizes.keys()
	seen.sort()
	_check("a locust the director buys comes with two or three more", seen, [3, 4])

	_clear()
	_world.director.put("fields_locust", _flat)
	var put := _alive("fields_locust").size()
	_clear()
	_world.director.forced_enemies = ["fields_locust"] as Array[String]
	_world.director.call_one(_flat)
	_world.director.forced_enemies = [] as Array[String]
	_check("one put down or called by name is one", [put, _alive("fields_locust").size()], [1, 1])

	var refuse := func(ctx: Dictionary) -> void: ctx.cancel = true
	Hooks.on("director.spawn", refuse)
	_buy_locust()
	Hooks.off("director.spawn", refuse)
	_check("a refused one brings nobody", _alive("fields_locust").size(), 0)

	var item: String = Content.items.keys()[0]
	var moved := _flat + Vector3(9.0, 0.0, 0.0)
	var change := func(ctx: Dictionary) -> void:
		ctx.position = moved
		ctx.items = {item: 2}
		ctx.hp_mult = 3.0
	Hooks.on("director.spawn", change)
	_buy_locust()
	Hooks.off("director.spawn", change)
	var e := _world.enemies
	var company := _alive("fields_locust")
	var wrong: Array = []
	for i: int in company:
		if e.pos[i].distance_to(moved) > 4.0 or e.items[i].get(item, 0) != 2 or not is_equal_approx(e.hp_mults[i], 3.0):
			wrong.append(i)
	_check("the company comes with what the first one was given", [company.size() >= 3, wrong], [true, []])

	var limit := _world.director.max_enemies
	_world.director.max_enemies = 1
	_buy_locust()
	var alone := _alive("fields_locust").size()
	_world.director.max_enemies = 2
	_buy_locust()
	_check("and never past the limit", [alone, _alive("fields_locust").size()], [1, 2])
	_world.director.max_enemies = limit


func _check_pounce() -> void:
	_clear()
	_place(_flat + Vector3(11.0, 0.0, 0.0))
	var slot := _spawn("fields_locust", _flat)
	var full: float = _p.hp
	_step(1.0)
	_check("from the edge it gathers to leap, harmless while it does", [_casting("fields_pounce"), _p.hp], [1, full])
	_step(1.0)
	_check("standing on the ring: speared, and the locust is there", [_p.hp < full,
		_world.enemies.pos[slot].distance_to(_p.position) < 3.0], [true, true])
	var near: float = _world.enemies.pos[slot].distance_to(_p.position)
	_step(3.0, func() -> void: _p.hp = full)
	_check("with its leap spent it backs off", _world.enemies.pos[slot].distance_to(_p.position) > near + 1.5
		or _world.enemies.attack_count[slot] > 1, true)

	_clear()
	_place(_flat + Vector3(11.0, 0.0, 0.0))
	_spawn("fields_locust", _flat)
	_step(1.0)
	_place(_p.position + Vector3(0.0, 0.0, 4.0))
	full = _p.hp
	_step(1.0)
	_check("stepped out of, the leap takes nothing", _p.hp, full)


func _check_one_after_another() -> void:
	_clear()
	_place(_flat + Vector3(11.0, 0.0, 0.0))
	for k in 3:
		_spawn("fields_locust", _flat + Vector3(0.0, 0.0, 2.0 * (k - 1)))
	var began: Array = []
	var ids := {}
	_step(5.0, func() -> void:
		_p.hp = float(_p.stats["max_health"])
		for c: Dictionary in _world.enemy_attacks.casts:
			if c.def.id == "fields_pounce" and not ids.has(c.telegraph.id):
				ids[c.telegraph.id] = true
				began.append(_world.run_time))
	var gap := INF
	for k in range(1, began.size()):
		gap = minf(gap, began[k] - began[k - 1])
	_check("three of them leap, one after another", [began.size() >= 3, gap >= 1.0], [true, true])


func _check_crow() -> void:
	var e := _world.enemies
	_clear()
	_place(_flat + Vector3(12.0, 0.0, 0.0))
	var cock := _spawn("fields_cockerel", _flat)
	_step(1.0)
	_check("alone it does not crow", _casting("fields_crow"), 0)
	var other := _spawn("spider", _flat + Vector3(0.0, 0.0, 3.0))
	var full: float = _p.hp
	_step(0.8)
	_check("with company it draws breath to crow", [_casting("fields_crow"), Effects.stacks(_world,
		{"kind": "enemy", "id": other}, "fields_crowed")], [1, 0])
	_step(1.0)
	_check("... and those that hear it hurry", [Effects.stacks(_world, {"kind": "enemy", "id": other}, "fields_crowed") > 0,
		Effects.stacks(_world, {"kind": "enemy", "id": cock}, "fields_crowed") > 0, _p.hp], [true, true, full])

	_clear()
	_place(_flat + Vector3(12.0, 0.0, 0.0))
	cock = _spawn("fields_cockerel", _flat)
	other = _spawn("spider", _flat + Vector3(0.0, 0.0, 3.0))
	_step(0.8)
	var began := _casting("fields_crow")
	e.shoves.hit({"kind": "player", "id": 1}, cock, {"killed": false, "tags": {"impact": {"force": "heavy"}}})
	_step(1.2)
	_check("a heavy blow stops the crow", [began, _casting("fields_crow"), Effects.stacks(_world,
		{"kind": "enemy", "id": other}, "fields_crowed")], [1, 0, 0])
	_clear()
	_place(_flat + Vector3(12.0, 0.0, 0.0))
	cock = _spawn("fields_cockerel", _flat)
	other = _spawn("spider", _flat + Vector3(0.0, 0.0, 3.0))
	_step(0.8)
	var drew := _casting("fields_crow")
	Effects.apply(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": cock}, "stun")
	_step(0.1)
	_check("a stun cuts the crow off at once", [drew, _casting("fields_crow")], [1, 0])

	_clear()
	_place(_flat + Vector3(2.0, 0.0, 0.0))
	_spawn("fields_cockerel", _flat)
	full = _p.hp
	_step(3.0)
	_check("up close it kicks", _p.hp < full, true)
	_check("and it carries its wheel", float(Content.enemies["fields_cockerel"].guard.get("reduction", 0.0)) > 0.0, true)
