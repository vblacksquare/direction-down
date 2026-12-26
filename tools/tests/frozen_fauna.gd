extends Node
## The creatures of the Frozen Reach: registered, with their clips and sockets, living on that planet only. The
## icebreaker sends a crack that can be stepped off and swings its sledge up close; the gaunt rimeling stands still
## until someone is near or hurts it, then goes in rushes with stillness between them. Exits with code 1 if a check
## fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/frozen_fauna.gd

const PLANET := "frozen_reach"
const HOME := ["frozen_hammer", "frozen_blades"]
const CLIPS := {"frozen_hammer": ["idle", "move", "attack", "slam", "appear", "death"],
	"frozen_blades": ["idle", "move", "attack", "appear", "death"]}
const SOCKETS := {"frozen_hammer": ["attack", "slam"], "frozen_blades": ["attack"]}
const SEED := 2
const DT := 1.0 / 30.0

var _world: World
var _p: Player
var _ground := Vector3.ZERO
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("client")
	_world = World.new()
	_world.name = "World"
	add_child(_world)
	_world.setup_server(SEED)
	_world.set_physics_process(false)
	_world.set_process(false)
	# About these two alone: no moods taking a creature round first (tools/tests/enemy_tactics.gd).
	_world.set_rule("enemy_mood_time", 0.0, "test")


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
	_find_ground()
	_check_crack()
	_check_sledge()
	_check_rimeling()
	print("[test] frozen_fauna: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_registry() -> void:
	for id: String in HOME:
		var def: EnemyDef = Content.enemies.get(id)
		_check(id + " is a creature with a model, a name and a line", [def != null and def.faction == "fauna",
			def != null and ResourceLoader.exists(def.model), tr("ENEMY_" + id.to_upper()) != "ENEMY_" + id.to_upper(),
			tr("ENEMY_%s_LORE" % id.to_upper()) != "ENEMY_%s_LORE" % id.to_upper()], [true, true, true, true])
		var file := FileAccess.get_file_as_string(def.model.get_basename() + ".anim.json")
		var anim: Dictionary = JSON.parse_string(file)
		_check(id + " has its clips", CLIPS[id].filter(func(c: String) -> bool: return not anim.clips.has(c)), [])
		var sockets: Array = anim.sockets.values().map(func(s: Dictionary) -> String: return str(s.clip))
		_check("... and where its blows land", SOCKETS[id].filter(func(c: String) -> bool: return c not in sockets), [])
	_check("they live on the Frozen Reach", HOME.filter(func(id: String) -> bool: return not Fauna.of(PLANET).has(id)),
		[])
	_check("... and not on the first planet", HOME.filter(func(id: String) -> bool: return Fauna.of("").has(id)), [])
	_check("what they say has names", ["CAPTION_FROZEN_CRACK", "CAPTION_FROZEN_BURST",
		"CAPTION_FROZEN_BLADES"].filter(func(k: String) -> bool: return tr(k) == k), [])


## An open, level stretch 30 m long.
func _find_ground() -> void:
	var level := _world.level
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for k in 20000:
		var p := Vector3(rng.randf_range(-150.0, 150.0), 0.0, rng.randf_range(-150.0, 150.0))
		p.y = level.height_at(p.x, p.z)
		var open := not level.is_water(p.x, p.z)
		for dx in range(-4, 31, 2):
			for dz: float in [-4.0, 0.0, 4.0]:
				open = open and absf(level.height_at(p.x + dx, p.z + dz) - p.y) < 0.35
		if open:
			_ground = p
			break
	_check("there is open ground to try them on", _ground != Vector3.ZERO, true)


func _clear() -> void:
	_world.enemies.clear()
	_world.enemy_roles.clear()
	_world.enemy_attacks.clear()
	_world.projectiles.clear()
	_world.events.clear()


func _place(p: Vector3) -> void:
	_p.position = p
	_p.velocity = Vector3.ZERO
	_p.effects.clear()
	_p.hp = float(_p.stats["max_health"])


## Steps the enemies, as a tick of the server does; `watch` is called after each step.
func _step(seconds: float, watch: Callable = Callable()) -> void:
	for k in int(seconds / DT):
		_world.tick += 1
		_world.run_time += DT
		_world.enemies.step(DT)
		_world.enemy_roles.step(DT)
		_world.enemy_attacks.step(DT)
		_world.projectiles.step(DT)
		if watch.is_valid():
			watch.call()


## Waits, at most `seconds`, until an attack is shown; true if one is.
func _until_shown(seconds: float) -> bool:
	for k in int(seconds / DT):
		if not _world.enemy_attacks.casts.is_empty():
			return true
		_step(DT)
	return false


func _lost() -> float:
	return float(_p.stats["max_health"]) - _p.hp


func _check_crack() -> void:
	_clear()
	_place(_ground + Vector3(9.0, 0.0, 0.0))
	_world.enemies.spawn("frozen_hammer", _ground, {}, 1.0)
	_check("from afar it sends a crack", _until_shown(3.0), true)
	if _world.enemy_attacks.casts.is_empty():
		return
	var telegraph: Dictionary = _world.enemy_attacks.casts[0].telegraph
	_check("... to where its target stands", [telegraph.shape, absf(float(telegraph.values.length) - 9.0) < 0.6],
		["frozen_crack", true])
	_check("... harmless while it is shown", _lost(), 0.0)
	_step(1.3)
	_check("standing on the line: hurt", _lost() > 0.0, true)

	_clear()
	_place(_ground + Vector3(9.0, 0.0, 0.0))
	_world.enemies.spawn("frozen_hammer", _ground, {}, 1.0)
	_until_shown(3.0)
	_p.position += Vector3(0.0, 0.0, 3.5)
	_step(1.3)
	_check("stepped off the line: unhurt", _lost(), 0.0)

	_clear()
	_place(_ground + Vector3(9.0, 0.0, 0.0))
	_world.enemies.spawn("frozen_hammer", _ground, {}, 1.0)
	_until_shown(3.0)
	_p.position = _ground + Vector3(5.0, 0.0, 0.0)
	_step(1.3)
	_check("the whole line counts, not only its end", _lost() > 0.0, true)


func _check_sledge() -> void:
	_clear()
	_place(_ground + Vector3(1.8, 0.0, 0.0))
	_world.enemies.spawn("frozen_hammer", _ground, {}, 1.0)
	var cracks := [0]
	# It comes up out of the ground and waits its first turn before it swings.
	_step(5.0, func() -> void: cracks[0] += _world.enemy_attacks.casts.size())
	_check("up close it swings the sledge itself", [_lost() > 0.0, cracks[0]], [true, 0])


func _check_rimeling() -> void:
	var enemies := _world.enemies
	_clear()
	_place(_ground + Vector3(24.0, 0.0, 0.0))
	var slot := enemies.spawn("frozen_blades", _ground, {}, 1.0)
	var from := enemies.pos[slot]
	_step(3.0)
	_check("far from everyone it stands like the others in the ice", enemies.pos[slot].distance_to(from) < 0.2, true)
	enemies.hp[slot] -= 5.0
	_step(2.0)
	_check("hurt, it comes", enemies.pos[slot].x - from.x > 3.0, true)

	_clear()
	_place(_ground + Vector3(24.0, 0.0, 0.0))
	slot = enemies.spawn("frozen_blades", _ground, {}, 1.0)
	from = enemies.pos[slot]
	_step(19.0)
	_check("nobody coming, it does not stand for good", enemies.pos[slot].distance_to(from) > 3.0, true)

	_clear()
	_place(_ground + Vector3(10.0, 0.0, 0.0))
	slot = enemies.spawn("frozen_blades", _ground, {}, 1.0)
	# [ticks moving fast, ticks standing] on the way to its target, and how often it went from one to the other
	var moved := [0, 0, 0]
	var last := [enemies.pos[slot], false]
	_step(3.5, func() -> void:
		var step: float = enemies.pos[slot].distance_to(last[0])
		var fast := step > 4.0 * DT
		moved[0 if fast else 1] += 1
		if fast != bool(last[1]):
			moved[2] += 1
		last[0] = enemies.pos[slot]
		last[1] = fast)
	_check("near, it goes in rushes with stillness between", [moved[0] > 8, moved[1] > 25, moved[2] >= 2],
		[true, true, true])
	_step(2.0)
	_check("... and cuts at the end of one", _lost() > 0.0, true)


func _check(what: String, got: Variant, want: Variant) -> void:
	if str(got) == str(want):
		return
	_failed += 1
	printerr("[test] frozen_fauna: %s: got %s, want %s" % [what, got, want])
