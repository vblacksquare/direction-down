extends Node
## The Salt Waste's boss, the Salt Colossus (mods/core/salt_colossus.gd), on a server World: registered with its model,
## bones and clips, comes when called, gains its blows phase by phase, each warned blow can be left or jumped, its salt
## reaches who is high in the air, and what it leaves behind works. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/salt_colossus.gd

const DT := 1.0 / 30.0
const ID := "salt_colossus"
const CLIPS := ["idle", "walk", "idle@3", "walk@3", "attack", "stab_r", "stab_l", "roll", "brine", "brine_loop",
	"brine_end", "volley", "volley_loop", "volley_end", "swing", "arrival", "roar", "death"]
const ATTACKS := ["salt_stab_r", "salt_stab_l", "salt_roll", "salt_brine", "salt_volley", "salt_swing"]

var _world: World
var _p: Player
var _fight := -1
var _slot := -1
var _at := Vector3.ZERO
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("client")
	_world = World.new()
	_world.name = "World"
	add_child(_world)
	_world.setup_server(4)
	_world.set_physics_process(false)
	_world.set_process(false)
	_world.director.enabled = false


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
	_check_arrival()
	_check_dodged()
	_check_air()
	_check_drop()
	print("[test] salt_colossus: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_registry() -> void:
	var def: EnemyDef = Content.enemies.get(ID)
	_check("it is a boss with a model, a name, a line and lore", [def != null and not def.boss.is_empty(),
		ResourceLoader.exists(def.model)] + ["ENEMY_SALT_COLOSSUS", "ENEMY_SALT_COLOSSUS_LINE",
		"ENEMY_SALT_COLOSSUS_LORE"].map(func(k: String) -> bool: return tr(k) != k), [true, true, true, true, true])
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://mods/core/models/%s.anim.json" % ID))
	_check("moved by bones", int(meta.version), 2)
	_check("it has its clips", CLIPS.filter(func(c: String) -> bool: return not meta.clips.has(c)), [])
	var short: Array = []
	var no_socket: Array = []
	for id: String in ATTACKS + ["salt_arrival"]:
		var attack: EnemyAttackDef = Content.enemy_attacks[id]
		if not meta.sockets.has(attack.anim):
			no_socket.append(id)
		elif absf(float(meta.sockets[attack.anim].time) - attack.windup) > 0.01:
			short.append(id)
	_check("every blow has a socket in its clip", no_socket, [])
	_check("... at the end of its windup", short, [])
	_check("as heavy as a boss may be", [int(meta.vertices) >= 6500, int(meta.vertices) <= 12500], [true, true])
	_check("half as large again", float(def.stats.get("size_pct", 0.0)), 50.0)
	_check("it waits on the Salt Waste and on no other", [ID in BossFight.bosses("salt_waste"),
		ID in BossFight.bosses(), ID in BossFight.bosses("ashen_coast"), ID in BossFight.bosses("native_city")],
		[true, false, false, false])


func _check_arrival() -> void:
	var boss := _world.boss_fight
	_at = boss.point()
	_fight = boss.call_boss(ID, _at)
	_check("it is called", _fight >= 0, true)
	_place(_at + Vector3(30.0, 0.0, 0.0))
	_tick(4.0)
	_check("... and stands up", boss.fight(_fight).stage, "fight")
	_slot = boss.fight(_fight).slot
	var has := _world.enemy_attacks.attacks_of(_slot)
	_check("first its blades, its ring and its salt", ["salt_stab_r", "salt_stab_l", "salt_roll", "salt_volley",
		"salt_brine", "salt_swing"].map(func(a: String) -> bool: return a in has), [true, true, true, true, false, false])
	_quiet()
	_world.enemies.hp[_slot] = _world.enemies.max_hp[_slot] * 0.6
	_tick(0.3)
	_check("under two thirds, the brine", "salt_brine" in _world.enemy_attacks.attacks_of(_slot), true)
	_world.enemies.hp[_slot] = _world.enemies.max_hp[_slot] * 0.3
	_tick(0.3)
	_check("under a third, the loose arm", "salt_swing" in _world.enemy_attacks.attacks_of(_slot), true)


## Every warned blow hurts whoever stays and spares whoever leaves, or jumps.
func _check_dodged() -> void:
	# [attack, where it is waited for, where to get out of it: from the boss]
	for row: Array in [["salt_stab_r", Vector3(0.0, 0.0, 7.0), Vector3(6.0, 0.0, 7.0)],
			["salt_stab_l", Vector3(0.0, 0.0, 8.0), Vector3(-6.0, 0.0, 8.0)],
			["salt_roll", Vector3(0.0, 0.0, 16.0), Vector3(5.5, 0.0, 16.0)],
			["salt_brine", Vector3(0.0, 0.0, 9.0), Vector3(30.0, 0.0, 9.0)],
			["salt_swing", Vector3(0.0, 0.0, 7.0), Vector3(0.0, 0.0, 17.0)]]:
		var id: String = row[0]
		var windup := (Content.enemy_attacks[id] as EnemyAttackDef).windup
		_stand(row[1])
		_cast(id)
		_tick(windup - 0.1)
		var full := float(_p.stats["max_health"])
		_check(id + " is warned first", _p.hp, full)
		_tick(0.3)
		_check(id + " hurts who stays", _p.hp < full, true)
		_stand(row[1])
		_cast(id)
		_move(row[2])
		_tick(windup + 0.2)
		_check(id + " spares who leaves", _p.hp, float(_p.stats["max_health"]))
	# The swing passes under who jumps, and the ring of brine does too.
	_stand(Vector3(0.0, 0.0, 7.0))
	_cast("salt_swing")
	_p.position.y += 2.4
	_tick(2.0)
	_check("a jump clears the loose arm", _p.hp, float(_p.stats["max_health"]))


## Far up, only the salt off the rings gets there.
func _check_air() -> void:
	_stand(Vector3(0.0, 0.0, 16.0))
	_move(Vector3(0.0, 0.0, 16.0), 12.0)
	for id: String in ["salt_stab_r", "salt_roll", "salt_brine", "salt_swing"]:
		_cast(id)
		_tick(4.5)
	_check("its blows on the ground do not reach 12 m up", _p.hp, float(_p.stats["max_health"]))
	_cast("salt_volley")
	_check("... its salt is thrown there", _casting(), ["salt_volley"])
	_tick(5.0)
	_check("... and it hurts", _p.hp < float(_p.stats["max_health"]), true)


func _check_drop() -> void:
	_quiet()
	_world.enemies.clear()
	_world.enemy_attacks.clear()
	_world.projectiles.clear()
	_p.items["salt_ring"] = 30  # enough for every blow to break salt out
	var a := _world.enemies.spawn("golem", _at + Vector3(12.0, 0.0, 0.0), {}, 1.0)
	var b := _world.enemies.spawn("golem", _at + Vector3(14.0, 0.0, 0.0), {}, 1.0)
	_world.enemies.settle(a)
	_world.enemies.settle(b)
	var full := _world.enemies.hp[b]
	Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": a}, 5.0, "physical", 1.0, {})
	_check("the ring of salt hurts those round the one struck", _world.enemies.hp[b] < full, true)
	_check("... and holds them", _world.enemies.rooted[b] > 0.0, true)


## A fresh, whole player `from` the boss, which stands on its point facing them with no blow of its own under way.
func _stand(from: Vector3) -> void:
	_quiet()
	_world.enemy_attacks.end_casts()
	_world.projectiles.clear()
	_world.enemies.pos[_slot] = _at
	_world.enemies.vel[_slot] = Vector3.ZERO
	_world.enemies.rooted[_slot] = 0.0
	_move(from)


func _move(from: Vector3, up: float = 0.0) -> void:
	var p := _at + from
	p.y = _world.level.height_at(p.x, p.z) + 0.05 + up
	_place(p)


func _place(p: Vector3) -> void:
	_p.position = p
	_p.velocity = Vector3.ZERO
	_p.effects.clear()
	_p.hp = float(_p.stats["max_health"])


## Holds back the blows it would choose itself.
func _quiet() -> void:
	for slot: int in _world.enemy_attacks.carriers:
		_world.enemy_attacks.carriers[slot].wait = 1000.0


func _cast(id: String) -> void:
	_quiet()
	_world.enemies.rooted[_slot] = 0.0
	_world.enemy_attacks.cast(Content.enemy_attacks[id], _slot, _world.enemies.pos[_slot])


func _casting() -> Array:
	return _world.enemy_attacks.casts.map(func(c: Dictionary) -> String: return c.def.id)


func _tick(seconds: float) -> void:
	for k in ceili(seconds / DT):
		_world.tick += 1
		_world.run_time += DT
		_quiet()
		_world.boss_fight.step(DT)
		_world.enemy_attacks.step(DT)
		_world.projectiles.step(DT)


func _check(what: String, got: Variant, want: Variant) -> void:
	if str(got) == str(want):
		return
	_failed += 1
	printerr("[test] salt_colossus: %s: got %s, want %s" % [what, got, want])
