extends Node
## The third boss, the Guardian of the planet, on a real server-side World: where it waits, how it is called, the six
## abilities of its one phase (who each hits, and that there is a way out of each, on the ground and in the air), the
## chains that stay lying, the slabs against its furnace, what it chooses, one player or eight, what it leaves behind and
## that nothing of it stays once it is dead. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/guardian.gd

const Heads := preload("res://tools/tests/lib/heads.gd")
const Guardian := preload("res://mods/core/guardian.gd")
const DT := NetConst.PHYS_DT
const NOBODY := {"kind": "none"}
const ABILITIES: Array[String] = ["guardian_chains", "guardian_furnace", "guardian_hurl", "guardian_lash",
	"guardian_leap", "guardian_toll"]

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
	_check_one_phase()
	_check_lash()
	_check_hurl()
	_check_leap()
	_check_chains()
	_check_toll()
	_check_furnace()
	_check_walking()
	_check_mind()
	_check_crowd()
	_check_drop_effect()
	_check_death()
	_check_wave_stones()
	print("[test] guardian: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_data() -> void:
	_check("in the natives' city waits the Guardian", BossFight.bosses(Guardian.PLANET), ["guardian"] as Array[String])
	_check("... not on the first planet", "guardian" in BossFight.bosses(""), false)
	_check("... nor on the second", "guardian" in BossFight.bosses("ashen_coast"), false)
	var def: EnemyDef = Content.enemies.guardian
	_check("its animations are not loaded where it cannot come", EnemyView.comes_to(def, null), false)
	_check("its name and line", [tr(def.name_key), tr(def.boss.line_key) != def.boss.line_key], ["Страж", true])
	_check("it resists control", def.control_resist >= 80.0, true)
	_check("one phase, without a name, a gate or immunity", [(def.boss.phases as Array).size(),
		["name_key", "gate", "immune", "attacks"].any(func(key: String) -> bool: return def.boss.phases[0].has(key)),
		def.bearings], [1, false, []])
	var held: Array = []
	for item: String in def.boss.phases[0].items:
		var item_def: ItemDef = Content.items[item]
		_check("%s is a yellow item of its own that changes no number" % item,
			[item_def.rarity, item_def.hidden, item_def.stats.is_empty()], ["yellow", true, true])
		held.append_array(item_def.enemy_attacks)
	held.sort()
	_check("its six abilities", held, ABILITIES)
	var anim := _strikes()
	for id: String in Content.enemy_attacks:
		var attack: EnemyAttackDef = Content.enemy_attacks[id]
		if not id.begins_with("guardian_") or attack.anim == "":
			continue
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
	_check("it has arrived", [fight.stage, fight.phase], ["fight", 1])
	_boss = fight.slot
	_at = _world.enemies.pos[_boss]


func _check_one_phase() -> void:
	var fight := _world.boss_fight
	for share: float in [1.0, 0.6, 0.29, 0.05]:
		_world.enemies.hp[_boss] = _world.enemies.max_hp[_boss] * share
		fight.step(DT)
		var has := _world.enemy_attacks.attacks_of(_boss).duplicate()
		has.sort()
		_check("at %d%% of its health: the one phase, all six, open to harm" % roundi(share * 100.0),
			[fight.phase, Array(has), fight.shielded({"kind": "enemy", "id": _boss})], [1, Array(ABILITIES), false])
	_world.enemies.hp[_boss] = _world.enemies.max_hp[_boss]


func _check_lash() -> void:
	_fresh(Vector3(9.0, 0.0, 0.0), Vector3(-12.0, 0.0, 0.0))
	_cast("guardian_lash")
	_strike()
	_check("the chain takes who is in front, not behind", [_hurt(_a), _hurt(_b)], [true, false])
	_fresh(Vector3(9.0, 0.0, 0.0), Vector3(-12.0, 0.0, 0.0))
	_cast("guardian_lash")
	_lift(_a, 1.35)
	_strike()
	_check("... and passes under who jumps", _hurt(_a), false)


func _check_hurl() -> void:
	_fresh(Vector3(30.0, 0.0, 0.0), Vector3(-45.0, 0.0, 0.0))
	_cast("guardian_hurl")
	_check("... a block that hits who stands", _watch(5.0)[0], true)
	_fresh(Vector3(30.0, 0.0, 0.0), Vector3(-45.0, 0.0, 0.0))
	_cast("guardian_hurl")
	_strike()
	_place(_a, _a.position + Vector3(0.0, 0.0, 9.0))
	_check("... and misses who steps away as it leaves", _watch(4.0)[0], false)
	_fresh(Vector3(26.0, 0.0, 0.0), Vector3(-45.0, 0.0, 0.0))
	_lift(_a, 12.0)
	_cast("guardian_hurl")
	_check("... reaches who hangs 12 m up", _watch(5.0, {_a: 12.0})[0], true)


func _check_leap() -> void:
	_fresh(Vector3(24.0, 0.0, 0.0), Vector3(-40.0, 0.0, 0.0))
	_cast("guardian_leap")
	var to: Vector3 = _telegraph().points[0]
	_check("it leaps at who is near enough and far", to.distance_to(_a.position) < 2.0, true)
	_place(_a, _a.position + Vector3(0.0, 0.0, 10.0))
	_strike()
	_check("running out from under it is enough", _hurt(_a), false)
	_check("... and then the paving runs out from where it lands", _telegraph().get("attack", ""), "guardian_ripple")
	_check("... which passes under who jumps", _watch(2.5, {_a: 1.3})[0], false)
	_fresh(Vector3(24.0, 0.0, 0.0), Vector3(-40.0, 0.0, 0.0))
	_cast("guardian_leap")
	_strike()
	_check("who stays under it is struck", _hurt(_a), true)
	_heal(_a)
	_check("... and not again by the ring", _watch(2.5)[0], false)
	_fresh(Vector3(24.0, 0.0, 0.0), Vector3(-40.0, 0.0, 0.0))
	_cast("guardian_leap")
	_place(_a, _a.position + Vector3(0.0, 0.0, 13.0))
	_strike()
	_check("... the ring finds who stands off", _watch(2.5)[0], true)
	_fresh(Vector3(24.0, 0.0, 0.0), Vector3(-40.0, 0.0, 0.0))
	_cast("guardian_leap")
	_lift(_a, 12.0)
	_strike()
	_check("it swats who hangs 12 m over the spot", _hurt(_a), true)
	_quiet()
	_world.enemies.pos[_boss] = _at


func _check_chains() -> void:
	_fresh(Vector3(14.0, 0.0, 0.0), Vector3(0.0, 0.0, 16.0))
	_cast("guardian_chains")
	var t := _telegraph()
	_check("a chain across each hero's way, and two that pen the first in", (t.values.lines as Array).size(), 4)
	_strike()
	_check("the fall of them takes who stands in their way", [_hurt(_a), _hurt(_b)], [true, true])
	_check("... and they stay lying", _telegraph().get("attack", ""), "guardian_strung")
	_fresh(Vector3(14.0, 0.0, 0.0), Vector3(0.0, 0.0, 16.0))
	_cast("guardian_chains")
	_lift(_a, 1.4)
	_strike()
	_check("jumping is out of their way", _hurt(_a), false)
	# Off the chains while they settle, then into one of them.
	t = _telegraph()
	var on := _on_chain(t, 0)
	_place(_a, _at + Vector3(2.0, 0.0, 2.0) * 3.5)
	_place(_b, _at + Vector3(-22.0, 0.0, -22.0))
	_watch(1.0)
	_place(_a, on)
	_check("who walks into a lying one trips", _watch(0.1)[0], true)
	_check("... and is slowed", Effects.stacks(_world, _world.enemies.sides.body(1), "guardian_tripped") > 0, true)
	_heal(_a)
	_check("... not twice at once", _watch(1.0)[0], false)
	_check("... but again if they stay", _watch(1.5)[0], true)
	_heal(_a)
	_place(_a, _on_chain(t, 1))
	_lift(_a, 1.2)
	_check("... who is over it in a jump is not caught", _watch(1.0, {_a: 1.2})[0], false)
	_watch(10.0)
	_check("after ten seconds they are gone", _world.enemy_attacks.casts.size(), 0)


func _check_toll() -> void:
	_fresh(Vector3(12.0, 0.0, 0.0), Vector3(-14.0, 0.0, 0.0))
	var before := _world.enemies.hostile_count()
	_cast("guardian_toll")
	_strike()
	var came := _world.enemies.hostile_count() - before
	_check("the bells call crawlers (%d)" % came, came >= 5, true)
	_clear_others()


func _check_furnace() -> void:
	ModTimers.advance(20.0)
	var solids := _world.solids.list.size()
	_fresh(Vector3(22.0, 0.0, 0.0), Vector3(-24.0, 0.0, 0.0))
	_cast("guardian_furnace")
	var t := _telegraph()
	var cover: Array = t.get("cover", [])
	_check("slabs rise against it, at least one for each hero and more round", [cover.size() >= 4,
		_world.solids.list.size() - solids == cover.size()], [true, true])
	var outline: Array[PackedVector2Array] = (Content.attack_shapes.guardian_furnace as AttackShapeDef).polygons(t)
	_check("what is shown leaves their shadows out", [outline.size(),
		Geometry2D.is_point_in_polygon(_local(t, _behind(cover[0])), outline[0]),
		Geometry2D.is_point_in_polygon(_local(t, _open(cover)), outline[0])], [1, false, true])
	# One behind the slab by them, one in the open for the whole of it.
	_place(_a, _behind(cover[0]))
	_place(_b, _open(cover))
	_strike()
	_check("nothing is taken as it opens", [_hurt(_a), _hurt(_b)], [false, false])
	var hurt := _watch(float(t.active) + 0.2)
	_check("behind a slab one is safe, in the open not", hurt, [false, true])
	ModTimers.advance(20.0)  # no physics frame passes in here
	_check("the slabs sink after", _world.solids.list.size(), solids)
	for row: Array in [[12.0, "in the air there is no shelter"], [2.6, "... nor for who jumps over the slab"]]:
		_fresh(Vector3(22.0, 0.0, 0.0), Vector3(-24.0, 0.0, 0.0))
		_cast("guardian_furnace")
		t = _telegraph()
		_place(_a, _behind(t.cover[0]))
		_lift(_a, row[0])
		_strike()
		_check(row[1], _watch(float(t.active) + 0.2, {_a: row[0]})[0], true)
		ModTimers.advance(20.0)


## It walks on in the attacks that let it.
func _check_walking() -> void:
	for row: Array in [["guardian_hurl", true], ["guardian_toll", true], ["guardian_lash", false],
			["guardian_leap", false], ["guardian_chains", false], ["guardian_furnace", false]]:
		_fresh(Vector3(16.0, 0.0, 0.0), Vector3(-30.0, 0.0, 0.0))
		_world.enemy_attacks._striding.clear()
		_cast(row[0])
		_check("%s: it walks meanwhile" % row[0], _world.enemy_attacks.is_striding(_boss), row[1])
		ModTimers.advance(20.0)
	_clear_others()


func _check_mind() -> void:
	_fresh(Vector3(8.0, 0.0, 0.0), Vector3(-30.0, 0.0, 0.0))
	_check("close by: the sweep is worth more than chains", _worth_of(_a) , [140, 70, 100, 100])
	_place(_a, _at + Vector3(26.0, 0.0, 0.0))
	_lift(_a, 9.0)
	_check("in the air: nothing lying is worth much", _worth_of(_a).slice(0, 2), [20, 20])
	_place(_a, _at + Vector3(26.0, 0.0, 0.0))
	_a.velocity = Vector3(0.0, 0.0, 9.0)
	_check("who runs round it gets chains", _worth_of(_a)[1], 150)
	var walls := _wall(Vector3(14.0, 0.0, 0.0))
	_a.velocity = Vector3.ZERO
	_check("behind cover: it comes over, rather than throws", _worth_of(_a).slice(2, 4), [50, 160])
	for id: int in walls:
		_world.solids.remove(id)
	_world.enemy_attacks.cast(Content.enemy_attacks.guardian_arrival, _boss, _at)
	_quiet()
	_check("the furnace stays shut after its arrival", _furnace_worth(), 0.0)
	_world.run_time += 30.0
	_check("... for a while", _furnace_worth(), 1.0)


## With eight players the chains and slabs are still right.
func _check_crowd() -> void:
	_quiet()
	for i in range(3, 9):
		_player(i)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for p in _players:
		var away := rng.randf_range(12.0, 30.0)
		var a := rng.randf() * TAU
		_place(p, _at + Vector3(sin(a) * away, 0.0, cos(a) * away))
	_cast("guardian_chains")
	_check("eight players: at most five chains", (_telegraph().values.lines as Array).size(), 5)
	_quiet()
	_cast("guardian_furnace")
	_check("... and more slabs", (_telegraph().cover as Array).size() >= 7, true)
	_quiet()
	ModTimers.advance(20.0)
	_tick_for(1.0)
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
	# Its chains lying and its slabs up as it dies.
	_fresh(Vector3(14.0, 0.0, 0.0), Vector3(0.0, 0.0, 16.0))
	_cast("guardian_chains")
	_strike()
	var solids := _world.solids.list.size()
	_world.enemy_attacks.cast(Content.enemy_attacks.guardian_furnace, _boss, _at)
	_check("chains lying, slabs up", [_lying("guardian_strung"), _world.solids.list.size() > solids], [true, true])
	Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": _boss}, 1e9, "pure")
	_check("dead", fight.stage, "dead")
	_check("... nothing of it stays lying or standing", [_lying("guardian_strung"), _world.solids.list.size()],
		[false, solids])
	var drops: Array = _world.pickups.list.values().filter(func(p: Dictionary) -> bool: return p.item == Guardian.DROP)
	_check("every living player is thrown a clapper", drops.size(), 2)


## The client's side of the longest wave: its stones jump up all the way, and a heap that has sunk and gone does not set
## the wave off from the middle again.
func _check_wave_stones() -> void:
	var fx: GDScript = load("res://mods/core/guardian_fx.gd")
	var def: EnemyAttackDef = Content.enemy_attacks.guardian_ripple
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
	p.alive = true
	_heal(p)


func _heal(p: Player) -> void:
	p.motor.invuln_time = 0.0
	p.hp = p.stats.max_health


## Holds a player `metres` above the ground.
func _lift(p: Player, metres: float) -> void:
	p.position.y = _world.level.height_at(p.position.x, p.position.z) + metres


## Both players at these offsets from the boss, whole and standing, and the boss at its place facing the first.
func _fresh(first: Vector3, second: Vector3) -> void:
	_quiet()
	ModTimers.advance(20.0)
	_world.enemies.pos[_boss] = _at
	_world.enemies.hp[_boss] = _world.enemies.max_hp[_boss]
	_place(_a, _at + first)
	_place(_b, _at + second)
	_world.enemies.yaw[_boss] = atan2(-first.x, -first.z)


func _cast(id: String) -> void:
	_world.enemy_attacks.cast(Content.enemy_attacks[id], _boss, _world.enemies.pos[_boss])
	# A cast sets its next attack of its own after it; the checks want only theirs.
	for c: Dictionary in _world.enemy_attacks.carriers.values():
		c.wait = 1000.0


func _telegraph() -> Dictionary:
	return _world.enemy_attacks.casts[0].telegraph if not _world.enemy_attacks.casts.is_empty() else {}


func _lying(attack: String) -> bool:
	return _world.enemy_attacks.casts.any(func(c: Dictionary) -> bool: return c.telegraph.attack == attack)


func _strike() -> void:
	var c: Dictionary = _world.enemy_attacks.casts[0]
	while c.time > 0.0:
		_world.enemy_attacks.step(DT)


## Steps the attacks and the shots for `seconds`, the players of `held` kept that high up. [whether the first was hurt,
## whether the second was].
func _watch(seconds: float, held: Dictionary = {}) -> Array:
	var hurt := [false, false]
	for k in roundi(seconds / DT):
		for p: Player in held:
			_lift(p, held[p])
		_world.enemy_attacks.step(DT)
		_world.projectiles.step(DT)
		for i in 2:
			var p: Player = [_a, _b][i]
			if _hurt(p):
				hurt[i] = true
				_heal(p)
	return hurt


## A point in the world of lying chain `i`, a quarter of the way along it.
func _on_chain(t: Dictionary, i: int) -> Vector3:
	var line: Array = t.values.lines[i]
	var at: Vector2 = (line[0] as Vector2).lerp(line[1], 0.25)
	return (t.points[0] as Vector3) + Basis(Vector3.UP, float(t.yaw)) * Vector3(at.x, 0.0, -at.y)


## Where to stand so that a slab is between one and the boss.
func _behind(box: Array) -> Vector3:
	var slab: Vector3 = box[0]
	return slab + Vector3(slab.x - _at.x, 0.0, slab.z - _at.z).normalized() * 1.8


## Somewhere 20 m off with no slab anywhere near the line to it.
func _open(cover: Array) -> Vector3:
	for k in 72:
		var way := Vector3(20.0, 0.0, 0.0).rotated(Vector3.UP, TAU * k / 72.0)
		if cover.all(func(box: Array) -> bool:
				var to := (box[0] as Vector3) - _at
				return Vector2(to.x, to.z).angle_to(Vector2(way.x, way.z)) > 0.5 \
						or Vector2(to.x, to.z).angle_to(Vector2(way.x, way.z)) < -0.5):
			return _at + way
	return _at + Vector3(0.0, 0.0, 20.0)


## A point of the world in the frame of a telegraph, as its outline has it.
func _local(t: Dictionary, p: Vector3) -> Vector2:
	var d := Basis(Vector3.UP, float(t.yaw)).inverse() * (p - (t.points[0] as Vector3))
	return Vector2(d.x, -d.z)


## What its mind makes of [lash, chains, hurl, leap] at `p`, each worth 100 before.
func _worth_of(p: Player) -> Array:
	var ids := ["guardian_lash", "guardian_chains", "guardian_hurl", "guardian_leap"]
	var scores := {}
	var targets := {}
	for id: String in ids:
		scores[id] = 100.0
		targets[id] = p.peer_id
	Hooks.emit("boss.choose", {"world": _world, "enemy": _boss, "def_id": "guardian", "last": "", "scores": scores,
		"targets": targets})
	return ids.map(func(id: String) -> int: return roundi(scores[id]))


func _furnace_worth() -> float:
	var scores := {"guardian_furnace": 1.0}
	Hooks.emit("boss.choose", {"world": _world, "enemy": _boss, "def_id": "guardian", "last": "", "scores": scores,
		"targets": {"guardian_furnace": 1}})
	return scores.guardian_furnace


## A wall across the line from the boss to `off`, tall enough to hide a hero from its chest; its solids.
func _wall(off: Vector3) -> Array:
	var out: Array = []
	var at := _at + off
	at.y = _world.level.height_at(at.x, at.z)
	out.append(_world.solids.add({"center": at + Vector3(0.0, 6.0, 0.0), "size": Vector3(1.6, 12.0, 14.0), "yaw": 0.0,
		"color": Color.GRAY}))
	return out


func _clear_others() -> void:
	for i in _world.enemies.size:
		if _world.enemies.alive[i] == 1 and i != _boss:
			_world.enemies.kill(i)


## Calls off every attack and keeps the boss from starting one of its own.
func _quiet() -> void:
	_world.enemy_attacks.end_casts()
	_world.projectiles.clear()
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
