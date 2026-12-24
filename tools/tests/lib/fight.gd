extends Node
## A fight that goes on by itself, for counting what it makes (card_churn.gd, fight_churn.gd): a match with a local
## server, a ring of enemies kept up round a hero who cannot die, and the hero using all he has, as the keys would.

## Seconds of the run between fresh enemies, and how many of each come.
const WAVE := 1.5
const SPIDERS := 10
const GOLEMS := 2

var _main: Node
var _down: Array = []
var _press: Array = []
var _look_at := Vector3.ZERO
var _held := 0


func begin(name: String) -> bool:
	Net.args["settings"] = "user://%s_settings.cfg" % name
	Net.args["profile"] = "user://%s_profile.json" % name
	Net.args["no-announce"] = "true"
	Net.args["no-lobby"] = "true"
	Net.args["character"] = "spearman"
	_main = load("res://src/main.tscn").instantiate()
	_main.name = "Main"
	get_tree().root.add_child(_main)
	# As many effects as are asked for: thinned out in chaos, the counts would follow the machine's load.
	Settings.values.auto_effects = false
	await wait(1.0)
	var port := int(OS.get_environment("PORT")) if OS.get_environment("PORT") != "" else Net.find_free_port()
	var save := ProjectSettings.globalize_path("user://%s_run.json" % name)
	if not Net.launch_local_server(port, ["--seed=21", "--run-save=%s" % save]):
		printerr("[%s] the local server does not start" % name)
		return false
	await wait(1.0)
	_main._connect("127.0.0.1:%d" % port)
	await until(func() -> bool:
		var world: World = _main.world
		return world != null and world.local_player != null and world.loading_screen == null \
			and world.get_node_or_null("EffectWarmup") == null)
	if _main.world == null or _main.world.local_player == null:
		printerr("[%s] never got into the match" % name)
		return false
	_main.world.local_player.scripted_input = _drive.bind(_main.world.local_player)
	for cheat: String in ["director off", "undying on", "infinitemana on", "gold 100000"]:
		cmd(cheat)
	await wait(0.5)
	return true


func end() -> void:
	_main._leave_game()
	Net.stop_local_server()


## Gives these cards, `stacks` of each, and nothing else.
func deal(cards: Array, stacks: int) -> void:
	cmd("killall")
	cmd("despawn")
	cmd("cleareffects")
	cmd("clearitems")
	await wait(0.4)
	for id: String in cards:
		cmd("give %s %d" % [id, stacks])
		await wait(0.03)
	await wait(0.5)


## Fights for `seconds` of the run; returns how many went by.
func run(seconds: float) -> float:
	var world: World = _main.world
	var began := world.run_time
	var next_wave := 0.0
	var turn := 0
	while world.run_time - began < seconds:
		if world.run_time >= next_wave:
			next_wave = world.run_time + WAVE
			cmd("spawn spider %d - 3" % SPIDERS)
			cmd("spawn golem %d - 2" % GOLEMS)
			turn += 1
		var p: Player = world.local_player
		var nearest: Variant = _nearest()
		_look_at = nearest if nearest != null else p.position + Vector3(0.0, 1.0, -6.0)
		_press = []
		for id: String in p.ability_state.keys():
			# The blow by the keys held, the knives and the rest tapped by turns.
			var def: AbilityDef = Content.abilities[id]
			if def.hold or (turn % 2 == 0 and _held % 40 == 0):
				_press.append(id)
		_held += 1
		await get_tree().physics_frame
	_press = []
	return world.run_time - began


func cmd(line: String) -> void:
	_main.console.submit(line)


func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func until(done: Callable, seconds := 120.0) -> void:
	for i in int(seconds / 0.05):
		if done.call():
			return
		await get_tree().create_timer(0.05, true, false, true).timeout


## The enemy to hit, or null without one.
func _nearest() -> Variant:
	var world: World = _main.world
	var found: Variant = world.bot_find_enemy(world.local_player.position)
	return found + Vector3(0.0, 0.4, 0.0) if found != null else null


func _drive(p: Player) -> Array:
	var from := p.eye()
	var d := _look_at - from
	var pressed: Array = []
	for id: String in _press:
		if (Content.abilities[id] as AbilityDef).hold or id not in _down:
			pressed.append(Abilities.index_of(id))
	_down = _press.duplicate()
	return [p.seq, 0.0, 0.0, PlayerMotor.yaw_to(from, _look_at), atan2(d.y, Vector2(d.x, d.z).length()), 0, pressed,
		p.world.enemy_view.view_tick(Time.get_ticks_msec() / 1000.0)]
