extends Node
## Dead enemies on the clients: the kill event says which one died, it burns away on a layer of its own, and a
## definition can ask for another death. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/enemy_deaths.gd

const DT := 1.0 / 30.0

var _world: World
var _view: EnemyView
var _frames := 0
var _failed := 0
var _seen: Array = []


func _ready() -> void:
	Mods.load_all("server")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	Settings.values = Settings.defaults()
	_view = EnemyView.new()
	_world.add_child(_view)
	_view.set_process(false)  # stepped by hand
	_view.setup(true, _world.level)
	_check_event()
	_world.enemy_view = _view
	_check_burning()
	_check_late_news()
	_check_overrides()
	_check_crowd()
	print("[test] enemy_deaths: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_event() -> void:
	var e := _world.enemies
	var slot := e.spawn("spider", Vector3(3.0, 0.0, 0.0), {}, 1.0)
	_world.ready_peers[1] = true
	_world.events.clear()
	Combat.deal(_world, {"kind": "none"}, {"kind": "enemy", "id": slot}, 99999.0, "pure")
	var kills := _world.events.filter(func(ev: Array) -> bool: return ev[0] == "kill")
	_check("the kill event names the enemy", kills.map(func(k: Array) -> Array: return k.slice(4)), [[slot, e.gen[slot]]])
	_world.ready_peers.clear()


func _check_burning() -> void:
	for id: String in ["spider", "wisp", "golem"]:
		var type := _show(4, id)
		_run(0.1)
		_check("%s alive: on its own layer" % id, _drawn(type), [1, 0])
		_world._client_event(["kill", Vector3.ZERO, id, 0, 4, 1])
		_run(0.1)
		_check("... dead: burning, though the snapshots still have it", _drawn(type), [0, 1])
		var burn := _view._burn_layers[type].multimesh
		_check("... in the pose it died in", burn.mesh.get_surface_count(), _view._layers[type].multimesh.mesh.get_surface_count())
		for i in burn.mesh.get_surface_count():
			var mat := burn.mesh.surface_get_material(i) as ShaderMaterial
			_check("... surface %d can burn and moves with the model" % i,
				[mat.shader in [EnemyBurn.SHADER, GiantClearing._body], mat.get_shader_parameter("use_vat"),
				mat.get_shader_parameter("vat_texture") != null], [true, true, true])
		_check("... without flames on it: it only falls to pieces", _view.burning.size(), 0)
		_world._client_event(["kill", Vector3.ZERO, id, 0, 4, 1])
		_check("... once", _view.casts.figures.size(), 1)
		var before := _view.casts.figures[0].burnt()
		_view.set_paused(true)
		_run(1.0)
		_check("... stands still in a pause", _view.casts.figures[0].burnt(), before)
		_view.set_paused(false)
		_run(EnemyBurn.duration(_view._defs[type].height))
		_view.cur.clear()
		_run(0.1)
		_check("... and is gone", [_view.casts.figures.size(), _drawn(type)], [0, [0, 0]])
		_view._dead.clear()


func _check_late_news() -> void:
	# The snapshot without it comes first; by then another enemy may have its slot.
	var type := _show(7, "spider")
	_view._gone[7] = _view.cur[7]
	_view.cur.erase(7)
	_show(7, "spider", 2)
	_view.die(7, 1)
	_run(0.1)
	_check("the old one burns, the new one lives", _drawn(type), [1, 1])
	_view.die(7, 1)
	_check("... told twice, it burns once", _view.casts.figures.size(), 1)
	_view.die(9, 1)
	_check("an enemy never seen leaves nothing", _view.casts.figures.size(), 1)
	_reset()


func _check_overrides() -> void:
	var def: EnemyDef = Content.enemies["golem"]
	var type := _show(3, "golem")
	def.death = "none"
	_view.die(3, 1)
	_run(0.1)
	_check("death none: gone at once", [_view.casts.figures.size(), _drawn(type)], [0, [0, 0]])
	_reset()
	def.death = "attack"
	_show(3, "golem")
	_view.die(3, 1)
	_run(0.1)
	_check("death by a clip: it plays, nothing burns", [_view.casts.figures[0].cast.name, _drawn(type)], ["attack", [1, 0]])
	_run(EnemyCasts.CORPSE_TIME)
	_check("... and then the body burns", _drawn(type), [0, 1])
	_reset()
	def.death = ""
	for shown: bool in [true, false]:
		def.death_view = func(world: World, death: Dictionary) -> bool:
			_seen = [world == _world, death.def_id, death.scale, death.elite]
			return shown
		_show(3, "golem")
		_view.die(3, 1)
		_run(0.1)
		_check("death_view is told", _seen, [true, "golem", 1.0, ""])
		_check("... and returning %s decides about the fire" % shown, _drawn(type), [0, 0 if shown else 1])
		_reset()
	def.death_view = Callable()

	var boss: EnemyDef = Content.enemies["rotten_treant"]
	type = _show(3, "rotten_treant")
	boss.death = "burn"
	_view.die(3, 1)
	_run(0.1)
	_check("death burn: at once, whatever clips there are", _drawn(type), [0, 1])
	boss.death = ""
	_reset()


func _check_crowd() -> void:
	for slot in 200:
		_show(slot, "spider")
	for slot in 200:
		_view.die(slot, 1)
	_run(0.1)
	_check("a crowd at once: no more bodies than allowed", _view.casts.figures.size(), EnemyCasts.MAX_CORPSES)
	_reset()


## One enemy as the snapshots would give it. Returns its type.
func _show(slot: int, id: String, gen: int = 1) -> int:
	var type := _view._defs.find_custom(func(d: EnemyDef) -> bool: return d.id == id)
	var at := Vector3(3.0, 0.0, 0.0)
	_view.cur[slot] = [gen, type, at, 0.0, 1.0, at, 0.0, 0.0, 1.0, 0, 0, 0.0, 0]
	return type


func _run(seconds: float) -> void:
	for i in roundi(seconds / DT):
		_view._process(DT)


## [living, burning] bodies drawn of a type.
func _drawn(type: int) -> Array:
	return [_view._layers[type].multimesh.visible_instance_count, _view._burn_layers[type].multimesh.visible_instance_count]


func _reset() -> void:
	_view.cur.clear()
	_view._gone.clear()
	_view._dead.clear()
	_view.casts.clear()


func _check(what: String, got: Variant, want: Variant) -> void:
	print("%s %s (got %s, want %s)" % ["  ok  " if got == want else "FAILED", what, got, want])
	if got != want:
		_failed += 1
