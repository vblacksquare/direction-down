extends Node
## The hit marker round the crosshair: the server names the killer in the kill event; the client marks the
## local player's own hits, crits and kills, nobody else's, and none with the setting off. Exits with code 1
## if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/hit_marker.gd

var _world: World
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("server")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	# Ticked by hand.
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_check_kill_event()
	_check_marks()
	print("[test] hit_marker: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_kill_event() -> void:
	var me := _world._create_player(7, "Me", false, Vector3.ZERO)
	_world.set_character(me, "")
	# Events are only collected while somebody listens.
	_world.ready_peers = {7: true}
	var enemy := _world.enemies.spawn("spider", Vector3(2.0, 0.0, 0.0), {}, 1.0)
	_world.events.clear()
	Combat.deal(_world, {"kind": "player", "id": 7}, {"kind": "enemy", "id": enemy}, 100000.0, "pure", 0.0)
	var kills := _world.events.filter(func(e: Array) -> bool: return e[0] == "kill")
	_check("the kill event names the player who killed", kills.map(func(e: Array) -> int: return e[3]), [7])
	enemy = _world.enemies.spawn("spider", Vector3(2.0, 0.0, 0.0), {}, 1.0)
	_world.events.clear()
	Combat.deal(_world, {"kind": "none"}, {"kind": "enemy", "id": enemy}, 100000.0, "pure", 0.0)
	kills = _world.events.filter(func(e: Array) -> bool: return e[0] == "kill")
	_check("... and nobody when no player did", kills.map(func(e: Array) -> int: return e[3]), [0])
	_world.ready_peers = {}


func _check_marks() -> void:
	_world.enemy_view = EnemyView.new()
	add_child(_world.enemy_view)
	_world.enemy_view.setup(false, _world.level)
	_world.hud = Hud.new()
	_world.add_child(_world.hud)
	var marker := _world.hud.hit_marker
	var me := multiplayer.get_unique_id()
	var other := me + 1
	# position, amount, crits, attacker, enemy slot, type, player hit
	var hit := ["dmg", Vector3.ZERO, 10.0, 0, me, 3, "physical", 0]
	var crit := ["dmg", Vector3.ZERO, 30.0, 2, me, 3, "physical", 0]
	var kill := ["kill", Vector3.ZERO, "spider", me]

	_world._client_event(["dmg", Vector3.ZERO, 10.0, 0, other, 3, "physical", 0])
	_world._client_event(["dmg", Vector3.ZERO, 4.0, 0, me, 3, "dot", 0])
	_world._client_event(["dmg", Vector3.ZERO, 10.0, 0, 0, -1, "physical", me])
	_world._client_event(["dmg", Vector3.ZERO, 10.0, 0, me, -1, "physical", me])
	_world._client_event(["kill", Vector3.ZERO, "spider", other])
	_check("no mark for others' hits and kills, damage over time or damage to oneself",
		marker.kind, HitMarker.Kind.NONE)
	_world._client_event(hit)
	_check("a hit marks", marker.kind, HitMarker.Kind.HIT)
	_world._client_event(crit)
	_check("a crit marks differently", marker.kind, HitMarker.Kind.CRIT)
	_world._client_event(hit)
	_check("... and a plain hit right after does not hide it", marker.kind, HitMarker.Kind.CRIT)
	_world._client_event(kill)
	_world._client_event(crit)
	_check("a kill marks over both", marker.kind, HitMarker.Kind.KILL)
	marker._process(1.0)
	_check("the mark goes away", marker.kind, HitMarker.Kind.NONE)
	_world._client_event(["dmg", Vector3.ZERO, 10.0, 0, me, -1, "physical", other])
	_check("a hit on a teammate (friendly fire) marks", marker.kind, HitMarker.Kind.HIT)
	marker._process(1.0)
	Settings.set_value("hit_marker", false)
	_world._client_event(crit)
	_world._client_event(kill)
	_check("nothing with the setting off", marker.kind, HitMarker.Kind.NONE)
	Settings.set_value("hit_marker", true)


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
