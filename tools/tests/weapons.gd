extends Node
## The weapon classes (WeaponDef) besides the thrown spear, which has its own test: the shotgun's pellets, recoil and
## shells that go in one by one, the bow that is drawn and let go, the beam that grows stronger and overheats. The client
## predicts every one of them to the frame. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/weapons.gd

const SKY := Vector3(0.0, 300.0, 0.0)
const DT := 1.0 / 60.0


## A beam as an ability of a mod draws it.
class OwnBeam extends Node3D:
	var sunk := -1.0
	var reach := 0.0
	var over := 0

	func let_go() -> void:
		over += 1


var _world: World
var _frames := 0
var _failed := 0


func _ready() -> void:
	Mods.load_all("server")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)
	_world.ready_peers[1] = true  # events are only kept for someone


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	for check: Callable in [_check_content, _check_shotgun, _check_shells, _check_bow, _check_bow_let_down, _check_beam,
			_check_heat, _check_prediction, _check_late_packets, _check_passed_on, _check_hud, _check_beam_view, _check_mod_errors]:
		check.call()
		_world.enemies.clear()
		_world.projectiles.clear()
		_world.events.clear()
	print("[test] weapons: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_content() -> void:
	var held := {}
	for def: CharacterDef in Content.characters.values():
		for id: String in Abilities.owned(def.items):
			var ability: AbilityDef = Content.abilities[id]
			# The revenant's sword is meant to be one: he alone fights from close by.
			if not ability.movement and id != "revenant_blade":
				# The reach of a blow round the hero (overrun) is its radius, 5 m; no blade gets that far.
				_check("%s: %s is no melee weapon" % [def.id, id], ability.reach >= 5.0, true)
			if ability.weapon:
				held[ability.weapon.kind] = true
				var text := Describe.ability(ability, 1)
				_check("%s says what it is: %s" % [id, text], text.contains("WEAPON_") or text.contains("%s") or text.contains("%d"), false)
	for kind in WeaponDef.CLASSES:
		_check("somebody has a %s" % kind, held.has(kind), true)


func _check_shotgun() -> void:
	var p := _player("shotgun")
	var w := _weapon("shotgun_blast")
	var close := _enemy(p, 2.0)
	_tick(p, ["shotgun_blast"])
	_check_near("point blank every pellet hits", _lost(close), w.damage * w.pellets, 0.01)
	_check("as one hit", _events("dmg").size(), 1)
	_check("everybody is told where they went", (_events("pellets")[0][3] as Array).size(), w.pellets)
	_check("it kicks back in the air", p.velocity.z > w.recoil * 0.8, true)
	_world.enemies.clear()
	var far := _enemy(p, 20.0)
	_run(p, 1.0)
	_tick(p, ["shotgun_blast"])
	_check("far away only some do", _lost(far) < w.damage * w.pellets * 0.5, true)
	for dir in Weapons.cone(Vector3.FORWARD, 6.0, 30, 1.0):
		if rad_to_deg(dir.angle_to(Vector3.FORWARD)) > 6.01:
			_check("pellets stay in the cone", rad_to_deg(dir.angle_to(Vector3.FORWARD)), 6.0)


func _check_shells() -> void:
	var p := _player("shotgun")
	var w := _weapon("shotgun_blast")
	var s: Array = p.ability_state["shotgun_blast"]
	_run(p, w.interval * w.magazine + 0.1, ["shotgun_blast"], w.magazine)
	_check("the magazine runs out", s[WeaponDef.ROUNDS], 0)
	_run(p, w.interval + w.reload_time + 0.05)
	_check("one shell is in", s[WeaponDef.ROUNDS], 1)
	_run(p, w.reload_time)
	_check("then another", s[WeaponDef.ROUNDS], 2)
	_tick(p, ["shotgun_blast"])
	_check("a shot breaks the reload off", [s[WeaponDef.ROUNDS], s[WeaponDef.RELOAD]], [1, 0.0])
	_run(p, 3.0)
	_check("with rounds left it waits for the key", s[WeaponDef.ROUNDS], 1)
	_tick(p, [], NetConst.BTN_RELOAD)
	_run(p, w.reload_time * 3 + 0.1)
	_check("which fills it up", s[WeaponDef.ROUNDS], w.magazine)


func _check_bow() -> void:
	var w := _weapon("bow_shot")
	var hurt: Array[float] = []
	for time: float in [0.05, w.charge_time + 0.1]:
		_world.enemies.clear()
		var p := _player("bow")
		var line: Array[int] = [_enemy(p, 8.0), _enemy(p, 12.0), _enemy(p, 16.0)]
		_run(p, time, ["bow_shot"])
		_check("nothing flies while it is drawn", _world.projectiles.count, 0)
		_check("drawn, one walks slower", Abilities.move_mult(p.ability_state), w.charge_move)
		_tick(p, [])
		_check("let go it shoots", _world.projectiles.count, 1)
		_run(p, 1.0)
		hurt.append(_lost(line[0]))
		_check("only a full draw goes through", _lost(line[2]) > 0.0, time > 1.0 or time >= w.charge_time)
	_check_near("a full draw does all the damage", hurt[1], w.damage, 0.01)
	_check("a weak one far less (%.1f)" % hurt[0], hurt[0] > 0.0 and hurt[0] < w.damage * 0.35, true)


## Crouched, stunned or paused with the bow drawn: no arrow.
func _check_bow_let_down() -> void:
	var p := _player("bow")
	var s: Array = p.ability_state["bow_shot"]
	_run(p, 0.3, ["bow_shot"])
	Effects.apply(_world, {"kind": "none", "id": 0}, {"kind": "player", "id": p.peer_id}, "stun", 0.1)
	_tick(p, ["bow_shot"])
	_check("a stun lets it down", s[WeaponDef.GAUGE], 0.0)
	_run(p, 0.2)
	_run(p, 0.3, ["bow_shot"])
	p.discard_input()
	_run(p, 0.1)
	_check("a pause too", [s[WeaponDef.GAUGE], _world.projectiles.count], [0.0, 0])


func _check_beam() -> void:
	var p := _player("heat_ray")
	var w := _weapon("heat_beam")
	var a := _enemy(p, 10.0)
	_run(p, 0.5, ["heat_beam"])
	var early := _lost(a)
	_run(p, 1.7, ["heat_beam"])
	var before := _lost(a)
	_run(p, 0.5, ["heat_beam"])
	var late := _lost(a) - before
	_check("it burns more the longer it stays (%.1f, then %.1f)" % [early, late], late > early * 1.8, true)
	_check("the others see it", _events("beam").size() > 10, true)
	_check("the strongest pulse", w.ramp(1000), w.ramp_damage)
	_world.enemies.clear()
	var b := _enemy(p, 10.0)
	_run(p, 0.1, ["heat_beam"])
	_check("a new body starts from the beginning", _lost(b) < w.damage * 2.5, true)


func _check_heat() -> void:
	var p := _player("heat_ray")
	var w := _weapon("heat_beam")
	var s: Array = p.ability_state["heat_beam"]
	var time := 0.0
	while int(s[WeaponDef.ROUNDS]) > 0 and time < 20.0:
		_tick(p, ["heat_beam"])
		time += DT
	_check_near("it overheats", time, w.heat_time, w.heat_time * 0.2)
	time = 0.0
	while int(s[WeaponDef.ROUNDS]) < 1 and time < 20.0:
		_tick(p, ["heat_beam"])
		time += DT
	_check_near("and has to cool down all the way", time, w.cool_time + w.interval, 0.1)
	_run(p, w.heat_time * 0.5, ["heat_beam"])
	var hot := float(s[WeaponDef.GAUGE])
	_run(p, 0.5)
	_check("a pause cools it", s[WeaponDef.GAUGE] < hot - 0.1, true)


## The same frames on both sides, whatever the server's tick makes of them.
func _check_prediction() -> void:
	for item: String in ["shotgun", "bow", "heat_ray"]:
		var id: String = Content.items[item].ability
		var server := _player(item)
		var client := _player(item)
		client.position = server.position
		client.velocity = server.velocity
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		var held := false
		var same := true
		for i in 900:
			if rng.randf() < 0.04:
				held = not held
			var frame := [i + 1, rng.randf_range(-1.0, 1.0), -1.0, 0.3, -0.2,
				NetConst.BTN_RELOAD if rng.randf() < 0.01 else 0, [Abilities.index_of(id)] if held else [], 0]
			server.input_queue.append(frame.duplicate(true))
			server.server_tick(DT)
			client._simulate(frame, DT)
			same = same and client.ability_state == server.ability_state and client.velocity == server.velocity
		_check("%s: the client predicts it" % item, same, true)
		# What a snapshot carries is all the client needs.
		client.ability_state = {}
		client._take_abilities(server.snapshot()[6])
		_check("%s: and the snapshot brings it" % item, client.ability_state, server.ability_state)


## A frame that comes late is not a button let go.
func _check_late_packets() -> void:
	var p := _player("bow")
	_run(p, 0.3, ["bow_shot"])
	for i in 5:
		p.server_tick(DT)
	_check("a late packet does not let go of the bow", [_world.projectiles.count, p.ability_state["bow_shot"][WeaponDef.GAUGE] > 0.0],
		[0, true])
	_tick(p, [])
	_check("the real one does", _world.projectiles.count, 1)


## More copies with more rounds; a character's own weapon stays full.
func _check_passed_on() -> void:
	var def := AbilityDef.new({"id": "t", "charges_per_extra_copy": 2, "weapon": {"class": "shotgun", "magazine": 4}})
	_check("more copies hold more", [def.max_charges(1), def.max_charges(3)], [4, 8])
	_check("a weapon is an attack that repeats", [def.attack, def.hold, def.armed], [true, true, true])
	def = AbilityDef.new({"id": "t", "weapon": {"class": "throwing", "throw_time": 0.3, "draw_time": 0.5}})
	_check_near("a throw takes both times", def.cooldown, 0.8, 0.001)


func _check_hud() -> void:
	for id: String in ["spear_throw", "shotgun_blast", "bow_shot", "heat_beam"]:
		var def: AbilityDef = Content.abilities[id]
		var slot := HudWidgets.AbilitySlot.new(def, "X")
		add_child(slot)
		slot.update([0, 0.5, def.max_charges(1), 0.0, 0.5], 10.0, DT)
		slot._box.queue_redraw()
		slot.update(def.new_state(def.max_charges(1)), 10.0, DT)
		_check("%s: icon" % id, slot._tex != null, true)
		slot.queue_free()


func _check_beam_view() -> void:
	var p := _player("heat_ray")
	var view := BeamView.new()
	view.world = _world
	view.set_process(false)
	add_child(view)
	view.pulse(p, Content.abilities["heat_beam"], p.position + Vector3(0.0, 0.0, -10.0))
	view._process(DT)
	_check("the beam is drawn", view.shown(p.peer_id), true)
	var node: MeshInstance3D = view._beams[p.peer_id].node
	_check("as long as it reaches", absf(node.global_transform.basis.y.length() - 10.0) < 1.0, true)
	for i in 30:
		view._process(DT)
	_check("and goes out", view.shown(p.peer_id), false)
	_check_own_beam(p, view)
	view.queue_free()


## What an ability draws in place of the shaft hears how much of it is inside the body it ends in, and when it is over.
func _check_own_beam(p: Player, view: BeamView) -> void:
	var own := OwnBeam.new()
	Content.vfx["t_beam"] = VfxDef.new({"id": "t_beam", "play": func(parent: Node3D, args: Dictionary) -> Node:
		own.reach = args.get("reach", 0.0)
		parent.add_child(own)
		return own})
	var def: AbilityDef = Content.abilities["heat_beam"]
	var before := def.vfx
	def.vfx = {"beam": "t_beam"}
	var foe := _enemy(p, 10.0)
	_world.enemy_view = EnemyView.new()
	add_child(_world.enemy_view)
	_world.enemy_view.set_process(false)
	_world.enemy_view.setup(false, _world.level)
	_world.replicator.prepare()
	for packet in _world.replicator.packets_for(p.peer_id, p, 10):
		_world.enemy_view.push(packet, 10, 0.0)
	var middle := _world.enemies.center_of(foe)
	view.pulse(p, def, middle)
	_check("it is told how far a beam can reach", own.reach, def.weapon.reach)
	_check_near("... and how deep it ends in a body", own.sunk, _world.enemies.radius_of(foe) * BeamView.SKIN, 0.01)
	view.pulse(p, def, middle + Vector3(6.0, 0.0, 0.0))
	view._beams[p.peer_id].end = middle + Vector3(6.0, 0.0, 0.0)
	view._place(view._beams[p.peer_id])
	_check("beside the body it is in nobody", own.sunk, 0.0)
	for i in 30:
		view._process(DT)
	_check("it is told that it is over, and stays until it goes itself", [view.shown(p.peer_id), own.over, own.is_queued_for_deletion()],
		[false, 1, false])
	def.vfx = before
	Content.vfx.erase("t_beam")
	_world.enemy_view.queue_free()
	_world.enemy_view = null


func _check_mod_errors() -> void:
	var info := ModInfo.new()
	info.id = "test_mod"
	info.dir = "res://mods/test_mod"
	var api := ModApi.new(info)
	api.ability({"id": "t_gun", "weapon": {"class": "bow", "projectile": "arow", "magazin": 3}})
	_check("a wrong field is reported", Mods.problems.any(func(s: String) -> bool: return s.contains('unknown field "magazin"')), true)
	_check("a wrong projectile too", Mods.check().any(func(s: String) -> bool: return s.contains('unknown projectile "arow"')), true)
	Content.abilities.erase("t_gun")


# --- Helpers -------------------------------------------------------------------

var _peers := 0


func _player(item: String) -> Player:
	_peers += 1
	var p := _world._create_player(_peers, "T%d" % _peers, false, SKY + Vector3(_peers % 5 * 20.0, 0.0, 0.0))
	p.items = {item: 1}
	p.recompute_stats()
	p.stats["crit_chance"] = 0.0
	return p


func _weapon(id: String) -> WeaponDef:
	return (Content.abilities[id] as AbilityDef).weapon


## An enemy straight under the crosshair, `dist` metres away.
func _enemy(p: Player, dist: float) -> int:
	var slot := _world.enemies.spawn("spider", p.position, {}, 100.0)
	_world.enemies.hp[slot] = 1000.0
	_world.enemies.pos[slot] = PlayerMotor.aim_origin(p.position, 0.0) + Vector3(0.0, -0.35, -dist)
	_world.enemies.vel[slot] = Vector3.ZERO
	return slot


func _lost(slot: int) -> float:
	return 1000.0 - _world.enemies.hp[slot]


func _events(kind: String) -> Array:
	return _world.events.filter(func(e: Array) -> bool: return e[0] == kind)


## One server tick with these abilities held; the player hangs where it was.
func _tick(p: Player, pressed: Array, buttons: int = 0) -> void:
	var at := p.position
	p.velocity = Vector3.ZERO
	p.last_received_seq += 1
	p.input_queue.append([p.last_received_seq, 0.0, 0.0, p.yaw, p.pitch, buttons,
		pressed.map(func(id: String) -> int: return Abilities.index_of(id)), 0])
	p.server_tick(DT)
	p.position = at
	_world._run_delayed(DT)
	_world.run_time += DT
	_world.tick += 1
	if _world.tick % 2 == 0:
		_world.projectiles.step(DT * 2.0)


## shots: let go after this many rounds are spent (0: hold on).
func _run(p: Player, seconds: float, pressed: Array = [], shots: int = 0) -> void:
	var first: int = p.ability_state.values()[0][0]
	for i in roundi(seconds / DT):
		var done: bool = shots > 0 and first - int(p.ability_state.values()[0][0]) >= shots
		if done:
			return
		_tick(p, pressed)


func _check_near(what: String, got: float, want: float, tolerance: float) -> void:
	if absf(got - want) > tolerance:
		_failed += 1
		print("[test] FAILED %s: got %.4f, want %.4f" % [what, got, want])


func _check(what: String, got: Variant, want: Variant) -> void:
	if got != want:
		_failed += 1
		print("[test] FAILED %s: got %s, want %s" % [what, got, want])
