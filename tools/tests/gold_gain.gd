extends Node
## Money gained is seen: a container or a camp that pays says from where and what each got, the purse counts up with
## "+25" beside it, and what bursts out of the object adds up. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/gold_gain.gd

var _world: World
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	UiTheme.install()
	InputSetup.apply()
	Mods.load_all("client")
	var info := ModInfo.new()
	info.id = "test"
	ModApi.new(info).currency({"id": "echo", "color": Color(0.55, 0.9, 1.0)})
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)
	# Amounts are checked against the whole of what is paid.
	Dials.set_rule("gold_income", 1.0, "console")


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames == 3:
		set_physics_process(false)
		_run()


func _run() -> void:
	_check_server()
	_check_burst()
	await _check_purse()
	print("[test] gold_gain: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _player(peer: int, pos: Vector3) -> Player:
	Net.accepted_peers[peer] = "p%d" % peer
	var p := _world._create_player(peer, "p%d" % peer, true, pos)
	p.hp = p.stats["max_health"]
	return p


func _check_server() -> void:
	_world.objects.list.clear()
	var a := _player(1, Vector3(0.0, 0.1, 0.0))
	var b := _player(2, Vector3(20.0, 0.1, 0.0))
	var at := Vector3(0.0, 0.0, -1.5)
	var barrel: Dictionary = _world.objects.list[_world.objects.add("barrel", at)]
	_world.player_interact(a)
	_check("a barrel says where it paid, what each got and who", [barrel.used, _world.last_gain],
		[true, ["", at, 3.0, [1, 2]]])
	_world.last_gain = []
	_world._share_gold(10.0)
	_check("a kill's gold has no place to burst from", [a.gold, b.gold, _world.last_gain], [8.0, 8.0, []])
	# A mod's currency paid as a container pays is shown from it; with no place, nowhere.
	var pay := func(ctx: Dictionary) -> void: _world.currencies.add(_world.players[ctx.player.id], "echo", 3.0, "test")
	Hooks.on("object.used", pay)
	var other: Dictionary = _world.objects.list[_world.objects.add("barrel", at)]
	_world.player_interact(a)
	_check("a currency added by a mod at a barrel bursts from it too", [other.used, _world.last_gain],
		[true, ["echo", at, 3.0, [1]]])
	Hooks.off("object.used", pay)
	_world.last_gain = []
	_world.currencies.add(a, "echo", 2.0)
	_check("... added elsewhere it has no place", [_world.currencies.of(a, "echo"), _world.last_gain], [5.0, []])
	_world.currencies.add(a, "echo", 2.0, "", at)
	_check("... unless the caller names one", _world.last_gain, ["echo", at, 2.0, [1]])
	_check("the place is forgotten after the payment", _world.gain_from.is_finite(), false)


func _check_burst() -> void:
	var stage := Node3D.new()
	add_child(stage)
	var target := Node3D.new()
	stage.add_child(target)
	var first := Fx.show("gain", stage, {"position": Vector3(5.0, 0.0, 0.0), "amount": 25.0, "player": target}) as GoldBurst
	var near := Fx.show("gain", stage, {"position": Vector3(6.0, 0.0, 0.0), "amount": 9.0, "player": target}) as GoldBurst
	_check("payments close by add up into one number", [near == first, first.total, first._label.text],
		[true, 34.0, "+$34"])
	var far := Fx.show("gain", stage, {"position": Vector3(40.0, 0.0, 0.0), "amount": 5.0}) as GoldBurst
	var echo := Fx.show("gain", stage, {"position": Vector3(5.0, 0.0, 0.0), "amount": 3.0, "currency": "echo"}) as GoldBurst
	_check("far away or another money is a number of its own", [far != first, echo != first, echo._label.text],
		[true, true, "+3 %s" % tr("CURRENCY_ECHO")])
	var coins := first._coins.size()
	for i in 80:
		first._process(0.025)
	_check("the coins reach the player and are gone, the number lasts", [coins > 0, first._coins.size(),
		first.is_queued_for_deletion()], [true, 0, false])
	for i in 40:
		first._process(0.05)
	_check("... and then goes too", first.is_queued_for_deletion(), true)
	stage.queue_free()


func _check_purse() -> void:
	var me: Player = _world.players[1]
	_world.local_player = me
	me.gold = 100.0
	var hud := Hud.new()
	add_child(hud)
	hud.world = _world
	hud.set_process(false)
	await get_tree().process_frame
	hud._process(0.016)
	var purse: PurseCount = hud._purses[""]
	_check("what the player has at the start is no gain", [hud._gold_label.text, purse.gain.visible], ["$100", false])
	me.gold = 125.0
	hud._process(0.016)
	_check("a gain shows beside the purse", [purse.gain.visible, purse.gain.text, hud._gold_label.scale.x > 1.0],
		[true, "+25", true])
	_check("... which counts up to it", int(hud._gold_label.text.substr(1)) < 125, true)
	me.gold = 134.0
	for i in 30:
		hud._process(0.033)
	_check("gains in a row add up", [purse.gained(), hud._gold_label.text], [34, "$134"])
	me.gold = 100.0
	hud._process(0.016)
	_check("money spent is taken at once", hud._gold_label.text, "$100")
	for i in 100:
		hud._process(0.033)
	_check("the number goes after a while", [purse.gain.visible, purse.busy(), hud._gold_label.scale], [false, false, Vector2.ONE])
	_world.currencies._purses[me.player_name] = {"echo": 40.0}
	hud._process(0.016)
	var echo: PurseCount = hud._purses["echo"]
	_check("a mod's currency is counted the same way", [echo.label.visible, echo.gain.text], [true, "+33"])
	hud.queue_free()


func _check(what: String, got: Variant, want: Variant) -> void:
	if got != want:
		_failed += 1
		print("[test] FAILED %s: got %s, want %s" % [what, got, want])
