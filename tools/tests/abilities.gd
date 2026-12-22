extends Node
## Ability checks on a real server-side World with the base game loaded: charges, mana and cooldown,
## stuns, the aim that reaches AbilityDef.use, World.aim_ray and the ability.used hook.
## Input goes through Player.receive_input and server_tick, as from a client. Exits with code 1 if a
## check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/abilities.gd

## High above the level, so nothing of it is in the way of the aim.
const SKY := Vector3(0.0, 300.0, 0.0)

var _world: World
var _frames := 0
var _failed := 0
var _seq := 0
## What the test ability's use() saw: [{aim, hit, caster position, hooks seen so far}].
var _uses: Array[Dictionary] = []
## Contexts of ability.used.
var _hooks: Array[Dictionary] = []


func _ready() -> void:
	Mods.load_all("server")
	Content.register_item(ItemDef.new({"id": "test_dash_charge", "ability": "dash"}, "test"))
	Content.register_ability(AbilityDef.new({"id": "test_bolt", "mana_cost": 5.0, "cooldown": 2.0, "use": _use_bolt}, "test"))
	Content.register_item(ItemDef.new({"id": "test_bolt_wand", "ability": "test_bolt"}, "test"))
	Hooks.on("ability.used", func(ctx: Dictionary) -> void: _hooks.append(ctx.duplicate()))
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	# Nothing moves on its own: no director, no enemy AI, no snapshots.
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_check_charges()
	_check_blocked()
	_check_aim()
	_check_hook()
	_check_crouch()  # after _check_hook, which counts the uses before it
	print("[test] abilities: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _use_bolt(world: World, caster: Dictionary, _stacks: int) -> void:
	var aim := world.ref_aim(caster)
	var hit := world.aim_ray(aim.origin, aim.dir, 60.0)
	if hit.enemy >= 0:
		Combat.deal(world, caster, {"kind": "enemy", "id": hit.enemy}, 40.0, "magical", 0.0)
	_uses.append({"aim": aim, "hit": hit, "pos": (world.players[caster.id] as Player).position, "hooks": _hooks.size()})


func _check_charges() -> void:
	# The dash every character has (skill_dash) and two more items with it: three copies of it.
	var p := _player(1, {"skill_dash": 1, "test_dash_charge": 2})
	var dash: Array = p.ability_state["dash"]
	_check("each item that gives the dash adds a charge", dash[2], 3)
	for i in 4:
		_press(p, "dash")
	_check("three dashes in a row, the fourth has no charge", _world.counters.abilities.get("dash", 0), 3)
	_check("each dash costs its mana", p.mana, 50.0 - 30.0, 1.0)
	_check("no charges left", dash[0], 0)
	# The cooldown restores one charge at a time.
	_idle(p, 3.0 + 0.05)
	_check("one charge back after the cooldown", dash[0], 1)


func _check_blocked() -> void:
	var p := _player(2, {"test_bolt_wand": 1})
	p.mana = 4.0
	_press(p, "test_bolt")
	_check("not enough mana: nothing happens", _uses.size(), 0)
	_check("... and the charge is kept", p.ability_state["test_bolt"][0], 1)
	p.mana = 50.0
	Effects.apply(_world, {"kind": "none", "id": 0}, _ref(p), "stun")
	_press(p, "test_bolt")
	_check("stunned: nothing happens", _uses.size(), 0)


func _check_aim() -> void:
	var p := _player(3, {"test_bolt_wand": 1})
	# Aim somewhere else than the player faced before the frame: use() must see the frame's aim.
	_press(p, "test_bolt", 0.7, -0.2)
	_check("the ability was used", _uses.size(), 1)
	if _uses.size() != 1:
		return
	var aim: Dictionary = _uses[0].aim
	_check_vec("use() gets the crosshair of the frame that used it", aim.dir, PlayerMotor.aim_dir(0.7, -0.2))
	_check_vec("... from the gun", aim.origin, PlayerMotor.aim_origin(_uses[0].pos, 0.7))
	_check("nothing in the sky: the ray hits nothing", _uses[0].hit.hit, false)

	# An enemy 12 m away in the crosshair.
	_idle(p, 2.1)
	var from := PlayerMotor.aim_origin(p.position, 0.0)
	var slot := _world.enemies.spawn("spider", from, {}, 25.0)
	# spawn() puts it on the ground; lift it up to the player.
	_world.enemies.pos[slot] = from + Vector3(0.0, -0.5, -12.0)
	var at := _world.enemies.center_of(slot)
	var yaw := PlayerMotor.yaw_to(from, at)
	var d := at - from
	var pitch := atan2(d.y, Vector2(d.x, d.z).length())
	var hp := _world.enemies.hp[slot]
	_press(p, "test_bolt", yaw, pitch)
	_check("the second use happened after the cooldown", _uses.size(), 2)
	if _uses.size() != 2:
		return
	var hit: Dictionary = _uses[1].hit
	_check("aim_ray finds the enemy in the crosshair", hit.enemy, slot)
	_check("... about 12 m away", hit.distance, 12.0, 0.3)
	_check("... and the bolt hurts it", hp - _world.enemies.hp[slot], 40.0, 0.001)
	# A new enemy faces -Z.
	var enemy_aim := _world.ref_aim({"kind": "enemy", "id": slot})
	_check_vec("an enemy aims the way it faces", enemy_aim.dir, Vector3.FORWARD)
	_check_vec("... from its middle", enemy_aim.origin, at)


func _check_hook() -> void:
	_check("ability.used once per use (3 dashes, 2 bolts)", _hooks.size(), 5)
	if _hooks.size() != 5:
		return
	_check("it names the ability", _hooks[0].ability, "dash")
	_check("... the caster", _hooks[0].caster, {"kind": "player", "id": 1})
	_check("... and the item copies", _hooks[0].stacks, 3)
	_check("it runs after use()", _uses[0].hooks, 3)


# --- Helpers -------------------------------------------------------------------

## Crouched, weapon attacks are refused on the server; other abilities still go.
func _check_crouch() -> void:
	var p := _player(4, {"spear": 1, "skill_dash": 1})
	var before := int(_world.counters.abilities.get("spear_throw", 0))
	var dashes := int(_world.counters.abilities.get("dash", 0))
	p.motor["grounded"] = true  # crouching needs the ground; the test player floats in the sky
	_press(p, "spear_throw", 0.0, 0.0, NetConst.BTN_CROUCH)
	_check("crouched: the spear is refused", int(_world.counters.abilities.get("spear_throw", 0)), before)
	_check("... and keeps its charge", p.ability_state["spear_throw"][0], p.ability_state["spear_throw"][2])
	p.motor["grounded"] = true
	_press(p, "dash", 0.0, 0.0, NetConst.BTN_CROUCH)
	_check("crouched: the dash still goes", int(_world.counters.abilities.get("dash", 0)), dashes + 1)
	_press(p, "spear_throw")
	_press(p, "")
	_check("in the dash: the spear waits", int(_world.counters.abilities.get("spear_throw", 0)), before)
	p.motor["burst_time"] = 0.0
	_press(p, "spear_throw")
	_press(p, "")  # it goes when the button is let go
	_check("standing: the spear goes", int(_world.counters.abilities.get("spear_throw", 0)), before + 1)


func _player(peer: int, items: Dictionary) -> Player:
	var p := _world._create_player(peer, "T%d" % peer, false, SKY + Vector3(peer * 5.0, 0.0, 0.0))
	p.items = items
	p.recompute_stats()
	p.hp = p.stats.max_health
	p.mana = p.stats.max_mana
	return p


func _ref(p: Player) -> Dictionary:
	return {"kind": "player", "id": p.peer_id}


## One input frame that presses the ability, as a client sends it, and one server tick.
func _press(p: Player, ability: String, yaw: float = 0.0, pitch: float = 0.0, buttons: int = 0) -> void:
	_seq += 1
	p.receive_input([[_seq, 0.0, 0.0, yaw, pitch, buttons, [Abilities.index_of(ability)], 0]])
	p.server_tick(NetConst.PHYS_DT)
	p.teleport(SKY + Vector3(p.peer_id * 5.0, 0.0, 0.0))


## Server ticks without input for this many seconds; the player stays in the sky.
func _idle(p: Player, seconds: float) -> void:
	for i in ceili(seconds / NetConst.PHYS_DT):
		p.server_tick(NetConst.PHYS_DT)
	p.teleport(SKY + Vector3(p.peer_id * 5.0, 0.0, 0.0))


func _check_vec(what: String, got: Vector3, want: Vector3) -> void:
	_check(what, got.distance_to(want) < 0.001, true)
	if got.distance_to(want) >= 0.001:
		print("         got %s, want %s" % [got, want])


func _check(what: String, got: Variant, want: Variant, tolerance: float = 0.0) -> void:
	var ok: bool
	if tolerance > 0.0:
		ok = absf(float(got) - float(want)) <= tolerance
	else:
		ok = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
