extends Node
## The third boss, the Guardian of the planet, on a real server-side World: where it waits, how it is called, every
## attack of its three phases (who it hits, and that there is a way out of each, on the ground and in the air), the slabs
## against its beams, one player or eight, what it leaves behind. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/guardian.gd

const Heads := preload("res://tools/tests/lib/heads.gd")
const Guardian := preload("res://mods/core/guardian.gd")
const DT := NetConst.PHYS_DT
const NOBODY := {"kind": "none"}

var _world: World
var _players: Array[Player] = []
var _a: Player
var _b: Player
var _boss := -1
var _at := Vector3.ZERO
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("server")
	# The checks act on what they spawn at once: nothing here waits for it to come into the world (enemy_appear.gd).
	Hooks.on("enemy.spawned", func(ctx: Dictionary) -> void: ctx.world.enemies.settle(ctx.enemy))
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	# Each blow is checked where it is meant to land; with their heads bosses lead them (warband.gd).
	Heads.off()
	_world = World.new()
	add_child(_world)
	_world.setup_server(7)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_a = _player(1)
	_b = _player(2)
	_check_data()
	_check_arrival()
	_check_chained()
	_check_turns()
	_check_alarm()
	_check_furnace()
	_check_crowd()
	_check_drop_effect()
	_check_death()
	_check_wave_stones()
	print("[test] guardian: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## The client's side of the longest wave: its stones jump up all the way, and a heap that has sunk and gone does not set
## the wave off from the middle again.
func _check_wave_stones() -> void:
	var fx: GDScript = load("res://mods/core/guardian_fx.gd")
	var def: EnemyAttackDef = Content.enemy_attacks.guardian_quake
	var middle := Vector3(0.0, _world.level.height_at(0.0, 0.0), 0.0)
	var data := {"points": [middle], "from": def.radius, "length": def.length, "width": def.width, "height": def.height,
		"active": def.duration}
	_world._fx_root = Node3D.new()
	_world.add_child(_world._fx_root)
	var wave: GroundWave = fx.paving(_world, data)
	add_child(wave)
	wave.setup(_world.level, data)
	wave.run(def.duration * 0.5)
	wave.run(def.duration)
	var heaps := _heaps()
	var far := 0.0
	for heap: Node in heaps:
		for s: Array in heap.get("_slabs"):
			far = maxf(far, _flat((s[1] as Transform3D).origin - middle))
	_check("the paving jumps as far as the wave runs", far > def.length - 2.0, true)
	for heap: Node in heaps:
		heap.free()
	wave.run(def.duration)
	_check("... and not again once it has sunk", _heaps().size(), 0)
	wave.free()
	_world._fx_root.free()
	_world._fx_root = null


func _heaps() -> Array:
	return _world._fx_root.get_children().filter(func(n: Node) -> bool: return n.get("_slabs") != null)


func _check_data() -> void:
	_check("in the natives' city waits the Guardian", BossFight.bosses(Guardian.PLANET), ["guardian"] as Array[String])
	_check("... not on the first planet", "guardian" in BossFight.bosses(""), false)
	_check("... nor on the second", "guardian" in BossFight.bosses("ashen_coast"), false)
	var def: EnemyDef = Content.enemies.guardian
	_check("its animations are not loaded where it cannot come", EnemyView.comes_to(def, null), false)
	_check("its name and line", [tr(def.name_key), tr(def.boss.line_key) != def.boss.line_key], ["Страж", true])
	_check("it resists control", def.control_resist >= 80.0, true)
	_check("its body changes where its phases do", def.bearings, [Guardian.SECOND, Guardian.THIRD])
	_check("three phases", (def.boss.phases as Array).size(), 3)
	for phase: Dictionary in def.boss.phases:
		_check("phase %s is named" % phase.name_key, tr(phase.name_key) != phase.name_key, true)
		_check("... three or four attacks and more", (phase.attacks as Array).size() >= 4, true)
		for item: String in phase.items:
			var item_def: ItemDef = Content.items[item]
			_check("%s is a yellow item of its own" % item, [item_def.rarity, item_def.hidden], ["yellow", true])
			for id: String in item_def.enemy_attacks:
				_check("... its attack %s" % id, Content.enemy_attacks.has(id), true)
	var anim := _strikes()
	for id: String in Content.enemy_attacks:
		if not id.begins_with("guardian_"):
			continue
		var attack: EnemyAttackDef = Content.enemy_attacks[id]
		_check("%s has its clip, which strikes as its windup ends" % id,
			[anim.has(attack.anim), is_equal_approx(float(anim.get(attack.anim, {}).get("time", -1.0)), attack.windup)],
			[true, true])
	var drop: ItemDef = Content.items[Guardian.DROP]
	_check("what it leaves: yellow, for players alone", [drop.rarity, drop.chest_allowed, drop.enemy_allowed],
		["yellow", false, false])
	_check("its short text has numbers", "70" in Describe.short(drop, 1), true)
	_check("the mods are in order", ModCheck.run([]).filter(func(s: String) -> bool: return "guardian" in s), [])


func _check_arrival() -> void:
	var fight := _world.boss_fight
	_at = fight.point()
	_place(_a, _at + Vector3(2.0, 0.0, 0.0))
	_place(_b, _at + Vector3(30.0, 0.0, 0.0))
	_check("called by name", fight.activate(NOBODY, "guardian"), true)
	_check("its own boss was called", fight.def_id, "guardian")
	_tick_for(6.0)
	_check("it has arrived, chained", [fight.stage, fight.phase], ["fight", 1])
	_boss = fight.slot
	_at = _world.enemies.pos[_boss]


func _check_chained() -> void:
	# The chain: an arc in front, and low.
	_fresh(Vector3(9.0, 0.0, 0.0), Vector3(-9.0, 0.0, 0.0))
	_cast("guardian_lash")
	_strike()
	_check("the chain takes who is in front, not behind", [_hurt(_a), _hurt(_b)], [true, false])
	_fresh(Vector3(9.0, 0.0, 0.0), Vector3(-9.0, 0.0, 0.0))
	_cast("guardian_lash")
	_lift(_a, 2.2)
	_strike()
	_check("... and passes under who is above it", _hurt(_a), false)
	# The fists: round it, then a ring that runs out.
	_fresh(Vector3(4.0, 0.0, 0.0), Vector3(-20.0, 0.0, 0.0))
	_cast("guardian_hammer")
	_strike()
	_check("the fists take who is close", [_hurt(_a), _hurt(_b)], [true, false])
	_run_out()
	_check("... and the ring finds who stands far", _hurt(_b), true)
	_fresh(Vector3(30.0, 0.0, 0.0), Vector3(-20.0, 0.0, 0.0))
	_cast("guardian_hammer")
	_strike()
	_run_out(_b, 1.6)
	_check("... and passes under who jumps", _hurt(_b), false)
	# The cracks: towards every player; a step aside is enough.
	_fresh(Vector3(16.0, 0.0, 0.0), Vector3(0.0, 0.0, 18.0))
	_cast("guardian_fissure")
	var t := _telegraph()
	_check("cracks run three ways or more", (t.values.angles as Array).size() >= 3, true)
	_strike()
	_check("... to both players, who are thrown up", [_hurt(_a), _hurt(_b), _a.velocity.y > 9.0], [true, true, true])
	_fresh(Vector3(16.0, 0.0, 0.0), Vector3(0.0, 0.0, 18.0))
	_cast("guardian_fissure")
	_place(_a, _a.position + Vector3(0.0, 0.0, 3.6))
	_strike()
	_check("a few steps off the crack are enough", _hurt(_a), false)
	# The leap.
	_fresh(Vector3(24.0, 0.0, 0.0), Vector3(-40.0, 0.0, 0.0))
	_cast("guardian_leap")
	var to: Vector3 = _telegraph().points[0]
	_check("it leaps at who is far", to.distance_to(_a.position) < 2.0, true)
	_place(_a, _a.position + Vector3(0.0, 0.0, 10.0))
	_strike()
	_check("running out from under it is enough", _hurt(_a), false)
	_world.enemies.pos[_boss] = _at


## Each phase begins with the body changing, and nothing hurts it while it does.
func _check_turns() -> void:
	_fresh(Vector3(8.0, 0.0, 0.0), Vector3(-30.0, 0.0, 0.0))
	var fight := _world.boss_fight
	_world.enemies.hp[_boss] = _world.enemies.max_hp[_boss] * 0.5
	fight.step(DT)
	_check("phase 2, and it tears its chains out", [fight.phase, _telegraph().get("attack", "")], [2, "guardian_unchain"])
	_check("... unhurt meanwhile", fight.shielded({"kind": "enemy", "id": _boss}), true)
	_strike()
	_check("... whoever stands by it is flung", [_hurt(_a), _a.velocity.y > 5.0], [true, true])
	_tick_for(4.0)
	_check("... and then it can be hurt again", fight.shielded({"kind": "enemy", "id": _boss}), false)
	_world.enemies.hp[_boss] = _world.enemies.max_hp[_boss] * 0.2
	fight.step(DT)
	_check("phase 3, and the furnace takes it", [fight.phase, _telegraph().get("attack", "")], [3, "guardian_ignite"])
	_tick_for(4.0)
	_world.enemies.hp[_boss] = _world.enemies.max_hp[_boss]


func _check_alarm() -> void:
	_fresh(Vector3(12.0, 0.0, 0.0), Vector3(-14.0, 0.0, 0.0))
	var before := _world.enemies.hostile_count()
	_cast("guardian_toll")
	_strike()
	var came := _world.enemies.hostile_count() - before
	_check("the bells call crawlers and drones (%d)" % came, came >= 5, true)
	_clear_others()
	_fresh(Vector3(14.0, 0.0, 0.0), Vector3(-15.0, 0.0, 0.0))
	_cast("guardian_masonry")
	var t := _telegraph()
	_check("a block over each player, and others", (t.points as Array).size(), 2 + 3 + 1)
	_lift(_b, 14.0)
	_strike()
	_check("... takes who stands, and who flies over", [_hurt(_a), _hurt(_b)], [true, true])
	_fresh(Vector3(14.0, 0.0, 0.0), Vector3(-15.0, 0.0, 0.0))
	_cast("guardian_masonry")
	_step_out(_a, _telegraph(), Guardian.BLOCK_RADIUS)
	_strike()
	_check("stepping out of the circle is enough", _hurt(_a), false)
	_fresh(Vector3(8.0, 0.0, 0.0), Vector3(-22.0, 0.0, 0.0))
	_cast("guardian_flail")
	_strike()
	_check("the chains take who is by it", _hurt(_a), true)
	_run_out(_b, 1.6)
	_check("... and their ring passes under who jumps", _hurt(_b), false)
	_fresh(Vector3(20.0, 0.0, 0.0), Vector3(-6.0, 0.0, 0.0))
	_cast("guardian_vault")
	_place(_a, _a.position + Vector3(0.0, 0.0, 11.0))
	_strike()
	_check("out from under its leap", _hurt(_a), false)
	_world.enemies.pos[_boss] = _at


func _check_furnace() -> void:
	ModTimers.advance(20.0)  # any slabs of its own beams, cast since the furnace took it, sink
	var solids := _world.solids.list.size()
	_fresh(Vector3(22.0, 0.0, 0.0), Vector3(-24.0, 0.0, 0.0))
	_cast("guardian_gaze")
	var t := _telegraph()
	var cover: Array = t.get("cover", [])
	_check("slabs rise against its low beams", [cover.size() >= 4, _world.solids.list.size() - solids == cover.size()],
		[true, true])
	# One player hides behind a slab and one stands in the open for the whole of it.
	var slab: Vector3 = cover[0][0]
	var away := Vector3(slab.x - _at.x, 0.0, slab.z - _at.z).normalized()
	var hidden := slab + away * 3.0
	var open := _at + Vector3(20.0, 0.0, 0.0)
	for k in 36:
		open = _at + Vector3(20.0, 0.0, 0.0).rotated(Vector3.UP, TAU * k / 36.0)
		if cover.all(func(box: Array) -> bool: return _flat(Vector3(box[0]) - open) > 7.0):
			break
	_place(_a, hidden)
	_place(_b, open)
	var hurt := [false, false]
	for k in int((float(t.windup) + float(t.active)) / DT):
		_world.enemy_attacks.step(DT)
		for i in 2:
			var p: Player = [_a, _b][i]
			hurt[i] = hurt[i] or _hurt(p)
			p.hp = p.stats.max_health
			p.motor.invuln_time = 0.0
	_check("behind a slab one is safe, in the open not", hurt, [false, true])
	_tick_for(3.0)
	ModTimers.advance(20.0)  # no physics frame passes in here
	_check("the slabs sink after", _world.solids.list.size(), solids)
	# Jumping clears a low beam too.
	_fresh(Vector3(14.0, 0.0, 0.0), Vector3(-30.0, 0.0, 0.0))
	_cast("guardian_gaze")
	t = _telegraph()
	_strike()
	var hit := false
	for k in int(float(t.active) / DT):
		_lift(_a, 1.8)
		_world.enemy_attacks.step(DT)
		hit = hit or _hurt(_a)
	_check("the low beams pass under who is up", hit, false)
	_tick_for(3.0)
	# The high beams: only when somebody is up there, and only they are hit.
	_fresh(Vector3(14.0, 0.0, 0.0), Vector3(-14.0, 0.0, 0.0))
	_cast("guardian_crown")
	_check("no high beams with nobody up", _world.enemy_attacks.casts.size(), 0)
	_lift(_a, 4.6)
	_cast("guardian_crown")
	_check("... they come for who flies", _world.enemy_attacks.casts.size(), 1)
	t = _telegraph()
	_strike()
	var up := false
	var down := false
	for k in int(float(t.active) / DT):
		_lift(_a, 4.6)
		_world.enemy_attacks.step(DT)
		up = up or _hurt(_a)
		down = down or _hurt(_b)
	_check("... hit the flier and pass over who walks", [up, down], [true, false])
	_fresh(Vector3(14.0, 0.0, 0.0), Vector3(-15.0, 0.0, 0.0))
	_cast("guardian_erupt")
	t = _telegraph()
	_check("the ground bursts under all and round it", (t.points as Array).size(), 2 + 5)
	_step_out(_a, t, Guardian.BURST_RADIUS)
	_strike()
	_check("... stepping out is enough, who stays flies", [_hurt(_a), _hurt(_b), _b.velocity.y > 10.0],
		[false, true, true])
	_fresh(Vector3(4.0, 0.0, 0.0), Vector3(-25.0, 0.0, 0.0))
	_cast("guardian_quake")
	_strike()
	_check("the quake takes who is close", _hurt(_a), true)
	_run_out(_b, 1.8)
	_check("... and passes under who jumps", _hurt(_b), false)


## With eight players the cracks, blocks, bursts and slabs are still right.
func _check_crowd() -> void:
	_quiet()
	for i in range(3, 9):
		_player(i)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for p in _players:
		var away := rng.randf_range(9.0, 24.0)
		var a := rng.randf() * TAU
		_place(p, _at + Vector3(sin(a) * away, 0.0, cos(a) * away))
	_cast("guardian_fissure")
	_check("eight players: at most five cracks", (_telegraph().values.angles as Array).size(), 5)
	_quiet()
	_cast("guardian_masonry")
	_check("... a block for each", (_telegraph().points as Array).size() >= 8 + 7, true)
	_quiet()
	_cast("guardian_gaze")
	_check("... and as many slabs", (_telegraph().cover as Array).size() >= 4, true)
	_quiet()
	_tick_for(10.0)
	for p in _players.slice(2):
		p.alive = false


func _check_drop_effect() -> void:
	_fresh(Vector3(30.0, 0.0, 0.0), Vector3(30.0, 0.0, 6.0))
	_clear_others()
	var e := _world.enemies
	var near: Array[int] = []
	for offset: Vector3 in [Vector3.ZERO, Vector3(3.0, 0.0, 0.0), Vector3(-3.0, 0.0, 1.0)]:
		var p := _at + Vector3(18.0, 0.0, 0.0) + offset
		near.append(e.spawn("golem", Vector3(p.x, _world.level.height_at(p.x, p.z), p.z), {}, 1.0))
	_a.items[Guardian.DROP] = 1
	var hp := e.hp[near[1]]
	for k in 11:
		Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": near[0]}, 0.1, "physical")
	_check("eleven blows are quiet", e.hp[near[1]], hp)
	Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": near[0]}, 0.1, "physical")
	_check("the twelfth rings the bell round its target", [e.hp[near[1]] < hp, e.hp[near[2]] < hp], [true, true])
	_a.items.erase(Guardian.DROP)
	_clear_others()


func _check_death() -> void:
	var fight := _world.boss_fight
	_quiet()
	_a.alive = true
	_b.alive = true
	_world.pickups.list.clear()
	_boss = fight.slot
	Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": _boss}, 1e9, "pure")
	_check("dead", fight.stage, "dead")
	var drops: Array = _world.pickups.list.values().filter(func(p: Dictionary) -> bool: return p.item == Guardian.DROP)
	_check("every living player is thrown a clapper", drops.size(), 2)


# --- Helpers ---------------------------------------------------------------

## Each clip that strikes, and when in it (the model's "sockets").
func _strikes() -> Dictionary:
	var text := FileAccess.get_file_as_string("res://mods/core/models/guardian.anim.json")
	var data: Dictionary = JSON.parse_string(text)
	return data.sockets


func _player(id: int) -> Player:
	var p := Player.new()
	p.setup(_world, id, "p%d" % id, false, false)
	_world.get_node("Players").add_child(p)
	_world.players[id] = p
	_players.append(p)
	return p


func _place(p: Player, at: Vector3) -> void:
	at = _world.level.clamp_inside(at)
	at.y = _world.level.height_at(at.x, at.z)
	p.teleport(at)
	p.velocity = Vector3.ZERO
	p.motor.grounded = true
	p.motor.invuln_time = 0.0
	p.hp = p.stats.max_health
	p.alive = true


## Holds a player `metres` above the ground.
func _lift(p: Player, metres: float) -> void:
	p.position.y = _world.level.height_at(p.position.x, p.position.z) + metres


## Both players at these offsets from the boss, whole and standing, and the boss at its place facing the first.
func _fresh(first: Vector3, second: Vector3) -> void:
	_quiet()
	_world.enemies.pos[_boss] = _at
	_world.enemies.hp[_boss] = _world.enemies.max_hp[_boss]
	_place(_a, _at + first)
	_place(_b, _at + second)
	_world.enemies.yaw[_boss] = atan2(-first.x, -first.z)


func _cast(id: String) -> void:
	_world.enemy_attacks.cast(Content.enemy_attacks[id], _boss, _world.enemies.pos[_boss])


func _telegraph() -> Dictionary:
	return _world.enemy_attacks.casts[0].telegraph if not _world.enemy_attacks.casts.is_empty() else {}


func _strike() -> void:
	var c: Dictionary = _world.enemy_attacks.casts[0]
	while c.time > 0.0:
		_world.enemy_attacks.step(DT)


## Steps the attack until it is over, `p` held `metres` up if given.
func _run_out(p: Player = null, metres: float = 0.0) -> void:
	for k in int(3.0 / DT):
		if p:
			_lift(p, metres)
		_world.enemy_attacks.step(DT)


## Puts `p` out of every circle of a telegraph.
func _step_out(p: Player, t: Dictionary, radius: float) -> void:
	for d: float in [4.5, 6.0, 7.5]:
		for k in 16:
			var to := p.position + Vector3(0.0, 0.0, d).rotated(Vector3.UP, TAU * k / 16.0)
			if (t.points as Array).all(func(at: Vector3) -> bool:
					return Vector2(at.x - to.x, at.z - to.z).length() > radius + 0.6):
				_place(p, to)
				return


func _clear_others() -> void:
	for i in _world.enemies.size:
		if _world.enemies.alive[i] == 1 and i != _boss:
			_world.enemies.kill(i)


## Calls off every attack and keeps the boss from starting one of its own.
func _quiet() -> void:
	_world.enemy_attacks.end_casts()
	for c: Dictionary in _world.enemy_attacks.carriers.values():
		c.wait = 1000.0


func _tick_for(seconds: float) -> void:
	_world.enemies_frozen = true
	for k in roundi(seconds / DT):
		_world._server_tick(DT)
	_world.enemies_frozen = false
	_quiet()


func _hurt(p: Player) -> bool:
	return p.hp < p.stats.max_health - 0.5


func _flat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
