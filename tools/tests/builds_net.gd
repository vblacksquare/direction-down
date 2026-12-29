extends Node
## What mods change of a player's build, over the network against a real local server process: a new character
## (World.set_character) reaches the client and its prediction holds, and so does one who joins later. Exits with code 1
## if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/builds_net.gd

## Every wait is long enough for a machine busy with other work (run.gd reads this).
const TIME_LIMIT := 240.0

var _failed := 0
var _welcomed: Array = []
var _said: Array = []
var _main: Node
var _lobby: Lobby
var _console: Console
var _world: World
var _port := 0
var _dir := OS.get_temp_dir().path_join("dd_builds_%d" % OS.get_process_id())

## A mod both sides run: the server does what the test asks of it.
const MOD := """extends ModBase


func _mod_init() -> void:
	api.effect({"id": "bt_haste", "duration": 60.0, "stats": {"move_speed": 3.0, "max_health": 80.0}})
	api.motor_state({"bt_silent": 0.0})
	api.ability({"id": "bt_spark", "mana_cost": 30.0, "cooldown": 6.0,
		"can_use": func(p: Player, _stacks: int) -> bool: return p.motor.get("bt_silent", 0.0) < 1.0})
	api.item({"id": "bt_spark_item", "ability": "bt_spark", "hidden": true})
	api.on("ability.check", func(ctx: Dictionary) -> void:
		if ctx.ability == "bt_spark":
			ctx.mana *= 0.5)
	api.receive_on_server("do", _do)


func _do(ctx: Dictionary) -> void:
	var p: Player = ctx.world.players[ctx.player.id]
	match str(ctx.data):
		"haste":
			Effects.apply(ctx.world, ctx.player, ctx.player, "bt_haste")
		"calm":
			p.effects.clear()
		"talent":
			ctx.world.set_modifier(ctx.player, "talent", {"move_speed": 2.0, "max_health": 40.0})
		"learn":
			ctx.world.give_item(p, "bt_spark_item")
			ctx.world.set_modifier(ctx.player, "quick", {"cooldown_pct": -50.0,
				"mana_regen": -float(p.stats["mana_regen"])})
		"silence":
			p.motor["bt_silent"] = 1.0
		"mana":
			p.mana = p.stats["max_mana"]
		"essence":
			p.motor["shapeshifter_essence"] = 80.0
"""


func _ready() -> void:
	TranslationServer.set_locale("ru")
	# A file of its own for the key bindings saved on the way.
	Settings.load_file("user://builds_net_test_%d.cfg" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(_dir.path_join("mod"))
	DirAccess.make_dir_recursive_absolute(_dir.path_join("mods"))
	FileAccess.open(_dir.path_join("mod/mod.json"), FileAccess.WRITE).store_string(
		'{"id": "bt", "version": "1.0.0", "api": "1.18", "side": "both"}')
	FileAccess.open(_dir.path_join("mod/main.gd"), FileAccess.WRITE).store_string(MOD)
	Net.args["mods-dir"] = _dir.path_join("mods")
	Net.args["mods-cfg"] = _dir.path_join("mods.cfg")
	# The example of a form runs beside it.
	Net.args["mod-dev"] = _dir.path_join("mod") + ",tools/tests/mods/example_shapeshifter"
	Mods.load_all("client")
	InputSetup.apply()
	InputSetup.apply_mods()
	# The RPCs need the same paths as in the game.
	_main = Node.new()
	_main.name = "Main"
	get_tree().root.add_child.call_deferred(_main)
	_console = Console.new()
	_main.add_child(_console)
	_lobby = Lobby.new()
	_main.add_child(_lobby)
	_run()


func _run() -> void:
	await get_tree().process_frame
	Net.welcomed.connect(func(info: Dictionary) -> void: _welcomed.append(info))
	_console.answered.connect(func(text: String, failed: bool) -> void: _said.append([text, failed]))
	_lobby.start_requested.connect(_enter)
	_port = int(OS.get_environment("PORT")) if OS.get_environment("PORT") != "" else Net.find_free_port()
	Net.args["no-lobby"] = "true"
	_check("the local server starts", Net.launch_local_server(_port), true)
	await _join()
	await _say("director off")
	await _check_character()
	await _check_stats()
	await _check_abilities()
	await _check_levels()
	await _check_form()
	Net.disconnect_from_server()
	Net.stop_local_server()
	DirAccess.remove_absolute(Settings.path)
	print("[test] builds_net: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _join() -> void:
	_check("the host connects", await _connect(), true)
	_lobby.send_join("", Net.host_secret_for("127.0.0.1:%d" % _port))
	await _until(func() -> bool: return _world != null and _world.local_player != null and _world.hud != null, 40.0)


func _check_character() -> void:
	var p := _world.local_player
	await _say("eval world.give_item(world.players.values()[0], \"armor_plate\", 2)")
	await _until(func() -> bool: return int(p.items.get("armor_plate", 0)) == 2)
	_world.autoplay = true
	await _say("eval world.set_character(world.players.values()[0], \"walker\", true)")
	await _until(func() -> bool: return p.character == "hex")
	var walker: CharacterDef = Content.characters["hex"]
	_check("a new character comes to its client", p.character, "hex")
	_check("... with its items, and what was collected stays", [p.items.has(walker.items.keys()[0]),
		p.items.get("armor_plate"), p.items.has("bone_spear")], [true, 2, false])
	await _say_value("eval world.players.values()[0].stats.max_health", str(p.stats["max_health"]))
	_check("... its body is the server's", p.size_scale(), walker.size)
	await _settle()
	await get_tree().create_timer(3.0, true, false, true).timeout
	_check("... and the client predicts it", _corrected(), true)
	await _say("eval world.set_character(world.players.values()[0], \"spearman\")")
	await _until(func() -> bool: return p.character == "navij")
	_check("without keep_items the collected go", [p.character, p.items.has("armor_plate")], ["navij", false])
	await _say("eval world.set_character(world.players.values()[0], \"walker\", true)")
	await _until(func() -> bool: return p.character == "hex")
	_world.autoplay = false
	# A player who joins now is told the character it has.
	_leave()
	await get_tree().create_timer(0.5).timeout
	await _join()
	p = _world.local_player
	_check("whoever joins gets the character", [p.character, p.items.has(walker.items.keys()[0])], ["hex", true])
	await _say("resume")


func _check_stats() -> void:
	var p := _world.local_player
	var speed: float = p.stats.move_speed
	var health: float = p.stats.max_health
	_world.autoplay = true
	_ask("haste")
	await _until(func() -> bool: return p.stats.move_speed > speed)
	_check("an effect's stats reach the client", [p.stats.move_speed, p.stats.max_health], [speed + 3.0, health + 80.0])
	# What a gate on both sides asks about.
	_check("... and the client can ask about the effect", Effects.stacks(_world, {"kind": "player", "id": p.peer_id},
		"bt_haste"), 1)
	await _settle()
	await get_tree().create_timer(3.0, true, false, true).timeout
	_check("... which predicts with them", _corrected(), true)
	_ask("calm")
	await _until(func() -> bool: return p.stats.move_speed == speed)
	_check("... and lets them go", [p.stats.move_speed, p.stats.max_health], [speed, health])
	_ask("talent")
	await _until(func() -> bool: return p.stats.move_speed > speed)
	_check("a modifier reaches the client", [p.stats.move_speed, p.stats.max_health], [speed + 2.0, health + 40.0])
	await _settle()
	await get_tree().create_timer(3.0, true, false, true).timeout
	_check("... which predicts with it", _corrected(), true)
	_world.autoplay = false
	_leave()
	await get_tree().create_timer(0.5).timeout
	await _join()
	p = _world.local_player
	await _until(func() -> bool: return p.stats.move_speed > speed)
	_check("whoever joins gets the modifiers", [p.stats.move_speed, p.stats.max_health], [speed + 2.0, health + 40.0])
	await _say("resume")


## The hero's level (Experience): the server counts it, the client is offered three and takes one.
func _check_levels() -> void:
	var p := _world.local_player
	var experience := _world.experience
	# The test player has been playing: what it killed counts too.
	_world.autoplay = false
	await _say("killall")
	await _say("eval world.experience.new_run()")
	await _until(func() -> bool: return p.hero_level == 1 and experience.offer.is_empty())
	await _say("xp 121")
	await _until(func() -> bool: return experience.waiting == 2 and p.hero_level == 3)
	_check("two levels and what they offer reach the client", [p.hero_level, experience.waiting, experience.offer.size()], [3, 2, 3])
	_check("... with what is left over", roundi(p.xp), 25)
	_check("... and the HUD shows it", (_world.hud.part("level_cards").control as Control).visible, true)
	var id: String = experience.offer[1]
	var copies: int = p.items[id]
	var number := experience.number
	# What its rarity gives.
	var gained := StatLevels.points(experience.offer_rarities[1])
	_check("the second is chosen", experience.pick(1), true)
	_check("... and gone at once, a second press takes nothing", [experience.offer, experience.pick(1)], [[], false])
	await _until(func() -> bool: return experience.number > number)
	_check("... it has risen by as much as its card is rare", p.items[id], copies + gained)
	_check("... in one number, and the client is told which", p.raised.get(id, {}).values(), [gained])
	_check("... and the next offer is there", [experience.waiting, experience.offer.size()], [1, 3])
	# What comes too late, or was never there, is answered with what stands.
	number = experience.number
	experience._c_choose.rpc_id(1, number - 1, 0)
	experience._c_choose.rpc_id(1, number, 7)
	await get_tree().create_timer(0.5, true, false, true).timeout
	_check("a choice from an old offer changes nothing", [experience.number, experience.waiting], [number, 1])
	_leave()
	await get_tree().create_timer(0.5).timeout
	await _join()
	p = _world.local_player
	experience = _world.experience
	await _until(func() -> bool: return experience.waiting == 1 and p.hero_level == 3)
	_check("who comes back finds his level, his ability and his cards", [p.hero_level, p.items[id], experience.offer.size()], [3, copies + gained, 3])
	_check("... and what was raised", p.raised.get(id, {}).values(), [gained])
	await _check_star()
	await _say("resume")


## A shard of a dead star: the client is told the three variations, chooses one and has it in the place of its ability.
func _check_star() -> void:
	var p := _world.local_player
	await _say("eval world.give_item(world.players.values()[0], \"dead_star_shard\", 1)")
	await _until(func() -> bool: return p.star_offer.size() == 3 and p.items.has("dead_star_shard"))
	_check("three variations of abilities of his reach the client", [p.star_offer.size(), p.star_offer.all(func(id: String) -> bool:
		return not p.items.has(id) and p.items.has(Content.root_of(id)))], [3, true])
	var chosen: String = p.star_offer[1]
	_world.variations.give(chosen)
	_check("... gone at once", p.star_offer.size(), 0)
	await _until(func() -> bool: return p.items.has(chosen))
	_check("the chosen one is in the place of its ability, the shard used", [p.items.has(chosen),
		p.items.has(Content.root_of(chosen)), p.items.has("dead_star_shard"), p.star_offer.size()], [true, false, false, 0])
	await _say("eval world.give_item(world.players.values()[0], \"dead_star_shard\", 1)")
	await _until(func() -> bool: return p.star_offer.size() == 3)
	var offered := p.star_offer.duplicate()
	_world.variations.give("spear")
	await _until(func() -> bool: return p.star_offer.size() == 3)
	_check("what was not offered is refused, and the cards come back", [p.star_offer, p.items.has("dead_star_shard")], [offered, true])
	_world.variations.decline()
	await _until(func() -> bool: return not p.items.has("dead_star_shard"))
	_check("none of them: the shard is gone", [p.star_offer.size(), p.items.has("dead_star_shard")], [0, false])


func _check_abilities() -> void:
	var p := _world.local_player
	_ask("learn")
	await _until(func() -> bool: return p.ability_state.has("bt_spark"))
	_ask("mana")
	await get_tree().create_timer(0.5, true, false, true).timeout
	var full := p.mana
	await _settle()
	await _press("bt_spark", func() -> bool: return p.ability_state.bt_spark[0] == 0)
	_check("the client predicts the price and the cooldown of an ability", [p.mana, p.ability_state.bt_spark[0],
		p.ability_state.bt_spark[3]], [full - 15.0, 0, 3.0])
	await get_tree().create_timer(0.5, true, false, true).timeout
	_check("... as the server has them", [p.mana, p.ability_state.bt_spark[0], p.ability_state.bt_spark[3]],
		[full - 15.0, 0, 3.0])
	_ask("silence")
	await _until(func() -> bool: return p.motor.get("bt_silent", 0.0) == 1.0 and p.ability_state.bt_spark[0] == 1)
	await _press("bt_spark")
	await get_tree().create_timer(0.5, true, false, true).timeout
	_check("... and what it holds back", [p.mana, p.ability_state.bt_spark[0]], [full - 15.0, 1])


## The example mod's change of form, as its player sees it.
func _check_form() -> void:
	var p := _world.local_player
	await _say("eval world.set_character(world.players.values()[0], \"shapeshifter\")")
	await _until(func() -> bool: return p.character == "shapeshifter" and p.ability_state.has("shift"))
	_ask("essence")
	await _until(func() -> bool: return float(p.motor.get("shapeshifter_essence", 0.0)) == 80.0)
	await _settle()
	await _press("shift", func() -> bool: return p.character == "shifted_machine")
	_check("the example's hero turns into the machine", [p.character, p.ability_state.has("twin_guns"),
		p.motor.shapeshifter_essence, p.stats.attack_speed_pct], ["shifted_machine", true, 30.0, 40.0])
	_world.autoplay = true
	await _settle()
	await get_tree().create_timer(3.0, true, false, true).timeout
	_check("... which its player predicts", _corrected(), true)
	_world.autoplay = false
	await _press("shift_back", func() -> bool: return p.character == "shapeshifter")
	_check("... and back", [p.character, p.ability_state.has("shift")], ["shapeshifter", true])


## Presses an ability's key the way a click does, and gives the server time to answer. With no window the mouse is never
## captured, so the cursor key is held: the HUD then keeps the input open, as for a character sheet. `done`: what shows
## that it went off; a busy server drops old input frames, a press with them, so it is pressed again.
func _press(id: String, done := Callable()) -> void:
	var p := _world.local_player
	Input.action_press("show_cursor")
	await get_tree().process_frame
	for attempt in 3:
		p._clicked[id] = 0.3
		await get_tree().create_timer(0.8, true, false, true).timeout
		p._clicked.erase(id)
		if not done.is_valid() or done.call():
			break
	Input.action_release("show_cursor")


## Asks the test mod's server to do something.
func _ask(what: String) -> void:
	Net.send_to_mod(1, "bt", "do", what)


## The change itself surprises the prediction: count from after it.
func _settle() -> void:
	await get_tree().create_timer(0.7, true, false, true).timeout
	_world.local_player.corrections = 0
	_world.local_player.max_correction = 0.0


## Some corrections come with a busy machine: input that arrives late.
func _corrected() -> bool:
	var p := _world.local_player
	print("       corrections %d, at most %.2f m" % [p.corrections, p.max_correction])
	return p.corrections < 20


func _enter() -> void:
	_world = World.new()
	_world.name = "World"
	_main.add_child(_world)
	var info: Dictionary = _welcomed.back()
	info["level"] = _lobby.level_info
	_world.setup_client(info, false)


## As main.gd does it.
func _leave() -> void:
	Net.disconnect_from_server()
	_main.remove_child(_world)
	_world.queue_free()
	_world = null
	_console.left_match()


## Sends a command and returns the answer.
func _say(line: String) -> Array:
	var before := _said.size()
	_console.submit(line)
	if line == "resume":
		await get_tree().create_timer(0.5, true, false, true).timeout
		return []
	await _until(func() -> bool: return _said.size() > before)
	var answer: Array = _said.back() if _said.size() > before else ["no answer", true]
	if answer[1]:
		_check("command '%s'" % line, answer[0], "")
	return answer


func _say_value(line: String, want: String) -> void:
	var answer := await _say(line)
	_check(line, str(answer[0]).ends_with(want), true)


func _connect() -> bool:
	var before := _welcomed.size()
	for attempt in 40:
		if Net.connect_to("127.0.0.1", _port) != OK:
			continue
		for i in 20:
			await get_tree().create_timer(0.1).timeout
			if _welcomed.size() > before:
				return true
		Net.disconnect_from_server()
	return false


func _until(done: Callable, seconds := 60.0) -> void:
	for i in int(seconds * 10.0):
		if done.call():
			return
		await get_tree().create_timer(0.1, true, false, true).timeout


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
