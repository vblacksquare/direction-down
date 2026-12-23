extends Node
## Where the third round's features meet, on a real server-side World: the Walker and a change of place, what the
## others are told of it, pings in the players' palette for colour-blind eyes, the phrase wheel's switch, subtitles of
## the new sounds, and the playtest bot's class for the Walker. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/wave3_fit.gd

const BotScript := preload("res://tools/playtest/bot.gd")

var _world: World
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	InputSetup.apply()
	Mods.load_all("server")
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	_world = World.new()
	add_child(_world)
	_world.setup_server(7)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_check_walker_moved()
	_check_walker_seen_by_others()
	_check_palette()
	_check_subtitles()
	_check_bot()
	print("[test] wave3_fit: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _walker(peer: int) -> Player:
	var p := _world._create_player(peer, "W%d" % peer, false, Vector3(0.0, 0.1, 0.0))
	_world.set_character(p, "walker")
	p.hp = p.stats.max_health
	return p


## Puts the body on a wall, in the middle of a leap.
func _hang(p: Player) -> void:
	var grip: Array = SurfaceWalk.fresh()
	grip[SurfaceWalk.NORMAL] = Vector3.BACK
	grip[SurfaceWalk.UP] = Vector3.BACK
	grip[SurfaceWalk.LEAP_TIME] = 0.3
	p.motor["grip"] = grip


func _check_walker_moved() -> void:
	var p := _walker(1)
	_hang(p)
	p.teleport(Vector3(10.0, _world.level.height_at(10.0, 10.0), 10.0))
	_check("a teleport leaves the wall and the leap behind", [SurfaceWalk.normal(p.motor), SurfaceWalk.leaping(p.motor)],
		[Vector3.ZERO, false])
	_check("the Walker has no sprint to turn a walk into", float(p.stats.get("sprint", 0.0)), 0.0)


## Another's motor comes with every third snapshot only (PlayerFeed): the wall it is on has to hold between them.
func _check_walker_seen_by_others() -> void:
	var server := _walker(2)
	var seen := _walker(3)
	_hang(server)
	var full := PlayerFeed.of_others([server.snapshot()], 0)[0] as Array
	var partial := PlayerFeed.of_others([server.snapshot()], NetConst.SNAPSHOT_EVERY)[0] as Array
	_check("only some snapshots carry the motor", [full[5] != null, partial[5] != null], [true, false])
	seen.on_snapshot(full, 0.0)
	seen.on_snapshot(partial, 0.05)
	_check("the others see it on the same wall", SurfaceWalk.normal(seen.motor), Vector3.BACK)


func _check_palette() -> void:
	var mark := {"kind": "spot", "color": 1}
	_check("the usual colour of a mark", Pings.color_of(mark), Pings.COLORS[1])
	Settings.set_value("colorblind", 1)
	_check("... and the players' palette for colour-blind eyes", Pings.color_of(mark), Access.player_color(1))
	_check("... which is another", Pings.color_of(mark) == Pings.COLORS[1], false)
	Settings.set_value("colorblind", 0)
	_check("each of eight players has a shape of their own or a colour", PingView.player_shape(0) != PingView.player_shape(1), true)


func _check_subtitles() -> void:
	var silent: PackedStringArray = []
	for id: String in ["keeper_roar", "keeper_swing", "keeper_chain", "keeper_spout", "keeper_surge", "keeper_lamp",
			"hopper_attack", "grabber_warn", "grabber_snap", "spitter_spit", "spitter_splash", "walker_rail", "walker_mortar",
			"walker_overrun", "walker_leap", "ping", "ping_enemy"]:
		var def: SoundDef = Content.sounds.get(id)
		if def == null or def.subtitle == "" or Describe.t(def.subtitle) == def.subtitle:
			silent.append(id)
	_check("the new sounds that matter have their words", silent, PackedStringArray())


func _check_bot() -> void:
	var p := _walker(4)
	Abilities.sync(p.ability_state, p.items)
	var bot := BotScript.new(_world, p, null, "middling", {}, 1)
	_check("the playtest bot keeps a gunner's distance with the Walker", bot._keep(), BotScript.DISTANCE.guns)


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = typeof(got) == typeof(want) and got == want
	if not ok:
		_failed += 1
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
