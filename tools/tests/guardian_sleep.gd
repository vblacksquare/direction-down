extends Node
## The Guardian asleep under the last city's square, on a real server-side World: its body is there while the point
## waits, whoever stands on it when it is called is thrown clear and unhurt, it is gone for the fight and back for the
## next, and another boss called there takes it away too. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/guardian_sleep.gd

const Sleep := preload("res://mods/core/guardian_sleep.gd")
const Guardian := preload("res://mods/core/guardian.gd")
const DT := NetConst.PHYS_DT
const NOBODY := {"kind": "none"}

var _world: World
var _a: Player
var _frames := 0
var _failed := 0


func _ready() -> void:
	Mods.load_all("server")
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	Hooks.on("level.choose", func(ctx: Dictionary) -> void: ctx.planet = Guardian.PLANET)
	_world = World.new()
	add_child(_world)
	_world.setup_server(7)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_a = Player.new()
	_a.setup(_world, 1, "p1", false, false)
	_world.get_node("Players").add_child(_a)
	_world.players[1] = _a
	var fight := _world.boss_fight
	var at := fight.point()
	_place(at + Vector3(20.0, 0.0, 0.0))
	_tick_for(0.2)
	_check("on the city's square it lies before it is called", _body().size(), Sleep.SOLIDS.size())
	var yaw := BossFight.lair_yaw(at)
	_check("facing the middle of the map", Vector3.FORWARD.rotated(Vector3.UP, yaw).dot(-at.normalized()) > 0.9, true)
	_check("its mound is ground", _world.level.height_at(at.x, at.z) > at.y + 1.5, true)
	var far := 0.0
	for solid: Dictionary in _body():
		var size: Vector3 = solid.size
		far = maxf(far, Vector2(solid.center.x - at.x, solid.center.z - at.z).length() + Vector2(size.x, size.z).length() * 0.5)
	_check("... all of it inside 25 m of the point", far < 25.0, true)

	# Standing on it, one can call it; and is thrown clear of what gets up.
	_a.teleport(at + Vector3(0.0, 1.8, 0.0))
	_a.velocity = Vector3.ZERO
	_a.hp = _a.stats.max_health
	_check("called from on top of it", fight.try_activate(_a), true)
	_tick_for(DT * 1.5)
	_check("the body goes as the arrival begins", _body().size(), 0)
	_check("... and whoever stood on it is thrown up", _a.velocity.y > 6.0, true)
	var out := Vector2(_a.velocity.x, _a.velocity.z)
	_check("... and out", out.length() > 6.0, true)
	_check("... unhurt", _a.hp, _a.stats.max_health)
	_check("the paving is ground again", is_equal_approx(_world.level.height_at(at.x, at.z), at.y), true)
	_place(at + Vector3(30.0, 0.0, 0.0))
	_tick_for(6.0)
	_check("it has arrived", [fight.stage, fight.def_id], ["fight", "guardian"])
	_check("... on the paving, not on its own back", absf(_world.enemies.pos[fight.slot].y - at.y) < 0.2, true)
	_check("nobody who joins now is told of a mound", _body().size(), 0)

	_check("the fight ends", fight.end_fight(0), true)
	_tick_for(0.2)
	_check("the point waits again, and so it lies there again", [fight.stage, _body().size()], ["idle", Sleep.SOLIDS.size()])
	_world.boss_fight.reset()
	_tick_for(0.2)
	_check("... one of it, after a new run's reset", _body().size(), Sleep.SOLIDS.size())

	_place(at + Vector3(2.0, 2.0, 0.0))
	_a.velocity = Vector3.ZERO
	_check("another boss called to this point", fight.activate(NOBODY, "rotten_treant"), true)
	_tick_for(DT * 1.5)
	_check("takes its place without throwing anybody", [_body().size(), _a.velocity.y < 1.0], [0, true])
	print("[test] guardian_sleep: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _body() -> Array:
	return _world.solids.list.values().filter(func(s: Dictionary) -> bool: return s.data.has(Sleep.KEY))


func _place(at: Vector3) -> void:
	at = _world.level.clamp_inside(at)
	at.y = _world.level.height_at(at.x, at.z)
	_a.teleport(at)
	_a.velocity = Vector3.ZERO
	_a.hp = _a.stats.max_health
	_a.alive = true


func _tick_for(seconds: float) -> void:
	_world.enemies_frozen = true
	for k in ceili(seconds / DT):
		_world._server_tick(DT)
	_world.enemies_frozen = false


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
