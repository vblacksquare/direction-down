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
	Content.register_item(ItemDef.new({"id": "test_dash_charge", "charges": {"dash": 1}}, "test"))
	Hooks.on("player.revived", func(ctx: Dictionary) -> void: _revived.append(ctx.duplicate()))
	Hooks.on("player.died", _on_died)
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	# Nothing moves on its own: no director, no enemy AI, no snapshots.
	_world.set_physics_process(false)
	_world.director.max_enemies = 0


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	var a := _player(1, Vector3(0.0, 0.1, 0.0), {})
	var b := _player(2, Vector3(3.0, 0.1, 3.0), {"skill_dash": 1, "test_dash_charge": 1})
	_check_next_to_reviver(a, b)
	_check_spawn_point(b)
	_check_refused(a, b)
	_check_by_hand(a, b)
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


## Holding the interact key at a teammate's body (Revival).
func _check_by_hand(a: Player, b: Player) -> void:
	var c := _player(3, Vector3(20.0, 0.1, 20.0), {})
	_revived.clear()
	a.teleport(Vector3(0.0, 0.1, 0.0))
	b.teleport(Vector3(1.5, 3.0, 0.0))
	b.motor["grounded"] = false
	_kill(b)
	_hold(null, 1.5)
	_check("a body killed in the air comes down", b.position.y, a.position.y, 0.1)
	_check("standing by revives nobody", b.revive_progress, 0.0)
	var body := b.position
	_hold(a, Dials.of("revive_time") * 0.5)
	_check("half the time: half way", b.revive_progress, 0.5, 0.02)
	_check("... the snapshot tells clients", b.snapshot()[16], b.revive_progress)
	_hold(c, 0.1)
	_check("the key let go: from the start", b.revive_progress, 0.0)
	_hold(a, Dials.of("revive_time") - 0.1)
	_check("not before the time is up", b.alive, false)
	_hold(a, 0.2)
	_check("held long enough: revived", b.alive, true)
	_check("... with half of the health", b.hp, b.stats.max_health * Dials.of("revive_health"), 1.0)
	_check("... where the body lay", b.position.distance_to(body) < 0.1, true)
	_check("... by the one who held the key", _revived[0].by if _revived.size() == 1 else {}, _ref(a))
	_check("... progress is spent", b.revive_progress, 0.0)
	_kill(b)
	Effects.apply(_world, NOBODY, _ref(a), "stun")
	_hold(a, 0.2)
	_check("a stunned player revives nobody", b.revive_progress, 0.0)
	a.effects.clear()
	b.waiting = true
	_hold(a, 0.2)
	_check("one who joined late has no body to revive", b.revive_progress, 0.0)
	b.waiting = false
	_world.objects.list.clear()
	var chest := _world.objects.add("chest_small", a.position)
	a.gold = 100000.0
	_world.player_interact(a)
	_check("at a body the key opens nothing", _world.objects.list[chest].used, false)
	_world.revive_player(_ref(b), _ref(a))
	_world.player_interact(a)
	_check("... without one it does", _world.objects.list[chest].used, true)
	_hold(null, 0.1)
	_world.players.erase(3)
	c.queue_free()


## The match runs for `time` seconds while only `p` (or nobody) holds the interact key.
func _hold(p: Player, time: float) -> void:
	for other: Player in _world.players.values():
		other.last_frame[5] = NetConst.BTN_INTERACT_HELD if other == p else 0
	for i in roundi(time / NetConst.PHYS_DT):
		_world._server_tick(NetConst.PHYS_DT)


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
	b.teleport(Vector3(1.5, 6.0, 0.0))
	b.motor["grounded"] = false
	_kill(b)
	_revived.clear()
	_check("everyone is dead: the run is over", _world.run_over, true)
	_check("a finished run revives nobody", _world.revive_player(_ref(a)), false)
	_check("... the player stays dead", a.alive, false)
	_check("... and no hook", _revived.size(), 0)
	for i in 120:
		b.end_screen_tick(NetConst.PHYS_DT)
	_check("the last one, killed in the air, comes down all the same", b.position.y, a.position.y, 0.1)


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
