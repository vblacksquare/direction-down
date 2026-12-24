extends Node
## The end of a run on a real server-side World with the base game: what RunStats gathers, the summary sent
## to clients and the mods' lines in it, the vote for the next run, and the end screen's layout at several
## sizes and player counts. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/run_summary.gd

const NOBODY := {"kind": "none", "id": 0}
## All of them give a canvas of at least 1152 x 648 (the stretch mode scales the rest).
const SIZES: Array[Vector2i] = [Vector2i(1152, 648), Vector2i(1280, 720), Vector2i(1280, 960),
	Vector2i(1920, 1080), Vector2i(2560, 1080)]

var _world: World
var _frames_passed := 0
var _failed := 0


func _ready() -> void:
	# A tip about an ability would save its key.
	Settings.read_only = true
	TranslationServer.set_locale("ru")
	UiTheme.install()
	Mods.load_all("client")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	# Ticked by hand.
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames_passed += 1
	if _frames_passed == 3:
		set_physics_process(false)
		_run()


func _run() -> void:
	_check_stats()
	_check_summary()
	_check_vote()
	_check_full_server()
	await _check_hud()
	await _check_layout()
	print("[test] run_summary: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_stats() -> void:
	var a := _player(1, "T1", {"spear": 1, "ghost_hand": 1})
	var b := _player(2, "T2", {"pistol": 1})
	var spider := _enemy("spider", {})
	Combat.deal(_world, _ref(a), spider, 25.0, "physical", 0.0, {"source": "spear"})
	Combat.deal(_world, _ref(a), spider, 40.0, "physical", 0.0, {"source": "spear"})
	var rec := _world.stats.record_of("T1")
	_check("a kill is counted", rec.get("kills"), 1)
	_check("damage stops at zero health", rec.get("damage"), 40.0)
	var golem := _enemy("golem", {})
	Combat.deal(_world, _ref(a), golem, 10.0, "magical", 0.0, {"source": "hand_bolt"})
	_check("an ability's damage counts for its item", rec.sources.get("ghost_hand"), 10.0)
	Effects.apply(_world, _ref(a), golem, "burn", -1.0, 1.0, 1, "overload_coil")
	_burn_tick(a.peer_id, golem)
	_check("damage over time counts for the item that applied it", rec.sources.get("overload_coil"), 2.0)
	Combat.deal(_world, _ref(a), golem, 5.0, "pure", 0.0)
	_check("damage without a source still counts", rec.damage, 57.0)
	_check("... but for no item", rec.sources.size(), 3)

	var killer := _enemy("golem", {"armor_plate": 2})
	Combat.deal(_world, killer, _ref(b), 30.0, "pure", 0.0)
	Barriers.add(_world, _ref(b), 20.0)
	Combat.deal(_world, killer, _ref(b), 30.0, "pure", 0.0)
	var other := _world.stats.record_of("T2")
	_check("damage taken, without what a barrier soaked up", other.taken, 40.0)
	Combat.deal(_world, killer, _ref(b), 1000.0, "pure", 0.0)
	_check("... and only the health there was", other.taken, 100.0)
	_check("a death is counted", other.deaths, 1)
	_check("the killer and its items", other.killer, {"enemy": "golem", "items": {"armor_plate": 2}})
	_world.revive_player(_ref(b), _ref(a), 1.0)
	other.killer = {}
	Combat.deal(_world, killer, _ref(b), 1.0, "pure", 0.0)
	_world.enemies.kill(killer.id)
	Combat.deal(_world, NOBODY, _ref(b), 1000.0, "pure", 0.0)
	_check("a death nobody claims goes to the last enemy that hit", other.killer.get("enemy"), "golem")
	_world.revive_player(_ref(b), _ref(a), 1.0)

	_world.give_item(a, "leg_servos", 2)
	_check("items found are counted", rec.picked, 2)

	_world._on_peer_left(1, "T1")
	_world.paused = false
	_burn_tick(1, golem)
	_check("damage over time goes on counting after its caster left", rec.damage, 59.0)
	var back := _player(3, "T1", {})
	back.restore_state(_world.saved_players["T1"])
	_world.saved_players.erase("T1")
	Combat.deal(_world, _ref(back), golem, 1.0, "pure", 0.0)
	_check("statistics survive a reconnect", _world.stats.record_of("T1").damage, 60.0)


func _check_summary() -> void:
	for i in 30:
		var def := ItemDef.new()
		def.id = "test_item_%d" % i
		def.rarity = "white"
		Content.register_item(def)
	var rich: Player = _world.players[3]
	for i in 30:
		rich.items["test_item_%d" % i] = 3
	var handler := func(ctx: Dictionary) -> void:
		for i in 20:
			ctx.lines.append("x".repeat(500))
		ctx.players[0].lines.append(["RUN_TIME", "1:00", self, 2])
		ctx.players[0].lines.append(5)
	Hooks.on("run.summary", handler)
	_world._on_peer_left(2, "T2")
	_world.paused = false
	_world.run_time = 754.0
	_world.difficulty = 3.5
	_world._end_run(true)
	Hooks.off("run.summary", handler)
	var s := _world.run_summary
	_check("the run is over", _world.run_over, true)
	_check("the result, time and difficulty", [s.won, s.time, s.difficulty], [true, 754.0, 3.5])
	var names: Array = s.players.map(func(e: Dictionary) -> String: return e.name)
	_check("a player who left is still in it", names, ["T1", "T2"])
	var first: Dictionary = s.players[0]
	_check("kills and damage", [first.kills, first.damage], [1, 60])
	_check("the most useful item, weapons aside", first.best, ["overload_coil", 4])
	_check("two players are told every item they held", [first["items"].size() > RunStats.MAX_ITEMS, first.more_items],
		[true, 0])
	_check("... their hero", [first.has("character"), s.players[1].has("character")], [true, true])
	_check("... and what did the damage, the most first, the hidden too",
		first.sources.map(func(e: Array) -> String: return e[0]).slice(0, 2), ["spear", "ghost_hand"])
	_check("... a few of them", first.sources.size() <= RunStats.MAX_SOURCES, true)
	_check("hidden items are left out", first["items"].any(func(i: Array) -> bool: return i[0].begins_with("skill_")), false)
	_check("the killer and its items", s.players[1].killer, ["golem", [["armor_plate", 2]]])
	_check("mods' team lines are bounded", [s.lines.size(), s.lines[0].length()],
		[RunStats.MAX_TEAM_LINES, RunStats.MAX_LINE_LENGTH])
	_check("a player's line keeps only texts and numbers", first.lines, [["RUN_TIME", "1:00", 2]])
	_check("the summary is small", var_to_bytes(s).size() < 8192, true)
	_world._end_run(false)
	_check("a run ends once", _world.run_summary.won, true)


func _check_vote() -> void:
	# Peers that are not really there: nothing is sent to them.
	_world.ready_peers = {3: true, 4: true}
	_world.restart_requested(3)
	_tick(1.0)
	_check("one vote of two is not enough", _world.run_over, true)
	_world.restart_requested(99)
	_world._c_pause(true)
	_check("a finished run can't be paused", _world.paused, false)
	_world.restart_requested(4)
	_tick(0.1)
	_check("everybody asked: a new run", _world.run_over, false)
	_check("... with clean statistics", _world.stats.record_of("T1"), {})
	_check("... and nothing saved from the old one", _world.saved_players.size(), 0)
	_check("... and no summary", _world.run_summary, {})

	_world._restart_timeout = 2.0
	_world._end_run(false)
	_tick(1.0)
	_check("nobody answers: it waits", _world.run_over, true)
	_tick(1.5)
	_check("... until the time runs out", _world.run_over, false)

	_world._restart_timeout = 60.0
	_world._end_run(false)
	_world.restart_requested(3)
	_tick(0.1)
	_world._on_peer_left(4, "gone")
	_check("a player leaving a finished run doesn't pause it", _world.paused, false)
	_tick(0.1)
	_check("... and is not waited for", _world.run_over, false)

	_world._end_run(false)
	_world.ready_peers.clear()
	_tick(0.1)
	_check("an empty server starts over at once", _world.run_over, false)


## Everybody a host may let in is in the summary, and it stays small enough to send.
func _check_full_server() -> void:
	var most := MatchSettings.MAX_PLAYERS
	for i in most:
		var p := _player(100 + i, "Игрок с длинным именем %02d" % i, {})
		for k in 30:
			p.items["test_item_%d" % k] = 3
	var handler := func(ctx: Dictionary) -> void:
		for entry: Dictionary in ctx.players:
			for i in RunStats.MAX_PLAYER_LINES:
				entry.lines.append("x".repeat(500))
	Hooks.on("run.summary", handler)
	var s := _world.stats.summary(false)
	Hooks.off("run.summary", handler)
	_check("all %d players are in the summary" % most, s.players.size(), most)
	var full: Array = s.players.filter(func(e: Dictionary) -> bool: return e.name.begins_with("Игрок"))
	_check("... each with no more than a card holds, and no more said of them",
		[full[0]["items"].size(), full[0].more_items > 0, full[0].has("sources")], [RunStats.MAX_ITEMS, true, false])
	var size := var_to_bytes(s).size()
	print("  (summary of %d players, every list full: %d bytes)" % [most, size])
	_check("... still bounded per player", size < most * 2048, true)
	for i in most:
		(_world.players[100 + i] as Player).free()
		_world.players.erase(100 + i)


func _check_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var hud := Hud.new()
	layer.add_child(hud)
	hud.world = _world
	var left: Array = []
	var handler := func() -> void: left.append(true)
	_world.leave_requested.connect(handler)
	hud.show_run_summary(_fake_summary(2, false))
	hud.set_restart_votes(1, 2, 59.2)
	await _frames(3)
	_check("the HUD shows the end screen", hud.run_screen.visible, true)
	_check("... with the votes and the countdown", hud.run_screen._status.text.contains("1 ИЗ 2"), true)
	_check("... and the defeat", hud.run_screen._title.text, "ВЫ ПОГИБЛИ")
	hud.run_screen.menu_button.pressed.emit()
	_check("\"В меню\" leaves the run", left.size(), 1)
	_world.leave_requested.disconnect(handler)
	hud.hide_run_summary()
	_check("a new run closes it", hud.run_screen.visible, false)
	layer.queue_free()


func _check_layout() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var screen := RunSummaryScreen.new()
	layer.add_child(screen)
	var pressed: Array = []
	screen.restart_pressed.connect(func() -> void: pressed.append(true))
	for size in SIZES:
		get_window().size = size
		get_window().content_scale_size = Vector2i.ZERO
		for count in [1, 4, 8]:
			screen.show_summary(_fake_summary(count, count == 1), "Игрок с длинным именем 0")
			screen.set_votes(0, count, 60.0)
			await _frames(4)
			_check_screen("%d players %s" % [count, size], screen, count)
	await _check_few(screen)
	await _check_crowd(screen)
	screen.again_button.pressed.emit()
	_check("\"Ещё раз\" asks once", [pressed.size(), screen.again_button.disabled], [1, true])
	screen.show_summary(_fake_summary(1, true))
	_check("the next end of a run can ask again", screen.again_button.disabled, false)


## The wide cards of one or two players: every item with its tip, the damage as bars, records marked.
func _check_few(screen: RunSummaryScreen) -> void:
	get_window().size = SIZES[0]
	for count in [1, 2]:
		screen.records.assign([])
		screen.show_summary(_fake_summary(count, false), "Игрок с длинным именем 0")
		screen.set_votes(0, count, 60.0)
		await _frames(4)
		var card := screen.cards.get_child(0) as Control
		var icons := screen._icons_to_point.filter(func(i: Control) -> bool: return card.is_ancestor_of(i))
		_check("%d: an icon with a tip for every item and source" % count, icons.size(), 12)
		_check("... the card takes the room there is",
			card.size.x > (RunSummaryScreen.TWO_WIDE - 100.0 if count == 2 else RunSummaryScreen.ONE_WIDE - 20.0), true)
		_check("... the sources are bars", screen._bars.size(), 2 * count)
		var tip: Dictionary = (icons[0].get_meta(PadNav.TIP) as Callable).call()
		_check("... the first source is told by name", str(tip.get("title", "")) != "", true)
		_check("... no record, a plain line of facts", [screen._facts.visible, screen._marked.visible], [true, false])
		screen.records.assign(["highest_difficulty", "best_run"])
		screen.show_summary(_fake_summary(count, false), "Игрок с длинным именем 0")
		await _frames(4)
		var words := screen._marked.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
		_check("... records are marked", [screen._marked.visible, screen._facts.visible, words.count(tr("RUN_RECORD")),
			words.has(tr("RUN_BEST_RUN"))], [true, false, 1, true])
	screen.records.assign([])


## A full server's cards: the page scrolls, by the mouse wheel over a card too, down to the last one.
func _check_crowd(screen: RunSummaryScreen) -> void:
	get_window().size = SIZES[0]
	screen.show_summary(_fake_summary(MatchSettings.MAX_PLAYERS, false))
	screen.set_votes(0, MatchSettings.MAX_PLAYERS, 60.0)
	await _frames(4)
	_check_screen("%d players %s" % [MatchSettings.MAX_PLAYERS, SIZES[0]], screen, MatchSettings.MAX_PLAYERS)
	var scroll := screen._scroll
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	wheel.position = (screen.cards.get_child(0) as Control).get_global_rect().get_center()
	wheel.global_position = wheel.position
	get_viewport().push_input(wheel, true)
	await _frames(2)
	_check("... the wheel over a card scrolls", scroll.scroll_vertical > 0, true)
	scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)
	await _frames(2)
	var last := screen.cards.get_child(screen.cards.get_child_count() - 1) as Control
	_check("... down to the last card", scroll.get_global_rect().grow(0.5).encloses(last.get_global_rect()), true)


func _check_screen(what: String, screen: RunSummaryScreen, count: int) -> void:
	var view := screen.get_viewport_rect()
	var scroll := screen._scroll
	var bad: PackedStringArray = []
	for c: Control in [screen._title, screen._facts, scroll, screen._status, screen.again_button, screen.menu_button]:
		if not view.grow(0.5).encloses(c.get_global_rect()):
			bad.append("%s off screen %s" % [c.get_class(), c.get_global_rect()])
	var cards := screen.cards.get_children()
	for i in cards.size():
		var r: Rect2 = cards[i].get_global_rect()
		if r.position.x < view.position.x - 0.5 or r.end.x > view.end.x + 0.5:
			bad.append("card %d sticks out sideways %s" % [i, r])
		var widest := float(RunSummaryScreen.CARD_WIDTH)
		if count <= RunStats.FEW_PLAYERS:
			widest = RunSummaryScreen.ONE_WIDE if count == 1 else RunSummaryScreen.TWO_WIDE
		if r.size.x > widest + 0.5:
			bad.append("card %d widened to %d" % [i, r.size.x])
		var killer := cards[i].find_child("Killer", true, false) as Control
		if killer:
			for c: Control in killer.get_children():
				if not r.encloses(c.get_global_rect()) or (c is Label and (c as Label).clip_text):
					bad.append("the killer of card %d is cut" % i)
		for j in range(i + 1, cards.size()):
			if r.grow(-0.5).intersects(cards[j].get_global_rect()):
				bad.append("card %d over %d" % [i, j])
	_check("%s fits" % what, ", ".join(bad), "")
	var content := scroll.get_child(0) as Control
	if count <= 4:
		_check("... in one row", cards.all(func(c: Control) -> bool: return c.position.y == cards[0].position.y), true)
	if count == 4 and view.size.y < 700.0:  # the longest cards there are: the smallest canvas scrolls a little
		_check("... with the last lines a turn of the wheel away", content.size.y < scroll.size.y + 60.0, true)
	elif count <= 4:
		_check("... without scrolling (%d of %d px)" % [content.size.y, scroll.size.y],
			content.size.y <= scroll.size.y + 0.5, true)
	elif view.size.y <= 720.0:  # a taller window has room for both rows
		_check("... and scrolls for the rest", content.size.y > scroll.size.y, true)


## Full cards: a long name, many items, a killer with items, lines of a mod.
func _fake_summary(count: int, won: bool) -> Dictionary:
	var items: Array = []
	for id: String in ["spear", "ghost_hand", "leg_servos", "jump_implant", "armor_plate", "nanobots",
			"targeting_module", "leech_filter", "overload_coil", "star_reactor"]:
		items.append([id, 12])
	var players: Array = []
	for i in count:
		players.append({"name": "Игрок с длинным именем %d" % i, "kills": 1234, "damage": 9876543, "taken": 54321,
			"deaths": 3, "picked": 99, "items": items, "more_items": 7, "best": ["star_reactor", 8765432],
			"killer": ["wisp", [["overload_coil", 2], ["armor_plate", 1]]] + (["fiery"] if i % 2 == 0 else []),
			"lines": ["Строка из мода, длинная настолько, что переносится на вторую"]})
		if count <= RunStats.FEW_PLAYERS:
			players[i].merge({"more_items": 0, "character": "spearman", "sources": [["spear", 5000000], ["star_reactor", 900]]},
				true)
	return {"won": won, "time": 3671.0, "difficulty": 12.34, "players": players, "lines": ["Мод: строка для всей команды"]}


# --- Helpers -------------------------------------------------------------------

func _player(peer: int, pname: String, items: Dictionary) -> Player:
	var p := _world._create_player(peer, pname, false, Vector3(peer * 2.0, 0.1, 0.0))
	p.items = items
	p.recompute_stats()
	p.hp = p.stats.max_health
	return p


func _enemy(id: String, items: Dictionary) -> Dictionary:
	return {"kind": "enemy", "id": _world.enemies.spawn(id, Vector3(20.0, 1.0, 20.0), items, 1.0)}


func _burn_tick(peer: int, target: Dictionary) -> void:
	Effects.tick_damage(_world, peer, target, Effects.index_of("burn"), 1, 1.0, 0.5)


func _ref(p: Player) -> Dictionary:
	return {"kind": "player", "id": p.peer_id}


func _tick(seconds: float) -> void:
	_world._server_tick(seconds)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
