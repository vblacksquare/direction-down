extends Node
## World.revive_player checks on a real server-side World with the base game loaded: what a revived
## player gets back, where they appear, the player.revived hook and who cannot be revived.
## Players die through Combat.deal, as in a match. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/revive.gd

const NOBODY := {"kind": "none"}

var _world: World
var _frames := 0
var _failed := 0
## Contexts of player.revived.
var _revived: Array[Dictionary] = []
## While true, a player.died handler revives the victim at once.
var _extra_life := false


func _ready() -> void:
	Mods.load_all("server")
	Content.register_item(ItemDef.new({"id": "test_dash_charge", "ability": "dash"}, "test"))
	Hooks.on("player.revived", func(ctx: Dictionary) -> void: _revived.append(ctx.duplicate()))
	Hooks.on("player.died", _on_died)
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	# Nothing moves on its own: no director, no enemy AI, no snapshots.
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	var a := _player(1, Vector3(0.0, 0.1, 0.0), {})
	var b := _player(2, Vector3(3.0, 0.1, 3.0), {"test_dash_charge": 2})
	_check_next_to_reviver(a, b)
	_check_spawn_point(b)
	_check_refused(a, b)
	_check_from_died_hook(a, b)
	_check_run_over(a, b)
	print("[test] revive: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _on_died(ctx: Dictionary) -> void:
	if _extra_life:
		(ctx.world as World).revive_player(ctx.player)


func _check_next_to_reviver(a: Player, b: Player) -> void:
	Effects.apply(_world, NOBODY, _ref(b), "stun")
	b.ability_state["dash"][0] = 0
	_kill(b)
	_check("the player is dead", b.alive, false)
	_check("revive_player succeeds on a dead player", _world.revive_player(_ref(b), _ref(a)), true)
	_check("alive again", b.alive, true)
	_check("with half of the health", b.hp, b.stats.max_health * 0.5, 0.001)
	_check("no effects left", b.effects.size(), 0)
	_check("not stunned", b.motor["stun_time"], 0.0)
	_check("the item's ability is back", b.ability_state.has("dash"), true)
	_check("... with all its charges", b.ability_state.get("dash", [0])[0], 2)
	var off := b.position - a.position
	_check("a step away from the reviver", Vector2(off.x, off.z).length(), World.REVIVE_DISTANCE, 0.05)
	_check("... at the same height", off.y, 0.0, 0.05)
	_check("player.revived fired once", _revived.size(), 1)
	if _revived.size() != 1:
		return
	_check("it has the world", _revived[0].world == _world, true)
	_check("... the player", _revived[0].player, _ref(b))
	_check("... and the reviver", _revived[0].by, _ref(a))


func _check_spawn_point(b: Player) -> void:
	_revived.clear()
	b.teleport(Vector3(60.0, 0.1, 60.0))
	_kill(b)
	_check("revive without a reviver", _world.revive_player(_ref(b), NOBODY, 0.25), true)
	_check("the asked share of health", b.hp, b.stats.max_health * 0.25, 0.001)
	_check("at a spawn point", absf(b.position.x) <= 4.0 and absf(b.position.z) <= 4.0, true)
	_check("... the hook says nobody did it", _revived[0].by if _revived.size() == 1 else {}, NOBODY)


func _check_refused(a: Player, b: Player) -> void:
	_revived.clear()
	b.hp = 10.0
	var at := b.position
	_check("a living player cannot be revived", _world.revive_player(_ref(b), _ref(a)), false)
	_check("... health untouched", b.hp, 10.0)
	_check("... position untouched", b.position, at)
	_check("an unknown player cannot be revived", _world.revive_player({"kind": "player", "id": 99}), false)
	_check("an enemy cannot be revived", _world.revive_player({"kind": "enemy", "id": 1}), false)
	_check("no hook for refused calls", _revived.size(), 0)


## An "extra life": the last living player is revived by a player.died handler.
func _check_from_died_hook(a: Player, b: Player) -> void:
	_revived.clear()
	_kill(a)
	_extra_life = true
	# Events are only collected while somebody listens; nothing is sent, the World does not tick.
	_world.ready_peers[1] = true
	_kill(b)
	_world.ready_peers.clear()
	_extra_life = false
	_check("revived from player.died", b.alive, true)
	_check("... so the run goes on", _world.run_over, false)
	var told: Array = _world.events.filter(func(e: Array) -> bool: return e[0] in ["died", "revived"])
	_check("clients hear of the death first", told, [["died", "T2"], ["revived", "T2"]])
	_world.events.clear()
	_world.revive_player(_ref(a), _ref(b))


func _check_run_over(a: Player, b: Player) -> void:
	_kill(a)
	_kill(b)
	_revived.clear()
	_check("everyone is dead: the run is over", _world.run_over, true)
	_check("a finished run revives nobody", _world.revive_player(_ref(a)), false)
	_check("... the player stays dead", a.alive, false)
	_check("... and no hook", _revived.size(), 0)


# --- Helpers -------------------------------------------------------------------

## A player standing on the ground.
func _player(peer: int, pos: Vector3, items: Dictionary) -> Player:
	var p := _world._create_player(peer, "T%d" % peer, false, pos)
	p.items = items
	p.recompute_stats()
	p.hp = p.stats.max_health
	p.mana = p.stats.max_mana
	for i in 30:
		p.server_tick(NetConst.PHYS_DT)
	return p


func _ref(p: Player) -> Dictionary:
	return {"kind": "player", "id": p.peer_id}


func _kill(p: Player) -> void:
	Combat.deal(_world, NOBODY, _ref(p), 100000.0, "pure", 0.0)


func _check(what: String, got: Variant, want: Variant, tolerance: float = 0.0) -> void:
	var ok: bool
	if tolerance > 0.0:
		ok = absf(float(got) - float(want)) <= tolerance
	else:
		ok = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
