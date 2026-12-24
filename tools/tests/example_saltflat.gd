extends Node
## mods_src/example_saltflat on a server World: the planet of its own, salt off kills, the trader and the altar the
## party pays together, the idol's two phases with the storm, and the win after it is broken. Exits with code 1 if a
## check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/example_saltflat.gd

const DT := 1.0 / 60.0
const SALT := "example_saltflat_salt"

var _world: World
var _p: Player
var _q: Player
var _mod: ModBase
var _frames := 0
## Whether each run that ended was won.
var _ends: Array = []
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("server")
	Mods._activate(ModInfo.from_file("res://mods_src/example_saltflat/mod.json"))
	_mod = Mods._instances.back()
	GameModeDef.select("example_saltflat")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)
	_world.invulnerable = true
	Hooks.on("run.ended", func(ctx: Dictionary) -> void: _ends.append(ctx.won))


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames == 3:
		_run()


func _run() -> void:
	_check("the mod loaded without problems",
		(Mods.problems + ModCheck.run([])).filter(func(t: String) -> bool: return "example_saltflat" in t), [])
	_p = _world._create_player(1, "T1", false, Vector3(0.0, 1.5, 0.0))
	_q = _world._create_player(2, "T2", false, Vector3(1.0, 1.5, 0.0))
	for p: Player in [_p, _q]:
		_world.set_character(p, "spearman")
	_step(5)
	_check("the run lies on the mod's planet", _world.stages.info.get("planet"), "example_saltflat")
	var altar := _one("example_saltflat_altar")
	var trader := _one("example_saltflat_trader")
	_check("... with its altar and its trader on it", [altar.is_empty(), trader.is_empty()], [false, false])
	if altar.is_empty():
		_done()
		return
	var spider := _world.enemies.spawn("spider", Vector3(6.0, 1.0, 6.0))
	Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": spider}, 1e9, "pure", 0.0)
	_step(2)
	_check("a kill pays salt to who made it",
		[_world.currencies.of(_p, SALT), _world.currencies.of(_q, SALT)], [1.0, 0.0])
	_check_trade(trader)
	_check_offer(altar)
	_check_idol()
	_done()


func _check_trade(trader: Dictionary) -> void:
	var price: int = _world.objects.price_of(_p, trader).price
	_world.currencies.add(_p, SALT, 100.0 - _world.currencies.of(_p, SALT), "test")
	_p.teleport(trader.pos + Vector3(0.0, 0.3, 2.0))
	var thrown: int = _world.pickups.list.size()
	_world.objects.use(_p, trader)
	_check("the trader sells an item for salt",
		[_world.currencies.of(_p, SALT), _world.pickups.list.size() - thrown], [100.0 - price, 1])


func _check_offer(altar: Dictionary) -> void:
	var price: int = _world.objects.price_of(_p, altar).price
	for p: Player in [_p, _q]:
		_world.currencies.spend(p, SALT, _world.currencies.of(p, SALT))
	_p.teleport(altar.pos + Vector3(0.0, 0.3, 2.0))
	_world.currencies.add(_p, SALT, price * 0.75, "test")
	_world.objects.use(_p, altar)
	_check("the altar does not open for too little", _idols(), [])
	_world.currencies.add(_q, SALT, price * 0.75, "test")
	_world.objects.use(_p, altar)
	_step(2)
	_check("... but the party's salt together does it", _idols().size(), 1)
	_check("... and each paid half",
		[snappedf(_world.currencies.of(_p, SALT), 0.1), snappedf(_world.currencies.of(_q, SALT), 0.1)],
		[snappedf(price * 0.25, 0.1), snappedf(price * 0.25, 0.1)])


func _check_idol() -> void:
	var idol: int = _idols()[0]
	var me := {"kind": "player", "id": 1}
	_step(180)
	_check("it fights alone under its own bar", _world.enemies.alive[idol], 1)
	Combat.deal(_world, me, {"kind": "enemy", "id": idol}, _world.enemies.max_hp[idol] * 0.6, "pure", 0.0)
	_step(30)
	_check("half broken, it brings the salt storm", _world.level.weather.at(_world.run_time).weather,
		"example_saltflat_storm")
	# A new phase keeps it out of harm's way for a while.
	_step(600)
	var salt: float = _world.currencies.of(_q, SALT)
	Combat.deal(_world, me, {"kind": "enemy", "id": idol}, 1e9, "pure", 0.0)
	_step(2)
	_check("broken, it pays the whole party", _world.currencies.of(_q, SALT) - salt, 20.0)
	_step(420)
	_check("... and the run is won", _ends, [true])


func _idols() -> Array:
	var out: Array = []
	for i in _world.enemies.size:
		if _world.enemies.alive[i] == 1 and _world.enemies.def_of(i).id == "example_saltflat_idol":
			out.append(i)
	return out


func _one(def_id: String) -> Dictionary:
	for o: Dictionary in _world.objects.list.values():
		if _world.objects.def_of(o).id == def_id:
			return o
	return {}


func _done() -> void:
	print("[test] example_saltflat: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _step(ticks: int) -> void:
	for n in ticks:
		_world._server_tick(DT)


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
