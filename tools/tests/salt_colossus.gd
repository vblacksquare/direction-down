extends Node
## The Salt Waste's boss, the Salt Colossus (mods/core/salt_colossus.gd, docs/bosses/salt_colossus.md), on a server World:
## registered with its model, bones and clips, comes when called and has every ability from full health to none; each one
## strikes who stays and spares who leaves, jumps or hides; its ring comes back; its brine leaves walls of salt that hold
## the sluice back; it strides while it throws; what it leaves behind ends, and with it. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/salt_colossus.gd

const Looks := preload("res://mods/core/salt_colossus_fx.gd")

const DT := 1.0 / 30.0
const ID := "salt_colossus"
const CLIPS := ["idle", "walk", "idle@2", "walk@2", "attack", "stab_r", "stab_l", "roll", "brine", "brine_loop",
	"brine_end", "volley", "volley_loop", "volley_end", "swing", "sluice", "sluice_loop", "sluice_end", "arrival",
	"roar", "death"]
## What it chooses between; the ring coming back, the walls and the footfalls follow from these.
const ATTACKS := ["salt_stab_r", "salt_stab_l", "salt_roll", "salt_brine", "salt_volley", "salt_swing", "salt_sluice"]

var _world: World
var _p: Player
var _fight := -1
var _slot := -1
var _at := Vector3.ZERO
var _frames := 0
var _failed := 0
## attack id -> times it has hit the player since the last _stand.
var _hits: Dictionary = {}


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
	Hooks.on("damage.after", _count)


func _count(ctx: Dictionary) -> void:
	var id := str(ctx.tags.get("enemy_attack", ""))
	if ctx.target.get("kind", "") == "player" and id != "":
		_hits[id] = int(_hits.get(id, 0)) + 1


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
	_check_one_phase()
	_check_dodged()
	_check_ring_back()
	_check_brine_walls()
	_check_sluice()
	_check_strides()
	_check_on_the_move()
	_check_air()
	_check_mind()
	_check_drop()
	_check_death()
	print("[test] salt_colossus: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_registry() -> void:
	var def: EnemyDef = Content.enemies.get(ID)
	_check("it is a boss with a model, a name, a line and lore", [def != null and not def.boss.is_empty(),
		ResourceLoader.exists(def.model)] + ["ENEMY_SALT_COLOSSUS", "ENEMY_SALT_COLOSSUS_LINE",
		"ENEMY_SALT_COLOSSUS_LORE"].map(func(k: String) -> bool: return tr(k) != k), [true, true, true, true, true])
	_check("one phase, with no name", [def.boss.phases.size(), def.boss.phases[0].has("name_key")], [1, false])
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


## The same from the first second to the last: every ability, and nothing that turns blows away.
func _check_one_phase() -> void:
	for share: float in [1.0, 0.7, 0.45, 0.2, 0.02]:
		_world.enemies.hp[_slot] = _world.enemies.max_hp[_slot] * share
		_tick(0.3)
		var has := _world.enemy_attacks.attacks_of(_slot)
		_check("at %d%% it has every ability" % roundi(share * 100.0),
			ATTACKS.filter(func(a: String) -> bool: return not a in has), [])
		var before := _world.enemies.hp[_slot]
		Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": _slot}, 1.0, "physical", 0.0, {})
		_check("... and is hurt by a blow", _world.enemies.hp[_slot] < before, true)
	_world.enemies.hp[_slot] = _world.enemies.max_hp[_slot]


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
		_check(id + " is warned first", _hit(id), 0)
		_tick(0.3)
		_check(id + " hurts who stays", _hit(id), 1)
		_stand(row[1])
		_cast(id)
		_move(row[2])
		_tick(windup + 0.2)
		_check(id + " spares who leaves", _hit(id), 0)
	# The swing passes under who jumps.
	_stand(Vector3(0.0, 0.0, 7.0))
	_cast("salt_swing")
	_p.position.y += 2.4
	_tick(2.0)
	_check("a jump clears the loose arm", _hit("salt_swing"), 0)


## The ring comes home by a bow through whoever was beside its lane, and they have the time to step off it.
func _check_ring_back() -> void:
	var beside := Vector3(5.0, 0.0, 12.0)
	_stand(beside)
	_cast_at("salt_roll", Vector3(0.0, 0.0, 16.0))
	_tick(1.7)
	_check("the lane misses who stands beside it", _hit("salt_roll"), 0)
	_check("... and the ring turns for home", "salt_roll_back" in _casting(), true)
	_tick(1.5)
	_check("... through them", _hit("salt_roll_back"), 1)
	_stand(beside)
	_cast_at("salt_roll", Vector3(0.0, 0.0, 16.0))
	_tick(1.7)
	_move(Vector3(-8.0, 0.0, 12.0))
	_tick(1.5)
	_check("... and misses who has stepped off the bow", _hit("salt_roll_back"), 0)


## The brine leaves walls, which stand, hurt whoever is where one grows, and give way.
func _check_brine_walls() -> void:
	_stand(Vector3(0.0, 0.0, 12.0))
	_cast("salt_brine")
	_move(Vector3(30.0, 0.0, 12.0))
	_tick(1.6)
	var pooling := _casting().count("salt_crystal")
	_check("the brine pools where walls will stand", pooling, 3)
	_check("... with none up yet", Looks.walls(_world).size(), 0)
	_tick(1.7)
	_check("... and stands up as walls", Looks.walls(_world).size(), 3)
	_stand(Vector3(0.0, 0.0, 12.0))
	var mound := _mound(3.5)
	_cast("salt_brine")
	_move(Vector3(30.0, 0.0, 12.0))
	_tick(3.3)
	_check("standing on a mound, it leaves them all the same", Looks.walls(_world).size(), 3)
	_world.solids.remove(mound)
	var near := Looks.walls(_world).filter(func(w: Dictionary) -> bool: return _away(w.center, _p.position) < 40.0)
	_check("... where its hero can run to them", near.is_empty(), false)
	_stand(Vector3(0.0, 0.0, 14.0))
	_wall_at(Vector3(20.0, 0.0, 20.0))
	Looks.walls(_world)[0].data.born = _world.run_time - 45.0
	_tick(0.2)
	_check("an old wall crumbles", Looks.walls(_world).size(), 0)
	_stand(Vector3(0.0, 0.0, 8.0))
	_wall_at(Vector3(0.0, 0.0, 8.0))
	_cast("salt_stab_r")
	_tick(1.3)
	_check("a blade breaks the wall it lands on", Looks.walls(_world).size(), 0)
	_stand(Vector3(0.0, 0.0, 14.0))
	_wall_at(Vector3(0.0, 0.0, 9.0))
	_world.enemies.pos[_slot] = _world.enemies.pos[_slot] + Vector3(0.0, 0.0, 7.0)
	_tick(0.2)
	_check("... and so does the boss that walks into one", Looks.walls(_world).size(), 0)
	_stand(Vector3(0.0, 0.0, 14.0))
	_world.enemy_attacks.cast(Content.enemy_attacks["salt_crystal"], -1, _p.position)
	_tick(1.5)
	_check("a wall is warned before it grows", _hit("salt_crystal"), 0)
	_tick(0.3)
	_check("... and hurts who stands where it does", _hit("salt_crystal"), 1)


## The sluice: the torrent hits once whoever it passes, not who is behind a wall, between its legs or far above.
func _check_sluice() -> void:
	var out := Vector3(0.0, 0.0, 16.0)
	_stand(out)
	_cast("salt_sluice")
	_tick(2.9)
	_check("the sluice is warned first", _hit("salt_sluice"), 0)
	_tick(5.5)
	_check("... and hits who stands in the open, once", _hit("salt_sluice"), 1)
	_stand(out)
	_wall_at(Vector3(0.0, 0.0, 12.0))
	_cast("salt_sluice")
	_tick(8.4)
	_check("a wall holds it back", _hit("salt_sluice"), 0)
	_check("... and gives way behind it", Looks.walls(_world).size(), 0)
	_stand(out)
	var mound := _mound(4.0)
	_cast("salt_sluice")
	_tick(8.4)
	_check("... from a mound as well", _hit("salt_sluice"), 1)
	_world.solids.remove(mound)
	_stand(Vector3(0.0, 0.0, 5.0))
	_cast("salt_sluice")
	_tick(8.4)
	_check("it passes over who is between its legs", _hit("salt_sluice"), 0)
	for row: Array in [[12.0, 1], [20.0, 0]]:
		_stand(out)
		_move(out, row[0])
		_cast("salt_sluice")
		_tick(8.4)
		_check("%d m up it %s" % [int(row[0]), "reaches" if row[1] == 1 else "does not reach"], _hit("salt_sluice"), row[1])


## Great strides while it throws: it closes in, and each blade's fall is shown where it lands.
func _check_strides() -> void:
	_stand(Vector3(0.0, 0.0, 30.0))
	_cast("salt_volley")
	_tick(0.1)
	var falls := _world.enemy_attacks.casts.filter(func(c: Dictionary) -> bool: return c.def.id == "salt_footfall")
	_check("its three steps are shown as the throw begins", falls.size(), 3)
	var first: Vector3 = falls[0].telegraph.points[0] if not falls.is_empty() else _at
	_tick(1.4)
	var by := _away(_world.enemies.pos[_slot], first)
	_check("the first blade comes down beside where it has got to", by > 1.0 and by < 3.5, true)
	_tick(2.0)
	_check("three strides close half the way", _away(_world.enemies.pos[_slot], _at) > 15.0, true)
	_stand(Vector3(0.0, 0.0, 30.0))
	_move(Vector3(0.0, 0.0, 30.0), 12.0)
	_cast("salt_volley")
	_tick(3.4)
	_check("under a flyer it strides on, with no blade to warn of", [_casting().count("salt_footfall"), _hit("salt_footfall"),
		_away(_world.enemies.pos[_slot], _at) > 15.0], [0, 0, true])
	for moved: Array in [[0.0, 1], [9.0, 0]]:
		_stand(Vector3(0.0, 0.0, 30.0))
		_cast("salt_volley")
		_tick(0.1)
		var shown := _world.enemy_attacks.casts.filter(func(c: Dictionary) -> bool: return c.def.id == "salt_footfall")
		var spot: Vector3 = shown[1].telegraph.points[0] if shown.size() > 1 else _p.position
		_place(spot + Vector3(moved[0], 0.1, 0.0))
		_tick(2.4)
		_check("a footfall %s" % ("hurts who is under it" if moved[1] == 1 else "spares who leaves"),
			_hit("salt_footfall"), moved[1])


## Its sweep and its throw are done on the move, its brine is not.
func _check_on_the_move() -> void:
	for row: Array in [["salt_swing", true], ["salt_brine", false]]:
		_stand(Vector3(0.0, 0.0, 20.0))
		_cast(row[0])
		for k in 36:
			_tick(DT)
			_world.enemies.step(DT)
		_check("%s is %s" % [row[0], "walked through" if row[1] else "done standing"],
			_away(_world.enemies.pos[_slot], _at) > 0.6, row[1])


## Far up, only the salt off the rings and the torrent get there.
func _check_air() -> void:
	_stand(Vector3(0.0, 0.0, 16.0))
	_move(Vector3(0.0, 0.0, 16.0), 12.0)
	for id: String in ["salt_stab_r", "salt_roll", "salt_brine", "salt_swing"]:
		_cast(id)
		_tick(4.5)
	_check("its blows on the ground do not reach 12 m up", _hits, {})
	_quiet()
	_world.enemy_attacks.end_casts()
	_cast("salt_volley")
	_check("... its salt is thrown there", "salt_volley" in _casting(), true)
	_tick(5.0)
	_check("... and it hurts", _hit("salt_volley") > 0, true)


## The sluice is opened only when there is something to hide behind.
func _check_mind() -> void:
	_stand(Vector3(0.0, 0.0, 20.0))
	_check("with no walls the sluice stays shut", _weighed().has("salt_sluice"), false)
	_wall_at(Vector3(0.0, 0.0, 14.0))
	_check("... and with one near its hero it is what comes next", float(_weighed().get("salt_sluice", 0.0)) > 2.0, true)
	_move(Vector3(40.0, 0.0, 0.0))
	_check("... not for a hero who could not get there", _weighed().has("salt_sluice"), false)


func _weighed() -> Dictionary:
	var scores := {}
	var targets := {}
	for id: String in ATTACKS:
		scores[id] = 1.0
		targets[id] = 1
	Hooks.emit("boss.choose", {"world": _world, "enemy": _slot, "def_id": ID, "scores": scores, "targets": targets})
	return scores


func _check_drop() -> void:
	_quiet()
	_world.enemy_attacks.end_casts()
	_world.projectiles.clear()
	_p.items["salt_ring"] = 30  # enough for every blow to break salt out
	var a := _world.enemies.spawn("golem", _at + Vector3(32.0, 0.0, 0.0), {}, 1.0)
	var b := _world.enemies.spawn("golem", _at + Vector3(34.0, 0.0, 0.0), {}, 1.0)
	_world.enemies.settle(a)
	_world.enemies.settle(b)
	var full := _world.enemies.hp[b]
	Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": a}, 5.0, "physical", 1.0, {})
	_check("the ring of salt hurts those round the one struck", _world.enemies.hp[b] < full, true)
	_check("... and holds them", _world.enemies.rooted[b] > 0.0, true)
	_p.items.erase("salt_ring")


## It falls, and what it left on the floor or on its way goes with it: with another boss still up, too, when the game
## ends nothing but the fallen one's own casts.
func _check_death() -> void:
	_check("another boss is called", _world.boss_fight.call_boss(ID, _at + Vector3(50.0, 0.0, 0.0)) >= 0, true)
	_stand(Vector3(0.0, 0.0, 16.0))
	_wall_at(Vector3(8.0, 0.0, 10.0))
	_cast("salt_volley")
	_tick(0.1)
	_world.enemy_attacks.cast(Content.enemy_attacks["salt_crystal"], -1, _at + Vector3(-10.0, 0.0, 8.0))
	if not _world.enemy_attacks.casts.is_empty():
		_world.enemy_attacks.casts.back().telegraph.values.owner = _slot
	_check("steps and a wall are on their way", _casting().filter(func(a: String) -> bool:
		return a in ["salt_footfall", "salt_crystal"]).size(), 4)
	Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": _slot}, 1.0e9, "physical", 0.0, {})
	_tick(0.3)
	_check("it falls", _world.enemies.alive[_slot], 0)
	_check("... its walls with it", Looks.walls(_world).size(), 0)
	_check("... and what was on its way", _casting().filter(func(a: String) -> bool:
		return a in ["salt_footfall", "salt_crystal", "salt_roll_back"]), [])


## A fresh, whole player `from` the boss, which stands on its point facing them with no blow of its own under way and no
## wall on the floor.
func _stand(from: Vector3) -> void:
	_quiet()
	_world.enemy_attacks.end_casts()
	_world.projectiles.clear()
	for wall: Dictionary in Looks.walls(_world):
		_world.solids.remove(wall.id)
	_world.enemies.pos[_slot] = _at
	_world.enemies.vel[_slot] = Vector3.ZERO
	_world.enemies.rooted[_slot] = 0.0
	_world.enemies.yaw[_slot] = atan2(-from.x, -from.z)
	_move(from)
	_tick(DT)
	_hits.clear()


func _move(from: Vector3, up: float = 0.0) -> void:
	var p := _at + from
	p.y = _world.level.height_at(p.x, p.z) + 0.05 + up
	_place(p)


func _place(p: Vector3) -> void:
	_p.position = p
	_p.velocity = Vector3.ZERO
	_p.effects.clear()
	_p.hp = float(_p.stats["max_health"])


## A rock under the boss, `tall` metres, that it stands on: the ground there is that much higher.
func _mound(tall: float) -> int:
	var id := _world.solids.add({"center": _at + Vector3(0.0, tall * 0.5, 0.0), "size": Vector3(5.0, tall, 5.0)})
	_world.enemies.pos[_slot] = _at + Vector3(0.0, tall, 0.0)
	return id


## A wall of salt `from` the boss, broadside to it.
func _wall_at(from: Vector3) -> void:
	var at := _at + from
	at.y = _world.level.height_at(at.x, at.z) + 1.4
	_world.solids.add({"center": at, "size": Vector3(6.5, 3.4, 1.6), "yaw": atan2(-from.x, -from.z), "color": Looks.SALT,
		"data": {"salt_wall": true, "owner": _slot, "born": _world.run_time}})


func _away(a: Vector3, b: Vector3) -> float:
	return Vector2(b.x - a.x, b.z - a.z).length()


## Holds back the blows it would choose itself.
func _quiet() -> void:
	for slot: int in _world.enemy_attacks.carriers:
		_world.enemy_attacks.carriers[slot].wait = 1000.0


func _cast(id: String) -> void:
	_quiet()
	_world.enemies.rooted[_slot] = 0.0
	_p.hp = float(_p.stats["max_health"])
	_world.enemy_attacks.cast(Content.enemy_attacks[id], _slot, _world.enemies.pos[_slot])


## The same, turned to `from` the boss rather than to the player.
func _cast_at(id: String, from: Vector3) -> void:
	var was := _p.position
	_move(from)
	_cast(id)
	_place(was)


func _casting() -> Array:
	return _world.enemy_attacks.casts.map(func(c: Dictionary) -> String: return c.def.id)


func _hit(id: String) -> int:
	return int(_hits.get(id, 0))


func _tick(seconds: float) -> void:
	for k in ceili(seconds / DT - 0.001):
		_world.tick += 1
		_world.run_time += DT
		_quiet()
		_p.hp = float(_p.stats["max_health"])
		Hooks.emit("run.tick", {"world": _world, "delta": DT, "time": _world.run_time})
		_world.boss_fight.step(DT)
		_world.enemy_attacks.step(DT)
		_world.projectiles.step(DT)


func _check(what: String, got: Variant, want: Variant) -> void:
	if str(got) == str(want):
		return
	_failed += 1
	printerr("[test] salt_colossus: %s: got %s, want %s" % [what, got, want])
